# Lesson 29 — Resources

## 📋 Cheat Sheet

**Returning results**

| Need | Pattern |
|------|---------|
| yes / no | `is_x() { (( $1 > 0 )); }` then `if is_x 3; then` |
| one value | `f() { echo "$x"; }` then `v=$(f)` |
| fast value | `f() { REPLY=$x; }` then `f; echo "$REPLY"` |
| by name / arrays | `f() { local -n _r=$2; _r=...; }` then `f arg myvar` |
| failure text | `echo "error: ..." >&2; return 1` |

**Namerefs:** `local -n _ref=$1` (Bash 4.3+) · use odd names · array in: `for x in "${_ref[@]}"` · write back: `_ref[i]=...`, `_ref+=("x")`

**Callbacks**

```bash
map()    { local f=$1 x; shift; for x in "$@"; do "$f" "$x"; done; }
filter() { local f=$1 x; shift; for x in "$@"; do "$f" "$x" && echo "$x"; done; }
reduce() { local f=$1 a=$2 x; shift 2; for x in "$@"; do a=$("$f" "$a" "$x"); done; echo "$a"; }
```

**Introspection**

| Tool | Gives |
|------|-------|
| `declare -F name` | does the function exist? |
| `declare -f name` | its source |
| `type -t name` | `function` / `builtin` / `file` / `alias` |
| `FUNCNAME[0]` `FUNCNAME[1]` | current / caller |
| `BASH_LINENO[i]` `BASH_SOURCE[i]` | line / file |
| `caller` | caller's line and file |
| `FUNCNEST=N` | recursion limit |

**Library template**

```bash
[[ -n ${_MYLIB_LOADED:-} ]] && return 0
_MYLIB_LOADED=1
mylib::do_thing() { ...; }
_mylib_helper() { ...; }
```

