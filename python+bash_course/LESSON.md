# 🐍🐚 PYTHON + BASH: The Full-Stack Developer's Automation Course
### "Work the way Claude works": explore → plan → edit → run → verify → report

> **Goal:** You are a full-stack Python developer. After this course you can use **Bash + Python together** to write code, edit code safely, fix bugs, run and test everything, automate websites (testing, screenshots, audits), and organize files and folders, and you can build your own small AI agent that does the same.

**Status: all 50 lessons are written and tested** (see `README.md` for the list and `TEST-REPORT.md` for exactly what was run). This file is the original roadmap; a few lesson contents changed while building (for example the LLM API lessons follow the documentation as checked on 2026-11-09).

---

## 0. What changed from v1

| v1 | v2 |
|---|---|
| General Python+Bash automation | **Full-stack developer workflow**: code, tests, websites, files, deploy |
| No browser automation | **9 lessons on website automation** (Playwright): screenshots, visual diffs, E2E tests, crawling, audits |
| Basic subprocess testing | **PTY drivers, isolated sandboxes, test matrices** (the style of your `ptydrv.py` example) |
| Little on editing code | **7 lessons on reading, editing, patching and refactoring code safely** |
| No file organizing project | **Files, media & data automation** with undo logs and dry-run |
| Generic AI lesson | **Build a working edit-and-verify agent** |

---

## 1. Decisions made (change any of them before "make all")

| Decision | Default | Why |
|---|---|---|
| Lessons | **50** | Same count as the Bash course |
| Files per lesson | `Lesson-N.md`, `Code.md`, `Code.sh`, **`Code.py`**, `Resources.md` | The Bash course's four files plus `Code.py` (the Python half). `Code.sh` is the driver and runs both |
| Python / Bash | **Python 3.11+**, **Bash 5+** | `tomllib` and `asyncio.TaskGroup` need 3.11. Python 3.10 reaches end of life in October 2026 (web-checked) |
| Browser tool | **Playwright for Python** (sync API) | Screenshots, E2E tests, traces, devices and dark/light mode in one tool. Selenium appears only as a short comparison |
| Libraries | Standard library first. Third-party packages go into a throwaway `venv`, and the script prints a clear "skipped" message if one is missing | Scripts never crash because a package is absent |
| Targets for automation | **Only local servers the lesson starts itself** (or your own sites) | Repeatable, offline, ethical |
| Practice folder | `~/pybash-practice/lessonNN-demo`, removed at the end | Same safety rule as the Bash course |
| Needed first | Bash lessons **1 to 19** at minimum | This course builds on them and does not repeat them |

---

## 2. How every lesson is delivered

| File | What it is |
|------|-----------|
| `Lesson-N.md` | The teaching. Every lesson ends with a **🧰 "How Claude does it"** section: the real Bash+Python pattern for this task |
| `Code.md` | Every part of `Code.py` and `Code.sh` explained, plus experiments |
| `Code.py` | The real Python script |
| `Code.sh` | The Bash side, and the driver that runs `Code.py`. Safe: only works in its demo folder and cleans up |
| `Resources.md` | Cheat sheet, exercises, answers, common errors, habits |

---

## 3. The Claude Playbook (12 patterns this course teaches)

Every lesson uses one or more of these. This is the answer to "how do I write Bash+Python in every task".

| # | Pattern | What it looks like | Lessons |
|---|---|---|---|
| 1 | **Heredoc driver** | `cat > /tmp/x.py <<'EOF' ... EOF` then `python3 /tmp/x.py`. The quoted `'EOF'` stops Bash from touching your `$` and backticks | 1 |
| 2 | **Explore before you edit** | `grep`/`git ls-files`/`ast` first, edit second | 6 to 10 |
| 3 | **Exact-match edit** | Replace text only if it appears exactly once, otherwise stop | 12 |
| 4 | **Diff preview + dry-run** | See the change before it is written | 13 |
| 5 | **Edit → verify → revert** | Change, run tests, keep it or roll it back | 15, 17 |
| 6 | **Isolated run** | Fresh copy, fresh `HOME`, time limit, non-root user | 18, 20, 22 |
| 7 | **PTY drive** | `pty.fork()` + `select` to answer prompts of interactive programs | 21 |
| 8 | **Matrix run** | The same test under `mawk`/`gawk`, with/without optional tools, and browser × viewport × theme | 22, 35 |
| 9 | **Server lifecycle** | Start, wait for the port or health URL, test, always tear down | 22 |
| 10 | **Look at it** | Take a screenshot and compare it with a baseline | 30, 31 |
| 11 | **Quiet summary** | Run everything, print only failures plus one summary table (like `awk '$2!=0'` filtering in your driver) | 4, 23 |
| 12 | **Tool-use loop** | The model asks for a tool, your code runs it safely, the result goes back | 46 to 48 |

