# Lesson 47 — Resources

## 📋 Cheat Sheet

**Measure**

| Need | Use |
|------|-----|
| total time of a command or pipeline | `time cmd` · `TIMEFORMAT='real %3R s'` |
| seconds since 1970 (no fork) | `$EPOCHSECONDS` (Bash 5.0+) |
| microseconds | `${EPOCHREALTIME/[.,]/}` then `$(( end - start ))` |
| "now" as text (no `date`) | `printf '%(%F %T)T\n' -1` · `printf -v now '%(%s)T' -1` |
| seconds counter | `SECONDS=0; ...; echo $SECONDS` |
| compare two commands | `hyperfine 'a' 'b'` (if installed) or the `bench` function |
| where does a script spend time | `PS4='+ ${EPOCHREALTIME} L${LINENO}: '` + `BASH_XTRACEFD` + `set -x` |
| how many processes were started | `strace -c -f -e trace=process bash script.sh` |

**Replace forks with expansions**

| Slow | Fast |
|------|------|
| `$(basename "$p")` | `${p##*/}` |
| `$(dirname "$p")` | `${p%/*}` |
| strip extension | `${f%.*}` (last) · `${f%%.*}` (all) |
| `$(echo "$s" \| tr a-z A-Z)` | `${s^^}` · lower: `${s,,}` |
| `$(echo -n "$s" \| wc -c)` | `${#s}` |
| `$(date +%s)` | `$EPOCHSECONDS` |
| `$(expr 3 + 4)` · `$(echo "3+4" \| bc)` | `$(( 3 + 4 ))` (integers) |
| `$(echo "$line" \| cut -d, -f3)` | `IFS=, read -r a b c <<< "$line"` |
| `$(cat file)` | `$(<file)` · `IFS= read -r -d '' x < file` |
| `x=$(printf ...)` | `printf -v x ...` |
| `x=$(fn)` | `fn; x=$REPLY` · `local -n out=$2` |
| `$(seq 1 n)` | `for ((i=1; i<=n; i++))` · `{1..10}` |
| `$(which tool)` | `command -v tool` |

**Loops: choose a rung**

1. One process for all data: `awk` · `sed` · `sort -u` · `grep -c` · `cut` · `jq`
2. Builtin-only loop: `while IFS= read -r a b c; do ...; done < file` · `mapfile -t arr < file`
3. Loop with a process per item: only when each item needs a real command (`ssh`, `curl`, `git`)

**Batch · cache · overlap**

```bash
touch "${names[@]}"                           # one process, many args
printf '%s\0' "${names[@]}" | xargs -0 cmd    # beyond ARG_MAX
find . -name '*.tmp' -exec rm -- {} +         # '+' batches, ';' does not
declare -A cache; [[ -v cache[$k] ]] || cache[$k]=$(slow "$k")    # memoize
printf '%s\n' "${items[@]}" | xargs -P 4 -n 1 cmd                 # 4 at a time
wait -n                                       # wait for ANY background job
```

**Subshell traps:** `cat f | while ...` (vars lost) → `done < f` · `done < <(cmd)` · `shopt -s lastpipe` · `arr=($(cmd))` → `mapfile -t arr < <(cmd)`

**Faster text tools:** `LC_ALL=C sort/grep` · `grep -F` · `grep -m1` · `sort -u` · `grep -c` · one `sed -e ... -e ...`

