#!/usr/bin/env bash
# ==========================================================
# Lesson 28 - Code.sh
# Topic : subshells, scope and the environment: ( ) vs { },
#         the pipeline trap, export, declare, dynamic scope,
#         source vs run, the main guard, PATH, umask
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson28-demo
#         and cleans up after itself.
# Needs : Bash 4.2+ (Linux, WSL, macOS with Bash 4+)
# ==========================================================
# shellcheck disable=SC2030,SC2031,SC2034,SC2155,SC2016   # intentional: lesson shows the pitfalls

DEMO="$HOME/bash-practice/lesson28-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1
START_DIR=$PWD

show() { printf '   %-38s -> %s\n' "$1" "$2"; }

# --- PART 1: a subshell is a COPY ---------------------------
echo "== Part 1: changes inside ( ) do not come back =="
x=1
mkdir sub
(
    x=99
    cd sub || exit 1
    echo "   inside : x=$x  pwd=${PWD##*/}"
)
echo "   outside: x=$x  pwd=${PWD##*/}"
echo "   (the subshell changed its OWN copy of x and its OWN folder)"
echo ""

# --- PART 2: who am I? ($$ vs $BASHPID) ---------------------
echo "== Part 2: \$\$ never changes, \$BASHPID does =="
parent_pid=$$
inner=$( echo "$$ $BASHPID" )
read -r inner_dollar inner_bashpid <<< "$inner"
show '$$ same inside $( )?'         "$([[ $inner_dollar == "$parent_pid" ]] && echo yes || echo no)"
show '$BASHPID differs inside $( )?' "$([[ $inner_bashpid != "$BASHPID" ]] && echo yes || echo no)"
show 'BASH_SUBSHELL here'            "$BASH_SUBSHELL"
( show 'BASH_SUBSHELL inside ( )' "$BASH_SUBSHELL" )
show 'BASH_SUBSHELL inside $( )'     "$(echo "$BASH_SUBSHELL")"
show 'BASH_SUBSHELL inside $( ( ) )' "$( ( echo "$BASH_SUBSHELL" ) )"
echo ""

# --- PART 3: ( ) versus { } ---------------------------------
echo "== Part 3: ( ) isolates, { } only groups =="
y=1
( y=2 )
show 'after ( y=2 )'  "y=$y"
{ y=3; }
show 'after { y=3; }' "y=$y"
{ echo "line A"; echo "line B"; } > group.txt
show '{ ...; } > file (one redirect)' "$(wc -l < group.txt) lines in group.txt"
(
    umask 077
    touch private.txt
)
touch normal.txt
show 'umask 077 inside ( ) only' "private=$(stat -c %a private.txt 2>/dev/null || stat -f %Lp private.txt) normal=$(stat -c %a normal.txt 2>/dev/null || stat -f %Lp normal.txt)"
(
    set -e
    false
    echo "   (not printed: set -e stopped this subshell)"
)
echo "   subshell exit status: $?   (the script itself keeps going)"
(
    set -e
    false
    echo "   printed anyway! set -e is ignored when the subshell is followed by ||"
) || true
(
    IFS=,
    set -- a b c
    echo "   IFS=, only inside: \"\$*\" = $*"
)
echo ""

# --- PART 4: the pipeline trap ------------------------------
echo "== Part 4: every part of a pipeline is a subshell =="
count=0
printf '%s\n' a b c | while read -r _; do (( count++ )); done
show 'pipe into while: count'        "$count"
count=0
while read -r _; do (( count++ )); done < <(printf '%s\n' a b c)
show 'while ... done < <(cmd): count' "$count"
count=0
while read -r _; do (( count++ )); done <<< "$(printf '%s\n' a b c)"
show 'while ... <<< "$(cmd)": count'  "$count"
count=0
shopt -s lastpipe
printf '%s\n' a b c | while read -r _; do (( count++ )); done
shopt -u lastpipe
show 'shopt -s lastpipe: count'       "$count   (scripts only: needs job control off)"
echo ""

# --- PART 5: export and the environment ---------------------
echo "== Part 5: shell variables vs environment variables =="
plain="not exported"
export shared="exported"
child() { bash -c 'echo "${plain:-<unset>} | ${shared:-<unset>}"'; }
show 'child sees plain | shared'  "$(child)"
show 'one-shot: V=1 cmd'          "$(V=once bash -c 'echo $V')  then in parent: [${V:-}]"
show 'env -i (empty environment)' "$(env -i bash -c 'echo "HOME=[${HOME:-}]"')"
show 'env -u shared'              "$(env -u shared bash -c 'echo "${shared:-<unset>}"')"
bash -c 'shared=changed-in-child'
show 'child changed it, parent sees' "$shared"
show 'exported? (declare -p)'     "$(declare -p shared | cut -d' ' -f1-2)"
echo ""

