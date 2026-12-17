#!/usr/bin/env bash
# ==========================================================
# Lesson 37 - Code.sh
# Topic : looking inside a running system: ps, pgrep, /proc,
#         memory (free), disk (df/du), ports (ss/lsof), open
#         files, limits (ulimit), load, strace, and a small
#         health-check script with exit codes
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson37-demo.
#         It starts two short-lived helper processes and stops
#         them again. Nothing is installed or changed.
# Needs : Linux (or WSL). On macOS /proc, free and ss do not
#         exist; the script says so and skips those parts.
#         ss, lsof, strace, python3 are optional.
# ==========================================================

DEMO="$HOME/bash-practice/lesson37-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

if [ ! -d /proc/self ]; then
    echo "This lesson is Linux-focused (it reads /proc). On macOS try: ps, top, vm_stat, lsof, netstat."
    cd "$HOME" && rm -r "$DEMO"
    exit 0
fi

export LC_ALL=C
have() { command -v "$1" > /dev/null 2>&1; }
check() { printf '   %-46s -> %s\n' "$1" "$2"; }
yesno() { if "$@"; then echo yes; else echo no; fi; }
matches() { [[ $1 =~ $2 ]]; }                 # matches TEXT REGEX
in_range() { (( $1 >= $2 && $1 <= $3 )); }    # in_range N MIN MAX

# helper processes are always stopped, whatever happens
HELPERS=()
cleanup() {
    local p
    for p in "${HELPERS[@]}"; do
        kill "$p" 2> /dev/null
        wait "$p" 2> /dev/null
    done
    cd "$HOME" || true
    rm -rf -- "$DEMO"
}
trap cleanup EXIT

# --- PART 1: who and where ---------------------------------
echo "== Part 1: the machine =="
check 'uname -s (kernel name)' "$(uname -s)"
check 'nproc is a positive number' "$(yesno matches "$(nproc)" '^[0-9]+$')"
check 'hostname is not empty' "$(yesno [ -n "$(hostname)" ])"
check 'id -un matches $USER or whoami' "$(yesno [ "$(id -un)" = "$(whoami)" ])"
check 'cpuinfo processors == nproc' "$(yesno [ "$(grep -c '^processor' /proc/cpuinfo)" = "$(nproc)" ])"
echo ""

# --- PART 2: processes -------------------------------------
echo "== Part 2: ps and pgrep =="
LESSON37_MARK=visible bash -c 'exec -a lesson37-target sleep 60' &
target=$!
HELPERS+=("$target")
sleep 0.2
echo "   started a helper: argv[0] is renamed with 'exec -a', so it is easy to find"
check 'ps -p PID -o comm=' "$(ps -p "$target" -o comm=)"
check 'ps -p PID -o args=' "$(ps -p "$target" -o args=)"
check 'ps -p PID -o stat= (S = sleeping)' "$(ps -p "$target" -o stat=)"
check 'its parent PID is this script' "$(yesno [ "$(ps -p "$target" -o ppid= | tr -d ' ')" = "$$" ])"
check 'pgrep -f lesson37-target finds it' "$(yesno [ "$(pgrep -f lesson37-target | head -1)" = "$target" ])"
check 'pgrep -c -f lesson37-target (count)' "$(pgrep -c -f 'lesson37-targe[t]')"
check 'ps aux header' "$(ps aux | head -1 | tr -s ' ' | cut -d' ' -f1-4)"
check 'ps -eo pid,comm header' "$(ps -eo pid,comm | head -1 | tr -s ' ' | sed 's/^ //')"
check 'ps --ppid lists children of this script' "$(yesno [ "$(ps --ppid $$ -o comm= | grep -c .)" -ge 1 ])"
check 'sort by memory works (--sort=-%mem)' "$(yesno [ -n "$(ps -eo pid,%mem,comm --sort=-%mem | sed -n 2p)" ])"
check 'ps -ef --forest has a tree' "$(yesno bash -c 'ps -ef --forest | grep -q "\\\\_"')"
echo ""

