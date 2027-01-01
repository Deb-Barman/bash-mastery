# Test Report: Lessons 1-50

Part A covers Lessons 1-30 (tested earlier). Part B covers Lessons 31-50. Everything below was run in the build sandbox; nothing is claimed that was not run.

# Part A: Lessons 1-30

Everything below was run in the build sandbox. Nothing is claimed that was not run.

## Environment
Ubuntu 24.04 container, Bash 5.2.21, Python 3.12.3, Git 2.43.0, Node 22.22.2. Optional tools present in the "full" runs: ruff 0.17.3, black 26.10.1, pytest, libcst, jinja2, pexpect 4.9.0, Pillow 12.1, openpyxl, reportlab, pypdf, Playwright 1.56.0 with its bundled Chromium (and a system Chrome as a fallback), shellcheck 0.9.0, ripgrep 14.1.0, bats, rsync, uv, gawk and mawk. No lesson needs network access while running.

## Results (all 30 lessons)
| Test run | What it checked | Result |
|---|---|---|
| Plain, clean `HOME` | Every `Code.sh` exits 0, prints its output, leaves **no** demo folder behind | 30 / 30 pass |
| Minimal environment | A stripped `PATH` (not even `tar`) and a Python virtual environment with **no** packages: `ruff`, `pytest`, `libcst`, `jinja2`, `pexpect`, `Pillow`, `playwright`, `rsync`, `shellcheck`, `rg`, `bats`... all missing | 30 / 30 exit 0, each optional step printed `skipped` |
| Non-root user | A normal account with a fresh `HOME` | 30 / 30 pass |
| Pseudo-terminal | Run through `script`, so stdin/stdout are a TTY | 30 / 30 pass |
| `HOME` containing spaces | `/tmp/my home dir` | 30 / 30 pass (after one fix, see below) |
| Parallel stress | All 30 lessons run **6 at a time, twice** (different `HOME`s, random ports) | no failures, no leftovers |
| Repeats of timing-based lessons | Lesson 27 (watcher) five times in a row, Lesson 29 and 30 (browser) three times each | no failures |
| `shellcheck -S warning` on every `Code.sh` | Warnings and errors | none |
| `bash -n` / `ruff check` on every script | Syntax and lint | clean |
| Determinism | `Code.md` output blocks were regenerated twice from the final scripts; the second pass changed nothing | stable |
| Self-checks inside lessons | PASS/FAIL checks in every lesson from 12 on, e.g. exact-match editor (9 checks), testbench (all 11 designed statuses, original project untouched), organizer undo (fingerprint equal), restore tests, snapshot hard links, 18 screenshots with exact pixel sizes | all PASS |
| Browser lessons without a bundled browser | `PLAYWRIGHT_BROWSERS_PATH=/nonexistent`: the launcher fell back to the system Chrome. A mock whose every launch fails produced the "tried X, Y, Z, here is the fix" message | pass |
| Exercise answers | About 40 of the checkable answers in `Resources.md` were executed | all correct |
| Markdown structure | 5 files per lesson, balanced code fences, required sections, no unfilled placeholders | OK |

`Code.md` in every lesson contains the **real captured output** of that lesson's `Code.sh` (home folder shown as `~`). Versions and machine-specific lines in your run will differ.

## Not tested (be aware)
- **macOS, Windows, WSL1, BSD.** Linux only. Lessons 18, 21, 22, 25, 27 need POSIX features and print `skipped` when `os.killpg`, `pty` or `fcntl` are missing, but that path was only simulated, not run on those systems.
- **Firefox and WebKit.** Only Chromium (and Chrome) were driven.
- **Other Python versions.** Only 3.12 was run. Scripts check for 3.11+ and skip politely on older versions, but 3.11 itself was not run.
- **Other tool and library versions.** `ruff` flags, Playwright behaviour and Pillow features change between releases. The lessons say so where it matters.
- **`mawk` vs `gawk`** is exercised in Lesson 22 (they really differ: `length("héllo")` is 5 vs 6, and `gensub` exists only in gawk).

## Mistakes found while testing, and fixed
Writing the lessons and running them caught real errors. They are listed because the habit matters more than the fix.

