# Lesson 48 — Resources

## 📋 Cheat Sheet

**Run Python from Bash**

```bash
python3 -c 'print(1 + 1)'                  # one-liner (single quotes!)
python3 script.py "arg one" arg2           # script file: sys.argv[1:]
python3 - a b << 'PY'                      # here-doc script (quoted PY), a b = arguments
import sys; print(sys.argv[1:])
PY
python3 -m json.tool < f.json              # a module (-m); status 1 on invalid JSON
x=$(python3 -c '...')                      # capture stdout      $?  = exit status
```

**Pass data IN (never paste into the source)**

| Channel | Bash | Python |
|---------|------|--------|
| argument | `python3 -c '...' "$v"` | `sys.argv[1]` |
| environment | `V="$v" python3 -c '...'` | `os.environ["V"]` |
| stdin | `printf '%s' "$v" \| python3 -c '...'` | `sys.stdin.read()` |
| a list | `python3 -c '...' "${arr[@]}"` | `sys.argv[1:]` |

**Get data OUT**

| Format | Python prints | Bash reads |
|--------|---------------|------------|
| one value | `print(x)` | `x=$(python3 ...)` |
| key/value | `print(k, v, sep="\t")` | `while IFS=$'\t' read -r k v; do ...; done < <(python3 ...)` |
| list with odd names | `sys.stdout.write("\0".join(items) + "\0")` | `mapfile -d '' -t arr < <(python3 ...)` |
| structured | `print(json.dumps(obj))` | `json_get a.b.0 < file.json` · `jq -r .a.b[0]` |

**Build JSON safely:** `json.dumps(...)` · `jq -n --arg k "$v" '{k: $k}'` · never `printf '{"k":"%s"}'`. Validate: `python3 -m json.tool`.

**Python as a pipeline filter:** read `sys.stdin` · write `sys.stdout` · errors to `sys.stderr` · `signal.signal(signal.SIGPIPE, signal.SIG_DFL)` · `python3 -u` / `flush=True` for live output · `PYTHONUTF8=1`

**venv**

```bash
python3 -m venv .venv                      # create (Windows Git Bash: .venv/Scripts/python)
.venv/bin/python -m pip install -r requirements.txt     # no "activate" in scripts
.venv/bin/python app.py
PIP_REQUIRE_VIRTUALENV=1                   # pip refuses to touch the system Python
```

**Python → commands:** `subprocess.run(["cmd", "--", arg], check=True, capture_output=True, text=True, timeout=10)` · avoid `shell=True` · `shlex.quote(x)` ↔ `printf '%q'`

**Launcher:** `exec "$PY" "$DIR/core.py" "$@"` · exit codes `0` ok · `1` error · `2` usage · `126` too old · `127` not found

**Exit codes:** Python exception → `1` · `sys.exit(n)` → `n` · argparse usage → `2` · killed by SIGPIPE → `141`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex48 && cd ~/bash-practice/ex48
```

**Level A: Easy**
1. Compute `sum(range(1, 101))` with `python3 -c` and keep the result in a Bash variable.
2. Pass the text `O'Brien "Big" Smith` to Python in three ways (argument, environment, stdin) and print its length each time.
3. Make Python write a message to **stderr only** and exit with status `5`; show the status in Bash and hide the message.
4. Use `python3 -m json.tool` to decide whether two JSON texts (one valid, one broken) are valid, printing `valid` or `invalid`.

**Level B: Medium**
5. Show the injection in `python3 -c "print('$x')"` with a marker file, then fix it two ways.
6. Fill an associative array `price` from Python's tab-separated output and print `key=value` lines sorted.
7. Write `json_get a.b.1.c < file.json` for nested objects and lists. Test a normal path, a list index, and a missing key (status 1).
8. Show that `printf '{"m": "%s"}'` makes invalid JSON for a text with a quote and a newline, and that a `json.dumps` helper makes valid JSON.
9. Compare 40 separate `python3` starts with one start that reads 40 lines from stdin. Time both.
10. Write `number.py` that prefixes each stdin line with its number and does **not** print a traceback when used with `head`.

