#!/usr/bin/env bash
# ==========================================================
# Lesson 40 - Code.sh
# Topic : driving Docker from Bash: wrapper with a dry-run
#         mode, existence/running checks, --format templates,
#         waiting for health, label-based cleanup, running
#         tools in containers, safe entrypoint scripts
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson40-demo.
#         It uses a MOCK "docker" program that it writes
#         itself, so it never touches your real containers
#         and works even if Docker is not installed.
#         A tiny read-only check of the real Docker is done
#         only if it is installed and running.
# Needs : Bash 4+
# ==========================================================

DEMO="$HOME/bash-practice/lesson40-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO/bin"
cd "$DEMO" || exit 1

export LC_ALL=C
check() { printf '   %-52s -> %s\n' "$1" "$2"; }
yesno() { if "$@" > /dev/null 2>&1; then echo yes; else echo no; fi; }

# --- the mock docker ---------------------------------------
# State is stored as one file per container in $MOCK_STATE:
#   line 1 image | line 2 status | line 3 labels | line 4 health-after N | line 5 inspect counter
cat > bin/docker << 'MOCK'
#!/usr/bin/env bash
S=${MOCK_STATE:?}
mkdir -p "$S"
cmd=${1:-}; shift || true

fmt() {                       # fmt NAME TEMPLATE
    local n=$1 t=$2 img st id
    img=$(sed -n 1p "$S/$n"); st=$(sed -n 2p "$S/$n")
    id=$(printf '%s' "$n" | sha256sum | cut -c1-12)
    t=${t//\{\{.Names\}\}/$n}; t=${t//\{\{.Image\}\}/$img}
    t=${t//\{\{.Status\}\}/$st}; t=${t//\{\{.ID\}\}/$id}
    printf '%s\n' "$t"
}

case $cmd in
  version) echo "mock-27.0" ;;
  run)
    name=""; label=""; after=0; img=""
    while (( $# )); do
        case $1 in
            --name) name=$2; shift 2 ;;
            --label) label=$2; shift 2 ;;
            --health-after) after=$2; shift 2 ;;
            -d|--rm|-it) shift ;;
            -*) shift ;;
            *) img=$1; shift; break ;;
        esac
    done
    [[ -n $name ]] || name="mock_$RANDOM"
    [[ -e $S/$name ]] && { echo "docker: name $name already in use" >&2; exit 125; }
    printf '%s\nUp 1 second\n%s\n%s\n0\n' "$img" "$label" "$after" > "$S/$name"
    printf '%s\n' "$(printf '%s' "$name" | sha256sum | cut -c1-12)" ;;
  ps)
    all=0; quiet=0; format="{{.Names}}"; flabel=""; fstatus=""
    while (( $# )); do
        case $1 in
            -a) all=1; shift ;;
            -q) quiet=1; shift ;;
            --format) format=$2; shift 2 ;;
            --filter) case $2 in label=*) flabel=${2#label=} ;; status=*) fstatus=${2#status=} ;; esac; shift 2 ;;
            *) shift ;;
        esac
    done
    for f in "$S"/*; do
        [[ -e $f ]] || continue
        n=$(basename "$f"); st=$(sed -n 2p "$f"); lb=$(sed -n 3p "$f")
        [[ $all == 0 && $st != Up* ]] && continue
        [[ -n $flabel && $lb != "$flabel" ]] && continue
        [[ -n $fstatus && $st != "$fstatus"* ]] && continue
        if (( quiet )); then printf '%s\n' "$(printf '%s' "$n" | sha256sum | cut -c1-12)"; else fmt "$n" "$format"; fi
    done | sort ;;
  inspect)
    [[ $1 == -f || $1 == --format ]] && { t=$2; shift 2; }
    n=$1
    [[ -e $S/$n ]] || { echo "Error: No such object: $n" >&2; exit 1; }
    case $t in
        *State.Status*) st=$(sed -n 2p "$S/$n"); case $st in Up*) echo running ;; *) echo exited ;; esac ;;
        *State.Health.Status*)
            after=$(sed -n 4p "$S/$n"); calls=$(sed -n 5p "$S/$n"); calls=$((calls + 1))
            sed -i "5s/.*/$calls/" "$S/$n"
            if (( after == 0 )); then echo none; elif (( calls >= after )); then echo healthy; else echo starting; fi ;;
        *) echo "{}" ;;
    esac ;;
  stop) [[ -e $S/$1 ]] || exit 1; sed -i '2s/.*/Exited (0) 1 second ago/' "$S/$1"; echo "$1" ;;
  rm)
    [[ $1 == -f ]] && shift
    [[ -e $S/$1 ]] || { echo "Error: No such container: $1" >&2; exit 1; }
    rm "$S/$1"; echo "$1" ;;
  logs) [[ -e $S/$1 ]] || exit 1; printf '%s\n' "starting service" "listening on :8080" "ready" ;;
  *) echo "mock docker: unsupported command: $cmd" >&2; exit 1 ;;
