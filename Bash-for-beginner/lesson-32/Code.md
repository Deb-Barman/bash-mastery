# Lesson 32 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Safe: everything happens in `~/bash-practice/lesson32-demo`, deleted at the end. Works with any awk; Part 10 uses **gawk-only** features and is skipped on other awks. The `demo` helper is the same as in Lesson 31: it prints a command after `$`, runs it in `bash -c`, and indents the output.

Sample data written by the script:

| File | Content |
|------|---------|
| `emp.txt` | `name dept salary` for six people (eng, ops, hr) |
| `sales.csv` | `region,product,qty,price` header plus six rows |
| `access.log` | seven web-server lines: `ip method path status bytes` |
| `prices.txt` / `orders.txt` | product prices (with an extra `sprocket`) and a small order list |

---

## Part 1: fields

| Command | Output |
|---------|--------|
| `{ print $1, $3 }` | name and salary |
| `{ print NR ": " $0 }` | numbered lines: `1: Asha eng 5200` |
| `{ print NF, $NF }` | field count and the **last** field: `3 5200` |
| `-F, 'NR > 1 { print $2 }'` | CSV column, header skipped |
| `-v OFS=' \| '` | output separator: `Asha \| eng \| 5200` |
| `$2 = "X"; print` | assigning a field rebuilds the line: `a X c` |
| `-F'[:;]'` | a regex separator: `a:b;c` → `c b a` |

---

## Part 2: patterns

- `$3 > 5000` has no action, so matching lines are printed whole: Asha, Meena, Omar
- `/eng/ { print $1 }` regex pattern
- `$2 == "ops" && $3 > 4200` → only Lina (4500)
- `NR == 2, NR == 4` is a **range** (records 2 to 4)
- `$1 ~ /^[AK]/` names starting with A or K; `$1 !~ /i/` names **without** an `i`: Asha, Meena, Omar
- `END { print NR " records" }` → `6 records`

---

## Part 3: BEGIN, END, arithmetic

- `s += $3` sums salaries: `total=29600 avg=4933.3`
- min and max are initialised on the first record (`NR == 1`), then updated by two patterns: `min 3900 max 6100`
- `BEGIN` prints a header before any input, `END` prints a footer after the last
- `BEGIN { print 7 / 2, int(7 / 2), 7 % 2, 2 ^ 10 }` → `3.5 3 1 1024`: awk divides **without** truncation, unlike Bash

---

## Part 4: arrays

| Program | Result |
|---------|--------|
| `sum[$2] += $3` | pay per department: eng 17100, hr 3900, ops 8600 |
| `n[$2]++` | head-count: eng 3, hr 1, ops 2 |
| `code[$4]++` on the log | status counts: 200 → 3, 302 → 1, 404 → 2, 500 → 1 |
| `bytes[$1] += $5`, sorted by bytes | `10.0.0.1 1088` is the heaviest client |
| `!seen[$0]++` | removes duplicate lines, keeps the first of each: `a b c` |
| word frequency | `the` appears 3 times |
| `split("a,b,c", parts, ",")` | `3 a c` |
| `a[1,2]` with `SUBSEP` | multi-key arrays: the key `1<SUBSEP>2` is split back into `1 2` |
| `r[NR] = $1` then a reverse loop | the names in reverse: Omar, Lina, Kabir ... |

The output of `for (k in a)` is in **undefined order**, so every demo pipes the result through `sort`.

---

## Part 5: reports

- Revenue per region = `qty × price`, printed with `printf "%-6s %8.2f\n"` and sorted: east 67.50, north 55.00, south 80.00
- Grand total: `TOTAL 202.50`
- **Columns by name:** line 1 fills `col["region"]=1`, `col["product"]=2` ...; later lines use `$col["product"]`
- `report.awk` is a script with a **user function** `band()`; the loop prints a header, one aligned line per person, and a total at the end (`BEGIN` / body / `END`), classifying pay as high, mid, or low

---

## Part 6: string functions

| Call | Result |
|------|--------|
| `length`, `toupper`, `tolower` | `12 HELLO, WORLD hello, world` |
| `substr(s, 1, 5)`, `substr(s, 8)`, `index(s, "World")` | `Hello World 8` (1-based positions) |
| `gsub(/-/, "+")` / `sub(/-/, "+")` | `a+b+c` / `a+b-c` |
| `match($0, /[0-9]+/)` then `substr($0, RSTART, RLENGTH)` | `4521 7 4`: the number, where it starts (7), how long (4) |
| `sprintf("%05.1f\|%-4s\|%3d", ...)` | `003.1\|ab  \|  7` |
| `gsub(/^ +\| +$/, "")` | trims both ends: `[padded]` |

---

## Part 7: joining files with `NR==FNR`

First command: while reading `prices.txt`, `NR==FNR` is true, so store each price and `next`; for `orders.txt` print `qty × price`. Output: `widget 4 x 2.50 = 10.00`, `gizmo 1 x 25.00 = 25.00`, `gadget 2 x 10.00 = 20.00`.

Second command: remember every product that was ordered, then print the lines of `prices.txt` whose product was **not** ordered: `sprocket 1.50`.

---

## Part 8: passing values in

- `-v min=5000` passes a number; the demo builds the command with the shell value of `limit`
- `-v d="$dept"` passes a string: `ops 2`
- `ENVIRON["HOME_NAME"]` reads an environment variable: `Asha`
- `ARGC` and `ARGV` hold the arguments: `2 emp.txt`

---

## Part 9: control flow

`for` with `continue` prints only even numbers `2 4`; `if/else` and the ternary operator `cond ? a : b` tag high salaries; `exit` stops at the third record (the `END` block would still run); `next` skips the `hr` line.

---

## Part 10: gawk extras

| Program | Result |
|---------|--------|
| `asort(a)` | sorts an array: smallest `3900`, largest `6100` |
| `gensub(/(\w+) (\w+)/, "\\2, \\1", "g")` | `Smith, John` (returns the new string instead of changing `$0`) |
| `FPAT` for `a,"b,c",d` | **3** fields, the second is `"b,c"`: the quoted comma is kept |
| `toupper(substr(...)) substr(...)` | `Gawk`: capitalise a word |

---

## 🧪 Experiments

1. Print the employee with the **highest** salary (name and pay) using one `awk` command.
2. Print the average salary **per department**, with two decimals.
3. Print only the departments with **more than one** person.
4. Add a column to the output showing the pay as a percentage of the total.
5. Count how many requests each URL got in `access.log` and list the top 2.
6. Change `report.awk` so that `band()` uses thresholds passed with `-v hi=5500 -v mid=4300`.
7. Rewrite the `NR==FNR` join to print `UNKNOWN` for products that are in `orders.txt` but not in `prices.txt`.
8. 🐍 Write the department totals in Python with a `defaultdict`, then compare with the one-line awk.

---

## ✅ New words in this file

`awk` `-F` `-v` `-f` · `$0 $1 $NF` · `NR NF FNR FS OFS RS ORS FILENAME ENVIRON ARGC ARGV` · `BEGIN` `END` · `/re/` `~` `!~` · `next` `exit` · `for (k in a)` `in` `delete` `split` `SUBSEP` · `length substr index sub gsub match RSTART RLENGTH sprintf toupper tolower int` · `printf` · `function` · `NR==FNR` · gawk: `asort gensub FPAT`
