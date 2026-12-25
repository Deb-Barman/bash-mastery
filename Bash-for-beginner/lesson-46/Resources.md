# Lesson 46 — Resources

## 📋 Cheat Sheet

**Keep data as data**

| Unsafe | Safe |
|--------|------|
| `eval "cmd $x"` | arrays: `cmd=(prog -- "$x"); "${cmd[@]}"` · `${!name}` · `printf -v` |
| `bash -c "ls $x"` | `bash -c 'ls -- "$1"' _ "$x"` |
| `printf "$x"` / `echo $x` | `printf '%s\n' "$x"` |
| `rm $f` · `cat *` | `rm -- "$f"` · `cat ./*` or `cat -- *` |
| `grep $p file` | `grep -e "$p" -- file` |
| `(( $in ))` · `[[ $in -eq 1 ]]` | `[[ $in =~ ^-?[0-9]+$ ]]` first · `[ "$in" -eq 1 ]` |
| `ssh host "cmd $x"` | `ssh host "cmd $(printf '%q' "$x")"` |
| `xargs sh -c "... $x"` | `-print0 \| xargs -0 sh -c '... "$1"' _` |

**Validate:** allowlist regex/`case` · reject newlines · numeric range · `realpath -m` then prefix `"$base"/*` · `cd -P`

**Environment:** `PATH=/usr/local/bin:/usr/bin:/bin` · `IFS=$' \t\n'` · `umask 077` · `unset BASH_ENV ENV CDPATH GLOBIGNORE` · `env -i cmd` · `command -p`

**Temp:** `tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT` · `set -o noclobber` · mode 600/700

**Secrets:** not in arguments or logs · stdin / file mode 600 / `read -rs` · `{ set +x; } 2>/dev/null` · redact · rotate leaks

**Downloads:** `curl --proto '=https' --tlsv1.2 -fsSLO URL` · `sha256sum -c` · `gpg --verify` · never `-k`, never blind `curl | bash`

**sudoers:** `visudo -f /etc/sudoers.d/x` · one exact command · no wildcards/`ALL` · `env_reset` `secure_path` · script owned by root, not writable · `sudoedit`

**Contain:** `ulimit -t/-v/-f/-n` · `timeout` · `systemd-run -p ...` · `docker run --read-only --cap-drop=ALL --network=none --user` · `unshare` · `bwrap`

**Safe header**

```bash
#!/usr/bin/env bash
set -euo pipefail; IFS=$' \t\n'; umask 077; PATH=/usr/local/bin:/usr/bin:/bin; export LC_ALL=C
unset BASH_ENV ENV CDPATH GLOBIGNORE 2> /dev/null || true
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
```

---

## 🏋️ Exercises

Set up. Every payload only creates a marker file in this practice folder:

```bash
mkdir -p ~/bash-practice/ex46 && cd ~/bash-practice/ex46 && rm -f PWNED*
pwned() { ls PWNED* > /dev/null 2>&1 && echo "CODE RAN" || echo "nothing executed"; }
```

**Level A: Easy**
1. With `input='x; touch PWNED1'`, show that `eval "echo $input"` runs code, then print the same text safely.
2. Run `ls` on the folder name stored in `dir='.; touch PWNED2'` safely, using `bash -c`.
3. Show that `ls *` is dangerous when a file is called `-l`, and fix it two ways.
4. Write `is_int` and use it to refuse `n='a[$(touch PWNED3)]'` before arithmetic.

**Level B: Medium**
5. Write `valid_name` (letters/digits/`_`/`-`, 1 to 20 characters, must start with a letter) and test 5 values.
6. Write `safe_join BASE REL` that rejects `..`, absolute escapes, and **symlinks** pointing outside. Test all three.
7. Show a PATH hijack with a fake `date` in `evil/` and fix the script with an explicit `PATH`.
8. Show a symlink temp-file attack (a predictable name pointing at `victim.txt`) and two defences.
9. Show that a secret in an argument is visible in `/proc/PID/cmdline`, and pass it through stdin instead.
10. Show that `set -x` leaks a secret and stop the leak around the assignment.

**Level C: Challenge**
11. Write `fetch_verified FILE`: copy `server/FILE` and `server/FILE.sha256` to a temp dir, verify, and run only if the checksum matches. Test a genuine and a tampered file.
12. Write a `redact` filter for `password=`, `token=`, and `Authorization: Bearer ...`.
13. Write `audit_script FILE` that reports: contains `eval`, contains `curl ... | sh`, uses an unquoted `rm $`, and whether the file is group/world **writable**.
14. Write a `sudoers` snippet that allows user `deploy` to run only `/usr/local/bin/deploy.sh` as root, and a one-line lint that flags wildcards or `ALL`.
15. Write a function `run_limited SECONDS CMD...` using `ulimit -t` and `timeout` that reports whether the command finished or was stopped.
16. (Think!) Why is `eval` dangerous even if you "escape" the input yourself?
17. (Think!) How can `[[ $n -gt 1 ]]` run a command?
18. (Think!) Why is the check `[[ $full == "$base"/* ]]` better than `[[ $full == "$base"* ]]`?
19. (Think!) Why does `BASH_ENV` matter for scripts run via `sudo` or cron?
20. 🐍 Write the injection and path-traversal examples in Python (`shell=True` vs a list; `Path.resolve()` and `is_relative_to`).

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
input='x; touch PWNED1'
eval "echo $input" > /dev/null; pwned          # CODE RAN
rm -f PWNED*
echo "$input"; pwned                            # prints the text; nothing executed

