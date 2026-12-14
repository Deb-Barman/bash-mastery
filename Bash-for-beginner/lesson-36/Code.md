# Lesson 36 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Safe: everything happens in `~/bash-practice/lesson36-demo`, deleted at the end. Needs GNU coreutils; `column` is optional (the script falls back to `awk` when it is missing). The script sets `export LC_ALL=C` so **sorting is the same on every machine**. The `demo` helper prints a command, runs it with `bash -c`, indents the result, and makes sure the last line ends with a newline.

Sample files: `people.txt` (name, age, city for five people), `scores.txt` (name, score; includes `omar`, who is not in `people.txt`, and lacks `lina`), `nums.txt` (`10 9 100 2 33`), `sizes.txt`, `versions.txt`, `fruit.txt` (apples, bananas, a cherry), `text.txt`, plus `a.txt` (colours) and `b.txt` (`1 2 3`).

---

## Part 1: sort

| Command | Result |
|---------|--------|
| `sort nums.txt` | `10 100 2 33 9`: text order |
| `sort -n` / `sort -nr` | `2 9 10 33 100` / reversed |
| `sort -k2,2n people.txt` | by age: kabir 23 first, meena 41 last |
| `sort -k2,2nr -k1,1` | oldest first; the two 35-year-olds sorted by name (lina, ravi) |
| `sort -t' ' -k3,3 -u` | one line per **city** (`-u` compares only the key): delhi kolkata mumbai siliguri |
| `sort -h sizes.txt` | `512 1K 10K 2M 3G` |
| `sort -V versions.txt` | `1.2 1.9 1.10 1.10.1` |
| `sort -c nums.txt` | prints `disorder: 100` and exits with `1` |
| `sort -f` | ignores case: `A a B b` |
| `sort -m <(...) <(...)` | **merge** two already-sorted streams: `1 2 3 4` |

---

## Part 2: uniq

`uniq fruit.txt` on the **unsorted** file removes nothing (no neighbours repeat). After `sort`: `apple banana cherry`. `-c` prefixes counts (`3 apple`, `2 banana`, `1 cherry`), `-d` shows only repeated lines (apple, banana), `-u` only those seen once (cherry). `sort | uniq -c | sort -rn` is the frequency table. `uniq -i` merges `A` and `a`.

---

## Part 3: cut, paste, tr

- `cut -d' ' -f1,3` → name and city; `--complement` removes one field; `-c1-3` → `ash rav mee kab lin`
- `paste a.txt b.txt` joins side by side with a tab; `-d,` uses a comma; `-sd,` turns one file into one line (`red,green,blue`); `paste - - < nums.txt` makes two columns from a single stream (the odd last value gets an empty partner)
- `tr 'a-z' 'A-Z'` → `HELLO WORLD`; `-d 'lo'` → `He Wrd`; `-s ' '` squeezes spaces; `-cd '[:digit:]'` keeps only digits (`91987654321`); `tr 'abc' 'xyz'` maps letter by letter

---

## Part 4: join and comm

The files are sorted first, because both tools need it.

| Command | Result |
|---------|--------|
| `join p.sorted s.sorted` | inner join on the name: asha, kabir, meena, ravi with the score appended (`lina` and `omar` have no partner and vanish) |
| `-o 1.1,1.3,2.2` | pick columns: file 1 field 1, file 1 field 3, file 2 field 2 |
| `-a1 -e '-' -o 1.1,2.2` | **left join**: `lina -` is kept, the missing score is shown as `-` |
| `-v1` / `-v2` | **anti-joins**: only in file 1 (`lina`), only in file 2 (`omar 60`) |
| `comm names1 names2` | three columns: only in 1 (`lina`), only in 2 (`omar`), in both (indented twice) |
| `comm -12` | in both: asha kabir meena ravi |
| `comm -23` / `comm -13` | only in the first (`lina`) / only in the second (`omar`) |

---

## Part 5: diff and patch

`v1.txt` and `v2.txt` differ on line 2 (`two` → `2`) and the end (`five` → `FIVE`, plus a new line `six`).