### Everyday tasks → which tool does what

| Task | Bash does | Python does | Lessons |
|---|---|---|---|
| **Write code** | `cat > file <<'EOF'`, scaffolding, `mkdir -p` | Templates, generating many files, `ast` to check syntax | 11, 12 |
| **Edit / fix code** | `git diff`, `sed -i` for one-liners, `patch` | Exact-match edits, `difflib`, `ast` refactors, traceback parsing | 12 to 17 |
| **Run & test** | Loops over many scripts, exit codes, `timeout` | `subprocess`, `pytest`, `pty` for interactive scripts | 18 to 23 |
| **Website testing** | Start the server in the background, `curl` health checks, `trap` cleanup | Playwright E2E tests, `expect` assertions, traces | 28 to 36 |
| **Screenshots** | Loop over pages and sizes, name files | Playwright screenshots, Pillow image diff | 30, 31 |
| **Organize files & folders** | `find`, `xargs`, `rsync`, `tar` | Classify, rename, dedupe by hash, undo journal | 24 to 27 |
| **Full-stack dev** | `npm`, `docker`, `git`, `curl` | Framework tooling, migrations, API and load tests | 37 to 41 |

---

## 4. The Roadmap (9 Levels, 50 Lessons)

Bash-course lesson numbers (for example "B30") show where you already met the Bash side. **(optional)** means a third-party tool that is skipped with a message when missing.

### 🟢 LEVEL 1: The Bash+Python Workflow (5 lessons)
1. **The Claude loop and the heredoc driver** (explore → plan → edit → run → verify → report; `python3 -c`, `python3 - <<'EOF'`, `cat > file <<'EOF'`, quoting rules, running what you just wrote) · bridge: B27
2. **Environments & project hygiene** (`venv`, `pip`, `uv` **(optional)**, `pyproject.toml`, checking `node`/`npm` for the frontend side, `mktemp -d`, fresh `HOME`, `.env` files)
3. **Python essentials for tool builders** (data structures, comprehensions, f-strings, `pathlib`, `dataclasses`, type hints) · bridge: B15, B16
4. **Errors, exit codes, logging & machine-readable output** (`try`/`except`, `sys.exit`, `logging`, stdout vs stderr, `--json` output, the "quiet summary" pattern) · bridge: B17
5. **CLI tools** (stdin/stdout pipes, `argparse`, subcommands, `--dry-run`, config and env precedence) · bridge: B11, B18

### 🟡 LEVEL 2: Read & Understand Code (5 lessons)
6. **Searching a codebase** (`grep`, `ripgrep` **(optional)**, `git ls-files`, `os.walk` with ignores, skipping binaries, regex, streaming big files)
7. **Understanding Python with `ast`** (list functions, classes, imports and calls; find unused imports and TODOs; syntax-check before saving)
8. **Understanding web projects** (HTML, CSS, JS, JSON, TOML; read `package.json` and `pyproject.toml`; detect Django, FastAPI, Flask or Next.js; dependency lists)
9. **Git as a time machine** (`log`, `diff`, `blame`, `show` via `subprocess`; parse unified diffs; `git bisect run`; list changed files) · bridge: B38
10. **🏗️ Project 1: `codemap`**: one command that maps any repo (languages, entry points, routes, dependencies, TODOs) as Markdown and JSON

### 🟠 LEVEL 3: Write & Edit Code Safely (7 lessons)
11. **Writing code with templates & scaffolding** (heredocs, `string.Template`, `jinja2` **(optional)**, idempotent project scaffolders for an API and a static site)
12. **The exact-match editor** (build your own `str_replace` tool: must match exactly once, keep line endings, encoding, permissions and the final newline, back up first, write atomically with `os.replace`)
13. **Diffs & patches** (`difflib`, `diff -u`, `patch`, `git apply --check`, preview before applying, reject files)
14. **Refactoring with `ast`** (rename, add decorators, change calls; `ast.unparse` loses comments, so see `libcst` **(optional)**; codemods that report what they changed)
15. **The lint → format → fix loop** (`ruff` **(optional)**, `black` **(optional)**, `prettier` via `npx` **(optional)**, `shellcheck` **(optional)**; run, parse the JSON output, fix, rerun until clean)
16. **Fixing bugs methodically** (reproduce → shrink → read the traceback with `traceback` and regex → map to `file:line` with context → patch → verify; `pdb` and `breakpoint()`) · bridge: `set -x`
17. **The safety net** (`git stash`, `git worktree`, branches as undo, snapshot before edit, roll back when tests fail, the "edit → test → commit or revert" pattern)

