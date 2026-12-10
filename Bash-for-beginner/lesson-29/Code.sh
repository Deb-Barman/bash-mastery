#!/usr/bin/env bash
# ==========================================================
# Lesson 29 - Code.sh
# Topic : advanced functions: returning values (3 ways),
#         namerefs, callbacks (map/filter/reduce), recursion,
#         FUNCNAME stack, libraries with guards and namespaces,
#         wrappers (retry, timed), memoization, export -f
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson29-demo
#         and cleans up after itself.
# Needs : Bash 4.3+ (namerefs)
# ==========================================================
# shellcheck disable=SC2034,SC2154,SC2264   # namerefs hide assignments; deep() recurses on purpose

DEMO="$HOME/bash-practice/lesson29-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

show() { printf '   %-36s -> %s\n' "$1" "$2"; }

# --- PART 1: three ways to "return" a value ----------------
echo "== Part 1: status, output, nameref =="

# 1. exit STATUS = success/failure only (0-255)
is_even() { (( $1 % 2 == 0 )); }
is_even 4 && show 'is_even 4 (status 0)' "true"
is_even 5 || show 'is_even 5 (status 1)' "false"

# 2. OUTPUT captured with $( ): simple, but costs a subshell
square_out() { echo $(( $1 * $1 )); }
show 'result=$(square_out 7)' "$(square_out 7)"

# 3. NAMEREF: write straight into the caller's variable, no subshell
square_ref() {                  # square_ref NUMBER VARNAME
    local -n _out=$2
    _out=$(( $1 * $1 ))
}
square_ref 9 answer
show 'square_ref 9 answer' "answer=$answer"

# 4. REPLY convention (like the built-in read)
square_reply() { REPLY=$(( $1 * $1 )); }
square_reply 12
show 'square_reply 12 -> $REPLY' "$REPLY"
echo ""

# --- PART 2: namerefs with arrays --------------------------
echo "== Part 2: arrays by name =="
fill_range() {                  # fill_range START END ARRAYNAME
    local -n _arr=$3
    local i
    _arr=()
    for (( i = $1; i <= $2; i++ )); do
        _arr+=("$i")
    done
}
sum_array() {                   # sum_array ARRAYNAME  -> prints the sum
    local -n _src=$1
    local total=0 n
    for n in "${_src[@]}"; do (( total += n )); done
    echo "$total"
}
double_in_place() {             # double_in_place ARRAYNAME
    local -n _a=$1
    local i
    for i in "${!_a[@]}"; do (( _a[i] *= 2 )); done
}
fill_range 1 5 nums
show 'fill_range 1 5 nums' "${nums[*]}"
show 'sum_array nums' "$(sum_array nums)"
double_in_place nums
show 'double_in_place nums' "${nums[*]}"

swap() {                        # swap VAR1 VAR2
    local -n _x=$1 _y=$2
    local _t=$_x
    _x=$_y
    _y=$_t
}
left="L"; right="R"
swap left right
show 'swap left right' "left=$left right=$right"

echo "   -- the name-collision trap --"
broken() { local -n out=$1; out="set"; }       # nameref called 'out'
( broken out ) 2>&1 | head -1 | sed 's/^/   broken out : /'
broken result
show 'broken result (different name)' "result=$result"
echo ""

# --- PART 3: callbacks (map / filter / reduce) -------------
echo "== Part 3: functions as arguments =="
map() {                         # map FUNC item...
    local fn=$1 item; shift
    for item in "$@"; do "$fn" "$item"; done
}
filter() {                      # filter PREDICATE item...
    local fn=$1 item; shift
    for item in "$@"; do "$fn" "$item" && echo "$item"; done
}
reduce() {                      # reduce FUNC INITIAL item...
    local fn=$1 acc=$2 item; shift 2
    for item in "$@"; do acc=$("$fn" "$acc" "$item"); done
    echo "$acc"
}
add2() { echo $(( $1 + $2 )); }
show 'map square_out 1 2 3 4'        "$(map square_out 1 2 3 4 | tr '\n' ' ')"
show 'filter is_even 1 2 3 4 5 6'    "$(filter is_even 1 2 3 4 5 6 | tr '\n' ' ')"
show 'reduce add2 0 1 2 3 4 5'       "$(reduce add2 0 1 2 3 4 5)"
if declare -F is_even > /dev/null; then show 'declare -F is_even (exists?)' "yes"; fi
if ! declare -F no_such_fn > /dev/null; then show 'declare -F no_such_fn' "no"; fi
show 'type -t is_even / type -t ls'  "$(type -t is_even) / $(type -t ls)"
echo ""

# --- PART 4: recursion -------------------------------------
echo "== Part 4: recursion =="
fact() {
    local n=$1
    (( n <= 1 )) && { echo 1; return; }
    local prev
    prev=$(fact $(( n - 1 )))
    echo $(( n * prev ))
}
show 'fact 10' "$(fact 10)"