esac
MOCK
chmod +x bin/docker
export MOCK_STATE="$DEMO/state"

# --- PART 1: a wrapper with a dry-run switch ---------------
echo "== Part 1: one wrapper function for every Docker call =="
DOCKER=${DOCKER:-"$DEMO/bin/docker"}
DRY_RUN=${DRY_RUN:-0}
dk() {                          # dk ARGS... : run docker, or only print the command
    if (( DRY_RUN )); then
        printf '   [dry-run] docker'; printf ' %q' "$@"; printf '\n'
    else
        "$DOCKER" "$@"
    fi
}
check 'mock docker version' "$("$DOCKER" version)"
DRY_RUN=1 dk run -d --name web --label app=demo -p 8080:80 nginx:1.27
DRY_RUN=1 dk run --rm -v "/my data:/data" alpine ls /data
echo "   (printf %q quotes each argument, so spaces in paths stay visible and safe)"
echo ""

# --- PART 2: existence and state checks --------------------
echo "== Part 2: does it exist? is it running? =="
container_exists() { "$DOCKER" inspect "$1" > /dev/null 2>&1; }
container_running() { [[ $("$DOCKER" inspect -f '{{.State.Status}}' "$1" 2> /dev/null) == running ]]; }
container_status() { "$DOCKER" inspect -f '{{.State.Status}}' "$1" 2> /dev/null || echo missing; }
check 'before creating: container_exists web' "$(yesno container_exists web)"
id=$(dk run -d --name web --label app=demo nginx:1.27)
check 'run -d prints the container ID (12 chars here)' "${#id}"
check 'after creating: container_exists web' "$(yesno container_exists web)"
check 'container_running web' "$(yesno container_running web)"
check 'run again with the same name fails (exit 125)' "$("$DOCKER" run -d --name web nginx 2> /dev/null; echo "status $?")"
dk stop web > /dev/null
check 'after stop: container_status web' "$(container_status web)"
check 'unknown container: container_status ghost' "$(container_status ghost)"
echo ""

# --- PART 3: --format and filters --------------------------
echo "== Part 3: --format templates and --filter =="
dk run -d --name db --label app=demo --health-after 3 postgres:16 > /dev/null
dk run -d --name cache --label app=other redis:7 > /dev/null
check 'ps -a --format {{.Names}}' "$("$DOCKER" ps -a --format '{{.Names}}' | tr '\n' ' ')"
check 'ps (running only)' "$("$DOCKER" ps --format '{{.Names}}' | tr '\n' ' ')"
check 'ps -a --format "{{.Names}} {{.Image}}"' "$("$DOCKER" ps -a --format '{{.Names}} {{.Image}}' | tr '\n' ',')"
check 'ps -a --filter label=app=demo' "$("$DOCKER" ps -a --filter label=app=demo --format '{{.Names}}' | tr '\n' ' ')"
check 'ps -a --filter status=Exited' "$("$DOCKER" ps -a --filter status=Exited --format '{{.Names}}' | tr '\n' ' ')"
check 'ps -a -q counts containers (IDs only)' "$("$DOCKER" ps -a -q | wc -l | tr -d ' ')"
mapfile -t names < <("$DOCKER" ps -a --format '{{.Names}}')
check 'mapfile gives a Bash array of names' "${#names[@]} items: ${names[*]}"
echo ""

