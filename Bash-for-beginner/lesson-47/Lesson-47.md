# Lesson 47 — Performance Engineering

**Level 10 · Engineering · Time: ~90 minutes**

---

## 🎯 What you will learn

- How to **measure** a script: `time`, `TIMEFORMAT`, `SECONDS`, `EPOCHSECONDS`, **`EPOCHREALTIME`**, and a tiny **benchmark harness**
- Why **forks** (starting processes) are the number one cost in Bash, and how to replace them with **expansions and builtins**
- Returning values **without a subshell**: `REPLY`, `printf -v`, namerefs
- **Loops vs one process:** `while read` vs `mapfile` vs `awk` (the difference can be 1000×)
- Pipelines, **subshells**, and `lastpipe`
- **Batching** (`xargs`, `find -exec {} +`), **caching** (associative arrays), and **parallel patterns** (`xargs -P`, a `wait -n` job pool)
- **Profiling** a whole script with `PS4` and `BASH_XTRACEFD`
- Knowing **when to stop** optimizing, and when to leave Bash

> Bash is not slow because it is a bad language. Bash is slow **when you use it as a calculator or a data processor**. It is fast when you use it as **glue** that starts a few well-chosen programs. Most speed-ups are the same trick: **start fewer processes.**

---

## 1. Rule zero: measure first

> "Premature optimization is the root of all evil." Do not rewrite anything until a measurement shows where the time goes. A script that runs once a day in 0.4 seconds is **already fast enough**: leave it alone.

### The `time` keyword

```bash
time ./myscript.sh
# real  0m0.412s    wall-clock time: what you feel
# user  0m0.030s    CPU time in your code
# sys   0m0.050s    CPU time in the kernel (starting processes, reading files)
```

`real` much bigger than `user + sys` means the script is **waiting** (network, disk, `sleep`, a slow command). `user + sys` close to `real` means it is **busy** computing or starting processes. `time` is a Bash **keyword**, so it can time a whole pipeline (`time a | b`) and a block (`time { ...; }`). Customize it with `TIMEFORMAT='real %3R s  user %3U s  sys %3S s'`.

### Clocks inside Bash (no fork!)

| Variable | Gives | Example |
|----------|-------|---------|
| `SECONDS` | whole seconds since the shell started (assign to reset) | `SECONDS=0; ...; echo "$SECONDS s"` |
| `EPOCHSECONDS` | whole seconds since 1970 (Bash 5.0+) | replaces `$(date +%s)` |
| **`EPOCHREALTIME`** | seconds **with microseconds** (Bash 5.0+) | `1760000000.123456` |
| `printf '%(%F %T)T' -1` | formatted "now" (no `date`) | `2026-10-23 14:05:09` |

Time a section in **integer microseconds** (no `bc`, no fork):

```bash
start=${EPOCHREALTIME/[.,]/}          # drop the dot (a comma in some locales)
do_the_work
end=${EPOCHREALTIME/[.,]/}
echo "took $(( (end - start) / 1000 )) ms"
```

### A tiny benchmark harness

```bash
bench() {                 # bench N function   ->  NS_PER = nanoseconds per call
    local n=$1 fn=$2 i start end
    start=${EPOCHREALTIME/[.,]/}
    for (( i = 0; i < n; i++ )); do "$fn"; done > /dev/null 2>&1
    end=${EPOCHREALTIME/[.,]/}
    NS_PER=$(( (end - start) * 1000 / n ))
}
```

Benchmarking rules: use **realistic data**; run **more than once** (the first run warms the disk cache); compare **ratios**, not absolute numbers (your laptop and a server differ); change **one thing at a time**; and remember that a fast operation needs **many repetitions** to be measurable.

---

## 2. The big idea: processes are expensive, builtins are cheap

Every time Bash runs an external command (`basename`, `date`, `tr`, `wc`...) it must **fork** a new process, **exec** the program, wait, and collect the output. Every `$( )` also forks a **subshell**, even if the command inside is a builtin. That costs roughly **1 millisecond**. A builtin or expansion costs roughly **1 microsecond**. That is a **1000×** gap.

The demo script (`Code.sh`, Part 1) measured these on a small machine. Yours will differ, but the shape will be the same:

| Slow (forks) | Fast (no fork) | Speed-up (typical) |
|--------------|----------------|--------------------|
| `$(basename "$p")` | `${p##*/}` | 100× |
| `$(dirname "$p")` | `${p%/*}` | 200× |
| `$(echo "$s" \| tr a-z A-Z)` | `${s^^}` | 300× |
| `$(echo -n "$s" \| wc -c)` | `${#s}` | 400× |
| `$(date +%s)` | `$EPOCHSECONDS` | 250× |
| `$(expr 3 + 4)` | `$(( 3 + 4 ))` | 250× |
| `$(cat file)` | `$(<file)` (a subshell, but no program) | 100× |
| `x=$(printf '%05d' 42)` | `printf -v x '%05d' 42` | 40× |
| `x=$(myfunc)` | `myfunc; x=$REPLY` | 20× |

