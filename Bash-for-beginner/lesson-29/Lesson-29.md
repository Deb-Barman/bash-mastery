# Lesson 29 — Advanced Functions

**Level 7 · Shell Internals · Time: ~80 minutes**

---

## 🎯 What you will learn

- The **four ways** a function can give back a result
- **Namerefs** (`local -n`): pass arrays and variables **by name**
- **Callbacks**: `map`, `filter`, `reduce` written with function names
- Recursion, memoization, and the `FUNCNEST` safety limit
- **Introspection**: `FUNCNAME`, `declare -f`, `declare -F`, `type -t`
- Writing a **library**: guards, namespaces, private helpers
- **Wrappers** like `retry`, `timed`, `require`, `die`
- `export -f` to use a function in a subprocess

> Functions are the unit of reuse in Bash. A tool like Claude Code's shell helpers is just hundreds of small, well-named functions.

---

## 1. Four ways to return a result

A function's `return` can only carry a **number from 0 to 255** (a status). To give back real data you have four options:

| Way | Code | Good for | Cost |
|-----|------|----------|------|
| **Status** | `is_even() { (( $1 % 2 == 0 )); }` then `is_even 4 && ...` | yes/no questions | free |
| **Output** | `sq() { echo $(( $1 * $1 )); }` then `r=$(sq 7)` | one value, any text | a subshell per call |
| **Nameref** | `sq() { local -n _o=$2; _o=$(( $1 * $1 )); }` then `sq 9 r` | arrays, several results, hot loops | free |
| **`REPLY`** | `sq() { REPLY=$(( $1 * $1 )); }` then `sq 12; echo $REPLY` | simple, fast, no names needed | free |

Rules of thumb:

- Use **status** for questions (`is_`, `has_`, `can_`).
- Use **output** for a value you will `echo` or pipe.
- Use **nameref** or **`REPLY`** inside loops that run thousands of times, because `$( )` forks a process every time.
- Send **messages to stderr** (`>&2`) so they never mix with the value.

> 🐍 **Python bridge:** Python's `return x` can give back any object. Bash functions can only return a **status**, so the value travels on **stdout**, in a **variable**, or through a **nameref**. Think of a nameref as passing a *pointer* to the caller's variable.

---

## 2. Namerefs: variables by name

`declare -n` (or `local -n`) makes a variable that is an **alias** for another variable, whose name you pass as text.

```bash
fill_range() {                  # fill_range START END ARRAYNAME
    local -n _arr=$3
    local i
    _arr=()
    for (( i = $1; i <= $2; i++ )); do _arr+=("$i"); done
}
fill_range 1 5 nums             # nums=(1 2 3 4 5) in the CALLER

sum_array() { local -n _src=$1; local t=0 n; for n in "${_src[@]}"; do (( t += n )); done; echo "$t"; }
sum_array nums                   # 15

swap() { local -n _x=$1 _y=$2; local _t=$_x; _x=$_y; _y=$_t; }
swap left right
```

Why can you not just pass `"${nums[@]}"`? Because arrays are **not first-class values** in Bash: they flatten into separate arguments, and a function cannot hand an array back. A nameref solves both directions.

### The name-collision trap

If the nameref has the **same name** as the caller's variable you get a loop:

```bash
broken() { local -n out=$1; out="set"; }
broken out        # warning: out: circular name reference
```

Fix: **give namerefs unusual names** (`_out`, `_arr`, `_ref`) so a caller is unlikely to pick the same one.

Requires Bash 4.3+.

---

## 3. Callbacks: functions as arguments

A function name is just a string, so you can pass it and call it with `"$fn"`:

```bash
map()    { local fn=$1 x; shift; for x in "$@"; do "$fn" "$x"; done; }
filter() { local fn=$1 x; shift; for x in "$@"; do "$fn" "$x" && echo "$x"; done; }
reduce() { local fn=$1 acc=$2 x; shift 2; for x in "$@"; do acc=$("$fn" "$acc" "$x"); done; echo "$acc"; }

add2() { echo $(( $1 + $2 )); }
map square 1 2 3 4              # 1 4 9 16
filter is_even 1 2 3 4 5 6      # 2 4 6
reduce add2 0 1 2 3 4 5         # 15
```

