# Lesson 30 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **5 seconds**. Safe: everything happens in `~/bash-practice/lesson30-demo`. Every background process the script starts is stopped before it ends. Needs Bash 4.4+ and the `timeout` command.

---

## The safety net at the top

```bash
final_cleanup() {
    local pids
    pids=$(jobs -p)
    [[ -n $pids ]] && kill $pids 2> /dev/null
    cd "$HOME" || true
    rm -rf -- "$DEMO"
}
trap final_cleanup EXIT
```

This is the lesson in miniature. Whatever happens (an error, Ctrl+C, `exit`), the demo folder is removed and leftover background jobs are stopped. The last lines of the script run the same cleanup by hand and then call `trap - EXIT` to disarm it.

---

## Part 1: signals and exit codes

| Line | Result | Meaning |
|------|--------|---------|
| `kill -l INT / TERM / KILL` | `2 / 15 / 9` | names to numbers |
| `kill -l 1 / 10 / 15` | `HUP / USR1 / TERM` | numbers to names |
| a process that sends itself TERM | `143` | 128 + 15 |
| a process that sends itself INT | `130` | 128 + 2 |
| `kill -0 $sleeper` on a running `sleep` | `alive` | nothing is sent, existence is tested |
| after `kill` and `wait` | `gone` | |

`is_running()` also checks `ps -o stat=` and rejects state `Z` (zombie). On some systems (including containers where nobody collects orphans) a killed child stays a zombie, and plain `kill -0` would keep saying "alive".

---

## Part 2: the `EXIT` trap

| Test | What you see |
|------|--------------|
| `trap '...' EXIT` then `exit 3` | `cleanup ran (status was 3)`: the trap sees the exit status in `$?` |
| `set -e; false` inside a subshell | the trap still runs after the failure |
| two `trap ... EXIT` lines in a row | only `second handler replaced it` prints: a new trap **replaces** the old one |

Each test runs in its own subshell `( ... )`, so its `EXIT` trap fires when the subshell ends, not when the demo ends.

---

## Part 3: `mktemp` + trap

`export TMPDIR="$DEMO"` points `mktemp` at the demo folder so nothing leaks outside. Inside the subshell:

```bash
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
```

- the folder exists and its mode is `700` (only you can enter it)
- the subshell saves the path to a file, ends, and the trap removes the folder: afterwards the script reports `removed by trap`
- `mktemp "$DEMO/report.XXXXXX"` shows the template form: the six `X` become random characters (the script prints the name with the `X`s put back so the output is the same every time)

Single quotes around the trap command mean `$tmp` is read **when the trap fires**.

---

## Part 4: handling `TERM`

The script writes `worker.sh`:

```bash
trap 'echo "worker: got TERM, shutting down"; exit 0' TERM
trap cleanup EXIT
echo ready
while true; do sleep 0.2; done
```

It starts the worker in the background, waits until `ready` appears in its output (never with a fixed guess like `sleep 1`), then sends `TERM`. The worker output shows the handler **and** the `EXIT` cleanup, in that order, and the exit status is `0`. This is the pattern from the lesson: the signal handler only calls `exit`, and the `EXIT` handler does the cleaning.

---

## Part 5: traps wait for the foreground command

Two tiny scripts are generated and killed as soon as they say `ready`:

| Body | Result |
|------|--------|
| `sleep 2` | `waited for sleep to finish`: the `TERM` handler could not run until `sleep` ended |
| `sleep 2 & wait $!` | `reacted at once`: `wait` is interrupted by the trapped signal |

The script measures the time with `$EPOCHREALTIME` (seconds with microseconds, Bash 5+). `${EPOCHREALTIME/./}` removes the dot to get microseconds as an integer, and dividing by 1000 gives milliseconds. The verdict compares it to 1000 ms.

---

## Part 6: `ERR` trap with a stack trace

```bash
set -Eeuo pipefail
trap on_error ERR
step_two() { false; }
step_one() { step_two; }
step_one
```

Output:

```
ERR trap: 'false' failed with status 1
call chain: step_two step_one main
```

