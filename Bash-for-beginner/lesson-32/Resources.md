# Lesson 32 — Resources

## 📋 Cheat Sheet

```
awk [-F sep] [-v var=val] 'pattern { action } ...' file...      awk -f prog.awk file...
```

| Variable | Meaning | Variable | Meaning |
|----------|---------|----------|---------|
| `$0` `$1` `$NF` | line, first, last field | `NR` `FNR` | record number (total, per file) |
| `NF` | fields in this line | `FS` `OFS` | input / output field separator |
| `RS` `ORS` | record separators | `FILENAME` | current file |
| `ENVIRON["X"]` | environment | `ARGV` `ARGC` | arguments |

**Patterns:** none · `/re/` · `$2 == "x"` · `$1 ~ /re/` · `$1 !~ /re/` · `NR==1` · `a, b` (range) · `BEGIN` · `END` · `&&` `||` `!`

**Functions:** `length substr(s,i,n) index split(s,a,sep) sub gsub match(s,re) sprintf toupper tolower int sqrt rand system`

**printf:** `%s %-10s %10s %d %5d %05d %f %.2f %8.2f %e %x %c %%` and `\n` yourself

**Statements:** `if else for while do break continue next nextfile exit return delete`

**Recipes**

```bash
awk '{ s += $3 } END { print s / NR }' f                     # average of column 3
awk '{ k[$2] += $3 } END { for (x in k) print x, k[x] }' f   # group-by sum
awk '!seen[$0]++' f                                          # unique, keep order
awk 'NR==FNR { a[$1]=$2; next } { print $0, a[$1] }' f1 f2   # join
awk -F, 'NR>1' f.csv                                         # skip header
awk 'length > 80' f                                          # long lines
awk '{ print $NF }' f                                        # last column
awk 'NR % 2' f                                               # odd lines
awk -v n=3 'NR <= n' f                                       # head
```

