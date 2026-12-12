# Lesson 32 — `awk` as a Programming Language

**Level 8 · Data & Text Wizardry · Time: ~90 minutes**

---

## 🎯 What you will learn

- The awk model: **records**, **fields**, and `pattern { action }`
- Built-in variables: `NR NF FNR FS OFS RS ORS FILENAME`
- `BEGIN` and `END` blocks, totals, min/max, averages
- **Associative arrays**: group-by, counting, de-duplicating
- String functions: `length substr index split sub gsub match sprintf toupper`
- `printf` for aligned **reports**
- Joining two files with `NR==FNR`
- User-defined **functions**, control flow, `-f` script files
- Passing shell values in safely, and a few **gawk** extras

> `awk` is a tiny programming language built for **columns of text**. If `sed` is a scalpel for lines, `awk` is a spreadsheet for the command line.

---

## 1. The model

`awk` reads input **record by record** (by default, a record is a line) and splits each record into **fields** (by default on whitespace).

```
awk 'pattern { action }' file
```

For every record: **if** the pattern is true, **run** the action. No pattern means "always". No action means "print the record".

```bash
awk '{ print $1, $3 }' emp.txt        # print fields 1 and 3 of every line
awk '$3 > 5000' emp.txt               # pattern only: print lines where field 3 > 5000
awk '/eng/ { print $1 }' emp.txt      # regex pattern
```

| Variable | Meaning |
|----------|---------|
| `$0` | the whole record |
| `$1`, `$2` … `$NF` | the fields; `$(NF-1)` is the one before last |
| `NF` | number of fields in this record |
| `NR` | record number so far (across all files) |
| `FNR` | record number in the **current** file |
| `FS` / `-F` | input field separator (a regex) |
| `OFS` | output field separator (default space) |
| `RS` / `ORS` | input / output record separator (default newline) |
| `FILENAME` | the current file name |

```bash
awk -F, 'NR > 1 { print $2 }' sales.csv       # CSV: skip the header line
awk -F'[:;]' '{ print $3, $2, $1 }'            # separator is a regex
awk -v OFS=' | ' '{ print $1, $2, $3 }' f      # join output with " | "
echo 'a b c' | awk '{ $2 = "X"; print }'       # assigning a field rebuilds the line: a X c
```

> 🐍 **Python bridge:** `awk '{ print $1, $3 }'` is `for line in f: p = line.split(); print(p[0], p[2])`. Remember: awk fields start at **1**, and `$0` is the whole line.

---

## 2. Patterns

| Pattern | Selects |
|---------|---------|
| *(none)* | every record |
| `/re/` | records matching the regex |
| `$2 == "ops"` | a comparison on a field |
| `$1 ~ /^A/` · `$1 !~ /^A/` | field matches / does not match |
| `$3 > 5000 && $2 == "eng"` | combine with `&&`, `\|\|`, `!` |
| `NR == 1` · `NR > 1` | by position |
| `NR==2, NR==4` | a **range**: from the record where the first is true to the one where the second is true |
| `BEGIN` | once, **before** any input |
| `END` | once, **after** all input (here `NR` is the total number of records) |

```bash
awk 'END { print NR " records" }' f           # count lines
awk '$2 == "ops" && $3 > 4200' f              # logic on fields
```

Comparisons: if both sides **look like numbers** awk compares them as numbers, otherwise as strings. `$3 > 5000` is numeric; `$1 > "M"` is alphabetical. Force one with `$1+0` (number) or `$1""` (string).

---

## 3. Variables, `BEGIN`/`END`, arithmetic

Variables need **no declaration**. An unset variable is `0` as a number and `""` as a string, so `s += $3` just works.

```bash
awk '{ s += $3 } END { printf "total=%d avg=%.1f\n", s, s / NR }' f
awk 'NR==1 { min=max=$3 } $3<min { min=$3 } $3>max { max=$3 } END { print min, max }' f
awk 'BEGIN { print 7/2, int(7/2), 7%2, 2^10 }'     # 3.5 3 1 1024
```

- Awk does **floating-point** math (unlike Bash), `int()` truncates.
- `^` (or `**`) is power; `++ -- += -= *= /=` work.
- **Concatenation** has no operator: `print "total: " s " items"`.
- Strings are quoted, **variables are not**; `print "x"` prints x, `print x` prints the variable.

---

## 4. Associative arrays

An array maps **keys** (strings) to values, like a Python `dict`. Keys are created on first use.

