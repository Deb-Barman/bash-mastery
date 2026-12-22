# Lesson 43 — Resources

## 📋 Cheat Sheet

**Layout:** `bin/app` (thin) · `lib/*.sh` (modules) · `plugins/` · `etc/` · `tests/` · `README` `LICENSE` `Makefile` · build output in `dist/`

**Module template**

```bash
# lib/mod.sh
[[ -n ${_APP_MOD_LOADED:-} ]] && return 0
_APP_MOD_LOADED=1
mod::public()  { ...; }
mod::_private() { ...; }          # underscore = internal
# no top-level code, no exit, no output
```

**Entry point**

```bash
#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
for m in log config cli; do source "$ROOT/lib/$m.sh"; done
...
cli::dispatch "$@"
```

**Config order:** defaults < config file < `.env` < environment < flags · XDG: `${XDG_CONFIG_HOME:-$HOME/.config}` `${XDG_DATA_HOME:-$HOME/.local/share}` `${XDG_STATE_HOME:-$HOME/.local/state}` `${XDG_CACHE_HOME:-$HOME/.cache}`

**Parse, don't source**

```bash
[[ $line =~ ^[[:space:]]*(export[[:space:]]+)?([A-Z_][A-Z0-9_]*)=(.*)$ ]] && export "${BASH_REMATCH[2]}=${BASH_REMATCH[3]}"
[[ $line =~ ^\[([A-Za-z0-9_.-]+)\]$ ]]                         # [section]
[[ $line =~ ^([A-Za-z0-9_.-]+)[[:space:]]*=[[:space:]]*(.*)$ ]] # key = value
[[ -n ${!name+x} ]]                                            # is the variable already set?
```

**Dispatch:** `declare -gA HELP=()` · `register() { HELP[$1]=$2; }` · `declare -F "cmd::$name" >/dev/null && "cmd::$name" "$@"` · `compgen -A function cmd::` · exit **0** ok, **1** error, **2** usage

**Options loop**

```bash
while (( $# )); do case $1 in
    -h|--help) usage; exit 0 ;;   --name=*) name=${1#*=} ;;   --name) name=$2; shift ;;
    --) shift; break ;;           -*) echo "unknown option: $1" >&2; exit 2 ;;   *) break ;;
esac; shift; done
```

**Plugins:** `for p in "$ROOT"/plugins/*.sh; do [[ -e $p ]] || continue; source "$p"; done` (trusted code only) · or executables `app-NAME` on `PATH`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex43 && cd ~/bash-practice/ex43 && rm -rf app && mkdir -p app/bin app/lib app/plugins app/etc
```

**Level A: Easy**
1. Create `app/lib/greet.sh` with a load guard and a function `greet::hello NAME` that prints `Hello, NAME!`.
2. Create `app/bin/app` that finds its own root from `BASH_SOURCE[0]`, sources the library, and calls `greet::hello`. Run it from two different folders.
3. Write `get_setting KEY DEFAULT` that returns the environment variable `APP_KEY` (upper-case) if set, otherwise the default.
4. Create a symlink `~/bash-practice/ex43/link-to-app` to `app/bin/app` and run it through the link.

**Level B: Medium**
5. Write a `.env` loader that **never executes** the values. Prove it with a line `X=$(touch pwned)` and show that no file `pwned` appears.
6. Build a registry-based dispatcher with commands `add` and `list` and **generated** help.
7. Make an unknown command print an error to stderr and exit with status **2**; `--help` exits 0.
8. Write a plugin loader that skips plugin files that are **world-writable**, with a warning.
9. Write `log` helpers where `LOG_LEVEL=debug|info|error` controls which messages are shown.
10. Write `resolve_root` that works when the script is run through a symlink **and** when it is sourced.

**Level C: Challenge**
11. Write an INI parser that fills an associative array with keys like `section.key`, ignoring comments (`;` and `#`) and blank lines.
12. Write an option loop that accepts `--name=value`, `--name value`, `-v`, `--`, and reports unknown options with status 2.
13. Write a bundler `bundle.sh` that concatenates `lib/*.sh` and `bin/app` (without the `source` loop) into `dist/app`; test that it runs from `/`.
14. Write a test script that sources `lib/greet.sh` (not running the app) and checks the output with a tiny `assert_eq`.
15. Write `config::require KEY...` that exits with status 78 (config error) listing **all** missing keys.
16. (Think!) Why must a library `return` and never `exit`?
17. (Think!) Why is `source .env` dangerous, and what does a parser do differently?
18. (Think!) Why does a `-v` flag not affect messages printed while plugins load, and how do you fix it?
19. (Think!) Why use `BASH_SOURCE[0]` and `readlink -f` instead of `$0` and `dirname`?
20. 🐍 Map this architecture to a Python package: which file is `__main__`, what replaces the registry, and what replaces `readlink -f`?

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
cat > app/lib/greet.sh << 'EOF'
[[ -n ${_APP_GREET_LOADED:-} ]] && return 0
_APP_GREET_LOADED=1
greet::hello() { echo "Hello, ${1:-world}!"; }
EOF