**gawk only:** `asort asorti gensub FPAT strftime systime BEGINFILE PROCINFO["sorted_in"] --lint -i inplace`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex32 && cd ~/bash-practice/ex32
printf '%s\n' "Asha eng 5200" "Ravi ops 4100" "Meena eng 6100" "Kabir hr 3900" "Lina ops 4500" "Omar eng 5800" > emp.txt
printf '%s\n' "region,product,qty,price" "north,widget,10,2.50" "south,gadget,5,10.00" "north,gadget,3,10.00" "east,widget,7,2.50" > sales.csv
printf '%s\n' "10.0.0.1 GET /a 200 512" "10.0.0.2 GET /b 404 128" "10.0.0.1 GET /a 200 512" "10.0.0.3 POST /c 500 32" > access.log
```

**Level A: Easy**
1. Print the **name and salary** of everyone in `emp.txt`.
2. Print only people in the `eng` department.
3. Print the line number and name for each person.
4. Print the number of lines in `access.log` using awk.

**Level B: Medium**
5. Print the **total** and the **average** salary.
6. Print the employee with the **highest** salary (name and pay).
7. Show how many people there are in each department.
8. Print the revenue (`qty × price`) per **row** of `sales.csv` as `product: amount`, skipping the header.
9. Count how many times each **status code** appears in `access.log`, sorted by code.
10. Print only the lines of `emp.txt` where the salary is above the average (two passes over the file, or store lines in an array).

**Level C: Challenge**
11. Print the average salary **per department** with two decimals, sorted by department.
12. Produce an aligned report with a header, one row per person (`%-8s %-5s %6d`), and a TOTAL line.
13. Using `NR==FNR`, join `emp.txt` with a file `bonus.txt` (`name percent`) and print `name total_pay` (salary plus bonus). People without a bonus keep their salary.
14. Show the **top 2** client IPs in `access.log` by total bytes.
15. Write `awk` that reads `sales.csv`, finds the columns **by name** (`qty`, `price`) from the header, and prints the grand total.
16. (Think!) Why does `awk "{ print $1 }" file` print whole lines?
17. (Think!) Why does `for (k in a)` print keys in a seemingly random order, and what is the fix?
18. (Think!) Why can `if (a["x"] == "")` change the result of a later `length(a)`?
19. (Think!) What is `NR==FNR` and when does it fail?
20. 🐍 Write Python equivalents for #7 (department count) and #6 (highest salary), then compare the length with the awk version.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
awk '{ print $1, $3 }' emp.txt

# 2
awk '$2 == "eng"' emp.txt

# 3
awk '{ print NR, $1 }' emp.txt

# 4
awk 'END { print NR }' access.log

# 5
awk '{ s += $3 } END { printf "total=%d avg=%.1f\n", s, s / NR }' emp.txt

# 6
awk '$3 > max { max = $3; who = $1 } END { print who, max }' emp.txt

# 7
awk '{ n[$2]++ } END { for (d in n) print d, n[d] }' emp.txt | sort

# 8
awk -F, 'NR > 1 { printf "%s: %.2f\n", $2, $3 * $4 }' sales.csv

# 9
awk '{ c[$4]++ } END { for (s in c) print s, c[s] }' access.log | sort

# 10  (two passes: first file computes the average, second prints)
awk 'NR == FNR { s += $3; n++; next } $3 > s / n' emp.txt emp.txt

# 11
awk '{ s[$2] += $3; n[$2]++ } END { for (d in s) printf "%s %.2f\n", d, s[d] / n[d] }' emp.txt | sort

# 12
awk 'BEGIN { printf "%-8s %-5s %6s\n", "NAME", "DEPT", "PAY" }
     { printf "%-8s %-5s %6d\n", $1, $2, $3; t += $3 }
     END { printf "%-14s %6d\n", "TOTAL", t }' emp.txt

# 13
printf '%s\n' "Asha 10" "Omar 5" > bonus.txt
awk 'NR == FNR { b[$1] = $2; next } { print $1, $3 * (1 + b[$1] / 100) }' bonus.txt emp.txt
# missing names give b[$1] = "" → 0, so their salary is unchanged

# 14
awk '{ b[$1] += $5 } END { for (ip in b) print b[ip], ip }' access.log | sort -rn | head -2

# 15
awk -F, 'NR == 1 { for (i = 1; i <= NF; i++) c[$i] = i; next }
         { t += $c["qty"] * $c["price"] }
         END { printf "%.2f\n", t }' sales.csv

# 16
# Double quotes let the SHELL expand $1 (an empty variable) before awk runs, so awk
# gets "{ print }", which prints the whole line. Use single quotes: awk '{ print $1 }'

# 17
# awk arrays are hash tables with no defined order. Pipe the output through sort
# (as above), or in gawk set PROCINFO["sorted_in"] = "@ind_str_asc".

# 18
# Reading a missing key CREATES it (with an empty value), so the array grows.
# Use  if ("x" in a)  to test without creating it.

# 19
# NR counts records across all files, FNR restarts per file, so NR==FNR is true only
# while reading the FIRST file. It fails if the first file is empty (NR==FNR stays true
# for the second file too). Alternatives: FILENAME == ARGV[1], or gawk's FNR==1 && NR!=1.

# 20
# from collections import Counter
# print(Counter(l.split()[1] for l in open("emp.txt")))
# best = max((l.split() for l in open("emp.txt")), key=lambda p: int(p[2])); print(best[0], best[2])
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| whole line printed instead of a field | double-quoted program | single quotes |
| `awk: syntax error` near `{` | missing quote or unbalanced `{ }` | check the program line by line |
| shell variable not visible | not passed | `-v name="$value"` |
| `$3 > 5000` seems wrong | text compared as strings | `$3+0 > 5000` |
| header counted as data | no `NR > 1` | skip it |
| keys in random order | hash table | `\| sort` |
| `function f never defined` | mawk/BWK awk lacks it | use gawk, or write it yourself |
| quoted CSV misparsed | `-F,` splits inside quotes | `FPAT`, `mlr`, Python |
| `print $1 $2` has no space | concatenation | `print $1, $2` |
| decimals look wrong | `%d` used for floats | `%.2f` |
| join finds nothing | key has trailing spaces/CR | `gsub(/\r/, "")` for Windows files |
| `awk: cannot open file` | typo or wrong folder | check the path |

---

## 💡 Habits of pro coders

1. **Single-quote** the program, pass data with `-v`.
2. **Skip the header** (`NR > 1`) and name the columns in `BEGIN` or the first line.
3. **Sort array output** (`| sort`) for reproducible results.
4. **Test with `in`**, not by reading `a[k]`.
5. **Use `printf`** for any aligned output.
6. **Move long programs to `.awk` files** with comments, and add extra function parameters as locals.
7. **Strip `\r`** when files come from Windows.
8. **Switch to Python** when the logic outgrows one screen.

## 📚 Extra resources

- **`man awk`** and the GNU manual: **gnu.org/software/gawk/manual** ("Effective AWK Programming")
- **grymoire.com/Unix/Awk.html**
- **catonmat.net/awk-one-liners-explained**
- **`gawk --lint`** to catch mistakes
- **Miller (`mlr`)**: **miller.readthedocs.io** for CSV/TSV/JSON as tables

## 🧠 Self-check

1. What does `awk 'pattern { action }'` do for each record?
2. What is the difference between `NR` and `FNR`, and what does `NR==FNR` do?
3. How do you pass a shell variable into awk safely?
4. Write a one-liner that sums column 3 and prints the average.
5. Why must you sort the output of `for (k in a)`?
6. When would you use Python instead of awk?

## ➡️ Next: Lesson 33 — `find`, `xargs` & Parallel (`-exec`, `-print0`, `xargs -P`, safe pipelines)
