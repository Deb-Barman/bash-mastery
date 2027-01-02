# Lesson 2: Code Walkthrough

Run it: `bash Code.sh`. It uses `~/pybash-practice/lesson02-demo` and removes it at the end. Creating the venv takes a few seconds.

## Code.sh, part by part
| Step | What it does |
|---|---|
| 1 | `python3 -m venv` creates `.venv`. If the `venv` module is missing, the script says so and exits 0 ("skipped") |
| 2 | Compares the system Python (`False`) with the venv Python (`True`) |
| 3 | `python -m pip --version` through the venv path. `cut` keeps only the name and version |
| 4 | `uv` is optional. The `if command -v uv` pattern is how every optional tool is handled in this course |
| 5 | Writes `pyproject.toml`, `.env` and `.gitignore` with **quoted** heredocs |
| 6 | `( set -a; source .env; set +a; ... )` runs in a **subshell**, so the variables vanish afterwards |
| 7 | `mktemp -d` plus `HOME="$tmp" python3 ...`: the variable applies to that one command |
| 8 | A `for` loop with `command -v` checks `node` and `npm` |
| 9 | Runs `Code.py` with the **venv's** Python |

## Code.py, part by part
| Function | Idea |
|---|---|
| `in_venv()` | `sys.prefix != sys.base_prefix` |
| `parse_env_file()` | Reads `KEY=value` lines safely: skips comments and blanks, strips matching quotes, runs no code |
| `mask()` | Hides any value whose key contains `KEY`, `SECRET`, `TOKEN` or `PASSWORD` |
| `tool_version()` | `shutil.which` finds a tool. `check=False` says "I will handle failures myself". Missing tools give a message, not a crash |
| `tomllib.loads()` | Reads `pyproject.toml` from text (3.11+) |

## Real output
```text
== 1 Create a virtual environment ==
bin
include
lib
lib64
pyvenv.cfg

== 2 Outside vs inside the venv ==
system python in a venv? False
venv python in a venv?   True

== 3 pip belongs to the venv (no activation needed) ==
pip 24.0

== 4 uv is optional ==
uv 0.11.7 (x86_64-unknown-linux-gnu)

== 5 Project files: pyproject.toml and .env ==
.venv/
.env
__pycache__/

== 6 Load .env in Bash (set -a exports everything that follows) ==
APP_MODE is development

== 7 A throwaway folder and a fresh HOME ==
~ expands to a temp folder: True

== 8 Is the frontend side available? ==
node v22.22.2
npm 10.9.7

== 9 Python reads it all (run with the venv's Python) ==
python version : 3.12
inside a venv  : True
project        : demo-app 0.1.0
needs python   : >=3.11
dependencies   : requests>=2.31, pydantic>=2
from .env      :
  APP_MODE = development
  API_KEY = ****
node           : v22.22.2
npm            : 10.9.7
```
Your Python, pip, uv and node versions will differ. That is fine.

## 🧪 Experiments
1. Add `DB_PASSWORD=hunter2` to the `.env` heredoc. Is it masked in the output?
2. Remove `set -a` from step 6. Does `$APP_MODE` still reach a child process? (Try `bash -c 'echo $APP_MODE'`.)
3. Add a dependency to `pyproject.toml` and see it appear in the report.
