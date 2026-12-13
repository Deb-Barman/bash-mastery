#!/usr/bin/env bash
# ==========================================================
# Lesson 34 - Code.sh
# Topic : structured data in Bash: jq (select, map, group_by,
#         update, arguments, @csv/@tsv/@sh), reading JSON into
#         Bash safely, CSV with awk/jq/Python, JSON Lines,
#         YAML via yq or Python
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson34-demo
#         and cleans up after itself. No network is used.
# Needs : jq 1.6+  (sudo apt install jq / brew install jq)
#         python3 (optional, for quoted CSV and YAML parts)
# ==========================================================

DEMO="$HOME/bash-practice/lesson34-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

if ! command -v jq > /dev/null 2>&1; then
    echo "This lesson needs jq. Install it with: sudo apt install jq   (or: brew install jq)"
    cd "$HOME" && rm -r "$DEMO"
    exit 0
fi

# demo "command": print it, then its output indented
demo() {
    printf '\n$ %s\n' "$1"
    bash -c "$1" 2>&1 | head -14 | sed 's/^/   /'
}

# --- sample data -------------------------------------------
cat > users.json << 'EOF'
{"company": "Acme",
 "users": [
  {"id": 1, "name": "Asha",  "age": 29, "tags": ["admin", "dev"], "address": {"city": "Siliguri", "zip": "734001"}, "active": true},
  {"id": 2, "name": "Ravi",  "age": 35, "tags": ["ops"],          "address": {"city": "Kolkata",  "zip": "700001"}, "active": false},
  {"id": 3, "name": "Meena", "age": 41, "tags": ["dev", "ml"],    "address": {"city": "Siliguri", "zip": "734001"}, "active": true},
  {"id": 4, "name": "Kabir", "age": 23, "tags": [],               "address": null,                              "active": true}
 ]}
EOF
cat > data.csv << 'EOF'
name,dept,salary
Asha,eng,5200
Ravi,ops,4100
Meena,eng,6100
Kabir,hr,3900
EOF
cat > tricky.csv << 'EOF'
name,note
Asha,"likes tea, and coffee"
Ravi,"said ""hello"""
EOF
cat > config.yml << 'EOF'
app:
  name: demo
  port: 8080
  debug: false
servers:
  - host: a.example.com
    role: web
  - host: b.example.com
    role: db
EOF

# --- PART 1: reading JSON ----------------------------------
echo "== Part 1: paths and basics =="
demo "jq '.company' users.json"
demo "jq -r '.company' users.json"
demo "jq '.users | length' users.json"
demo "jq '.users[0].name' users.json"
demo "jq -r '.users[].name' users.json"
demo "jq -c '.users[0]' users.json"
demo "jq '.users[0] | keys' users.json | tr -d ' \n'; echo"
demo "jq '.users[3].address.city' users.json"
demo "jq -r '.users[3].address.city // \"unknown\"' users.json"
demo "jq '.users[1:3] | map(.name)' users.json | tr -d ' \n'; echo"

# --- PART 2: filtering and summarising ---------------------
echo ""
echo "== Part 2: select, map, sort, group =="
demo "jq -r '.users[] | select(.age > 30) | .name' users.json"
demo "jq '[.users[] | select(.active)] | length' users.json"
demo "jq '.users | map(.age) | add / length' users.json"
demo "jq -r '.users | max_by(.age) | .name' users.json"
demo "jq -c '.users | sort_by(.age) | map(.name)' users.json"
demo "jq -c '.users | group_by(.address.city) | map({city: .[0].address.city, count: length})' users.json"
demo "jq -c '[.users[].tags[]] | unique' users.json"
demo "jq '.users | any(.age > 40)' users.json"
demo "jq -c '.users | map(select(.tags | index(\"dev\"))) | map(.name)' users.json"

# --- PART 3: transforming ----------------------------------
echo ""
echo "== Part 3: building new JSON =="
demo "jq -c '.users[] | {name, city: (.address.city // null)}' users.json"
demo "jq -r '.users[] | \"\\(.name) is \\(.age)\"' users.json"
demo "jq -c '.users[0] | del(.address, .tags)' users.json"
demo "jq -c '.users |= map(.age += 1) | [.users[].age]' users.json"
demo "jq -c '.users[0] | to_entries | map(.key)' users.json"
demo "jq -c '.users[0].address | with_entries(.value |= ascii_upcase)' users.json"
demo "jq -c '{total: (.users | length), names: [.users[].name]}' users.json"
demo "jq -c 'reduce .users[] as \$u (0; . + \$u.age)' users.json"

# --- PART 4: arguments (never glue JSON from strings) ------
echo ""
echo "== Part 4: --arg, --argjson =="
name="Asha O'Brien \"The Great\""
echo "-- building JSON safely with --arg --"
jq -n -c --arg name "$name" --argjson age 30 '{name: $name, age: $age}' | sed 's/^/   /'
echo "-- the broken way (string glue) --"
broken="{\"name\": \"$name\"}"
if echo "$broken" | jq . > /dev/null 2>&1; then echo "   valid (lucky)"; else echo "   INVALID JSON: quotes in the data broke it"; fi
min_age=30
demo "jq -c --argjson min $min_age '[.users[] | select(.age >= \$min) | .name]' users.json"
want="Ravi"
demo "jq -c --arg n $want '.users[] | select(.name == \$n) | .id' users.json"