# --- PART 6: declare, readonly ------------------------------
echo "== Part 6: declare attributes =="
declare -i num=5
num="num + 10"
show 'declare -i: num="num + 10"' "$num"
declare -u shout="loud"
show 'declare -u (auto UPPER)'    "$shout"
declare -l quiet="QUIET"
show 'declare -l (auto lower)'    "$quiet"
declare -r PI=3.14159
( PI=3 ) 2>&1 | sed 's/^/   readonly error: /'
declare -a list=(a b c)
declare -A map=([k]=v)
show 'declare -p list'            "$(declare -p list)"
show 'declare -p map'             "$(declare -p map)"
set_global() { declare -g from_function="set inside a function"; }
set_global
show 'declare -g inside a function' "$from_function"
echo ""

# --- PART 7: local and dynamic scope ------------------------
echo "== Part 7: Bash scope is DYNAMIC =="
level="global"
inner_fn() { echo "$level"; }
outer_fn() {
    local level="outer's local"
    inner_fn
}
show 'inner_fn called from outer_fn' "$(outer_fn)"
show 'inner_fn called from top level' "$(inner_fn)"
echo "   (a called function sees the CALLER's locals, unlike Python)"
echo ""

# --- PART 8: source versus run ------------------------------
echo "== Part 8: source runs in YOUR shell =="
cat > lib.sh << 'EOF'
LIB_LOADED=yes
greet() { echo "hello from lib, $1"; }
cd /tmp
EOF
bash lib.sh
show 'ran as a program: LIB_LOADED' "${LIB_LOADED:-<unset>}   pwd=${PWD##*/}"
# shellcheck disable=SC1091
source ./lib.sh
show 'sourced: LIB_LOADED'          "${LIB_LOADED:-<unset>}   pwd=${PWD##*/}"
show 'sourced function greet'       "$(greet Asha)"
cd "$START_DIR" || exit 1

cat > tool.sh << 'EOF'
#!/usr/bin/env bash
add() { echo $(( $1 + $2 )); }
main() { echo "tool.sh ran as a program: $(add 2 3)"; }
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
EOF
bash tool.sh | sed 's/^/   /'
# shellcheck disable=SC1091
source ./tool.sh
show 'sourced tool.sh: add 40 2'    "$(add 40 2)   (main did NOT run)"
echo ""

# --- PART 9: local x=$(cmd) hides failures ------------------
echo "== Part 9: the 'local x=\$(cmd)' trap =="
bad() {
    local out=$(false)
    echo "$?"
}
good() {
    local out
    out=$(false)
    echo "$?"
}
show 'local out=$(false); status'  "$(bad)   (wrong: local succeeded)"
show 'local out; out=$(false)'     "$(good)   (right: the real status)"
echo ""

# --- PART 10: PATH ------------------------------------------
echo "== Part 10: PATH =="
mkdir -p mybin
printf '#!/usr/bin/env bash\necho "my private tool"\n' > mybin/mytool
chmod +x mybin/mytool
show 'mytool before PATH change' "$(command -v mytool > /dev/null && echo found || echo 'not found')"
PATH="$PWD/mybin:$PATH"
show 'mytool after prepending'   "$(mytool)"
dedupe_path() {
    local IFS=: dir out=""
    local -A seen=()
    for dir in $PATH; do
        [[ -n $dir && -z ${seen[$dir]:-} ]] || continue
        seen[$dir]=1
        out="${out:+$out:}$dir"
    done
    echo "$out"
}
PATH="$PATH:$PWD/mybin:$PWD/mybin"
before=$(tr ':' '\n' <<< "$PATH" | grep -c "mybin")
PATH=$(dedupe_path)
after=$(tr ':' '\n' <<< "$PATH" | grep -c "mybin")
show 'mybin entries: before -> after' "$before -> $after"
show 'LC_ALL=C sort (UPPER first)' "$(printf '%s\n' b A a B | LC_ALL=C sort | tr '\n' ' ')"
echo ""

# --- CLEANUP ------------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
