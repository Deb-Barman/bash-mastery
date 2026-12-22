# Lesson 43 — Project Architecture

**Level 10 · Engineering · Time: ~85 minutes**

---

## 🎯 What you will learn

- How to lay out a Bash project: **`bin/`**, **`lib/`**, `plugins/`, `etc/`, `tests/`
- **Modules**: guards, namespaces (`log::info`), private helpers, "libraries never `exit`"
- Finding your own files **from anywhere**, even through a symlink
- **Layered configuration**: defaults < ini < `.env` < environment < flags
- Parsing `.env` and INI files **without `source`** (so nothing can execute)
- **Subcommands** with a registry, a dispatch function, and help **generated** from the registry
- **Plugins**, error handling structure, and a **bundler** that makes one distributable file

> Past about 200 lines a single script becomes hard to read, test, and share. The cure is not "better comments": it is **structure**. This lesson turns the techniques of Lessons 28-30 into a project template.

---

## 1. Layout

```
taskr/
├── bin/taskr            # the ONLY executable: parse arguments, wire modules, call main
├── lib/                 # modules, one concern each; sourced, never executed
│   ├── log.sh
│   ├── config.sh
│   └── cli.sh
├── plugins/             # optional extra commands (trusted code, sourced)
├── etc/taskr.ini        # default configuration
├── tests/               # bats tests (Lesson 45)
├── README.md  LICENSE  Makefile
```

| Rule | Why |
|------|-----|
| `bin/` is thin: no logic, only wiring | logic in `lib/` can be tested by sourcing it |
| one module = one concern | easy to find, easy to replace |
| libraries **define** functions and print nothing when sourced | safe to `source` anywhere |
| only `bin/` and command functions may call `exit` | a library that exits kills its caller |
| data, config, and code are **separate** (XDG folders for user data) | you can upgrade code without touching user files |

> 🐍 **Python bridge:** `bin/` ↔ the console-script entry point, `lib/` ↔ the package modules, `plugins/` ↔ entry-point plugins, `etc/*.ini` ↔ `configparser`, `.env` ↔ `python-dotenv`, subcommand dispatch ↔ `argparse` sub-parsers.

---

## 2. Modules

```bash
# lib/log.sh
[[ -n ${_TASKR_LOG_LOADED:-} ]] && return 0        # guard: load once
_TASKR_LOG_LOADED=1

log::_emit() { local level=$1; shift; printf '%s: %s\n' "$level" "$*" >&2; }   # _ = private
log::info()  { log::_emit info "$@"; }
log::err()   { log::_emit error "$@"; }
log::die()   { log::err "$@"; exit "${DIE_CODE:-1}"; }
```

- **Namespace** every function with the module name (`log::`, `config::`, `cli::`): no collisions, and `declare -F | grep 'log::'` lists a module's API.
- A **guard variable** per module makes `source` idempotent.
- Prefix **globals** the same way (`_TASKR_*`, `CFG`, `CLI_HELP`) and declare them with `declare -g` (and `-A` for maps).
- Messages go to **stderr**; data goes to **stdout**.
- Document the usage in a comment above each function. Keep functions short.

### Finding your own files

```bash
SOURCE=${BASH_SOURCE[0]}
ROOT=$(cd "$(dirname "$(readlink -f "$SOURCE")")/.." && pwd)     # real location, even via a symlink
for lib in log config cli; do source "$ROOT/lib/$lib.sh"; done
```

`BASH_SOURCE[0]` is the script's own path (not `$0`, which differs when sourced); `readlink -f` resolves symlinks, so `ln -s /opt/taskr/bin/taskr /usr/local/bin/tk` still finds `/opt/taskr/lib`. On macOS use `greadlink -f` or a small `realpath` fallback.

---

## 3. Layered configuration

Users expect the same order in every tool, from weakest to strongest:

1. **built-in defaults** (in code)
2. **config file** (`/etc/app.ini`, then `~/.config/app/config.ini`, then `./app.ini`)
3. **`.env` file** for the project
4. **environment variables** (`TASKR_UI_GREETING=howdy`)
5. **command-line flags** (`--greeting howdy`)

