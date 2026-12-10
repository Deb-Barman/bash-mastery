# Lesson 30 — Signals, Traps & Clean Shutdown

**Level 7 · Shell Internals · Time: ~85 minutes**

---

## 🎯 What you will learn

- What **signals** are, the important ones, and the exit codes they produce
- `trap`: run your code when a signal or event happens
- The **`EXIT` trap** as Bash's `finally`, with `mktemp` for temp files that always get cleaned up
- Handling `INT` and `TERM` for a **graceful shutdown**
- The **`ERR` trap** with `set -E` and a real **stack trace**
- `PIPESTATUS` and `pipefail`
- The `DEBUG` and `RETURN` traps (a built-in tracer)
- Why a trap can be **delayed**, and the `sleep & wait` fix
- Killing child processes, `kill -0`, TERM-then-KILL, and `timeout`

> A professional script **never leaves a mess**: no stray temp files, no orphaned background processes, no half-written output. Traps are how you promise that.

---

## 1. Signals

A **signal** is a small message the operating system sends to a process. Most can be **caught** (you decide what to do); two cannot.

| Name | Number | Typical cause | Can you catch it? |
|------|--------|---------------|-------------------|
| `HUP` | 1 | terminal closed | yes |
| `INT` | 2 | **Ctrl+C** | yes |
| `QUIT` | 3 | Ctrl+\ | yes |
| `KILL` | 9 | `kill -9` | **no**, instant death |
| `USR1` `USR2` | 10, 12 | your own use ("report", "reload") | yes |
| `PIPE` | 13 | writing to a closed pipe | yes |
| `TERM` | 15 | **default of `kill`**, "please stop" | yes |
| `STOP` | 19 | Ctrl+Z pause (`STOP` cannot be caught) | no |
| `CONT` | 18 | resume | yes |

```bash
kill -l                  # list all signals
kill -l 15               # TERM
kill PID                 # sends TERM (polite)
kill -INT PID            # like Ctrl+C
kill -KILL PID           # last resort
kill -0 PID              # sends nothing: tests if the process exists
kill -TERM -- -PGID      # a whole process group
```

### Exit codes of killed programs

A process killed by signal **N** ends with status **128 + N**: `130` is Ctrl+C (2), `143` is TERM (15), `137` is KILL (9). Seeing 137 in logs usually means "killed, often out of memory".

### `kill -0` and zombies

`kill -0 PID` succeeds if the process exists, but a **zombie** (finished, not yet collected by its parent) still "exists". For a strict check, also look at its state:

```bash
is_running() {
    local state
    kill -0 "$1" 2> /dev/null || return 1
    state=$(ps -o stat= -p "$1" 2> /dev/null) || return 1
    [[ $state != Z* ]]
}
```

> 🐍 **Python bridge:** `signal.signal(signal.SIGTERM, handler)` ↔ `trap handler TERM`. `KeyboardInterrupt` is just SIGINT. `os.kill(pid, 0)` ↔ `kill -0`.

---

## 2. `trap` basics

```bash
trap 'commands' SIGNAL...      # run commands when SIGNAL arrives
trap -p                        # print current traps
trap - SIGNAL                  # restore the default
trap '' SIGNAL                 # IGNORE the signal
```

Besides real signals, Bash has four **pseudo-signals**:

| Name | Fires when |
|------|-----------|
| `EXIT` | the shell **exits**, for any reason (end, `exit`, error under `set -e`, `TERM`, `HUP`) |
| `ERR` | a command fails (with the same rules as `set -e`) |
| `DEBUG` | **before every** simple command |
| `RETURN` | a function (or sourced file) returns |

Rules to remember:

- A new `trap` for the same signal **replaces** the old one.
- `EXIT` does **not** run on `kill -9`. Nothing can run then.
- **Subshells reset traps**: a signal that your main script catches kills a subshell that receives it.
- Put the handler in a **function** so the `trap` line stays short and readable.

---

## 3. `EXIT` = `finally`, with `mktemp`

```bash
tmp=$(mktemp -d)                      # private folder, mode 700, unpredictable name
trap 'rm -rf -- "$tmp"' EXIT          # always removed, even on error or Ctrl+C
echo "work" > "$tmp/data.txt"
```

Why `mktemp`? A fixed name like `/tmp/myscript.tmp` (or `/tmp/x.$$`) can be **guessed** by an attacker or **collide** with another run. `mktemp` creates a unique, private file or folder:

| Command | Result |
|---------|--------|
| `mktemp` | a new empty file in `$TMPDIR` (or `/tmp`) |
| `mktemp -d` | a new folder |
| `mktemp /path/report.XXXXXX` | template, the `X`s become random characters |
| `mktemp -p DIR` | create inside `DIR` |

Always set the trap **immediately after** creating the thing it cleans, and quote the variable.