# --- PART 5: output formats --------------------------------
echo ""
echo "== Part 5: @csv @tsv @sh @uri @base64 =="
demo "jq -r '.users[] | [.id, .name, .age] | @csv' users.json"
demo "jq -r '([\"id\", \"name\"], (.users[] | [.id, .name])) | @tsv' users.json | head -3 | sed 's/\t/<TAB>/'"
demo "jq -r '.users[0] | [.name, .tags[0]] | @sh' users.json"
demo "echo '\"a b&c\"' | jq -r '@uri'"
demo "echo '\"hello\"' | jq -r '@base64'"
demo "echo '\"aGVsbG8=\"' | jq -r '@base64d'"

# --- PART 6: JSON into Bash --------------------------------
echo ""
echo "== Part 6: reading JSON in Bash safely =="
mapfile -t names < <(jq -r '.users[].name' users.json)
echo "   mapfile got ${#names[@]} names: ${names[*]}"
while IFS=$'\t' read -r id uname city; do
    printf '   id=%s name=%s city=%s\n' "$id" "$uname" "$city"
done < <(jq -r '.users[] | [.id, .name, (.address.city // "-")] | @tsv' users.json)
if jq -e '.users | any(.name == "Kabir")' users.json > /dev/null; then
    echo "   jq -e: Kabir exists (exit status 0)"
fi
if ! jq -e '.users | any(.name == "Zed")' users.json > /dev/null; then
    echo "   jq -e: Zed missing (exit status 1)"
fi
count=$(jq '.users | length' users.json)
echo "   captured a number: count=$count, count*2=$(( count * 2 ))"

# --- PART 7: CSV -------------------------------------------
echo ""
echo "== Part 7: CSV =="
demo "awk -F, 'NR > 1 { s += \$3 } END { print s }' data.csv"
demo "awk -F, 'NR > 1 { t[\$2] += \$3 } END { for (d in t) print d, t[d] }' data.csv | sort"
demo "(head -1 data.csv; tail -n +2 data.csv | sort -t, -k3,3nr) | head -3"
if command -v column > /dev/null 2>&1; then
    demo "column -s, -t data.csv"
else
    demo "awk -F, '{ printf \"%-8s %-5s %s\\n\", \$1, \$2, \$3 }' data.csv"
fi
demo "jq -R -n -c '[inputs | split(\",\")] | .[0] as \$h | .[1:] | map([\$h, .] | transpose | map({(.[0]): .[1]}) | add) | .[0:2]' data.csv"
echo "-- simple CSV tools break on quoted commas --"
demo "awk -F, 'NR > 1 { print NF \" fields: \" \$2 }' tricky.csv"
if command -v python3 > /dev/null 2>&1; then
    demo "python3 -c 'import csv; [print(len(r), \"fields:\", r[\"note\"]) for r in csv.DictReader(open(\"tricky.csv\"))]'"
fi

# --- PART 8: JSON Lines ------------------------------------
echo ""
echo "== Part 8: JSON Lines (one object per line) =="
jq -c '.users[]' users.json > users.jsonl
echo "   users.jsonl has $(wc -l < users.jsonl) lines"
demo "jq -c 'select(.age > 30) | .name' users.jsonl"
demo "jq -s 'map(.age) | add' users.jsonl"
demo "jq -n '[inputs.age] | add' users.jsonl"
demo "grep -c '\"active\":true' users.jsonl"

# --- PART 9: YAML ------------------------------------------
echo ""
echo "== Part 9: YAML =="
if command -v yq > /dev/null 2>&1 && yq --version 2>&1 | grep -qi mikefarah; then
    demo "yq '.app.port' config.yml"
    demo "yq -o=json '.servers' config.yml | jq -c 'map(.host)'"
    demo "yq '.servers[].host' config.yml"
elif python3 -c 'import yaml' 2> /dev/null; then
    echo "   (yq not installed: using Python + PyYAML to convert YAML to JSON for jq)"
    yaml2json() { python3 -c 'import sys, json, yaml; print(json.dumps(yaml.safe_load(sys.stdin)))'; }
    demo "python3 -c 'import sys, json, yaml; print(json.dumps(yaml.safe_load(sys.stdin)))' < config.yml | jq '.app.port'"
    demo "python3 -c 'import sys, json, yaml; print(json.dumps(yaml.safe_load(sys.stdin)))' < config.yml | jq -r '.servers[].host'"
    demo "python3 -c 'import yaml; print(yaml.safe_load(\"answer: no\"))'"
else
    echo "   (neither yq nor PyYAML found; skipping the YAML demos)"
fi

# --- PART 10: more jq tricks -------------------------------
echo ""
echo "== Part 10: more jq =="
demo "jq -c '[paths(type == \"number\")] | length' users.json"
demo "jq -c '[.. | numbers] | add' users.json"
demo "jq -c '[limit(2; .users[].name)]' users.json"
demo "jq -c '.users[] | select(.address != null) | .address.zip' users.json | sort -u"
demo "jq -c '.users | map({(.name): .age}) | add' users.json"
demo "jq -r '.users[] | select(.name | test(\"^[AM]\")) | .name' users.json"
demo "jq -c 'walk(if type == \"string\" then ascii_downcase else . end) | .company' users.json"
demo "jq -c '.users | map(try (.address.city | ascii_downcase) catch \"?\")' users.json"
demo "jq -S -c '.users[0] | {name, id}' users.json"

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo ""
echo "Cleaned up. Demo folder removed. Run me again anytime!"