**Level C: Challenge**
11. Write `ensure_venv DIR REQFILE` with a hash stamp. Show: first call creates and installs; second call skips; after editing the requirements it installs again.
12. Write `safe_ls.py` that runs `ls -d` on a folder called `a b; touch PWNED12` with the **list** form, then with `shell=True`, and reports whether the marker file was created.
13. Write a launcher `tool13.sh` that finds `python3`, exits `127` with a message when it is missing, and otherwise `exec`s `core13.py` with all arguments unchanged.
14. Two CSV files hold `"Smith, John",30` style rows (commas inside quotes). Sum the `score` column of all CSV files in a folder: show why `cut -d, -f2` is wrong and do it right with Python's `csv` module (Bash finds the files with `find -print0 | xargs -0`).
15. Pass a Bash array with a space and a **newline** in its elements to Python as separate arguments, and bring a list back into a Bash array with NUL separators.
16. (Think!) Why is `eval "$(python3 -c '...')"` dangerous even when your own Python code is fine?
17. (Think!) Why write `<< 'PY'` and not `<< PY`?
18. (Think!) Why call `.venv/bin/python` in a cron job instead of using `source .venv/bin/activate`?
19. (Think!) Pick a project of yours. Which two parts belong in Bash and which two in Python? Why?
20. 🐍 Write the exercise 14 summarizer entirely in Python with `pathlib` and `csv`. Compare it with the Bash + Python version.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# helpers used below
t() { T=${EPOCHREALTIME/[.,]/}; }
w() { echo "$1: $(( (${EPOCHREALTIME/[.,]/} - T) / 1000 )) ms"; }
export PYTHONDONTWRITEBYTECODE=1

# 1
total=$(python3 -c 'print(sum(range(1, 101)))'); echo "$total"          # 5050

# 2
name='O'"'"'Brien "Big" Smith'
python3 -c 'import sys; print(len(sys.argv[1]))' "$name"                    # 19
NAME="$name" python3 -c 'import os; print(len(os.environ["NAME"]))'          # 19
printf '%s' "$name" | python3 -c 'import sys; print(len(sys.stdin.read()))'  # 19

# 3
python3 -c 'import sys; print("only on stderr", file=sys.stderr); sys.exit(5)' 2> /dev/null
echo "status=$?"                                                             # 5

# 4
is_json() { python3 -m json.tool > /dev/null 2>&1; }
printf '{"a": [1, 2]}' | is_json && echo valid || echo invalid               # valid
printf '{"a": [1, 2' | is_json && echo valid || echo invalid                 # invalid

# 5
rm -f PWNED*
x="x'); __import__('pathlib').Path('PWNED5').touch(); ('"
python3 -c "print('$x')" > /dev/null 2>&1
[[ -e PWNED5 ]] && echo "UNSAFE: code ran"
rm -f PWNED*
python3 -c 'import sys; print(sys.argv[1])' "$x" > /dev/null
[[ -e PWNED5 ]] || echo "safe 1: argument"
X="$x" python3 -c 'import os; print(os.environ["X"])' > /dev/null
[[ -e PWNED5 ]] || echo "safe 2: environment"