declare -A memo=([0]=0 [1]=1)
fib() {                         # memoized Fibonacci, result in REPLY (no subshell)
    local n=$1
    if [[ -n ${memo[$n]:-} ]]; then REPLY=${memo[$n]}; return; fi
    fib $(( n - 1 )); local a=$REPLY
    fib $(( n - 2 )); local b=$REPLY
    memo[$n]=$(( a + b ))
    REPLY=${memo[$n]}
}
fib 50
show 'fib 50 (memoized)' "$REPLY"

mkdir -p tree/src/core tree/src/util tree/docs
touch tree/README tree/src/main.sh tree/src/core/a.sh tree/src/core/b.sh tree/src/util/c.sh tree/docs/guide.md
walk() {                        # walk DIR DEPTH
    local dir=$1 depth=${2:-0} entry
    for entry in "$dir"/*; do
        printf '   %*s%s\n' $(( depth * 2 )) '' "${entry##*/}"
        [[ -d $entry ]] && walk "$entry" $(( depth + 1 ))
    done
}
walk tree

deep() { deep $(( $1 + 1 )); }
( FUNCNEST=25; deep 1 ) 2>&1 | head -1 | sed 's/^/   runaway recursion stopped: /'
echo ""

# --- PART 5: introspection ---------------------------------
echo "== Part 5: FUNCNAME and declare -f =="
stack() {
    local i out=""
    for (( i = 1; i < ${#FUNCNAME[@]}; i++ )); do
        out="$out ${FUNCNAME[i]}"
    done
    echo "$out"
}
level3() { stack; }
level2() { level3; }
level1() { level2; }
show 'call chain seen from stack()' "$(level1 | sed 's/^ //; s/ / <- /g')"
show 'FUNCNAME[0] inside a function' "$(f() { echo "${FUNCNAME[0]}"; }; f)"
echo "   -- declare -f prints the source of a function --"
declare -f is_even | sed 's/^/   | /'
echo ""

# --- PART 6: a library with a guard and namespace ----------
echo "== Part 6: libraries =="
mkdir -p lib
cat > lib/mathlib.sh << 'EOF'
# mathlib.sh - source me, do not run me
[[ -n ${_MATHLIB_LOADED:-} ]] && return 0    # guard: load only once
_MATHLIB_LOADED=1
echo "   (mathlib loading...)"

mathlib::max() { local a=$1 b=$2; echo $(( a > b ? a : b )); }
mathlib::min() { local a=$1 b=$2; echo $(( a < b ? a : b )); }
_mathlib_private() { echo "internal helper"; }      # underscore = private
mathlib::describe() { echo "max=$(mathlib::max "$1" "$2") min=$(mathlib::min "$1" "$2") $(_mathlib_private)"; }
EOF
# shellcheck disable=SC1091
source lib/mathlib.sh
# shellcheck disable=SC1091
source lib/mathlib.sh           # second source: the guard stops it
show 'mathlib::max 3 8' "$(mathlib::max 3 8)"
show 'mathlib::describe 10 4' "$(mathlib::describe 10 4)"
show 'functions in namespace mathlib::' "$(declare -F | awk '{print $3}' | grep -c '^mathlib::')"
echo ""

# --- PART 7: wrappers (decorators) -------------------------
echo "== Part 7: retry, timed, require =="
attempts=0
flaky() {
    (( attempts++ ))
    (( attempts >= 3 ))
}
retry() {                       # retry TIMES CMD...
    local times=$1 n=1; shift
    until "$@"; do
        if (( n >= times )); then
            echo "   gave up after $n tries"
            return 1
        fi
        echo "   attempt $n failed, trying again"
        (( n++ ))
    done
    echo "   succeeded on attempt $n"
}
retry 5 flaky
attempts=0
retry 2 flaky

timed() {                       # timed CMD...  (prints elapsed whole seconds)
    local start=$SECONDS
    "$@"
    echo "   [took $(( SECONDS - start ))s: $*]"
}
timed sleep 1

require() {                     # require CMD...  (all must exist)
    local c missing=()
    for c in "$@"; do command -v "$c" > /dev/null 2>&1 || missing+=("$c"); done
    (( ${#missing[@]} == 0 )) || { echo "   missing: ${missing[*]}"; return 1; }
}
require ls cat && echo "   require ls cat: ok"
require ls no-such-tool-xyz || true

die() { echo "fatal: $*" >&2; exit 1; }
( die "something broke" ) 2>&1 | sed 's/^/   /'
echo ""

# --- PART 8: forwarding arguments --------------------------
echo "== Part 8: \"\$@\", shift, and defaults =="
log() {                         # log LEVEL message...
    local level=${1:-INFO}; shift
    printf '   [%s] %s\n' "$level" "$*"
}
log WARN "disk" "almost" "full"
log
wrapper() { log INFO "wrapper got $# args:" "$@"; }
wrapper "a b" c
args_demo() {
    local first=$1; shift
    local rest=("$@")
    echo "   first=$first  rest_count=${#rest[@]}  rest=(${rest[*]})"
}
args_demo one two three four
echo ""

# --- PART 9: export -f for subprocesses --------------------
echo "== Part 9: export -f =="
work() { echo "worker handled item $1"; }
export -f work
printf '%s\n' 1 2 3 | xargs -P 3 -I{} bash -c 'work {}' | sort | sed 's/^/   /'
echo ""

# --- CLEANUP ------------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