Always **quote** `"$fn"` and never build the call with `eval`.

Check that a function exists before calling it:

| Test | Meaning |
|------|---------|
| `declare -F name` | succeeds if a function `name` exists |
| `type -t name` | prints `function`, `builtin`, `file`, `alias`, or nothing |
| `declare -f name` | prints the function's **source code** |
| `declare -F` | lists all function names |
| `unset -f name` | removes a function |

> 🐍 **Python bridge:** `map(fn, xs)`, `filter(fn, xs)`, `functools.reduce(fn, xs, 0)`. Python passes real function objects; Bash passes **names** and has no closures, so any extra data must travel as arguments or variables.

---

## 4. Recursion

A function can call itself. Always define a **stopping case**.

```bash
fact() {
    local n=$1
    (( n <= 1 )) && { echo 1; return; }
    local prev; prev=$(fact $(( n - 1 )))
    echo $(( n * prev ))
}
```

Two practical limits:

- Each `$( )` call forks a process, so deep recursion by **output** is slow. Prefer **`REPLY`** for recursion that goes deep.
- Bash has no built-in limit by default and can crash the shell on runaway recursion. Set `FUNCNEST=N` to stop it with an error (`maximum function nesting level exceeded`).

**Memoization** (remember results) with an associative array:

```bash
declare -A memo=([0]=0 [1]=1)
fib() {
    local n=$1
    [[ -n ${memo[$n]:-} ]] && { REPLY=${memo[$n]}; return; }
    fib $(( n - 1 )); local a=$REPLY
    fib $(( n - 2 )); local b=$REPLY
    memo[$n]=$(( a + b )); REPLY=${memo[$n]}
}
fib 50; echo "$REPLY"      # 12586269025, instantly
```

Recursion is natural for **trees**: walking folders, nested menus, dependency graphs. See `walk()` in `Code.sh`.

> 🐍 **Python bridge:** `sys.setrecursionlimit(n)` ↔ `FUNCNEST=n`; `@functools.lru_cache` ↔ the `memo` array. Python has no `local x; x=$(...)` trap because assignment never hides an error.

---

## 5. Introspection: who called me?

Bash keeps the call stack in arrays:

| Variable | Contents |
|----------|----------|
| `FUNCNAME[0]` | the **current** function name |
| `FUNCNAME[1]` | the function that called it, and so on up to `main` |
| `BASH_LINENO[i]` | the line from which `FUNCNAME[i]` was called |
| `BASH_SOURCE[i]` | the file where `FUNCNAME[i]` is defined |
| `caller` | built-in: prints the caller's line and file |

```bash
stack() {
    local i
    for (( i = 1; i < ${#FUNCNAME[@]}; i++ )); do
        printf '%s ' "${FUNCNAME[i]}"
    done; echo
}
level3() { stack; }; level2() { level3; }; level1() { level2; }
level1        # level3 level2 level1 main
```

This is the base of an **error stack trace** (Lesson 30), and of logging that tells you which function printed a line: `echo "[${FUNCNAME[1]}] message"`.

---

## 6. Writing a library

Put reusable functions in a file you `source`. Four habits make it safe:

```bash
# lib/mathlib.sh
[[ -n ${_MATHLIB_LOADED:-} ]] && return 0      # 1. guard: load only once
_MATHLIB_LOADED=1

mathlib::max() { local a=$1 b=$2; echo $(( a > b ? a : b )); }   # 2. namespace prefix
_mathlib_helper() { echo "private"; }                             # 3. _underscore = private
# 4. no code at the top level except definitions and the guard
```

Use it:

```bash
source "$(dirname "${BASH_SOURCE[0]}")/lib/mathlib.sh"
mathlib::max 3 8
```

- `::` is allowed in function names, so `lib::name` works like `module.name` in Python.
- A library **must not** call `exit` (it would kill the caller). Use `return`.
- A library should print nothing when sourced.
- Use `$(dirname "${BASH_SOURCE[0]}")` so it works from any folder.

