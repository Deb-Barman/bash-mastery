# Lesson 33 — `find`, `xargs` & Parallel

**Level 8 · Data & Text Wizardry · Time: ~80 minutes**

---

## 🎯 What you will learn

- `find`: **tests**, **operators**, `-prune`, and **actions** (`-exec`, `-delete`, `-printf`)
- Why `for f in $(find ...)` is **wrong**, and the three safe alternatives
- `xargs`: `-n`, `-I`, `-0`, `-r`, `-t`, and the command-length limit
- **Parallel** work: `xargs -P`, a **job pool** with `wait -n`, and GNU `parallel`
- Everyday recipes: duplicates, big files, permissions, bulk edits, cleanup

> `find` walks a folder tree and **tests** each entry; `xargs` turns a stream of names into **arguments**. Together they are the standard way to act on thousands of files.

> **Portability:** examples use **GNU** `find`/`xargs` (Linux, WSL). On macOS: `brew install findutils` and use `gfind`/`gxargs`.

---

## 1. `find` anatomy

```bash
find WHERE  TESTS  ACTION
find .  -name '*.py'  -print
```

`find` checks each file against the expression **left to right**. Tests are joined with an implicit **AND**.

| Operator | Meaning |
|----------|---------|
| `A B` or `A -a B` | AND |
| `A -o B` | OR |
| `! A` or `-not A` | NOT |
| `\( ... \)` | grouping (escape the parentheses from the shell) |

```bash
find . -type f \( -name '*.log' -o -name '*.md' \)      # parentheses matter with -o
```

Global options such as `-maxdepth` and `-mindepth` should come **first**, before tests.

---

## 2. Tests

| Test | Matches |
|------|---------|
| `-name 'pat'` / `-iname` | file name (glob), case-sensitive / not; **quote the pattern** |
| `-path '*/tests/*'` | the whole path |
| `-regex 're'` | the whole path against a regex |
| `-type f` `d` `l` | file, directory, symlink |
| `-size +1M` `-100c` `2k` | bigger than 1 MiB, smaller than 100 bytes, exactly 2 KiB (units: `c` bytes, `k`, `M`, `G`; sizes **round up** to the unit) |
| `-mtime +30` `-7` `7` | modified **more than** 30 days ago, **within** 7 days, exactly 7 days |
| `-mmin -10` | modified in the last 10 minutes |
| `-newer file` | modified after `file` |
| `-empty` | empty file or folder |
| `-perm 644` `-perm -u+w` | exact permissions / at least these bits |
| `-user asha` `-group dev` | owner, group |
| `-maxdepth 1` | do not go deeper than 1 level (`-mindepth 1` skips the start folder) |

Number arguments: `+N` = greater than, `-N` = less than, `N` = exactly. Time tests round **down to whole days**, so `-mtime +1` means "at least 2 days".

### Skipping folders with `-prune`

```bash
find . -name node_modules -prune -o -name '*.js' -print          # never enter node_modules
find . \( -name .git -o -name node_modules \) -prune -o -type f -print
```

Read it as: "if it is node_modules, **prune** (skip it); **otherwise** (`-o`) if it matches, print it". With `-prune` you must add `-print` explicitly.

---

## 3. Actions

| Action | Does |
|--------|------|
| `-print` | print the path (the default if you give no action) |
| `-print0` | print the path followed by a **NUL** byte (safe for any name) |
| `-printf 'fmt'` | GNU: `%p` path, `%f` name, `%s` size, `%TY-%Tm-%Td` date, `%u` owner, `\n` newline |
| `-ls` | like `ls -dils` |
| `-delete` | delete matches (put it **last**; it implies `-depth`) |
| `-exec cmd {} \;` | run `cmd` **once per file** |
| `-exec cmd {} +` | run `cmd` with **many files at once** (much faster) |
| `-execdir cmd {} \;` | run in the file's own folder (safer in untrusted trees) |
| `-ok cmd {} \;` | like `-exec`, but **asks** first |
| `-quit` | stop at the first match |

```bash
find . -name '*.py' -exec wc -l {} +                    # one wc call for many files
find . -name '*.tmp' -delete                            # cleanup
find . -type f -printf '%s %p\n' | sort -rn | head      # biggest files
find /var/log -name '*.log' -mtime +30 -ok rm {} \;     # ask before each delete
```

