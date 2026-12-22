# Lesson 43 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **1 second**. Safe: it writes a small project called **`taskr`** (a task list) into `~/bash-practice/lesson43-demo`, runs it, and removes everything at the end. Needs Bash 4.3+ and `readlink -f`. `NO_COLOR=1` and `LC_ALL=C` keep the output stable.

The script first **writes the project files** with here-docs, then runs it. You can read the generated files by commenting out the final `rm -r "$DEMO"` line.

---

## The project that the script writes

| File | Role | Lines |
|------|------|-------|
| `lib/log.sh` | `log::info/warn/err/debug/die`; guard; messages to stderr | ~12 |
| `lib/config.sh` | `config::defaults`, `config::load_ini`, `config::load_dotenv`, `config::get` | ~60 |
| `lib/cli.sh` | `cli::register`, `cli::usage`, `cli::dispatch` | ~35 |
| `plugins/hello.sh` | adds the `hello` command | 3 |
| `etc/taskr.ini` | default configuration (with comments and spaces) | 8 |
| `bin/taskr` | resolves its location, sources the libs, defines `add`/`list`/`done`, loads plugins, dispatches | 50 |

`bin/taskr` is the only executable. It starts with `set -euo pipefail`, finds `ROOT` from `BASH_SOURCE[0]` through `readlink -f`, sources the three modules in a loop, loads configuration (**defaults, then ini, then `.env`**), registers its commands, loads every `plugins/*.sh`, and ends with `cli::dispatch "$@"`.

---

## Part 1: the layout

The checks list the folders (`bin etc lib plugins tests`), the modules, the **line counts** (the entry point is about 50 lines; the libraries about 100: the logic is in `lib/`), and run `bash -n` on every file: `0 errors`.

---

## Part 2: help, version, errors

`taskr --help` prints a usage line and a **sorted command list generated from the registry**: `add`, `done`, `hello` (registered by the plugin), `list`. Nothing in the help text is written by hand.

| Call | Result |
|------|--------|
| `--version` | `taskr 1.2.0` |
| `taskr frobnicate` | `error: unknown command: frobnicate (try --help)`, status **2** |
| `taskr --nope` | status **2** (a usage error) |
| `taskr` with no command | usage printed, status **2** |

---

## Part 3: a session

Fresh install: `(no tasks)`. Three `add` commands create ids 1 to 3 in `tasks.txt`. `list` prints `1 [ ] buy milk`, `2 [ ] write the report`, `3 [ ] call Asha`. `done 2` marks the second: `2 [x] write the report`. `done abc` fails with status 2 (a usage error); `done 99` fails with `error: no such task: 99` (the command function calls `log::die`).

The ini file contains `data.dir = /tmp/should-be-overridden`, but the script exports **`TASKR_DATA_DIR`**, and the environment **beats** the ini file: the tasks are written to the demo folder, which the last check confirms.

A small bug found while writing this demo: `wc -l < "$(store)" 2> /dev/null` still printed `No such file or directory` on the first `add`. The shell processes redirections **left to right**: the failing `<` is attempted **before** the `2>` takes effect (Lesson 27). The fix is `wc -l 2> /dev/null < file`.

---

## Part 4: configuration layers

| Source | `hello Asha` prints |
|--------|---------------------|
| ini file (`greeting = hi there ; comment`) | `hi there, Asha!` (the comment and spaces were parsed away) |
| `TASKR_UI_GREETING=howdy` in the environment | `howdy, Asha!` |
| a `.env` file with `TASKR_UI_GREETING=from-dotenv` | `from-dotenv, Asha!` |
| `.env` also has `export TASKR_UI_MAX_ITEMS="2"` | `list` now shows **2** lines |
| environment **and** `.env` | the real environment variable wins: `real, Asha!` |

`config::get ui.greeting` turns the key into `TASKR_UI_GREETING` (upper-case, `.` becomes `_`) and checks the **environment first**, then the ini map.

**The `.env` parser executes nothing.** The script writes a `.env` with `EVIL=$(touch pwned.txt)`, a nonsense line, and ``TASKR_UI_GREETING=`touch pwned2.txt` ``. The output shows the greeting **as literal text**, no `pwned*.txt` file exists, and exactly **one warning** was printed for the invalid line. Sourcing that file would have created the files.

---

## Part 5: plugins and verbose mode

- the plugin's command appears in `--help` (`hello`)
- `TASKR_DEBUG=1 taskr list` prints `debug: loading plugin hello.sh`: the **environment** is read before anything else
- `taskr -v list` prints **0** such lines: `-v` is processed by `cli::dispatch`, which runs **after** the plugins were loaded. This is a real design point: anything that must react early has to use the environment (or pre-scan the arguments)
- a new `plugins/count.sh` adds a `count` command with no change to the core (`3 tasks`); the script removes it afterwards

---

## Part 6: paths work from anywhere

`taskr --version` is run through a **symlink** in another folder from `/`, through `PATH`, and with a **relative path** from `taskr/lib/`. All print `taskr 1.2.0`. `readlink -f` resolves the symlink to the real file, so `ROOT` is always right.

---

## Part 7: bundling

`bundle.sh` writes one file: the three libraries (minus their header comments), then `bin/taskr` with the `ROOT` detection, the `source` loop, and the plugin loop removed (`sed` deletes those lines). Result: a single file of about 150 lines that passes `bash -n`, runs from `/`, and works on its own (`added #1 / 1 [ ] bundled`, using a separate data folder). A real build would also run the test-suite against the bundle.

---

## 🧪 Experiments

1. Add a `cmd::delete ID` and register it; check that `--help` lists it without editing `lib/cli.sh`.
2. Add a `--data-dir DIR` flag handled in `cli::dispatch` so flags override everything.
3. Add `config::validate` that refuses a non-numeric `ui.max_items` with exit status 2.
4. Make `-v` work for plugin loading by pre-scanning the arguments before loading plugins.
5. Write `plugins/stats.sh` and make the loader skip plugins that are group- or world-writable.
6. Write `tests/taskr.bats` (Lesson 45 preview) that sources `lib/config.sh` and tests `config::load_ini`.
7. Add `make dist` (a Makefile that runs `bundle.sh` and `bash -n`).
8. 🐍 Port `config::get` and the dispatch to Python (`configparser`, `argparse` sub-parsers) and compare.

---

## ✅ New words in this file

`bin/` `lib/` `plugins/` `etc/` · `BASH_SOURCE[0]` · `readlink -f` · `declare -gA` · `${!key+x}` (is it set?) · `BASH_REMATCH` · `mod::function` · guard variable · `declare -F cmd::NAME` · registry (`CLI_HELP`) · `XDG_*_HOME` · `TASKR_DEBUG` · `export KEY=value` · `bash -n` · bundle · exit codes `0 1 2`