- `diff` (classic): `2c2`, `5c5,6`: "line 2 changed", "line 5 changed into lines 5-6"
- `diff -u` (the script drops the two header lines with `tail -n +3`): `-two +2 ... -five +FIVE +six`
- `diff -q` says the files differ and the **exit status is 1**; `diff` of a file with itself prints nothing and exits `0`
- `diff -y --width=40` is side by side with `|` for changed lines and `>` for added ones
- the patch cycle: `diff -u v1 v2 > change.patch`, `patch --dry-run` (prints `checking file work.txt`, changes nothing), `patch -s` applies it (the copy now equals `v2.txt`), `patch -s -R` reverts it to `v1.txt`
- `diff -rq dirA dirB` compares folders: `Only in dirA: y` and `Files dirA/z and dirB/z differ`

---

## Part 6: reshaping text

`column -t` (or the `awk printf` fallback) aligns the table; `fold -w 20 -s` hard-wraps at spaces; `fmt -w 30` **reflows** paragraph text so lines are filled evenly; `nl -ba` numbers every line (`-w2 -s': '` changes width and separator); `tac` and `rev` reverse lines and characters (`stressed` → `desserts`); `expand -t4` turns the tab into spaces (`cat -A` would show `^I` for a real tab); `tee sorted.tmp` saves the stream to a file while the pipe continues.

---

## Part 7: slicing files

`seq 1 7 > seven.txt` then `split -l 3 -d seven.txt part_` makes `part_00` (1 2 3), `part_01` (4 5 6), `part_02` (7). `cat part_* > joined.txt` and `cmp` prove the pieces rebuild the original. Then `head -n 3` → `1 2 3`, `head -n -2` → `1 2 3 4 5` (everything but the last two), `tail -n 2` → `6 7`, `tail -n +6` → `6 7` (from line 6 on), `head -c 5` → `the q` (bytes). `csplit` cuts `sections.txt` at each `---` line into `sec_00`, `sec_01` (starting with the `---` line), `sec_02`; `-z` removes empty pieces.

---

## Part 8: counting and inspecting

`wc text.txt` → `3 9 41` (lines, words, bytes); `wc -l < file` prints the **number only** (no file name); `wc -L` is the longest line (19). `seq -s, 1 5` → `1,2,3,4,5`; `seq 10 -3 1` counts down by 3; `seq -w` zero-pads. `yes ok | head -3` produces three lines. `numfmt --to=iec 1536 5242880` → `1.5K 5.0M`; `--from=iec` goes back (`2048`, `1048576`). `basename ... .gz` strips the extension and `dirname` the file part. `od -An -c` shows hidden characters (`h i \n`), `sha256sum` prints a checksum (only the first 16 characters here), and `shuf -n 3 -i 1-100` picks random numbers (the script prints their **count**, `3`, because the values change).

---

## Part 9: pipelines

Word frequency (`the` appears 3 times), count by city (siliguri 2), ages that occur twice (`35`), the oldest person (`meena`), a one-line list of names skipping line 1 (`ravi|meena|kabir|lina`), a `grep -c` count, and a numbered sorted list.

---

## 🧪 Experiments

1. Sort `people.txt` by city, then by age descending inside each city.
2. Build a table of how many people live in each city, sorted by name.
3. Change `join` so that it also lists people without a score as `NA`.
4. Use `comm` to list the cities that appear in **both** `people.txt` and a second file of your own.
5. Make a patch that changes one word in `text.txt`, apply it to a copy, and then revert it.
6. Use `split -b 10 text.txt chunk_` and rebuild the file with `cat`; compare with `cmp`.
7. Use `tr -cs 'A-Za-z' '\n'` on `text.txt` to list unique words in alphabetical order.
8. 🐍 Write the city count in Python with `Counter` and the join with a dictionary; compare with the shell pipelines.

---

## ✅ New words in this file

`sort -n -r -k -t -u -h -V -f -s -c -m -o` · `uniq -c -d -u -i` · `cut -d -f -c --complement` · `paste -d -s` · `tr -d -s -c` · `join -a -v -e -o -t` · `comm -1 -2 -3` · `diff -u -q -y -r` `patch --dry-run -R -p1` `cmp` · `column -t` · `fold -w -s` · `fmt -w` · `nl -ba` · `tac` `rev` `expand` · `tee -a` · `split -l -b -d` `csplit` · `head -n -N` `tail -n +N` · `wc -l -w -c -L` · `seq -s -w` · `yes` `shuf` · `numfmt` · `od -c` · `sha256sum` · `basename` `dirname`
