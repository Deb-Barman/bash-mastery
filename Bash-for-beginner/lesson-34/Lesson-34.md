# Lesson 34 — JSON, CSV & YAML

**Level 8 · Data & Text Wizardry · Time: ~90 minutes**

---

## 🎯 What you will learn

- **`jq`**: read, filter, transform, and **build** JSON from the command line
- Passing shell values into `jq` safely (`--arg`, `--argjson`), never by string glue
- Output formats: `-r`, `-c`, `@csv`, `@tsv`, `@sh`, `@uri`, `@base64`
- Reading JSON into **Bash variables and loops** without breaking on spaces
- **CSV** with `awk`, `sort`, `column`, `jq`, and why quoted CSV needs a real parser
- **JSON Lines** for big data, and **YAML** with `yq` (or Python as a fallback)

> **Golden rule:** never use `grep`, `sed`, or `awk` on JSON or YAML. They are **nested** formats, and regular expressions cannot follow nesting. Use a parser: `jq` for JSON, `yq` for YAML.

Install: `sudo apt install jq` or `brew install jq`. (`yq` is optional: `brew install yq`, or download it from the *mikefarah/yq* releases. There is also a different Python tool called `yq`, so check which you have.)

---

## 1. `jq` basics

`jq` reads JSON and applies a **filter**. The filter language is small and composable, like a pipeline inside a pipeline.

```bash
jq '.' file.json                  # pretty-print
jq '.company' file.json           # a key               → "Acme"
jq '.users[0].name' file.json     # index into arrays   → "Asha"
jq '.users[].name' file.json      # every element       → "Asha" "Ravi" ...
jq '.users | length' file.json    # pipe inside jq
jq '.users[1:3]' file.json        # slice
jq '.missing' file.json           # → null (not an error)
```

| Option | Meaning |
|--------|---------|
| `-r` | **raw** output: strings without quotes (what you want for Bash) |
| `-c` | **compact**: one line per result |
| `-e` | exit status `1` if the last output is `false`/`null` (use in `if`) |
| `-n` | no input; start from `null` (use with `--arg` to **build** JSON) |
| `-s` | **slurp**: read all inputs into one array |
| `-R` | read each line as a raw **string** |
| `-S` | sort object keys |
| `--arg n v` | string variable `$n` |
| `--argjson n v` | JSON variable `$n` (numbers, booleans, objects) |
| `--tab` / `--indent N` | formatting |

Useful path tricks: `.a.b.c`, `.["odd key"]`, `.a?` (no error if `.a` is not an object), `.users[]?`, and `//` for a **default**:

```bash
jq -r '.users[3].address.city // "unknown"' file.json
```

> 🐍 **Python bridge:** `jq '.users[0].name'` ↔ `data["users"][0]["name"]`; `// "x"` ↔ `.get(k) or "x"`; `jq -r` ↔ `print(value)` (no JSON quotes).

---

## 2. Filtering and summarising

| Filter | Does |
|--------|------|
| `select(cond)` | keep only items where `cond` is true |
| `map(f)` | apply `f` to each element of an array |
| `sort_by(.k)` `group_by(.k)` `unique_by(.k)` `unique` | sort / group / dedupe |
| `min_by(.k)` `max_by(.k)` | smallest / largest element |
| `add` | sum numbers, join strings, merge objects/arrays |
| `length` `keys` `has("k")` `type` | size, keys, key test, type name |
| `any(f)` `all(f)` | boolean tests over an array |
| `first` `last` `limit(n; f)` | take some results |
| `index("x")` `contains` `inside` | search |
| `test("re")` `sub` `gsub` `split` `join` | strings and regex |
| `ascii_downcase` `ltrimstr` `tostring` `tonumber` | conversions |

```bash
jq -r '.users[] | select(.age > 30) | .name'                       # names of people over 30
jq '.users | map(.age) | add / length'                              # average age
jq -r '.users | max_by(.age) | .name'                               # oldest
jq -c '.users | sort_by(.age) | map(.name)'                         # names, youngest first
jq -c '.users | group_by(.address.city) | map({city: .[0].address.city, count: length})'
jq -c '[.users[].tags[]] | unique'                                  # every tag once
jq -c '.users | map(select(.tags | index("dev"))) | map(.name)'     # who has the tag
```

`select` inside a stream is the jq version of `grep`/`awk` patterns: `.[] | select(...)`.

---

## 3. Transforming and building

```bash
jq -c '.users[] | {name, city: .address.city}'          # new objects (`name` is shorthand for name: .name)
jq -r '.users[] | "\(.name) is \(.age)"'                # string interpolation  \( ... )
jq 'del(.users[0].address)'                             # remove a key
jq '.users |= map(.age += 1)'                           # update in place (|= and += are "update" operators)
jq '.users[0] | to_entries'                             # object → [{key, value}]
jq '.address | with_entries(.value |= ascii_upcase)'    # change every value of an object
jq 'reduce .users[] as $u (0; . + $u.age)'              # fold with an accumulator
jq '{total: (.users | length), names: [.users[].name]}' # build a summary
jq 'walk(if type == "string" then ascii_downcase else . end)'   # change every string anywhere
```

