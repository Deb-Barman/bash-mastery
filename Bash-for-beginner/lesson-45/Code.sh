#!/usr/bin/env bash
# ==========================================================
# Lesson 45 - Code.sh
# Topic : testing and CI for Bash: a small library + CLI, tests
#         written for bats (setup/teardown, run, $status, $output,
#         temp dirs, skip, mocking a command with a PATH stub),
#         a do-it-yourself harness, shellcheck, shfmt, a Makefile,
#         a GitHub Actions workflow and a pre-commit config
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson45-demo and
#         cleans up after itself. Nothing is installed or pushed.
# Needs : Bash 4.3+. bats and shellcheck are used if installed
#         (apt install bats shellcheck); each part is skipped
#         politely when its tool is missing.
# ==========================================================

DEMO="$HOME/bash-practice/lesson45-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

export LC_ALL=C
have() { command -v "$1" > /dev/null 2>&1; }
check() { printf '   %-54s -> %s\n' "$1" "$2"; }
yesno() { if "$@" > /dev/null 2>&1; then echo yes; else echo no; fi; }

# ==========================================================
# The code under test: a tiny calculator
# ==========================================================
mkdir -p calc/bin calc/lib calc/tests
cd calc || exit 1

cat > lib/calc.sh << 'EOF'
# shellcheck shell=bash
# lib/calc.sh : arithmetic helpers (source me)
[[ -n ${_CALC_LOADED:-} ]] && return 0
_CALC_LOADED=1

calc::is_int() { [[ ${1:-} =~ ^-?[0-9]+$ ]]; }

calc::add() { echo $(( $1 + $2 )); }
calc::sub() { echo $(( $1 - $2 )); }

calc::div() {
    if (( $2 == 0 )); then
        echo "error: division by zero" >&2
        return 2
    fi
    echo $(( $1 / $2 ))
}

# calc::fetch_rate CURRENCY : asks a web service (uses curl, so tests must mock it)
calc::fetch_rate() {
    curl -fsS "https://rates.example.com/v1/$1" | sed -n 's/.*"rate":\([0-9.]*\).*/\1/p'
}

# calc::log_history LINE : append to $CALC_HISTORY
calc::log_history() { printf '%s\n' "$1" >> "${CALC_HISTORY:?CALC_HISTORY is not set}"; }
EOF

cat > bin/calc << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
source "$ROOT/lib/calc.sh"

usage() { echo "usage: calc add|sub|div A B" >&2; }

main() {
    case ${1:-} in
        --version) echo "calc 1.0.0"; return 0 ;;
        -h|--help) usage; return 0 ;;
        add|sub|div) ;;
        *) usage; return 2 ;;
    esac
    local op=$1 a=${2:-} b=${3:-}
    calc::is_int "$a" && calc::is_int "$b" || { echo "error: integers required" >&2; return 2; }
    local result
    result=$("calc::$op" "$a" "$b") || return $?
    echo "$result"
    [[ -n ${CALC_HISTORY:-} ]] && calc::log_history "$op $a $b = $result"
    return 0
}
main "$@"
EOF
chmod +x bin/calc
cd "$DEMO" || exit 1

# ==========================================================
echo "== Part 1: the code under test =="
check 'library and CLI exist' "$(find calc -type f | sort | tr '\n' ' ')"
check 'try it: calc add 2 3' "$(calc/bin/calc add 2 3)"
check 'try it: calc div 1 0 (exit status)' "$(calc/bin/calc div 1 0 2> /dev/null; echo $?)"
echo ""

# ==========================================================
# The bats test file
# ==========================================================
cat > calc/tests/calc.bats << 'EOF'
#!/usr/bin/env bats
# tests/calc.bats

setup() {
    ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    source "$ROOT/lib/calc.sh"            # load the library, do not run the CLI
    CALC="$ROOT/bin/calc"
}

@test "add: two positive numbers" {
    run calc::add 2 3
    [ "$status" -eq 0 ]
    [ "$output" = "5" ]
}

@test "sub: a negative result" {
    run calc::sub 3 10
    [ "$status" -eq 0 ]
    [ "$output" = "-7" ]
}

@test "div: integer division truncates" {
    run calc::div 7 2
    [ "$output" = "3" ]
}

@test "div: division by zero fails with status 2 and a message" {
    run calc::div 5 0
    [ "$status" -eq 2 ]
    [[ $output == *"division by zero"* ]]
}

@test "is_int accepts -5 and rejects 12abc" {
    calc::is_int -5
    run calc::is_int 12abc
    [ "$status" -eq 1 ]
}

