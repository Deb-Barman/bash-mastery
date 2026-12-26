#!/usr/bin/env bash
# ==========================================================
# Lesson 47 - Code.sh
# Topic : performance engineering in Bash: measuring with
#         EPOCHREALTIME and a benchmark harness, avoiding forks
#         (parameter expansion, $(<file), printf -v, REPLY),
#         read loop vs mapfile vs awk, pipeline subshells,
#         batching, caching with an associative array, parallel
#         patterns (xargs -P, a wait -n job pool) and profiling
#         a script with PS4 + BASH_XTRACEFD
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson47-demo and
#         removes it at the end. Takes about 10 seconds.
# Needs : Bash 5+ (EPOCHREALTIME, wait -n), coreutils, awk, xargs
# Note  : timings differ on every machine and every run. The
#         lesson is the RATIO (how many times faster), not the
#         absolute numbers.
# ==========================================================
# shellcheck disable=SC2207,SC2086,SC2034,SC2155,SC2016,SC2002,SC2162

DEMO="$HOME/bash-practice/lesson47-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

export LC_ALL=C
check() { printf '   %-50s -> %s\n' "$1" "$2"; }

if [ -z "${EPOCHREALTIME:-}" ]; then
    echo "This lesson needs Bash 5+ (EPOCHREALTIME). Your Bash: $BASH_VERSION"
    cd "$HOME" && rm -r "$DEMO"
    exit 0
fi

# --- helpers: a tiny benchmark harness ----------------------
# EPOCHREALTIME looks like 1760000000.123456 (the separator can be a comma in some locales)
now_us() { NOW_US=${EPOCHREALTIME/[.,]/}; }          # microseconds since 1970, no fork
t0() { T0=${EPOCHREALTIME/[.,]/}; }                  # start a stopwatch
ms_since() { MS=$(( (${EPOCHREALTIME/[.,]/} - T0) / 1000 )); }   # stop: milliseconds

# bench N function   -> NS_PER = nanoseconds per call
bench() {
    local n=$1 fn=$2 i start end
    start=${EPOCHREALTIME/[.,]/}
    for (( i = 0; i < n; i++ )); do "$fn"; done > /dev/null 2>&1
    end=${EPOCHREALTIME/[.,]/}
    NS_PER=$(( (end - start) * 1000 / n ))
}

ratio() {   # ratio SLOW FAST -> "12.3x"
    local r=$(( $1 * 10 / ($2 > 0 ? $2 : 1) ))
    printf '%d.%dx' $(( r / 10 )) $(( r % 10 ))
}

# versus N slow_fn fast_fn "label"  (the fast one runs 20x more times so it can be measured)
versus() {
    local n=$1 slow=$2 fast=$3 label=$4 a b
    bench "$n" "$slow"; a=$NS_PER
    bench $(( n * 20 )) "$fast"; b=$NS_PER
    printf '   %-30s %9d ns  %8d ns   %s\n' "$label" "$a" "$b" "$(ratio "$a" "$b")"
}

# --- PART 0: measuring --------------------------------------
echo "== Part 0: measure first, never guess =="
TIMEFORMAT='   time: real %3R s | user %3U s | sys %3S s'
time sleep 0.1
now_us; a=$NOW_US
sleep 0.05
now_us; b=$NOW_US
check 'EPOCHREALTIME: sleep 0.05 took (ms, about 50)' "$(( (b - a) / 1000 ))"
check 'EPOCHSECONDS is a real epoch (whole s, no fork)' "$( (( EPOCHSECONDS > 1700000000 )) && echo yes || echo NO )"
SECONDS=0; sleep 1; check 'SECONDS after sleep 1 (counts up by itself)' "$SECONDS"
echo ""

# --- PART 1: every $( ) and every external command is a fork
echo "== Part 1: avoid forks (cost of starting a process) =="
echo "   each row: slow way | fast way | how many times faster"
printf '   %-30s %12s  %11s   %s\n' "" "slow" "fast" "speed-up"

P=/home/user/projects/app/src/main.sh
S="hello world from bash"
printf 'line %s\n' {1..40} > small.txt
F=small.txt