# --- PART 3: /proc -----------------------------------------
echo "== Part 3: /proc, the kernel's view (every process is a folder) =="
check 'cmdline (NUL-separated, made readable)' "$(tr '\0' ' ' < "/proc/$target/cmdline")"
check 'status: Name and State' "$(grep -E '^(Name|State):' "/proc/$target/status" | tr -s '\t\n' ' ')"
check 'cwd link equals our folder' "$(yesno [ "$(readlink "/proc/$target/cwd")" = "$PWD" ])"
check 'exe link points to sleep' "$(basename "$(readlink "/proc/$target/exe")")"
check 'environ contains LESSON37_MARK' "$(tr '\0' '\n' < "/proc/$target/environ" | grep LESSON37_MARK)"
check 'fd folder lists open files (>= 3)' "$(yesno [ "$(ls "/proc/$target/fd" | wc -l)" -ge 3 ])"
check '/proc/loadavg has 5 fields' "$(yesno [ "$(wc -w < /proc/loadavg)" = 5 ])"
check '/proc/uptime first field is seconds' "$(yesno matches "$(cut -d' ' -f1 /proc/uptime)" '^[0-9]+\.[0-9]+$')"
check '/proc/meminfo has MemTotal in kB' "$(grep MemTotal /proc/meminfo | awk '{ print $1, $3 }')"
check 'this shell: /proc/$$/comm' "$(cat /proc/$$/comm)"
echo ""

# --- PART 4: memory ----------------------------------------
echo "== Part 4: memory =="
if have free; then
    check 'free -m header' "$(free -m | head -1 | tr -s ' ' | sed 's/^ //')"
    check 'free -h works' "$(yesno bash -c 'free -h > /dev/null')"
fi
mem_used_pct() {                # percent of memory in use (total - available)
    awk '/^MemTotal/ { t = $2 } /^MemAvailable/ { a = $2 } END { printf "%d", (t - a) * 100 / t }' /proc/meminfo
}
pct=$(mem_used_pct)
check 'mem_used_pct is between 0 and 100' "$(yesno in_range "$pct" 0 100)"
check 'MemAvailable exists (better than MemFree)' "$(yesno grep -q '^MemAvailable' /proc/meminfo)"
check 'top memory user: its RSS is numeric' "$(yesno matches "$(ps -eo rss --sort=-rss | sed -n 2p | tr -d ' ')" '^[0-9]+$')"
echo ""

