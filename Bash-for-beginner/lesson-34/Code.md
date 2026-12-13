# Lesson 34 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Safe: everything happens in `~/bash-practice/lesson34-demo`, deleted at the end. **No network** is used. Needs **`jq`** (the script explains how to install it and exits politely if it is missing). Python 3 is optional and only used for quoted CSV and the YAML fallback. The `demo` helper prints a command, runs it in `bash -c`, and indents the output.

The script writes four sample files:

| File | Content |
|------|---------|
| `users.json` | company `Acme` with four users: id, name, age, tags (array), address (object or `null`), active |
| `data.csv` | `name,dept,salary` for four people |
| `tricky.csv` | CSV with **quoted commas** and doubled quotes |
| `config.yml` | an `app` block and a list of `servers` |

---

## Part 1: paths and basics

| Command | Result |
|---------|--------|
| `.company` | `"Acme"` (a JSON string, with quotes) |
| `-r '.company'` | `Acme` (**raw**, what Bash wants) |
| `.users \| length` | `4` |
| `.users[0].name` / `.users[].name` | one name / every name |
| `-c '.users[0]'` | the whole object on one line |
| `.users[0] \| keys` | the sorted keys |
| `.users[3].address.city` | `null`: Kabir has no address, and a missing path is not an error |
| `... // "unknown"` | `//` supplies a default: `unknown` |
| `.users[1:3] \| map(.name)` | a slice: Ravi, Meena |

---

## Part 2: filtering and summarising

- `select(.age > 30)` → Ravi, Meena
- `[.users[] | select(.active)] | length` → `3` (the square brackets **collect** the stream)
- `map(.age) | add / length` → average age `32`
- `max_by(.age)` → Meena; `sort_by(.age) | map(.name)` → youngest first
- `group_by(.address.city) | map({city, count})` → one group per city (`null` for Kabir)
- `[.users[].tags[]] | unique` → `admin dev ml ops`
- `any(.age > 40)` → `true`; `select(.tags | index("dev"))` → Asha, Meena

---

## Part 3: building new JSON

`{name, city: (.address.city // null)}` builds new objects. `"\(.name) is \(.age)"` is **string interpolation**. `del(.address, .tags)` removes keys, `.users |= map(.age += 1)` updates every age in place (`[30,36,42,24]`), `to_entries | map(.key)` lists keys, `with_entries(.value |= ascii_upcase)` upper-cases the values of an object, and `reduce` folds the stream into one number (the total age, `128`).

---

## Part 4: `--arg` and the broken way

The script uses a name containing **an apostrophe and double quotes**: `Asha O'Brien "The Great"`.

- `jq -n --arg name "$name" --argjson age 30 '{name: $name, age: $age}'` prints valid JSON with the quotes escaped
- gluing the same text into `{"name": "..."}` produces **invalid JSON**, and the script proves it by piping the result to `jq`
- `--argjson min 30` passes a **number**, `--arg n Ravi` passes a **string**, and both are used as `$min` and `$n` inside the filter

---

## Part 5: output formats

`@csv` quotes strings (`1,"Asha",29`); `@tsv` separates with tabs (the demo shows them as `<TAB>` and builds a header with an array of arrays); `@sh` prints shell-quoted words (`'Asha' 'admin'`); `@uri` percent-encodes (`a%20b%26c`); `@base64` and `@base64d` encode and decode.

---

## Part 6: JSON into Bash

| Technique | Shows |
|-----------|-------|
| `mapfile -t names < <(jq -r ...)` | four names in an array |
| `while IFS=$'\t' read -r id name city ... < <(jq -r '... @tsv')` | rows split into variables. Kabir has no city, so the filter prints `-` (a placeholder, so the empty field cannot shift the columns) |
| `jq -e '... any(.name == "Kabir")'` | exit status `0`, so `if` works |
| `jq -e '... any(.name == "Zed")'` | exit status `1` |
| `count=$(jq '.users \| length' ...)` | a number used in `$(( ))` |

---

## Part 7: CSV

- `awk -F, 'NR > 1 { s += $3 }'` sums salaries (`19300`), and an array groups them by department
- `(head -1 data.csv; tail -n +2 data.csv | sort -t, -k3,3nr)` sorts by salary **keeping the header on top**
- a table view with `column -s, -t` (or `awk printf` if `column` is not installed)
- `jq -R -n '[inputs | split(",")] | ...'` turns CSV into an array of objects using the first line as keys
- **The trap:** on `tricky.csv`, `awk -F,` reports **3 fields** for the first row because of the comma inside the quotes, while Python's `csv.DictReader` correctly reports **2** and returns `likes tea, and coffee` and `said "hello"`

---

## Part 8: JSON Lines

`jq -c '.users[]' users.json > users.jsonl` writes one object per line (4 lines). Then `select(.age > 30)` works record by record; `-s` slurps all records into an array; `-n '[inputs.age]'` collects the ages while streaming; and plain `grep -c '"active":true'` counts matches, which is fine **because each line is complete compact JSON**.

---

## Part 9: YAML

If the Go `yq` is installed the script uses it. Otherwise it converts YAML to JSON with Python + PyYAML and pipes to `jq`: `.app.port` is `8080`, `.servers[].host` lists both hosts. The last demo shows the **"no" problem**: `yaml.safe_load("answer: no")` gives `{'answer': False}`.

---

## Part 10: more jq

`paths(type == "number")` lists where numbers are (8 of them), `.. | numbers` finds every number at any depth (`138` in total), `limit(2; ...)` takes the first two results, `map({(.name): .age}) | add` builds a **lookup object**, `test("^[AM]")` filters by regex, `walk(...)` changes every string everywhere, `try ... catch "?"` handles the user without an address, and `-S` sorts keys.

---

## 🧪 Experiments

1. Print the names of users who are **active** and have the tag `dev`.
2. Turn `users.json` into a CSV with a header: `id,name,city`.
3. Change `jq -r` to `jq` in the `mapfile` line and look at the quotes that appear in the array.
4. Add a user whose name contains a **comma** and see what each CSV tool does with it.
5. Use `--arg` to build a JSON object from three shell variables.
6. Convert `config.yml` to JSON and then change the port with `jq '.app.port = 9090'`.
7. Use `jq -s` and `group_by(.dept)` on a JSON Lines file of employees.
8. 🐍 Write the same "average age" and "group by city" in Python and compare the line count.

---

## ✅ New words in this file

`jq` `-r -c -e -n -s -R -S` `--arg --argjson` · `.a.b` `.[]` `.[1:3]` `//` `|` `,` `[ ]` · `select map sort_by group_by unique max_by add length keys any index test walk reduce try limit paths` · `|=` `+=` · `@csv @tsv @sh @uri @base64 @base64d` · `mapfile -t` · `IFS=$'\t' read` · `awk -F,` · `sort -t, -k` · `column -s, -t` · JSON Lines (`jq -c`, `-s`, `inputs`) · `yq` · PyYAML `safe_load`
