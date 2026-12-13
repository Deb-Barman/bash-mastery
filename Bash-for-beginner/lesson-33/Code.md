# Lesson 33 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **5 seconds**. Safe: everything happens in `~/bash-practice/lesson33-demo`, deleted at the end. Needs **GNU** `find`, `xargs` and `touch` (the script checks, and on macOS it explains how to install them and exits politely). The `demo` helper prints a command, runs it in `bash -c`, and indents the output.

---

## The practice tree

The script builds `tree/` with: text, log and Markdown files; `src/` (with `main.py`, `util.py`, a hidden file and `tests/`); `docs/` (including three awkward names: `space name.txt`, `it's odd.txt`, and one whose name **contains a newline**); an empty folder; `node_modules/dep.js`; a 2 MB `big.bin`; a symlink `link`; and file dates changed with `touch -d` (`b.log` is 40 days old, `c.log` is 3 days old).

---

## Part 1: tests

| Command | Finds |
|---------|-------|
| `-name '*.py'` | the three Python files |
| `-iname 'README*'` | `docs/readme.md` (case-insensitive) |
| `-type d` | all folders, including `.` |
| `-maxdepth 1 -type f` | only top-level files |
| `-path '*/tests/*'` | by path |
| `-type f ! -name '*.py' -name '*.md'` | NOT and AND combined |
| `\( -name '*.log' -o -name '*.md' \)` | OR needs parentheses |
| `-type l` | the symlink |
| `-empty -type d` | `empty_dir` |
| `-name '.*'` | hidden files |

---

## Part 2: size and time

`-size +1M` finds only `big.bin`; `-size -100c` finds small files; `-mtime +30` finds `b.log` (40 days old); `-mtime -7 -name '*.log'` finds `c.log`; `-newer b.log` finds files modified after it. `-printf '%s %p\n'` prints size and path, so sorting numerically gives the **biggest files first** (`2097152 ./big.bin`). `%f` is the bare name and `%TY-%Tm-%Td` the modification date.

---

## Part 3: `-prune`

Plain `-name '*.js'` finds `node_modules/dep.js`. With `-name node_modules -prune -o -name '*.js' -print`, find never **enters** `node_modules`, so nothing is printed. The third example prunes two folders at once with a parenthesised OR.

---

## Part 4: actions

| Command | Shows |
|---------|-------|
| `-exec wc -l {} \;` | one `wc` process **per file** |
| `-exec echo files: {} +` | **one** call with all files |
| `-exec sh -c 'echo "one call with $# files"' _ {} +` | proof: `$#` counts the files in a single call (4) |
| `-exec grep -l 'print(2)' {} +` | search inside matches |
| `-execdir basename {} \;` | runs in each file's own folder |
| `-delete` on a **copy** (`tree-copy`) | removes logs; the count afterwards is `0` |

The script deletes only in a copy, which is itself removed afterwards.

---

## Part 5: odd file names

| Technique | Result |
|-----------|--------|
| `for f in $(find ...)` | sees **6** items for 3 files: spaces and the newline split the names |
| `-print0 \| xargs -0 -n1 echo \| wc -l` | `4` lines: the file with a newline in its name takes two lines, so counting lines is wrong |
| `while IFS= read -r -d '' f ... < <(find ... -print0)` | `3` files, correct |
| `-print0 \| tr -cd '\0' \| wc -c` | `3`: counting the NUL separators is always right |
| `xargs -0 ls -1d \| cat -A` | `cat -A` shows `docs/new$` and `line.txt$` on two lines: the newline really is inside the name |

---

## Part 6: xargs

| Command | Output |
|---------|--------|
| `xargs` | `1 2 3 4 5`: everything on one line |
| `xargs -n 2` | `1 2`, `3 4`, `5` |
| `xargs -I{} echo 'item <{}>'` | one command per item |
| `printf '' \| xargs echo run-anyway` | **runs once** with no arguments |
| `printf '' \| xargs -r echo never-runs` | `-r` skips it |
| `xargs -t echo hi` | `-t` prints `echo hi a b` before running it |
| `xargs -0 -n1 echo got` | NUL-separated input |
| `xargs --show-limits` | the maximum command length (a big number, hidden here so the output is stable) |

---

## Part 7: parallel work

`slow()` sleeps 0.5 s. It is exported with `export -f` so `bash -c` inside `xargs` can call it.

- one at a time: four jobs take **≥ 1800 ms** (the script prints `1`, meaning yes)
- `xargs -P4`: all four run together and finish in **under 1200 ms** (`1` again)
- the **pool** (`pool_run 3 job ...`) starts six jobs but never more than three at once, using `jobs -rp | wc -l` to count and `wait -n` to pause; the output is sorted so it is the same each time
- `parallel` (only if GNU parallel is installed): `-j2` and `--keep-order`

Times are compared with `EPOCHREALTIME`, so the demo checks **behaviour** (parallel is faster) instead of printing numbers that change on every machine.

---

## Part 8: recipes

- **duplicates:** `sha256sum` of every file, sorted, then `uniq -w64 -D` keeps lines whose first 64 characters (the hash) repeat: `dup1.txt` and `dup2.txt`
- **extension counts:** strip everything before the last dot, `sort | uniq -c | sort -rn`
- **biggest file:** `big.bin`
- **permissions on a copy:** directories 755 and files 644 (`main.py` becomes `644`)
- **bulk edit on a copy:** `sed -i` inside `-exec ... {} +` turns `# docs` into `# Documentation`
- **dry run:** `-printf 'would delete: %f\n'` lists what an old-file cleanup would remove (`b.log`)
- `grep -rl 'print' --include='*.py'` lists files containing a word

---

## 🧪 Experiments

1. Find files modified in the last 10 minutes and bigger than 1 byte.
2. Find all directories that contain a `.py` file (hint: `-printf '%h\n' | sort -u`).
3. Replace `-exec ... {} +` with `{} \;` in the `wc` example and time the difference on many files.
4. Count the files in `tree/` the **wrong** way (`ls | wc -l`) and the **right** way.
5. Change `pool_run 3` to `pool_run 1` and see what changes in the order.
6. Use `xargs -P4` to gzip copies of the log files in parallel.
7. Find all symlinks and show where each one points (`-printf '%p -> %l\n'`).
8. 🐍 Write `rglob('*.py')` with `ThreadPoolExecutor` to count lines in parallel, then compare with `find ... -exec wc -l {} +`.

---

## ✅ New words in this file

`find` `-name -iname -path -type -size -mtime -mmin -newer -empty -perm -maxdepth -prune` · `-o -a !` `\( \)` · `-print -print0 -printf -exec {} \; -exec {} + -execdir -ok -delete` · `xargs -n -I{} -0 -r -t -P --show-limits` · `read -d ''` · `export -f` · `wait -n` · `jobs -rp` · `sha256sum` · `uniq -w -D` · `touch -d` · `EPOCHREALTIME`