### 🔴 LEVEL 4: Run & Test Everything (6 lessons)
18. **`subprocess` mastery** (`run`, `capture_output`, `timeout`, `env`, `cwd`, `shell=False`, `Popen` streaming, killing whole process groups, signals) · bridge: B20, B30
19. **`pytest` deep dive** (fixtures, `parametrize`, markers, `tmp_path`, `monkeypatch`, `capsys`, JUnit XML output, coverage **(optional)**, `-x --lf` loops, parsing results)
20. **Testing scripts & CLIs** (pytest running Bash scripts, `bats` **(optional)** side by side, fake commands on `PATH`, golden files, run every script in an isolated copy with a time limit) · bridge: B45
21. **PTY & interactive programs** (`pty.fork`, `select`, `os.waitstatus_to_exitcode`, answering `read` and `input()` prompts, terminal size and `TERM`, `pexpect` **(optional)**, timeouts that never hang)
22. **Servers, ports & test matrices** (start a dev server, wait for port or health URL, capture logs, tear down; free ports with port 0; run as a non-root user and with a clean `HOME`; `mawk` vs `gawk`; with/without optional tools; flaky-test repeat runs)
23. **🏗️ Project 2: `testbench`**: runs every script and test in a project in isolated copies, drives prompts through a PTY, applies timeouts, prints one summary table and a JSON report (a generalized version of your `ptydrv.py`)

### 🟣 LEVEL 5: Files, Media & Data Automation (4 lessons)
24. **Organizing files & folders** (classify by type, date or content; bulk rename with regex; find duplicates by hash; **undo journal**; `--dry-run`) · bridge: B33
25. **Archives, backups, sync & watchers** (`tarfile`, `zipfile`, `shutil`, `rsync` **(optional)**, snapshots, restore tests, polling file watcher, `flock`) · bridge: B39
26. **Images, documents & data files** (Pillow: resize, convert, thumbnails, optimize; CSV, JSON, Markdown to HTML; Excel and PDF **(optional)**) · bridge: B34
27. **🏗️ Project 3: `organizer`**: a safe, undoable organizer with dry-run, watch mode and a report

### 🌐 LEVEL 6: Website Automation (9 lessons)
28. **Browser automation foundations** (Playwright for Python: install flow, headless, browser/context/page, auto-waiting, navigating a local site; a launcher helper that works on normal installs and on locked-down machines; Selenium comparison)
29. **Locators & interactions** (`get_by_role`, text and CSS locators; click, fill, select, upload, keyboard, hover; iframes, dialogs, downloads; resilient selectors)
30. **Automated screenshots** (viewport, full page, element, clip; mobile/tablet/desktop; **dark and light** via `color_scheme`; `device_scale_factor`; disable animations; mask dynamic parts; batch every route; PDF)
31. **Visual regression** (baseline vs current, Pillow `ImageChops`, difference percentage, diff image, thresholds, "update baseline" flow, Bash wrapper)
32. **End-to-end testing with `pytest-playwright`** (fixtures, `expect`, forms and login flows, trace files, video, screenshot on failure)
33. **Crawling, extraction & auditing** (link and image checker, console errors, failed network requests, status codes, SEO tags, structured extraction; `robots.txt`, rate limits, caching; your own sites only)
34. **Performance & accessibility checks** (navigation timing, page weight, budgets, `axe-core` **(optional)**, Lighthouse **(optional)**, contrast and ARIA basics)
35. **Responsive, theme & browser matrix** (breakpoint × theme × browser; horizontal-overflow detection, tap-target size, dark/light parity; Chromium always, Firefox and WebKit when installed)
36. **🏗️ Project 4: `sitecheck`**: one command starts your dev server, crawls it, screenshots every page × theme × viewport, diffs against baselines, and writes an HTML + JSON report

### ⚫ LEVEL 7: Full-Stack Automation (5 lessons)
37. **Backend dev automation** (scaffold, run and smoke-test FastAPI, Flask or Django in a `venv`; management commands, seed data, OpenAPI checks)
38. **Databases** (`sqlite3`, migrations with `alembic` or Django **(optional)**, seed and fixtures, backup and restore, Postgres through Docker **(optional)**)
39. **The frontend toolchain from Python** (`npm`/`pnpm` through `subprocess`, build, lint and test; parse errors; edit `package.json` safely; bundle-size report)
40. **API testing & load testing** (contract and schema checks, auth flows, retries, async load test with `asyncio`, latency percentiles)
41. **Docker, CI/CD & deploy** (generate a `Dockerfile`, compose helpers, GitHub Actions workflow generation and validation, `rsync`/`ssh` deploy with dry-run) · bridge: B40, B41

