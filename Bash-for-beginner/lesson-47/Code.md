# Lesson 47 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **6 to 10 seconds** (it really runs hundreds of processes to measure them). Safe: everything happens in `~/bash-practice/lesson47-demo`, deleted at the end. It needs **Bash 5+** for `EPOCHREALTIME` and `wait -n`; with an older Bash it prints a message and stops cleanly.

> **Read the numbers as ratios.** Your milliseconds will differ from the ones below (and differ on every run). What stays the same is the *shape*: forks are about 100× to 400× slower than expansions, and one `awk` beats a Bash loop by 20× to 30× or more.

---

## The helpers at the top

| Helper | What it does |
|--------|--------------|
| `now_us` | puts the current time in microseconds into `NOW_US` (`${EPOCHREALTIME/[.,]/}` deletes the dot; the `[.,]` also accepts a comma for other locales) |
| `t0` / `ms_since` | a stopwatch: `t0` starts it, `ms_since` puts the elapsed milliseconds in `MS` |
| `bench N fn` | runs the function `fn` N times with output discarded and stores the **nanoseconds per call** in `NS_PER` |
| `ratio SLOW FAST` | integer division with one decimal (`116.2x`), no `bc` needed |
| `versus N slow fast label` | benchmarks both. The fast one runs **20× more times** (otherwise it finishes too quickly to measure) and the per-call times are compared |
| `check` | prints one aligned result line |

The measurement code itself uses **only builtins** (`${EPOCHREALTIME}`, `$(( ))`), so the stopwatch does not disturb what it measures.

---

## Part 0: measure first

| Code | Result |
|------|--------|
| `time sleep 0.1` with `TIMEFORMAT=...` | `real 0.102 s`, `user` and `sys` near zero: the script was **waiting**, not computing |
| difference of two `EPOCHREALTIME` values around `sleep 0.05` | about **51** ms |
| `(( EPOCHSECONDS > 1700000000 ))` | `yes`: whole seconds since 1970, no `date` process |
| `SECONDS=0; sleep 1; echo $SECONDS` | `1`: Bash counts seconds by itself |

---

## Part 1: avoid forks

Nine pairs, each measured as nanoseconds per call (typical output on a small machine):

```
   $(basename) vs ${p##*/}          1446913 ns     12442 ns   116.2x
   $(dirname) vs ${p%/*}            1328280 ns      5989 ns   221.7x
   echo|tr vs ${s^^}                1718313 ns      5590 ns   307.3x
   $(cat f) vs $(<f)                1299593 ns     11891 ns   109.2x
   $(date +%s) vs EPOCHSECONDS      1315773 ns      4721 ns   278.7x
   $(expr) vs $(( ))                1340806 ns      4878 ns   274.8x
   echo|wc -c vs ${#s}              1952553 ns      4876 ns   400.4x
   x=$(fn) vs fn; x=$REPLY           335120 ns     15506 ns   21.6x
   x=$(printf) vs printf -v          430180 ns     10539 ns   40.8x
```

- **Left column** (~1.3 ms): an external program. **Middle column** (~5 µs): the Bash-only way.
- `echo | tr` and `echo | wc` cost the most because they start **two** processes joined by a pipe.
- `x=$(fn)` is the cheapest "slow" case (0.3 ms) because only a **subshell** is created, not a new program, but it is still ~20× slower than setting `REPLY`.
- `$(<f)` is not zero-cost (Bash forks a subshell to read the file) but avoids starting `cat`. For a true zero-fork read: `IFS= read -r -d '' x < file`.
- The functions `s_*` (slow) and `f_*` (fast) all write to `x`, so each pair does the same job. The harness calls them with `"$fn"`, which is why they are functions, not strings.

---

## Part 2: a loop over 20,000 lines

`data.csv` is made by one `awk` (`id,userN,score`). Three ways to sum column 3:

```
   while IFS=, read   sum=1000011                     -> 126 ms
   mapfile + for      sum=1000011                     -> 74 ms
   awk -F, (1 process) sum=1000011                    -> 4 ms
   all three agree                                    -> yes
```

