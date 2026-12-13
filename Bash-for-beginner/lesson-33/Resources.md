# Lesson 33 — Resources

## 📋 Cheat Sheet

```
find WHERE [global opts] TESTS ACTION
```

| Tests | Meaning |
|-------|---------|
| `-name 'p'` `-iname` `-path` `-regex` | name / case-insensitive / path / regex |
| `-type f d l` | file / dir / link |
| `-size +1M -100c 2k` | bigger / smaller / exactly |
| `-mtime +30 -7` · `-mmin -10` | older than 30 days · within 7 days · within 10 minutes |
| `-newer f` · `-empty` · `-perm -u+w` · `-user u` | newer than f · empty · has bit · owner |
| `-maxdepth N` `-mindepth N` | depth (give first) |
| `! t` `-o` `\( \)` | NOT, OR, group |
| `-prune` | skip a folder: `-name X -prune -o ... -print` |

| Actions | Meaning |
|---------|---------|
| `-print` `-print0` | newline / NUL separated |
| `-printf '%s %p\n'` | `%p` path `%f` name `%s` size `%h` dir `%TY-%Tm-%Td` date `%l` link target |
| `-exec c {} \;` · `-exec c {} +` | per file · many at once |
| `-execdir` `-ok` `-delete` `-quit` | in file's folder · ask · remove · stop |

**xargs:** `-n N` items per call · `-I{}` one per item · `-0` NUL input · `-r` skip if empty · `-t` show · `-p` ask · `-P N` parallel · `-d '\n'` newline-only

**Safe patterns**

```bash
find . -name '*.txt' -exec cmd {} +
find . -name '*.txt' -print0 | xargs -0 -r cmd
while IFS= read -r -d '' f; do cmd "$f"; done < <(find . -name '*.txt' -print0)
find . -name '*.txt' -print0 | tr -cd '\0' | wc -c        # safe count
```

**Parallel**