| Lesson | What went wrong | Fix |
|---|---|---|
| 6 | `rg pattern` with no path found nothing in a script (it read stdin) | Pass a path; the trap is taught |
| 7, 8, 26 | `json.tool` or a Python tool piped into `head` could die on the closed pipe (a **flaky** failure that appeared only in a later test run) | Write to a file first, or turn `pipefail` off in a subshell. Every remaining `\| head` in the course was hardened the same way |
| 7 | A doc claimed `ast.literal_eval("1 + 2")` works. It does not | Checked, corrected |
| 9 | A doc claimed a wrong "good" commit gives an error. Bisect actually blames the commit after it | Tested, rewrote |
| 10, 17 | A heredoc inside a heredoc ended early (the Lesson 1 gotcha, hit while building) | Different outer delimiter |
| 13 | The "conflicting patch" demo had already been patched by the previous step | Made the conflict real |
| 15 | The sample script never called `main()`, so "run it" proved nothing | Added a `__main__` guard |
| 16 | The shrunk input exposed a **second** bug | Kept it, made it part of the lesson |
| 17 | `argparse.REMAINDER` swallowed options | Split at `--` by hand |
| 18 | A killed grandchild looked "alive" (zombie) | Zombie-aware check, plus a negative control |
| 19 | The first "failing" tests did not fail | Added two genuine bugs |
| 21 | On timeout only the child was killed, not what it started | `killpg` |
| 21 | `pexpect`'s `before` held only the text since the previous prompt | Collected it at the right moment |
| 24 | A zip in the sample data stored the current time, so the "identical folder" fingerprint changed every run | Fixed timestamp in the sample |
| 25 | Assumed `tar` exists | Guarded, with a message |
| 26 | A claim that float rounding gives `6.27` for `6.275` was wrong. (`10.10 + 20.20` really is `30.299999999999997`) | Replaced with the verified example |
| 27 | A preview-only watcher slept for its whole duration after printing | Stops at once |
| 28 | A check assumed exactly one launch failure, but a machine with several fallbacks records more | Check `>= 1`; added the mock for "nothing works" |
| 29 | The brittle-selector demo expected "finds nothing". It actually **found a different button** | Rewrote the lesson around the worse failure |
| 30 | An element screenshot was one pixel taller than its box (fractional position); the Bash step assumed screenshots existed | Tolerance of 1 px, explained; the step is guarded |
| 20-30 | Level labels were wrong in several lessons (Level 4 runs to Lesson 23, Level 5 is 24-27, Level 6 starts at 28) | Corrected to match the roadmap |

# Part B: Lessons 31-50