- `while IFS=, read -r id name score` splits each line into three variables with **no** external command. Still, Bash executes the loop body **20,000 times**, interpreting each step.
- `mapfile -t rows < data.csv` loads the file in one builtin call; `${r##*,}` removes everything up to the last comma. Fewer steps per line, so faster.
- `awk` reads the file **once, in compiled C code**. The three results are compared to prove they compute the same thing (always check that a "faster" version is still correct).
- The three functions run inside `$(...)`, so each measurement includes one subshell. That is a tiny fixed cost.

---

## Part 3: the pipeline subshell

```
   cat file | while ...; count after the loop         -> 0   <- changes are lost, plus a useless cat
   while ...; done < file; count after the loop       -> 40
   shopt -s lastpipe (last pipe part in this shell)   -> 40
```

In the first case the `while` is the **last part of a pipeline**, so it runs in a subshell and `count` there is a copy: the real `count` stays `0`. A redirection (`< file`) keeps the loop in the main shell. With `shopt -s lastpipe` Bash runs the last part in the current shell too (it only works when job control is off, which is true in scripts but not in an interactive terminal). The script turns it back off with `shopt -u lastpipe`.

---

## Part 4: reading lines into an array

`words.txt` has **3 lines** (`a b`, `c d e`, `f`):

```
   arr=($(cat words.txt))   (file has 3 lines)        -> 6 elements   <- wrong
   mapfile -t arr < words.txt                         -> 3 elements
   arr[1] keeps its spaces                            -> 'c d e'
```

`arr=($(...))` runs `cat`, then **splits the text on every space and newline** (and expands `*` globs) so the 3 lines became 6 words. `mapfile -t` gives exactly one element per line and removes the newline (`-t`).

---

## Part 5: batching

```
   touch in a loop (300 processes)                    -> 417 ms
   touch "${names[@]}" (1 process)                    -> 3 ms
   printf %s\0 | xargs -0 touch (any amount)          -> 6 ms
   ARG_MAX (limit for one command line, bytes)        -> 2097152 -> use xargs for huge lists
```

Same 300 files, **~140× faster** with one process. `"${names[@]}"` expands to 300 separate, correctly quoted arguments. The limit for one command line is `ARG_MAX` (here 2 MB). Past that, `xargs` splits the list into batches for you; `printf '%s\0'` and `xargs -0` keep strange file names (spaces, newlines) safe. The script deletes the files between tests so each test starts from the same state.

---

## Part 6: cache in an associative array

```
   400 calls, no cache                                -> 400 real computations, 891 ms
   400 calls, with cache                              -> 5 real computations, 13 ms
```

`slow_len` runs `echo | wc -c` (two forks) and counts how often it really ran (`computed`). `cached_len` first asks `[[ -v cache[$1] ]]` ("is this key set?"); on a hit it copies the stored value into `REPLY`, on a miss it calls `slow_len` and stores the result. With 5 different words repeated 400 times, only **5** real computations are needed. `$(( $(...) ))` around the `wc` result removes the spaces some systems add (macOS pads the number).

Because the cache lives in the shell's memory, it works only inside one run of the script and only in the current shell (not inside `$( )`, which is another reason to return values with `REPLY`).

---

## Part 7: parallel patterns

```
   8 jobs of 0.1 s, one after another                 -> 813 ms (about 800)
   xargs -P 4 (4 at a time)                           -> 225 ms (about 200)
   pool 4 (own job pool with wait -n)                 -> 217 ms (about 200)
   pool 8 (all at once)                               -> 113 ms (about 100)
```

- The job is `sleep 0.1`: a job that **waits**. Waiting uses no CPU, so overlapping it is free, even on a machine with one core (the script prints `nproc`).
- `export -f job` makes the function visible to the `bash -c` that `xargs` starts.
- `pool MAX cmd...` reads items from stdin and starts `cmd item &`. A counter tracks running jobs; when it reaches `MAX`, `wait -n` blocks until **any one** job finishes, and the counter drops. The final `wait` waits for the rest. It uses no `jobs | wc -l` (that would fork on every round).
- For **CPU-bound** work (compressing, hashing) the speed-up is capped by the number of cores.