> 🐍 **Python bridge:** `import mathlib` then `mathlib.max(...)` ↔ `source` then `mathlib::max`. The `_MATHLIB_LOADED` guard is what Python's import system does for you automatically.

---

## 7. Wrappers (Bash's "decorators")

A wrapper takes **a command** and runs it with extra behaviour: `"$@"` forwards every argument unchanged.

```bash
retry() {                       # retry TIMES CMD...
    local times=$1 n=1; shift
    until "$@"; do
        (( n >= times )) && { echo "gave up after $n tries" >&2; return 1; }
        (( n++ ))
    done
}
retry 5 curl -fsS https://example.com/health

timed()   { local s=$SECONDS; "$@"; echo "[took $(( SECONDS - s ))s]" >&2; }
require() { local c; for c in "$@"; do command -v "$c" > /dev/null || { echo "missing: $c" >&2; return 1; }; done; }
die()     { echo "fatal: $*" >&2; exit 1; }
```

Usage: `require curl jq || exit 1`, `timed ./build.sh`, `[[ -f $cfg ]] || die "no config: $cfg"`.

### Forwarding and defaults

```bash
log() { local level=${1:-INFO}; shift; printf '[%s] %s\n' "$level" "$*"; }
wrapper() { log INFO "got $# args:" "$@"; }       # "$@" keeps "a b" as ONE argument
first_and_rest() { local first=$1; shift; local rest=("$@"); }
```

> 🐍 **Python bridge:** `retry` and `timed` are decorators. `"$@"` is `*args`. `local level=${1:-INFO}` is a default parameter `level="INFO"`.

---

## 8. `export -f`: functions in subprocesses

A function is not an environment variable, so a child `bash` cannot see it, unless you export it:

```bash
work() { echo "handled $1"; }
export -f work
printf '%s\n' 1 2 3 | xargs -P 3 -I{} bash -c 'work {}'     # three at once
```

This is the standard way to run your own function **in parallel** with `xargs -P` or `find -exec bash -c`. For safety, only export functions you wrote, and pass data as arguments (`bash -c 'work "$1"' _ {}`) rather than pasting it into the command string.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `return "some text"` | error: numeric argument required | `echo` the text, `return` a number |
| `return 256` | wraps to 0 | status is 0-255 only |
| `local x=$(cmd)` | hides the exit status | `local x; x=$(cmd)` |
| nameref named like the caller's variable | circular reference | prefix: `local -n _ref=$1` |
| passing `"${arr[@]}"` and expecting an array | arrives as separate arguments | pass the **name** and use a nameref |
| calling `exit` in a function | ends the whole script | `return` |
| helper variables without `local` | leak and collide (dynamic scope) | `local` everything |
| `$fn arg` unquoted | splitting and globbing | `"$fn" "$arg"` |
| `eval "$fn $arg"` | code injection | call `"$fn" "$arg"` directly |
| output **and** log messages both on stdout | log text lands inside the value | messages to `>&2` |
| deep recursion with `$( )` | slow, can exhaust processes | `REPLY` or a loop; set `FUNCNEST` |
| library prints or exits when sourced | surprises the caller | definitions only, `return` not `exit` |
| forgetting `export -f` | `command not found` in `xargs bash -c` | `export -f name` |

---

## ✅ Summary

- A function returns a **status** (0-255); real data goes through **stdout**, **`REPLY`**, or a **nameref**
- `local -n _ref=$1` passes arrays and variables by name; use unusual names to avoid circular references
- A function name can be passed as an argument: `"$fn" "$x"` gives you `map`, `filter`, `reduce`
- Recursion needs a stopping case; memoize with an associative array; cap runaway depth with `FUNCNEST`
- `FUNCNAME`, `declare -f/-F`, and `type -t` let a script inspect itself
- A good library has a **guard**, a **namespace** (`lib::name`), **private** `_helpers`, and only definitions
- Wrappers such as `retry`, `timed`, `require`, and `die` forward `"$@"`
- `export -f` makes a function usable in `xargs -P` and `bash -c`

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
