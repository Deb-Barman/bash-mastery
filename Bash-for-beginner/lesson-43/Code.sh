#!/usr/bin/env bash
# ==========================================================
# Lesson 43 - Code.sh
# Topic : architecture of a real Bash project: bin/ + lib/
#         modules with guards and namespaces, config layers
#         (defaults < ini < .env < environment < flags), a safe
#         .env parser, subcommand dispatch with generated help,
#         plugins, symlink-safe paths, and a bundler
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson43-demo.
#         It writes a small project ("taskr") there, runs it,
#         and removes everything at the end.
# Needs : Bash 4.3+ and coreutils (readlink -f)
# ==========================================================

DEMO="$HOME/bash-practice/lesson43-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

export LC_ALL=C NO_COLOR=1
check() { printf '   %-50s -> %s\n' "$1" "$2"; }
yesno() { if "$@" > /dev/null 2>&1; then echo yes; else echo no; fi; }

# ==========================================================
# Write the project
# ==========================================================
mkdir -p taskr/bin taskr/lib taskr/plugins taskr/etc taskr/tests
cd taskr || exit 1

cat > lib/log.sh << 'EOF'
# lib/log.sh : logging helpers. Source me; do not run me.
[[ -n ${_TASKR_LOG_LOADED:-} ]] && return 0
_TASKR_LOG_LOADED=1

log::_emit() { local level=$1; shift; printf '%s: %s\n' "$level" "$*" >&2; }
log::info()  { log::_emit info "$@"; }
log::warn()  { log::_emit warning "$@"; }
log::err()   { log::_emit error "$@"; }
log::debug() { [[ ${TASKR_DEBUG:-0} == 1 ]] && log::_emit debug "$@"; return 0; }
log::die()   { log::err "$@"; exit "${DIE_CODE:-1}"; }       # only bin/ and commands may exit
EOF

cat > lib/config.sh << 'EOF'
# lib/config.sh : layered configuration
#   precedence (lowest -> highest):  built-in defaults < ini file < .env file < environment < flags
[[ -n ${_TASKR_CONFIG_LOADED:-} ]] && return 0
_TASKR_CONFIG_LOADED=1

declare -gA CFG=()

config::defaults() {
    CFG[data.dir]="${XDG_DATA_HOME:-$HOME/.local/share}/taskr"
    CFG[ui.greeting]="hello"
    CFG[ui.max_items]="20"
}