Your toolbox of **fork-free** operations (all from Lessons 10, 16, 25, 26):

- `${var##*/}` `${var%/*}` `${var%.*}` `${var#prefix}` → basename, dirname, extension
- `${var//old/new}` `${var^^}` `${var,,}` `${#var}` `${var:2:5}` → replace, case, length, slice
- `$(( ))` and `(( ))` → integer math (no `expr`, no `bc` for integers)
- `[[ ]]` and `=~` → tests and regex (no `grep -q` on a variable)
- `printf -v var` → formatting into a variable
- `read -r a b c <<< "$line"` → splitting a line (no `cut`/`awk` per line)
- `mapfile -t array < file` → reading lines
- `case` → matching patterns (no `echo | grep`)
- `${arr[@]}`, `declare -A` → data structures

### Returning values without `$( )`

A function that "returns" text with `echo` forces callers to use `$(...)`, which forks. Return through a variable instead:

```bash
upper_slow()  { echo "${1^^}"; }          # caller:  x=$(upper_slow "$s")      ← forks
upper_fast()  { REPLY=${1^^}; }           # caller:  upper_fast "$s"; x=$REPLY ← no fork
upper_into()  { local -n out=$2; out=${1^^}; }    # caller: upper_into "$s" x   (nameref, Lesson 29)
```

`REPLY` is the built-in default variable of `read` and `select`; many pros reuse it as a "return register". Choose one convention and document it in the function's comment.

---

## 3. Loops vs one process

A Bash loop runs **one interpreted step at a time** (and `read` reads one byte at a time from a pipe). It is perfect for tens or hundreds of items and terrible for hundreds of thousands. In the demo, summing a column of **20,000** lines took:

| Method | Time (typical) |
|--------|----------------|
| `while IFS=, read -r a b c; do (( sum += c )); done < file` | ~130 ms |
| `mapfile -t rows < file` then `for r in "${rows[@]}"` | ~75 ms |
| `awk -F, '{ s += $3 } END { print s }' file` | **~4 ms** |

And the classic mistake: **a fork per line**.

```bash
# 5,000-line access log, count how often each status code appears
declare -A count
while IFS= read -r line; do
    code=$(echo "$line" | cut -d' ' -f9)         # 2 forks per line = 10,000 processes
    ((count[$code]++))
done < access.log                                 # ≈ 10 seconds

while read -r _ _ _ _ _ _ _ _ code _; do ((count[$code]++)); done < access.log   # ≈ 80 ms (no forks)
awk '{ n[$9]++ } END { for (k in n) print k, n[k] }' access.log                  # ≈ 7 ms (one process)
```

Same answer, **1400× apart**. The ladder of choices:

1. **Best:** one `awk` / `sed` / `sort | uniq -c` / `grep -c` / `cut` / `jq` process for the whole file.
2. **Good:** one Bash loop using only builtins (`read`, expansions, `(( ))`).
3. **Bad:** a loop that starts a process per item.

`read` tips: always `IFS= read -r line` (keeps spaces and backslashes); `read -r a b c rest` splits into fields with no `cut`; `mapfile -t` (alias `readarray`) loads all lines in one builtin call; `mapfile -d '' -t files < <(find ... -print0)` reads NUL-separated names safely.

> **When is a Bash loop fine?** For a few hundred items, or when each item needs a *real* command anyway (`ssh`, `curl`, `git`). The fork per item is then not the bottleneck: the command is.

---

## 4. Pipelines and subshells

Every part of a pipeline runs in its **own process** (a subshell). Two consequences:

```bash
count=0
cat file | while read -r _; do ((count++)); done
echo "$count"           # 0 !  the loop ran in a subshell; its variable changes are lost
```

Fixes: **redirect** instead of piping (`done < file`, no useless `cat`), feed a loop from a command with **process substitution** (`done < <(cmd)`), or run `shopt -s lastpipe` so the **last** part of a pipeline runs in the current shell (works in scripts, where job control is off). Fewer pipeline stages also means fewer processes: `grep x file | wc -l` → `grep -c x file`; `cat f | sort | uniq` → `sort -u f`; `sed ... | sed ...` → one `sed -e ... -e ...`.

### Reading into arrays: the wrong way

```bash
files=($(cat list.txt))      # ❌ splits on EVERY space and expands globs: wrong count, forks cat
mapfile -t files < list.txt  # ✅ one element per line, no fork, spaces preserved
```

