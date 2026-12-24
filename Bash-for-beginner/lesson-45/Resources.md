# Lesson 45 — Resources

## 📋 Cheat Sheet

**bats**

```bash
#!/usr/bin/env bats
setup()    { ROOT=$(cd "$BATS_TEST_DIRNAME/.." && pwd); source "$ROOT/lib/x.sh"; }
teardown() { :; }
@test "name: situation: result" {
    run func arg                      # sets $status  $output  ${lines[@]}
    [ "$status" -eq 0 ]
    [ "$output" = "expected" ]
    [[ $output == *substring* ]]
    [ "${lines[0]}" = "first line" ]
}
@test "needs net" { skip "reason"; }
```

`$BATS_TEST_TMPDIR` (private temp dir) · `$BATS_TEST_DIRNAME` · `setup_file`/`teardown_file` · `load helper` · `run --separate-stderr` → `$stderr` · CLI: `bats tests` · `--tap` · `--filter 'regex'` · `--jobs N` · `--timing` · exit status non-zero on failure

**PATH stub (mock)**

```bash
mkdir -p "$BATS_TEST_TMPDIR/bin"
printf '#!/usr/bin/env bash\necho "$*" >> "$LOG"\necho canned\n' > "$BATS_TEST_TMPDIR/bin/curl"
chmod +x "$BATS_TEST_TMPDIR/bin/curl"; export LOG="$BATS_TEST_TMPDIR/log"; PATH="$BATS_TEST_TMPDIR/bin:$PATH"
```

**shellcheck:** `shellcheck -S warning -x files` · `-f gcc` · `# shellcheck shell=bash` (libraries) · `# shellcheck disable=SC2086  # reason` · `.shellcheckrc` · **SC2086** quote · **SC2155** `local x=$(…)` · **SC2164** `cd` guard · **SC2162** `read -r` · **SC2148** no shebang · **SC1091** source not followed

**shfmt:** `shfmt -i 4 -d file` (diff) · `-w` (write) · **bash:** `bash -n file` syntax only

**Makefile:** `test: ⇥bats tests` · `lint: ⇥shellcheck -S warning bin/* lib/*.sh` · `check: lint test` · `make -n` dry run · tabs, `.PHONY`

**CI:** `.github/workflows/ci.yml` → `on: [push, pull_request]` · `jobs.test.runs-on` · steps: `actions/checkout@v4`, install, `shellcheck`, `bats --tap tests` · matrix `os: [ubuntu-latest, macos-latest]` · **pre-commit:** `.pre-commit-config.yaml`, `pre-commit install`, `pre-commit run --all-files`

---

## 🏋️ Exercises

Set up the code to test:

```bash
mkdir -p ~/bash-practice/ex45/{lib,bin,tests} && cd ~/bash-practice/ex45
cat > lib/strutil.sh << 'EOF'
# shellcheck shell=bash
str::upper() { printf '%s\n' "${1^^}"; }
str::trim() { local s=$1; s=${s#"${s%%[![:space:]]*}"}; s=${s%"${s##*[![:space:]]}"}; printf '%s\n' "$s"; }
str::repeat() {
    local n=$2 i out=""
    (( n >= 0 )) || { echo "error: negative count" >&2; return 1; }
    for (( i = 0; i < n; i++ )); do out+=$1; done
    printf '%s\n' "$out"
}
str::stamp() { echo "$(date +%F): $1"; }
str::write_file() { printf '%s\n' "$2" > "$1"; }
EOF
cat > bin/str << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
source "$ROOT/lib/strutil.sh"
case ${1:-} in
    upper) str::upper "${2:-}" ;;
    trim)  str::trim "${2:-}" ;;
    *)     echo "usage: str upper|trim TEXT" >&2; exit 2 ;;
esac
EOF
chmod +x bin/str
```

**Level A: Easy**
1. Write `tests/str.bats` with a `setup` that sources the library, and a test that `str::upper hello` prints `HELLO`.
2. Add a test that `str::trim "   hi  "` prints `hi`.
3. Run the suite, show its exit status, and run **only** the `upper` test with a filter.
4. Run `shellcheck` on both source files (use `-x` for the CLI) and show the exit status.

**Level B: Medium**
5. Test the **error path**: `str::repeat x -1` fails with status 1 and the message `negative count`.
6. Test `str::write_file` with `$BATS_TEST_TMPDIR`: the file must contain the text.
7. Test `str::stamp` with a **mocked `date`** that always prints `2026-01-02`.
8. Test the CLI: `bin/str upper abc` works, and `bin/str` alone exits 2 with a usage message.
9. Write a tiny DIY harness with `assert_eq` for `str::repeat ab 3`.
10. Show the report of a failing test (change an expectation) and then fix it.