```bash
awk '{ sum[$2] += $3 } END { for (d in sum) print d, sum[d] }' emp.txt     # total pay per dept
awk '{ n[$2]++ }     END { for (d in n)   print d, n[d]   }' emp.txt        # head-count per dept
awk '{ code[$4]++ }  END { for (c in code) print c, code[c] }' access.log    # status code counts
awk '!seen[$0]++' f                                                          # remove duplicates, keep order
```

| Operation | Syntax |
|-----------|--------|
| set / read | `a[key] = v` · `a[key]` |
| test for a key **without creating it** | `key in a` |
| delete | `delete a[key]` · `delete a` |
| loop | `for (k in a) ...` (**order is not defined**: pipe to `sort`) |
| size | `length(a)` |
| multi-key | `a[i,j]`; split the key with `split(k, parts, SUBSEP)` |
| split a string | `n = split("a,b,c", parts, ",")` fills `parts[1..n]` |

`!seen[$0]++` is the famous one-liner: `seen[$0]` starts at 0 (false), `!` makes it true the first time, `++` then marks it as seen.

Reading a missing key **creates it** (as empty), which is a common bug source: test with `if (k in a)`.

> 🐍 **Python bridge:** `sum[$2] += $3` ↔ `sum[k] = sum.get(k, 0) + v` (or `defaultdict(int)`), `n[$2]++` ↔ `Counter`, `!seen[$0]++` ↔ `if line not in seen: seen.add(line)`.

---

## 5. String functions and `printf`

| Function | Does |
|----------|------|
| `length(s)` | characters in `s` (or in `$0` with no argument) |
| `substr(s, start, len)` | substring, **1-based**; omit `len` for "to the end" |
| `index(s, t)` | position of `t` in `s` (0 if absent) |
| `split(s, arr, sep)` | split into `arr`, returns the count |
| `sub(re, rep, target)` | replace the **first** match (target defaults to `$0`) |
| `gsub(re, rep, target)` | replace **all** matches; returns how many |
| `match(s, re)` | sets `RSTART` and `RLENGTH`, returns the position |
| `sprintf(fmt, ...)` | format into a string |
| `toupper(s)` `tolower(s)` | case |
| `int(x)` `sqrt(x)` `exp(x)` `log(x)` `sin(x)` `rand()` `srand()` | math |
| `system("cmd")` | run a shell command |

```bash
echo 'order 4521 shipped' | awk 'match($0, /[0-9]+/) { print substr($0, RSTART, RLENGTH) }'    # 4521
echo '  padded  ' | awk '{ gsub(/^ +| +$/, ""); print "[" $0 "]" }'                              # [padded]
```

`printf` gives you **aligned reports**:

| Format | Meaning |
|--------|---------|
| `%s` `%-10s` `%10s` | string, left-aligned in 10, right-aligned in 10 |
| `%d` `%5d` `%05d` | integer, width 5, zero padded |
| `%f` `%.2f` `%8.2f` | decimal with 2 places, width 8 |
| `%e` `%x` `%o` `%c` `%%` | scientific, hex, octal, character, a percent sign |

Unlike `print`, `printf` adds **no newline**: end the format with `\n`.

---

## 6. Reports, user functions, and script files

```awk
# report.awk
function band(pay) {
    if (pay >= 5500) return "high"
    if (pay >= 4300) return "mid"
    return "low"
}
BEGIN { printf "%-8s %-5s %6s  %s\n", "NAME", "DEPT", "PAY", "BAND" }
{
    printf "%-8s %-5s %6d  %s\n", $1, $2, $3, band($3)
    total += $3
}
END { printf "%-14s %6d\n", "TOTAL", total }
```

Run it: `awk -f report.awk emp.txt`. As an executable script, begin the file with `#!/usr/bin/awk -f`.

Function rules: parameters are **local**, everything else is **global**. To make a local variable, add an **extra parameter** that callers do not pass: `function f(x,   tmp, i) { ... }` (the extra spaces are only a convention).

**Control flow:** `if / else`, `for (i = 1; i <= n; i++)`, `for (k in a)`, `while`, `do … while`, `break`, `continue`, ternary `cond ? a : b`, and three awk specials:

| Statement | Effect |
|-----------|--------|
| `next` | stop with this record, read the next one |
| `nextfile` | skip the rest of this file |
| `exit` | stop reading; `END` still runs (`exit 3` sets the status) |

---

## 7. Two files and shell variables

### The `NR==FNR` join

`NR` counts across files, `FNR` restarts for each file, so `NR==FNR` is true **only while reading the first file**:

```bash
# prices.txt: "widget 2.50" ...   orders.txt: "widget 4" ...
awk 'NR==FNR { price[$1]=$2; next } { print $1, $2 * price[$1] }' prices.txt orders.txt
awk 'NR==FNR { seen[$1]; next } !($1 in seen)' orders.txt prices.txt      # lines of file 2 NOT in file 1
```

