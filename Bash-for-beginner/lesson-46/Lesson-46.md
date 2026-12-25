# Lesson 46 — Security Hardening

**Level 10 · Engineering · Time: ~90 minutes**

---

## 🎯 What you will learn

- The **threat model** of a shell script: what is untrusted?
- **Injection**: `eval`, `bash -c`, `printf` formats, **arithmetic**, option injection, and the safe replacements
- **Input validation**: allowlists, and **path traversal** (`../`, absolute paths, symlinks)
- A **hostile environment**: `PATH`, `BASH_ENV`, `IFS`, `umask`
- **Temp files** and race conditions
- **Secrets** in arguments, environment, `set -x` traces, and logs
- **Verified downloads**, **sudoers** least privilege, resource **limits** and sandboxes
- A **safe header** for every script

> Bash glues programs together by turning **text into commands**. That is its power and its danger: anywhere untrusted text can reach a command line, it can become a command. Security in Bash is mostly the discipline of keeping **data as data**.

> **Ethics and safety:** all demos use harmless payloads (they only create empty marker files in a temp folder). Test attacks only on systems you own.

---

## 1. The threat model

| Untrusted input | Examples |
|-----------------|----------|
| **arguments and stdin** | a user, a web form behind a CGI, a chat bot, a Slack command |
| **file names and contents** | uploads, `ls` output, log lines, `git` branch names, a config file |
| **the environment** | `PATH`, `BASH_ENV`, `LD_PRELOAD`, `IFS`, `HOME` (when your script runs via `sudo`, `cron`, `ssh`) |
| **the network** | `curl` output, API responses, scripts you download |
| **other users** on the machine | `/tmp`, symlinks, shared folders |
| **yourself, later** | secrets pasted in history, in logs, in Git |

Scripts that run with **extra privilege** (`root`, `sudo`, a deploy key, a CI token) deserve the most care: a small bug becomes a compromise.

---

## 2. Injection

### Never turn data into code

```bash
input='hello; touch PWNED'
eval "echo $input"                        # ❌ runs touch: the text was re-parsed as shell code
bash -c "ls $dir"                         # ❌ same: $dir is pasted INTO the code string
echo "$input"                             # ✅ data stays data
bash -c 'ls -- "$1"' _ "$dir"             # ✅ pass data as an ARGUMENT, not inside the code
cmd=(ls -- "$dir"); "${cmd[@]}"           # ✅ commands in ARRAYS; no re-parsing
```

Even `eval "msg=\"Hello $name\""` is dangerous when `name` is `x$(command)`. Without `eval`, `echo "Hello $name"` prints the text literally: **a `$( )` inside a variable's value is never expanded again**. The golden rules:

1. **Avoid `eval`.** Replace it with arrays, `${!name}`, `printf -v`, `declare -n` (Lesson 25, 29).
2. When you must run a built string, **quote each piece with `printf '%q'`** (Lesson 41).
3. Never paste variables into `bash -c`, `sh -c`, `ssh host`, `sudo sh -c`, `su -c`, `xargs sh -c`, `find -exec sh -c`: pass them as **positional parameters** (`sh -c 'cmd "$1"' _ "$var"`).
4. Always **quote** expansions (`"$var"`, `"$@"`); unquoted data is split and globbed (Lesson 25).

### Arithmetic runs code

Inside `(( ))`, `$(( ))`, `[[ $a -gt $b ]]`, `let`, and array subscripts, Bash **evaluates names as expressions**, including `a[$(command)]`:

```bash
n='a[$(touch PWNED)]'
(( n > 1 ))                 # ❌ runs touch
[[ $n -gt 1 ]]              # ❌ runs touch
[ "$n" -gt 1 ]              # ✅ the `[` builtin only accepts integers
is_int() { [[ ${1:-} =~ ^-?[0-9]+$ ]]; }
is_int "$n" && (( n > 1 ))  # ✅ VALIDATE FIRST, then calculate
```

### `printf` and option injection

```bash
printf "$user_text"          # ❌ the text is the FORMAT: %s, %d and backslashes are interpreted
printf '%s\n' "$user_text"   # ✅ constant format
echo "$x"                    # ⚠ echo -n / -e inside $x are taken as options: prefer printf '%s\n'
```

A value that **starts with `-`** is read as an option:

```bash
touch ./-l; ls *             # ❌ "-l" becomes ls's option
ls -- *    ls ./*            # ✅ `--` ends options; or prefix ./
grep $pat file               # ❌ pat="-v" …      grep -e "$pat" -- file    # ✅
rm -- "$file"   cp -- "$a" "$b"   mv -- "$a" "$b"
```

`--` ends option parsing for nearly every tool. Use it whenever a name comes from outside.

> 🐍 **Python bridge:** this is **SQL injection** for the shell. `subprocess.run(["ls", "--", d])` (a list, no `shell=True`) is the safe form; `subprocess.run(f"ls {d}", shell=True)` is the vulnerable one. `shlex.quote` ↔ `printf %q`.

---

## 3. Validation and path traversal

**Allowlist** what you accept instead of trying to block what you fear:

```bash
valid_name() { [[ ${1:-} =~ ^[A-Za-z][A-Za-z0-9_-]{0,31}$ ]]; }       # letters, digits, _ -, max 32
case $action in start|stop|status) ;; *) echo "bad action" >&2; exit 2 ;; esac
[[ $port =~ ^[0-9]{1,5}$ ]] && (( port >= 1 && port <= 65535 ))
[[ $value != *$'\n'* ]]                                                # reject newlines in single-line fields
```

**Path traversal** (`../../etc/passwd`, an absolute path, or a **symlink** that points out): resolve the path, then check that it is **inside** the base folder:

```bash
safe_join() {                          # safe_join BASE RELATIVE
    local base full
    base=$(realpath -m -- "$1") || return 1
    full=$(realpath -m -- "$base/$2") || return 1       # -m: resolve even if it does not exist yet
    [[ $full == "$base" || $full == "$base"/* ]] || return 1
    printf '%s\n' "$full"
}
```

Note the check `"$base"/*` (with the slash): a naive `[[ $full == "$base"* ]]` also accepts a sibling like `/data/base2/x`. `realpath` resolves **symlinks**, so a link that escapes the base is rejected. Also: use `cd -P`, avoid following symlinks in untrusted trees (`find` without `-L`, `rsync` without `-L`, `tar` without `-h`), and extract archives into an empty temp folder (Lesson 39).

---

## 4. A hostile environment

Your script inherits its environment from the caller:

| Variable | Risk | Defence |
|----------|------|---------|
| **`PATH`** | an attacker puts a fake `ls` first (or `.` / an empty entry in `PATH`) | set `PATH=/usr/local/bin:/usr/bin:/bin` at the top; or `command -p`, or absolute paths |
| **`BASH_ENV`** | a **non-interactive** Bash sources that file **before your script starts** | `env -i`, `sudo` with `env_reset`, never run untrusted-env scripts as root |
| `ENV`, `CDPATH`, `GLOBIGNORE`, `SHELLOPTS`, `BASHOPTS` | change behaviour silently | `unset` them in privileged scripts |
| `LD_PRELOAD`, `LD_LIBRARY_PATH` | load attacker code into every program | `sudo` strips them; do not accept them from untrusted callers |
| `IFS` | Bash resets it itself, but set it anyway: `IFS=$' \t\n'` | |
| `HOME`, `TMPDIR`, `USER` | wrong or hostile values | derive from `id -u` / `getent passwd` in privileged code |
| `umask` | files created world-readable | `umask 077` |

**Setuid scripts** are ignored by Linux for exactly these reasons: use `sudo` with a locked-down `sudoers` rule, or a small compiled wrapper.

---

## 5. Temp files and races

A predictable name is a trap:

```bash
echo data > /tmp/myscript.$$        # ❌ guessable. An attacker creates a symlink /tmp/myscript.1234 → ~victim/.bashrc
```

The script then **overwrites the victim file** through the link (a *symlink attack*, a classic privilege-escalation). Fixes:

```bash
tmp=$(mktemp) ; dir=$(mktemp -d)       # ✅ unpredictable name, created atomically, mode 600 / 700
trap 'rm -rf -- "$tmp" "$dir"' EXIT    # ✅ always cleaned (Lesson 30)
set -o noclobber                       # ✅ `>` refuses to write over an existing file (and symlinks)
umask 077                              # ✅ new files are private by default
```

Also keep runtime files in `$XDG_RUNTIME_DIR` (`/run/user/UID`, private) and lock files in a private folder, and check **ownership and permissions** before trusting a file: `[[ $(stat -c %U:%a "$f") == root:600 ]]`.

---

## 6. Secrets

| Where a secret leaks | What to do instead |
|----------------------|--------------------|
| **command-line arguments** (`--token=abc`, `mysql -pSECRET`): any user can read `ps` and `/proc/PID/cmdline` | stdin (`read -r tok < file`), a **file with mode 600**, a credentials helper, `--password-file`, `curl --config` / `-K -` |
| **environment variables**: `/proc/PID/environ` (same user and root), inherited by every child, shown by `env` and crash dumps | pass only to the one command (`TOKEN=x cmd`), or use files; `unset` right after use |
| **`set -x` traces**: the assignment and every expansion are printed to stderr/CI logs | turn tracing off around secrets: `{ set +x; } 2>/dev/null` |
| **logs and error messages** | redact: `sed -E 's/(token\|password\|key)=[^ &]+/\1=***/Ig'` |
| **shell history**, **Git** | space before the command with `HISTCONTROL=ignorespace`; `.gitignore`, pre-commit secret scanners (`gitleaks`, `trufflehog`); if it leaked, **rotate** it |
| **screen and prompts** | `read -rs` (silent), print a newline afterwards |

Use a **secret manager** (`pass`, `gpg`, `age`, `systemd-creds`, cloud secret stores, CI secrets) and give each job the least it needs. Compare with a constant-time tool when verifying secrets in code that matters (`openssl`, not `[[ $a == $b ]]` in a hot path).

---

## 7. Downloads and supply chain

```bash
curl --proto '=https' --tlsv1.2 -fsSLO https://example.com/tool.tar.gz
curl --proto '=https' --tlsv1.2 -fsSLO https://example.com/tool.tar.gz.sha256
sha256sum -c tool.tar.gz.sha256 && tar -xzf tool.tar.gz        # verify BEFORE use
gpg --verify tool.tar.gz.asc tool.tar.gz                        # a signature also proves WHO made it
```

- `curl URL | bash` runs whatever the server sends at that moment, and a dropped connection can run **half a script**. If you must, download to a file, **read it**, verify a pinned checksum, then run it.
- Never use `curl -k` (no certificate check) or `wget --no-check-certificate`.
- **Pin versions** and checksums in scripts and CI; prefer packages from your distribution's repositories; review third-party scripts (`shellcheck`, a read-through) before running them as root.
- A checksum proves **integrity** (the file is what the checksum says). To trust the **publisher**, the checksum must come over a different, trusted channel, or be **signed** (Lesson 39).

---

## 8. `sudo` and least privilege

```
# /etc/sudoers.d/backup  (edit ONLY with: sudo visudo -f /etc/sudoers.d/backup)
Cmnd_Alias BACKUP = /usr/local/bin/backup.sh
backup ALL=(root) NOPASSWD: BACKUP
Defaults:backup env_reset, secure_path="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
```

| Rule | Why |
|------|-----|
| allow **one exact command** (full path), never `ALL` | smallest blast radius |
| **no wildcards**: `rsync *`, `tar *`, `vim`, `less`, `find`, `awk`, `python` | many tools can run a shell (`rsync -e 'sh -c ...'`, `find -exec`, `less !sh`) |
| the allowed script must be **owned by root and not writable by others**, and so must every parent folder | otherwise the user edits it and gains root |
| keep `env_reset` and `secure_path` | blocks `PATH`/`BASH_ENV`/`LD_PRELOAD` tricks |
| use `sudoedit` instead of `sudo vim file` | no shell escape |
| inside the script: `(( EUID == 0 )) || exit`, **drop privileges** for the unprivileged part (`su -s /bin/bash -c ... user`, `setpriv`, `runuser`) | do as little as root as possible |
| never `sudo sh -c "... $input ..."` | injection with root rights |

---

## 9. Contain the damage

```bash
( ulimit -t 5 -v 500000 -f 10000; ./untrusted )      # CPU seconds, memory (KiB), file size (blocks)
timeout 30 ./task                                    # a deadline
systemd-run --user -p MemoryMax=300M -p ProtectSystem=strict ./task    # cgroup + file-system protection (Lesson 42)
docker run --rm --read-only --cap-drop=ALL --network=none --user 1000:1000 --memory 256m IMAGE    # Lesson 40
unshare --net --pid --fork --mount-proc ./task       # new namespaces      bwrap / firejail: lightweight sandboxes
```

Run services as a **dedicated unprivileged user**, give them only the folders they need, and log what they do.

---

## 10. A safe header

```bash
#!/usr/bin/env bash
set -euo pipefail
IFS=$' \t\n'
umask 077
PATH=/usr/local/bin:/usr/bin:/bin
export LC_ALL=C
unset BASH_ENV ENV CDPATH GLOBIGNORE 2> /dev/null || true
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
```

Add `shellcheck` (it flags unquoted variables, `eval`, `read` without `-r`), a `grep -nE 'eval|curl .*\| *(ba)?sh|sudo .*sh -c'` in review, and a secret scanner in CI.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `eval "$var"` / `eval "cmd $var"` | arbitrary code | arrays, `printf %q`, `${!name}` |
| `bash -c "... $var ..."` | injection | `bash -c '... "$1"' _ "$var"` |
| `(( $input ))` or `[[ $x -eq 1 ]]` with outside data | code via `a[$(...)]` | `is_int` first, or `[ "$x" -eq 1 ]` |
| `printf "$text"` / `echo $text` | format and option injection | `printf '%s\n' "$text"` |
| `rm $file`, `cat *` | `-rf` or `-n` as a name is an option | `rm -- "$file"`, `./*` |
| `[[ $path == $base* ]]` | sibling folder passes (`base2`) | `$base/*`, resolve with `realpath -m` |
| trusting `..` filtering with `sed` | bypass tricks | resolve and compare prefixes |
| `PATH` includes `.` or an empty entry | command hijack | explicit `PATH` |
| `/tmp/name.$$` | symlink attack | `mktemp`, `noclobber` |
| secret in `--password=...` | visible in `ps` | file / stdin |
| `set -x` with secrets | leaked into logs | `{ set +x; } 2>/dev/null` |
| `curl \| bash` | runs unverified, possibly partial code | download, verify, read, run |
| `curl -k` | no TLS verification | fix the certificate |
| `sudo` rule with `*` or `ALL` | root via any tool | one exact command |
| writable script run by root via sudo/cron | privilege escalation | owner root, mode 755/700, parent folders too |
| `chmod 777` | everyone can change it | the least permission that works |
| checking a file, then using it later (TOCTOU) | the file changes in between | operate on an **open file descriptor** or use atomic operations (`mktemp`, `mv`) |
| passing user text through `xargs` without `-0` | names split, injection | `-print0 \| xargs -0` |
| hard-coded credentials | leak through Git | environment/secret store + scanner |
| ignoring `shellcheck` warnings | injection bugs ship | CI gate |

---

## ✅ Summary

- Untrusted input: arguments, file names, environment, network, other users. Keep **data as data**
- No `eval`; no `bash -c "...$var..."`; commands in **arrays**; pass data as **positional parameters**; quote everything; **`--`** before names; `printf '%s'` with a constant format
- **Validate** with allowlists (regex/`case`) before arithmetic and before use; resolve paths with `realpath -m` and compare the **prefix with a slash**
- Harden the environment: explicit `PATH`, `env -i`/`env_reset` against `BASH_ENV`, `umask 077`, `IFS`
- `mktemp` + `noclobber` + `trap`; never predictable temp names
- Secrets: not in arguments, careful with `set -x`, files mode 600, redact logs, rotate leaks
- Verify downloads (checksum, signature); never `curl | bash` blindly; `sudoers`: exact commands, no wildcards, root-owned scripts
- Limit and sandbox (`ulimit`, `timeout`, containers, namespaces); start every script with the **safe header**

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