# --- PART 5: disk ------------------------------------------
echo "== Part 5: df and du =="
check 'df -P header' "$(df -P . | head -1 | tr -s ' ')"
use=$(df -P . | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
check 'use% of this folder is a number' "$(yesno matches "$use" '^[0-9]+$')"
check 'inode table: df -i header' "$(df -i . | head -1 | tr -s ' ' | cut -d' ' -f1-4)"
mkdir -p tree/small tree/big
head -c 1048576 /dev/zero > tree/small/one.bin
head -c 2097152 /dev/zero > tree/big/two.bin
check 'du -sk tree (about 3 MB in KiB)' "$(du -sk tree | cut -f1 | awk '{ print ($1 >= 3072 && $1 <= 3200) ? "3072-3200" : $1 }')"
check 'du -sh tree' "$(du -sh tree | cut -f1)"
check 'du --max-depth=1, biggest first' "$(du -k --max-depth=1 tree | sort -rn | awk '{ print $2 }' | tr '\n' ' ')"
check 'du -ak | sort -rn | head -2' "$(du -ak tree | sort -rn | head -2 | awk '{ print $2 }' | tr '\n' ' ')"
check 'ls -l size vs du (apparent size)' "$(du -sb tree/big/two.bin | cut -f1) bytes"
check 'df on a folder gives its filesystem' "$(yesno [ -n "$(df -P tree | awk 'NR == 2 { print $6 }')" ])"
echo ""

# --- PART 6: network ports ---------------------------------
echo "== Part 6: who is listening? =="
PORT=18737
if have python3 && ! (exec 3<> "/dev/tcp/127.0.0.1/$PORT") 2> /dev/null; then
    python3 -m http.server "$PORT" --bind 127.0.0.1 > /dev/null 2>&1 &
    server=$!
    HELPERS+=("$server")
    for _ in $(seq 1 50); do
        (exec 3<> "/dev/tcp/127.0.0.1/$PORT") 2> /dev/null && break
        sleep 0.1
    done
    check 'port is open (bash /dev/tcp test)' "$(yesno bash -c "exec 3<> /dev/tcp/127.0.0.1/$PORT" 2> /dev/null)"
    if have ss; then
        check 'ss -ltn shows LISTEN on the port' "$(ss -ltn "sport = :$PORT" | grep -c LISTEN)"
        check 'ss -ltnp shows the owner process' "$(ss -ltnp "sport = :$PORT" 2> /dev/null | grep -o 'python3' | head -1)"
    fi
    if have lsof; then
        check 'lsof -iTCP:PORT shows the command' "$(lsof -nP -iTCP:$PORT -sTCP:LISTEN 2> /dev/null | awk 'NR == 2 { print $1 }')"
    fi
    kill "$server"; wait "$server" 2> /dev/null
    sleep 0.2
    check 'after stopping it, the port is closed' "$(yesno bash -c "! (exec 3<> /dev/tcp/127.0.0.1/$PORT) 2> /dev/null")"
else
    echo "   (python3 missing or port $PORT in use: skipping the live port demo)"
fi
echo ""

# --- PART 7: open files ------------------------------------
echo "== Part 7: file descriptors =="
before=$(ls /proc/$$/fd | wc -l)
exec 9< /etc/hostname
after=$(ls /proc/$$/fd | wc -l)
check 'opening fd 9 adds one entry in /proc/$$/fd' "$before -> $after"
check 'fd 9 points to the file' "$(readlink /proc/$$/fd/9)"
exec 9<&-
if have lsof; then
    check 'lsof -p $$ header' "$(lsof -p $$ 2> /dev/null | head -1 | tr -s ' ' | cut -d' ' -f1-4)"
fi
echo ""

# --- PART 8: limits ----------------------------------------
echo "== Part 8: ulimit and limits =="
check 'ulimit -n (soft open-files limit) is a number' "$(yesno matches "$(ulimit -n)" '^[0-9]+$')"
check 'hard limit >= soft limit' "$(yesno bash -c 'h=$(ulimit -Hn); s=$(ulimit -Sn); [ "$h" = unlimited ] || [ "$h" -ge "$s" ]')"
check 'lower the limit in a subshell only' "$( ( ulimit -n 64; ulimit -n ) ) (outside: still $( [ "$(ulimit -n)" != 64 ] && echo unchanged ))"
check 'opening too many files fails at the limit' "$(bash -c 'ulimit -n 20; for i in $(seq 1 40); do command exec {fd}< /etc/hostname 2> /dev/null || { echo "failed before opening 40 files: yes"; break; }; done')"
check '/proc/PID/limits shows the same' "$(grep 'Max open files' /proc/$$/limits | tr -s ' ' | cut -d' ' -f1-3)"
check 'getconf PAGESIZE' "$(getconf PAGESIZE)"
check 'getconf ARG_MAX is large' "$(yesno [ "$(getconf ARG_MAX)" -gt 100000 ])"
echo ""

# --- PART 9: load and CPU ----------------------------------
echo "== Part 9: load =="
check 'uptime mentions load average' "$(yesno bash -c 'uptime | grep -q "load average"')"
check 'load per core is computed' "$(awk -v c="$(nproc)" '{ printf "%s", ($1 / c >= 0) ? "yes" : "no" }' /proc/loadavg)"
if have vmstat; then
    check 'vmstat 1 2: last line has the usual columns' "$(vmstat 1 2 | tail -1 | wc -w)"
fi
check 'top -b -n1 first word' "$(top -b -n1 | head -1 | cut -d' ' -f1)"
echo "   (load 1.0 on 1 core = fully busy; on 4 cores it is 25% busy)"
echo ""

# --- PART 10: strace ---------------------------------------
echo "== Part 10: strace, watching system calls =="
if have strace && strace -o /dev/null true 2> /dev/null; then
    strace -f -e trace=openat -o trace.out cat /etc/hostname > /dev/null
    check 'strace recorded openat calls (> 0)' "$(yesno [ "$(grep -c openat trace.out)" -gt 0 ])"
    check 'it saw /etc/hostname being opened' "$(yesno grep -q '/etc/hostname' trace.out)"
    strace -c -o summary.out true 2> /dev/null
    check 'strace -c prints a summary table' "$(head -1 summary.out | awk '{ print $1, $2 }')"
else
    echo "   (strace is not installed, or tracing is not allowed here: skipping)"
fi
echo ""

# --- PART 11: a health check with exit codes ---------------
echo "== Part 11: a tiny health check =="
cat > healthcheck.sh << 'EOF'
#!/usr/bin/env bash
# healthcheck.sh - exit 0 if all is well, 1 if any check warns
DISK_MAX=${DISK_MAX:-90}            # percent used
MEM_MAX=${MEM_MAX:-90}              # percent used
LOAD_MAX=${LOAD_MAX:-2}             # load average per CPU core
status=0

report() {                          # report OK|WARN message
    printf '[%-4s] %s\n' "$1" "$2"
    [[ $1 == OK ]] || status=1
}

disk=$(df -P / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
if (( disk <= DISK_MAX )); then report OK "disk /: ${disk}% used (limit ${DISK_MAX}%)"
else report WARN "disk /: ${disk}% used (limit ${DISK_MAX}%)"; fi

mem=$(awk '/^MemTotal/ { t = $2 } /^MemAvailable/ { a = $2 } END { printf "%d", (t - a) * 100 / t }' /proc/meminfo)
if (( mem <= MEM_MAX )); then report OK "memory: ${mem}% used (limit ${MEM_MAX}%)"
else report WARN "memory: ${mem}% used (limit ${MEM_MAX}%)"; fi

load=$(cut -d' ' -f1 /proc/loadavg)
if awk -v l="$load" -v c="$(nproc)" -v m="$LOAD_MAX" 'BEGIN { exit !(l / c <= m) }'; then
    report OK "load: $load on $(nproc) cores"
else
    report WARN "load: $load on $(nproc) cores (limit ${LOAD_MAX} per core)"
fi

zombies=$(ps -eo stat= | grep -c '^Z')
if (( zombies == 0 )); then report OK "zombie processes: 0"
else report WARN "zombie processes: $zombies"; fi

exit "$status"
EOF
chmod +x healthcheck.sh
mask() { sed -E 's/[0-9]+(\.[0-9]+)?%/NN%/g; s/load: [0-9.]+ on [0-9]+/load: N.NN on N/; s/zombie processes: [0-9]+/zombie processes: N/'; }
echo "-- default limits --"
./healthcheck.sh | mask | sed 's/^/   /'
echo "   exit status: $(./healthcheck.sh > /dev/null; echo $?) (0 means OK, but depends on this machine)"
echo "-- with absurd limits (DISK_MAX=0 MEM_MAX=0) --"
DISK_MAX=0 MEM_MAX=0 ./healthcheck.sh | mask | sed 's/^/   /'
DISK_MAX=0 MEM_MAX=0 ./healthcheck.sh > /dev/null
echo "   exit status: $? (1 = at least one WARN)"
echo ""

# --- CLEANUP -----------------------------------------------
# (the EXIT trap stops helpers and removes the demo folder)
echo "Cleaned up. Demo folder removed. Run me again anytime!"
