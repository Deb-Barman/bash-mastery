#!/usr/bin/env bash
# Lesson 2 - Environments and project hygiene
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEMO="${PYBASH_PRACTICE:-$HOME/pybash-practice}/lesson02-demo"
trap 'rm -rf "$DEMO"' EXIT
rm -rf "$DEMO"; mkdir -p "$DEMO"

command -v python3 >/dev/null || { echo "python3 not found - skipped"; exit 0; }
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' ||
  { echo "Python 3.11+ is needed - skipped"; exit 0; }
step() { printf '\n== %s ==\n' "$*"; }

step "1 Create a virtual environment"
python3 -m venv "$DEMO/.venv" || { echo "venv module missing (try: apt install python3-venv) - skipped"; exit 0; }
ls "$DEMO/.venv"

step "2 Outside vs inside the venv"
python3 -c 'import sys; print("system python in a venv?", sys.prefix != sys.base_prefix)'
"$DEMO/.venv/bin/python" -c 'import sys; print("venv python in a venv?  ", sys.prefix != sys.base_prefix)'

step "3 pip belongs to the venv (no activation needed)"
"$DEMO/.venv/bin/python" -m pip --version | cut -d' ' -f1-2

step "4 uv is optional"
if command -v uv >/dev/null; then uv --version; else echo "uv not installed - skipped (optional)"; fi

step "5 Project files: pyproject.toml and .env"
cat > "$DEMO/pyproject.toml" <<'EOF'
[project]
name = "demo-app"
version = "0.1.0"
requires-python = ">=3.11"
dependencies = ["requests>=2.31", "pydantic>=2"]
EOF
cat > "$DEMO/.env" <<'EOF'
# local settings, never commit this file
APP_MODE=development
API_KEY="not-a-real-key"
EOF
printf '.venv/\n.env\n__pycache__/\n' > "$DEMO/.gitignore"
cat "$DEMO/.gitignore"

step "6 Load .env in Bash (set -a exports everything that follows)"
( set -a; source "$DEMO/.env"; set +a; echo "APP_MODE is $APP_MODE") 

step "7 A throwaway folder and a fresh HOME"
tmp="$(mktemp -d)"
HOME="$tmp" python3 -c 'import os; print("~ expands to a temp folder:", "tmp" in os.path.expanduser("~"))'
rm -rf "$tmp"

step "8 Is the frontend side available?"
for t in node npm; do
  if command -v "$t" >/dev/null; then echo "$t $("$t" --version)"; else echo "$t missing"; fi
done

step "9 Python reads it all (run with the venv's Python)"
"$DEMO/.venv/bin/python" "$HERE/Code.py" "$DEMO"
