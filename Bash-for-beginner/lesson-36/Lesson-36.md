# Lesson 36 — Coreutils Power Tools

**Level 8 · Data & Text Wizardry · Time: ~85 minutes**

---

## 🎯 What you will learn

- `sort` (keys, numbers, human sizes, versions, stability) and `uniq`
- `cut`, `paste`, `tr`: slice, glue, and translate text
- `join` (a SQL join for files) and `comm` (set operations on lines)
- `diff` and `patch`: compare files, save changes, apply and undo them
- Reshaping: `column`, `fold`, `fmt`, `nl`, `tac`, `rev`, `expand`, `tee`
- Slicing files: `split`, `csplit`, `head`/`tail` tricks
- Counting and inspecting: `wc`, `seq`, `numfmt`, `od`, checksums, `cmp`
- **Pipelines** that solve real problems in one line

> The Unix philosophy: **small tools that each do one thing, connected by pipes**. The more of them you know, the less code you write. All of these are in **GNU coreutils** and are installed almost everywhere.

> **Tip for stable results:** set `LC_ALL=C` for `sort`, `uniq`, `join`, `comm`. Locale-aware sorting differs between machines (accents, upper/lower case), and `join` and `comm` **require** input sorted the same way as they compare.

---

## 1. `sort`

| Option | Meaning |
|--------|---------|
| *(none)* | text order: `10 100 2 33 9` |
| `-n` | **numeric**: `2 9 10 33 100` |
| `-r` | reverse |
| `-k F[,F]` | sort by **field** F (use `-k2,2`, not `-k2`, to stop at that field) |
| `-t SEP` | field separator (default: blank to non-blank change) |
| `-k2,2nr -k1,1` | several keys: field 2 numeric descending, then field 1 |
| `-u` | keep only the first of each equal run |
| `-h` | **human sizes**: `512 1K 10K 2M 3G` |
| `-V` | **version** order: `1.2 1.9 1.10` |
| `-f` | ignore case |
| `-s` | **stable**: keep input order among equals |
| `-c` | only **check** if sorted (status 1 and a message if not) |
| `-m` | **merge** already sorted files (fast) |
| `-z` | NUL-separated records (pair with `find -print0`) |
| `-o file` | write to a file (safe even if it is the input) |

```bash
sort -k2,2nr -k1,1 people.txt           # oldest first, ties by name
sort -t, -k3,3n data.csv                # CSV by third column
sort -u names.txt                        # sorted and de-duplicated
```

> 🐍 **Python bridge:** `sorted(rows, key=lambda r: (-int(r[1]), r[0]))` ↔ `sort -k2,2nr -k1,1`. `sort -u` ↔ `sorted(set(x))`.

---

## 2. `uniq`

`uniq` collapses **adjacent** duplicate lines, so you nearly always run `sort` first.

```bash
sort f | uniq              # unique lines
sort f | uniq -c           # count each:   3 apple
sort f | uniq -d           # only lines that appear MORE than once
sort f | uniq -u           # only lines that appear exactly once
sort f | uniq -i           # ignore case
sort f | uniq -c | sort -rn | head      # the famous "top N most frequent" pipeline
```

> 🐍 **Python bridge:** `sort | uniq -c | sort -rn` is `collections.Counter(lines).most_common()`.

---

## 3. `cut`, `paste`, `tr`

```bash
cut -d' ' -f1,3 f              # fields 1 and 3 (single-character delimiter only)
cut -d, -f2- f                 # field 2 to the end
cut -d' ' -f2 --complement f   # everything EXCEPT field 2 (GNU)
cut -c1-3 f                    # characters 1 to 3

paste a.txt b.txt              # glue files side by side (tab-separated)
paste -d, a.txt b.txt          # ... with a comma
paste -sd, a.txt               # all lines of ONE file into one line: red,green,blue
paste - - < nums.txt           # two columns from one stream

tr 'a-z' 'A-Z'                 # translate characters
tr -d 'lo'                     # delete these characters
tr -s ' '                      # squeeze repeated spaces into one
tr -cd '[:digit:]'             # keep ONLY digits (-c = complement, -d = delete)
tr -cs 'a-z' '\n'              # turn everything that is not a letter into a newline (split into words)
```

`cut` cannot handle **runs of spaces** as one separator (`a    b` has empty fields). Use `awk` for that, or squeeze first: `tr -s ' ' | cut -d' ' -f2`. `tr` works on **characters**, not words, and reads only from stdin.

