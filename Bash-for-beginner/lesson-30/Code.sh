#!/usr/bin/env bash
# ==========================================================
# Lesson 30 - Code.sh
# Topic : signals and traps: EXIT cleanup, INT/TERM handlers,
#         ERR + stack trace, PIPESTATUS, DEBUG and RETURN
#         traps, why traps wait for foreground commands,
#         killing children, graceful stop, timeout, mktemp
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson30-demo.
#         Every background process it starts is stopped.
# Needs : Bash 4.4+ (Linux, WSL, macOS), coreutils timeout
# ==========================================================

DEMO="$HOME/bash-practice/lesson30-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

# The master safety net: whatever happens, remove the demo folder
# and stop any background job this script started.
final_cleanup() {
    local pids
    pids=$(jobs -p)
    [[ -n $pids ]] && kill $pids 2> /dev/null
    cd "$HOME" || true
    rm -rf -- "$DEMO"
}
trap final_cleanup EXIT

show() { printf '   %-38s -> %s\n' "$1" "$2"; }

# --- PART 1: signals and exit codes ------------------------
echo "== Part 1: signal names, numbers, exit codes =="
show 'kill -l INT / TERM / KILL' "$(kill -l INT) / $(kill -l TERM) / $(kill -l KILL)"
show 'kill -l 1 / 10 / 15'       "$(kill -l 1) / $(kill -l 10) / $(kill -l 15)"
{ bash -c 'kill -TERM $$'; } 2> /dev/null
show 'process killed by TERM: status' "$?  (128 + 15)"
{ bash -c 'kill -INT $$'; } 2> /dev/null
show 'process killed by INT: status'  "$?  (128 + 2)"
sleep 30 &
sleeper=$!
is_running() {                  # alive AND not a zombie
    local state
    kill -0 "$1" 2> /dev/null || return 1
    state=$(ps -o stat= -p "$1" 2> /dev/null) || return 1
    [[ $state != Z* ]]
}
is_running "$sleeper" && show 'kill -0 (is it alive?)' "alive"
kill "$sleeper"
wait "$sleeper" 2> /dev/null
is_running "$sleeper" || show 'after kill, kill -0' "gone"
echo ""

# --- PART 2: EXIT trap = finally ---------------------------
echo "== Part 2: the EXIT trap =="
(
    trap 'echo "   cleanup ran (status was $?)"' EXIT
    echo "   working..."
    exit 3
)
show 'subshell exit status' "$?"
(
    trap 'echo "   cleanup also ran after a failure"' EXIT
    set -e
    false
    echo "   never printed"
)
(
    trap 'echo "   first handler"' EXIT
    trap 'echo "   second handler replaced it"' EXIT
)
echo ""

# --- PART 3: temp files that always get removed ------------
echo "== Part 3: mktemp + trap =="
export TMPDIR="$DEMO"
(
    tmp=$(mktemp -d)
    trap 'rm -rf -- "$tmp"' EXIT
    echo "$tmp" > "$DEMO/where.txt"
    echo "secret" > "$tmp/data.txt"
    show 'mktemp -d made a folder' "$([[ -d $tmp ]] && echo yes)"
    show 'mode of the folder (private)' "$(stat -c %a "$tmp" 2> /dev/null || stat -f %Lp "$tmp")"
)
tmp_path=$(< "$DEMO/where.txt")
show 'after the subshell ended' "$([[ -e $tmp_path ]] && echo 'still there' || echo 'removed by trap')"
f=$(mktemp "$DEMO/report.XXXXXX")
show 'mktemp file template' "$(basename "$f" | sed 's/[A-Za-z0-9]\{6\}$/XXXXXX/')"
rm -f "$f"
echo ""

# --- PART 4: catching TERM in a worker process -------------
echo "== Part 4: INT/TERM handlers =="
cat > worker.sh << 'EOF'
#!/usr/bin/env bash
cleanup() { echo "worker: cleanup done"; }
trap 'echo "worker: got TERM, shutting down"; exit 0' TERM
trap cleanup EXIT
echo ready
while true; do
    sleep 0.2
done
EOF
bash worker.sh > worker.out &
worker=$!
for _ in $(seq 1 50); do
    grep -q ready worker.out 2> /dev/null && break
    sleep 0.1
done
kill -TERM "$worker"
wait "$worker"
show 'worker exit status' "$?"
sed 's/^/   | /' worker.out
echo ""

# --- PART 5: traps wait for the foreground command ---------
echo "== Part 5: sleep vs sleep & wait =="
for style in slow fast; do
    if [[ $style == slow ]]; then
        body='sleep 2'
    else
        body='sleep 2 & wait $!'
    fi
    cat > nap.sh << EOF