```bash
declare -gA CFG=()
CFG[ui.greeting]="hello"                                   # 1. default
config::load_ini "$ROOT/etc/taskr.ini"                     # 2. file overrides
config::load_dotenv ".env"                                 # 3. exports variables that are not already set
config::get ui.greeting                                    # 4. TASKR_UI_GREETING (if set) beats CFG[...]
```

### Parse, never `source`, untrusted configuration

`source .env` or `source app.conf` **executes** whatever is in the file: `EVIL=$(rm -rf ~)` would run. Parse instead:

```bash
config::load_dotenv() {
    local line key value
    while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ ^[[:space:]]*(#|$) ]] && continue                       # comments, blanks
        if [[ $line =~ ^[[:space:]]*(export[[:space:]]+)?([A-Z_][A-Z0-9_]*)=(.*)$ ]]; then
            key=${BASH_REMATCH[2]}; value=${BASH_REMATCH[3]}
            [[ $value =~ ^\"(.*)\"$ || $value =~ ^\'(.*)\'$ ]] && value=${BASH_REMATCH[1]}   # strip quotes
            [[ -n ${!key+x} ]] && continue                                  # real environment wins
            export "$key=$value"                                            # a value, never code
        else
            echo "ignoring: $line" >&2
        fi
    done < "$1"
}
```

The value `$(touch pwned)` stays the literal text `$(touch pwned)`. An **INI parser** works the same way: strip comments and whitespace, recognise `[section]` and `key = value` with regexes, store in `CFG["section.key"]`. Validate values after loading (`[[ $port =~ ^[0-9]+$ ]]`).

Use XDG locations for user files: `${XDG_CONFIG_HOME:-$HOME/.config}/taskr/`, `${XDG_DATA_HOME:-$HOME/.local/share}/taskr/`, `${XDG_STATE_HOME:-$HOME/.local/state}` (logs), `${XDG_CACHE_HOME:-$HOME/.cache}`.

> **Order matters for flags:** a flag such as `--verbose` is only seen when argument parsing runs. Anything that must react **early** (plugin loading messages, debug output while loading config) has to read the **environment** (`TASKR_DEBUG=1`) or pre-scan the arguments.

---

## 4. Subcommands and generated help

A **registry** maps command names to descriptions; the functions are named `cmd::NAME`:

```bash
declare -gA CLI_HELP=()
cli::register() { CLI_HELP["$1"]=$2; }

cmd::add()  { ...; }
cmd::list() { ...; }
cli::register add  "add a task: taskr add TEXT"
cli::register list "list tasks"

cli::dispatch() {
    # 1. global options (-h, -V, -v, --)   2. the command name   3. call it
    if declare -F "cmd::$1" > /dev/null; then "cmd::$1" "${@:2}"
    else log::err "unknown command: $1 (try --help)"; return 2; fi
}
```

- **Help is generated** from the registry, so it can never drift from the code: loop over `"${!CLI_HELP[@]}"` (sorted).
- `declare -F "cmd::$name"` checks that a command exists **without `eval`**; `compgen -A function cmd::` lists them all.
- **Exit codes** are part of the interface: `0` success, `1` runtime error, `2` usage error (the Unix convention), `64-78` for the BSD `sysexits` style. Document them.
- Support `-h/--help`, `-V/--version`, `--` (end of options), and print **usage errors** to stderr with status 2.
- For option parsing inside a command use `getopts` (short options) or a `while (( $# )); do case $1 in ... esac; done` loop (long options).

---

## 5. Plugins

```bash
for plugin in "$ROOT"/plugins/*.sh; do
    [[ -e $plugin ]] || continue         # no match: the glob stays literal
    source "$plugin"
done
# plugins/hello.sh
cmd::hello() { echo "$(config::get ui.greeting), ${1:-world}!"; }
cli::register hello "print a greeting"
```

