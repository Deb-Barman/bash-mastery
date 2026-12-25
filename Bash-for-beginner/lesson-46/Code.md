# Lesson 46 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **2 seconds**. Safe: everything happens in `~/bash-practice/lesson46-demo`, deleted at the end. **Every "attack" uses a harmless payload** that only creates an empty marker file named `PWNED...` inside the demo folder, to prove that code would have run. The helper `pwned` looks for such a file and prints `CODE RAN (PWNED1)` or `nothing executed`; `reset_marks` removes the markers between tests. The script has a `# shellcheck disable=...` line on purpose: ShellCheck would (rightly) warn about the unsafe code the demos contain.

---

## Part 1: eval and `bash -c`

| Code | Result |
|------|--------|
| `eval "echo $input"` with `input='hello; touch PWNED1'` | **CODE RAN**: the text was parsed as shell code |
| `echo "$input"` | nothing executed: data stays data |
| `bash -c "ls $dir"` with `dir='.; touch PWNED2'` | **CODE RAN** |
| `bash -c 'ls -- "$1"' _ "$dir"` | nothing executed: the value is a positional parameter |
| `cmd=(ls -- "$dir"); "${cmd[@]}"` | nothing executed: a command in an **array** |
| `echo "Hello $name"` with `name='x$(touch PWNED3)'` | nothing executed: a `$( )` **inside a value** is never expanded again |
| `eval "msg=\"Hello $name\""` | **CODE RAN**: `eval` parses the value a second time |

---

## Part 2: arithmetic

With `n='a[$(touch PWNED4)]'`: `(( n > 1 ))` and `[[ $n -gt 1 ]]` **both run the command** (Bash evaluates the name as an expression, and the subscript contains a command substitution). `[ "$n" -gt 1 ]` is safe: the `[` builtin accepts only integers and prints an error. The best defence is to **validate first**: `is_int` (a regex) rejects the value before any arithmetic happens.

---

## Part 3: printf and option injection

- `printf "$x"` with `x='100%s%s done'` treats the data as the **format**, so the `%s` conversions eat arguments: `100 done`. `printf '%s' "$x"` prints it unchanged
- a file named `-l`: `ls *` expands to `-l a.txt b.txt`, so `ls` receives `-l` as an **option** and prints a long listing (9 columns per line); `ls -- *` shows just the names
- `grep $pat words.txt` with `pat='-v'` makes `words.txt` the pattern and waits for stdin (0 lines); `grep -e "$pat" -- words.txt` searches for the literal text (status 1: no match)

---

## Part 4: allowlists and path traversal

`valid_name` accepts `report`, `report-2`, `ok_name` and rejects `a b`, `x;rm`, `../etc`, and the empty string. `safe_join BASE RELATIVE` resolves the path with `realpath -m` and requires it to be **inside** `BASE`:

| Path given | Result |
|------------|--------|
| `sub/file.txt` | `base/sub/file.txt` |
| `../outside/secret.txt` | **REJECTED** (leaves the base) |
| `/etc/passwd` (absolute) | `base/etc/passwd`: the leading slash is treated as relative, so it stays **inside** the base |
| `escape/secret.txt` where `escape` is a symlink to `../outside` | **REJECTED**: `realpath` follows the symlink and sees where it really leads |

The last line shows the **prefix trap**: `[[ $DEMO/base2/x == "$DEMO/base"* ]]` is true, so a naive "starts with the base" test accepts a sibling folder. Always compare with `"$base"/*`.

---

## Part 5: PATH and BASH_ENV

An attacker-controlled `PATH` puts `evil/ls` first: the script's plain `ls /` runs it (`HIJACKED ls`). The hardened versions set `PATH=/usr/bin:/bin` first, or use `command -p ls`, and list the real root folder (`bin` first). `BASH_ENV` is subtler: a **non-interactive Bash sources that file before the script starts**, so `BASH_ENV=evil_env.sh bash -c 'echo script body'` prints the attacker's line first. `env -i` starts from an empty environment and avoids it (this is why `sudo` uses `env_reset`).

---

## Part 6: temp files