s_basename() { x=$(basename "$P"); }
f_basename() { x=${P##*/}; }
s_dirname() { x=$(dirname "$P"); }
f_dirname() { x=${P%/*}; }
s_upper() { x=$(echo "$S" | tr a-z A-Z); }
f_upper() { x=${S^^}; }
s_cat() { x=$(cat "$F"); }
f_cat() { x=$(<"$F"); }
s_date() { x=$(date +%s); }
f_date() { x=$EPOCHSECONDS; }
s_expr() { x=$(expr 3 + 4); }
f_expr() { x=$((3 + 4)); }
s_len() { x=$(echo -n "$S" | wc -c); }
f_len() { x=${#S}; }
up_echo() { echo "${1^^}"; }
s_ret() { x=$(up_echo "$S"); }
up_reply() { REPLY=${1^^}; }
f_ret() { up_reply "$S"; x=$REPLY; }
s_printf() { x=$(printf '%05d' 42); }
f_printf() { printf -v x '%05d' 42; }

versus 150 s_basename f_basename '$(basename) vs ${p##*/}'
versus 150 s_dirname f_dirname '$(dirname) vs ${p%/*}'
versus 150 s_upper f_upper 'echo|tr vs ${s^^}'
versus 150 s_cat f_cat '$(cat f) vs $(<f)'
versus 150 s_date f_date '$(date +%s) vs EPOCHSECONDS'
versus 150 s_expr f_expr '$(expr) vs $(( ))'
versus 150 s_len f_len 'echo|wc -c vs ${#s}'
versus 150 s_ret f_ret 'x=$(fn) vs fn; x=$REPLY'
versus 150 s_printf f_printf 'x=$(printf) vs printf -v'
echo "   rule: a builtin or expansion costs about a microsecond; an external command about a millisecond"
echo ""

# --- PART 2: loops over big data ---------------------------
echo "== Part 2: a Bash loop over 20,000 lines vs one awk =="
awk 'BEGIN { for (i = 1; i <= 20000; i++) printf "%d,user%d,%d\n", i, i, (i * 37) % 101 }' > data.csv
check 'data.csv lines' "$(wc -l < data.csv | tr -d ' ')"

sum_read() { local id name score sum=0; while IFS=, read -r id name score; do (( sum += score )); done < data.csv; echo "$sum"; }
sum_mapfile() { local -a rows; local r sum=0; mapfile -t rows < data.csv; for r in "${rows[@]}"; do (( sum += ${r##*,} )); done; echo "$sum"; }
sum_awk() { awk -F, '{ s += $3 } END { print s }' data.csv; }

t0; r1=$(sum_read); ms_since; m1=$MS
t0; r2=$(sum_mapfile); ms_since; m2=$MS
t0; r3=$(sum_awk); ms_since; m3=$MS
check "while IFS=, read   sum=$r1" "$m1 ms"
check "mapfile + for      sum=$r2" "$m2 ms"
check "awk -F, (1 process) sum=$r3" "$m3 ms"
check 'all three agree' "$([ "$r1" = "$r2" ] && [ "$r2" = "$r3" ] && echo yes || echo NO)"
echo "   rule: Bash is for glue. For many lines, hand the whole file to ONE awk/sed/sort/grep process"
echo ""

# --- PART 3: pipes create subshells ------------------------
echo "== Part 3: 'cat file | while' runs the loop in a subshell =="
count=0; cat small.txt | while read -r _; do count=$((count + 1)); done
check 'cat file | while ...; count after the loop' "$count   <- changes are lost, plus a useless cat"
count=0; while read -r _; do count=$((count + 1)); done < small.txt
check 'while ...; done < file; count after the loop' "$count"
count=0; shopt -s lastpipe
cat small.txt | while read -r _; do count=$((count + 1)); done
shopt -u lastpipe
check 'shopt -s lastpipe (last pipe part in this shell)' "$count"
echo ""

# --- PART 4: reading lines into an array -------------------
echo "== Part 4: mapfile reads lines; arr=(\$(cat f)) splits on every space =="
printf 'a b\nc d e\nf\n' > words.txt
arr=($(cat words.txt));  check 'arr=($(cat words.txt))   (file has 3 lines)' "${#arr[@]} elements   <- wrong"
mapfile -t arr < words.txt; check 'mapfile -t arr < words.txt' "${#arr[@]} elements"
check 'arr[1] keeps its spaces' "'${arr[1]}'"
echo ""

# --- PART 5: batch the work --------------------------------
echo "== Part 5: one process for many items =="
names=(); for i in {1..300}; do names+=("f$i.tmp"); done
t0; for n in "${names[@]}"; do touch "$n"; done; ms_since; m1=$MS
rm -f -- "${names[@]}"
t0; touch "${names[@]}"; ms_since; m2=$MS
rm -f -- "${names[@]}"
check 'touch in a loop (300 processes)' "$m1 ms"
check 'touch "${names[@]}" (1 process)' "$m2 ms"
t0; printf '%s\0' "${names[@]}" | xargs -0 touch; ms_since; m3=$MS
rm -f -- "${names[@]}"
check 'printf %s\0 | xargs -0 touch (any amount)' "$m3 ms"
check 'ARG_MAX (limit for one command line, bytes)' "$(getconf ARG_MAX) -> use xargs for huge lists"
echo ""

# --- PART 6: cache with an associative array ---------------
echo "== Part 6: remember results (memoization) =="
declare -A cache
computed=0
slow_len() { computed=$((computed + 1)); REPLY=$(( $(echo -n "$1" | wc -c) )); }
cached_len() {
    if [[ -v cache[$1] ]]; then
        REPLY=${cache[$1]}
    else
        slow_len "$1"
        cache[$1]=$REPLY
    fi
}
words=(apple banana cherry date elderberry)
computed=0; t0; for (( i = 0; i < 400; i++ )); do slow_len "${words[i % 5]}"; done; ms_since
check '400 calls, no cache' "$computed real computations, $MS ms"
computed=0; t0; for (( i = 0; i < 400; i++ )); do cached_len "${words[i % 5]}"; done; ms_since
check '400 calls, with cache' "$computed real computations, $MS ms"
echo ""

# --- PART 7: parallel patterns -----------------------------
echo "== Part 7: waiting is free, so overlap it =="
job() { sleep 0.1; }
export -f job

t0; for i in {1..8}; do job; done; ms_since
check '8 jobs of 0.1 s, one after another' "$MS ms (about 800)"

t0; printf '%s\n' {1..8} | xargs -P 4 -I{} bash -c 'job' ; ms_since
check 'xargs -P 4 (4 at a time)' "$MS ms (about 200)"

pool() {   # pool MAX cmd... : reads items on stdin, runs "cmd item" with at most MAX running
    local max=$1 item running=0
    shift
    while IFS= read -r item; do
        if (( running >= max )); then
            wait -n
            running=$((running - 1))
        fi
        "$@" "$item" &
        running=$((running + 1))
    done
    wait
}
pjob() { sleep 0.1; }
t0; printf '%s\n' {1..8} | pool 4 pjob; ms_since
check 'pool 4 (own job pool with wait -n)' "$MS ms (about 200)"
t0; printf '%s\n' {1..8} | pool 8 pjob; ms_since
check 'pool 8 (all at once)' "$MS ms (about 100)"
echo "   note: parallel helps when jobs WAIT (network, disk, sleep). For CPU-heavy work the speed-up is"
echo "         limited by your cores: this machine reports $(nproc) core(s)."
echo ""

# --- PART 8: profile a script with PS4 ---------------------
echo "== Part 8: where does the time go? (PS4 + BASH_XTRACEFD) =="
cat > slow.sh << 'EOF'
#!/usr/bin/env bash
exec 7> "$1"                               # the trace goes to a FILE, not to the screen
BASH_XTRACEFD=7
PS4='+ ${EPOCHREALTIME} L${LINENO}: '      # every trace line starts with a timestamp
set -x
a=$(date +%s)
sleep 0.2
for i in 1 2 3; do x=$(echo "$i" | tr 1 2); done
b=${a##*0}
sleep 0.05
set +x
EOF
bash slow.sh trace.log
check 'trace lines written' "$(wc -l < trace.log | tr -d ' ')"
echo "   first lines of the trace:"
sed -n '1,4p' trace.log | sed 's/^/      /'

profile() {   # profile TRACE : total time per source line (a command is "busy" until the next trace line starts)
    awk '
        /^\+/ {
            split($2, t, ".")
            if (base == "") base = t[1]
            us = (t[1] - base) * 1000000 + (t[2] + 0)
            line = $3
            if (prev != "") { total[prevline] += us - prev; calls[prevline]++ }
            prev = us; prevline = line
            txt = $0; sub(/^[+]+ [0-9.]+ L[0-9]+: /, "", txt)
            if (!(line in text)) text[line] = txt          # remember the FIRST command seen on that line
        }
        END { for (l in total) printf "%9.1f ms  %2d cmds  %-4s %s\n", total[l] / 1000, calls[l], l, text[l] }
    ' "$1" | sort -rn
}
echo "   slowest source lines (total ms, commands traced, line, first command on it):"
profile trace.log | head -4 | sed 's/^/      /'
echo '   (the two sleeps really wait, so they lead. The loop on L8 is third: 3 rounds x 2 forks each, a few ms)'
echo ""

# --- PART 9: the rules and when to leave Bash --------------
echo "== Part 9: decision guide =="
cat << 'EOF'
   1. Is it slow enough to matter?  (under 1 second for a daily job: stop, it is fine)
   2. Measure:  time / EPOCHREALTIME / PS4 trace.   Fix the biggest cost first.
   3. Fewer processes: expansions, builtins, printf -v, REPLY, mapfile, $(<file).
   4. Fewer loops: give the whole file to one awk / sed / sort / grep / jq.
   5. Batch arguments: one call for many files; xargs -0 for huge lists.
   6. Cache repeated answers: associative array.
   7. Overlap waiting: xargs -P or a wait -n pool.
   8. Still too slow, or you need real data structures / math / JSON? Use Python (Lesson 48).
EOF
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
