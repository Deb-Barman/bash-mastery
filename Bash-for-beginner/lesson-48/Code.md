# Lesson 48 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **7 to 10 seconds** (creating a virtual environment is the slow part). Safe: everything happens in `~/bash-practice/lesson48-demo`, deleted at the end. It runs **offline**: no package is downloaded. It needs **`python3` 3.8+**; without it the script prints a friendly message and stops. `jq` is optional (it is only used for a comparison). Every "attack" uses a harmless payload that creates an empty marker file named `PWNED...`; the helper `pwned` looks for it and prints `CODE RAN (...)` or `nothing executed`.

---

## Part 1: running Python from Bash

| Code | Result |
|------|--------|
| `python3 -c 'print(2 ** 10)'` | `1024` (a one-liner) |
| `python3 hello.py Deb 'two words'` | `hello.py got 2 arguments: ['Deb', 'two words']` (the quoted words stay **one** argument) |
| `python3 - a b << 'PY' ... PY` | the here-doc **is** the program (`-` = read it from stdin); `a b` are its arguments |
| `python3 -c 'import sys; sys.exit(3)'; echo $?` | `3`: the exit status comes back in `$?` |
| `print("DATA")` and `print("a log line", file=sys.stderr)` | `DATA` lands in `out.txt`, the log line in `err.txt`: the **two channels** are separate |
| `python3 -c 'import nothing_here_xyz'` | status `1`: an uncaught exception fails like any failing command |

The `check` call for the here-doc uses a command substitution that spans several lines; the closing `PY` must be alone at the start of its line.

---

## Part 2: injection

`name` is set to `x'); __import__('pathlib').Path('PWNED1').touch(); ('`. The value has a quote that closes the Python string, then a command, then a quote that opens a new one so the rest stays valid.

| Code | Result |
|------|--------|
| `python3 -c "print('Hello, $name')"` | **CODE RAN (PWNED1)**: Bash pasted the value *into the program text* because of the double quotes |
| `python3 -c '...sys.argv[1]...' "$name"` | nothing executed: an **argument** is data |
| `NAME="$name" python3 -c '...os.environ["NAME"]...'` | nothing executed: an **environment variable** is data |
| `printf '%s' "$name" \| python3 -c '...sys.stdin.read()...'` | nothing executed: **stdin** is data |
| `python3 - "$name" << 'PY'` | nothing executed: **quoted** here-doc + argument |

Between tests `reset_marks` deletes the marker file, so each result is independent. The rule is identical to Lesson 46: **data must never be re-parsed as code.**

---

## Part 3: getting data out of Python

```
   TSV lines -> associative array (3 keys, bob=27)      -> 3 keys, bob=27
   NUL list -> array (space/newline in names)           -> 3 elements; [1] has a newline: yes
   json_get name                                        -> demo
   json_get db.host                                     -> localhost
   json_get ports.1                                     -> 8081
   json_get ports (a list stays JSON)                   -> [8080, 8081]
   json_get debug (true stays JSON: true)               -> true
   json_get db.nothing -> status and message            -> 1: json_get: cannot find 'db.nothing' (KeyError)
```

- **TSV:** Python prints `key<TAB>value`; `while IFS=$'\t' read -r k v` fills `age[$k]=$v`. The loop is fed with `< <(python3 ...)`, so it runs in the **current shell** and the array is still there afterwards (with a pipe it would be lost, Lesson 47).
- **NUL list:** `"a b\0c\nd\0e"` has three items, one with a space and one with a **newline**. `mapfile -d '' -t` splits on NUL (the `-d ''` means "delimiter is the NUL byte"), so all three survive intact.
- **`json_get`** takes a dotted path (`db.host`, `ports.1`). Each part is a dictionary key, or an integer index when the current value is a list. Strings are printed **raw**; numbers, lists, objects and booleans are printed as **JSON** (`true`, not `True`). On a missing key it writes a message to **stderr** and exits with `1`, so `$(json_get ...)` and `set -e` behave as expected. The `2>&1` in the test captures the message for display.
- If `jq` is installed, the script prints the same answer with `jq -r .db.host`; the helper means you never *need* `jq`.

