# Lesson 45 — Testing & CI

**Level 10 · Engineering · Time: ~85 minutes**

---

## 🎯 What you will learn

- Why Bash code needs **automated tests**, and how to make code **testable**
- **`bats`**: `@test`, `run`, `$status`, `$output`, `$lines`, `setup`/`teardown`, temp folders, `skip`, filters, TAP output
- **Mocking**: replacing `curl`, `date`, `docker`... with stubs on `PATH`, and recording calls
- A **do-it-yourself harness** in 25 lines
- **`shellcheck`** (static analysis) and **`shfmt`** (formatting)
- A **Makefile**, a **GitHub Actions** workflow, and **`pre-commit`**
- A testing strategy: what to test, what to mock, what not to test

> Bash has no compiler to catch mistakes, so **tests and static analysis are your compiler**. A script that is tested and linted is the difference between "it worked on my machine" and software you can hand to a team.

---

## 1. Make code testable

You can test only what you can **call**. That is why Lesson 43 insisted on:

| Design rule | Why tests need it |
|-------------|-------------------|
| logic in **functions**, a thin `bin/` | tests `source` the library and call functions directly |
| libraries **return**, never `exit` | an `exit` in a function kills the test runner |
| **main guard** (`[[ ${BASH_SOURCE[0]} == "$0" ]] && main "$@"`) | `source`-ing a script must not run it |
| inputs through **arguments and environment**, results via **stdout and status** | easy to assert |
| side effects (files, network, time) behind **small functions** or **configurable paths** | easy to replace or redirect to a temp folder |

---

## 2. `bats`: the Bash Automated Testing System

Install: `sudo apt install bats` or `brew install bats-core` (more helpers: `bats-assert`, `bats-support`, `bats-file`). A test file ends in `.bats`:

```bash
#!/usr/bin/env bats

setup() {                                   # runs before EACH test
    ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    source "$ROOT/lib/calc.sh"
}

@test "add: two positive numbers" {
    run calc::add 2 3                       # run captures status and output without failing the test
    [ "$status" -eq 0 ]
    [ "$output" = "5" ]
}

@test "div: division by zero fails with status 2 and a message" {
    run calc::div 5 0
    [ "$status" -eq 2 ]
    [[ $output == *"division by zero"* ]]
}
```

| Piece | Meaning |
|-------|---------|
| `@test "name" { ... }` | one test; it **fails if any command returns non-zero** (bats runs it with `set -e`-like checking) |
| `run CMD ARGS` | runs the command, **never fails itself**, and sets `$status`, `$output` (stdout **and** stderr), and the array `$lines` |
| `run --separate-stderr CMD` | keeps stderr in `$stderr` / `${stderr_lines[@]}` (bats 1.5+) |
| `[ "$status" -eq 0 ]` `[ "$output" = x ]` `[[ $output == *x* ]]` | assertions: plain shell tests |
| `${lines[0]}` | the first line of output |
| `setup` / `teardown` | before / after each test (`setup_file` / `teardown_file`: once per file) |
| `$BATS_TEST_TMPDIR` | a **private temp folder per test**, removed afterwards |
| `$BATS_TEST_DIRNAME` | the folder of the `.bats` file |
| `skip "reason"` | mark as skipped (e.g. needs the network or root) |
| `load helper` | source `helper.bash` from the tests folder |
| `bats tests/` `bats --tap` `bats --filter 'CLI:'` `bats --jobs 4` `bats --timing` | run all / TAP output / by name / in parallel / with times |

**The exit status of `bats` is non-zero when any test fails.** That is all CI needs. Failure output shows the failing line:

```
not ok 2 this one fails on purpose
#   `[ "$output" = "3" ]' failed
```

Tests run in **separate subshells**: a variable set in one test is not visible in the next. That isolation is a feature.

> 🐍 **Python bridge:** `@test` ↔ `def test_x():`, `run` + `$status` ↔ `subprocess.run(...).returncode`, `$BATS_TEST_TMPDIR` ↔ pytest's `tmp_path`, `setup` ↔ a fixture, `skip` ↔ `pytest.skip`, `bats --filter` ↔ `pytest -k`.

---

## 3. Mocking

A test must not hit the real network, read the real clock, or call `docker`. Replace the command with a **stub on `PATH`**:

```bash
@test "fetch_rate parses the answer of a mocked curl" {
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    cat > "$BATS_TEST_TMPDIR/bin/curl" << 'STUB'
#!/usr/bin/env bash
echo "$*" >> "${CURL_LOG:?}"                       # RECORD how it was called
echo '{"currency":"EUR","rate":1.25}'               # canned answer
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/curl"
    export CURL_LOG="$BATS_TEST_TMPDIR/curl.log"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH"               # our stub is found FIRST
    run calc::fetch_rate EUR
    [ "$output" = "1.25" ]
    grep -q 'rates.example.com/v1/EUR' "$CURL_LOG"   # and it was called with the right URL
}
```

| Technique | Use |
|-----------|-----|
| **PATH stub** (above) | replace any external program; record arguments in a file; make it **fail** (`exit 1`) to test error handling |
| **function override** | `curl() { echo canned; }` before calling the code (works for code that calls `curl` by name; `export -f` for subshells) |
| **environment seams** | `DATE_CMD=${DATE_CMD:-date}` or `NOW=${NOW:-$(date +%s)}`: tests set a fixed time |
| **fake data folders** | functions take paths from variables (`CALC_HISTORY`), tests point them at `$BATS_TEST_TMPDIR` |
| **sandbox** | a throw-away `$HOME` (`HOME=$BATS_TEST_TMPDIR`) so tests never touch real config |

Rules: mock at the **boundary** (the external command), assert **what was asked** (arguments) and **what was returned** (output/status), and keep **one real integration test** (skipped by default) for the true command.

---

## 4. A harness in 25 lines

Understanding a framework is easier when you can build the core:

```bash
pass=0 fail=0
assert_eq() {                        # assert_eq ACTUAL EXPECTED NAME
    if [[ $1 == "$2" ]]; then pass=$(( pass + 1 )); echo "ok   - $3"
    else fail=$(( fail + 1 )); echo "FAIL - $3 (got '$1', want '$2')"; fi
}
assert_status() {                    # assert_status EXPECTED NAME CMD...
    local want=$1 name=$2; shift 2
    "$@" > /dev/null 2>&1; local got=$?
    assert_eq "$got" "$want" "$name"
}
source lib/calc.sh
assert_eq "$(calc::add 2 3)" 5 "add 2 3"
assert_status 2 "div by zero fails with 2" calc::div 5 0
echo "passed=$pass failed=$fail"
(( fail == 0 ))                      # the script's own exit status = the verdict
```

Good enough for small projects, and the same ideas (assertions, counters, exit status) sit under `bats`, `shunit2`, and `bashunit`.

---

## 5. Static analysis: `shellcheck`

`shellcheck` reads your script and warns about bugs and bad habits **without running it**. Install: `apt install shellcheck`, `brew install shellcheck`.

```bash
shellcheck script.sh                     # human report
shellcheck -S warning script.sh          # only warning and error (hide info/style)
shellcheck -f gcc script.sh              # file:line:col format for editors and CI
shellcheck -x script.sh                  # follow `source` files
shellcheck bin/* lib/*.sh                # exit status 1 if anything is found
```

Common findings you now understand:

| Code | Meaning | Lesson |
|------|---------|--------|
| **SC2086** | unquoted variable: word splitting and globbing | 25 |
| **SC2046** | unquoted `$(...)` | 25 |
| **SC2155** | `local x=$(cmd)` hides the exit status | 28 |
| **SC2164** | `cd` without `|| exit` | 28 |
| **SC2162** | `read` without `-r` | 27 |
| **SC2012** | parsing `ls` | 33 |
| **SC2006** | backticks instead of `$( )` | 25 |
| **SC2034** | variable assigned but never used | |
| **SC2148** | no shebang: tell shellcheck the shell with `# shellcheck shell=bash` (for libraries) | 43 |
| **SC1091** | cannot follow `source`: use `-x` or `# shellcheck source=path` | |
| **SC2168** | `local` outside a function | 29 |

Silence a rule **only with a reason**, on the line it applies to:

```bash
# shellcheck disable=SC2086   # intentional: word splitting wanted here
echo $flags
```

Put a `.shellcheckrc` in the repository (`shell=bash`, `external-sources=true`, `enable=...`) so editors and CI agree. Run shellcheck in your **editor** (VS Code extension, vim ALE) for instant feedback.

**`shfmt`** formats code consistently: `shfmt -i 4 -d file` shows a diff (use in CI), `shfmt -i 4 -w file` rewrites. Set `-i` (indent), `-ci` (indent switch cases), `-bn` (binary operators at line start) once and stop arguing about style. **`bash -n script`** checks syntax only; **`set -x`** and `PS4` trace execution (Lesson 47).

---

## 6. Automation

### Makefile

```make
.PHONY: test lint fmt check
test:                      ## run the tests
	bats tests
lint:                      ## static analysis
	shellcheck -S warning bin/calc lib/*.sh
fmt:                       ## check formatting
	shfmt -i 4 -d bin lib
check: lint test           ## everything CI runs
```

(Recipe lines start with a **tab**.) `make check` locally and in CI means "the same command everywhere". `make -n` shows what would run.

### GitHub Actions (`.github/workflows/ci.yml`)

```yaml
name: ci
on:
  push:
    branches: [main]
  pull_request:

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install tools
        run: sudo apt-get update && sudo apt-get install -y bats shellcheck
      - name: Lint
        run: shellcheck -S warning bin/calc lib/*.sh
      - name: Test
        run: bats --tap tests
```

A failing step (non-zero exit) fails the job and blocks the pull request. Add a **matrix** to test several operating systems (`runs-on: [ubuntu-latest, macos-latest]`) because macOS has Bash 3.2 and BSD tools: a portable script must pass on both (or declare `bash >= 4`). Cache nothing fancy: shell tests are fast.

### `pre-commit`

```yaml
# .pre-commit-config.yaml
repos:
  - repo: https://github.com/shellcheck-py/shellcheck-py
    rev: v0.10.0.1
    hooks: [{ id: shellcheck, args: [--severity=warning] }]
  - repo: https://github.com/scop/pre-commit-shfmt
    rev: v3.8.0-1
    hooks: [{ id: shfmt, args: [-i, "4"] }]
```

`pip install pre-commit && pre-commit install` runs the linters before every commit (the hook mechanism from Lesson 38) and `pre-commit run --all-files` runs them on everything. CI should run the **same** hooks, because local hooks can be skipped.

> YAML trap: an unquoted `on:` key is parsed by some YAML 1.1 parsers as the boolean `true` (GitHub handles it correctly, but your own tooling may not). Quote strings that look like booleans (`"no"`, `"yes"`, `"on"`).

---

## 7. A testing strategy

| Test this | How |
|-----------|-----|
| **pure functions** (parsing, formatting, math) | direct calls, many cases, including empty input, spaces, unicode, huge values |
| **error paths** | wrong arguments, missing files, a failing mocked command, exit codes |
| **the CLI** | run `bin/app` with `run`: help, version, exit codes, output format |
| **side effects** | in a `$BATS_TEST_TMPDIR` sandbox; assert file contents and permissions |
| **idempotence** | run twice, assert the same state |
| **cleanup** | the trap removes temp files even after a failure |
| **portability** | CI matrix (Linux, macOS), `shellcheck -s sh` for POSIX scripts |

Do **not** test: Bash itself, the tools you call (`sort` works), or private helpers separately when a public function covers them. **Tests should fail for one reason** and have names that read like a sentence. Write a **failing test first** for every bug you fix (a regression test). Measure coverage only if it helps (`kcov` can instrument Bash), but do not chase a number.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| the library calls `exit` | the test process dies | `return` |
| `source` of a script that runs `main` | tests start the program | main guard |
| assertion on `$output` that includes stderr | surprises | `run --separate-stderr` (bats 1.5+) |
| a test passes although a command in the middle failed | only the **last** command was checked | use `run` + explicit checks; bats fails on a non-zero command |
| `[ "$output" = 5 ]` after an unquoted `echo` | compares text | keep quotes |
| forgetting `export` for variables the stub needs | stub sees nothing | `export CURL_LOG=...` |
| stub not executable | `Permission denied` | `chmod +x` |
| `PATH` change leaks into other tests | tests are subshells, so it does **not** leak | fine; but also reset in `teardown` for `setup_file` cases |
| tests touch `$HOME` or `/tmp/fixed-name` | flaky, destructive | `$BATS_TEST_TMPDIR`, a fake `HOME` |
| real network/time in tests | flaky | mocks and fixed clocks |
| mocking too much | tests prove nothing | keep one integration test |
| `shellcheck` ignored in CI | warnings pile up | make it a required job |
| `# shellcheck disable` without a reason | hides real bugs | explain, and scope to one line |
| library has no shebang | SC2148 | `# shellcheck shell=bash` |
| tabs vs spaces in Makefile | `missing separator` | recipe lines start with a tab |
| CI uses a different Bash than your laptop | "works locally" | pin the image, run the matrix |
| flaky parallel tests (`--jobs`) | shared files | one temp folder per test |
| test names too vague | hard to debug | "function: situation: result" |

---

## ✅ Summary

- Design for tests: functions, thin `bin/`, return not exit, a main guard, side effects behind seams
- **bats**: `@test`, `run` → `$status`/`$output`/`$lines`, `setup`/`teardown`, `$BATS_TEST_TMPDIR`, `skip`, `--filter`, `--tap`; a non-zero exit when anything fails
- **Mock** at the boundary: a **PATH stub** that records its arguments and returns canned output; function overrides; fixed clocks and fake `HOME`
- Static analysis: **shellcheck** (`-S warning`, `-x`, `# shellcheck shell=bash`, justified `disable`), **shfmt**, `bash -n`
- Automate with a **Makefile**, a **GitHub Actions** workflow, and **pre-commit**; run the same checks locally and in CI; test on Linux **and** macOS
- Test pure logic, error paths, the CLI, side effects in a sandbox; write a failing test first for each bug

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
