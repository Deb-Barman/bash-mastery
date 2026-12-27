#!/usr/bin/env bash
# ==========================================================
# Lesson 48 - Code.sh
# Topic : Bash + Python together: running Python from Bash
#         (-c, here-doc, scripts, exit codes, stdout vs stderr),
#         injection-safe argument passing (argv / env / stdin),
#         data between them (TSV, NUL lists, JSON, a json_get
#         helper), one Python process instead of one per line,
#         Python as a good pipeline citizen (SIGPIPE), venv
#         automation, Python calling Bash safely (subprocess),
#         a Bash launcher for a Python tool, and a decision guide
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson48-demo and
#         removes it at the end. Everything runs offline.
#         Every "attack" uses a harmless payload that only
#         creates an empty marker file named PWNED... in the
#         demo folder.
# Needs : Bash 5+, python3 (3.8+). Optional: jq (compared only)
#         Takes about 10 seconds (creating a virtualenv is slow).
# ==========================================================
# shellcheck disable=SC2016,SC2086,SC2034,SC2155,SC2294

DEMO="$HOME/bash-practice/lesson48-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

export LC_ALL=C PYTHONDONTWRITEBYTECODE=1
check() { printf '   %-52s -> %s\n' "$1" "$2"; }
pwned() { local f; for f in PWNED*; do [[ -e $f ]] && { echo "CODE RAN ($f)"; return; }; done; echo "nothing executed"; }
reset_marks() { rm -f PWNED*; }
t0() { T0=${EPOCHREALTIME/[.,]/}; }
ms_since() { MS=$(( (${EPOCHREALTIME/[.,]/} - T0) / 1000 )); }

if ! command -v python3 > /dev/null 2>&1; then
    echo "python3 was not found, so this lesson's demo is skipped."
    echo "Install it (Linux: sudo apt install python3 | macOS: brew install python) and run me again."
    cd "$HOME" && rm -r "$DEMO"
    exit 0
fi
if ! python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)'; then
    echo "Python is older than 3.8, so this lesson's demo is skipped."
    cd "$HOME" && rm -r "$DEMO"
    exit 0
fi
echo "Using $(python3 --version) at $(command -v python3)"
echo ""

# --- PART 1: three ways to run Python from Bash ------------
echo "== Part 1: running Python from Bash =="
check 'python3 -c (a one-liner)' "$(python3 -c 'print(2 ** 10)')"

cat > hello.py << 'PY'
import sys
print(f"hello.py got {len(sys.argv) - 1} arguments: {sys.argv[1:]}")
PY
check 'python3 hello.py Deb "two words" (a script file)' "$(python3 hello.py Deb 'two words')"

check 'python3 - a b << PY (here-doc is the script)' "$(python3 - a b << 'PY'
import sys
print("here-doc script got", sys.argv[1:])
PY
)"

python3 -c 'import sys; sys.exit(3)'
check 'exit code travels back: sys.exit(3) -> $?' "$?"

python3 -c 'import sys; print("DATA"); print("a log line", file=sys.stderr)' > out.txt 2> err.txt
check 'stdout goes to out.txt' "$(cat out.txt)"
check 'stderr goes to err.txt' "$(cat err.txt)"
python3 -c 'import nothing_here_xyz' > /dev/null 2>&1
check 'an uncaught Python exception -> status' "$?"
echo "   rule: DATA on stdout, messages on stderr, a status code for success/failure (same as any Bash tool)"
echo ""

# --- PART 2: never paste Bash variables into Python source --
echo "== Part 2: injection (data must stay data) =="
name="x'); __import__('pathlib').Path('PWNED1').touch(); ('"
reset_marks
python3 -c "print('Hello, $name')" > /dev/null 2>&1
check 'UNSAFE: python3 -c "print('"'"'Hello, $name'"'"')"' "$(pwned)"