```bash
... | xargs -0 -P4 -r cmd                       # 4 at a time
pool_run() { local m=$1; shift; while (( $(jobs -rp | wc -l) >= m )); do wait -n; done; "$@" & }
parallel -j4 cmd {} ::: items                    # GNU parallel
nproc                                            # CPU count
```

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex33 && cd ~/bash-practice/ex33
mkdir -p src docs old node_modules
echo "print(1)" > src/a.py; echo "print(2)" > src/b.py; echo "# hi" > docs/readme.md
echo "x" > "docs/my notes.txt"; echo "x" > old/c.log; echo "x" > old/d.log
echo "m" > node_modules/dep.js; head -c 300000 /dev/zero > big.bin
touch -d '40 days ago' old/c.log
```

**Level A: Easy**
1. List all `.py` files.
2. List only the **directories** (not files).
3. Find files bigger than 100 KB.
4. Find files modified more than 30 days ago.

**Level B: Medium**
5. List `.py` and `.md` files in one command.
6. List all `.js` files **except** those inside `node_modules` (use `-prune`).
7. Show the **size and path** of every file, biggest first.
8. Count the lines of all `.py` files with **one** `wc` call.
9. Show what `find old -name '*.log' -delete` would remove (dry run first), then do it.
10. Print the names (not paths) of all files in `docs`, using the safe NUL method.

**Level C: Challenge**
11. Compress every `.log` older than 7 days with `gzip`, safely and in parallel (4 at a time).
12. Find duplicate files by content (create a copy of `src/a.py` first).
13. Change `print` to `echo` inside every `.py` file under `src`, **after** making a backup copy of the folder, and show the difference with `diff -r`.
14. Write `pool_run` and use it to run six `sleep 0.3` jobs, never more than 3 at once.
15. Make a directory tree with folders 755 and files 644 in a copy of `src`.
16. (Think!) Why is `for f in $(find docs -name '*.txt')` wrong for `docs/my notes.txt`?
17. (Think!) Why does `find . -name '*.py' -exec wc -l {} +` run faster than `{} \;`?
18. (Think!) Why can `find . -name *.py` give the wrong result when a `.py` file is in the current folder?
19. (Think!) What does `xargs rm` do with empty input and how do you prevent it?
20. 🐍 Write Python for: files over 100 KB with `Path.rglob`, and a parallel count of lines with `ThreadPoolExecutor`.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
find . -name '*.py'

# 2
find . -type d

# 3
find . -type f -size +100k

# 4
find . -type f -mtime +30

# 5
find . -type f \( -name '*.py' -o -name '*.md' \)

# 6
find . -name node_modules -prune -o -name '*.js' -print     # nothing printed

# 7
find . -type f -printf '%s %p\n' | sort -rn

# 8
find . -name '*.py' -exec wc -l {} +

# 9
find old -name '*.log' -print                # dry run
find old -name '*.log' -delete

# 10
find docs -type f -printf '%f\0' | xargs -0 -n1 echo
# or: find docs -type f -print0 | xargs -0 -n1 basename

# 11
touch -d '10 days ago' old/e.log             # (recreate a log to compress)
find old -name '*.log' -mtime +7 -print0 | xargs -0 -r -P4 gzip

# 12
cp src/a.py src/a_copy.py
find . -type f -exec sha256sum {} + | sort | uniq -w64 -D

# 13
cp -r src src.bak
find src -name '*.py' -exec sed -i 's/print/echo/' {} +
diff -r src.bak src

# 14
pool_run() { local max=$1; shift; while (( $(jobs -rp | wc -l) >= max )); do wait -n; done; "$@" & }
job() { sleep 0.3; echo "job $1"; }
for i in 1 2 3 4 5 6; do pool_run 3 job "$i"; done; wait

# 15
cp -r src perms
find perms -type d -exec chmod 755 {} +
find perms -type f -exec chmod 644 {} +

# 16
# $(find ...) is split on whitespace: "docs/my" and "notes.txt" arrive as two separate
# words, neither of which is a real file. Use -exec ... {} +, -print0 | xargs -0, or
# while read -r -d ''.

# 17
# `\;` starts one process per file. `+` packs many files into each call, so far fewer
# processes are started.

# 18
# Unquoted, the SHELL expands *.py to the .py files in the current folder before find
# runs, so find receives -name a.py b.py ... and fails or only finds those names.
# Always quote: -name '*.py'

# 19
# With no input, GNU xargs still runs `rm` once with no arguments (error: missing
# operand). Use  xargs -r rm   (or -0 -r with -print0).

# 20
# from pathlib import Path
# big = [p for p in Path('.').rglob('*') if p.is_file() and p.stat().st_size > 100_000]
# from concurrent.futures import ThreadPoolExecutor
# def lines(p): return sum(1 for _ in open(p, errors='ignore'))
# with ThreadPoolExecutor(4) as ex: print(sum(ex.map(lines, Path('.').rglob('*.py'))))
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `find: paths must precede expression` | unquoted `*.py` expanded by the shell | quote the pattern |
| `find: missing argument to '-exec'` | no closing `\;` or `+` | end with `\;` or `+` |
| `find: warning: you have specified the global option -maxdepth after...` | wrong order | put `-maxdepth` first |
| `No such file or directory` for names with spaces | unsafe pipeline | `-print0` / `xargs -0` |
| `rm: missing operand` | `xargs` ran with no input | `xargs -r` |
| `Argument list too long` | huge glob passed directly | `find -exec +` or `xargs` |
| nothing printed with `-prune` | forgot `-print` | add `-o ... -print` |
| `-delete` removed too much | wrong tests or order | dry run with `-print`; tests before `-delete` |
| `xargs: unmatched single quote` | names with quotes without `-0` | `-print0` and `xargs -0` |
| parallel results garbled | jobs share an output file | separate files, merge later |
| files "older than 1 day" not found | `-mtime +1` means 2+ days | use `-mmin +1440` |
| `find: illegal option -- printf` | BSD find | install GNU findutils |

---

## 💡 Habits of pro coders

1. **Quote every `-name` pattern.**
2. **Dry-run first:** replace `-delete` or `-exec rm` with `-print`.
3. **Use `-exec ... {} +`** or **`-print0 | xargs -0 -r`**; never `for f in $(find ...)`.
4. **Prune** big folders (`.git`, `node_modules`) for speed.
5. **Limit the starting folder**; avoid `find /`.
6. **Use `-P N`** (matching `nproc`) for independent work, one output file per job.
7. **Test on a copy** before bulk `sed -i` or `chmod`.
8. **Check `xargs`'s exit status** (123 means at least one command failed).

## 📚 Extra resources

- **`man find`**, **`man xargs`**, **`man parallel`**, **`man parallel_tutorial`**
- **mywiki.wooledge.org/UsingFind** (the best find guide for scripters)
- **mywiki.wooledge.org/BashFAQ/001** and **/BashFAQ/020** (file names, safe loops)
- **github.com/sharkdp/fd** and **github.com/BurntSushi/ripgrep**
- **gnu.org/software/findutils/manual**

## 🧠 Self-check

1. How do `-o` and parentheses work in `find`?
2. What do `-exec cmd {} \;` and `-exec cmd {} +` do differently?
3. Why does `-print0 | xargs -0` exist?
4. What does `-prune` do, and why do you also need `-print`?
5. How do you run 4 jobs at a time with only Bash and `xargs`?
6. Name three recipes you would do with `find` that save you from writing a loop.

## ➡️ Next: Lesson 34 — JSON, CSV & YAML (`jq` in depth, CSV with awk, converting formats)