**Decide:** fast enough → stop · logic too complex or heavy data → Python (Lesson 48)

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex47 && cd ~/bash-practice/ex47
```

**Level A: Easy**
1. Time `sleep 0.2` in two ways: with `time`, and with `EPOCHREALTIME` (print milliseconds).
2. For `p=/var/log/app/server.log.gz` print the basename, the dirname, and the name without **all** extensions, using only expansions.
3. For `s="Hello World"` print it in upper case, lower case, and its length, with no external command.
4. Print the current epoch seconds and a `YYYY-MM-DD HH:MM:SS` date without starting any process.

**Level B: Medium**
5. Write `bench N function` (stores nanoseconds per call in `NS_PER`). Compare `x=$(basename "$P")` with `x=${P##*/}` and print the ratio.
6. Write `to_upper` that returns through `REPLY`, and `to_upper_ref` that returns through a nameref. Prove that the `REPLY` version runs **without a subshell** (a global counter increases) and that `x=$(to_upper abc)` does not.
7. Create `nums.txt` with the numbers 1 to 10000. Sum them with (a) `while read`, (b) `mapfile` plus a `for` loop, (c) `awk`. Show that all give `50005000` and time each.
8. Show that `cat nums.txt | while read -r _; do ((n++)); done` loses `n`, and fix it two ways.
9. Put a file with the lines `a b` / `c d e` / `f` into an array wrongly (`arr=($(cat ...))`) and correctly (`mapfile`). Print both element counts.
10. Create 200 empty files with a `touch` loop and then with a single `touch`. Time both and delete the files.

**Level C: Challenge**
11. Write `slow_square` (sleeps 0.01 s) and a cached `square` using an associative array. Call it 50 times with only 5 distinct inputs. Report how many real computations ran and the time.
12. Write `pool MAX cmd...` (items on stdin, at most MAX jobs at once, `wait -n`). Show that 10 jobs of 0.1 s with MAX=5 take about 0.2 s.
13. Extend the pool so that it **counts failed jobs** and show it with a job that fails for even numbers.
14. Write a script that traces itself with `PS4` + `BASH_XTRACEFD` and an `awk` summary that prints the 3 slowest source lines.
15. Rewrite this slow loop with no forks and compare the times on 500 lines: for each path in `names.txt` (like `/photos/2026/IMG_0001.JPG`) compute `$(basename "$p" | tr 'A-Z' 'a-z' | sed 's/\.[^.]*$//')`.
16. (Think!) Why can `x=$(<file)` be faster than `x=$(cat file)`, although both use `$( )`?
17. (Think!) Why does the demo run the fast function **20× more times** than the slow one in `versus`?
18. (Think!) Why does `xargs -P 4` give almost no speed-up for a CPU-heavy job on a 1-core machine, but a big one for `sleep` or network jobs?
19. (Think!) Name three situations where you should **not** optimize a Bash script.
20. 🐍 In Python: time `os.path.basename(p)` against `p.rsplit("/", 1)[-1]` with `timeit`, and write the memoized `square` of exercise 11 with `functools.lru_cache`.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# helpers used below
t() { T=${EPOCHREALTIME/[.,]/}; }
w() { echo "$1: $(( (${EPOCHREALTIME/[.,]/} - T) / 1000 )) ms"; }

# 1
time sleep 0.2
s=${EPOCHREALTIME/[.,]/}; sleep 0.2; e=${EPOCHREALTIME/[.,]/}; echo "$(( (e - s) / 1000 )) ms"

# 2
p=/var/log/app/server.log.gz
echo "${p##*/}"                    # server.log.gz   (basename)
echo "${p%/*}"                     # /var/log/app    (dirname)
f=${p##*/}; echo "${f%%.*}"        # server          (%% strips ALL extensions; %.* only the last: server.log)

# 3
s="Hello World"; echo "${s^^} ${s,,} ${#s}"

# 4
echo "$EPOCHSECONDS"; printf '%(%F %T)T\n' -1

# 5
bench() {
    local n=$1 fn=$2 i start end
    start=${EPOCHREALTIME/[.,]/}
    for (( i = 0; i < n; i++ )); do "$fn"; done > /dev/null 2>&1
    end=${EPOCHREALTIME/[.,]/}
    NS_PER=$(( (end - start) * 1000 / n ))
}
P=/a/b/c.txt
slow() { x=$(basename "$P"); }
fast() { x=${P##*/}; }
bench 200 slow;  a=$NS_PER
bench 4000 fast; b=$NS_PER
echo "slow $a ns, fast $b ns, about $(( a / (b > 0 ? b : 1) ))x faster"

# 6
counter=0
to_upper()     { counter=$((counter + 1)); REPLY=${1^^}; }
to_upper_ref() { local -n out=$2; out=${1^^}; }
to_upper abc; echo "$REPLY counter=$counter"       # ABC counter=1   -> ran in THIS shell
to_upper_ref abc res; echo "$res"                  # ABC
x=$(to_upper abc); echo "counter=$counter"         # still 1 -> the $( ) copy incremented its own counter

# 7
seq 1 10000 > nums.txt
t; s=0; while read -r n; do (( s += n )); done < nums.txt; echo "$s"; w "while read"
t; mapfile -t a < nums.txt; s=0; for n in "${a[@]}"; do (( s += n )); done; echo "$s"; w "mapfile"
t; awk '{ s += $1 } END { print s }' nums.txt; w "awk"

# 8   (in a script. In an interactive terminal lastpipe needs: set +m)
n=0; cat nums.txt | while read -r _; do ((n++)); done; echo "$n"              # 0
n=0; while read -r _; do ((n++)); done < nums.txt; echo "$n"                   # 10000  (fix 1: redirect)
n=0; shopt -s lastpipe; cat nums.txt | while read -r _; do ((n++)); done       # fix 2: lastpipe
shopt -u lastpipe; echo "$n"                                                   # 10000

# 9
printf 'a b\nc d e\nf\n' > words.txt
w1=($(cat words.txt)); echo "${#w1[@]}"            # 6 (wrong: split on every space)
mapfile -t w2 < words.txt; echo "${#w2[@]}"        # 3

# 10
names=(); for i in {1..200}; do names+=("f$i.tmp"); done
t; for n in "${names[@]}"; do touch -- "$n"; done; w "touch loop"
rm -f -- "${names[@]}"
t; touch -- "${names[@]}"; w "one touch"
rm -f -- "${names[@]}"

# 11
computed=0
slow_square() { sleep 0.01; computed=$((computed + 1)); REPLY=$(( $1 * $1 )); }
declare -A memo
square() {
    if [[ -v memo[$1] ]]; then
        REPLY=${memo[$1]}
    else
        slow_square "$1"
        memo[$1]=$REPLY
    fi
}
t; for (( i = 0; i < 50; i++ )); do square $(( i % 5 )); done; w "memoized"
echo "real computations: $computed"                # 5 (without the cache: 50)

# 12
pool() {
    local max=$1 item running=0
    shift
    while IFS= read -r item; do
        if (( running >= max )); then wait -n; running=$((running - 1)); fi
        "$@" "$item" &
        running=$((running + 1))
    done
    wait
}
job() { sleep 0.1; }
t; printf '%s\n' {1..10} | pool 5 job; w "pool 5"     # about 200 ms

# 13   (not in a pipeline, so the counter survives: use < <(...) )
failures=0
pool2() {
    local max=$1 item running=0
    shift
    failures=0
    while IFS= read -r item; do
        if (( running >= max )); then
            wait -n || failures=$((failures + 1))
            running=$((running - 1))
        fi
        "$@" "$item" &
        running=$((running + 1))
    done
    while (( running > 0 )); do
        wait -n || failures=$((failures + 1))
        running=$((running - 1))
    done
}
fail_if_even() { sleep 0.05; (( $1 % 2 )); }       # odd -> status 0, even -> status 1
pool2 4 fail_if_even < <(printf '%s\n' {1..10})
echo "failures=$failures"                          # 5

# 14
cat > prof.sh << 'EOF'
exec 7> "$1"; BASH_XTRACEFD=7; PS4='+ ${EPOCHREALTIME} L${LINENO}: '
set -x
sleep 0.1
for i in 1 2 3 4 5; do x=$(date +%s); done
sleep 0.05
set +x
EOF
bash prof.sh trace.log
awk '/^\+/ { split($2, t, "."); if (b == "") b = t[1]; us = (t[1] - b) * 1000000 + (t[2] + 0)
             if (p != "") tot[pl] += us - p
             p = us; pl = $3 }
     END { for (l in tot) printf "%8.1f ms  %s\n", tot[l] / 1000, l }' trace.log | sort -rn | head -3

# 15
awk 'BEGIN { for (i = 1; i <= 500; i++) printf "/photos/2026/IMG_%04d.JPG\n", i }' > names.txt
slow15() { while IFS= read -r p; do b=$(basename "$p" | tr 'A-Z' 'a-z' | sed 's/\.[^.]*$//'); done < names.txt; }
fast15() { local p; while IFS= read -r p; do b=${p##*/}; b=${b%.*}; b=${b,,}; done < names.txt; }
t; slow15; w "slow"; echo "$b"
t; fast15; w "fast"; echo "$b"                      # both: img_0500

# 16
# $(<file) makes the forked subshell read the file itself. $(cat file) forks AND executes the program
# /bin/cat (load, dynamic linking, start-up), then the output travels through a pipe.

# 17
# The fast version finishes in microseconds, too short for one clean measurement (clock granularity,
# noise). Running it many more times gives a stable per-call number; the result is divided by the
# number of calls, so the comparison stays fair.

# 18
# A CPU-heavy job needs the CPU the whole time. With one core, four processes just take turns, so the
# total work is the same. A sleeping / network job needs no CPU while it waits, so four of them can
# wait at the same time.

# 19
# (1) it already runs fast enough (a daily job of 0.5 s); (2) you have not measured, so you do not know
# the hot spot; (3) the code runs once and the optimization makes it harder to read or less safe
# (e.g. dropping quotes); (4) the real cost is a slow network/command, not Bash itself.

# 20
python3 - << 'EOF'
import timeit, os, time
from functools import lru_cache
p = "/a/b/c.txt"
print("os.path.basename:", round(timeit.timeit(lambda: os.path.basename(p), number=200000), 3), "s / 200000")
print("rsplit          :", round(timeit.timeit(lambda: p.rsplit("/", 1)[-1], number=200000), 3), "s / 200000")

@lru_cache(maxsize=None)
def square(n):
    time.sleep(0.01)
    return n * n

t0 = time.perf_counter()
for i in range(50):
    square(i % 5)
print(round((time.perf_counter() - t0) * 1000), "ms;", square.cache_info())   # misses=5 hits=45
EOF
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `EPOCHREALTIME: unbound variable` or an empty value | Bash older than 5.0 (macOS ships 3.2) | `brew install bash`, or use `date +%s.%N` as a fallback |
| `value too great for base` / arithmetic error with `EPOCHREALTIME` | decimal point left in the number, or a comma locale | `${EPOCHREALTIME/[.,]/}` |
| the counter is 0 after the loop | the loop ran in a pipeline subshell | `done < file`, `< <(cmd)`, `shopt -s lastpipe` |
| `lastpipe` does nothing in a terminal | job control is on | use it in scripts, or `set +m` first |
| `Argument list too long` | more arguments than `ARG_MAX` | `printf '%s\0' ... \| xargs -0` |
| parallel output is garbled | many jobs write to the same stream | one output file per job, or print one full line at a time |
| `xargs: bash: command not found` for a function | functions are not inherited | `export -f fn`, and use `bash -c 'fn'` |
| the "fast" version gives another result | different splitting, quoting, or locale | compare outputs (`cmp`, `diff`) before trusting a speed-up |
| the benchmark says 0 ns | the loop count is too small for the clock | increase N |
| `wait: pid N is not a child of this shell` | `wait` used in a different subshell than the job | start and wait in the same shell |
| `pool` never waits, starts 1000 jobs | the `running` counter is updated in a pipeline subshell | keep the counter in the same shell as the loop |

---

## 💡 Habits of pro coders

1. **Measure, then change one thing, then measure again.** Keep the old version until the new one is proven faster **and** correct.
2. **Count processes, not lines of code.** Each `$( )` and each external command in a loop is a cost.
3. **Parameter expansion first** for names, extensions, case, length, replace.
4. **Give big data to one tool** (`awk`, `sort`, `grep`, `jq`), not to a Bash loop.
5. **Return values with `REPLY`/`printf -v`/namerefs** in hot functions.
6. **Batch and cache:** one call for many items; compute repeated answers once.
7. **Parallelize waiting**, not CPU work beyond `nproc`; keep the number of parallel jobs bounded.
8. **Know when to stop:** fast enough is a feature; readable code beats a 2% gain.

## 📚 Extra resources

- **`help mapfile`**, **`help wait`**, **`help printf`**, **`man bash`** (variables `EPOCHREALTIME`, `EPOCHSECONDS`, `PS4`, `BASH_XTRACEFD`; the `shopt` list for `lastpipe`)
- **`man xargs`** (`-0 -P -n -I`), **`man find`** (`-exec ... {} +`)
- **mywiki.wooledge.org/BashFAQ** (reading files line by line, parsing `ls`, arrays) and **/BashPitfalls**
- **github.com/sharkdp/hyperfine** (command-line benchmarking) and **github.com/BurntSushi/ripgrep**
- **gnu.org/software/parallel** (GNU `parallel` tutorial)
- **brendangregg.com** (performance and `strace`/`perf` methods)

## 🧠 Self-check

1. Which is about 1000× cheaper in Bash: a builtin or an external command? Why?
2. Replace `$(basename "$p")`, `$(echo "$s" | tr a-z A-Z)`, and `$(date +%s)` with fork-free versions.
3. Why is `x=$(myfunc)` slower than `myfunc; x=$REPLY`?
4. Why is one `awk` better than a `while read` loop for 100,000 lines?
5. What goes wrong with `cat file | while read ...; ((n++))`, and what are two fixes?
6. When does `xargs -P` help a lot, and when does it not?
7. How do you find the slowest line of a script with `PS4`?

## ➡️ Next: Lesson 48 — Bash + Python Together (calling Python from Bash, JSON between them, `venv` automation, when Bash and when Python)