# 2
dir='.; touch PWNED2'
bash -c 'ls -- "$1"' _ "$dir" > /dev/null 2>&1; pwned

# 3
touch ./-l ./a.txt
ls *                    # "-l" is taken as an option
ls -- *                 # fix 1
ls ./*                  # fix 2
rm -f ./-l ./a.txt

# 4
is_int() { [[ ${1:-} =~ ^-?[0-9]+$ ]]; }
n='a[$(touch PWNED3)]'
if is_int "$n"; then (( n > 1 )); else echo "rejected"; fi; pwned

# 5
valid_name() { [[ ${1:-} =~ ^[A-Za-z][A-Za-z0-9_-]{0,19}$ ]]; }
for v in report a-b 9lives 'x y' this_name_is_way_too_long_for_it; do valid_name "$v" && echo "ok   $v" || echo "bad  $v"; done

# 6
mkdir -p base/sub outside; echo s > outside/secret.txt; ln -sfn ../outside base/escape
safe_join() {
    local base full
    base=$(realpath -m -- "$1") || return 1
    full=$(realpath -m -- "$base/$2") || return 1
    [[ $full == "$base" || $full == "$base"/* ]] || return 1
    printf '%s\n' "$full"
}
safe_join base sub/a.txt; safe_join base ../outside/secret.txt || echo rejected
safe_join base escape/secret.txt || echo "rejected (symlink)"

# 7
mkdir -p evil; printf '#!/bin/sh\necho HIJACKED\n' > evil/date; chmod +x evil/date
PATH="$PWD/evil:$PATH" bash -c 'date'                                  # HIJACKED
PATH="$PWD/evil:$PATH" bash -c 'PATH=/usr/bin:/bin; date +%Y > /dev/null && echo "real date used"'

# 8
echo important > victim.txt; ln -s victim.txt app.tmp
echo oops > app.tmp; cat victim.txt                                    # oops: the victim was overwritten
echo important > victim.txt
( set -C; echo oops > app.tmp ) 2> /dev/null; cat victim.txt           # important data kept
rm -f app.tmp; t=$(mktemp); stat -c %a "$t"; rm -f "$t"               # 600, unpredictable name

# 9
bash -c 'sleep 2; true' _ --token=sk-live-999 & p=$!; sleep 0.2
tr '\0' ' ' < /proc/$p/cmdline | grep -o 'sk-live-[0-9]*'; pkill -P $p; kill $p 2> /dev/null
echo sk-live-999 > tok.txt; chmod 600 tok.txt
bash -c 'read -r t; echo "token has ${#t} characters"' < tok.txt        # no secret on the command line

# 10
bash -xc 'T=sk-live-999; echo using' 2>&1 | grep -c sk-live            # 1: leaked
bash -xc '{ set +x; } 2>/dev/null; T=sk-live-999; echo using' 2>&1 | grep -c sk-live   # 0

# 11
mkdir -p server; printf '#!/usr/bin/env bash\necho "genuine installer"\n' > server/i.sh
( cd server && sha256sum i.sh > i.sh.sha256 )
fetch_verified() {
    local f=$1 tmp; tmp=$(mktemp -d)
    cp "server/$f" "server/$f.sha256" "$tmp/"
    if ( cd "$tmp" && sha256sum -c --quiet "$f.sha256" 2> /dev/null ); then bash "$tmp/$f"; else echo "REFUSED"; fi
    rm -rf "$tmp"
}
fetch_verified i.sh
echo 'echo evil' >> server/i.sh; fetch_verified i.sh

# 12
redact() { sed -E 's/(password|token)=[^[:space:]&]+/\1=***/Ig; s/(Authorization: Bearer )[A-Za-z0-9._-]+/\1***/Ig'; }
echo 'login password=hunter2 Authorization: Bearer abc.def-1' | redact

# 13
audit_script() {
    local f=$1 mode
    grep -nE '\beval\b' "$f" | sed 's/^/eval: /'
    grep -nE 'curl[^|]*\|[[:space:]]*(ba)?sh' "$f" | sed 's/^/curl|sh: /'
    grep -nE '\brm( -[a-zA-Z]+)* \$' "$f" | sed 's/^/unquoted rm: /'
    mode=$(stat -c %a "$f"); [[ ${mode: -2:1} =~ [2367] || ${mode: -1} =~ [2367] ]] && echo "writable by group/others: $mode"
    return 0
}
printf 'eval "$x"\ncurl -s http://x | bash\nrm -rf $dir\n' > risky.sh; chmod 666 risky.sh; audit_script risky.sh