# config::load_ini FILE : [section] + key = value lines -> CFG[section.key]
config::load_ini() {
    local file=$1 section="" line key value
    [[ -r $file ]] || return 0
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%%[#;]*}                                   # strip comments
        line=${line#"${line%%[![:space:]]*}"}                 # trim left
        line=${line%"${line##*[![:space:]]}"}                 # trim right
        [[ -z $line ]] && continue
        if [[ $line =~ ^\[([A-Za-z0-9_.-]+)\]$ ]]; then
            section=${BASH_REMATCH[1]}
        elif [[ $line =~ ^([A-Za-z0-9_.-]+)[[:space:]]*=[[:space:]]*(.*)$ ]]; then
            key=${BASH_REMATCH[1]}; value=${BASH_REMATCH[2]}
            CFG["${section:+$section.}$key"]=$value
        else
            log::warn "$file: ignoring line: $line"
        fi
    done < "$file"
}

# config::load_dotenv FILE : KEY=VALUE lines -> exported variables. NEVER `source`d: nothing is executed.
config::load_dotenv() {
    local file=$1 line key value
    [[ -r $file ]] || return 0
    while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
        if [[ $line =~ ^[[:space:]]*(export[[:space:]]+)?([A-Z_][A-Z0-9_]*)=(.*)$ ]]; then
            key=${BASH_REMATCH[2]}; value=${BASH_REMATCH[3]}
            if [[ $value =~ ^\"(.*)\"$ || $value =~ ^\'(.*)\'$ ]]; then value=${BASH_REMATCH[1]}; fi
            [[ -n ${!key+x} ]] && continue                    # a real environment variable wins
            export "$key=$value"
        else
            log::warn "$file: ignoring line: $line"
        fi
    done < "$file"
}

# config::get section.key : environment TASKR_SECTION_KEY wins over the ini value
config::get() {
    local key=$1 env_name
    env_name="TASKR_$(tr '[:lower:].' '[:upper:]_' <<< "$key")"
    if [[ -n ${!env_name+x} ]]; then printf '%s\n' "${!env_name}"; else printf '%s\n' "${CFG[$key]:-}"; fi
}
EOF

cat > lib/cli.sh << 'EOF'
# lib/cli.sh : subcommand registry, dispatch, generated help
[[ -n ${_TASKR_CLI_LOADED:-} ]] && return 0
_TASKR_CLI_LOADED=1

declare -gA CLI_HELP=()

cli::register() { CLI_HELP["$1"]=$2; }                      # cli::register NAME "description"

cli::usage() {
    local name
    printf 'Usage: %s [-v|--verbose] [-V|--version] [-h|--help] COMMAND [ARGS]\n\nCommands:\n' "${PROG:-taskr}"
    while IFS= read -r name; do
        printf '  %-10s %s\n' "$name" "${CLI_HELP[$name]}"
    done < <(printf '%s\n' "${!CLI_HELP[@]}" | sort)
}

cli::dispatch() {
    local cmd
    while (( $# )); do
        case $1 in
            -h|--help)    cli::usage; return 0 ;;
            -V|--version) echo "${PROG:-taskr} ${VERSION:-0.0.0}"; return 0 ;;
            -v|--verbose) export TASKR_DEBUG=1; shift ;;
            --)           shift; break ;;
            -*)           log::err "unknown option: $1"; return 2 ;;
            *)            break ;;
        esac
    done
    cmd=${1:-}
    [[ -n $cmd ]] || { cli::usage; return 2; }
    shift
    if declare -F "cmd::$cmd" > /dev/null; then
        "cmd::$cmd" "$@"
    else
        log::err "unknown command: $cmd (try --help)"
        return 2
    fi
}
EOF

cat > plugins/hello.sh << 'EOF'
# plugins/hello.sh : adds a "hello" command. Plugins are trusted code: they are SOURCED.
cmd::hello() { echo "$(config::get ui.greeting), ${1:-world}!"; }
cli::register hello "print a greeting (from a plugin)"
EOF

cat > etc/taskr.ini << 'EOF'
; default configuration
[ui]
greeting = hi there      ; trailing comments are stripped
max_items = 5

[data]
dir = /tmp/should-be-overridden
EOF

cat > bin/taskr << 'EOF'
#!/usr/bin/env bash
# bin/taskr : the entry point. It only wires things together.
set -euo pipefail

# Resolve the real location even when started through a symlink, from any directory
SOURCE=${BASH_SOURCE[0]}
ROOT=$(cd "$(dirname "$(readlink -f "$SOURCE")")/.." && pwd)
readonly ROOT
readonly PROG=taskr
readonly VERSION=1.2.0

# shellcheck source=/dev/null
for lib in log config cli; do source "$ROOT/lib/$lib.sh"; done

config::defaults
config::load_ini "${TASKR_CONFIG:-$ROOT/etc/taskr.ini}"
config::load_dotenv "${TASKR_ENV:-.env}"

store() { printf '%s/tasks.txt\n' "$(config::get data.dir)"; }