**Dry run first:** replace `-delete` (or `-exec rm`) by `-print` and check the list.

> 🐍 **Python bridge:** `find . -name '*.py'` ↔ `Path('.').rglob('*.py')`; `-type f` ↔ `p.is_file()`; `-mtime +30` ↔ compare `p.stat().st_mtime`; `-exec cmd {} +` ↔ `subprocess.run(['cmd', *files])` (a **list** of arguments, so no quoting problems).

---

## 4. File names are dangerous

Names can contain **spaces, quotes, `*`, leading dashes, and even newlines**. This breaks:

```bash
for f in $(find docs -name '*.txt'); do ...      # ❌ splits on spaces and newlines
find ... | xargs rm                              # ❌ same problem
find ... | while read f; do ...                  # ❌ trims spaces, breaks on newlines
```

Three safe patterns:

```bash
# 1. let find run the command
find docs -name '*.txt' -exec cmd {} +

# 2. NUL-separated stream into xargs
find docs -name '*.txt' -print0 | xargs -0 cmd

# 3. NUL-separated stream into a loop in YOUR shell
while IFS= read -r -d '' f; do
    cmd "$f"
done < <(find docs -name '*.txt' -print0)
```

Counting files? `wc -l` can be wrong if a name contains a newline. Count NULs instead: `find ... -print0 | tr -cd '\0' | wc -c`.

For globbing without `find`: `shopt -s globstar nullglob; for f in **/*.txt; do ...` is safe as well (Lesson 25).

---

## 5. `xargs`

`xargs` reads items from stdin and runs a command with them as **arguments**.

| Option | Meaning |
|--------|---------|
| *(none)* | pack as many items as fit on each command line |
| `-n N` | at most **N** items per command |
| `-I{}` | run the command **once per item**, replacing `{}` |
| `-0` | items are NUL-separated (pair with `-print0`) |
| `-r` | **don't run** if the input is empty (GNU; BSD does this by default) |
| `-t` | print each command before running it |
| `-p` | ask before running |
| `-P N` | run **N** commands in parallel (`-P 0` = as many as possible) |
| `-d '\n'` | GNU: split input on newlines only (spaces stay inside names) |

```bash
printf '%s\n' 1 2 3 4 5 | xargs -n 2                 # 1 2 / 3 4 / 5
printf '%s\n' a b c | xargs -I{} echo 'item <{}>'    # one run per item
find . -name '*.log' -print0 | xargs -0 -r gzip      # safe and skips an empty list
```

Notes:

- With **no `-r`**, `printf '' | xargs rm` still runs `rm` once, with no arguments.
- `-I` already means "one item per command"; adding `-n1` gives a warning.
- Commands have a size limit (`getconf ARG_MAX`, shown by `xargs --show-limits`). `xargs` splits the list automatically; `"$@"` on a huge glob in Bash would fail with `Argument list too long`.
- To run a **Bash function** from `xargs`, export it: `export -f fn; ... | xargs -I{} bash -c 'fn {}'` (Lesson 29). Pass data as arguments when you can: `bash -c 'fn "$1"' _ {}`.

---

## 6. Running things in parallel

### `xargs -P`

```bash
printf '%s\n' *.png | xargs -P 4 -I{} convert {} -resize 50% small_{}   # 4 at a time
```

Four jobs of half a second each take **about 2 s one at a time and about 0.5 s with `-P4`**. Parallel output arrives in **any order** and lines from different jobs can get mixed: write each job's result to its own file, or have the job print one line at a time.

### A job pool with `wait -n`

A pool limits how many background jobs run at once (Bash 4.3+):

```bash
pool_run() {                      # pool_run MAXJOBS CMD ARGS...
    local max=$1; shift
    while (( $(jobs -rp | wc -l) >= max )); do wait -n; done
    "$@" &
}
for url in "${urls[@]}"; do pool_run 4 fetch "$url"; done
wait                              # wait for the last ones
```

`jobs -rp` lists running job PIDs; `wait -n` returns when **any one** finishes.

