# Lesson 48 — Bash + Python Together

**Level 11 · AI-Era Mastery · Time: ~90 minutes**

---

## 🎯 What you will learn

- Four ways to run Python from Bash: `-c`, a **here-doc**, a **script file**, and `-m module`
- The contract between two programs: **stdout = data, stderr = messages, exit status = success/failure**
- **Injection-safe argument passing** (`sys.argv`, environment, stdin): never paste a Bash variable into Python source
- Moving **data** across: TSV, NUL-separated lists, **JSON** (reading with a `json_get` helper, building with `json.dumps`)
- **One** Python process, not one per line (link to Lesson 47)
- Writing Python filters that behave in **pipelines** (`SIGPIPE`, buffering, encoding)
- **`venv` automation:** create, install when `requirements.txt` changes, call the venv's Python directly
- Python calling commands safely with **`subprocess`**
- The **launcher pattern** (a thin Bash script that `exec`s a Python program) and a **decision guide**: when Bash, when Python

> You already know Python. This lesson is the missing handshake. Bash is the best **glue** (start programs, move files, set up the environment). Python is the best **logic** (data structures, JSON, dates, tests). The best tools use **both**, each for what it is good at.

---

## 1. Four ways to run Python from Bash

```bash
python3 -c 'print(2 ** 10)'                     # 1. a one-liner

python3 script.py arg1 "arg two"                # 2. a script file; the arguments are sys.argv[1:]

python3 - a b << 'PY'                           # 3. a here-doc. "-" means "read the program from stdin"
import sys
print("got", sys.argv[1:])                      #    (a b are the arguments)
PY

python3 -m json.tool < data.json                # 4. a module that has a command-line mode (-m)
```

Handy `python3 -m` tools that are already installed with Python:

| Command | What it does |
|---------|--------------|
| `python3 -m json.tool < f.json` | pretty-print JSON; **exit status is non-zero when the JSON is invalid** (a JSON validator for free) |
| `python3 -m http.server 8000 --bind 127.0.0.1` | share the current folder on your own machine only |
| `python3 -m venv .venv` | create a virtual environment |
| `python3 -m pip install -r requirements.txt` | install packages into the Python you are running |
| `python3 -m zipfile -l a.zip` | list a ZIP file |
| `python3 -m timeit 'sum(range(100))'` | micro-benchmark |
| `python3 -m unittest` / `pytest` | run tests |

### The contract between two programs

Bash tools and Python tools talk through **three channels**. Follow the same rules in both directions and everything composes:

| Channel | Rule |
|---------|------|
| **stdout** | only **data** (what another program will read) |
| **stderr** | messages, logs, progress, errors (for humans) |
| **exit status** | `0` success, non-zero failure. Python: an uncaught exception gives `1`; `sys.exit(n)` gives `n`; `argparse` usage errors give `2` |

```bash
result=$(python3 -c 'print(6 * 7)')              # capture stdout
python3 -c 'import sys; sys.exit(3)'; echo $?    # 3 : the status comes back in $?
python3 job.py > out.txt 2> err.txt              # split data and messages
set -euo pipefail                                # a failing python3 stops your script, like any command
```

Two practical details: when its output is a **pipe or file**, Python **buffers** stdout, so nothing appears until the buffer fills. Use `python3 -u`, `PYTHONUNBUFFERED=1`, or `print(..., flush=True)` for live logs. And set `PYTHONUTF8=1` (or `PYTHONIOENCODING=utf-8`) so text is always UTF-8, whatever the terminal says.

---

## 2. Never paste Bash variables into Python source

This is the **same injection problem as `eval` in Lesson 46**, with Python code instead of shell code:

```bash
name="x'); __import__('os').system('rm -rf ~'); ('"      # (harmless in the demo: it only creates a marker file)
python3 -c "print('Hello, $name')"                       # ❌ the double quotes let Bash paste the text INTO the program
```

Python receives `print('Hello, x'); __import__('os').system(...); ('')`: the value became **code**. The fix is always the same: **keep the Python source in single quotes (or a quoted here-doc) and send the values through a data channel.**

```bash
python3 -c 'import sys; print("Hello,", sys.argv[1])' "$name"          # ✅ argument
NAME="$name" python3 -c 'import os; print("Hello,", os.environ["NAME"])' # ✅ environment variable
printf '%s' "$name" | python3 -c 'import sys; print("Hello,", sys.stdin.read())'   # ✅ stdin
python3 - "$name" << 'PY'                                               # ✅ quoted here-doc ('PY') + argument
import sys
print("Hello,", sys.argv[1])
PY
```

