# Python + Bash Course (all 50 lessons)

Learn to build the tools an AI coding assistant uses: explore a repository, understand it, edit it safely, verify with linters and tests, and roll back when something breaks. Every lesson has real code that was **run** before it was written down.

> **Practice only in `~/pybash-practice`** and automate only your own sites and files. Every `Code.sh` works inside its own demo folder there and deletes it when it ends.

## How to use a lesson (one per day is perfect)
1. Read `lesson-NN/Lesson-N.md`.
2. Run `bash lesson-NN/Code.sh` and watch the output.
3. Read `Code.md` (every part explained, with the real output) and try the **Experiments**. Break things on purpose.
4. Open `Resources.md`: do the **Exercises before the Answers**.

## What is in each lesson folder
| File | Purpose |
|---|---|
| `Lesson-N.md` | The teaching. Ends with **🧰 How Claude does it** |
| `Code.md` | Walkthrough of `Code.py` and `Code.sh`, real captured output, experiments |
| `Code.py` | The Python script |
| `Code.sh` | The Bash side and the driver that runs `Code.py` |
| `Resources.md` | Cheat sheet, exercises, answers, common errors, habits |

## Requirements
- Linux or macOS-like shell with **Bash 4+**, **Python 3.11+**, **Git**
- Optional (every script prints `skipped` if missing, never crashes): `ruff`, `black`, `shellcheck`, `ripgrep`, `bats`, `pytest`, `jinja2`, `libcst`, `uv`, `node`/`npm`, `prettier`, `pexpect`, `rsync`, `flock`, `Pillow`, `openpyxl`, `reportlab`, `pypdf`, and for Lessons 31-50 also `pytest-playwright`, `mypy`, `build` + `setuptools` + `wheel`, `PyYAML`, `fastapi` + `httpx`, `anthropic`, `watchdog`, `curl`, `jq`, `openssl`, `timeout`, `axe-core` (npm), `hyperfine`, `docker`, and for Lessons 28-36 `playwright` with a browser (`python3 -m pip install playwright && python3 -m playwright install chromium`)

Set `PYBASH_PRACTICE=/some/folder` to change where demo folders are created.