## Environment
Ubuntu 24.04 container, Bash 5.2.21, Python 3.12.3, Node 22.23.4, ruff 0.17.4, mypy 2.4.1, pytest 9.2.0, pytest-playwright 0.10.0 with Chromium (Playwright's bundled build), Pillow, PyYAML 6.0.3, fastapi 0.162.0 + httpx 0.28.1, build 1.6.1, setuptools 68.1.2, wheel 0.42.0, watchdog 6.0.0, the official `anthropic` SDK 2.7.0, axe-core 4.14.0 (installed once with npm for Lesson 34), curl 8.5.0, git, `systemd-analyze` (no running systemd). **Not installed:** Docker, shellcheck (this session), jq, hyperfine, py-spy, GNU `time`, `column`, Firefox, WebKit, pre-commit, actionlint, Lighthouse. No lesson needs network access while it runs (the one opt-in exception is `python3 lesson-46/Code.py probe`, a keyless request).

## Results (all 20 lessons)
| Test run | What it checked | Result |
|---|---|---|
| Plain run | Every `Code.sh` exits 0, prints its output, leaves no demo folder | 20 / 20 pass; **368 PASS checks** printed, 0 FAIL |
| Minimal environment | An empty virtual environment first on `PATH`: no `playwright`, `Pillow`, `pytest`, `PyYAML`, `anthropic`, `mypy`, `build`, `watchdog`, `ruff` module (system `node`, `git`, `curl` stayed). Lesson 39 was also run with `node`/`npm` removed from `PATH` | 20 / 20 exit 0; each optional step printed `skipped` with the install command |
| `PYBASH_PRACTICE` containing spaces | `/tmp/my practice dir` | 20 / 20 pass (after two fixes, see below); no leftovers |
| Parallel stress | All 20 run **5 at a time** with different practice folders and random ports | no failures, no leftover demo folders, no stray processes |
| Determinism | Every lesson's `Code.sh` run twice: output compared byte for byte (machine-specific numbers are never printed; timings are compared only as ratios with large margins) | identical for all 20. Many lessons were run 3-8 times while fixing flakiness (34, 35, 36, 43, 45, 47, 48, 44: 8 runs) |
| Helper processes | After every parallel run and after each lesson that starts servers or daemons | none left running (after one fix to Lessons 48 and 49) |
| `bash -n` and `ruff check` | Every `Code.sh` and `Code.py` of Lessons 31-50 | clean |
| Secret scan | The Lesson 42 scanner over every file of Lessons 31-50 | clean; every fake credential is built from pieces or marked `allowlist secret`; one harmless high-entropy hit is a file path inside a `Code.md` |
| Self-checks inside lessons | PASS/FAIL checks in every lesson, for example: 8 baselines, 725% bundle growth flagged, 13 hostile tool calls refused with nothing changed on disk (SHA-256 manifests compared by Bash), 6 agent scenarios, signature tampering and replay refused, the zipapp exit-code trap, a wheel installed into a clean venv with no network | all PASS |
| Optional real tools | axe-core 4.14.0 run once (Lesson 34); the official Anthropic SDK 2.7.0 pointed at the Lesson 46 mock parsed plain and streaming answers; `python3 -m venv` + `pip install --no-index` of wheels (Lessons 37, 44, 50); `pytest-playwright` traces, screenshots and video (Lesson 32) | as described in the lessons |
| Exercise answers and experiment claims | About 20 were executed (for example: contrast of `#0645ad` = 8.53; `defer` vs blocking script first paint; cron `29 Feb` returning `[]`; `tools/__init__.py` missing leaves 5 of 6 files in the wheel; SDK retries counting 3 requests; `max_pages` placement in TOML). The rest are reasoned and marked as exercises | all executed ones correct (several answers were corrected after running them, see below) |
| Markdown structure | 5 files per lesson, required sections, no leftover placeholders. (A few heuristics flagged false alarms: project lessons say "What you will build", and a diff's `@@ ... @@` markers are not placeholders) | OK |

`Code.md` in every lesson contains the **real captured output** of that lesson's `Code.sh` (home folder shown as `~`). Some lines depend on your machine (tool versions, whether an optional tool is installed).

## Not tested on the real thing (be aware)
| Not run | Lessons | What was done instead |
|---|---|---|
| **Docker** builds, containers, `docker compose` | 41, 47, 48, 50 | Files generated and linted statically |
| **GitHub Actions** workflows | 41, 44, 50 | Generated, linted, parsed as YAML. Action versions (`checkout@v7`, `setup-python@v7`, `upload-artifact@v7`) taken from the official releases pages on 2026-11-08 |
| A **real server** deploy over SSH/rsync; **systemd** units | 41, 43 | Local folder deploy; remote commands printed only; unit files linted. `systemd-analyze verify` exists in the sandbox but accepted a bad unit (no running systemd), so it was not relied on |
| **Real model calls** | 46, 47, 48 | Local scripted servers following the documented shapes (checked against platform.claude.com on 2026-11-09 and against the official SDK 2.7.0). The only real request was one keyless call that returned a genuine 401 |
| A **real SMTP** server (TLS, login) | 49 | A local SMTP stub; `curl` and `smtplib` against it |
| **Firefox, WebKit** | 35 | Only Chromium; the others are skipped cleanly |
| **Lighthouse, hyperfine, py-spy, gitleaks, pip-audit, npm audit, pre-commit, actionlint, jq, GNU time, shellcheck (this session)** | 34, 40, 42, 44, 45, 46, 49 | Detected and named as skipped; for `jq` the lessons use a Python fallback |
| **macOS, Windows, BSD** | all | Scripts degrade where they know to (no `flock`, `timeout`, `column`, bash 3.2 without `EPOCHREALTIME`) but ran on Linux only |
| **Python 3.11 and 3.13** | all | Only 3.12 was run; scripts check for 3.11+ |
| **Other versions** of Playwright, ruff, mypy, Node, curl, SQLite, the Anthropic API | all | API shapes and versions change: the lessons name the date they were checked and say to re-check |

## Mistakes found while building and testing Lessons 31-50, and fixed
They are listed because the habit matters more than the fix. Most were found by running the code, a few by comparing my memory with the official documentation.

| Lesson | What went wrong | Fix |
|---|---|---|
| 31 | A heredoc inside a heredoc ended early and **truncated a lesson file** (the Lesson 1 gotcha, again) | Rewrote the file with a different delimiter / the file tool |
| 31, 36 | A masked clock changed width between shots (`999` → `1000`), leaving 0.002% differences | Masks hide content, not layout: the masked box now has a fixed size; taught in 36 |
| 32 | `-k "login and not wrong"` selected 3 tests, not 1 | Selected by exact test name; the check now also expects "8 deselected" |
| 33, 34, 40, 43, 45 | Output lines contained pids, ports, millisecond values or profiler order, so output changed from run to run | Print only deterministic facts (booleans, ratios with large margins, the top profile entry) |
| 34 | Two claims were wrong until measured: a `defer` script does **not** delay first paint (DOMContentLoaded and load still wait), and `#0645ad` contrast is 8.53, not 7.9. axe-core did **not** report a placeholder-only input, which my own check did | Measured and rewritten; "run two tools" is now the lesson |
| 35 | The grid legend letters did not match the code | Aligned |
| 36 | `pgrep -f 'sleep 30'` matched the test harness's own command line; fixing a dead link **changed the page's screenshots** (a correct result, but a wrong expectation); the first build took 70 s | Anchored `pgrep`; the scenario now accepts the visual change as a second step; one browser launch and `networkidle` only once (33 s) |
| 36 | A `max_pages` line appended **after** `[viewports]` in TOML became a viewport entry | New validation with a clear message; taught as a TOML gotcha |
| 38 | `python3 -m sqlite3` runs one statement per call and prints Python tuples, unlike the `sqlite3` program | Separate calls and normalised output |
| 39 | A path regex used `\S`, so a **folder name with a space** broke syntax-error parsing (found by the spaces-in-path run) | `.+?` |
| 40 | `curl --retry` with `-o /dev/null` fails with exit 23 in curl 8.5; my mean (29.5 ms) was an arithmetic error (19.5); the default listen backlog (5) drops connections under a load test | Write to a real file; corrected; backlog raised and taught |
| 41 | My notes had `setup-python` one major version behind (v6; the official page says v7); `wc -l ... \| head -3` was a **SIGPIPE flake** under `pipefail`; compose service detection mistook `volumes` for services | Re-checked the releases pages; removed the `head`; scoped detection to `services:` |
| 42 | The password regex missed `DB_PASSWORD` (underscore is a word character), double-reported tokens, flagged function calls; my entropy claims were wrong (an English sentence scores 4.3); query values were not URL-encoded (failed with spaces in the path) | Rewrote the rule, measured entropy on 200 tokens, quoted query values |
| 43 | `systemd-analyze verify` looked usable but accepted a unit with a relative `ExecStart`; `timeout` is missing on macOS | Said so in the lesson; guarded |
| 44 | `which mypy` found another Python's copy, so the gate **failed instead of skipping** in the minimal environment; mypy's cache returned a **stale verdict** when a same-length edit was reverted within one second (4 of 6 runs); a ruff config in a parent folder changed results | Check the module for the running Python; `--no-incremental`; rules written into `pyproject.toml`; all three taught |
| 45 | bash 5.2 **ignores `PS4` from the environment**; my expected line number was off by one; a profile's second and third entries vary | `BASH_ENV` file; corrected; print only the top entry |
| 46 | From memory I would have taught `x-api-key` and version `2023-06-01`. The official docs say **Bearer** auth and `2026-10-21` (which **removes** `temperature`, `top_p`, `top_k`); the official SDK, pointed at my mock, showed its real headers; some claims (a 128 MB limit, "browsers are refused") could not be backed by the docs I read | Rewrote the lesson around the docs, added the SDK check and the one-off real keyless probe, removed unverified claims |
| 47 | An orphan-process check matched the test harness's own command line | Match the process's real command |
| 48 | A diff-building expression was wrong; **helper servers were left running** because `$!` held a subshell's PID when the job was started through a shell function (found by a `pgrep` after the run) | Fixed; start servers directly; documented in 48 and 49 |
| 49 | Missing `column` program; a Markdown separator-row check off by a space | `awk` table; corrected |
| 50 | `nargs=argparse.REMAINDER` rejected `forge map --help`; **a zipapp built with a plain `main` exits 0 on failure** (the return value is discarded); `forge agent --help` would have made the agent treat `--help` as a folder to create; a missing `tools/__init__.py` shrinks the wheel | Dispatch before argparse; entry point `run()` calls `sys.exit`; guarded first arguments; each one has a test |
| 41, 46 | Level names were wrong (Level 8 is Production Engineering from Lesson 42; Level 9 starts at 46) | Corrected to the roadmap |