---

## Part 4: building JSON safely

```
   printf-built JSON (quotes, newline): status          -> 1   <- non-zero = INVALID
   json_obj (json.dumps): status                        -> 0   <- 0 = valid
   what json_obj printed                                -> {"msg": "He said \"hi\"\nand left\\", "user": "deb"}
   round trip gives the original text back              -> yes
```

The text `msg` has a **double quote**, a **newline**, and a **backslash**: three characters that break hand-made JSON. `python3 -m json.tool` is used as a validator (its status is `1` for invalid JSON). `json_obj key=value ...` splits each argument at the first `=` (`str.partition`), builds a dictionary, and `json.dumps` escapes everything: `\"`, `\n`, `\\`. Passing `json_obj msg=... | json_get msg` returns **exactly the original text**: the two helpers are inverse operations.

---

## Part 5: one Python, not sixty

```
   python3 -c pass (start-up cost of one Python)        -> 13 ms
   60 lines, python3 started 60 times                   -> 889 ms
   60 lines, python3 started ONCE (reads stdin)         -> 13 ms
   same output                                          -> yes
```

Starting the interpreter costs ~13 ms, so 60 starts cost ~0.9 s while one start that loops over all 60 lines costs about as much as **one** start: a **70× difference** for 60 lines, and it grows with the file. `cmp -s` proves that both versions wrote the same squares.

---

## Part 6: a pipeline-friendly filter

`upper_bad.py` and `upper.py` are identical except that `upper.py` has `signal.signal(signal.SIGPIPE, signal.SIG_DFL)`. Both read 200,000 lines produced by `seq | sed`, and the output is cut with `head -n 2`:

```
      LINE 1
      LINE 2
   without the SIGPIPE line: bytes of error text        -> 187   <- usually a BrokenPipeError message
   with signal.SIGPIPE = SIG_DFL: bytes of error text   -> 0
```

When `head` has its two lines it exits and closes the pipe. The next `write` by Python fails with **EPIPE**. By default Python ignores `SIGPIPE` and raises `BrokenPipeError` (an ugly traceback on stderr). Restoring the default action (`SIG_DFL`) makes Python simply **die quietly** like `cat`, `grep` and `sed` do (status 141 = 128 + 13). The `err_*.txt` files catch Python's stderr, so you can count the bytes.

---

## Part 7: venv automation

```
   first call:
   created .venv
   requirements changed: pip ran
   second call:
   requirements unchanged: pip skipped
   after editing requirements.txt:
   requirements changed: pip ran
```

`ensure_venv DIR REQFILE` in four steps:

1. **Create** the venv if `DIR/bin/python` does not exist (`python3 -m venv`). On Debian/Ubuntu a missing `python3-venv` package makes this fail, and the function says so.
2. Compute `want` = SHA-256 of `requirements.txt`.
3. Read `have` from the **stamp file** `DIR/.requirements.sha256` (empty if there is none).
4. **Only if they differ**, run `DIR/bin/python -m pip install -r REQFILE` and save the new hash.

The second call skips pip; editing the file changes the hash and pip runs again. The requirements file in the demo has only comments, so the demo needs no network. Afterwards:

- `sys.prefix != sys.base_prefix` is `True` inside a venv: proof that `.venv/bin/python` is the isolated interpreter.
- `sys.executable` shows the venv path although we never "activated" anything, and `VIRTUAL_ENV` is still unset in the shell: **calling the interpreter by path is enough**.

---

## Part 8: Python → commands (subprocess)

```
   list form (no shell)      : x; touch PWNED2 | marker created: False
   shell=True with f-string  : marker created: True
   shell=True + shlex.quote  : marker created: False
   status / stdout / stderr  : 7 'out\n' 'err\n'
   timeout=0.3              : 'sleep 5' was stopped
   check=True               : raised CalledProcessError, status 4
```