@test "CLI: add prints the sum" {
    run "$CALC" add 20 22
    [ "$status" -eq 0 ]
    [ "$output" = "42" ]
}

@test "CLI: no arguments prints usage and exits 2" {
    run "$CALC"
    [ "$status" -eq 2 ]
    [[ ${lines[0]} == usage:* ]]
}

@test "CLI: non-integer input is rejected" {
    run "$CALC" add 1 x
    [ "$status" -eq 2 ]
    [[ $output == *"integers required"* ]]
}

@test "CLI: --version" {
    run "$CALC" --version
    [ "$output" = "calc 1.0.0" ]
}

@test "history: writes to a private temp folder" {
    export CALC_HISTORY="$BATS_TEST_TMPDIR/history.txt"
    run "$CALC" sub 9 4
    [ "$status" -eq 0 ]
    [ "$(cat "$CALC_HISTORY")" = "sub 9 4 = 5" ]
}

@test "history: missing CALC_HISTORY is an error for the logger" {
    unset CALC_HISTORY
    run calc::log_history "x"
    [ "$status" -ne 0 ]
}

@test "fetch_rate: parses the answer of a MOCKED curl" {
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    cat > "$BATS_TEST_TMPDIR/bin/curl" << 'STUB'
#!/usr/bin/env bash
echo "$*" >> "${CURL_LOG:?}"
echo '{"currency":"EUR","rate":1.25}'
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/curl"
    export CURL_LOG="$BATS_TEST_TMPDIR/curl.log"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    run calc::fetch_rate EUR
    [ "$status" -eq 0 ]
    [ "$output" = "1.25" ]
    grep -q 'rates.example.com/v1/EUR' "$CURL_LOG"       # the right URL was requested
}

@test "network test (skipped in CI)" {
    skip "needs the real network"
    run curl -fsS https://rates.example.com/v1/EUR
}
EOF

# the same tests, but deliberately failing, to show what a failure looks like
cat > calc/tests/broken.bats << 'EOF'
#!/usr/bin/env bats
setup() { source "$BATS_TEST_DIRNAME/../lib/calc.sh"; }

@test "this one passes" {
    run calc::add 1 1
    [ "$output" = "2" ]
}

@test "this one fails on purpose" {
    run calc::add 1 1
    [ "$output" = "3" ]
}
EOF

# ==========================================================
echo "== Part 2: bats =="
if have bats; then
    check 'bats version' "$(bats --version)"
    bats --tap calc/tests/calc.bats > tap.out 2>&1; rc=$?
    check 'exit status of the whole suite (0 = all pass)' "$rc"
    check 'TAP plan line' "$(head -1 tap.out)"
    check 'tests that passed' "$(grep -c '^ok ' tap.out)"
    check 'tests that failed' "$(grep -c '^not ok ' tap.out)"
    check 'a skipped test is reported as' "$(grep '# skip' tap.out | sed -E 's/^ok [0-9]+ //')"
    echo "   first lines of the TAP report:"
    sed -n '2,5p' tap.out | sed 's/^/      /'
    bats calc/tests/broken.bats > broken.out 2>&1; rc=$?
    check 'failing suite: exit status (non-zero fails CI)' "$rc"
    echo "   what a failure looks like:"
    grep -E '^(not ok|ok|#)' broken.out | sed 's/(in test file[^)]*)//' | sed 's/^/      /' | head -6
    check 'run only tests matching a name: --filter' "$(bats --filter 'CLI:' calc/tests/calc.bats --tap | grep -c '^ok ')"
    check 'timing and pretty output exist too (--timing)' "$(yesno bats --timing calc/tests/calc.bats)"
else
    echo "   (bats is not installed: sudo apt install bats, or brew install bats-core)"
fi
echo ""

# ==========================================================
echo "== Part 3: a do-it-yourself harness (no bats needed) =="
cat > tiny_test.sh << 'EOF'
#!/usr/bin/env bash
# tiny_test.sh : ~25 lines that do the core job of a test framework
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
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/calc" && pwd)
source "$ROOT/lib/calc.sh"

assert_eq "$(calc::add 2 3)" 5 "add 2 3"
assert_eq "$(calc::sub 3 10)" -7 "sub 3 10"
assert_status 2 "div by zero fails with 2" calc::div 5 0
assert_status 0 "CLI --version works" "$ROOT/bin/calc" --version
assert_eq "$(calc::add 1 1)" 3 "a deliberately wrong expectation"

