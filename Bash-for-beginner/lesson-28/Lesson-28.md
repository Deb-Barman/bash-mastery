# Lesson 28 — Subshells, Scope & Environment

**Level 7 · Shell Internals · Time: ~75 minutes**

---

## 🎯 What you will learn

- What a **subshell** is and which syntax creates one
- `( )` versus `{ }`, and when to use each
- The **pipeline trap** (variables lost after `| while read`) and its three fixes
- Shell variables versus **environment** variables, and `export`
- `declare` attributes (`-i -r -u -l -a -A -g -x`) and `readonly`
- Why Bash scope is **dynamic**, and what `local` really does
- `source` versus running a script, and the **main guard**
- Safe `PATH` handling

> A child process gets a **copy** of its parent. It can change its copy, but it can never change the parent. That one sentence explains this whole lesson.

---

## 1. What is a subshell?

A subshell is a **child copy** of the current shell. It starts with the same variables, functions, and current folder, but whatever it changes is thrown away when it ends.

```bash
x=1
( x=99; cd /tmp; echo "inside: $x $PWD" )
echo "outside: $x $PWD"        # x is still 1, and you are still where you were
```

These all run in a subshell:

| Syntax | Example |
|--------|---------|
| `( commands )` | `( cd dir && make )` |
| `$( commands )` | `now=$(date)` |
| each side of a pipe | `cmd1 \| cmd2` |
| background jobs | `cmd &` |
| process substitution | `<( cmd )` |

Check where you are with `$BASH_SUBSHELL` (nesting level) and `$BASHPID` (the real current process). `$$` is **always the PID of the main script**, even inside subshells.

> 🐍 **Python bridge:** `os.chdir()` in Python changes the whole process. In Bash you can run `( cd dir && work )` and the `cd` vanishes afterwards, with no `try/finally` to undo it. A subshell is like `subprocess.run` with a copy of your variables.

---

## 2. `( )` versus `{ }`

| | `( list )` | `{ list; }` |
|--|-----------|-------------|
| Runs in | a **subshell** (copy) | the **current shell** |
| Variable changes | lost | kept |
| `cd`, `umask`, `set -e`, `IFS` changes | lost afterwards | stay |
| `exit` inside | leaves only the subshell | **exits the script** |
| Syntax | no `;` needed before `)` | needs `;` or newline before `}` and a space after `{` |

Use `( )` to **isolate**:

```bash
( cd build && make )                 # you stay in your folder
( umask 077; touch secret.txt )      # only this file gets mode 600
( IFS=,; set -- $line; echo "$2" )   # temporary IFS
( set -e; step1; step2 )             # strict mode for one block
```

Use `{ }` to **group** commands that share one redirection or one `||` branch:

```bash
{ echo "header"; sort data.txt; } > report.txt
cmd || { echo "failed" >&2; exit 1; }
```

### A `set -e` surprise

`set -e` is **ignored** inside anything that is part of a condition: the left side of `||` or `&&`, an `if` test, or a `!` command.

```bash
( set -e; false; echo "still printed" ) || true     # prints! the || disables -e inside
```

So do not rely on `set -e` inside a block that you chain with `||`. Check each important command yourself.

---

## 3. The pipeline trap

```bash
count=0
printf '%s\n' a b c | while read -r _; do (( count++ )); done
echo "$count"        # 0 ← the loop ran in a subshell, its count was thrown away
```

Three fixes:

```bash
# 1. process substitution (best, works everywhere in Bash)
while read -r _; do (( count++ )); done < <(printf '%s\n' a b c)

# 2. here-string (fine for small output)
while read -r _; do (( count++ )); done <<< "$(printf '%s\n' a b c)"

# 3. lastpipe (scripts only, not interactive shells)
shopt -s lastpipe
printf '%s\n' a b c | while read -r _; do (( count++ )); done
```

