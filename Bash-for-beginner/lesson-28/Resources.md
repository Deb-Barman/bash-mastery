# Lesson 28 — Resources

## 📋 Cheat Sheet

| Syntax | Meaning |
|--------|---------|
| `( cmds )` | run in a **subshell** (changes are lost) |
| `{ cmds; }` | group in the **current** shell |
| `$( cmd )` | subshell, output captured |
| `cmd1 \| cmd2` | each side is a subshell |
| `done < <(cmd)` | loop in your shell, fed by a command |
| `shopt -s lastpipe` | last pipe segment in your shell (scripts only) |
| `$$` · `$BASHPID` · `$BASH_SUBSHELL` | main PID · current PID · nesting level |

**Variables**

| Syntax | Meaning |
|--------|---------|
| `export V=x` | send to child programs |
| `V=x cmd` | one-shot for `cmd` |
| `env` · `printenv V` | show environment |
| `env -i cmd` · `env -u V cmd` | empty environment · without V |
| `declare -p V` | show type, flags, value |
| `declare -i` `-u` `-l` `-r` `-x` `-a` `-A` `-n` `-g` | integer · UPPER · lower · readonly · export · array · assoc · nameref · global |
| `readonly V` | cannot change |
| `local V` | function-local (dynamic scope!) |
| `local v; v=$(cmd)` | keeps the real exit status |

**Files**

| Syntax | Meaning |
|--------|---------|
| `source f` / `. f` | run in the current shell |
| `./f` / `bash f` | run in a child |
| `[[ ${BASH_SOURCE[0]} == "$0" ]] && main "$@"` | main guard |
| `command -v tool` | is it installed? |