Dropping a file into `plugins/` adds a command with **no change to the core**. Plugins are **sourced**, so they are fully trusted code: load them only from folders the user controls and that are not world-writable, and never from the current directory. For stronger isolation run plugins as **separate executables** (`taskr-NAME` on `PATH`, the way `git` finds `git-NAME`).

---

## 6. Errors, logging, cleanup

- `set -euo pipefail` in `bin/` only, and understand its limits (Lesson 28, 30).
- **`die`** for fatal errors (message to stderr, exit non-zero), `log::warn` for recoverable ones, `log::debug` behind `TASKR_DEBUG=1` or `-v`.
- Use colour **only when** `[[ -t 2 && -z ${NO_COLOR:-} ]]`.
- One `trap cleanup EXIT` in `bin/`, an `ERR` trap with a stack trace for debugging, and a temp dir from `mktemp -d` (Lesson 30).
- Keep **side effects** in a few functions (`store`, `save`), and make the rest pure so it is easy to test.

---

## 7. Distribution: a bundler

Users like a **single file** they can copy to `/usr/local/bin`. A small build step inlines the modules:

```bash
{
    echo '#!/usr/bin/env bash'
    for f in log config cli; do grep -v '^# lib/' "lib/$f.sh"; done     # modules first
    sed -e '/^for lib in /d' -e '/^ROOT=/d' ... bin/taskr               # then the main script, minus the source lines
} > dist/taskr
chmod +x dist/taskr; bash -n dist/taskr
```

Keep the multi-file source as the **truth**, generate the bundle in `make dist`, and test the bundle too. Other options: an **installer** (`install.sh` copies to `~/.local/share/taskr` and links `~/.local/bin/taskr`), a **Makefile** (`make test lint dist install`), a **Homebrew** formula, or a **Docker** image.

Also add: a `VERSION` constant (semantic versioning), `--version`, a **README** with usage and exit codes, a **LICENSE**, a **CHANGELOG**, `shellcheck` and `shfmt` in CI (Lesson 45).

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `source ./lib.sh` with a relative path | breaks when run from another folder | `"$ROOT/lib/..."` built from `BASH_SOURCE` |
| `$(dirname "$0")` for the script folder | wrong when sourced or symlinked | `BASH_SOURCE[0]` + `readlink -f` |
| library calls `exit` | kills the caller, untestable | `return`; only `bin/` exits |
| no guard in a module | functions redefined, side effects twice | `_X_LOADED` guard |
| module prints on `source` | surprising output | definitions only |
| `source .env` | arbitrary code execution | parse `KEY=VALUE` lines |
| config precedence differs from the docs | confused users | one documented order, tested |
| flag parsed late but needed early | missing debug output | read the environment first |
| plugin dir writable by others | code injection | check ownership/permissions; or use executables |
| `declare -A` inside a function without `-g` | the map is local | `declare -gA` |
| help text written by hand | drifts from the code | generate from the registry |
| `cmd::$name` via `eval` | injection | `declare -F "cmd::$name"` then call |
| globals without a prefix | collisions between modules | `_APP_*`, namespaced maps |
| output and logs both on stdout | data polluted | logs to stderr |
| redirect order: `cmd < missing 2>/dev/null` | the error still prints (the `<` fails first) | `cmd 2>/dev/null < file` |
| bundle not tested | works only as separate files | run the bundle in CI |

---

## ✅ Summary

- Layout: thin **`bin/`**, modules in **`lib/`**, optional **`plugins/`**, `etc/`, `tests/`; data and config separate from code
- Modules: **guard**, **namespace** (`mod::fn`), private `_helpers`, no output when sourced, libraries **return**, only `bin/` exits
- Locate files with `BASH_SOURCE[0]` + `readlink -f`
- Config layers: defaults < ini < `.env` < environment < flags; **parse** (do not `source`) `.env` and INI files; XDG folders
- Subcommands: `cmd::NAME` functions + a **registry** + `declare -F` dispatch; help generated from the registry; exit codes 0/1/2
- Plugins are sourced, trusted code (or separate executables); logging to stderr; one cleanup trap
- Ship a **bundle** built from the sources, plus VERSION, README, and CI

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
