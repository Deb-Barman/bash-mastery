# Lesson 36 — Resources

## 📋 Cheat Sheet

| Tool | Key options | Typical use |
|------|-------------|-------------|
| `sort` | `-n -r -k2,2 -t, -u -h -V -f -s -c -m -o` | order lines; `-k2,2nr -k1,1` multi-key |
| `uniq` | `-c -d -u -i` (needs sorted input) | `sort \| uniq -c \| sort -rn` |
| `cut` | `-d, -f1,3  -f2-  -c1-5  --complement` | pick columns (single-char delimiter) |
| `paste` | `-d, -s` | side by side; `-sd,` one line; `paste - -` |
| `tr` | `-d -s -c` classes `[:digit:] [:alpha:] [:space:]` | translate / delete / squeeze (stdin only) |
| `join` | `-1 N -2 N -t, -a1 -v1 -e X -o 1.1,2.2` | SQL-style join of **sorted** files |
| `comm` | `-12` both · `-23` only in 1 · `-13` only in 2 | set operations on sorted files |
| `diff` | `-u -q -y -r --color`; exit 0/1/2 | compare; `-u` for patches |
| `patch` | `--dry-run -R -p1 -s` | apply / undo a diff |
| `cmp` | `-s` | first differing byte |
| `column` | `-t -s,` | align a table |
| `fold` / `fmt` | `-w N -s` | hard wrap / reflow paragraphs |
| `nl` `tac` `rev` | `nl -ba -w2 -s': '` | number, reverse lines, reverse characters |
| `tee` | `-a` | save and pass on |
| `split` / `csplit` | `-l N -b SIZE -d` / `'/re/' '{*}'` | cut files into pieces |
| `head` / `tail` | `-n N`, `-n -N` (all but last N), `-n +N` (from N), `-c`, `-f` | slice |
| `wc` | `-l -w -c -m -L` | count |
| `seq` | `seq 1 5`, `-s, -w`, `seq 10 -3 1` | numbers |
| `numfmt` | `--to=iec --from=iec` | human sizes |
| `od` `xxd` | `od -An -c` | see bytes |
| `sha256sum` | `-c file` | checksums |
| `shuf` | `-n N -i 1-100` | random lines/numbers |
| `basename` `dirname` `realpath` | `basename f .ext` | path pieces |

**Pipelines**

```bash
sort f | uniq -c | sort -rn | head                 # top N frequency
tr -cs 'A-Za-z' '\n' < f | tr A-Z a-z | sort | uniq -c | sort -rn | head
comm -23 <(sort A) <(sort B)                       # in A not in B
join -a1 -e NA -o 1.1,2.2 <(sort a) <(sort b)      # left join
tail -n +2 f | cut -d, -f1 | paste -sd'|'          # skip header, join with |
diff -u old new > p.patch; patch --dry-run x < p.patch
sort -m big1 big2 > merged
```

