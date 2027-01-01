#!/usr/bin/env bash
# Lesson 1 - The Claude loop and the heredoc driver
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEMO="${PYBASH_PRACTICE:-$HOME/pybash-practice}/lesson01-demo"
trap 'rm -rf "$DEMO"' EXIT
rm -rf "$DEMO"; mkdir -p "$DEMO"

command -v python3 >/dev/null || { echo "python3 not found - skipped"; exit 0; }
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' ||
  { echo "Python 3.11+ is needed - skipped"; exit 0; }

step() { printf '\n== %s ==\n' "$*"; }

step "1 EXPLORE: what do I have?"
python3 --version
echo "files in demo folder: $(find "$DEMO" -type f | wc -l | tr -d ' ')"

step "2 PLAN: say what you will do"
echo "plan: write greet.py with a quoted heredoc, run it, check the output"

step "3 EDIT: a QUOTED heredoc keeps \$ and backticks literal"
cat > "$DEMO/greet.py" <<'EOF'
import os
price = "$5"
print(f"user={os.environ.get('DEMO_USER', 'nobody')} price={price} `ticks`")
EOF
cat "$DEMO/greet.py"

step "3b An UNQUOTED heredoc lets Bash expand things"
NAME=Deb
cat > "$DEMO/unquoted.txt" <<EOF
Hello $NAME, 1+1=$((1 + 1)), and \$5 needs a backslash here
EOF
cat "$DEMO/unquoted.txt"

step "4 RUN"
out="$(DEMO_USER=deb python3 "$DEMO/greet.py")"
echo "$out"

step "5 VERIFY"
expected='user=deb price=$5 `ticks`'
if [[ "$out" == "$expected" ]]; then echo "PASS"; else echo "FAIL"; exit 1; fi

step "6 Three ways to run Python from Bash"
python3 -c 'print("one-liner:", sum(range(1, 11)))'
python3 - <<'EOF'
total = 0
for n in range(1, 4):
    total += n
print("python3 - reads the program from the heredoc:", total)
EOF
cat > "$DEMO/tool.py" <<'EOF'
print("a file you wrote, then ran")
EOF
python3 "$DEMO/tool.py"

step "7 REPORT: the whole loop again, done by Python"
python3 "$HERE/Code.py" "$DEMO"