`lastpipe` makes the **last** part of a pipeline run in your shell. It works only when job control is off, which is the case in scripts but not in a terminal.

---

## 4. Shell variables versus environment variables

| Kind | Who sees it |
|------|-------------|
| **Shell variable** `name=value` | the current shell (and its subshells) only |
| **Environment variable** `export name=value` | the shell **and every program it starts** |

```bash
plain="not exported"
export shared="exported"
bash -c 'echo "${plain:-unset} | ${shared:-unset}"'    # unset | exported
```

| Tool | Use |
|------|-----|
| `export VAR` / `export VAR=value` | add to the environment |
| `VAR=value command` | set it for **that one command only** |
| `env` / `printenv` | list the environment |
| `printenv HOME` | print one variable |
| `env -i command` | run with an **empty** environment |
| `env -u VAR command` | run without one variable |
| `unset VAR` | remove the variable |

A child can **never** change its parent's variables: `bash -c 'shared=new'` leaves your `$shared` as it was.

> 🐍 **Python bridge:** `export X=1` ↔ `os.environ["X"] = "1"` (visible to children), `VAR=v cmd` ↔ `subprocess.run(cmd, env={**os.environ, "VAR": "v"})`, `env -i` ↔ `env={}`.

Important variables: `PATH` (where programs are found), `HOME`, `USER`, `PWD`/`OLDPWD`, `SHLVL` (shell nesting depth), `TMPDIR`, `TZ` (time zone), `LANG`/`LC_ALL` (language and sort order), `IFS`, `PS1`/`PS4` (prompts).

`LC_ALL=C sort` gives byte-order sorting (uppercase before lowercase) that is **fast and identical on every machine**. Use it in scripts when order must be predictable.

---

## 5. `declare`: variables with attributes

| Flag | Meaning | Example |
|------|---------|---------|
| `-i` | integer (assignments are evaluated as math) | `declare -i n=5; n="n+10"` → `15` |
| `-u` / `-l` | auto UPPER / lower case | `declare -u s=loud` → `LOUD` |
| `-r` | read-only (same as `readonly`) | `declare -r PI=3.14` |
| `-x` | exported (same as `export`) | `declare -x PATH` |
| `-a` | indexed array | `declare -a list=(a b)` |
| `-A` | associative array | `declare -A map=([k]=v)` |
| `-n` | nameref (Lesson 29) | `declare -n ref=other` |
| `-g` | **global**, even inside a function | `declare -g result=...` |
| `-p` | **print** how a variable is defined | `declare -p list` |

`declare -p name` is the best debugging tool for variables: it shows the type, flags, and exact value.

```bash
declare -r API_URL="https://example.com"
API_URL=x          # error: API_URL: readonly variable
```

Inside a function, `declare` and `local` both make **local** variables. Add `-g` to create a global.

---

## 6. Scope: Bash is dynamic

`local` hides a variable **for the function and everything it calls**:

```bash
level="global"
inner() { echo "$level"; }
outer() { local level="outer's local"; inner; }
outer        # prints: outer's local   ← inner sees the CALLER's local
inner        # prints: global
```

Python (and most languages) use **lexical** scope: `inner` would always see the global `level`. Bash uses **dynamic** scope: a variable lookup walks up the chain of callers.

Consequences:

- A function can read or change the caller's local variables by accident. **Prefix helper variables** (`_tmp`, `_i`) or declare every working variable `local`.
- It also means you can pass hidden "arguments" through local variables, but that makes code hard to follow. Prefer real arguments.

### The `local x=$(cmd)` trap

```bash
f() { local out=$(false); echo $?; }     # prints 0  ← local's status hides false
g() { local out; out=$(false); echo $?; }  # prints 1  ← the real status
```

`local` is itself a command and its status replaces the status of `$( )`. **Declare first, assign on the next line.** (ShellCheck warning SC2155.)

---

## 7. `source` versus running a script