**Stability:** `export LC_ALL=C` before `sort`/`join`/`comm`/`uniq`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex36 && cd ~/bash-practice/ex36
export LC_ALL=C
printf '%s\n' "asha 29 siliguri" "ravi 35 kolkata" "meena 41 siliguri" "kabir 23 delhi" "lina 35 mumbai" > people.txt
printf '%s\n' "asha 88" "kabir 71" "meena 95" "omar 60" "ravi 72" > scores.txt
printf '%s\n' apple banana apple cherry banana apple > fruit.txt
printf '%s\n' 10 9 100 2 33 > nums.txt
printf '%s\n' "the quick brown fox" "the lazy dog" "the end" > text.txt
```

**Level A: Easy**
1. Sort `nums.txt` numerically, largest first.
2. Print each distinct fruit once.
3. Print only the **names** (field 1) from `people.txt`.
4. Show the number of lines, words and bytes of `text.txt`.

**Level B: Medium**
5. Show how many times each fruit appears, most frequent first.
6. Print the people sorted by age, oldest first, ties by name.
7. Print the fruits that appear **only once**.
8. Join `people.txt` and `scores.txt` on the name and print `name score city`.
9. List the names that are in `people.txt` but **not** in `scores.txt`, and the reverse.
10. Replace all spaces in `text.txt` with underscores, and remove every vowel.

**Level C: Challenge**
11. Left-join people and scores and show `NA` for missing scores.
12. List the 3 most common words in `text.txt` (case-insensitive).
13. Create `a2.txt` as a copy of `text.txt` with one word changed. Make a patch, test it with `--dry-run`, apply it to a copy of `text.txt`, then revert it.
14. Split `seq 1 10` into files of 4 lines each (`piece_00`, ...), and prove with `cmp` that `cat piece_*` equals the original.
15. Print `people.txt` as an aligned table **without** using `column`.
16. Write one pipeline that prints the city with the most people.
17. (Think!) Why does `sort | uniq` work but `uniq` alone often does not?
18. (Think!) Why can `join` print wrong results or a warning even though both files "look" sorted?
19. (Think!) What is the difference between `sort -k2` and `sort -k2,2`?
20. 🐍 Python bridge: write #5 with `Counter` and #9 with sets.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
sort -nr nums.txt

# 2
sort -u fruit.txt            # or: sort fruit.txt | uniq

# 3
cut -d' ' -f1 people.txt

# 4
wc text.txt

# 5
sort fruit.txt | uniq -c | sort -rn

# 6
sort -k2,2nr -k1,1 people.txt

# 7
sort fruit.txt | uniq -u               # cherry

# 8
join <(sort people.txt) <(sort scores.txt) | awk '{ print $1, $4, $3 }'

# 9
comm -23 <(cut -d' ' -f1 people.txt | sort) <(cut -d' ' -f1 scores.txt | sort)    # lina
comm -13 <(cut -d' ' -f1 people.txt | sort) <(cut -d' ' -f1 scores.txt | sort)    # omar

# 10
tr ' ' '_' < text.txt
tr -d 'aeiouAEIOU' < text.txt

# 11
join -a1 -e NA -o 1.1,2.2,1.3 <(sort people.txt) <(sort scores.txt)

# 12
tr -cs 'A-Za-z' '\n' < text.txt | tr 'A-Z' 'a-z' | sort | uniq -c | sort -rn | head -3

# 13
sed 's/quick/slow/' text.txt > a2.txt
diff -u text.txt a2.txt > change.patch
cp text.txt work.txt
patch --dry-run work.txt < change.patch
patch work.txt < change.patch
patch -R work.txt < change.patch
cmp work.txt text.txt && echo "back to the original"

# 14
seq 1 10 > ten.txt
split -l 4 -d ten.txt piece_
cat piece_* | cmp - ten.txt && echo "identical"

# 15
awk '{ printf "%-8s %-4s %s\n", $1, $2, $3 }' people.txt

# 16
cut -d' ' -f3 people.txt | sort | uniq -c | sort -rn | head -1

# 17
# uniq only collapses ADJACENT duplicates. sort makes equal lines adjacent first.

# 18
# join (and comm) compare using the locale's collation. If the files were sorted under
# a different locale or key than join is using, the order does not match what join
# expects. Sort both the same way (export LC_ALL=C) and on the join field.

# 19
# -k2 means "from field 2 to the END of the line"; -k2,2 means "field 2 only".
# With -k2 a later field can change the result.

# 20
# from collections import Counter
# print(Counter(open("fruit.txt").read().split()).most_common())
# p = {l.split()[0] for l in open("people.txt")}; s = {l.split()[0] for l in open("scores.txt")}
# print(p - s, s - p)
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| numbers sort as `10 100 2` | text sort | `sort -n` |
| duplicates remain after `uniq` | not sorted | `sort \| uniq` |
| file empty after `sort f > f` | redirect truncates | `sort -o f f` |
| `join: file 1 is not in sorted order` | unsorted or locale mismatch | `sort` both, same `LC_ALL` |
| `cut` gives empty columns | several spaces | `tr -s ' '` or `awk` |
| `tr: extra operand` | gave a file name | `tr ... < file` |
| `diff` "fails" in a script | status 1 = different | test `$? -ge 2` for errors |
| `patch: malformed patch` | patch made without `-u` or edited by hand | regenerate with `diff -u` |
| `head: invalid number of lines: '-2'` | BSD/macOS head | `ghead` or `sed '$d'` |
| `column: command not found` | not installed | `apt install bsdextrautils` or use `awk` |
| `split` files overwrite each other | same prefix | use a unique prefix |
| `wc -l` is one too low | missing final newline | `awk 'END { print NR }'` |
| `sort -k3 -u` drops rows | `-u` uses the key only | add the tie-break keys |

---

## 💡 Habits of pro coders

1. **`LC_ALL=C`** for stable, fast sorting in scripts.
2. **Know the key syntax:** `-k2,2nr -k1,1`.
3. **`sort | uniq -c | sort -rn`** is the first thing you try on any data.
4. **Use `comm` and `join`** for set logic instead of nested loops.
5. **`diff -u` + `patch --dry-run`** before changing files.
6. **`sort -o`, `sponge`, or a temp file** when writing back to the input.
7. **Check with `cmp`/`sha256sum`** after splitting, copying, or transferring.
8. **Reach for awk** when a task needs more than two of these tools.

## 📚 Extra resources

- **`man sort`**, **`man join`**, **`man comm`**, **`man diff`**, **`man patch`**, **`man split`**
- **gnu.org/software/coreutils/manual**: the whole coreutils reference
- **gnu.org/software/diffutils/manual**
- **joeyh.name/code/moreutils** (`sponge`, `ts`, `vipe`, `parallel`)
- **`info coreutils`** on your machine

## 🧠 Self-check

1. What is the difference between `sort -k2` and `sort -k2,2`?
2. Why do you need `sort` before `uniq`?
3. What do `comm -12`, `-23`, and `-13` give?
4. How do you create, test, apply, and undo a patch?
5. How do you drop the first line of a file and the last line of a file?
6. Write the pipeline for the 10 most frequent words in a text.

## ➡️ Next: Lesson 37 — System Inspection (`ps`, `/proc`, `lsof`, `ss`, `df`, `du`, `free`, `ulimit`, health checks)
## 🎉 You have completed **Level 8: Data & Text Wizardry**!
