# Lesson 30 — Resources

## 📋 Cheat Sheet

**Signals**

| Name | No. | Meaning | Catch? |
|------|-----|---------|--------|
| `HUP` | 1 | terminal closed / reload | yes |
| `INT` | 2 | Ctrl+C | yes |
| `QUIT` | 3 | Ctrl+\ | yes |
| `KILL` | 9 | forced kill | **no** |
| `USR1` `USR2` | 10 `12` | yours to define | yes |
| `PIPE` | 13 | closed pipe | yes |
| `TERM` | 15 | polite stop (default of `kill`) | yes |
| `STOP` `CONT` | 19 `18` | pause / resume | STOP **no** |

Exit status of a signal death = **128 + number** (`130` Ctrl+C, `143` TERM, `137` KILL).

**trap**

| Syntax | Meaning |
|--------|---------|
| `trap 'cmd' SIG ...` | run `cmd` on `SIG` |
| `trap - SIG` | reset to default |
| `trap '' SIG` | ignore |
| `trap -p` | list traps |
| `EXIT` | on any exit (not on `KILL`) |
| `ERR` | on a failing command (needs `set -E` inside functions) |
| `DEBUG` | before every command (`$BASH_COMMAND`) |
| `RETURN` | when a function returns (`set -T` to inherit) |

**The standard template**

```bash
#!/usr/bin/env bash
set -Eeuo pipefail
tmp=$(mktemp -d)
cleanup() { local code=$?; rm -rf -- "$tmp"; exit "$code"; }
on_error() {
    local code=$? i
    echo "ERROR: '$BASH_COMMAND' (status $code)" >&2
    for (( i = 1; i < ${#FUNCNAME[@]}; i++ )); do echo "  at ${FUNCNAME[i]}:${BASH_LINENO[i-1]}" >&2; done
}
trap cleanup EXIT
trap on_error ERR
trap 'exit 130' INT
trap 'exit 143' TERM
```

**Other tools**