**Level C: Challenge**
11. Find and fix a bug with a **test first**: show that `str::trim` mishandles a tab-only string `$'\t'`? (check it), write a failing test if so, then fix. (If it works, write the test anyway as a regression test.)
12. Write a `Makefile` with `test`, `lint`, and `check` targets; show `make -n check`.
13. Write a GitHub Actions workflow with a matrix for `ubuntu-latest` and `macos-latest`, and validate that it is YAML with Python.
14. Write a `.pre-commit-config.yaml` that runs shellcheck, and list its hook ids with Python.
15. Write a PATH stub for `docker` that **records every call**, then test a function that calls `docker pull` and `docker run`, asserting the **number and order** of calls.
16. (Think!) Why must a library `return` instead of `exit` to be testable?
17. (Think!) Why mock `curl`, and why still keep one real integration test?
18. (Think!) What does `run` do that a plain command in a `@test` does not?
19. (Think!) Why is `shellcheck -S warning` in CI better than ignoring it, and when is `# shellcheck disable` acceptable?
20. 🐍 Write the equivalent of tests 1, 5, and 7 with pytest and `subprocess`/`monkeypatch`.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1 and 2 and 5, 6, 7, 8 together
cat > tests/str.bats << 'EOF'
#!/usr/bin/env bats

setup() {
    ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    source "$ROOT/lib/strutil.sh"
}

@test "upper: hello becomes HELLO" {
    run str::upper hello
    [ "$status" -eq 0 ]
    [ "$output" = "HELLO" ]
}

@test "trim: removes surrounding spaces" {
    run str::trim "   hi  "
    [ "$output" = "hi" ]
}

@test "repeat: negative count fails with status 1 and a message" {
    run str::repeat x -1
    [ "$status" -eq 1 ]
    [[ $output == *"negative count"* ]]
}

@test "write_file: writes into the private temp folder" {
    str::write_file "$BATS_TEST_TMPDIR/out.txt" "hello"
    [ "$(cat "$BATS_TEST_TMPDIR/out.txt")" = "hello" ]
}

@test "stamp: uses a mocked date" {
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/usr/bin/env bash\necho 2026-01-02\n' > "$BATS_TEST_TMPDIR/bin/date"
    chmod +x "$BATS_TEST_TMPDIR/bin/date"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    run str::stamp "started"
    [ "$output" = "2026-01-02: started" ]
}

@test "CLI: upper works" {
    run "$ROOT/bin/str" upper abc
    [ "$status" -eq 0 ]
    [ "$output" = "ABC" ]
}

@test "CLI: no arguments prints usage and exits 2" {
    run "$ROOT/bin/str"
    [ "$status" -eq 2 ]
    [[ $output == usage:* ]]
}

@test "trim: a tab-only string becomes empty (regression test)" {
    run str::trim $'\t'
    [ "$output" = "" ]
}
EOF

# 3
bats tests; echo "status $?"
bats --filter 'upper' tests

# 4
shellcheck -x bin/str lib/strutil.sh; echo "status $?"

# 9
assert_eq() { [[ $1 == "$2" ]] && echo "ok - $3" || { echo "FAIL - $3 (got '$1', want '$2')"; return 1; }; }
source lib/strutil.sh
assert_eq "$(str::repeat ab 3)" "ababab" "repeat ab 3"

# 10
sed -i 's/\[ "\$output" = "HELLO" \]/[ "$output" = "HELLO!" ]/' tests/str.bats
bats tests | grep -E '^(not ok|#)'      # shows the failing line
sed -i 's/HELLO!/HELLO/' tests/str.bats

# 11
# The regression test above passes: trim handles tabs because [:space:] includes them.
# The habit still matters: for every bug you fix, add the failing test FIRST.

# 12
cat > Makefile << 'EOF'
.PHONY: test lint check
test:
	bats tests
lint:
	shellcheck -x bin/str lib/strutil.sh
check: lint test
EOF
make -n check

# 13
mkdir -p .github/workflows
cat > .github/workflows/ci.yml << 'EOF'
name: ci
on:
  push:
  pull_request:
jobs:
  test:
    strategy:
      matrix:
        os: [ubuntu-latest, macos-latest]
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@v4
      - name: Install tools
        run: |
          if [ "$RUNNER_OS" = Linux ]; then sudo apt-get update && sudo apt-get install -y bats shellcheck; else brew install bats-core shellcheck; fi
      - run: make check
EOF
python3 -c 'import yaml; d = yaml.safe_load(open(".github/workflows/ci.yml")); print(d["jobs"]["test"]["strategy"]["matrix"]["os"])'

# 14
cat > .pre-commit-config.yaml << 'EOF'
repos:
  - repo: https://github.com/shellcheck-py/shellcheck-py
    rev: v0.10.0.1
    hooks:
      - id: shellcheck
EOF
python3 -c 'import yaml; d = yaml.safe_load(open(".pre-commit-config.yaml")); print([h["id"] for r in d["repos"] for h in r["hooks"]])'