# 6
declare -A price
while IFS=$'\t' read -r k v; do price[$k]=$v; done < <(python3 -c '
for k, v in {"tea": 3, "coffee": 5, "milk": 2}.items():
    print(k, v, sep="\t")
')
for k in "${!price[@]}"; do echo "$k=${price[$k]}"; done | sort

# 7
json_get() {
    python3 -c '
import sys, json
try:
    data = json.load(sys.stdin)
    for part in sys.argv[1].split("."):
        data = data[int(part)] if isinstance(data, list) else data[part]
except (KeyError, IndexError, ValueError, TypeError) as err:
    print(f"json_get: cannot find {sys.argv[1]!r} ({type(err).__name__})", file=sys.stderr)
    sys.exit(1)
print(data if isinstance(data, str) else json.dumps(data))
' "$1"
}
echo '{"a": {"b": [10, {"c": "deep"}]}}' > n.json
json_get a.b.1.c < n.json                                                    # deep
json_get a.b.0 < n.json                                                      # 10
json_get a.x < n.json; echo "status=$?"                                      # message + status=1

# 8
msg=$'say "hi"\nbye'
printf '{"m": "%s"}\n' "$msg" | python3 -m json.tool > /dev/null 2>&1; echo "printf status=$?"     # 1
json_obj() {
    python3 -c '
import sys, json
print(json.dumps(dict(a.partition("=")[::2] for a in sys.argv[1:])))
' "$@"
}
json_obj m="$msg" | python3 -m json.tool > /dev/null 2>&1; echo "json_obj status=$?"                # 0
json_obj m="$msg"                                                                                   # {"m": "say \"hi\"\nbye"}

# 9
seq 1 40 > n40.txt
t; while read -r n; do python3 -c 'import sys; print(int(sys.argv[1]) + 1)' "$n"; done < n40.txt > /dev/null; w "40 starts"
t; python3 -c '
import sys
for line in sys.stdin:
    print(int(line) + 1)
' < n40.txt > /dev/null; w "1 start"

# 10
cat > number.py << 'PY'
import signal, sys
signal.signal(signal.SIGPIPE, signal.SIG_DFL)
for i, line in enumerate(sys.stdin, 1):
    sys.stdout.write(f"{i}: {line}")
PY
seq 1 200000 | python3 number.py 2> err.txt | head -n 3
echo "error bytes: $(wc -c < err.txt | tr -d ' ')"                           # 0

# 11
ensure_venv() {
    local dir=$1 req=$2 stamp want have=""
    if [[ ! -x $dir/bin/python ]]; then
        python3 -m venv "$dir" || return 1
        echo "created $dir"
    fi
    stamp=$dir/.requirements.sha256
    want=$(sha256sum "$req" | cut -d' ' -f1)
    [[ -f $stamp ]] && have=$(<"$stamp")
    if [[ $want != "$have" ]]; then
        "$dir/bin/python" -m pip install --disable-pip-version-check -q -r "$req" || return 1
        printf '%s\n' "$want" > "$stamp"
        echo "pip ran"
    else
        echo "pip skipped"
    fi
}
printf '# nothing to install\n' > requirements.txt
ensure_venv .venv requirements.txt          # created .venv + pip ran
ensure_venv .venv requirements.txt          # pip skipped
echo '# edited' >> requirements.txt
ensure_venv .venv requirements.txt          # pip ran

# 12
cat > safe_ls.py << 'PY'
import pathlib, subprocess

marker = pathlib.Path("PWNED12")
marker.unlink(missing_ok=True)
folder = "a b; touch PWNED12"
pathlib.Path(folder).mkdir(exist_ok=True)

subprocess.run(["ls", "-d", "--", folder], check=True)
print("list form : marker created =", marker.exists())

subprocess.run(f"ls -d {folder}", shell=True, stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
print("shell=True: marker created =", marker.exists())
PY
python3 safe_ls.py
rm -rf -- "a b; touch PWNED12" PWNED12

# 13
cat > core13.py << 'PY'
import sys
print("args:", sys.argv[1:])
PY
cat > tool13.sh << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
case ${BASH_SOURCE[0]} in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
DIR=$(cd -- "$here" && pwd -P)
PY=$(command -v python3 || true)
[[ -n $PY ]] || { echo "tool13: python3 is required" >&2; exit 127; }
exec "$PY" "$DIR/core13.py" "$@"
EOF
chmod +x tool13.sh
./tool13.sh one "two words"; echo "status=$?"                                  # args: ['one', 'two words']
env PATH=/nonexistent "$BASH" ./tool13.sh; echo "status=$?"                    # message + 127

# 14
mkdir -p data14
printf 'name,score\n"Smith, John",30\n"Lee, Ann",12\n' > data14/a.csv
printf 'name,score\nBob,8\n' > data14/b.csv
echo "naive cut -d, -f2 (wrong):"
find data14 -name '*.csv' -print0 | xargs -0 tail -q -n +2 | cut -d, -f2     # ' John"'  ' Ann"'  8
echo "with the csv module:"
find data14 -name '*.csv' -print0 | xargs -0 python3 -c '
import csv, sys
total = 0
for path in sys.argv[1:]:
    with open(path, newline="") as f:
        for row in csv.DictReader(f):
            total += int(row["score"])
print(total)
'                                                                              # 50

# 15
files=("a b" "c" $'d\ne')
python3 -c '
import sys
print(len(sys.argv) - 1, "arguments")
for a in sys.argv[1:]:
    print(repr(a))
' "${files[@]}"
mapfile -d '' -t back < <(python3 -c 'import sys; sys.stdout.write("\0".join(sys.argv[1:]) + "\0")' "${files[@]}")
echo "${#back[@]} elements back; [2] is ${back[2]@Q}"

# 16
# eval executes whatever text Python prints. If that text can contain data from outside (a file name, a
# web page, a JSON value), a value like  x$(rm -rf ~)  or  x; cmd  becomes shell CODE. Print TSV, NUL
# or JSON and parse it with read/mapfile/json_get: the data stays data.

# 17
# Without the quotes Bash expands $variables, $( ), backticks and backslashes inside the here-doc BEFORE
# Python sees the text, so your Python source is changed (or injected into) by the shell. With 'PY'
# the text reaches Python exactly as written.

# 18
# activate changes PATH and the prompt of the CURRENT shell: it is meant for a person at a keyboard, it
# needs a shell that supports it and cleanup afterwards. The path of the interpreter is exact and works
# in cron, systemd, CI and Docker without any state: /project/.venv/bin/python app.py

# 19
# Example: Bash for "find the files", "set up venv/PATH/.env", "call git and docker", "cron entry point".
# Python for "parse and validate JSON/CSV", "dates and decimals", "business rules with tests",
# "HTTP API calls with retries". The boundary: arguments in, lines or JSON out, exit status.

# 20
python3 - << 'EOF'
import csv, pathlib

total = 0
for path in pathlib.Path("data14").glob("*.csv"):
    with path.open(newline="") as f:
        total += sum(int(row["score"]) for row in csv.DictReader(f))
print(total)
EOF
# 9 lines, no find/xargs, works on Windows too. Pure Python is the better choice here because the task is
# ALL data logic; the hybrid is better when Bash already holds the surrounding workflow.
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `SyntaxError: EOL while scanning string literal` | an apostrophe or quote in a pasted variable | pass values as arguments, not inside the source |
| `NameError: name 'abc' is not defined` | `python3 -c "print($x)"` pasted text as code | `sys.argv[1]` |
| `python3: can't open file 'script.py'` | wrong folder | `cd` first, or use the path from `BASH_SOURCE` |
| `ModuleNotFoundError` in cron but not in your terminal | cron uses another Python/PATH | `/full/path/.venv/bin/python` |
| `error: externally-managed-environment` | system Python is protected (PEP 668) | `python3 -m venv .venv`, or `pipx` |
| `The virtual environment was not created successfully` | the `python3-venv` package is missing | `sudo apt install python3-venv` |
| `json.decoder.JSONDecodeError` | the input is not JSON (an error page, extra text) | check `curl -f`, print the raw text, validate first |
| `BrokenPipeError` traceback with `head` | SIGPIPE ignored by Python | `signal.signal(signal.SIGPIPE, signal.SIG_DFL)` |
| the loop's array is empty afterwards | the loop was the end of a pipe (subshell) | `done < <(python3 ...)` |
| accented letters turn into `?` | wrong output encoding | `PYTHONUTF8=1` |
| output arrives all at once at the end | block buffering when piped | `python3 -u`, `flush=True` |
| `True` instead of `true` in JSON | printed a Python object with `print(x)` | `json.dumps(x)` |

---

## 💡 Habits of pro coders

1. **Single-quote the Python source; send values through argv, env, or stdin.**
2. **One Python process for all the data**, never one per line.
3. **JSON in and out**, built and parsed by a library. Validate with `python3 -m json.tool`.
4. **stdout = data, stderr = messages, a real exit status.** Document the contract.
5. **Call `.venv/bin/python` directly** in scripts; pin requirements; install only when they change.
6. **`subprocess` with a list**, `check=True`, `timeout=`; never `shell=True` with data.
7. **A thin Bash launcher, a testable Python core** (`bats` for the CLI, `pytest` for the logic).
8. **Pick the language per job**, and move a piece to Python when its *logic* gets complicated.

## 📚 Extra resources

- **docs.python.org/3/using/cmdline.html** (all command-line options: `-c -m -u -I`, `PYTHONUTF8`)
- **docs.python.org/3/library/subprocess.html**, **/library/shlex.html**, **/library/json.html**, **/library/csv.html**, **/library/argparse.html**
- **docs.python.org/3/library/venv.html** and **packaging.python.org** (virtual environments, `pipx`)
- **docs.astral.sh/uv** (a fast Python package and environment manager)
- **jqlang.github.io/jq** (when you prefer `jq`)
- **mywiki.wooledge.org/BashFAQ** (how to pass data safely)

## 🧠 Self-check

1. Name three safe ways to hand a Bash variable to Python, and one unsafe way.
2. Why does Python print a traceback with `| head`, and how do you stop it?
3. How do you read key/value data from Python into an associative array without losing it in a subshell?
4. Why should you never build JSON with `printf`? What do you use?
5. Why is `python3` per line in a loop a bad idea? How slow is it compared with one process?
6. How does a script use a `venv` without activating it?
7. What does `exec` do in a launcher, and which exit codes do you use for "not found" and "usage error"?

## ➡️ Next: Lesson 49 — Bash + AI (calling the Claude API with `curl`, headless Claude Code, streaming, prompt files, offline mock mode)