`$BASH_COMMAND` names the failing command; `FUNCNAME` gives the chain. The `-E` in `set -Eeuo pipefail` is what lets the trap fire **inside functions**. Because `set -e` is also on, the subshell stops right after the trap and `never printed` does not appear; the script then prints the subshell's status `1`.

The subshell is **not** followed by `|| true`, because `||` would switch off both `set -e` and the `ERR` trap inside it (this surprised us in Lesson 28 as well).

---

## Part 7: `PIPESTATUS`

| Pipeline | `PIPESTATUS` or `$?` |
|----------|---------------------|
| `false \| true \| false` | `1 0 1` |
| `true \| true \| true` | `0 0 0` |
| `false \| true`, plain `$?` | `0` (the failure is hidden) |
| same with `set -o pipefail` | `1` |
| `grep -q nothing-here /etc/hostname \| cat` | `PIPESTATUS[0]` is `1`: "no match", not a crash |

The script turns `pipefail` on, tests, and turns it off again so later parts behave normally.

---

## Part 8: `DEBUG` and `RETURN`

With `trap 'echo "DEBUG: $BASH_COMMAND"' DEBUG` the three commands print as they are about to run:

```
DEBUG: x=1
DEBUG: y=$(( x + 1 ))
DEBUG: trap - DEBUG
```

(The last line is the command that removes the trap, so it is traced itself.)

For `RETURN`, `set -T` lets functions inherit the trap, and the handler removes itself with `trap - RETURN`: the output is `inside timed_fn`, `leaving timed_fn`, `after timed_fn`.

---

## Part 9: USR1 as a status signal

```bash
trap 'got=$(( got + 1 ))' USR1
kill -USR1 $$
kill -USR1 $$
```

`$$` is the script itself. The handler runs between commands, so the counter reaches `2`. Real scripts use `USR1` to print progress or reload their configuration on request: `kill -USR1 $(cat app.pid)`.

---

## Part 10: children must not outlive the parent

A subshell starts two `sleep 30` jobs and has `trap 'kill $(jobs -p) 2> /dev/null' EXIT`. After the subshell ends, `is_running` reports **0** of them alive. Without the trap both would keep running for 30 seconds.

---

## Part 11: TERM first, KILL only if needed

`stop_gracefully PID SECONDS` sends `TERM`, checks every 0.1 s, and only then sends `KILL`.

| Target | Result |
|--------|--------|
| a plain `sleep 30` | `exited after TERM` |
| `bash -c 'trap "" TERM; ...'` (ignores TERM) | `needed KILL` |

`disown` removes the stubborn process from the shell's job table so Bash does not print a `Killed` notice in the middle of the demo.

---

## Part 12: `timeout`

`timeout 0.5 sleep 5` stops after half a second and returns `124`. `timeout 2 true` returns the command's own status, `0`.

---

## 🧪 Experiments

1. Remove `trap 'echo ...; exit 0' TERM` from `worker.sh` and look at the exit status (`143`).
2. Replace `sleep 2 & wait $!` with `sleep 2` in your own script and measure the delay.
3. Remove `set -E` from Part 6 and watch the trap disappear.
4. Press **Ctrl+C** during Part 5 and see the `final_cleanup` trap remove the folder.
5. Write `with_tempdir CMD...` that creates a temp directory, runs the command inside it, and always removes it.
6. Add a `USR2` handler that prints the current time.
7. Make `stop_gracefully` also stop all **children** of the PID (`pkill -P`).
8. 🐍 Write the same `worker.sh` in Python with `signal.signal` and `try/finally` and compare.

---

## ✅ New words in this file

`trap` `trap -p` `trap - SIG` `trap '' SIG` · `EXIT` `ERR` `DEBUG` `RETURN` `INT` `TERM` `HUP` `KILL` `USR1` · `kill -l` `kill -0` `kill -TERM` · `$?` `$$` `$!` · `set -E -T -e -u -o pipefail` · `PIPESTATUS` · `BASH_COMMAND` · `jobs -p` `wait` `wait -n` `disown` · `mktemp` `mktemp -d` · `timeout` · `EPOCHREALTIME` · `ps -o stat=`