#!/usr/bin/env bash
trap 'exit 0' TERM
echo ready
$body
EOF
    : > nap.out
    bash nap.sh > nap.out &
    nap=$!
    for _ in $(seq 1 50); do grep -q ready nap.out 2> /dev/null && break; sleep 0.05; done
    start=$EPOCHREALTIME
    kill -TERM "$nap"
    wait "$nap" 2> /dev/null
    elapsed_ms=$(( (${EPOCHREALTIME/./} - ${start/./}) / 1000 ))
    if (( elapsed_ms >= 1000 )); then verdict="waited for sleep to finish"; else verdict="reacted at once"; fi
    show "'$body'" "$verdict"
done
echo ""

# --- PART 6: ERR trap, set -E, stack trace -----------------
echo "== Part 6: ERR trap with a call stack =="
(
    set -Eeuo pipefail
    on_error() {
        local code=$? i chain=""
        for (( i = 1; i < ${#FUNCNAME[@]}; i++ )); do
            chain="$chain ${FUNCNAME[i]}"
        done
        echo "   ERR trap: '$BASH_COMMAND' failed with status $code"
        echo "   call chain:${chain}"
    }
    trap on_error ERR
    step_two() { false; }
    step_one() { step_two; }
    step_one
    echo "   never printed"
)
show 'status of the failed subshell' "$?"
echo "   (without -E the trap would NOT fire inside functions)"
echo ""

# --- PART 7: PIPESTATUS and pipefail -----------------------
echo "== Part 7: PIPESTATUS =="
false | true | false
show 'false | true | false' "${PIPESTATUS[*]}"
true | true | true
show 'true | true | true' "${PIPESTATUS[*]}"
false | true
show 'status of a pipeline (no pipefail)' "$?"
set -o pipefail
false | true
show 'status with pipefail' "$?"
set +o pipefail
grep -q nothing-here /etc/hostname | cat
show 'grep in a pipe: PIPESTATUS[0]' "${PIPESTATUS[0]} (1 = no match, not an error)"
echo ""

# --- PART 8: DEBUG and RETURN traps ------------------------
echo "== Part 8: DEBUG trap (a tracer) =="
(
    trap 'echo "   DEBUG: $BASH_COMMAND"' DEBUG
    x=1
    # shellcheck disable=SC2034
    y=$(( x + 1 ))
    trap - DEBUG
)
echo "== Part 8b: RETURN trap =="
(
    set -T
    timed_fn() {
        trap 'echo "   leaving timed_fn"; trap - RETURN' RETURN
        echo "   inside timed_fn"
    }
    timed_fn
    echo "   after timed_fn"
)
echo ""

# --- PART 9: signals between your own processes ------------
echo "== Part 9: USR1 as a 'please report' signal =="
got=0
trap 'got=$(( got + 1 ))' USR1
kill -USR1 $$
kill -USR1 $$
show 'USR1 handler ran' "$got times"
trap - USR1
echo ""

# --- PART 10: clean up child processes ---------------------
echo "== Part 10: children must not outlive the parent =="
(
    trap 'kill $(jobs -p) 2> /dev/null' EXIT
    sleep 30 &
    echo $! > child1.pid
    sleep 30 &
    echo $! > child2.pid
)
sleep 0.2
alive=0
for p in child1.pid child2.pid; do
    is_running "$(< "$p")" && (( alive++ ))
done
show 'children still alive after parent ended' "$alive"
echo ""

# --- PART 11: stop politely, then forcefully ---------------
echo "== Part 11: TERM first, KILL only if needed =="
stop_gracefully() {             # stop_gracefully PID SECONDS
    local pid=$1 limit=$(( ${2:-5} * 10 )) i
    is_running "$pid" || return 0
    kill -TERM "$pid" 2> /dev/null
    for (( i = 0; i < limit; i++ )); do
        is_running "$pid" || { echo "exited after TERM"; return 0; }
        sleep 0.1
    done
    kill -KILL "$pid" 2> /dev/null
    echo "needed KILL"
}
sleep 30 &
polite=$!
show 'a normal process'  "$(stop_gracefully "$polite")"
wait "$polite" 2> /dev/null
bash -c 'trap "" TERM; while true; do sleep 0.1; done' &
stubborn=$!
disown "$stubborn"              # keep the shell from printing a "Killed" notice
sleep 0.3
show 'a process that ignores TERM' "$(stop_gracefully "$stubborn" 1)"
echo ""

# --- PART 12: timeout --------------------------------------
echo "== Part 12: timeout =="
timeout 0.5 sleep 5
show 'timeout 0.5 sleep 5: status' "$? (124 = timed out)"
timeout 2 true
show 'timeout 2 true: status' "$? (the command's own status)"
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -rf -- "$DEMO"
trap - EXIT
echo "Cleaned up. Demo folder removed. Run me again anytime!"