cmd::add() {
    [[ $# -ge 1 ]] || { log::err "usage: taskr add TEXT"; return 2; }
    mkdir -p "$(dirname "$(store)")"
    local id=$(( $(wc -l 2> /dev/null < "$(store)" || echo 0) + 1 ))      # 2> BEFORE <, so a missing file is silent
    printf '%s|open|%s\n' "$id" "$*" >> "$(store)"
    echo "added #$id"
}
cmd::list() {
    local max; max=$(config::get ui.max_items)
    [[ -r $(store) ]] || { echo "(no tasks)"; return 0; }
    awk -F'|' -v max="$max" 'NR <= max { printf "%s [%s] %s\n", $1, ($2 == "done" ? "x" : " "), $3 }' "$(store)"
}
cmd::done() {
    [[ $# -eq 1 && $1 =~ ^[0-9]+$ ]] || { log::err "usage: taskr done ID"; return 2; }
    grep -q "^$1|" "$(store)" 2> /dev/null || log::die "no such task: $1"
    sed -i "s/^$1|open|/$1|done|/" "$(store)"
    echo "completed #$1"
}
cli::register add  "add a task:   taskr add TEXT"
cli::register list "list tasks"
cli::register done "complete a task: taskr done ID"

for plugin in "$ROOT"/plugins/*.sh; do
    [[ -e $plugin ]] || continue
    log::debug "loading plugin ${plugin##*/}"
    # shellcheck source=/dev/null
    source "$plugin"
done

cli::dispatch "$@"
EOF
chmod +x bin/taskr
cd "$DEMO" || exit 1
export TASKR_CONFIG="$DEMO/taskr/etc/taskr.ini"
export TASKR_DATA_DIR="$DEMO/data/taskr"          # the environment beats the ini file's data.dir
T="$DEMO/taskr/bin/taskr"

# ==========================================================
echo "== Part 1: the layout =="
check 'folders of the project' "$(cd taskr && ls | tr '\n' ' ')"
check 'one module per concern in lib/' "$(ls taskr/lib | tr '\n' ' ')"
check 'lines per file: bin/taskr vs lib/*' "$(wc -l < taskr/bin/taskr | tr -d ' ') vs $(cat taskr/lib/*.sh | wc -l | tr -d ' ')"
check 'every file passes bash -n (syntax check)' "$(for f in taskr/bin/taskr taskr/lib/*.sh taskr/plugins/*.sh; do bash -n "$f" || echo "BAD $f"; done | wc -l | tr -d ' ') errors"
echo ""

echo "== Part 2: generated help, version, errors =="
"$T" --help | sed 's/^/   /'
check 'taskr --version' "$("$T" --version)"
check 'unknown command: message and exit status' "$("$T" frobnicate 2>&1; echo "status $?" | tr '\n' ' ')"
check 'unknown option: exit status' "$("$T" --nope > /dev/null 2>&1; echo "$?")"
check 'no command: usage + status 2' "$("$T" > /dev/null 2>&1; echo "$?")"
echo ""

echo "== Part 3: a session =="
cd "$DEMO" || exit 1
check 'list on a fresh install' "$("$T" list)"
"$T" add buy milk > /dev/null
"$T" add write the report > /dev/null
check 'add' "$("$T" add call Asha)"
check 'list (max_items=5 comes from the ini file)' "$("$T" list | tr '\n' ';')"
check 'done 2' "$("$T" 'done' 2)"
check 'list shows [x] for done' "$("$T" list | sed -n 2p)"
check 'done with a bad id: exit status' "$("$T" 'done' abc 2> /dev/null; echo $?)"
check 'done with a missing id: message' "$("$T" 'done' 99 2>&1 | head -1)"
check 'data went where TASKR_DATA_DIR says (env beats ini)' "$(yesno [ -f "$DEMO/data/taskr/tasks.txt" ])"
echo ""

echo "== Part 4: configuration layers =="
check 'ini value (ui.greeting)' "$("$T" hello Asha)"
check 'env var TASKR_UI_GREETING beats the ini file' "$(TASKR_UI_GREETING=howdy "$T" hello Asha)"
printf '%s\n' '# comment' 'TASKR_UI_GREETING=from-dotenv' 'export TASKR_UI_MAX_ITEMS="2"' > .env
check '.env file beats the ini file' "$("$T" hello Asha)"
check '.env: max_items=2 limits the list' "$("$T" list | wc -l | tr -d ' ') lines"
check 'a real env var beats .env' "$(TASKR_UI_GREETING=real "$T" hello Asha)"
echo "-- the .env parser never executes anything --"
printf '%s\n' 'SAFE=1' 'EVIL=$(touch pwned.txt)' 'also bad line here' 'TASKR_UI_GREETING=`touch pwned2.txt`' > .env
"$T" hello Asha 2> warn.txt | sed 's/^/   greeting printed literally: /'
check 'no command was executed' "$(yesno [ ! -e pwned.txt -a ! -e pwned2.txt ])"
check 'invalid line reported' "$(grep -c 'ignoring line' warn.txt) warning"
rm -f .env
check 'ini comments and spaces were parsed' "$(cd "$DEMO" && source taskr/lib/log.sh && source taskr/lib/config.sh && config::defaults && config::load_ini taskr/etc/taskr.ini && echo "[${CFG[ui.greeting]}] [${CFG[ui.max_items]}]")"
echo ""

echo "== Part 5: plugins and verbose mode =="
check 'plugin command appears in --help' "$("$T" --help | grep -c hello) line"
check 'TASKR_DEBUG=1 (read early) shows plugin loading' "$(TASKR_DEBUG=1 "$T" list 2>&1 > /dev/null | head -1)"
check '-v is parsed LATER, so it misses plugin loading' "$("$T" -v list 2>&1 > /dev/null | grep -c 'loading plugin') lines"
mkdir -p "$DEMO/extra"
cat > taskr/plugins/count.sh << 'EOF'
cmd::count() { local n=0; [[ -r $(store) ]] && n=$(wc -l < "$(store)"); echo "$n tasks"; }
cli::register count "count tasks (from a plugin)"
EOF
check 'dropping a file into plugins/ adds a command' "$("$T" count)"
rm taskr/plugins/count.sh
echo ""

echo "== Part 6: paths work from anywhere, even through a symlink =="
mkdir -p "$DEMO/elsewhere/bin"
ln -s "$T" "$DEMO/elsewhere/bin/tk"
check 'run through a symlink in another folder' "$(cd / && "$DEMO/elsewhere/bin/tk" --version)"
check 'run via PATH' "$(PATH="$DEMO/elsewhere/bin:$PATH" tk --version)"
check 'run with a relative path from another cwd' "$(cd "$DEMO/taskr/lib" && ../bin/taskr --version)"
echo ""

echo "== Part 7: bundling into ONE distributable file =="
cat > bundle.sh << 'EOF'
#!/usr/bin/env bash
# bundle.sh : inline lib/*.sh into one file (so users can copy a single script)
set -euo pipefail
root=$1 out=$2
{
    echo '#!/usr/bin/env bash'
    echo '# BUNDLED FILE: generated, do not edit'
    for f in log config cli; do
        printf '\n# ---- lib/%s.sh ----\n' "$f"
        grep -v '^# lib/' "$root/lib/$f.sh"
    done
    printf '\n# ---- bin/taskr ----\n'
    sed -e '1,/^# shellcheck source=/{/^SOURCE=/d;/^ROOT=/d;/^readonly ROOT/d;/^# Resolve/d}' \
        -e '/^for lib in log config cli/d' \
        -e 's#"\$ROOT/etc/taskr.ini"#"/nonexistent"#' \
        -e '/^for plugin in/,/^done/d' \
        -e '/^#!\/usr\/bin\/env bash/d' "$root/bin/taskr"
} > "$out"
chmod +x "$out"
EOF
chmod +x bundle.sh
./bundle.sh taskr dist-taskr
check 'bundle size in lines' "$(wc -l < dist-taskr | tr -d ' ')"
check 'bundle passes bash -n' "$(yesno bash -n dist-taskr)"
check 'bundle runs on its own' "$(cd / && "$DEMO/dist-taskr" --version)"
check 'bundle: add and list (own data folder)' "$(TASKR_DATA_DIR="$DEMO/data2" "$DEMO/dist-taskr" add bundled | tr -d '\n'; echo -n ' / '; TASKR_DATA_DIR="$DEMO/data2" "$DEMO/dist-taskr" list)"
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