The `EXIT` trap sees `$?`, the status the script is exiting with. Capture it first if you run commands in the handler:

```bash
cleanup() {
    local code=$?
    rm -rf -- "$tmp"
    exit "$code"
}
trap cleanup EXIT
```

> 🐍 **Python bridge:** `EXIT` trap ↔ `try: ... finally:` or `atexit.register(...)`. `mktemp -d` ↔ `tempfile.mkdtemp()`; `trap ... EXIT` ↔ `with tempfile.TemporaryDirectory() as tmp:`.

---

## 4. Graceful shutdown: `INT` and `TERM`

When Ctrl+C or `kill` arrives, a well-behaved script stops its work, cleans up, and exits.

```bash
cleanup() { echo "cleaning up..."; rm -rf -- "$tmp"; }
trap cleanup EXIT              # runs on every exit path
trap 'exit 130' INT            # Ctrl+C: exit with the standard code → EXIT trap runs
trap 'exit 143' TERM           # kill:   exit with the standard code → EXIT trap runs
```

Notice the pattern: the **signal handlers only call `exit`**, and all the real cleanup lives in **one** `EXIT` handler. That way cleanup runs exactly once, whatever the reason for leaving.

Another pattern, for long-running workers: set a flag and let the loop finish its current item.

```bash
stop=0
trap 'stop=1' INT TERM
while (( ! stop )); do
    process_one_item
done
echo "stopped cleanly"
```

---

## 5. Traps wait for the foreground command

Bash runs a trap only **after the current foreground command finishes**. If your script is inside `sleep 60`, a `TERM` handler waits up to 60 seconds!

```bash
trap 'echo bye; exit' TERM
sleep 60                 # ❌ handler is delayed until sleep ends
sleep 60 & wait $!       # ✅ wait is interrupted at once, handler runs now
```

`wait` is a Bash built-in that returns **immediately** when a trapped signal arrives. So run slow commands in the background and `wait` for them. The same trick works for any long external command: `long_cmd & wait $!`.

---

## 6. `ERR` trap and stack traces

```bash
set -Eeuo pipefail
on_error() {
    local code=$? i
    echo "ERROR: '$BASH_COMMAND' failed with status $code" >&2
    for (( i = 1; i < ${#FUNCNAME[@]}; i++ )); do
        echo "  at ${FUNCNAME[i]}() line ${BASH_LINENO[i-1]} (${BASH_SOURCE[i]})" >&2
    done
}
trap on_error ERR
```

| Piece | Why |
|-------|-----|
| `set -E` (errtrace) | without it functions, subshells and command substitutions **do not inherit** the `ERR` trap |
| `$BASH_COMMAND` | the command that was running when the trap fired |
| `$LINENO` | current line number |
| `FUNCNAME` `BASH_LINENO` `BASH_SOURCE` | the call stack (Lesson 29) |
| `set -e` | makes the failure also **stop** the script after the trap |
| `set -u` | unset variables are errors |
| `set -o pipefail` | a pipeline fails if **any** part fails |

Same rule as `set -e`: the `ERR` trap does **not** fire for a command whose failure is tested (`if cmd`, `cmd || ...`, `cmd && ...`, `! cmd`). Do not wrap a whole function in `|| true` and expect the trap inside it.

> 🐍 **Python bridge:** the `ERR` trap with a stack trace is Python's **uncaught exception traceback**. `set -e` is like letting exceptions propagate instead of catching them everywhere.

---

## 7. `PIPESTATUS` and `pipefail`

A pipeline's status is normally the **last** command's status, hiding earlier failures. `PIPESTATUS` is an array with **every** status from the most recent pipeline:

```bash
false | true | false
echo "${PIPESTATUS[@]}"        # 1 0 1
false | true; echo $?          # 0   ← the failure is hidden
set -o pipefail
false | true; echo $?          # 1   ← now any failure counts
```

- Read `PIPESTATUS` **immediately**: the very next command overwrites it. Copy it first: `rc=("${PIPESTATUS[@]}")`.
- `grep` returns `1` for "no match", which is not an error. With `pipefail` + `set -e`, `grep ... | wc -l` can kill your script. Use `{ grep ... || true; } | wc -l`.
- Common idiom: `cmd 2>&1 | tee log.txt; exit "${PIPESTATUS[0]}"` keeps the real status of `cmd`.

---

## 8. `DEBUG` and `RETURN` traps

`DEBUG` runs **before each command**, with `$BASH_COMMAND` holding the command about to run. It is a free tracer or step debugger:

```bash
trap 'echo "about to run: $BASH_COMMAND"' DEBUG
x=1
y=$(( x + 1 ))
trap - DEBUG
```

Uses: trace a section of a script, count commands, pause between steps (`read -p "next? "`), measure what is slow.

