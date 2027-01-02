# Lesson 2: Resources

## Cheat sheet
| Task | Command |
|---|---|
| Create venv | `python3 -m venv .venv` |
| Activate / leave | `source .venv/bin/activate` / `deactivate` |
| Use without activating | `.venv/bin/python -m pip install pkg` |
| List packages | `.venv/bin/python -m pip list` |
| Save versions | `.venv/bin/python -m pip freeze > requirements.txt` |
| Install from file | `.venv/bin/python -m pip install -r requirements.txt` |
| Temp folder | `tmp="$(mktemp -d)"` |
| Fresh HOME | `HOME="$tmp" cmd` |
| Load `.env` in Bash | `set -a; source .env; set +a` |
| Tool present? | `command -v tool` |

## Exercises
1. Create a venv in `/tmp/lab`, then print the path of its Python from inside Python (`sys.executable`).
2. Write a one-line check that prints `yes` if a Python was started from a venv.
3. Create a `.gitignore` that excludes `.venv/`, `.env` and `__pycache__/`.
4. Test `parse_env_file` on the line `export TOKEN=abc`. What key does it return? Improve it so a leading `export ` is stripped.
5. Use `mktemp -d` and a fresh `HOME` to show that `~` changes inside Python.

## Answers
1. `python3 -m venv /tmp/lab/.venv && /tmp/lab/.venv/bin/python -c 'import sys; print(sys.executable)'`
2. `python3 -c 'import sys; print("yes" if sys.prefix != sys.base_prefix else "no")'`
3. `printf '.venv/\n.env\n__pycache__/\n' > .gitignore`
4. The key becomes `export TOKEN`. Fix: `key = key.strip().removeprefix("export ")`.
5. `tmp="$(mktemp -d)"; HOME="$tmp" python3 -c 'import os; print(os.path.expanduser("~"))'; rm -rf "$tmp"`

## Common errors
| Message | Cause | Fix |
|---|---|---|
| `The virtual environment was not created successfully because ensurepip is not available` | Debian/Ubuntu split the module out | `sudo apt install python3-venv` |
| `externally-managed-environment` | Installing into the system Python | Use a venv |
| `ModuleNotFoundError` after installing | Installed into a different Python | `python -m pip`, with the right `python` |
| `.env` committed by accident | Not in `.gitignore` | Add it, remove it from Git, and **change the secrets** |

## Habits
- One venv per project, in `.venv/`.
- Call the interpreter by path in scripts.
- Secrets live in `.env`, never in code or Git.
- Test risky commands with a fresh `HOME`.
