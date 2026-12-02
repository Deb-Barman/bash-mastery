# Lesson 28 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Safe: everything happens in `~/bash-practice/lesson28-demo`, deleted at the end. Needs Bash 4.2+. On the first line after `cd` the script saves `START_DIR=$PWD` so it can come back after the `source` test changes the folder. The line `# shellcheck disable=...` silences warnings that are **intentional** here, because this lesson demonstrates the traps.

---

## Part 1: a subshell is a copy

```bash
x=1
( x=99; cd sub || exit 1; echo "inside ..." )
echo "outside ..."
```

Inside: `x=99` and the folder is `sub`. Outside: `x=1` and the folder is the demo folder again. Both the variable and the current directory were changes to a **copy**.

---

## Part 2: who am I?

| Test | Result | Meaning |
|------|--------|---------|
| `$$` inside `$( )` equals the parent `$$` | yes | `$$` is frozen at the main script's PID |
| `$BASHPID` inside `$( )` differs from the parent | yes | `$BASHPID` is the **real** current process |
| `BASH_SUBSHELL` at top level | `0` | the main shell |
| inside `( )` | `1` | one level deep |
| inside `$( )` | `1` | command substitution is also a subshell |
| inside `$( ( ) )` | `2` | nesting adds up |

---

## Part 3: `( )` versus `{ }`

- `( y=2 )` → `y` stays `1`; `{ y=3; }` → `y` becomes `3`.
- `{ echo A; echo B; } > group.txt` sends both commands through **one** redirect: `group.txt` has 2 lines.
- `( umask 077; touch private.txt )` creates a file with mode **600**; the next `touch normal.txt` is back to the usual **644**. The `stat -c %a ... || stat -f %Lp` pair works on both Linux and macOS.
- `( set -e; false; echo ... )` stops at `false` and the status of the subshell is `1`, while the script keeps running.
- The same block followed by `|| true` **prints the line anyway**: `set -e` is ignored when the subshell is part of an `||` list. This is one of the most surprising rules in Bash.
- `( IFS=,; set -- a b c; echo "$*" )` joins with commas, and `IFS` is back to normal afterwards.

---

## Part 4: the pipeline trap

| Version | `count` | Why |
|---------|---------|-----|
| `printf ... \| while read` | `0` | the loop is a subshell |
| `while ...; done < <(printf ...)` | `3` | process substitution keeps the loop in your shell |
| `while ...; done <<< "$(printf ...)"` | `3` | here-string, the output is captured first |
| `shopt -s lastpipe` then the pipe | `3` | the last pipe segment runs in your shell (scripts only) |

The script turns `lastpipe` on, tests, and turns it off again with `shopt -u` so it does not affect later parts.

---

## Part 5: export and the environment

`plain` is a shell variable and `shared` is exported. A child `bash -c '...'` prints `<unset> | exported`: it inherits only the environment.

| Line | Result |
|------|--------|
| `V=once bash -c 'echo $V'` | `once`, and `V` is **empty** in the parent afterwards (one-shot) |
| `env -i bash -c '...'` | `HOME=[]` (an empty environment) |
| `env -u shared bash -c '...'` | `<unset>` |
| `bash -c 'shared=changed-in-child'` | the parent still sees `exported` |
| `declare -p shared` | starts with `declare -x`: the `-x` flag means exported |

---

## Part 6: `declare`

- `declare -i num=5; num="num + 10"` → `15` (the text is evaluated as math because of `-i`)
- `declare -u shout="loud"` → `LOUD`; `declare -l quiet="QUIET"` → `quiet`
- `declare -r PI=3.14159` then `( PI=3 )` → `readonly variable` error (run in a subshell so it cannot stop the script; `sed` prefixes the message)
- `declare -p list` and `declare -p map` print the exact definition of an indexed and an associative array
- `declare -g from_function=...` inside a function creates a **global** that is visible afterwards

---

## Part 7: dynamic scope

`inner_fn` just prints `$level`. `outer_fn` makes its own `local level` and then calls `inner_fn`.

- called from `outer_fn` → `outer's local` (it sees the caller's local)
- called from the top level → `global`

In Python the answer would always be `global`.

---

## Part 8: source versus run

`lib.sh` sets `LIB_LOADED=yes`, defines `greet()`, and does `cd /tmp`.

| How | `LIB_LOADED` | folder afterwards |
|-----|--------------|-------------------|
| `bash lib.sh` | `<unset>` | unchanged (all effects stayed in the child) |
| `source ./lib.sh` | `yes` | `tmp` (the `cd` happened in **your** shell), and `greet Asha` works |

The script then does `cd "$START_DIR"` to come back. `tool.sh` has the **main guard**:

- run as a program → prints `tool.sh ran as a program: 5`
- sourced → only `add` is defined, so `add 40 2` gives `42` and `main` did **not** run

---

## Part 9: the `local x=$(cmd)` trap

`bad()` uses `local out=$(false)` and prints `0`: the status of `local`, not of `false`. `good()` declares first and assigns on the next line and prints `1`, the real status.

---

## Part 10: PATH

1. `mytool` is not found yet (`command -v` reports `not found`).
2. `PATH="$PWD/mybin:$PATH"` puts our folder first, and `mytool` now runs.
3. The script then adds `mybin` twice more (3 entries) and `dedupe_path` removes duplicates with an associative array `seen` and `IFS=:` to split `$PATH`. The count goes `3 -> 1`.
4. `LC_ALL=C sort` returns `A B a b`: byte order puts uppercase first, on every machine.

`local IFS=:` inside `dedupe_path` makes the splitting change **temporary**, restored when the function ends. This is the function-level version of `( IFS=:; ... )`.

---

## 🧪 Experiments

1. In Part 1, change `( ... )` to `{ ...; }` and see what changes in `x` and `pwd`.
2. Run `echo $$ $BASHPID; ( echo $$ $BASHPID )` in your terminal.
3. Replace `export shared=...` by plain `shared=...` and check what the child sees.
4. Add `-x` to `declare -i num` to make it exported, and test with `env | grep num`.
5. Write two functions where the inner one changes the caller's local variable, then fix it.
6. Add a line `echo "sourced!"` at the top level of `tool.sh` and watch when it prints.
7. Print `$PATH` one entry per line with `tr ':' '\n'` and look for empty entries.
8. 🐍 Write a Python script that calls `os.chdir()` inside a function and shows that the effect lasts. Then do the same in Bash with and without `( )`.

---

## ✅ New words in this file

`( )` `{ }` `$( )` · `$$` `$BASHPID` `$BASH_SUBSHELL` · `shopt -s lastpipe` · `export` · `env -i` `env -u` `printenv` · `VAR=x cmd` · `declare -i -u -l -r -a -A -g -x -p` · `readonly` · `local` · `source` `.` · `BASH_SOURCE` · `command -v` · `PATH` · `LC_ALL=C` · `umask` · `stat -c %a`