### Passing values in

```bash
awk -v min="$limit" '$3 >= min { print $1 }' emp.txt     # ✅ safe: awk treats it as DATA
awk "\$3 >= $limit { print \$1 }" emp.txt                # ❌ pastes shell text INTO the program
echo ... | awk -v d="$dept" '$2 == d'                     # strings too
VAR=x awk 'BEGIN { print ENVIRON["VAR"] }'                # environment variables
```

Use `-v name=value` for single values. Note that `-v` processes backslash escapes (`\n` becomes a newline); use `ENVIRON` if the value contains backslashes.

---

## 8. Choosing columns by name, and CSV limits

```bash
awk -F, 'NR==1 { for (i=1; i<=NF; i++) col[$i]=i; next } { print $col["product"], $col["qty"] }' sales.csv
```

The header row builds a name → column map, so the program keeps working when columns move.

**Real CSV** has quoted fields containing commas (`a,"b,c",d`). Plain `-F,` breaks on them. Options: `gawk` with `FPAT = "([^,]+)|(\"[^\"]+\")"`, `mlr` (Miller), `csvkit`, or Python's `csv` module (Lesson 34).

---

## 9. awk flavours

| Awk | Where | Notes |
|-----|-------|-------|
| **gawk** | most Linux (and Homebrew) | has all the extras below |
| **mawk** | Debian/Ubuntu default | very fast, fewer features |
| **BWK awk** | macOS, BSD | "one true awk", POSIX plus a bit |

POSIX features (everything above except this table) work everywhere. **gawk extras:**

| Feature | Example |
|---------|---------|
| `asort(a)` `asorti(a)` | sort an array |
| `gensub(re, rep, how, target)` | substitute **returning** the result, supports `\\1` groups |
| `FPAT` | define fields by their content (good for CSV) |
| `strftime()` `systime()` `mktime()` | dates (Lesson 35) |
| `BEGINFILE` / `ENDFILE` | per-file hooks |
| `PROCINFO["sorted_in"] = "@ind_str_asc"` | make `for (k in a)` sorted |
| `--lint` | warnings for sloppy programs |
| `-i inplace` | edit files in place |

---

## 10. awk or something else?

| Job | Tool |
|-----|------|
| edit text patterns | `sed` |
| columns, sums, group-by, reports | **`awk`** |
| nested data (JSON/YAML) | `jq` / `yq` |
| programs longer than ~50 lines, many data structures, libraries | Python |

> 🐍 Rule of thumb: if you reach for a second awk **function** or a nested array of arrays, switch to Python.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| double quotes around the program | shell expands `$1`, `$3` | single quotes |
| `'{ print $1 }` with `$1` meaning a **shell** variable | nothing is substituted | `-v var="$x"` |
| field numbers starting at 0 | `$0` is the whole line | fields start at **1** |
| `substr(s, 0, 3)` | behaves differently across awks | start at 1 |
| `for (k in a)` order | undefined | pipe through `sort` (or gawk `PROCINFO`) |
| reading `a[k]` to test existence | **creates** the key | `if (k in a)` |
| `$3 > 5000` on text | string comparison | `$3+0 > 5000` |
| `-F,` on quoted CSV | splits inside quotes | `FPAT`, `mlr`, Python `csv` |
| `-F' '` | means "any whitespace" (the default), not one space | `-F'[ ]'` |
| two-character separators such as `-F'[|][|]'` | a separator longer than one character is a **regex**, so escape it with brackets | `-F'[|][|]'` (a single `-F'|'` or `-F'.'` is literal) |
| `print $1 $2` | no space between | `print $1, $2` or `print $1 " " $2` |
| `$NF--` or changing `NF` | rebuilds the record | know that `$0` is re-joined with `OFS` |
| mawk lacks `gensub`, `asort`, `FPAT` | `function never defined` | check `awk --version` |

---

## ✅ Summary

- awk runs `pattern { action }` on every **record**, with fields `$1 … $NF` and counters `NR`, `NF`, `FNR`
- `BEGIN` runs once before input, `END` once after; use them for headers, totals, averages
- **Associative arrays** give group-by, counting, de-duplication (`!seen[$0]++`); sort the output of `for (k in a)`
- String functions: `length substr index split sub gsub match sprintf toupper`; `printf` makes aligned reports
- `NR==FNR` joins two files; `-v name="$value"` passes values in safely
- Write bigger programs in `-f file.awk` with functions (extra parameters = locals)
- gawk adds `asort`, `gensub`, `FPAT`, `strftime`; for real CSV use `FPAT`, `mlr`, or Python

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
