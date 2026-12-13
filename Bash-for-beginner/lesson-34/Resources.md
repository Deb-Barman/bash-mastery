# Lesson 34 — Resources

## 📋 Cheat Sheet

**jq options:** `-r` raw · `-c` compact · `-e` exit status from value · `-n` no input · `-s` slurp · `-R` raw lines · `-S` sort keys · `--arg n v` string · `--argjson n v` JSON · `--tab` · `--stream`

**Paths:** `.` · `.a` · `.a.b` · `.["k"]` · `.[0]` · `.[1:3]` · `.[]` · `.a?` · `.. ` (everything) · `a // "default"`

| Filter | Meaning |
|--------|---------|
| `select(c)` | keep if `c` is true |
| `map(f)` | `[.[] \| f]` |
| `sort_by(.k)` `group_by(.k)` `unique_by(.k)` `unique` | order / group / dedupe |
| `min_by` `max_by` `add` `length` `keys` `has("k")` `type` | summaries |
| `any(f)` `all(f)` `first` `last` `limit(n; f)` | tests / pick |
| `to_entries` `from_entries` `with_entries(f)` | objects ↔ arrays |
| `del(.k)` `.k = v` `.k \|= f` `.k += v` | change |
| `test("re")` `sub` `gsub` `split` `join` `ascii_downcase` `tonumber` `tostring` | strings |
| `reduce .[] as $x (init; expr)` | fold |
| `walk(f)` `paths` `recurse` | whole-tree work |
| `try f` `f?` `error` | error handling |
| `"text \(.a)"` | interpolation |

**Formats:** `@csv @tsv @sh @uri @base64 @base64d @json @html` (`@csv`/`@tsv` need arrays)

**Bash patterns**

```bash
mapfile -t arr < <(jq -r '.items[].name' f.json)
while IFS=$'\t' read -r a b; do ...; done < <(jq -r '.[] | [.a, (.b // "-")] | @tsv' f.json)
if jq -e '.ok' f.json > /dev/null; then ...; fi
jq -n --arg k "$k" --argjson n "$n" '{key: $k, count: $n}'
curl -fsS "$url" | jq -r '.data[] | .id'
```

**CSV:** `awk -F, 'NR>1 {...}'` (simple) · `(head -1 f; tail -n +2 f | sort -t, -k3,3nr)` · `column -s, -t f` · Python `csv`, `mlr`, `csvkit` (quoted)

**YAML:** `yq '.a.b' f.yml` · `yq -i '.a = 1' f.yml` · `yq -o=json '.' f.yml` · fallback `python3 -c 'import sys,json,yaml; print(json.dumps(yaml.safe_load(sys.stdin)))'`

**JSON Lines:** `jq -c '.[]' a.json > a.jsonl` · `jq 'select(...)' a.jsonl` · `jq -s 'length'` · `jq -n '[inputs.x] | add'`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex34 && cd ~/bash-practice/ex34
cat > users.json << 'EOF'
{"company":"Acme","users":[
 {"id":1,"name":"Asha","age":29,"address":{"city":"Siliguri"},"active":true},
 {"id":2,"name":"Ravi","age":35,"address":{"city":"Kolkata"},"active":false},
 {"id":3,"name":"Meena","age":41,"address":{"city":"Siliguri"},"active":true},
 {"id":4,"name":"Kabir","age":23,"address":null,"active":true}]}