---

## 4. `join` and `comm`

**`join`** merges two files on a common field, like a SQL `JOIN`. Both files must be **sorted on the join field**.

```bash
sort people.txt > p.sorted ; sort scores.txt > s.sorted
join p.sorted s.sorted                              # inner join on field 1
join -o 1.1,1.3,2.2 p.sorted s.sorted               # choose output: file.field
join -a1 -e '-' -o 1.1,2.2 p.sorted s.sorted        # LEFT join; fill missing with "-"
join -v1 p.sorted s.sorted                          # rows ONLY in file 1 (anti-join)
join -t, -1 2 -2 1 a.csv b.csv                      # CSV, join file1 field 2 with file2 field 1
```

**`comm`** compares two **sorted** files line by line and prints three columns: only in file 1, only in file 2, in both. Suppress columns with `-1 -2 -3`:

```bash
comm -12 a b      # lines in BOTH           (intersection)
comm -23 a b      # lines only in a         (difference)
comm -13 a b      # lines only in b
```

> 🐍 **Python bridge:** `comm -12` is `set(a) & set(b)`, `comm -23` is `set(a) - set(b)`, `join` is a dictionary lookup or `pandas.merge`.

For unsorted inputs without sorting first, use process substitution: `comm -12 <(sort a) <(sort b)` (Lesson 27) or the awk join from Lesson 32.

---

## 5. `diff` and `patch`

```bash
diff a b                 # classic format: 2c2 means "line 2 changed"
diff -u a b              # unified format: what Git and patches use (- removed, + added)
diff -q a b              # only say whether they differ
diff -y --width=80 a b   # side by side
diff -r dirA dirB        # whole folders (add -q for just the names)
diff --color=auto -u a b
```

**Exit status:** `0` identical, `1` different, `2` error. That makes it a test: `diff -q a b > /dev/null && echo same`.

A **patch** is a saved diff. Create, check, apply, and undo it:

```bash
diff -u old.txt new.txt > change.patch
patch --dry-run old.txt < change.patch      # check first: changes nothing
patch old.txt < change.patch                # apply
patch -R old.txt < change.patch             # reverse (undo)
diff -ru src.orig src > all.patch           # a patch for a whole tree
patch -p1 < all.patch                       # apply a tree patch (strip 1 leading folder)
```

Related: `cmp a b` (first differing **byte**, good for binary files), `sdiff` (interactive merge), `git diff --no-index a b` (nice colours), `diff3` (3-way merge), `comm` (line sets).

---

## 6. Reshaping text

| Tool | Does | Example |
|------|------|---------|
| `column -t` | align into a table | `column -t -s, data.csv` |
| `fold -w N -s` | **hard wrap** at N characters (at spaces with `-s`) | `fold -w 20 -s` |
| `fmt -w N` | **reflow** paragraphs to a width | `fmt -w 30` |
| `nl -ba` | number **all** lines (`nl` alone skips blanks) | `nl -ba -w2 -s': ' f` |
| `tac` | print lines **last to first** | `tac f` |
| `rev` | reverse each **line** | `echo stressed \| rev` |
| `expand -t4` / `unexpand` | tabs ↔ spaces | |
| `tee file` | copy the stream into a file **and** pass it on | `cmd \| tee out.txt \| next` |
| `sponge` (moreutils) | read all input, **then** write the file | `sort f \| sponge f` |

`tee -a` appends. `tee` is also how you write a file from a `sudo` pipeline: `echo x | sudo tee /etc/file`.

---

## 7. Slicing files

```bash
head -n 3 f           # first 3 lines            tail -n 3 f      # last 3
head -n -2 f          # all EXCEPT the last 2    (GNU)
tail -n +6 f          # from line 6 to the end   (skip the header: tail -n +2)
head -c 5 f           # first 5 BYTES            tail -f log      # follow a growing file
sed -n '3,5p' f       # lines 3 to 5

split -l 1000 big.txt part_        # pieces of 1000 lines: part_aa part_ab ...
split -d -l 3 f part_              # numeric suffixes: part_00 part_01 ...
split -b 100M file chunk_          # pieces of 100 MB
cat part_* > joined                # join them back (check with: cmp original joined)

csplit -z -f sec_ f '/^---$/' '{*}'   # split at every matching line
```

`head -n -2` and `tail -n +N` are the two forms people forget: "drop the last N" and "start at line N".

---

## 8. Counting and inspecting