**PATH:** `PATH="$HOME/bin:$PATH"` (prepend) · never `.` or empty entries · `LC_ALL=C sort` for predictable order

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex28 && cd ~/bash-practice/ex28
```

**Level A: Easy**
1. In one line, `cd /tmp` inside a subshell and prove you are still in your original folder.
2. Show that `x` is unchanged after `( x=5 )`.
3. Export `COLOR=blue` and show a child `bash -c` can read it.
4. Pass `GREETING=hi` to **one** command only and prove it is not set afterwards.

**Level B: Medium**
5. Fix this so it prints `6`: `printf '%s\n' 1 2 3 | while read -r n; do total=$(( total + n )); done; echo "$total"`
6. Make a read-only variable `LIMIT=10` and try to change it **without** stopping your terminal.
7. Use `declare -i` so that `a=3*4` stores `12`.
8. Print how the associative array `declare -A ages=([asha]=20)` is defined.
9. Create `lib.sh` with a variable and a function and use both from your shell.
10. Run one command with `$PWD/tools` added to `PATH` **only for that command**.

**Level C: Challenge**
11. Write `in_dir DIR CMD...` that runs a command inside `DIR` without changing your folder.
12. Write `calc.sh` with a main guard: running it prints `5`, sourcing it only defines `add`.
13. Write `path_prepend DIR` that adds DIR to the front of `PATH` **only if** it is not already there.
14. Write `fetch_len URL_OR_FILE` style function that captures `wc -c < "$1"` and reports a failure message when the command fails (use the two-line form so the status is real).
15. Write two functions where `inner` accidentally changes `outer`'s `local` variable. Then fix it.
16. (Think!) Why can you not activate a Python virtual environment with `./venv/bin/activate`?
17. (Think!) Why is `$$` the same inside `( )` while `$BASHPID` changes?
18. (Think!) A script works in your terminal but "command not found" under cron. Why?
19. 🐍 Python bridge: show how `os.chdir`, `os.environ`, and `subprocess.run(env=...)` map to `cd`, `export`, and `VAR=x cmd`.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
( cd /tmp ); pwd            # still your folder

# 2
x=1; ( x=5 ); echo "$x"     # 1

# 3
export COLOR=blue
bash -c 'echo "$COLOR"'     # blue

# 4
GREETING=hi bash -c 'echo "$GREETING"'    # hi
echo "[${GREETING:-}]"                     # []

# 5
total=0
while read -r n; do total=$(( total + n )); done < <(printf '%s\n' 1 2 3)
echo "$total"               # 6

# 6
readonly LIMIT=10
( LIMIT=20 )                # error printed, your shell survives
echo "$LIMIT"               # 10

# 7
declare -i a
a="3*4"
echo "$a"                   # 12

# 8
declare -A ages=([asha]=20)
declare -p ages             # declare -A ages=([asha]="20" )

# 9
cat > lib.sh << 'EOF'
NAME=Asha
hello() { echo "Hello, $NAME"; }
EOF
source ./lib.sh
hello                       # Hello, Asha

# 10
mkdir -p tools
printf '#!/usr/bin/env bash\necho ran-tool\n' > tools/mytool; chmod +x tools/mytool
PATH="$PWD/tools:$PATH" mytool     # ran-tool
command -v mytool || echo "not on PATH afterwards"

# 11
in_dir() {
    local dir=$1; shift
    ( cd "$dir" && "$@" )
}
in_dir /tmp pwd             # /tmp
pwd                         # your folder, unchanged

# 12
cat > calc.sh << 'EOF'
#!/usr/bin/env bash
add() { echo $(( $1 + $2 )); }
main() { add 2 3; }
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
EOF
bash calc.sh                # 5
source ./calc.sh; add 10 20 # 30 (main did not run)

# 13
path_prepend() {
    case ":$PATH:" in
        *":$1:"*) ;;                      # already there
        *) PATH="$1:$PATH" ;;
    esac
}
path_prepend /opt/x; path_prepend /opt/x
echo "$PATH" | tr ':' '\n' | grep -c '^/opt/x$'     # 1

# 14
size_of() {
    local n
    n=$(wc -c < "$1") || { echo "cannot read $1" >&2; return 1; }
    echo "$n"
}
size_of /etc/hostname
size_of /nonexistent || echo "reported the failure"

# 15
outer() { local i="outer"; inner; echo "outer sees i=$i"; }
inner() { i="changed by inner"; }          # no local → changes outer's i
outer                                       # outer sees i=changed by inner
inner() { local i="inner's own"; }          # fix: local
outer                                       # outer sees i=outer

# 16
# A script runs in a CHILD process. activate must change YOUR shell's PATH and
# prompt, and a child can never change its parent. So it must be sourced.

# 17
# $$ is fixed when the main shell starts and is copied into subshells. $BASHPID
# asks the system for the PID of the process running right now.

# 18
# cron starts a non-interactive shell with a tiny environment (PATH is often just
# /usr/bin:/bin) and none of your .bashrc settings. Set PATH at the top of the script.

# 19
# os.chdir(d)                      → cd d        (use ( cd d && ... ) to undo automatically)
# os.environ["X"] = "1"            → export X=1
# subprocess.run(c, env={**os.environ, "V": "x"})   → V=x c
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| variable empty after a `while read` loop | pipe made it a subshell | `done < <(cmd)` |
| `cd` in a function changes my folder | no isolation | `( cd dir && ... )` |
| child program does not see my variable | not exported | `export VAR` |
| `readonly variable` error | tried to change a constant | pick another name, or do not mark it readonly |
| `command not found` only in cron | tiny `PATH` | set `PATH` in the script |
| function changes the caller's variable | dynamic scope | declare working variables `local` |
| `local x=$(cmd)` ignores failure | `local` hides the status | `local x; x=$(cmd)` |
| `source` ran `main` unexpectedly | no main guard | add the `BASH_SOURCE` check |
| `set -e` did nothing in my block | used with `\|\|` or `if` | check status explicitly |
| `exit` closed my terminal | `exit` in sourced file | use `return` |

---

## 💡 Habits of pro coders

1. **Use `( )`** whenever a block changes `cd`, `umask`, `IFS`, or shell options.
2. **Declare every function variable `local`**, on its own line when assigned from `$( )`.
3. **Use `< <(cmd)`** for loops that must set variables.
4. **Export only what children need**, and prefer `VAR=x cmd` for one-offs.
5. **Add a main guard** to every script that has testable functions.
6. **Set `PATH` explicitly** in scripts run by cron, systemd, or CI.
7. **Use `declare -p`** to debug a variable instead of guessing.

## 📚 Extra resources

- **`man bash`**, search `SUBSHELL`, `ENVIRONMENT`, `declare`, `INVOCATION`
- **mywiki.wooledge.org/SubShell**
- **mywiki.wooledge.org/BashFAQ/024** (variables lost in pipelines)
- **mywiki.wooledge.org/BashFAQ/105** (why `set -e` is not what you expect)
- **shellcheck.net/wiki/SC2155** and **SC2030/SC2031**

## 🧠 Self-check

1. Name four syntaxes that run in a subshell.
2. When do you choose `( )` and when `{ }`?
3. Why does `cmd | while read x; do v=...; done` lose `v`, and what are two fixes?
4. What is the difference between a shell variable and an environment variable?
5. Why does `local out=$(false); echo $?` print `0`?
6. What does the main guard do and why is it useful for tests?

## ➡️ Next: Lesson 29 — Advanced Functions (namerefs, callbacks, recursion, `FUNCNAME`, libraries)