Choose by size and sensitivity: **argv** for short values (but visible in `ps`), **environment** for medium values, **stdin** for big or secret values (Lesson 46). The quotes around `'PY'` in `<< 'PY'` matter: without them Bash would expand `$variables` and backticks inside the here-doc before Python sees it.

---

## 3. Moving data between them

### From Python into Bash

Print **simple text** and let Bash read it. Choose a format that survives odd characters:

```bash
# TSV (tab-separated) into an associative array
declare -A age
while IFS=$'\t' read -r key value; do age[$key]=$value; done < <(python3 -c '
for k, v in {"ann": 31, "bob": 27}.items():
    print(k, v, sep="\t")
')

# NUL-separated list (safe even for names with spaces or newlines)
mapfile -d '' -t files < <(python3 -c 'import sys; sys.stdout.write("a b\0c\nd\0")')
```

Use `< <(command)` (process substitution) so the loop runs in the **current shell** and the array survives (Lesson 47). Do **not** use `eval "$(python3 ...)"` to import variables: it executes whatever Python prints.

### JSON

JSON is the best common language between programs. Bash cannot parse it with `grep`, `sed` or `cut` (nested data, escaped quotes, line breaks inside strings). Use a real parser. `jq` is the classic (Lesson 34); Python is always available, so wrap it once:

```bash
json_get() {          # json_get a.b.0 < file.json   ->  strings raw, everything else as JSON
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
json_get db.host < config.json        # localhost
json_get ports.1 < config.json        # 8081
```

The helper reuses what you learned: the Python source is in single quotes, the path goes through `$1` → `sys.argv[1]`, messages go to stderr, and a missing key returns status 1. (You will reuse `json_get` in Lessons 49 and 50 when you talk to an AI API without `jq`.)

### From Bash into JSON

```bash
printf '{"msg": "%s"}\n' "$msg"      # ❌ breaks (invalid JSON) when $msg contains a quote, a backslash or a newline

json_obj() {                         # json_obj key=value ... -> JSON object, valid for ANY text
    python3 -c '
import sys, json
print(json.dumps(dict(a.partition("=")[::2] for a in sys.argv[1:])))
' "$@"
}
json_obj msg='He said "hi"' user=deb  # {"msg": "He said \"hi\"", "user": "deb"}
jq -n --arg msg "$msg" '{msg: $msg}'  # the jq way, also safe
```

**Never build JSON with `printf`/`echo`/string concatenation.** Let a JSON library do the escaping, and validate with `python3 -m json.tool`.

Other formats: **CSV** with quoted commas → Python's `csv` module (not `cut -d,`). **Dates and time zones** → `datetime`/`zoneinfo`. **Decimals** → `python3 -c 'print(round(10 / 3, 2))'`. **Hashes and secrets** → `hashlib`, `secrets.token_hex(16)`. **URLs** → `urllib.parse`. Those are the moments Python earns its place in a Bash script.

---

## 4. One Python process, not one per line

Starting Python costs about **15 ms** (a Bash fork costs about 1 ms; Lesson 47). So:

```bash
while read -r n; do python3 -c 'import sys; print(int(sys.argv[1]) ** 2)' "$n"; done < nums.txt   # ❌ 60 lines ≈ 0.9 s
python3 -c 'import sys
for line in sys.stdin: print(int(line) ** 2)' < nums.txt                                          # ✅ 60 lines ≈ 0.013 s
```