```bash
wc f                  # lines words bytes        wc -l / -w / -c / -m / -L (longest line)
seq 1 5               # 1 2 3 4 5                seq -s, 1 5 → 1,2,3,4,5      seq 10 -3 1    seq -w 8 11 → 08 09 10 11
yes ok | head -3      # repeat a line
shuf -n 3 f           # 3 random lines           shuf -i 1-100 -n 3    shuf f (shuffle)
numfmt --to=iec 1536  # 1.5K                     numfmt --from=iec 2K → 2048
basename /a/b.tar.gz .gz        # b.tar            dirname /a/b.tar.gz → /a        realpath f
od -An -c file        # show every byte (\n, \t)  xxd file | head   (hex dump)
sha256sum f           # checksum                 sha256sum -c sums.txt   (verify)
cmp a b               # first differing byte     cmp -s a b && echo same
```

`wc -l` counts **newline characters**: a file whose last line has no trailing newline reports one less.

---

## 9. Pipelines to remember

```bash
# top 10 words in a text
tr -cs 'A-Za-z' '\n' < book.txt | tr 'A-Z' 'a-z' | sort | uniq -c | sort -rn | head -10

# count by category (3rd column)
cut -d' ' -f3 people.txt | sort | uniq -c | sort -rn

# values that appear twice or more
awk '{ print $2 }' f | sort -n | uniq -d

# youngest / oldest
sort -k2,2n f | head -1        sort -k2,2nr f | head -1

# join all lines with a separator (skipping the header)
tail -n +2 f | cut -d' ' -f1 | paste -sd'|'

# what is in A but not in B
comm -23 <(sort A) <(sort B)

# merge two huge sorted logs
sort -m log1 log2 > all.log

# number the lines of a sorted listing
sort f | nl -w1 -s'. '

# compare two folders quickly
diff -rq dirA dirB
```

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `sort f` on numbers | text order (`10 100 2`) | `sort -n` |
| `sort -k2` | sorts from field 2 **to the end of the line** | `-k2,2` |
| `uniq` without `sort` | only adjacent duplicates removed | `sort \| uniq` |
| `sort f > f` | file emptied first | `sort -o f f` |
| `join`/`comm` on unsorted input | silently wrong or a warning | sort both **the same way** (same `LC_ALL`) |
| different locales between sort and join | "not in sorted order" | `export LC_ALL=C` for the whole pipeline |
| `cut -d' '` on `a    b` | empty fields | `tr -s ' '` first, or `awk` |
| `cut -d'ab'` | `cut` allows one character | `awk -F` |
| `tr 'a-z' 'A-Z'` on non-ASCII text | accents unchanged | `tr '[:lower:]' '[:upper:]'` with a UTF-8 locale, or `${v^^}` |
| `tr` with a file argument | `tr` reads only stdin | `tr ... < file` |
| `head -n -2` / `cut --complement` on macOS | BSD lacks them | `gtail`, `ghead`, or `awk` |
| `wc -l` off by one | no final newline | `awk 'END{print NR}'` |
| `diff` result used as "error" | status `1` means "different", not failure | check `$? -ge 2` |
| `patch` without `--dry-run` | half-applied patch | dry run first |
| `paste` of files with different line counts | short file padded with empty fields | check `wc -l` |
| `tee file` when file is also the input | truncated before read | use a temp file or `sponge` |
| `shuf` / `$RANDOM` for secrets | predictable | `openssl rand` |

---

## ✅ Summary

- `sort`: `-n -r -k -t -u -h -V -f -s -c -m -o`; `uniq` needs sorted input (`-c -d -u -i`)
- `cut -d -f -c`, `paste -d -s`, `tr` (translate, `-d`, `-s`, `-c`) slice, glue, and clean text
- `join` merges two **sorted** files like SQL (`-a -v -e -o -t`); `comm -12/-23/-13` are set operations
- `diff -u` makes patches; `patch --dry-run`, `patch`, `patch -R`; `cmp` for bytes; exit status `0/1/2`
- `column -t`, `fold -s`, `fmt`, `nl -ba`, `tac`, `rev`, `tee` reshape output
- `split`, `csplit`, `head -n -N`, `tail -n +N` slice files; `wc`, `seq`, `numfmt`, `od`, `sha256sum` inspect them
- Use `LC_ALL=C` for stable sorting and combine tools with pipes

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**. After Lesson 36 you finish **Level 8: Data & Text Wizardry** and move on to **Level 9: Systems & DevOps**, starting with system inspection.