echo "passed=$pass failed=$fail"
(( fail == 0 ))
EOF
chmod +x tiny_test.sh
./tiny_test.sh > tiny.out; rc=$?
cat tiny.out | sed 's/^/   /'
check 'the harness exit status (1 because one test fails)' "$rc"
echo ""

# ==========================================================
echo "== Part 4: shellcheck =="
cat > bad.sh << 'EOF'
#!/bin/bash
files=$(ls *.txt)
for f in $files; do
    echo $f
    cat $f | grep foo
done
rm -rf $DIR/
cd /tmp
local x=1
[ $a == "yes" ]
EOF
if have shellcheck; then
    check 'shellcheck on the project (no warnings expected)' "$(shellcheck -S warning calc/bin/calc calc/lib/calc.sh 2>&1 | grep -c '^In ') files with warnings"
    shellcheck -f gcc bad.sh > sc.out 2>&1
    check 'shellcheck on a careless script: findings' "$(wc -l < sc.out | tr -d ' ')"
    check 'distinct rule codes found' "$(grep -o 'SC[0-9]*' sc.out | sort -u | tr '\n' ' ')"
    echo "   a few of them:"
    grep -E 'SC2086|SC2012|SC2164|SC2162|SC2148|SC2155|SC2013|SC2039' sc.out | sed -E 's/^[^:]*:([0-9]+):[0-9]+: /      line \1: /' | head -4
    check 'severity filter: only errors' "$(shellcheck -S error -f gcc bad.sh 2>&1 | wc -l | tr -d ' ') finding(s)"
    check 'exit status is non-zero when there are findings' "$(shellcheck bad.sh > /dev/null 2>&1; echo $?)"
    printf '#!/usr/bin/env bash\n# shellcheck disable=SC2086   # intentional: word splitting wanted\nx="a b"\necho $x\n' > ok_disable.sh
    check 'a documented "disable" comment silences one rule' "$(shellcheck ok_disable.sh && echo clean)"
else
    echo "   (shellcheck is not installed: sudo apt install shellcheck)"
fi
if have shfmt; then
    check 'shfmt -d prints a diff for badly formatted code' "$(printf 'if true;then\necho hi\nfi\n' | shfmt -d 2> /dev/null | grep -c '^[-+]') changed lines"
else
    echo "   (shfmt not installed: it is the formatter; use 'shfmt -i 4 -d file' in CI)"
fi
echo ""

# ==========================================================
echo "== Part 5: automation files =="
cat > calc/Makefile << 'EOF'
.PHONY: test lint fmt check
test:                      ## run the tests
	bats tests
lint:                      ## static analysis
	shellcheck -S warning bin/calc lib/*.sh
fmt:                       ## check formatting (no changes)
	shfmt -i 4 -d bin lib
check: lint test           ## everything CI runs
EOF
mkdir -p calc/.github/workflows
cat > calc/.github/workflows/ci.yml << 'EOF'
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
EOF
cat > calc/.pre-commit-config.yaml << 'EOF'
repos:
  - repo: https://github.com/shellcheck-py/shellcheck-py
    rev: v0.10.0.1
    hooks:
      - id: shellcheck
        args: [--severity=warning]
  - repo: https://github.com/scop/pre-commit-shfmt
    rev: v3.8.0-1
    hooks:
      - id: shfmt
        args: [-i, "4"]
EOF
if have make; then
    check 'make -n check (dry run: shows the commands)' "$(cd calc && make -n check | head -2 | tr '\n' ';' | cut -c1-70)"
    check 'make lint really runs shellcheck' "$(cd calc && make -s lint > /dev/null 2>&1 && echo 'lint passed' || echo 'lint failed or shellcheck missing')"
fi
if python3 -c 'import yaml' 2> /dev/null; then
    check 'ci.yml is valid YAML with a "test" job' "$(python3 -c 'import yaml; d = yaml.safe_load(open("calc/.github/workflows/ci.yml")); print(list(d["jobs"]), len(d["jobs"]["test"]["steps"]), "steps")')"
    check 'pre-commit config lists' "$(python3 -c 'import yaml; d = yaml.safe_load(open("calc/.pre-commit-config.yaml")); print([h["id"] for r in d["repos"] for h in r["hooks"]])')"
    check 'YAML trap: unquoted "on" becomes the boolean True' "$(python3 -c 'import yaml; print(list(yaml.safe_load("on: push").keys()))')"
else
    echo "   (python3 + PyYAML not available: skipping the YAML validity checks)"
fi
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