Give Python the **whole stream** once, let it loop (Python's loop is fast), and read the result back. The same rule applies to `jq`, `awk`, `sed`: one process for all data.

---

## 5. Python as a good pipeline citizen

A filter that runs in a pipeline should read stdin, write stdout, and **stop quietly when the reader stops**:

```python
#!/usr/bin/env python3
import signal, sys

signal.signal(signal.SIGPIPE, signal.SIG_DFL)   # without this line, `| head -n 2` prints a BrokenPipeError traceback
for line in sys.stdin:
    sys.stdout.write(line.upper())
```

```bash
seq 1 200000 | python3 upper.py | head -n 2       # clean: Python dies silently (status 141) when head closes the pipe
```

More citizen rules: accept `-` or no file name as "read stdin"; print **one record per line** (or NUL-separated with a `-0` option); put errors on stderr; return a meaningful exit code; use `argparse` so `--help` works; flush when the reader needs live output.

---

## 6. `venv` automation

Installing packages into the **system** Python is a bad idea (modern Linux even refuses with `externally-managed-environment`). A **virtual environment** is a private folder with its own Python and packages: `python3 -m venv .venv`.

**People activate** (`source .venv/bin/activate`, which changes `PATH` and the prompt). **Scripts should not.** Call the interpreter by path: `.venv/bin/python` (on Windows Git Bash: `.venv/Scripts/python`). It is exact, needs no cleanup, and works from cron and CI.

A reusable function that creates the venv once and installs again **only when `requirements.txt` changed** (a hash "stamp" file remembers the last installed state):

```bash
ensure_venv() {     # ensure_venv DIR REQFILE
    local dir=$1 req=$2 stamp want have=""
    if [[ ! -x $dir/bin/python ]]; then
        python3 -m venv "$dir" || return 1
    fi
    stamp=$dir/.requirements.sha256
    want=$(sha256sum "$req" | cut -d' ' -f1)
    [[ -f $stamp ]] && have=$(<"$stamp")
    if [[ $want != "$have" ]]; then
        "$dir/bin/python" -m pip install --disable-pip-version-check -q -r "$req" || return 1
        printf '%s\n' "$want" > "$stamp"
    fi
}
ensure_venv .venv requirements.txt
.venv/bin/python app.py "$@"
```

Good habits: pin versions in `requirements.txt` (`requests==2.32.3`), use `python3 -m pip` (not a stray `pip` that belongs to another Python), set `PIP_REQUIRE_VIRTUALENV=1` so a careless `pip install` outside a venv is refused, and consider `pipx` for command-line tools or `uv` (a very fast installer, `uv venv` and `uv pip install`) when you want speed. On Debian/Ubuntu you may need `sudo apt install python3-venv`.

---

## 7. Python calling commands (`subprocess`)

The mirror image of Section 2 is Python running shell commands. The same rule: **a list of arguments, no shell**.

```python
import subprocess, shlex

subprocess.run(["ls", "--", folder], check=True)                       # ✅ list form: no shell, no injection
subprocess.run(f"ls {folder}", shell=True)                              # ❌ shell=True with data = injection
subprocess.run("ls " + shlex.quote(folder), shell=True)                 # ✅ if a shell string is unavoidable: quote the data

r = subprocess.run(["git", "status", "--short"], capture_output=True, text=True, timeout=10)
print(r.returncode, r.stdout, r.stderr)                                 # status, data, messages
subprocess.run(cmd, check=True)                                         # raises CalledProcessError on failure  (≈ set -e)
```

`shlex.quote` ↔ `printf '%q'` (Lesson 46), `shlex.split` ↔ splitting a command string the way a shell would, `timeout=` ↔ `timeout` command, `check=True` ↔ `set -e`, `capture_output=True, text=True` ↔ `$(cmd)`.

---

## 8. The launcher pattern

A very common professional layout: the **user** runs a small Bash script, which checks the environment and then **replaces itself** with the Python program.

```bash
#!/usr/bin/env bash
# tool.sh
set -euo pipefail
case ${BASH_SOURCE[0]} in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
DIR=$(cd -- "$here" && pwd -P)
PY=$(command -v python3 || true)
[[ -n $PY ]] || { echo "tool: python3 is required" >&2; exit 127; }
"$PY" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' || { echo "tool: Python 3.8+ required" >&2; exit 126; }
export PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1
exec "$PY" "$DIR/core.py" "$@"        # exec: the Bash process becomes Python (same PID)
```

`exec` means no extra process is left behind, and exit statuses and signals (Ctrl-C, `kill`) reach Python directly. The Bash part handles **where things are** (script directory, venv, `.env`, `PATH`); the Python part handles **what to do**. A typical project:

```
mytool/
├── bin/mytool          ← Bash launcher (the only thing users run)
├── lib/core.py         ← Python logic (argparse, JSON, tests with pytest)
├── tests/              ← pytest for the logic, bats for the CLI (Lesson 45)
└── requirements.txt
```

Agree on the **contract**: arguments in, JSON or lines out, messages on stderr, exit codes `0` ok / `1` failure / `2` usage error.

---

## 9. When Bash, when Python?

| Stay in Bash when... | Move to Python when... |
|----------------------|------------------------|
| the job is **running and chaining programs** | you need **nested data structures** (dicts of lists) |
| files, folders, permissions, environment | JSON/YAML/CSV with quoting, **dates, decimals**, Unicode |
| 10–100 lines of glue | more than about **100–150 lines of logic** |
| cron / systemd / CI entry points | **unit tests, packages, type hints** |
| quick pipelines (`grep \| sort \| uniq -c`) | HTTP APIs with retries, sockets, concurrency |
| it must start in 2 ms | it must run the same on Windows, macOS, Linux |

Signs you have outgrown Bash: you reach for **arrays of arrays**, you **parse JSON with `sed`**, you add a **fourth nested `if`**, you need to **unit-test** a function, or you spend more time on quoting than on the task. The professional path: write version 1 in Bash (fast), and when the *logic* (not the speed) gets complicated, move **that part** to Python and keep Bash as the launcher.

> 🐍 **Python bridge:** this whole lesson is one. A phrasebook:

| Bash | Python |
|------|--------|
| `$1`, `"$@"`, `$#` | `sys.argv[1]`, `sys.argv[1:]`, `len(sys.argv) - 1` |
| `$?` | `result.returncode` |
| `$(cmd)` | `subprocess.run(..., capture_output=True, text=True).stdout` |
| `cmd1 \| cmd2` | `subprocess.Popen(..., stdout=PIPE)` chained, or do it in Python |
| `2>&1` | `stderr=subprocess.STDOUT` |
| `export X=1` · `${X:-default}` | `os.environ["X"] = "1"` · `os.environ.get("X", "default")` |
| `set -e` | `check=True` or `try/except` |
| `trap 'cleanup' EXIT` | `try: ... finally:` or `atexit` |
| `read -r line` · `mapfile -t a < f` | `input()` · `open(f).read().splitlines()` |
| `printf '%q'` | `shlex.quote()` |
| `[[ -f $f ]]` | `Path(f).is_file()` |
| `declare -A h; h[k]=v` | `h = {}; h["k"] = "v"` |

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `python3 -c "print('$var')"` | code injection | single-quote the source; pass `"$var"` as an argument, env var, or stdin |
| a here-doc without quotes (`<< PY`) | Bash expands `$x`, backticks, `\` inside your Python | `<< 'PY'` |
| `python3` per line in a loop | 15 ms per line | one process reading stdin |
| `printf '{"k":"%s"}'` for JSON | invalid JSON on quotes/newlines | `json.dumps`, `jq --arg` |
| `grep`/`sed` to read JSON | breaks on nesting and escapes | `jq` or `json.load` |
| `eval "$(python3 ...)"` | runs whatever Python prints | print TSV/NUL/JSON and parse it |
| python output appears late in a log | block buffering on pipes | `python3 -u`, `PYTHONUNBUFFERED=1`, `flush=True` |
| `BrokenPipeError` traceback with `\| head` | Python ignores SIGPIPE | `signal.signal(signal.SIGPIPE, signal.SIG_DFL)` |
| `pip install` into the system Python | `externally-managed-environment`, or a broken OS | venv, `pipx`, `PIP_REQUIRE_VIRTUALENV=1` |
| `source .venv/bin/activate` in a cron job | PATH/prompt side effects, easy to forget | `.venv/bin/python script.py` |
| `shell=True` with a variable (in Python) | command injection | list of arguments, or `shlex.quote` |
| different Python in cron than in your shell | missing packages | absolute path to the venv's Python |
| `python` vs `python3` | `python` may be missing or Python 2 | `python3` |
| `pip` and `python` from different installs | packages "disappear" | `python3 -m pip` / `.venv/bin/python -m pip` |

---

## ✅ Summary

- Run Python with **`-c`, a quoted here-doc (`python3 - args << 'PY'`), a script file, or `-m module`**; **stdout = data, stderr = messages, exit status = result**
- **Never paste a Bash variable into Python source:** use **`sys.argv`, `os.environ`, or stdin**; single-quote the source
- Move data as **TSV / NUL lists / JSON**; read JSON with `json_get` (or `jq`); build JSON with **`json.dumps`** (never `printf`); validate with `python3 -m json.tool`
- **One** Python process for all lines; make Python filters pipeline-friendly (`SIGPIPE`, buffering, UTF-8)
- Automate **`venv`**: create once, reinstall on a changed `requirements.txt`, call **`.venv/bin/python`** directly
- From Python, run commands with **a list of arguments** (no `shell=True` with data)
- The **launcher pattern**: thin Bash script, `exec` into a Python core; agree on arguments, stdout, stderr, and exit codes
- Bash for **glue**, Python for **logic**: switch when the logic (not the speed) gets complicated

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**. Next lesson: **Bash + AI** (calling the Claude API from the shell, headless Claude Code, and an offline mock mode).