### ⚪ LEVEL 8: Production Engineering (4 lessons)
42. **Security for web apps & tools** (secret scanning script, injection-safe `subprocess`, `shlex.quote`, security-header checks, `pip-audit` and `npm audit` **(optional)**, path traversal) · bridge: B46
43. **Services, scheduling & watchers** (long-running daemon, pidfile and lock, `cron`, systemd unit and timer, journald, graceful stop) · bridge: B21, B42
44. **Packaging & quality gates** (`pyproject.toml` entry points, `pip install -e .`, wheel, `zipapp`, `mypy`, `ruff`, `pre-commit`)
45. **Performance & observability** (`timeit`, `perf_counter`, `cProfile`, `tracemalloc`, `PS4` tracing, benchmark Bash vs Python vs awk) · bridge: B47

### 💎 LEVEL 9: AI Agents & Capstone (5 lessons)
46. **LLM APIs from Python** (HTTP with the standard library, official SDK **(optional)**, structured output, streaming, **offline mock mode** so everything runs without a key) · bridge: B49
47. **The tool-use loop** (tool definitions for read, write, exact-match edit, search and bash; allow-list, sandbox, step limit, timeouts) · bridge: B50
48. **🏗️ Project 5: `mini-agent`**: an agent that fixes a bug by itself: finds the code, edits it, runs the tests, reverts on failure (works with a mock model offline)
49. **Reports, dashboards & notifications** (Markdown and HTML reports, terminal progress and spinners, `getpass`, webhook and email alerts to a local stub) · bridge: B44
50. **🎓 Capstone: `forge`**: your own full-stack toolkit that joins `codemap`, `testbench`, `organizer`, `sitecheck` and `mini-agent` as subcommands; packaged, tested, CI-checked, with a graduation checklist

> **Not repeated on purpose:** Bash course lesson 48 already covers calling Python from Bash, argument injection safety and JSON handoff. This course goes further and does not repeat it.

---

## 5. Quality promise (how this roadmap avoids hallucination)

1. **Run before you write.** Every claim about a command, flag or module is checked by running it first.
2. **Every `Code.py` and `Code.sh` is executed**, real output is captured, and `Code.md` is compared against it.
3. **Things that change are checked against official docs at build time** and dated: Playwright options, GitHub Actions versions, `pip`/`uv`/`npm` flags, framework commands, and the LLM API. If I cannot verify it, it is marked *unverified* or left out.
4. **Tested in the build sandbox already (this session):**
   - Playwright for Python installed from PyPI and **took a real screenshot**.
   - The normal `playwright install chromium` is blocked in my sandbox, so I used a Chromium binary from an npm package through `executable_path`. Your lessons will use the normal install, with a launcher helper that falls back to a path you set.
   - `node` and `npm` are available, so the frontend lessons can run for real.
5. **Honest test coverage.** `TEST-REPORT.md` lists what ran on the real thing and what could not be tested here: Firefox and WebKit, Windows, macOS, real Docker, real SSH, systemd, Lighthouse, real AI keys. Those use mocks or fake commands and are labelled **"not tested on the real thing"**.
6. **Root vs normal user.** Examples like your `su deb` driver need root. Lessons also run without root and print "skipped" for the root-only part.
7. **Optional tools never crash a script**, and dangerous demos use harmless payloads inside the demo folder.

---

## 6. What "make all" will do

1. Create `python-bash-course/` with `README.md`, this `LESSON.md`, and `lesson-01` to `lesson-50`.
2. Build **level by level**. After each level, run every `Code.sh` and `Code.py` (plain, in a PTY, as a non-root user, with `mawk` and `gawk`, with and without optional tools) and fix bugs before moving on.
3. Package everything as `python-bash-course-lessons-1-50.zip` with `TEST-REPORT.md`.

This is a very large build (about 250 files), so it may arrive in several parts. If one stops early, say **"continue"** and it resumes from the last finished lesson.

---

## Your Learning Rules

1. **One lesson per day** is perfect.
2. **Type every command yourself** and do the exercises before the answers.
3. **Break things on purpose.** Errors are lessons.
4. **Practice only in `~/pybash-practice`** and automate only your own sites and files.
5. **Stuck?** Read the error slowly. Python tracebacks read from the bottom up.

---

*Roadmap v2 ready. Tell me what to change, or say **"make all"** to start building →*