| | `./script.sh` or `bash script.sh` | `source script.sh` or `. script.sh` |
|--|--------------------------------|-----------------------------------|
| Runs in | a **child** process | the **current** shell |
| Its variables, functions, `cd` | disappear afterwards | **stay** |
| Use for | programs | libraries, config files, activating environments |

```bash
source ./lib.sh          # now greet() and LIB_LOADED exist in your shell
```

That is exactly what `source venv/bin/activate` does: it must change **your** shell's `PATH`, so it cannot be run as a child.

### The main guard (Python's `if __name__ == "__main__"`)

```bash
#!/usr/bin/env bash
add() { echo $(( $1 + $2 )); }
main() { echo "result: $(add 2 3)"; }

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"            # only when run, not when sourced
fi
```

When the file is **run**, `BASH_SOURCE[0]` equals `$0`. When it is **sourced**, `$0` is the caller and they differ. This lets one file be both a program and a library of functions that tests can `source`.

> 🐍 **Python bridge:** `source lib.sh` ↔ `import lib` (but into the *same namespace*, with no prefix), and the main guard is the same idea as `if __name__ == "__main__":`.

---

## 8. Handling `PATH` safely

```bash
PATH="$HOME/bin:$PATH"          # prepend: your tools win
PATH="$PATH:/opt/tool/bin"      # append: system tools win
```

Rules:

- **Never** put `.` or an empty entry (`::` or a leading/trailing `:`) in `PATH`: it means "the current folder" and lets a stray file hijack a command.
- Remove duplicates when your startup files run twice (see `dedupe_path` in `Code.sh`).
- In a security-sensitive script, set it yourself at the top: `PATH=/usr/local/bin:/usr/bin:/bin`.
- `command -v tool` tells you if (and where) a program is found, without running it.

### Where do variables get set at startup?

| File | When read |
|------|-----------|
| `~/.bash_profile` (or `~/.profile`) | **login** shells (SSH, console) |
| `~/.bashrc` | **interactive non-login** shells (new terminal window) |
| neither | scripts run with `bash script.sh` start clean (they inherit only the **environment**, not your aliases or unexported variables) |

That is why a cron job or a script can behave differently from your terminal: it has a smaller `PATH` and none of your aliases.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `cmd \| while read ...; do x=...` | variable lost | `done < <(cmd)` |
| `cd dir` in a function without restoring | caller's folder changes | `( cd dir && ... )` |
| `exit` inside `{ }` or a function | leaves the whole script | use `return` in functions |
| `local x=$(cmd)` | hides failure | `local x; x=$(cmd)` |
| forgetting `export` | child programs do not see it | `export VAR` |
| `export` of a huge variable | slow process starts, "Argument list too long" | pass via a file |
| function overwrites caller's variable | dynamic scope | declare working variables `local` |
| `source` of an untrusted file | runs its code as you | only source files you control |
| `.` in `PATH` | command hijacking | remove it |
| `set -e` inside `\|\|` or `if` | silently ignored | check explicitly |
| `$$` inside a subshell | still the parent PID | `$BASHPID` |
| script works in terminal, not in cron | different environment | set `PATH` and variables in the script |

---

## ✅ Summary

- A **subshell** is a copy of the shell; its changes never reach the parent
- `( )` isolates `cd`, `umask`, `IFS`, `set`; `{ }` only groups in the current shell
- Every pipe segment, `$( )`, and `&` job is a subshell: use `< <(cmd)` to keep loop variables
- `export` puts a variable in the **environment** so children see it; `VAR=x cmd` is a one-shot
- `declare -p` shows a variable; `-i -u -l -r -a -A -g` change its behavior
- Bash scope is **dynamic**: functions see their caller's locals
- `local x; x=$(cmd)` on two lines keeps the real exit status
- `source` runs in your shell; the **main guard** lets a file be both a program and a library
- Keep `PATH` clean: no `.`, no empty entries, no duplicates

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