# 14
echo 'deploy ALL=(root) NOPASSWD: /usr/local/bin/deploy.sh' > sudoers.deploy
grep -cE 'NOPASSWD: .*(\*|ALL$)' sudoers.deploy                         # 0 dangerous lines
# edit the real file ONLY with: sudo visudo -f /etc/sudoers.d/deploy

# 15
run_limited() {
    local secs=$1; shift
    ( ulimit -t "$secs"; timeout "$((secs + 2))" "$@" )
    local rc=$?
    case $rc in
        0) echo finished ;;
        124) echo "stopped by timeout" ;;
        *) echo "stopped by a limit or failed (status $rc)" ;;
    esac
}
run_limited 1 bash -c 'while :; do :; done'

# 16
# Escaping is a blacklist: any character or construct you forget ($( ), backticks, newlines,
# ${ }) still works. eval re-parses the whole string as code. Use arrays/printf %q/positional
# parameters so the shell never parses data as code.

# 17
# [[ ]] with -gt/-eq evaluates the operand as an ARITHMETIC EXPRESSION. A name like
# a[$(cmd)] is an array reference, and the subscript is expanded first, so cmd runs.

# 18
# "$base"* also matches a SIBLING such as /data/base2/x. Requiring the slash ("$base"/*) means
# "inside the folder", and comparing with "$base" itself covers the folder.

# 19
# A non-interactive bash sources the file named in BASH_ENV before running the script. If a
# privileged caller (sudo without env_reset, cron, a service) inherits an attacker-set value,
# the attacker's code runs with the script's privileges.

# 20
# subprocess.run(["ls", "--", d])            # safe: no shell
# subprocess.run(f"ls {d}", shell=True)       # injectable
# from pathlib import Path
# p = (base / rel).resolve(); ok = p.is_relative_to(base.resolve())   # resolves symlinks and ..
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| a "sanitised" input still runs code | blacklist escaping | allowlist validation + no `eval` |
| path check passes for `/data/base2` | prefix without a slash | `"$base"/*` |
| `ls *` shows long format | file named `-l` | `ls -- *`, `./*` |
| script behaves differently under sudo/cron | different `PATH`/environment | set `PATH`, `env -i` |
| secret appears in CI logs | `set -x`, echo of a variable | `set +x` around it, secret masking |
| `mktemp: failed to create` | wrong `TMPDIR` or permissions | check the folder, `mktemp -p DIR` |
| `sha256sum: WARNING: 1 computed checksum did NOT match` | tampered or corrupted download | do not run; re-download over a trusted channel |
| `sudo: sorry, you are not allowed to execute` | rule too narrow or the path differs | exact absolute path in sudoers; check with `sudo -l` |
| `visudo: syntax error` | typo in sudoers | always edit with `visudo` |
| `Permission denied` on a hardened script | `umask 077` and a different user needs access | explicit `chmod`/`install -m` |

---

## 💡 Habits of pro coders

1. **Data is data:** no `eval`, no string-built commands, arrays and positional parameters.
2. **Quote, `--`, `printf '%s'`** every time.
3. **Validate with allowlists**, and **resolve then compare** paths.
4. **Start every script with the safe header.**
5. **`mktemp` + `trap` + `noclobber`; private `umask`.**
6. **Secrets never in arguments, never traced, never committed**; rotate leaks.
7. **Verify what you download**; pin versions and checksums.
8. **Least privilege:** exact `sudoers` commands, dedicated users, limits, containers.

## 📚 Extra resources

- **mywiki.wooledge.org/BashPitfalls** and **/BashFAQ/048** (why `eval` is dangerous)
- **owasp.org/www-community/attacks/Command_Injection**
- **`man sudoers`**, **`man ulimit`** (`help ulimit`), **`man mktemp`**, **`man bash`** (section SECURITY, `BASH_ENV`)
- **github.com/koalaman/shellcheck/wiki** (SC2086, SC2294, SC2162 ...)
- **gitleaks.io**, **trufflesecurity.com** (secret scanning)
- **cheatsheetseries.owasp.org** (OS command injection defense)

## 🧠 Self-check

1. Name five ways untrusted data can become code in Bash.
2. What replaces `eval` for building and running a command?
3. How do you safely check that a path stays inside a base folder?
4. Why must a privileged script set its own `PATH` and avoid `BASH_ENV`?
5. Where must a secret **not** be put, and what do you use instead?
6. What belongs in a safe sudoers rule?

## ➡️ Next: Lesson 47 — Performance Engineering (avoiding forks, `mapfile`, `read` vs `awk`, `EPOCHREALTIME`, benchmarks, `PS4` profiling)