Three things to remember: `|` passes a value to the next filter, `,` produces several outputs, and `[ ... ]` **collects** a stream into an array.

`try ... catch` and `?` protect a filter from errors: `.users | map(try (.address.city | ascii_downcase) catch "?")`.

---

## 4. Getting Bash values in: `--arg`

**Never build JSON by pasting shell text together.** A quote or backslash in the data corrupts it, and it is an injection risk:

```bash
name='Asha O'\''Brien "The Great"'
echo "{\"name\": \"$name\"}"                          # ❌ invalid JSON
jq -n --arg name "$name" --argjson age 30 '{name: $name, age: $age}'     # ✅ always valid
```

Use the same variables to filter:

```bash
jq --arg n "$want" '.users[] | select(.name == $n) | .id' file.json
jq --argjson min "$min_age" '.users[] | select(.age >= $min)' file.json
```

| Option | When |
|--------|------|
| `--arg name value` | the value is a **string** |
| `--argjson name value` | the value is **JSON** (a number, `true`, `[1,2]`) |
| `--slurpfile name file` | all JSON values in a file, as an array |
| `--rawfile name file` | a file's text as one string |
| `$ENV.HOME` or `env.HOME` | an environment variable |

Never put `$var` **inside** the jq program text (`jq ".name == \"$x\""`): the shell would paste the value into the code.

> 🐍 **Python bridge:** `--arg` is the same idea as parameterised SQL queries or `json.dumps(obj)`: let the library encode the data instead of building text.

---

## 5. Output formats

```bash
jq -r '.users[] | [.id, .name, .age] | @csv'        # 1,"Asha",29
jq -r '.users[] | [.id, .name] | @tsv'              # tab-separated, safest for Bash
jq -r '.users[0] | [.name, .tags[0]] | @sh'         # 'Asha' 'admin'   (shell-quoted)
jq -r '@uri'    jq -r '@base64'    jq -r '@base64d' # encode and decode
jq -r '@json'   jq -r '@html'                       # JSON-encode / HTML-escape a value
```

For a header row, build an array of arrays first: `jq -r '(["id","name"], (.users[] | [.id, .name])) | @tsv'`. `@csv` and `@tsv` need **arrays**, and they quote or escape for you.

---

## 6. JSON into Bash: safe patterns

```bash
# 1. a list into an array (one item per line)
mapfile -t names < <(jq -r '.users[].name' users.json)
echo "${#names[@]} users: ${names[*]}"

# 2. rows with several fields: tab-separated, read in your shell
while IFS=$'\t' read -r id name city; do
    echo "$id $name $city"
done < <(jq -r '.users[] | [.id, .name, (.address.city // "-")] | @tsv' users.json)

# 3. one value into a variable
count=$(jq '.users | length' users.json)

# 4. a yes/no test with the exit status
if jq -e '.users | any(.name == "Kabir")' users.json > /dev/null; then echo found; fi
```

Why `@tsv`? A tab is rare inside text, and `jq` escapes any tab it finds as `\t`, so `read` splits correctly. If a **field can be empty**, `read` merges consecutive tabs when `IFS` is whitespace, so provide a placeholder like `// "-"` (as above).

For values that may contain newlines use NUL separation: `jq -j '.items[] | .name, "\u0000"'` then `read -r -d ''`.

**Never `eval` jq output.** If you need shell assignments, `@sh` quotes values safely, but `read`/`mapfile` are simpler and safer.

---

## 7. CSV

CSV looks simple and is not: fields can contain **commas, quotes, and newlines** if they are quoted (`"a, b"`, `"say ""hi"""`).

| Task | Simple CSV (no quoted commas) | Real-world CSV |
|------|-------------------------------|----------------|
| column sums, group-by | `awk -F, 'NR>1 { s[$2] += $3 } END { ... }'` | Python `csv`, `mlr`, `csvkit` |
| sort by a column | `sort -t, -k3,3nr` | same tools |
| show as a table | `column -s, -t file.csv` | `mlr --icsv --opprint cat` |
| pick columns | `cut -d, -f1,3` or `awk -F, '{print $1,$3}'` | `mlr cut -f name,salary` |
| join two files | `join -t, -1 1 -2 1 <(sort a) <(sort b)` | `mlr join` |

Keep the header out of `sort`: `(head -1 f; tail -n +2 f | sort -t, -k3,3nr)`.

**CSV to JSON** with only `jq`:

```bash
jq -R -n '[inputs | split(",")] | .[0] as $h | .[1:] | map([$h, .] | transpose | map({(.[0]): .[1]}) | add)' data.csv
```

**JSON to CSV:** `jq -r '.[] | [.a, .b] | @csv'` (add a header array first).

**Quoted fields break `awk -F,`** (`"likes tea, and coffee"` becomes two fields), while Python's `csv` module reads them correctly:

```bash
python3 -c 'import csv, sys; [print(r["note"]) for r in csv.DictReader(open(sys.argv[1]))]' file.csv
```

For serious CSV work in the shell, install **Miller** (`mlr`) or **csvkit**: they understand quoting, headers, and types.

---

## 8. JSON Lines (JSONL)