EOF
printf '%s\n' "name,dept,salary" "Asha,eng,5200" "Ravi,ops,4100" "Meena,eng,6100" "Kabir,hr,3900" > data.csv
printf '%s\n' 'name,note' 'Asha,"likes tea, and coffee"' > tricky.csv
printf '%s\n' "app:" "  port: 8080" "  debug: false" > config.yml
```

**Level A: Easy**
1. Print the company name **without quotes**.
2. Print every user's name, one per line.
3. Print the number of users.
4. Print Meena's age.

**Level B: Medium**
5. Print the names of **active** users.
6. Print the average age.
7. Print `city: count` for each city, writing `none` for users without an address.
8. From shell variables `n="Zoya O'Neil"` and `a=27` build the JSON `{"name": ..., "age": ...}` safely.
9. Convert the users to CSV with the header `id,name,city`.
10. In Bash, loop over the users and print `NAME lives in CITY` (use `-` for no city).

**Level C: Challenge**
11. Write a new file `older.json` where every age is **+1**, leaving `users.json` unchanged.
12. Convert `data.csv` to a JSON array of objects with `salary` as a **number**.
13. Use `awk` to print the department with the highest total salary.
14. Print the `note` column of `tricky.csv` correctly (the comma is inside the quotes).
15. Convert `config.yml` to JSON, change the port to 9090, and print it (compact).
16. (Think!) Why does `jq '.company'` print quotes, and when do you need `-r`?
17. (Think!) Why is `grep '"name"' users.json` a bad way to read names?
18. (Think!) Why is `--arg` safer than building the JSON string with `echo`?
19. (Think!) When would you choose JSON Lines over one big JSON array?
20. 🐍 Write Python for #5, #6, and #7 and compare with the `jq` versions.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
jq -r '.company' users.json

# 2
jq -r '.users[].name' users.json

# 3
jq '.users | length' users.json

# 4
jq '.users[] | select(.name == "Meena") | .age' users.json

# 5
jq -r '.users[] | select(.active) | .name' users.json

# 6
jq '.users | map(.age) | add / length' users.json

# 7
jq -r '.users | group_by(.address.city) | .[] | "\(.[0].address.city // "none"): \(length)"' users.json

# 8
n="Zoya O'Neil"; a=27
jq -n -c --arg n "$n" --argjson a "$a" '{name: $n, age: $a}'

# 9
jq -r '(["id","name","city"], (.users[] | [.id, .name, (.address.city // "")])) | @csv' users.json

# 10
while IFS=$'\t' read -r name city; do
    echo "$name lives in $city"
done < <(jq -r '.users[] | [.name, (.address.city // "-")] | @tsv' users.json)

# 11
jq '.users |= map(.age += 1)' users.json > older.json

# 12
jq -R -n -c '[inputs | split(",")] | .[0] as $h | .[1:]
             | map([$h, .] | transpose | map({(.[0]): .[1]}) | add | .salary |= tonumber)' data.csv

# 13
awk -F, 'NR > 1 { t[$2] += $3 } END { for (d in t) if (t[d] > max) { max = t[d]; best = d } print best, max }' data.csv

# 14
python3 -c 'import csv; [print(r["note"]) for r in csv.DictReader(open("tricky.csv"))]'

# 15
python3 -c 'import sys, json, yaml; print(json.dumps(yaml.safe_load(sys.stdin)))' < config.yml \
    | jq -c '.app.port = 9090'
# with the Go yq:  yq -o=json '.app.port = 9090' config.yml

# 16
# jq prints JSON, and a JSON string has quotes. Use -r (raw) whenever the output goes to
# Bash, a file, or another command and you want the plain text.

# 17
# JSON can be on one line, have any whitespace, use escapes (\" \u00e9), and nest
# keys with the same name at different levels. Text tools cannot tell which "name" is which.

# 18
# --arg passes the value as DATA and jq escapes it. With echo, any quote, backslash,
# or newline in the value breaks the JSON (and can inject extra keys).

# 19
# JSONL: append records safely, process one line at a time with constant memory, split
# and grep by line, and a broken line does not ruin the rest. One big array must be
# read completely before you can use any of it.

# 20
# import json; d = json.load(open("users.json"))["users"]
# print([u["name"] for u in d if u["active"]])
# print(sum(u["age"] for u in d) / len(d))
# from collections import Counter
# print(Counter((u["address"] or {}).get("city", "none") for u in d))
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| output has quotes | JSON strings | `-r` |
| `jq: error: ... is not defined` | `$var` not passed | `--arg var "$x"` |
| `parse error: Invalid numeric literal` | input is not JSON (HTML error page, empty) | check `curl -f`, print the raw input |
| `Cannot index string with string` | wrong path or type | `.a?`, check with `type` |
| `Cannot iterate over null` | `.[]` on `null` | `.a[]?` or `(.a // [])[]` |
| `cannot be csv-formatted, only an array` | `@csv` on a non-array | wrap in `[ ... ]` |
| `jq: command not found` | not installed | `apt install jq` / `brew install jq` |
| rows shifted in `while read` | empty fields with whitespace `IFS` | `// "-"` placeholder |
| numbers compared wrongly | `"5"` vs `5` | `tonumber` / `tostring` |
| `yq` syntax errors | Python `yq` vs Go `yq` | `yq --version` |
| YAML value changed type | `no`, `1.10`, `010` | quote it |
| `awk` misreads CSV | quoted commas | `csv` module, `mlr` |
| `jq -s` runs out of memory | huge file | JSON Lines or `--stream` |

---

## 💡 Habits of pro coders

1. **Parse with parsers.** JSON → `jq`, YAML → `yq`, CSV → `csv`/`mlr`.
2. **Pass data with `--arg`/`--argjson`**, never inside the program text.
3. **Use `-r` for Bash, `-c` for pipelines**, and `@tsv` for rows.
4. **Check inputs** with `jq -e` before relying on fields.
5. **Provide defaults** with `// ` and guard with `?`.
6. **Use `curl -fsS`** and validate the response before parsing.
7. **Keep secrets out of logs** and out of command lines (use env vars or files).
8. **Prefer JSON Lines** for big or growing data.

## 📚 Extra resources

- **jqlang.github.io/jq/manual/** (the manual) and **jqplay.org** (try filters online)
- **github.com/mikefarah/yq** (the Go `yq`)
- **miller.readthedocs.io** (`mlr`) and **csvkit.readthedocs.io**
- **github.com/tomnomnom/gron** and **github.com/PaulJuliusMartinez/jless**
- **`man jq`**; **yaml.org/spec** (for the traps)

## 🧠 Self-check

1. Why not use `grep` or `sed` on JSON?
2. What are `--arg` and `--argjson`, and when do you use each?
3. Write a `jq` command that prints names of users older than 30.
4. How do you read several fields per record into a Bash loop safely?
5. Why does `awk -F,` fail on `"a, b"` and what should you use?
6. What is JSON Lines and why is it good for large data?

## ➡️ Next: Lesson 35 — Dates, Time & Durations (`date -d`, epoch seconds, `printf '%(...)T'`, time zones)