### GNU `parallel` (optional)

```bash
parallel -j4 gzip ::: *.log                  # arguments after :::
cat urls.txt | parallel -j8 curl -sO {}      # one per input line
parallel --keep-order --bar cmd {} ::: a b c # ordered output, progress bar
```

It handles quoting, output grouping (`--group` is the default), and retries (`--retries`). It is not installed everywhere, so `xargs -P` is the portable choice.

**Rules for parallel work:** jobs must be **independent** (no shared output file or counter), pick `N` near your CPU count (`nproc`) for CPU work and higher for network work, and check exit codes (`xargs` returns `123` if any command failed).

---

## 7. Everyday recipes

```bash
# duplicate files by content
find . -type f -exec sha256sum {} + | sort | uniq -w64 -D

# the 10 biggest files
find . -type f -printf '%s %p\n' | sort -rn | head -10

# files by extension, counted
find . -type f | sed 's/.*\.//' | sort | uniq -c | sort -rn

# normalise permissions: folders 755, files 644
find . -type d -exec chmod 755 {} +
find . -type f -exec chmod 644 {} +

# bulk edit text in many files (preview with grep -rl first)
find . -name '*.md' -exec sed -i 's/http:/https:/g' {} +

# delete files older than 30 days (dry run, then real)
find /var/tmp/myapp -type f -mtime +30 -print
find /var/tmp/myapp -type f -mtime +30 -delete

# recent changes
find . -type f -mmin -60

# compress old logs in parallel
find logs -name '*.log' -mtime +7 -print0 | xargs -0 -r -P4 gzip
```

Modern alternatives: **`fd`** (simple syntax, ignores `.git`), **`rg`** (fast recursive grep), **`locate`** (indexed name search). They are great interactively; `find` is the one that is **everywhere**, so you need it in scripts.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `find . -name *.py` (unquoted) | shell expands `*.py` first | `-name '*.py'` |
| `for f in $(find ...)` | breaks on spaces/newlines | `-exec`, `-print0 \| xargs -0`, or `read -d ''` |
| `find ... \| xargs rm` | same problem, **can delete the wrong files** | `-print0` + `xargs -0` |
| `-delete` before the tests | deletes everything | tests first, `-delete` **last**; dry run with `-print` |
| `-o` without `\( \)` | wrong precedence | group with `\( ... \)` |
| `-maxdepth` after tests | warning, wrong result | put it first |
| `-mtime +1` meaning "older than 1 day" | it means 2+ days | use `-mmin` for fine control |
| `-prune` without `-print` | nothing printed | add `-print` after `-o` |
| `-exec cmd {} \;` on thousands of files | thousands of processes | use `{} +` |
| `xargs` with empty input and no `-r` | command runs once with no arguments | `-r` |
| `xargs -I{} -n1` | warning, `-I` wins | drop `-n1` |
| parallel jobs append to the same file | garbled data | one file per job, merge later |
| `find /` | searches everything, slow, permission errors | limit the start folder, `2>/dev/null` |
| `chmod -R 644 .` | removes the execute bit on folders | `find -type d` and `find -type f` separately |
| names starting with `-` | taken as options | use `./name` (`find .` does this) or `--` |
| BSD/macOS `find` | no `-printf`, `-delete` quirks | `brew install findutils` |

---

## ✅ Summary

- `find WHERE TESTS ACTION`: tests are AND-ed; `-o` and `\( \)` for OR; `-prune` skips folders; global options first
- Tests: `-name -iname -path -type -size -mtime -mmin -newer -empty -perm -maxdepth`
- Actions: `-print0 -printf -exec {} \; -exec {} + -delete -ok`; **dry-run with `-print`** before deleting
- Never loop over `$(find ...)`: use `-exec ... +`, `-print0 | xargs -0`, or `while read -d ''`
- `xargs`: `-n`, `-I{}`, `-0`, `-r`, `-t`, `-P`; it respects the command-length limit
- Parallel: `xargs -P N`, a `wait -n` job pool, or GNU `parallel`; keep jobs independent
- Recipes: duplicates with `sha256sum`, big files with `-printf '%s %p'`, `chmod` by type, bulk `sed -i`

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