One JSON object **per line**. Easy to stream, append, `grep`, and split, so logs and big exports use it.

```bash
jq -c '.users[]' users.json > users.jsonl      # array → lines
jq -c 'select(.age > 30) | .name' users.jsonl  # processes ONE line at a time (constant memory)
jq -s 'map(.age) | add' users.jsonl            # slurp: all lines into one array
jq -n '[inputs.age] | add' users.jsonl         # same, using `inputs`
wc -l users.jsonl                              # = number of records
```

For one **huge** JSON document, `jq --stream` processes it in pieces. Tools such as `gron` (flatten JSON to greppable lines), `jless`/`fx` (interactive viewers) are great for exploring unknown data.

---

## 9. YAML

YAML is JSON-like but indentation-based. Use **`yq`** (the *mikefarah* Go version):

```bash
yq '.app.port' config.yml                 # 8080
yq '.servers[].host' config.yml           # every host
yq -i '.app.debug = true' config.yml      # edit in place (keeps comments)
yq -o=json '.' config.yml | jq ...        # convert YAML → JSON, then use jq
yq -P '.' file.json                       # JSON → pretty YAML
```

No `yq`? Convert with Python (PyYAML is common): 

```bash
python3 -c 'import sys, json, yaml; print(json.dumps(yaml.safe_load(sys.stdin)))' < config.yml | jq '.app.port'
```

YAML traps:

- **Indentation is syntax**: use spaces, never tabs.
- Unquoted `no`, `yes`, `on`, `off` can become **booleans** in YAML 1.1 parsers (the "Norway problem": `country: no` is `false`). Quote such strings.
- `1.10` is the number `1.1`, `010` may be octal: quote version numbers.
- Use `yaml.safe_load` in Python, never `yaml.load` on untrusted text.

Other formats: **XML** → `xmllint --xpath`, `xq`; **TOML** → Python `tomllib` or `tomlq`; **INI** → `crudini` or a small `awk`; **`.env`** → source it only if you trust it, otherwise parse `KEY=value` lines.

---

## 10. APIs

```bash
curl -fsS -H "Authorization: Bearer $TOKEN" "https://api.example.com/items?limit=100" \
    | jq -r '.items[] | [.id, .name] | @tsv'
```

- `curl -f` fails on HTTP errors, `-s` hides the progress bar, `-S` still shows real errors.
- **Check the response** before parsing: `jq -e '.items' > /dev/null || { echo "bad response" >&2; exit 1; }`.
- Never print or log tokens; pass them from the environment or a protected file.
- Follow pagination (`next` links or cursors) in a loop and respect rate limits (`sleep`, `Retry-After`).

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `grep`/`sed` on JSON | breaks on nesting, whitespace, escapes | `jq` |
| `jq '.name'` printed with quotes | JSON string | `jq -r` |
| building JSON with `echo "{\"a\": \"$x\"}"` | invalid or injectable | `jq -n --arg x "$x" '{a: $x}'` |
| `$var` inside the jq program in double quotes | shell pastes it into the code | `--arg`, single-quoted program |
| `jq '.a.b'` when `.a` is a string | error "Cannot index string" | `.a.b?` or `try` |
| `select(.x == 1)` returns nothing | `1` vs `"1"` type mismatch | `tonumber` / `tostring` |
| `jq` prints several results where you want one | stream | wrap in `[ ... ]` or use `first` |
| `@csv` on a non-array | error | `[ ... ] \| @csv` |
| reading rows with `for x in $(jq ...)` | splits on spaces | `mapfile` / `while read` with `@tsv` |
| empty fields shifting columns in `read` | whitespace `IFS` merges tabs | placeholder `// "-"` |
| `awk -F,` on quoted CSV | wrong field count | Python `csv`, `mlr` |
| `sort` on a CSV with a header | header is sorted too | `(head -1; tail -n +2 \| sort)` |
| `jq` on a huge file with `-s` | loads everything into memory | JSON Lines, `--stream` |
| `yq` is the wrong `yq` | different syntax | `yq --version` |
| `no`/`yes` in YAML | silently a boolean | quote the string |
| `jq -e` with a legitimate `false`/`null` | exit status 1 | know that `-e` tests the **value** |

---

## ✅ Summary

- **Use parsers, not regexes:** `jq` for JSON, `yq` for YAML, a CSV parser for real CSV
- `jq` filters: `.a.b`, `.[]`, `select`, `map`, `sort_by`, `group_by`, `unique`, `add`, `//`, `|=`, `reduce`, `try`
- Pass shell values with **`--arg`/`--argjson`**; build JSON with `jq -n`; never glue strings
- Output: `-r` for plain text, `-c` for one line, `@tsv`/`@csv`/`@sh`/`@uri` for formats
- Into Bash: `mapfile -t arr < <(jq -r ...)`, `while IFS=$'\t' read` with `@tsv`, `jq -e` for tests
- CSV: `awk`/`sort`/`column` for simple files; **Python `csv`**, `mlr`, or `csvkit` for quoted ones
- JSON Lines scales; YAML needs `yq` (or PyYAML) and care with `no`/`yes`/indentation

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