**Wrappers:** `retry`, `timed`, `require`, `die`, all forwarding `"$@"` · `export -f fn` for `xargs -P` and `bash -c`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex29 && cd ~/bash-practice/ex29
```

**Level A: Easy**
1. Write `is_positive N` that works in `if` (use the status).
2. Write `double N` that echoes `N * 2` and capture it with `$( )`.
3. Write `double_ref N VARNAME` that stores the result in the caller's variable with a nameref.
4. Write `greet` that says `Hello, world` by default or `Hello, NAME` when given an argument.

**Level B: Medium**
5. Write `count_args` that prints how many arguments it received. Call it with `"a b" c` and with `a b c`.
6. Write `upper_ref STRING VARNAME` that stores the upper-case text in `VARNAME`.
7. Write `max_of N...` that puts the largest number in `REPLY`.
8. Write `join_by SEP item...` that prints the items joined by `SEP`.
9. Write `has_function NAME` using `declare -F`.
10. Change `map` so it refuses (with an error on stderr and status 2) when the function name does not exist.

**Level C: Challenge**
11. Write `array_push ARRAYNAME value...` and `array_contains ARRAYNAME value` (status) using namerefs.
12. Write `reverse_array ARRAYNAME` that reverses an array **in place**.
13. Write `compose F G X` that prints `F(G(X))`.
14. Write `lib/strlib.sh` with a guard and `strlib::trim` and `strlib::repeat TEXT N`. Source it twice and prove it loads once.
15. Write `log MESSAGE` that prints the **name of the calling function**.
16. Write `retry_backoff TIMES CMD...` that waits a little longer after every failure (use short sleeps).
17. (Think!) Why can a function not "return" an array with `return`? What are your options?
18. (Think!) Why does `local out=$(false); echo $?` print `0`?
19. (Think!) Why is a nameref faster than `$( )` inside a loop of thousands of calls?
20. 🐍 Python bridge: write `map`, `filter`, `reduce`, and a `retry` decorator in Python. Which Bash limitations do you notice?

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
is_positive() { (( $1 > 0 )); }
is_positive 5 && echo yes
is_positive -2 || echo no

# 2
double() { echo $(( $1 * 2 )); }
r=$(double 21); echo "$r"          # 42

# 3
double_ref() { local -n _out=$2; _out=$(( $1 * 2 )); }
double_ref 21 answer; echo "$answer"      # 42

# 4
greet() { echo "Hello, ${1:-world}"; }
greet; greet Asha

# 5
count_args() { echo "$#"; }
count_args "a b" c         # 2
count_args a b c           # 3

# 6
upper_ref() { local -n _u=$2; _u=${1^^}; }
upper_ref "hello" shout; echo "$shout"    # HELLO

# 7
max_of() {
    local m=$1 n
    for n in "$@"; do (( n > m )) && m=$n; done
    REPLY=$m
}
max_of 3 9 4; echo "$REPLY"               # 9

# 8
join_by() {
    local sep=$1 out=$2; shift 2
    local x
    for x in "$@"; do out+="$sep$x"; done
    echo "$out"
}
join_by , a b c            # a,b,c

# 9
has_function() { declare -F "$1" > /dev/null; }
has_function join_by && echo yes
has_function nope || echo no

# 10
map() {
    local fn=$1 x; shift
    if ! declare -F "$fn" > /dev/null; then
        echo "map: no such function: $fn" >&2
        return 2
    fi
    for x in "$@"; do "$fn" "$x"; done
}
map nope 1 2; echo "status $?"            # error, status 2

# 11
array_push() { local -n _a=$1; shift; _a+=("$@"); }
array_contains() {
    local -n _a=$1
    local x
    for x in "${_a[@]}"; do [[ $x == "$2" ]] && return 0; done
    return 1
}
list=(); array_push list a b c
array_contains list b && echo "has b"
array_contains list z || echo "no z"

# 12
reverse_array() {
    local -n _a=$1
    local i j t
    for (( i = 0, j = ${#_a[@]} - 1; i < j; i++, j-- )); do
        t=${_a[i]}; _a[i]=${_a[j]}; _a[j]=$t
    done
}
nums=(1 2 3 4); reverse_array nums; echo "${nums[*]}"     # 4 3 2 1

# 13
compose() { local f=$1 g=$2 x=$3; "$f" "$("$g" "$x")"; }
inc() { echo $(( $1 + 1 )); }
compose double inc 4        # double(inc(4)) = 10

# 14
mkdir -p lib
cat > lib/strlib.sh << 'EOF'
[[ -n ${_STRLIB_LOADED:-} ]] && return 0
_STRLIB_LOADED=1
echo "(strlib loading)"
strlib::trim() {
    local s=$1
    s=${s#"${s%%[![:space:]]*}"}
    s=${s%"${s##*[![:space:]]}"}
    echo "$s"
}
strlib::repeat() {
    local out="" i
    for (( i = 0; i < $2; i++ )); do out+=$1; done
    echo "$out"
}
EOF
source lib/strlib.sh; source lib/strlib.sh      # "(strlib loading)" appears once
strlib::trim "   padded   "                      # padded
strlib::repeat "ab" 3                            # ababab

# 15
log() { echo "[${FUNCNAME[1]:-main}] $1"; }
deploy() { log "starting"; }
deploy                       # [deploy] starting
log "top level"              # [main] top level

# 16
retry_backoff() {
    local times=$1 n=1; shift
    until "$@"; do
        (( n >= times )) && return 1
        sleep "0.$n"
        (( n++ ))
    done
}
tries=0; flaky() { (( ++tries >= 3 )); }
retry_backoff 5 flaky && echo "ok after $tries tries"

# 17
# return only carries a status 0-255. Options: print the elements (one per line or
# NUL-separated) and read them with mapfile, or pass the array NAME and use a nameref.
mapfile -t copy < <(printf '%s\n' a b c)

# 18
# local is a command; its own status (0) replaces the status of $(false).
# Declare first, assign on the next line: local out; out=$(false)

# 19
# $( ) starts a subshell (a fork) on every call. A nameref (or REPLY) assigns in the
# current shell with no new process, so it is dozens of times faster in hot loops.

# 20
# from functools import reduce
# def retry(times):
#     def deco(fn):
#         def wrapper(*a, **k):
#             for n in range(times):
#                 try: return fn(*a, **k)
#                 except Exception: pass
#             raise
#         return wrapper
#     return deco
# Python can return any object, nest functions (closures), and raise exceptions.
# Bash returns only a status, passes names not objects, and has no closures.
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `return: abc: numeric argument required` | returned text | `echo` it, return a number |
| `circular name reference` | nameref has the same name as the target | `local -n _ref=$1` |
| array arrives as separate arguments | passed `"${arr[@]}"` | pass the name, use a nameref |
| caller's variable changed unexpectedly | helper variable not `local` | `local` everything |
| `command not found` inside `xargs bash -c` | function not exported | `export -f fn` |
| script exits when the library loads | library calls `exit` | use `return` |
| library runs twice | no guard | add `_LIB_LOADED` check |
| function prints stray text into a value | log lines on stdout | log to `>&2` |
| `declare -F: not found` when called on variables | wrong tool | `declare -p` for variables |
| deep recursion hangs the terminal | no stopping case | add one, set `FUNCNEST` |

---

## 💡 Habits of pro coders

1. **Every function variable is `local`**, and `local x; x=$(...)` on two lines.
2. **Name the intent:** `is_`, `has_`, `get_`, `lib::verb_noun`.
3. **Status for questions, stdout for values, stderr for messages.**
4. **Use `REPLY` or namerefs in hot loops**; `$( )` outside them.
5. **Guard every library**, namespace it, and keep it free of side effects.
6. **Quote `"$fn"` and `"$@"`**, never `eval` a callback.
7. **Document** the usage in a comment above each function: `# usage: name ARGS...`.

## 📚 Extra resources

- **`man bash`**, search `FUNCTIONS`, `Shell Variables` (`FUNCNAME`), `declare`
- **mywiki.wooledge.org/BashGuide/CompoundCommands** and **/BashFAQ/084** (returning values)
- **google.github.io/styleguide/shellguide.html** (function comments, naming)
- **shellcheck.net/wiki/SC2155**
- **bats-core** (Lesson 24 and 45) to test your functions after you `source` them

## 🧠 Self-check

1. Name four ways to get a result out of a function. Which one is fastest in a loop?
2. What is a nameref and why use unusual names for them?
3. How do you check that a function exists before calling it?
4. What does `FUNCNAME[1]` hold?
5. What three things make a good library file?
6. Why do you need `export -f` for `xargs -P`?

## ➡️ Next: Lesson 30 — Signals, Traps & Clean Shutdown (`trap`, `PIPESTATUS`, stack traces, `mktemp`)