## The 50 lessons
| Level | # | Lesson | You build |
|---|---|---|---|
| 1 Foundations | 1 | The Claude loop and the heredoc driver | The explore → report loop |
| | 2 | Environments and project hygiene | venv, `.env` loader, environment report |
| | 3 | Python essentials for tool builders | A file inventory |
| | 4 | Errors, exit codes, logging, JSON | A checker that fails well |
| | 5 | CLI tools | `textool` with subcommands, `--dry-run`, config precedence |
| 2 Read & understand | 6 | Searching a codebase | A streaming regex search |
| | 7 | Understanding Python with `ast` | A code analyzer |
| | 8 | Understanding web projects | A stack detector |
| | 9 | Git as a time machine | History, blame, diff parser, `bisect run` |
| | 10 | 🏗️ Project 1: `codemap` | Maps any repo as Markdown and JSON |
| 3 Write & edit safely | 11 | Templates and scaffolding | An idempotent scaffolder |
| | 12 | The exact-match editor | Your own `str_replace` |
| | 13 | Diffs and patches | A mini patcher |
| | 14 | Refactoring with `ast` | Codemods (and `libcst`) |
| | 15 | The lint → format → fix loop | A `ruff` loop |
| | 16 | Fixing bugs methodically | Traceback parser and input shrinker |
| | 17 | The safety net | Edit → test → keep or revert |
| 4 Run & test | 18 | `subprocess` mastery | A runner that kills process groups |
| | 19 | `pytest` in depth | A JUnit report reader |
| | 20 | Testing scripts and CLIs | A shell-script test harness |
| 4 continued | 21 | PTY and interactive programs | A driver for prompts, passwords and `y/N` questions |
| | 22 | Servers, ports and test matrices | Start-wait-stop servers, mawk/gawk/HOME/user matrices |
| | 23 | 🏗️ Project 2: `testbench` | Runs a project's scripts in isolated copies, one table |
| 5 Files, media & data | 24 | Organizing files and folders | Sorting, bulk rename, duplicates, **undo journal** |
| | 25 | Archives, backups, sync and watchers | Restore tests, hard-link snapshots, watcher, `flock` |
| | 26 | Images, documents and data files | Pillow, CSV, JSON, safe Markdown, Excel, PDF |
| | 27 | 🏗️ Project 3: `organizer` | Rules, dry-run, watch mode, report, undo |
| 6 Website automation | 28 | Browser automation foundations | Playwright, a launcher for locked-down machines |
| | 29 | Locators and interactions | Roles, strict mode, dialogs, iframes, downloads |
| | 30 | Automated screenshots | Devices, dark and light, stable shots, batch, PDF |
| 6 Website automation (continued) | 31 | Visual regression | Baselines, a difference percentage, red diff images, thresholds |
| | 32 | End-to-end tests with `pytest-playwright` | Fixtures, traces, screenshots and video on failure, JUnit |
| | 33 | Crawling, extraction and auditing | A polite crawler: `robots.txt`, rate limit, cache, console errors |
| | 34 | Performance and accessibility checks | Budgets, the WCAG contrast formula, label and heading checks |
| | 35 | Responsive, theme and browser matrix | Breakpoint x theme x browser grid, overflow, tap targets |
| | 36 | 🏗️ Project 4: `sitecheck` | Starts your dev server, crawls, screenshots, compares, reports |
| 7 Full-stack automation | 37 | Backend dev automation | A WSGI API, management commands, smoke tests, OpenAPI drift check |
| | 38 | Databases | Migrations with checksums, seed data, transactions, backup and restore test |
| | 39 | Front-end toolchain from Python | `npm`/`node` driven from scripts, safe `package.json` edits |
| | 40 | API testing and load testing | Contract checks, auth flow, retries, `asyncio` load test, percentiles |
| | 41 | Docker, CI/CD and deploy | Generated and linted Dockerfile, compose, workflow; a deploy with rollback |
| 8 Production engineering | 42 | Security and secrets | Secret scanner, git hook, shell injection, path traversal, headers |
| | 43 | Services, scheduling and watchers | Daemon with lock, signals, cron parser, systemd files, debounced watcher |
| | 44 | Packaging and quality gates | `pyproject.toml`, zipapp, wheel in a clean venv, one-command gates |
| | 45 | Performance and observability | Profiling, memory, counting, shell tracing, JSON logs |
| 9 AI agents and the capstone | 46 | LLM APIs from Python | Messages API by hand, retries, streaming, structured output, a mock |
| | 47 | The tool-use loop | Allow-lists, sandboxing, approvals, prompt-injection defence |
| | 48 | 🏗️ Project 5: `miniagent` | An agent that fixes a bug in a copy and is verified independently |
| | 49 | Reports, dashboards and notifications | Terminal-aware output, HTML report with SVG, signed webhook, SMTP, secrets |
| | 50 | 🎓 Capstone: `forge` | One installable command, wheel and zipapp tested, graduation checklist |

`LESSON.md` is the full 50-lesson roadmap. **Lesson 50 needs the whole folder** (it vendors the projects of Lessons 10, 23, 27, 36 and 48) and leaves one file behind: `lesson-50/GRADUATION.md`. `KEEP=1 bash lesson-50/Code.sh` also keeps the finished toolkit.

## Honesty about Lessons 31-50
Some things could not be run for real in the build sandbox (Docker, GitHub Actions, systemd, a real server, **real model calls**, real SMTP, Firefox/WebKit). Each such lesson says so, shows what was done instead (static checks, local stand-ins, the official SDK pointed at a mock), and Lesson 50 lists them all. See `TEST-REPORT.md`.

## Learning rules
1. One lesson per day.
2. Type every command yourself.
3. Break things on purpose. Errors are lessons.
4. Practice only in `~/pybash-practice`.
5. Stuck? Read the error slowly. Python tracebacks read from the bottom up.

See `TEST-REPORT.md` for exactly what was tested, and what was not.