- `subprocess.run(["echo", name])`: no shell, so `x; touch PWNED2` is just **one argument**; `echo` prints it and nothing runs.
- `shell=True` with an f-string: the shell parses `echo x; touch PWNED2` as **two commands**: the marker appears.
- `shlex.quote(name)` wraps the value in single quotes (`'x; touch PWNED2'`), which is the same job as Bash's `printf '%q'`.
- `capture_output=True, text=True` returns the stdout and stderr as strings and the status as `returncode`.
- `timeout=0.3` kills the child and raises `TimeoutExpired`; `check=True` raises `CalledProcessError` on a non-zero status.

---

## Part 9: the launcher

`core.py` is the Python program (`argparse` with positional `names` and a `--shout` flag). `tool.sh` is the launcher:

| Line | Meaning |
|------|---------|
| `case ${BASH_SOURCE[0]} in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac` | folder of the script, built with **expansions only** (no `dirname`, so it works even with an empty `PATH`) |
| `DIR=$(cd -- "$here" && pwd -P)` | make it absolute |
| `PY=$(command -v python3 \|\| true)` | find Python; `\|\| true` stops `set -e` from aborting before our friendly message |
| `[[ -n $PY ]] \|\| { echo ... >&2; exit 127; }` | clear error, status **127** ("command not found") |
| the `sys.version_info >= (3, 8)` test | status **126** if Python is too old |
| `exec "$PY" "$DIR/core.py" "$@"` | **replace** the Bash process with Python; all arguments pass through unchanged |

Results: `./tool.sh Deb Asha` → `Hello, Deb! Hello, Asha!`; `--shout` → `HELLO, DEB!`; no names → `argparse` prints a usage error and the status is **2**; with `PATH=/nonexistent` the launcher prints `tool: python3 is required` and exits **127**.

---

## Part 10: teamwork

```
   top words:   3  the
   top words:   3  dog
   top words:   2  cat
```

Bash does the **plumbing**: `find docs -name '*.txt' -print0 | sort -z | xargs -0 cat` finds the files (safe for any name) in a stable order and concatenates them. Python does the **logic**: `collections.Counter` counts the lower-cased words and `most_common(3)` returns the top three. Neither language could do its half as simply as the other.

---

## Part 11: decision guide

A printed two-column table (stay in Bash / move to Python) and the "best of both" summary, then the demo folder is removed.

---

## 🧪 Experiments

1. In Part 2, change `name` to include a `$(date)` and a backtick. Which of the four safe methods still behave? Why does an **unquoted** here-doc (`<< PY`) break?
2. Add `json_keys` to the helpers: print the keys of an object (one per line). Test it on `config.json`.
3. Extend `json_get` so that `json_get db` prints compact JSON and `json_get -r name` strips quotes. (Hint: `json.dumps(data, separators=(",", ":"))`.)
4. Rewrite Part 5's slow loop with `xargs -P 4 -n 1 python3 -c ...`. Faster? By how much? (Think about cores and start-up cost.)
5. Add `PIP_REQUIRE_VIRTUALENV=1` to the environment of a `python3 -m pip install ...` call outside the venv and read the error message.
6. Make `ensure_venv` accept a Python executable as a third argument (`python3.11`), and print the Python version of the new venv.
7. Write `caller2.py` that runs `ls -l` on a folder with a space in its name using the **list** form, and a version that uses `shlex.split` on a string. Which one survives the space?
8. Convert `core.py` to read names from **stdin** when no arguments are given (hint: `sys.stdin.isatty()`), so `printf 'a\nb\n' | ./tool.sh` works.

---

## ✅ New words in this file

`python3 -c` · `python3 -` · `python3 -m` · `sys.argv` · `os.environ` · `sys.stdin` · `sys.exit` · `argparse` · `json.load` · `json.dumps` · `python3 -m json.tool` · `jq -n --arg` · `IFS=$'\t' read` · `mapfile -d ''` · `< <(cmd)` · `signal.SIGPIPE` / `SIG_DFL` · `BrokenPipeError` · `python3 -m venv` · `.venv/bin/python` · `pip install -r` · `sha256sum` stamp · `sys.prefix` · `subprocess.run` (`capture_output`, `text`, `check`, `timeout`, `shell`) · `shlex.quote` · `exec` · `command -v` · `BASH_SOURCE` · `collections.Counter`
