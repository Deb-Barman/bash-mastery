# Lesson 45 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **2 seconds**. Safe: everything happens in `~/bash-practice/lesson45-demo`, deleted at the end; nothing is installed or pushed. **`bats`** and **`shellcheck`** are run for real if installed (`sudo apt install bats shellcheck`); `shfmt`, `make`, and PyYAML are optional. Each part is skipped with a clear message when its tool is missing.

---

## The project under test: `calc`

| File | Content |
|------|---------|
| `lib/calc.sh` | `calc::is_int`, `calc::add`, `calc::sub`, `calc::div` (returns status **2** and writes an error to stderr on division by zero), `calc::fetch_rate` (calls `curl`), `calc::log_history` (appends to `$CALC_HISTORY`). Its first line is `# shellcheck shell=bash` because a library has no shebang |
| `bin/calc` | the CLI: `add`, `sub`, `div`, `--version`, `--help`; validates integers; exit status **2** for usage errors |
| `tests/calc.bats` | 13 tests |
| `tests/broken.bats` | one passing and one **deliberately failing** test |

The CLI follows the rules of Lesson 43: a `main` function, `return` instead of `exit` inside it, and the library loaded from `ROOT`.

---

## Part 1

`find calc -type f` shows the two source files; `calc add 2 3` prints `5`; `calc div 1 0` exits with `2`.

---

## Part 2: bats

| Check | Result |
|-------|--------|
| suite exit status | `0`: all pass |
| TAP plan line | `1..13` |
| passed / failed | `13` / `0` |
| the skipped test | `network test (skipped in CI) # skip needs the real network` (counted as `ok`) |
| the first TAP lines | `ok 1 add: two positive numbers` ... |

The 13 tests cover: `add`, `sub` (a negative result), `div` truncation, the division-by-zero error (status **and** message), `is_int` on `-5` and `12abc`, the CLI sum, usage with no arguments (status 2, first line starts with `usage:`), non-integer input, `--version`, history written into `$BATS_TEST_TMPDIR`, a missing `CALC_HISTORY`, the **mocked `curl`**, and the skipped network test.

**The failing suite** (`broken.bats`): `bats` exits with **1**, and the report shows `ok 1 this one passes`, then `not ok 2 this one fails on purpose` followed by the failing assertion `[ "$output" = "3" ]`. In CI that non-zero status turns the job red.

`bats --filter 'CLI:'` runs only the four tests whose names contain `CLI:` (names are the way to select tests). `--timing` adds a duration to every test.

### The mocked `curl` test, step by step

1. create `$BATS_TEST_TMPDIR/bin/curl`, a script that **records its arguments** into `$CURL_LOG` and prints canned JSON
2. `chmod +x` it and put that folder **first** on `PATH`
3. `run calc::fetch_rate EUR` calls what it believes is the real `curl`
4. assert the parsed result (`1.25`) **and** that the right URL was requested

No network is used, the test is fast, and it is deterministic.

---

## Part 3: the do-it-yourself harness

`tiny_test.sh` is the same idea in about 25 lines: two assertion functions (`assert_eq`, `assert_status`) that print `ok`/`FAIL` and count, and a final `(( fail == 0 ))` so the **script's exit status is the verdict**. It runs five checks; the last one is a **deliberately wrong expectation** (`1+1` should be `3`), so the output ends `FAIL - a deliberately wrong expectation (got '2', want '3')`, `passed=4 failed=1`, and the exit status is `1`.

---

## Part 4: shellcheck

- the project itself: **0 files with warnings** (`-S warning` hides info-level style notes)
- `bad.sh` is a careless script with ten problems; the check lists the **distinct rule codes** found (such as `SC2086` unquoted variable, `SC2164` `cd` without a guard, `SC2168` `local` outside a function, `SC2035`, `SC2115`, `SC2034`, `SC2154`) and prints the lines for some of them
- `-S error` leaves just the one real **error**; `shellcheck` exits non-zero when it finds anything (a CI gate)
- a file with `# shellcheck disable=SC2086   # intentional ...` is **clean**: documented exceptions are fine
- `shfmt` is optional; if present, it shows the diff for badly formatted code

---

## Part 5: automation files

The script writes a `Makefile`, a GitHub Actions workflow `ci.yml`, and a `.pre-commit-config.yaml`:

- `make -n check` (a **dry run**) prints `shellcheck ...` then `bats tests`; `make -s lint` really runs shellcheck and passes
- the workflow is loaded with PyYAML: one job `test` with 4 steps; the pre-commit config lists the hooks `shellcheck` and `shfmt`
- the last line shows the **YAML trap**: a parser following YAML 1.1 reads the key `on` as the boolean `True` (GitHub's own parser handles `on:` correctly, but your tools may not)

---

## 🧪 Experiments

1. Add a test that `calc add 1` (missing argument) fails, then fix the CLI if it does not.
2. Break `calc::div` (change `return 2` to `return 1`) and watch which tests fail and how the report names them.
3. Write a PATH stub for `date` that always prints a fixed day and use it to test a function that stamps the history lines.
4. Run `bats --jobs 4 tests` and `bats --tap` and compare the output.
5. Add `bats-assert` and rewrite two tests with `assert_output` and `assert_success`.
6. Add a deliberate `SC2155` mistake to `lib/calc.sh` and see `make lint` fail.
7. Add a matrix with `macos-latest` to `ci.yml` and think about what could differ (Bash 3.2, BSD `sed`).
8. 🐍 Write the same tests in pytest with `subprocess.run` and compare the amount of code.

---

## ✅ New words in this file

`bats` `@test` `run` `$status` `$output` `$lines` `setup` `teardown` `$BATS_TEST_TMPDIR` `$BATS_TEST_DIRNAME` `skip` `load` `--tap` `--filter` `--jobs` `--timing` `run --separate-stderr` · TAP · mock / stub · `PATH` stub · `shellcheck -S -f gcc -x` `# shellcheck disable=` `shell=bash` · `SC2086 SC2155 SC2164 SC2148 SC1091` · `shfmt -i 4 -d -w` · `bash -n` · `Makefile` `.PHONY` `make -n` · GitHub Actions `on` `jobs` `steps` `uses` `run` · `pre-commit` · `.shellcheckrc`