`RETURN` fires when a function ends. Functions only inherit it with `set -T` (functrace) or when the trap is set **inside** the function:

```bash
timed_fn() {
    trap 'echo "leaving timed_fn"; trap - RETURN' RETURN
    echo "inside"
}
```

Remove it with `trap - RETURN` inside the handler, or it stays active for later functions.

---

## 9. Children, process groups, and stopping politely

Background processes you start are **not** stopped automatically when your script ends. Track and clean them:

```bash
trap 'kill $(jobs -p) 2> /dev/null' EXIT   # kill every background job of this shell
long_task & pids+=($!)                      # remember PIDs yourself, if you prefer
wait                                        # wait for all
wait -n                                     # (Bash 4.3+) wait for the FIRST one to finish
```

Stop a process in **two stages**: ask, wait, then force.

```bash
stop_gracefully() {
    local pid=$1 limit=${2:-5}
    kill -TERM "$pid" 2> /dev/null
    for (( i = 0; i < limit * 10; i++ )); do
        is_running "$pid" || return 0
        sleep 0.1
    done
    kill -KILL "$pid" 2> /dev/null
}
```

`SIGKILL` gives the process **no chance** to remove its temp files, flush buffers, or release locks, so it is the last step, not the first.

### `timeout`: a deadline for any command

```bash
timeout 30 ./slow_task.sh        # sends TERM after 30 s
timeout -k 5 30 ./slow_task.sh   # ... and KILL 5 s later if it ignores TERM
echo $?                          # 124 = timed out, otherwise the command's own status
```

### Other signal tools

| Tool | Use |
|------|-----|
| `kill -USR1 PID` | ask a script to print status or reload config (it has `trap '...' USR1`) |
| `pkill -f pattern` / `pgrep -f pattern` | find or signal by name (careful: patterns match the whole command line, including yours) |
| `nohup cmd &` | ignore `HUP` so it survives closing the terminal |
| `setsid cmd` | start in a new session / process group |
| `disown` | remove a job from the shell's table so it is not killed or reported |
| `flock -n file cmd` | allow only one copy at a time (lock is released automatically on exit) |

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| temp file named `/tmp/mine.$$` | guessable, race conditions | `mktemp` |
| cleanup only at the end of the script | skipped on error or Ctrl+C | `trap ... EXIT` right after creating the resource |
| `trap` on `INT` that does not `exit` | Ctrl+C no longer stops the script | handler must `exit` (or set a flag the loop checks) |
| handler cleans up **and** `EXIT` cleans up | cleanup runs twice | signals call `exit`; one `EXIT` handler |
| long foreground command | trap delayed until it ends | `cmd & wait $!` |
| `ERR` trap silent inside functions | no `set -E` | `set -E` |
| `cmd \|\| true` around code with an `ERR` trap | trap and `set -e` disabled inside | check explicitly |
| reading `$?` after another command | wrong status | save it first: `local code=$?` |
| `PIPESTATUS` read late | overwritten by the next command | copy immediately |
| `grep` + `pipefail` + `set -e` | "no match" kills the script | `{ grep ... \|\| true; }` |
| `kill -9` first | no cleanup, locks and temp files left | TERM, wait, then KILL |
| `kill -0` says "alive" for a finished child | zombie | check `ps -o stat=` for `Z` |
| `pkill -f name` matches your own command line | kills the wrong process | use PID files or exact `pgrep -x` |
| background jobs outlive the script | orphans, locked ports | `trap 'kill $(jobs -p)' EXIT` |
| trap set in the main script expected inside `( )` | subshells reset traps | set the trap inside the subshell |
| `trap 'cmd "$var"'` with double quotes | `$var` expanded **now**, not later | single quotes so it expands when the trap fires |

---

## ✅ Summary

- Signals are messages; `TERM` is the polite default, `KILL` cannot be caught; killed programs exit with `128 + N`
- `trap 'cmd' SIGNAL` runs code on an event; `trap - SIGNAL` resets; `trap '' SIGNAL` ignores
- Pseudo-signals: **`EXIT`** (always runs), **`ERR`**, **`DEBUG`**, **`RETURN`**
- **`EXIT` + `mktemp`** guarantees cleanup; signal handlers just call `exit` so the `EXIT` handler runs once
- A trap waits for the foreground command, so run slow commands as `cmd & wait $!`
- `set -E` + `ERR` trap + `FUNCNAME` gives a real stack trace; `PIPESTATUS` and `pipefail` expose hidden pipeline failures
- Clean up children with `jobs -p`; stop with TERM, wait, then KILL; use `timeout` for deadlines
- `kill -0` tests existence (zombies included, so check `ps -o stat=`)

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**. After Lesson 30 you finish **Level 7** and move on to **Level 8: Data & Text Wizardry**, starting with `sed`.