# 15
cat >> lib/strutil.sh << 'EOF'
str::deploy() { docker pull "$1" && docker run -d "$1"; }
EOF
cat > tests/deploy.bats << 'EOF'
#!/usr/bin/env bats
setup() {
    source "$BATS_TEST_DIRNAME/../lib/strutil.sh"
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    cat > "$BATS_TEST_TMPDIR/bin/docker" << 'STUB'
#!/usr/bin/env bash
echo "$*" >> "$DOCKER_LOG"
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/docker"
    export DOCKER_LOG="$BATS_TEST_TMPDIR/docker.log"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "deploy: pulls first, then runs, exactly two docker calls" {
    run str::deploy nginx:1.27
    [ "$status" -eq 0 ]
    [ "$(wc -l < "$DOCKER_LOG")" -eq 2 ]
    [ "$(sed -n 1p "$DOCKER_LOG")" = "pull nginx:1.27" ]
    [ "$(sed -n 2p "$DOCKER_LOG")" = "run -d nginx:1.27" ]
}
EOF
bats tests/deploy.bats

# 16
# exit inside a function would terminate the test process (and every following test).
# return hands control back so run/the test can inspect the status.

# 17
# A mock makes the test fast, offline, and deterministic, and lets you force failures (a
# stub that exits 1). It cannot prove the real service still behaves as you assume, so one
# integration test (skipped by default, run in a nightly job) checks the real thing.

# 18
# run executes the command, captures stdout+stderr in $output, the exit status in $status,
# the lines in $lines, and NEVER fails by itself, so you can assert on failures. A plain
# command that returns non-zero fails the test immediately.

# 19
# It stops whole classes of bugs (quoting, cd, read -r) before they ship and keeps style
# consistent. Disable a rule only on the exact line, with a comment saying WHY the pattern is
# intentional (for example deliberate word splitting).

# 20
# import subprocess
# def test_upper(): assert subprocess.run(["bin/str", "upper", "abc"], capture_output=True, text=True).stdout.strip() == "ABC"
# def test_neg(): r = subprocess.run(["bash","-c","source lib/strutil.sh; str::repeat x -1"], capture_output=True, text=True); assert r.returncode == 1
# def test_stamp(monkeypatch): ...   # put a fake date on PATH with monkeypatch.setenv("PATH", f"{tmp}:{os.environ['PATH']}")
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `bats: command not found` | not installed | `apt install bats` / `brew install bats-core` |
| the test run stops in the middle | library calls `exit` | `return` |
| `run` output has extra lines | stderr mixed in | `run --separate-stderr` |
| test passes but should not | assertion never reached / wrong operator | read the TAP output; add a deliberate failure to check |
| stub not used | `PATH` not changed, or script not executable | `PATH=stub:$PATH`, `chmod +x` |
| `unbound variable` inside stub | variable not exported | `export` |
| `make: *** missing separator` | spaces in the recipe | use a tab |
| shellcheck "SC2148" on a library | no shebang | `# shellcheck shell=bash` |
| shellcheck "SC1091" | `source` not followed | `-x` or `# shellcheck source=path` |
| CI fails only on macOS | Bash 3.2 or BSD tools | install Bash 5 via Homebrew, or avoid new features |
| flaky tests | real time, network, shared files | mock, `$BATS_TEST_TMPDIR` |
| `$status` is always 0 | forgot `run` | `run cmd` |

---

## 💡 Habits of pro coders

1. **Write the test first** for every bug you fix.
2. **Name tests like sentences:** `function: situation: result`.
3. **Mock at the boundary**, record the calls, assert arguments, keep one real integration test.
4. **Use temp folders and fake `HOME`**; never touch real data.
5. **shellcheck + shfmt in the editor, pre-commit, and CI**, with justified, line-scoped exceptions.
6. **One command everywhere:** `make check`.
7. **Test on Linux and macOS** (or state the minimum Bash version).
8. **Keep tests fast** so people actually run them.

## 📚 Extra resources

- **bats-core.readthedocs.io** and **github.com/bats-core/bats-assert** (`assert_output`, `assert_success`)
- **shellcheck.net** (paste a script) and **github.com/koalaman/shellcheck/wiki** (every `SC` code explained)
- **github.com/mvdan/sh** (`shfmt`)
- **pre-commit.com** and **docs.github.com/actions**
- **github.com/kward/shunit2**, **bashunit.typeddevs.com** (alternative frameworks)
- **github.com/SimonKagstrom/kcov** (coverage for Bash)

## 🧠 Self-check

1. What do `run`, `$status`, `$output`, and `$BATS_TEST_TMPDIR` do in bats?
2. How do you mock an external command, and what do you assert afterwards?
3. What makes a function testable?
4. What are SC2086, SC2155, and SC2148 about?
5. What should a CI pipeline for a Bash project run?
6. Why write a failing test before the fix?

## ➡️ Next: Lesson 46 — Security Hardening (injection and `eval`, `printf %q`, safe temp files, secrets, `umask`, `sudoers`, verified downloads)