# 2
cat > app/bin/app << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
source "$ROOT/lib/greet.sh"
greet::hello "$@"
EOF
chmod +x app/bin/app
(cd / && ~/bash-practice/ex43/app/bin/app Asha)          # works from any folder
(cd /tmp && ~/bash-practice/ex43/app/bin/app)

# 3
get_setting() { local v="APP_${1^^}"; printf '%s\n' "${!v:-$2}"; }
APP_COLOR=red get_setting color blue; get_setting size medium

# 4
ln -s "$PWD/app/bin/app" link-to-app
./link-to-app Ravi                                        # still finds ../lib

# 5
load_env() {
    local line key value
    while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
        if [[ $line =~ ^[[:space:]]*([A-Z_][A-Z0-9_]*)=(.*)$ ]]; then
            key=${BASH_REMATCH[1]}; value=${BASH_REMATCH[2]}
            [[ $value =~ ^\"(.*)\"$ ]] && value=${BASH_REMATCH[1]}
            export "$key=$value"
        fi
    done < "$1"
}
printf '%s\n' 'GREETING="hi"' 'X=$(touch pwned)' > t.env
load_env t.env; echo "$GREETING / $X"; [[ -e pwned ]] && echo "executed!" || echo "nothing executed"

# 6
declare -A HELP=()
register() { HELP[$1]=$2; }
cmd::add()  { echo "adding $*"; }
cmd::list() { echo "listing"; }
register add "add an item"; register list "list items"
usage() { echo "Commands:"; for c in $(printf '%s\n' "${!HELP[@]}" | sort); do printf '  %-6s %s\n' "$c" "${HELP[$c]}"; done; }
dispatch() {
    case ${1:-} in -h|--help) usage; return 0 ;; esac
    if declare -F "cmd::${1:-}" > /dev/null; then "cmd::$1" "${@:2}"
    else echo "unknown command: ${1:-}" >&2; return 2; fi
}
dispatch --help; dispatch add milk; dispatch nope; echo "status $?"      # status 2

# 8
load_plugins() {
    local p
    for p in "$1"/*.sh; do
        [[ -e $p ]] || continue
        if [[ -n $(find "$p" -maxdepth 0 -perm -o+w) ]]; then echo "skipping world-writable plugin: $p" >&2; continue; fi
        source "$p"
    done
}

# 9
declare -A LEVELS=([debug]=0 [info]=1 [error]=2)
log() { local lvl=$1; shift; (( LEVELS[$lvl] >= LEVELS[${LOG_LEVEL:-info}] )) && printf '%s: %s\n' "$lvl" "$*" >&2; return 0; }
LOG_LEVEL=info log debug hidden; LOG_LEVEL=debug log debug shown

# 10
resolve_root() {
    local src=${BASH_SOURCE[1]:-${BASH_SOURCE[0]}}
    cd "$(dirname "$(readlink -f "$src")")/.." && pwd
}

# 11
declare -A INI=()
parse_ini() {
    local section="" line
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%%[#;]*}
        line=${line#"${line%%[![:space:]]*}"}; line=${line%"${line##*[![:space:]]}"}
        [[ -z $line ]] && continue
        if [[ $line =~ ^\[([A-Za-z0-9_.-]+)\]$ ]]; then section=${BASH_REMATCH[1]}
        elif [[ $line =~ ^([A-Za-z0-9_.-]+)[[:space:]]*=[[:space:]]*(.*)$ ]]; then INI["${section:+$section.}${BASH_REMATCH[1]}"]=${BASH_REMATCH[2]}; fi
    done < "$1"
}
printf '%s\n' '; c' '[db]' 'host = localhost  # x' 'port=5432' '[ui]' 'theme = dark' > t.ini
parse_ini t.ini; echo "${INI[db.host]} ${INI[db.port]} ${INI[ui.theme]}"

# 12
parse_opts() {
    name="" verbose=0
    while (( $# )); do
        case $1 in
            --name=*) name=${1#*=} ;;
            --name)   name=${2:?--name needs a value}; shift ;;
            -v)       verbose=1 ;;
            --)       shift; break ;;
            -*)       echo "unknown option: $1" >&2; return 2 ;;
            *)        break ;;
        esac
        shift
    done
    rest=("$@")
}
parse_opts --name=Asha -v -- file1 file2; echo "$name $verbose ${rest[*]}"

# 13
mkdir -p dist
{ echo '#!/usr/bin/env bash'; cat app/lib/*.sh; grep -vE '^(ROOT=|source |#!)' app/bin/app; } > dist/app
chmod +x dist/app; (cd / && ~/bash-practice/ex43/dist/app Bundled)

# 14
assert_eq() { [[ $1 == "$2" ]] && echo "PASS: $3" || { echo "FAIL: $3 (got '$1', want '$2')"; return 1; }; }
source app/lib/greet.sh
assert_eq "$(greet::hello Asha)" "Hello, Asha!" "greets by name"
assert_eq "$(greet::hello)" "Hello, world!" "default name"

# 15
config_require() {
    local k missing=()
    for k in "$@"; do [[ -n ${!k:-} ]] || missing+=("$k"); done
    (( ${#missing[@]} == 0 )) || { echo "missing configuration: ${missing[*]}" >&2; exit 78; }
}
( DB_HOST=x; config_require DB_HOST DB_PASS API_KEY ); echo "status $?"

# 16
# A library runs inside the caller's shell. exit would terminate the whole program (and any
# test that sources the library). return gives control back so the caller decides.

# 17
# source executes every line as code, so $(...) or `...` in a value would run. A parser only
# matches KEY=VALUE with a regex and stores the text, so values are data, never commands.

# 18
# -v is parsed by the dispatcher, after plugins were already loaded. Read an environment
# variable (APP_DEBUG=1) at startup, or pre-scan "$@" for -v before loading anything.

# 19
# $0 is the path used to START the script; it changes when the file is sourced or reached
# through a symlink. BASH_SOURCE[0] is the file being executed, and readlink -f resolves the
# symlink to the real location, so ROOT is always correct.

# 20
# __main__.py (or a console-script entry point) = bin/app; argparse sub-parsers or an
# entry-points registry = the registry + dispatch; Path(__file__).resolve().parent replaces
# readlink -f; configparser/dotenv replace the parsers.
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `lib/x.sh: No such file or directory` | relative `source`, wrong cwd | `"$ROOT/lib/x.sh"` |
| works directly, fails through a symlink | `$0`/`dirname` | `readlink -f "${BASH_SOURCE[0]}"` |
| tests kill the test runner | library calls `exit` | `return` |
| variables empty after sourcing in a function | `declare -A` is local there | `declare -gA` |
| `unbound variable` in a module | `set -u` and missing optional config | `${VAR:-}` |
| the map is empty in the caller | built in a subshell (`$( )`, pipe) | build in the main shell |
| help differs from reality | hand-written | generate from the registry |
| two modules clash | same function name | `module::name` |
| plugin runs twice | no guard | guard variable |
| wrong config wins | order not tested | one documented order + tests |
| `bash: ./app: bad interpreter` after bundling | the shebang line was removed | add `#!/usr/bin/env bash` first |

---

## 💡 Habits of pro coders

1. **Thin `bin/`, fat `lib/`**, one concern per module.
2. **Guard, namespace, no output, no exit** in every library.
3. **`BASH_SOURCE[0]` + `readlink -f`** for every path to your own files.
4. **One documented config order**, and parse configuration instead of sourcing it.
5. **Generate help** from the command registry; return exit code 2 for usage errors.
6. **Make everything testable** by sourcing modules (Lesson 45).
7. **Treat plugins as trusted code**; check permissions or use separate executables.
8. **Ship a bundle**, a version number, and a README with exit codes.

## 📚 Extra resources

- **google.github.io/styleguide/shellguide.html** (structure, naming, `main`)
- **12factor.net/config** (configuration through the environment)
- **specifications.freedesktop.org/basedir-spec** (XDG directories)
- **sysexits.h** (`man 3 sysexits`): standard exit codes such as 64 and 78
- **github.com/bats-core/bats-core**, **github.com/kward/shunit2** (testing modules)
- **github.com/basherpm/basher**, **bashly.dannyb.co** (frameworks that generate such structure)

## 🧠 Self-check

1. What goes in `bin/`, what in `lib/`, what in `plugins/`?
2. What are the four properties of a good library module?
3. What is the precedence of configuration sources?
4. Why parse a `.env` file rather than `source` it?
5. How does a registry make `--help` always correct?
6. What does a bundler do, and what must you test?

## ➡️ Next: Lesson 44 — Terminal UIs (`tput`, ANSI colours, spinners, progress bars, `select` menus, `read -n1`, `fzf`, `whiptail`)