`app.tmp` is a symlink to `victim.txt` (the attacker "pre-created the predictable name"). The script's `echo oops > app.tmp` **overwrites the victim** (`oops`). With `set -C` (noclobber) the write is refused and the victim keeps `important data`. `mktemp` creates an unpredictable file with mode **600** and `mktemp -d` a folder with mode **700**; `umask 077` before creating a file gives mode 600 as well.

---

## Part 7: secrets

| Test | Result |
|------|--------|
| a process started with `--token=sk-live-12345` | `/proc/PID/cmdline` shows `sk-live-12345`: any user can read it with `ps` |
| the same secret read from **stdin** (`bash reader.sh < token.txt`) | the command line contains no secret (0 matches) |
| `bash -xc 'TOKEN=sk-live-12345; ...'` | the trace prints the secret (1 line) |
| `{ set +x; } 2>/dev/null` first | 0 lines with the secret |
| `redact()` | `password=***REDACTED*** token=***REDACTED*** user=asha` |

The helper process is started with `bash -c 'sleep 3; true' _ --token=...` (the `true` stops Bash from replacing itself with `sleep`, which would hide the arguments) and is stopped afterwards, together with its child.

---

## Part 8: verified downloads

`server/install.sh` and its `.sha256` file stand in for a download. `fetch_and_run` copies both into a `mktemp -d` folder (where a real script would use `curl --proto '=https' ...`), runs `sha256sum -c --quiet`, and only then executes. The genuine file prints `installer ran`. After the file is **tampered with**, the check prints `install.sh: FAILED` and the function answers `REFUSED: checksum mismatch`: the payload never runs.

---

## Part 9: sudoers

The script writes a **good** sudoers snippet (one exact command in a `Cmnd_Alias`, `env_reset`, `secure_path`) and a **bad** one (`rsync *` and `NOPASSWD: ALL`). If `visudo` exists it checks the syntax of the good file. A `grep` linter finds `2` dangerous lines in the bad file and `0` in the good one. `need_root` shows the right test for privileged scripts, `EUID` (not `$USER`, which a caller can set): uid 1000 gets `this script must run as root (via sudo)`, uid 0 is allowed.

---

## Part 10: limits

`ulimit -t 1` kills a CPU-hungry loop after one second (status **137**, or 152 on some systems); `timeout 1 sleep 5` ends with **124**; `ulimit -f 1` limits written files to 1 block (1024 bytes). The last lines print ready-to-use container and namespace command lines.

---

## Part 11: the safe header

`hardened.sh` starts with `set -euo pipefail`, `IFS`, `umask 077`, an explicit `PATH`, `LC_ALL=C`, `unset BASH_ENV ENV CDPATH GLOBIGNORE`, a `mktemp -d`, and an `EXIT` trap. Even though it is started with a poisoned `PATH`, it prints `PATH=/usr/local/bin:/usr/bin:/bin`, `umask=0077`, and `tmp mode=700`.

---

## 🧪 Experiments

1. Rewrite the vulnerable `eval` line with an array or `printf -v`.
2. Add a symlink-in-the-middle case to `safe_join` (`base/sub/link -> ../..`).
3. Write `safe_rm BASE REL` that uses `safe_join` and refuses to delete the base itself.
4. Add a check that fails if a script file is writable by group or others (`stat -c %a`).
5. Run `shellcheck` on the unsafe lines (remove the `disable` comment) and see which codes flag them.
6. Write a `curl` download helper that refuses plain `http://` URLs.
7. Add `ulimit -v` to `fetch_and_run` before running the verified file.
8. 🐍 Write `safe_join` with `pathlib.Path.resolve()` and `is_relative_to`.

---

## ✅ New words in this file

`eval` · `bash -c '... "$1"' _ "$value"` · `"${cmd[@]}"` · `(( ))` / `[[ -gt ]]` injection · `[ -gt ]` · `printf '%s'` · `--` · `realpath -m` · `valid_name` · `PATH` hijack · `command -p` · `BASH_ENV` · `env -i` · `mktemp` `mktemp -d` · `set -C` (noclobber) · `umask 077` · `/proc/PID/cmdline` · `set +x` · `redact` · `sha256sum -c` · `visudo -cf` · `Cmnd_Alias` `env_reset` `secure_path` · `EUID` · `ulimit -t -f -v` · `timeout` · `unset BASH_ENV ENV CDPATH GLOBIGNORE`