---

## 5. Batch the work

Starting 300 processes to do 300 small jobs is wasteful when **one** process can take 300 arguments:

```bash
for f in "${names[@]}"; do touch "$f"; done     # 300 processes   ≈ 400 ms
touch "${names[@]}"                             # 1 process       ≈ 3 ms
```

There is a limit on one command line (`getconf ARG_MAX`, often 2 MB), so for **huge** lists let `xargs` cut them into batches:

```bash
printf '%s\0' "${names[@]}" | xargs -0 touch            # batches automatically
find . -name '*.tmp' -print0 | xargs -0 rm --            # many files per rm
find . -name '*.tmp' -exec rm -- {} +                    # same idea: '+' batches (';' does not!)
```

---

## 6. Cache what you already know

If the same expensive answer is asked many times, compute it once and remember it in an **associative array** (a dictionary, Lesson 15):

```bash
declare -A cache
cached_len() {                                    # result in REPLY
    if [[ -v cache[$1] ]]; then
        REPLY=${cache[$1]}                        # hit: instant
    else
        REPLY=$(expensive_command "$1")           # miss: compute once
        cache[$1]=$REPLY
    fi
}
```

In the demo, 400 calls with only 5 different inputs ran the slow command **400 times** without the cache and **5 times** with it (about **70× faster**). The same idea at the top of a script: run `$(uname -s)`, `$(date)`, `$(hostname)`, `$(command -v jq)` **once**, store them in variables, and reuse them. Cache invalidation is the hard part: only cache answers that cannot change during the run.

---

## 7. Parallel patterns

Fork-per-item is slow, but sometimes the *work* is slow (network, disk, `ssh`, API calls) and independent. Then **overlap the waiting**:

```bash
# xargs: easiest. -P = how many at once, -n 1 = one item per command
printf '%s\n' "${urls[@]}" | xargs -P 4 -n 1 curl -fsS -O

# own job pool with wait -n (Lesson 20): at most MAX jobs run at once
pool() {                                   # pool MAX cmd... : items on stdin
    local max=$1 item running=0; shift
    while IFS= read -r item; do
        if (( running >= max )); then wait -n; running=$((running - 1)); fi
        "$@" "$item" &
        running=$((running + 1))
    done
    wait
}
```

Demo result: 8 jobs of 0.1 s took **0.8 s** one by one, **0.2 s** with 4 at a time, **0.1 s** with 8 at once. Rules for parallel work:

- It helps when jobs **wait**. For **CPU-heavy** work the limit is your core count (`nproc`).
- Output from parallel jobs **interleaves**: write each job's result to its own file or use `xargs -P` with a tool that prints one line at a time.
- Jobs must be **independent** (no shared variables: they are separate processes) and **idempotent** (safe to retry).
- Do not hammer a server: keep `MAX` small, respect rate limits.
- Export functions for `bash -c` children with `export -f fn`.
- `wait -n` returns the exit status of the job that finished first; to collect failures, check it (`wait -n || failed=1`).
- GNU `parallel` is a more powerful alternative (not always installed).

---

## 8. Profile a whole script with `PS4`

`set -x` prints each command before running it. The prompt `PS4` controls the prefix of those trace lines, so putting a **timestamp** in it turns `set -x` into a profiler:

```bash
exec 7> trace.log                 # trace goes to a file, not the screen
BASH_XTRACEFD=7
PS4='+ ${EPOCHREALTIME} L${LINENO}: '
set -x
... the code you want to profile ...
set +x
```

A trace line looks like `+ 1792746311.351512 L8: for i in 1 2 3`. The time until the **next** line is how long that command took. A short `awk` adds the gaps up per line number and sorts them (this is `profile()` in `Code.sh`, Part 8):

```
   201.8 ms   1 cmds  L7:  sleep 0.2
    51.7 ms   1 cmds  L10: sleep 0.05
     7.2 ms  12 cmds  L8:  for i in 1 2 3
```

Now you know **which line** to fix. Other tools: `strace -c -f -e trace=process bash script.sh` (counts forks and execs), `ltrace`, `perf`, and `hyperfine 'cmd1' 'cmd2'` (compares commands statistically). `PS4` with `$LINENO`, `${FUNCNAME[0]}`, and `$BASH_SOURCE` also shows *where* a slow call came from.

---

## 9. More cheap wins