---

## Part 8: profile with PS4

`slow.sh` (written by the script) starts with:

```bash
exec 7> "$1"                        # open file descriptor 7 on the trace file
BASH_XTRACEFD=7                     # send set -x output there, not to the screen
PS4='+ ${EPOCHREALTIME} L${LINENO}: '
set -x
```

Every traced command is printed as `+ <timestamp> L<line>: <command>`. A `++` prefix (a doubled `+`) marks a command inside `$( )`. The first lines of the trace:

```
      ++ 1792746329.201905 L6: date +%s
      + 1792746329.203102 L6: a=1792746329
      + 1792746329.203128 L7: sleep 0.2
      + 1792746329.404897 L8: for i in 1 2 3
```

Between `L7: sleep 0.2` and `L8:` there are 201 ms: that is the sleep. `profile()` is an `awk` program that:

1. splits the timestamp at the dot and turns it into **microseconds since the first line** (no precision lost),
2. for each trace line, adds the gap to the **next** line to the total of its source line (`total[prevline] += us - prev`),
3. remembers the **first** command seen for each line number, and prints `total ms, number of traced commands, line, command`.

`sort -rn` puts the slowest first:

```
          201.8 ms   1 cmds  L7:  sleep 0.2
           51.7 ms   1 cmds  L10: sleep 0.05
            7.2 ms  12 cmds  L8:  for i in 1 2 3
            1.2 ms   2 cmds  L6:  date +%s
```

The two `sleep` lines lead because they really wait. The loop on L8 is third: 12 traced commands (3 rounds × `echo`, `tr`, the assignment and so on), several milliseconds in forks. In a real script the top of this list is where to spend your effort.

---

## Part 9: the decision guide

A printed checklist (is it slow enough to matter? measure, fewer processes, fewer loops, batch, cache, overlap waiting, and finally leave Bash). Then the script removes its demo folder.

---

## 🧪 Experiments

1. Add a pair to `versus`: `$(wc -l < file)` vs `mapfile -t a < file; ${#a[@]}`. Which is faster for a 40-line file? For a 200,000-line file?
2. Change `150` to `1500` in one `versus` call. Do the ratios stay about the same? Why does a larger N give a more stable number?
3. In Part 2, add a fourth method using `cut -d, -f3 data.csv | paste -sd+ | bc`. How does it compare with `awk`?
4. Replace `touch` with `: > "$n"` (a builtin redirection) in the loop of Part 5. Why is it so much faster?
5. Make `pool` collect failures: count jobs whose `wait -n` returns non-zero and print the total at the end.
6. Profile your own script from an earlier lesson (Lesson 23's backup script, for example) with the `PS4` trick. What is the slowest line?
7. Run `strace -c -f -e trace=process bash -c 'for i in {1..50}; do x=$(basename /a/b); done' 2>&1 | tail` (if `strace` is installed) and count the `clone`/`execve` calls.
8. 🐍 Write the Part 2 benchmark in Python with `time.perf_counter_ns()`: a `for` loop vs `sum()` over a generator. Where does Python's loop sit compared with Bash's?

---

## ✅ New words in this file

`time` · `TIMEFORMAT` · `SECONDS` · `EPOCHSECONDS` · `EPOCHREALTIME` · `${EPOCHREALTIME/[.,]/}` · `printf '%(%F %T)T' -1` · fork / exec / subshell · `${p##*/}` `${p%/*}` `${s^^}` `${#s}` · `$(<file)` · `REPLY` · `printf -v` · `mapfile -t` (`readarray`) · `IFS=, read -r a b c` · `shopt -s lastpipe` · `ARG_MAX` · `xargs -0 -P -n` · `[[ -v array[key] ]]` · memoization · `export -f` · `wait -n` · job pool · `PS4` · `BASH_XTRACEFD` · `set -x` / `set +x` · profiling · `nproc`