| Tool | Use |
|------|-----|
| `kill -0 PID` | exists? (zombies too; check `ps -o stat=`) |
| `cmd & wait $!` | let a trap run **at once** during slow commands |
| `wait -n` | wait for the first background job |
| `trap 'kill $(jobs -p) 2>/dev/null' EXIT` | stop background jobs |
| `timeout -k 5 30 cmd` | deadline: TERM at 30 s, KILL at 35 s; status 124 on timeout |
| `PIPESTATUS` / `set -o pipefail` | every pipeline status / fail if any fails |
| `mktemp`, `mktemp -d`, `mktemp /dir/name.XXXXXX` | safe temp file / folder |
| `exec 9> lock; flock -n 9` | single instance |
| `nohup cmd &` · `disown` · `setsid cmd` | survive logout / forget a job / new session |

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex30 && cd ~/bash-practice/ex30
```

**Level A: Easy**
1. Print the **number** of `TERM` and the **name** of signal `2`.
2. Start `sleep 100 &`, stop it with `TERM`, and print its exit status with `wait`.
3. Write `bye.sh` that prints `bye` when it exits, however it exits (use a trap).
4. Create a temp file with `mktemp`, write a line to it, show it, then delete it.

**Level B: Medium**
5. Write a script that creates a temp **folder**, puts a file in it, and **always** removes it. Print whether the folder exists after the script's own work is done (hint: test from a second script, or from a subshell that has already ended).
6. Write `ctrlc.sh` that loops forever; on `Ctrl+C` it prints `interrupted`, runs an `EXIT` cleanup that prints `cleanup`, and exits with 130.
7. Run `ls /nonexistent | sort | wc -l` and show **which part failed** using `PIPESTATUS`.
8. Run `timeout 1 sleep 5` inside an `if`/`case` that reports `timed out` when the status is 124.
9. Make a counter that increases each time the script gets `USR1` (send it to yourself twice).
10. Show the difference between `sleep 2` and `sleep 2 & wait $!` for a script that has a `TERM` handler (measure how long the script takes to react).

**Level C: Challenge**
11. Write a `safe_script.sh` template: `set -Eeuo pipefail`, an `ERR` trap that prints a stack trace, an `EXIT` trap that removes a temp folder, and a function chain that fails on purpose.
12. Write `run_limited SECONDS CMD...` that uses `timeout -k 1` and prints a different message for status 124 (timed out), 137 (killed), and anything else.
13. Write a worker loop that processes items until it gets `TERM` or `INT`, finishes the **current** item, then prints `processed K items`.
14. Write `with_tempdir CMD...`: create a temp folder, run the command **inside** it, always remove the folder, and return the command's status.
15. Make a script that refuses to run twice at the same time using `flock -n` on a lock file.
16. (Think!) Why must an `INT` handler call `exit` (or set a flag the loop checks)?
17. (Think!) Why does `sleep 60 & wait $!` let a `TERM` handler run immediately, but plain `sleep 60` does not?
18. (Think!) Why does `( set -e; false; echo hi ) || true` still print `hi`?
19. (Think!) Why is `kill -9` a bad first choice?
20. 🐍 Python bridge: map `trap ... EXIT`, `trap ... INT`, `mktemp -d`, and `PIPESTATUS` to Python.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
kill -l TERM            # 15
kill -l 2               # INT

# 2
sleep 100 &
pid=$!
kill -TERM "$pid"
wait "$pid"; echo "status: $?"      # 143

# 3
cat > bye.sh << 'EOF'
#!/usr/bin/env bash
trap 'echo bye' EXIT
echo "working"
exit 2
EOF
bash bye.sh; echo "status: $?"      # working, bye, status: 2

# 4
f=$(mktemp)
echo "hello" > "$f"
cat "$f"
rm -f "$f"

# 5
cat > tmpdir.sh << 'EOF'
#!/usr/bin/env bash
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
echo "$tmp" > where.txt
echo "data" > "$tmp/file.txt"
ls "$tmp"
EOF
bash tmpdir.sh
[[ -e $(< where.txt) ]] && echo "still there" || echo "removed"      # removed

# 6
cat > ctrlc.sh << 'EOF'
#!/usr/bin/env bash
trap 'echo cleanup' EXIT
trap 'echo interrupted; exit 130' INT
echo "running (press Ctrl+C)"
while true; do sleep 0.5; done
EOF
# run:  bash ctrlc.sh     then press Ctrl+C; echo $? shows 130

# 7
ls /nonexistent 2> /dev/null | sort | wc -l
echo "${PIPESTATUS[@]}"            # 2 0 0  → the first command (ls) failed

# 8
timeout 1 sleep 5
case $? in
    124) echo "timed out" ;;
    0)   echo "finished" ;;
    *)   echo "failed" ;;
esac

# 9
got=0
trap 'got=$(( got + 1 ))' USR1
kill -USR1 $$; kill -USR1 $$
echo "got $got"                    # got 2

# 10
cat > nap.sh << 'EOF'
#!/usr/bin/env bash
trap 'exit 0' TERM
echo ready
if [[ $1 == fast ]]; then sleep 2 & wait $!; else sleep 2; fi
EOF
for mode in slow fast; do
    bash nap.sh $mode > nap.out &
    p=$!
    until grep -q ready nap.out 2> /dev/null; do sleep 0.05; done
    start=$EPOCHREALTIME
    kill -TERM "$p"; wait "$p"
    echo "$mode reacted after $(( (${EPOCHREALTIME/./} - ${start/./}) / 1000 )) ms"
done                               # slow ≈ 2000 ms, fast ≈ a few ms

# 11
cat > safe_script.sh << 'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
tmp=$(mktemp -d)
cleanup() { local code=$?; rm -rf -- "$tmp"; exit "$code"; }
on_error() {
    local code=$? i
    echo "ERROR: '$BASH_COMMAND' failed (status $code)" >&2
    for (( i = 1; i < ${#FUNCNAME[@]}; i++ )); do
        echo "  at ${FUNCNAME[i]}() line ${BASH_LINENO[i-1]}" >&2
    done
}
trap cleanup EXIT
trap on_error ERR
level_two() { false; }
level_one() { level_two; }
level_one
echo "not reached"
EOF
bash safe_script.sh; echo "status: $?"

# 12
run_limited() {
    local secs=$1; shift
    timeout -k 1 "$secs" "$@"
    local rc=$?
    case $rc in
        124) echo "timed out after ${secs}s" >&2 ;;
        137) echo "had to be killed" >&2 ;;
        0)   ;;
        *)   echo "failed with status $rc" >&2 ;;
    esac
    return "$rc"
}
run_limited 1 sleep 5

# 13
cat > worker2.sh << 'EOF'
#!/usr/bin/env bash
stop=0; done_count=0
trap 'stop=1' INT TERM
echo ready
while (( ! stop )); do
    sleep 0.2 & wait $!          # "one item of work"
    (( ++done_count ))
done
echo "processed $done_count items"
EOF
bash worker2.sh > w2.out & w=$!
until grep -q ready w2.out 2> /dev/null; do sleep 0.05; done
sleep 1; kill -TERM "$w"; wait "$w"; cat w2.out

# 14
with_tempdir() {
    local dir rc
    dir=$(mktemp -d) || return 1
    ( cd "$dir" && "$@" )
    rc=$?
    rm -rf -- "$dir"
    return "$rc"
}
with_tempdir bash -c 'pwd; touch scratch; ls'

# 15
cat > single.sh << 'EOF'
#!/usr/bin/env bash
exec 9> /tmp/single.lock
flock -n 9 || { echo "already running" >&2; exit 1; }
echo "got the lock"; sleep 2
EOF
bash single.sh & sleep 0.3; bash single.sh; wait

# 16
# Catching INT replaces the default action ("terminate"). If the handler does not
# exit, Ctrl+C is swallowed and the script keeps running, so it can never be stopped
# politely.

# 17
# Bash runs a trap only after the current foreground command ends. `wait` is a
# built-in that returns immediately when a trapped signal arrives, so the handler
# runs right away.

# 18
# `||` makes the left side part of a condition. Bash ignores set -e (and the ERR
# trap) for anything inside a condition, so `false` does not stop the subshell.

# 19
# KILL cannot be caught: no cleanup, no temp-file removal, no lock release, no
# flushed buffers. Send TERM first, wait, and use KILL only as the last step.

# 20
# trap ... EXIT          → try/finally, or atexit.register(fn)
# trap ... INT / TERM    → signal.signal(signal.SIGINT, handler)
# mktemp -d              → tempfile.mkdtemp() / TemporaryDirectory()
# PIPESTATUS             → [p.returncode for p in processes] when chaining subprocess.Popen
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| Ctrl+C does nothing | `INT` handler without `exit` | handler must `exit` or set a flag |
| cleanup runs twice | cleanup in both signal handlers and `EXIT` | handlers `exit`; one `EXIT` handler |
| temp files left behind | no `EXIT` trap, or trap set after the failure point | trap right after `mktemp` |
| `$tmp` empty in the trap | trap in double quotes, expanded early | single quotes |
| trap runs late | foreground `sleep` or long command | `cmd & wait $!` |
| `ERR` trap never fires in functions | no `set -E` | `set -E` |
| stack trace shows only `main` | trap installed inside a subshell | install it in the main shell |
| script dies on `grep` with no match | `pipefail` + `set -e` | `{ grep ... \|\| true; }` |
| `$?` is `0` in the handler | another command ran first | `local code=$?` as the first line |
| orphan processes keep ports busy | background jobs not stopped | `trap 'kill $(jobs -p)' EXIT` |
| `pkill -f` killed the wrong thing | pattern matched your own command line | PID files, `pgrep -x` |
| `Killed` / `Terminated` printed in output | job notices from the shell | `disown`, or `wait` with `2>/dev/null` in braces |

---

## 💡 Habits of pro coders

1. **`mktemp` + `trap ... EXIT` on the next line**, every time.
2. **Signal handlers only `exit`**; one `EXIT` handler cleans up.
3. **`set -Eeuo pipefail` + an `ERR` trap** with a stack trace in every serious script.
4. **Run slow commands as `cmd & wait $!`** when you need fast signal response.
5. **TERM first, KILL last**, with a short waiting loop between them.
6. **Wrap risky external commands with `timeout`.**
7. **Never leave children behind**: `jobs -p` or an explicit PID list.
8. **Use single-quoted trap commands** so variables are read when the trap fires.

## 📚 Extra resources

- **`man bash`**, search `SIGNALS`, `trap`, `PIPESTATUS`
- **`man 7 signal`**, **`man timeout`**, **`man mktemp`**, **`man flock`**
- **mywiki.wooledge.org/SignalTrap**
- **mywiki.wooledge.org/BashFAQ/105** (`set -e` pitfalls) and **/BashFAQ/062** (temp files)
- **redsymbol.net/articles/unofficial-bash-strict-mode** (and read its critics before copying it)

## 🧠 Self-check

1. Which signals cannot be caught? What does exit status `143` mean?
2. List the four pseudo-signals and when each fires.
3. Why should signal handlers just `exit` and leave the cleaning to the `EXIT` trap?
4. Why can a trap be delayed, and what is the fix?
5. What does `set -E` change for the `ERR` trap?
6. How do you stop a process politely and then forcefully?

## ➡️ Next: Lesson 31 — `sed` Deep Dive (addresses, hold space, multi-line edits, safe `-i`)
## 🎉 You have completed **Level 7: Shell Internals**!