| Trick | Why |
|-------|-----|
| `LC_ALL=C sort`, `LC_ALL=C grep` | skip Unicode collation: often 2–10× faster on big files (it changes sort order: bytes, not alphabet) |
| `grep -F` for fixed text, `grep -m1`, `head -n1` | no regex engine; stop at the first match |
| `sort -u`, `grep -c`, `cut` instead of longer pipelines | fewer processes |
| `for ((i=1; i<=n; i++))` or `{1..1000}` instead of `$(seq 1 1000)` | `seq` is a fork and builds all numbers first |
| `[[ -f $f ]]` instead of `$(ls $f)` | builtin test |
| `command -v tool` instead of `which tool` | builtin, no process |
| `s+=text` in a loop instead of `s="$s$(...)"` | no subshell per round |
| start with `#!/bin/sh` only if the script is truly POSIX | `dash` starts faster, but loses arrays and `[[ ]]` |
| read a file **once** into a variable or array, not once per question | fewer system calls |
| avoid `export` of huge variables or arrays | every child copies the environment |

---

## 10. When to leave Bash

| Situation | Better tool |
|-----------|-------------|
| process **millions** of lines | `awk`, `sort`, `grep`, or a compiled tool (`rg`, `jq`) |
| JSON/YAML/CSV with nested data or quoting rules | `jq`, `yq`, Python |
| decimals, statistics, dates in many time zones | Python, `awk`, `bc` |
| many data structures, classes, tests, packages | Python (Lesson 48) |
| must run in **milliseconds**, thousands of times a second | a compiled language |
| it already works and is fast enough | **leave it alone** |

A good professional habit: write the **first version in Bash** (fast to write), **measure**, fix the hot spot with the ladder above, and move to Python only when the *logic* (not the speed) gets complicated.

> 🐍 **Python bridge:** `time.perf_counter_ns()` ↔ `EPOCHREALTIME`; the `timeit` module ↔ the `bench` function; `cProfile` ↔ the `PS4` profiler; `@functools.lru_cache` ↔ the associative-array cache; `ThreadPoolExecutor` / `multiprocessing.Pool` ↔ `xargs -P` / the `wait -n` pool; "avoid a Python loop, use a list comprehension or NumPy" ↔ "avoid a Bash loop, use one `awk`". And a trap in the other direction: **calling `python3 -c ...` once per line is a fork per line too** (Python starts in ~20 ms, 20× slower than a Bash fork), so pass Python the **whole file** once.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| optimizing before measuring | wasted time, uglier code | `time`, `EPOCHREALTIME`, `PS4` |
| `$(basename ...)`, `$(dirname ...)` in a loop | fork per item | `${p##*/}`, `${p%/*}` |
| `echo "$x" \| cut/awk/sed` per line | 2 forks per line | `read -r a b c`, expansions, or one `awk` for all lines |
| `cat file \| while read` | subshell, lost variables, useless process | `done < file` or `lastpipe` |
| `arr=($(cmd))` | word splitting + globbing, wrong elements | `mapfile -t arr < <(cmd)` |
| `x=$(func)` to get a value | subshell per call | `REPLY`, `printf -v`, nameref |
| `find ... -exec cmd {} \;` on thousands of files | one process per file | `-exec cmd {} +` or `-print0 \| xargs -0` |
| `for i in $(seq 1 100000)` | fork and a huge string | `for ((i=1; i<=100000; i++))` |
| parallel jobs writing to the same file | garbled lines | one output file per job, merge later |
| `EPOCHREALTIME` with a comma locale | arithmetic error | `${EPOCHREALTIME/[.,]/}` |
| measuring once | noise, cold cache | repeat and compare ratios |
| micro-optimizing code that runs once | no visible gain | optimize the **hot** loop only |
| huge `ARG_MAX` list on one command line | `Argument list too long` | `xargs` / `find -exec +` |

---

## ✅ Summary

- **Measure first:** `time`, `TIMEFORMAT`, `SECONDS`, `EPOCHSECONDS`, `EPOCHREALTIME`, a `bench` function, and a `PS4` profiler with `BASH_XTRACEFD`
- A **fork costs about a millisecond**, a builtin about a microsecond: replace `basename`, `dirname`, `tr`, `wc -c`, `date +%s`, `expr` with **expansions, `$(( ))`, `EPOCHSECONDS`**
- **Return values** with `REPLY`, `printf -v`, or namerefs, not `$( )`
- **Do not loop over big data in Bash:** one `awk`/`sed`/`sort`/`grep` for the whole file; `mapfile` and `read -r a b c` when a loop is needed
- Avoid pointless **subshells** (`cat | while`), use `lastpipe` and `< <(cmd)`
- **Batch** arguments (`xargs -0`, `find -exec +`), **cache** repeated answers (associative arrays), and **overlap waiting** with `xargs -P` or a `wait -n` pool
- Know when to **stop** (fast enough) and when to **leave Bash** (Python, Lesson 48)

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**. Next lesson: **Bash + Python together**.
