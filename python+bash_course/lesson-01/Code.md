# Lesson 1: Code Walkthrough

Run it: `bash Code.sh`. It only touches `~/pybash-practice/lesson01-demo` and deletes it at the end.

## Code.sh, part by part
| Lines | What it does |
|---|---|
| `set -euo pipefail` | Stop on the first error, on unset variables, and on failures inside pipes |
| `DEMO=...` and `trap 'rm -rf "$DEMO"' EXIT` | A private folder that is always cleaned up, even on errors |
| `python3 -c '... >= (3, 11)'` | Refuses politely (and exits 0 with "skipped") on old Python |
| `step()` | A tiny helper that prints a header, so the output reads like the loop |
| `cat > greet.py <<'EOF'` | **Quoted** heredoc: `$5` and the backticks reach Python untouched |
| `cat > unquoted.txt <<EOF` | **Unquoted** heredoc: Bash fills in `$NAME` and `$((1 + 1))`. `\$5` needs a backslash |
| `out="$(DEMO_USER=deb python3 ...)"` | Sets an environment variable for one command only, and captures its output |
| `[[ "$out" == "$expected" ]]` | The verify step. Single quotes around `expected` keep `$` and backticks literal |
| `python3 - <<'EOF'` | Program from stdin |
| `python3 "$HERE/Code.py" "$DEMO"` | Hands the demo folder to Python |

## Code.py, part by part
| Function | Idea |
|---|---|
| `explore()` | `Path.iterdir()` lists a folder. It runs *after* Code.sh created some files, so it reports 3 |
| `edit()` | `write_text(..., encoding="utf-8")` always states the encoding |
| `run()` | `subprocess.run([sys.executable, ...], capture_output=True, text=True, timeout=10)` |
| `main()` | Collects `(step, detail)` pairs and prints one aligned report |
| exit code | `return 0 if ok else 1` so Bash can test it with `$?` |

## Real output
```text
== 1 EXPLORE: what do I have? ==
Python 3.12.3
files in demo folder: 0

== 2 PLAN: say what you will do ==
plan: write greet.py with a quoted heredoc, run it, check the output

== 3 EDIT: a QUOTED heredoc keeps $ and backticks literal ==
import os
price = "$5"
print(f"user={os.environ.get('DEMO_USER', 'nobody')} price={price} `ticks`")

== 3b An UNQUOTED heredoc lets Bash expand things ==
Hello Deb, 1+1=2, and $5 needs a backslash here

== 4 RUN ==
user=deb price=$5 `ticks`

== 5 VERIFY ==
PASS

== 6 Three ways to run Python from Bash ==
one-liner: 55
python3 - reads the program from the heredoc: 6
a file you wrote, then ran

== 7 REPORT: the whole loop again, done by Python ==
Claude loop report
  explore  3 files before
  plan     write square.py -> run it with 7 -> expect 49
  edit     wrote square.py (45 bytes)
  run      exit code 0
  verify   PASS (got 49)
```

## 🧪 Experiments
1. Change `<<'EOF'` to `<<EOF` in step 3. What happens to `$5` and the backticks? (Expect a changed result and a FAIL.)
2. In `Code.py` change the expected value from `"49"` to `"50"`. Watch verify report FAIL and the script exit with 1.
3. Replace `[sys.executable, ...]` with a single string. What error appears? Why does a list avoid it?