reset_marks
python3 -c 'import sys; print("Hello,", sys.argv[1])' "$name" > /dev/null
check 'safe: pass it as an ARGUMENT (sys.argv)' "$(pwned)"
reset_marks
NAME="$name" python3 -c 'import os; print("Hello,", os.environ["NAME"])' > /dev/null
check 'safe: pass it in the ENVIRONMENT (os.environ)' "$(pwned)"
reset_marks
printf '%s' "$name" | python3 -c 'import sys; print("Hello,", sys.stdin.read())' > /dev/null
check 'safe: pass it on STDIN' "$(pwned)"
reset_marks
python3 - "$name" > /dev/null << 'PY'
import sys
print("Hello,", sys.argv[1])
PY
check 'safe: quoted here-doc (<< '"'PY'"') + argument' "$(pwned)"
echo "   rule: single-quote the Python source, send values through argv, env or stdin. Same as eval in Lesson 46"
echo ""

# --- PART 3: from Python into Bash -------------------------
echo "== Part 3: getting data out of Python =="
declare -A age
while IFS=$'\t' read -r k v; do
    age[$k]=$v
done < <(python3 -c '
for k, v in {"ann": 31, "bob": 27, "cy": 45}.items():
    print(k, v, sep="\t")
')
check 'TSV lines -> associative array (3 keys, bob=27)' "${#age[@]} keys, bob=${age[bob]}"

mapfile -d '' -t files < <(python3 -c 'import sys; sys.stdout.write("a b\0c\nd\0e")')
check 'NUL list -> array (space/newline in names)' "${#files[@]} elements; [1] has a newline: $([[ ${files[1]} == *$'\n'* ]] && echo yes || echo no)"

cat > config.json << 'JSON'
{"name": "demo", "version": "1.2.3", "ports": [8080, 8081], "db": {"host": "localhost", "port": 5432}, "debug": true}
JSON

json_get() {   # json_get a.b.0 < file.json : prints strings raw, everything else as JSON. Status 1 if missing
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
check 'json_get name' "$(json_get name < config.json)"
check 'json_get db.host' "$(json_get db.host < config.json)"
check 'json_get ports.1' "$(json_get ports.1 < config.json)"
check 'json_get ports (a list stays JSON)' "$(json_get ports < config.json)"
check 'json_get debug (true stays JSON: true)' "$(json_get debug < config.json)"
msg=$(json_get db.nothing < config.json 2>&1); st=$?
check 'json_get db.nothing -> status and message' "$st: $msg"
if command -v jq > /dev/null 2>&1; then
    check 'jq -r .db.host (same answer, if jq is installed)' "$(jq -r .db.host config.json)"
else
    check 'jq not installed' "json_get above works without it"
fi
echo ""

# --- PART 4: from Bash into JSON ---------------------------
echo "== Part 4: building JSON safely =="
msg=$'He said "hi"\nand left\\'
bad_json() { printf '{"msg": "%s"}\n' "$1"; }
bad_json "$msg" | python3 -m json.tool > /dev/null 2>&1
check 'printf-built JSON (quotes, newline): status' "$?   <- non-zero = INVALID"

json_obj() {   # json_obj key=value ... : a JSON object (string values) that is valid for ANY text
    python3 -c '
import sys, json
obj = {}
for arg in sys.argv[1:]:
    key, _, value = arg.partition("=")
    obj[key] = value
print(json.dumps(obj))
' "$@"
}
json_obj msg="$msg" user=deb | python3 -m json.tool > /dev/null 2>&1
check 'json_obj (json.dumps): status' "$?   <- 0 = valid"
check 'what json_obj printed' "$(json_obj msg="$msg" user=deb)"
back=$(json_obj msg="$msg" | json_get msg)
check 'round trip gives the original text back' "$([[ $back == "$msg" ]] && echo yes || echo NO)"
echo "   rule: never build JSON with printf/echo; let a JSON library (json.dumps, or jq --arg) do the escaping"
echo ""

# --- PART 5: one Python process, not one per line ----------
echo "== Part 5: the fork-per-line trap again (Lesson 47) =="
t0; python3 -c pass; ms_since
check 'python3 -c pass (start-up cost of one Python)' "$MS ms"
seq 1 60 > nums.txt
t0
while read -r n; do python3 -c 'import sys; print(int(sys.argv[1]) ** 2)' "$n"; done < nums.txt > sq_slow.txt
ms_since; m1=$MS
t0
python3 -c '
import sys
for line in sys.stdin:
    print(int(line) ** 2)
' < nums.txt > sq_fast.txt
ms_since; m2=$MS
check '60 lines, python3 started 60 times' "$m1 ms"
check '60 lines, python3 started ONCE (reads stdin)' "$m2 ms"
check 'same output' "$(cmp -s sq_slow.txt sq_fast.txt && echo yes || echo NO)"
echo ""

# --- PART 6: Python as a good pipeline citizen -------------
echo "== Part 6: a Python filter that behaves in a pipeline =="
cat > upper_bad.py << 'PY'
import sys
for line in sys.stdin:
    sys.stdout.write(line.upper())
PY
cat > upper.py << 'PY'
import signal, sys

signal.signal(signal.SIGPIPE, signal.SIG_DFL)   # exit quietly when the reader (head) closes the pipe
for line in sys.stdin:
    sys.stdout.write(line.upper())
PY
seq 1 200000 | sed 's/^/line /' | python3 upper_bad.py 2> err_bad.txt | head -n 2 | sed 's/^/      /'
check 'without the SIGPIPE line: bytes of error text' "$(wc -c < err_bad.txt | tr -d ' ')   <- usually a BrokenPipeError message"
seq 1 200000 | sed 's/^/line /' | python3 upper.py 2> err_ok.txt | head -n 2 | sed 's/^/      /'
check 'with signal.SIGPIPE = SIG_DFL: bytes of error text' "$(wc -c < err_ok.txt | tr -d ' ')"
echo ""

# --- PART 7: virtual environments from a script ------------
echo "== Part 7: venv automation =="
mkdir proj && cd proj || exit 1
printf '# no packages are needed for this offline demo\n' > requirements.txt

ensure_venv() {   # ensure_venv DIR REQFILE : create DIR if missing, install requirements when the file changed
    local dir=$1 req=$2 stamp want have=""
    if [[ ! -x $dir/bin/python ]]; then
        python3 -m venv "$dir" > /dev/null 2>&1 || { echo "   cannot create a venv (Debian/Ubuntu: sudo apt install python3-venv)"; return 1; }
        echo "   created $dir"
    fi
    stamp=$dir/.requirements.sha256
    want=$(sha256sum "$req" | cut -d' ' -f1)
    [[ -f $stamp ]] && have=$(<"$stamp")
    if [[ $want != "$have" ]]; then
        "$dir/bin/python" -m pip install --disable-pip-version-check -q -r "$req" > /dev/null 2>&1 || { echo "   pip install failed"; return 1; }
        printf '%s\n' "$want" > "$stamp"
        echo "   requirements changed: pip ran"
    else
        echo "   requirements unchanged: pip skipped"
    fi
}
echo "   first call:";  ensure_venv .venv requirements.txt
echo "   second call:"; ensure_venv .venv requirements.txt
echo '# one more comment' >> requirements.txt
echo "   after editing requirements.txt:"; ensure_venv .venv requirements.txt
if [[ -x .venv/bin/python ]]; then
    check 'inside the venv? (sys.prefix != base_prefix)' "$(.venv/bin/python -c 'import sys; print(sys.prefix != sys.base_prefix)')"
    check 'no "activate" needed: calling .venv/bin/python' "$(.venv/bin/python -c 'import sys; print(sys.executable)' | sed "s|$DEMO|DEMO|")"
    check 'VIRTUAL_ENV in this shell (we never activated)' "${VIRTUAL_ENV:-(unset)}"
fi
cd "$DEMO" || exit 1
echo "   rule: in scripts call \"\$VENV/bin/python\" directly; 'source activate' is for people at a keyboard"
echo ""

# --- PART 8: Python calling Bash safely --------------------
echo "== Part 8: Python -> commands (subprocess) =="
cat > caller.py << 'PY'
import pathlib, shlex, subprocess

marker = pathlib.Path("PWNED2")
name = "x; touch PWNED2"                       # looks like untrusted input

out = subprocess.run(["echo", name], capture_output=True, text=True, check=True).stdout.strip()
print("list form (no shell)      :", out, "| marker created:", marker.exists())

subprocess.run(f"echo {name}", shell=True, capture_output=True, text=True)
print("shell=True with f-string  :", "marker created:", marker.exists())

marker.unlink(missing_ok=True)
subprocess.run("echo " + shlex.quote(name), shell=True, capture_output=True, text=True)
print("shell=True + shlex.quote  :", "marker created:", marker.exists())

r = subprocess.run(["bash", "-c", "echo out; echo err >&2; exit 7"], capture_output=True, text=True)
print("status / stdout / stderr  :", r.returncode, repr(r.stdout), repr(r.stderr))

try:
    subprocess.run(["sleep", "5"], timeout=0.3)
except subprocess.TimeoutExpired:
    print("timeout=0.3              : 'sleep 5' was stopped")

try:
    subprocess.run(["bash", "-c", "exit 4"], check=True)
except subprocess.CalledProcessError as err:
    print("check=True               : raised CalledProcessError, status", err.returncode)
PY
python3 caller.py | sed 's/^/   /'
reset_marks
echo ""

# --- PART 9: a Bash launcher for a Python tool -------------
echo "== Part 9: Bash launcher + Python core =="
cat > core.py << 'PY'
import argparse, sys

parser = argparse.ArgumentParser(prog="tool", description="greets people")
parser.add_argument("names", nargs="+", help="who to greet")
parser.add_argument("--shout", action="store_true", help="UPPER CASE")
args = parser.parse_args()
for name in args.names:
    text = f"Hello, {name}!"
    print(text.upper() if args.shout else text)
sys.exit(0)
PY
cat > tool.sh << 'EOF'
#!/usr/bin/env bash
# tool.sh: checks that Python is usable, then REPLACES itself with the Python program.
set -euo pipefail
case ${BASH_SOURCE[0]} in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
DIR=$(cd -- "$here" && pwd -P)
PY=$(command -v python3 || true)
[[ -n $PY ]] || { echo "tool: python3 is required" >&2; exit 127; }
"$PY" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' || { echo "tool: Python 3.8+ is required" >&2; exit 126; }
export PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1
exec "$PY" "$DIR/core.py" "$@"        # exec: no extra process, exit status and signals pass straight through
EOF
chmod +x tool.sh
check './tool.sh Deb Asha' "$(./tool.sh Deb Asha | tr '\n' ' ')"
check './tool.sh --shout Deb' "$(./tool.sh --shout Deb)"
./tool.sh > /dev/null 2>&1
check './tool.sh with no names: status (usage error)' "$?"
env PATH=/nonexistent "$BASH" ./tool.sh Deb > /dev/null 2> err.txt
check 'no python3 on PATH: status and message' "$?: $(cat err.txt)"
echo ""

# --- PART 10: teamwork: Bash finds, Python counts ----------
echo "== Part 10: each language does what it is best at =="
mkdir docs
printf 'the cat and the dog\nthe end\n' > docs/a.txt
printf 'dog dog and cat\n' > docs/b.txt
find docs -name '*.txt' -print0 | sort -z | xargs -0 cat | python3 -c '
import collections, sys
words = collections.Counter(w for line in sys.stdin for w in line.lower().split())
for word, n in words.most_common(3):
    print(f"{n:3d}  {word}")
' | sed 's/^/   top words: /'
echo "   (Bash: find, sort, xargs, cat = files and plumbing. Python: Counter = the logic)"
echo ""

# --- PART 11: decision guide -------------------------------
echo "== Part 11: Bash or Python? =="
cat << 'EOF'
   Stay in Bash when the job is...        Move to Python when you need...
   ---------------------------------      ---------------------------------------
   running and chaining commands          real data structures (nested dicts/lists)
   files, folders, permissions            JSON/YAML/CSV with quoting rules, dates, decimals
   a 10-100 line glue script              more than ~100-150 lines of LOGIC
   cron / systemd / CI entry points       unit tests, packages, type hints
   setting up environment, PATH, venv     HTTP APIs with retries, sockets, concurrency
   quick pipelines (grep | sort | uniq)   Windows + macOS + Linux without changes
   Best of both: a thin Bash launcher + a Python core, talking through argv, stdin/stdout, JSON, exit codes.
EOF
echo ""

# --- CLEANUP -----------------------------------------------
reset_marks
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
