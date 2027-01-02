# Lesson 2: Environments and Project Hygiene

> **Promise:** every project gets its own clean Python, its own settings, and a safe place to experiment.

## 🎯 What you will learn
- Why one global Python becomes a mess, and how `venv` fixes it
- Running a venv's Python **without activating it**
- `pyproject.toml`, `.env` and `.gitignore`: what each is for
- `mktemp -d` and a fresh `HOME` for experiments that cannot hurt you
- Checking that `node` and `npm` exist for the frontend side

## 1. The problem
Project A needs `requests 2.28`. Project B needs `requests 2.32`. One global Python can hold only one. A **virtual environment** (venv) is a private folder with its own Python and its own packages.

```bash
python3 -m venv .venv          # create
.venv/bin/python -m pip list   # use it directly
```
The folder `.venv/` holds `bin/` (Python and pip), `lib/` (packages) and `pyvenv.cfg`.

## 2. Activate, or just call the path
```bash
source .venv/bin/activate      # your prompt changes; "python" now means the venv's
deactivate
```
Scripts and automation should skip activation and call the interpreter by path:
```bash
.venv/bin/python -m pip install requests
.venv/bin/python app.py
```
It is explicit, works inside cron and CI, and cannot be forgotten.

> Python proves where it runs: `sys.prefix != sys.base_prefix` is `True` inside a venv.

## 3. Always `python -m pip`
`python -m pip` guarantees pip belongs to **that** Python. A bare `pip` might belong to another one.

## 4. `uv` (optional)
`uv` is a fast replacement for `pip` and `venv` (`uv venv`, `uv pip install`). It is optional here: every script checks `command -v uv` and prints "skipped" when it is absent.

## 5. `pyproject.toml`
```toml
[project]
name = "demo-app"
version = "0.1.0"
requires-python = ">=3.11"
dependencies = ["requests>=2.31"]
```
It is the single, standard file describing a Python project. Python 3.11+ reads it with the standard `tomllib` module (read only).

## 6. `.env` files and secrets
```text
APP_MODE=development
API_KEY="not-a-real-key"
```
- Keep settings outside code. **Never commit `.env`**: list it in `.gitignore`.
- Bash loads it with `set -a; source .env; set +a` (`-a` exports every assignment). Careful: `source` runs the file as code, so only load files you trust.
- Python can parse it as data, with no code execution (see `parse_env_file` in `Code.py`).
- **Never print secrets.** Print `****`.

## 7. Safe experiments
```bash
tmp="$(mktemp -d)"            # unique empty folder
HOME="$tmp" some-command      # program thinks $tmp is the home folder
rm -rf "$tmp"
```
A fresh `HOME` stops a test from reading or changing your real config files.

## 8. The frontend side
Full-stack work needs `node` and `npm`. Check before you rely on them: `command -v node npm`.

## 🧰 How Claude does it
```bash
python3 -m venv /tmp/work/.venv
/tmp/work/.venv/bin/python -m pip install --quiet requests
/tmp/work/.venv/bin/python - <<'EOF'
import requests
print(requests.__version__)
EOF
```
A throwaway venv, an explicit interpreter path, and a heredoc program. Nothing touches the system Python.

## ✅ Check yourself
1. Why call `.venv/bin/python` instead of activating?
2. Which file must be in `.gitignore`, and why?
3. What does `HOME="$tmp" cmd` protect you from?

## ➡️ Next
Lesson 3 covers the Python you need to build tools.