# --- PART 4: wait until healthy ----------------------------
echo "== Part 4: wait for a health check, with a timeout =="
wait_healthy() {                # wait_healthy NAME TIMEOUT_SECONDS
    local name=$1 timeout=$2 status i
    for (( i = 0; i < timeout * 10; i++ )); do
        status=$("$DOCKER" inspect -f '{{.State.Health.Status}}' "$name" 2> /dev/null) || { echo "no such container"; return 2; }
        case $status in
            healthy) echo "healthy after $(( i + 1 )) checks"; return 0 ;;
            none)    echo "no health check defined"; return 3 ;;
        esac
        sleep 0.05
    done
    echo "timed out (last status: $status)"
    return 1
}
check 'db becomes healthy (mock: after 3 inspections)' "$(wait_healthy db 5)"
check 'a container without HEALTHCHECK' "$(wait_healthy cache 2)"
check 'a container that does not exist' "$(wait_healthy ghost 2)"
dk run -d --name slow --health-after 100000 app:1 > /dev/null
check 'a container that never gets healthy' "$(wait_healthy slow 1)"
echo ""

# --- PART 5: label-based cleanup ---------------------------
echo "== Part 5: remove only what YOU created =="
cleanup_app() {                 # cleanup_app LABEL : remove containers with app=LABEL
    local label=$1 n count=0
    while IFS= read -r n; do
        [[ -n $n ]] || continue
        "$DOCKER" rm -f "$n" > /dev/null && count=$(( count + 1 ))
    done < <("$DOCKER" ps -a --filter "label=app=$label" --format '{{.Names}}')
    echo "removed $count"
}
check 'before cleanup' "$("$DOCKER" ps -a --format '{{.Names}}' | tr '\n' ' ')"
check 'cleanup_app demo' "$(cleanup_app demo)"
check 'after cleanup (other apps untouched)' "$("$DOCKER" ps -a --format '{{.Names}}' | tr '\n' ' ')"
check 'removing a missing container fails cleanly' "$("$DOCKER" rm -f ghost > /dev/null 2>&1; echo "status $?")"
echo "   (never run 'docker system prune -a --volumes' in a script: it removes EVERYTHING unused)"
echo ""

# --- PART 6: run a tool without installing it --------------
echo "== Part 6: a command line for 'run a tool in a container' =="
tool_in_container() {           # tool_in_container IMAGE CMD... : mount the current folder
    local image=$1; shift
    DRY_RUN=1 dk run --rm -u "$(id -u):$(id -g)" -v "$PWD:/work" -w /work "$image" "$@"
}
show_cmd() { sed -e "s#$PWD#\$PWD#" -e 's/-u [0-9]*:[0-9]*/-u UID:GID/'; }
tool_in_container koalaman/shellcheck:stable shellcheck script.sh | show_cmd
tool_in_container python:3.12-slim python -m json.tool data.json | show_cmd
echo "   -u UID:GID keeps files created in the container owned by YOU, not root"
echo ""

# --- PART 7: an entrypoint script --------------------------
echo "== Part 7: entrypoint.sh for a container =="
cat > entrypoint.sh << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
: "${APP_ENV:?APP_ENV must be set}"            # fail early on a missing setting
echo "starting in $APP_ENV mode (entrypoint pid=$$)"
# ... setup work: render config, wait for dependencies, run migrations ...
exec "$@"                                      # replace the shell with the real program
EOF
chmod +x entrypoint.sh
check 'APP_ENV missing: refuses to start' "$(./entrypoint.sh echo hi 2>&1 | sed 's/^[^:]*: line [0-9]*: //'; echo)"
check 'APP_ENV set: runs the real command' "$(APP_ENV=prod ./entrypoint.sh echo "server up" | tail -1)"
out=$(APP_ENV=prod ./entrypoint.sh bash -c 'echo "command pid=$$"')
check 'exec: the command has the SAME PID as the entrypoint' "$(yesno [ "$(grep -o 'pid=[0-9]*' <<< "$out" | sort -u | wc -l)" = 1 ])"
echo ""

# --- PART 8: the real Docker (read-only) -------------------
echo "== Part 8: the real Docker, if present (read-only) =="
if command -v docker > /dev/null 2>&1 && docker info > /dev/null 2>&1; then
    check 'real docker client version' "$(docker version --format '{{.Client.Version}}' 2> /dev/null | cut -d. -f1) (major)"
    check 'real docker ps works' "$(yesno docker ps)"
else
    echo "   (Docker is not installed or its daemon is not running: that is fine, the demo used the mock)"
fi
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
