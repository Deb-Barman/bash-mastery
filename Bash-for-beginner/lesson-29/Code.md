# Lesson 29 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Safe: everything happens in `~/bash-practice/lesson29-demo`, deleted at the end. Needs **Bash 4.3+** (namerefs). The line `# shellcheck disable=SC2034,SC2154,SC2264` silences warnings that are intentional: namerefs assign variables ShellCheck cannot see, and `deep()` calls itself on purpose.

---

## Part 1: four ways to return a value

| Function | How it answers | Output |
|----------|----------------|--------|
| `is_even 4` | **status** (`(( $1 % 2 == 0 ))` is the last command) | `true`; `is_even 5` gives `false` |
| `square_out 7` | **stdout**, captured with `$( )` | `49` |
| `square_ref 9 answer` | **nameref** `local -n _out=$2` writes into `answer` | `answer=81` |
| `square_reply 12` | sets **`REPLY`** | `144` |

Only the first is a real "return". The other three show how to get actual data out.

---

## Part 2: arrays by name

- `fill_range 1 5 nums` builds the caller's array `nums`: `1 2 3 4 5`.
- `sum_array nums` reads it through a nameref and prints `15`.
- `double_in_place nums` changes every element **in the caller's array**: `2 4 6 8 10`. It loops over `"${!_a[@]}"` (the indexes) so it can write back.
- `swap left right` exchanges two variables: `left=R right=L`.

**The collision trap:** `broken() { local -n out=$1; out="set"; }` called as `broken out` prints `circular name reference`, because the nameref and the target have the **same name**. The script catches the warning in a subshell and shows the first line. `broken result` works, but the safe habit is to use odd names like `_out` inside the function.

---

## Part 3: callbacks

`map`, `filter`, and `reduce` take a function **name** as the first argument and call it with `"$fn"`.

| Call | Result |
|------|--------|
| `map square_out 1 2 3 4` | `1 4 9 16` |
| `filter is_even 1 2 3 4 5 6` | `2 4 6` |
| `reduce add2 0 1 2 3 4 5` | `15` |

`filter` uses the callback's **status** (`"$fn" "$item" && echo "$item"`), `reduce` uses its **output** (`acc=$("$fn" "$acc" "$item")`).

Existence checks: `declare -F is_even` succeeds (`yes`), `declare -F no_such_fn` fails (`no`), and `type -t` reports `function` for `is_even` and `file` for `ls`.

---

## Part 4: recursion

- `fact 10` → `3628800`. Each level calls `fact` with `n - 1` and multiplies. It uses `$( )`, which is simple but forks.
- `fib 50` → `12586269025`. It is **memoized**: results are stored in `memo`, and the answer travels in `REPLY` (no subshell). Without memoization this would take far too long.
- `walk tree` prints the folder tree with indentation. `printf '%*s'` pads with `depth * 2` spaces, the `*` takes the width from an argument. It calls itself for every sub-folder.
- `deep() { deep $(( $1 + 1 )); }` never stops. With `FUNCNEST=25` set inside a subshell, Bash stops it with `maximum function nesting level exceeded (25)`. Running it in `( ... )` keeps the demo alive.

---

## Part 5: introspection

`stack()` walks `FUNCNAME` from index 1 upward. It is called from `level3`, which is called from `level2`, then `level1`, then the main script, so it reports:

```
level3 <- level2 <- level1 <- main
```

`FUNCNAME[0]` inside a function is its own name (`f`). `declare -f is_even` prints the function's source exactly as Bash stored it.

---

## Part 6: a library

The script writes `lib/mathlib.sh` with a quoted here-doc (`<< 'EOF'`, so nothing is expanded), then sources it **twice**.

- `[[ -n ${_MATHLIB_LOADED:-} ]] && return 0` is the **guard**: the line `(mathlib loading...)` prints **once**, because the second `source` returns immediately.
- `mathlib::max` and `mathlib::min` are public. `_mathlib_private` is private by convention.
- `mathlib::describe 10 4` uses the other functions: `max=10 min=4 internal helper`.
- `declare -F | awk '{print $3}' | grep -c '^mathlib::'` counts the functions in the namespace: `3`.

---

## Part 7: wrappers

| Wrapper | What it does | Demo output |
|---------|--------------|-------------|
| `retry 5 flaky` | runs `flaky` until it succeeds; `flaky` fails twice and succeeds on the **third** call | `succeeded on attempt 3` |
| `retry 2 flaky` | only two tries are allowed | `gave up after 2 tries` |
| `timed sleep 1` | records `SECONDS` before and after | `took 1s: sleep 1` |
| `require ls cat` | every tool must exist | `ok` |
| `require ls no-such-tool-xyz` | collects missing tools in an array | `missing: no-such-tool-xyz` |
| `die "..."` | message to stderr, then `exit 1` | runs in `( )`, so only the subshell ends |

`flaky` increments a global counter. This works because `retry` calls it with `"$@"` in the **same shell**, not in a subshell.

---

## Part 8: forwarding arguments

- `log WARN "disk" "almost" "full"` joins the extra words with `"$*"`.
- `log` with no arguments uses the default `INFO` (`${1:-INFO}`).
- `wrapper "a b" c` forwards with `"$@"`: `log` sees **2** arguments, and `a b` stays one word.
- `args_demo one two three four` takes the first with `$1`, `shift`s, and collects the rest into an array: `rest_count=3`.

---

## Part 9: `export -f`

```bash
work() { echo "worker handled item $1"; }
export -f work
printf '%s\n' 1 2 3 | xargs -P 3 -I{} bash -c 'work {}' | sort
```

`xargs -P 3` runs three child `bash` processes at once. Each child can call `work` only because of `export -f`. The output order of parallel workers is **not predictable**, so the script pipes it through `sort`.

---

## 🧪 Experiments

1. Rename `_out` to `answer` in `square_ref` and call `square_ref 9 answer`. What happens?
2. Write `max_of` that returns the largest of its arguments using `REPLY`, then time it against an `$( )` version in a loop of 5000.
3. Add `reject` (the opposite of `filter`).
4. Increase `fib` to 90 and watch where 64-bit overflow starts.
5. Add `FUNCNAME[1]` to `log` so every message shows which function wrote it.
6. Write a library `strlib.sh` with `strlib::upper`, `strlib::trim`, `strlib::repeat`, and a guard.
7. Make `retry` wait `sleep $n` between attempts (exponential back-off: `sleep $(( 2 ** n ))`).
8. 🐍 Port `map`, `filter`, `reduce` to Python in one line each and compare with the Bash versions.

---

## ✅ New words in this file

`return` · `REPLY` · `local -n` `declare -n` · `declare -f` `declare -F` `type -t` · `FUNCNAME` `BASH_LINENO` `BASH_SOURCE` `FUNCNEST` · `"$@"` `shift` · `${1:-default}` · `lib::name` · `_private` · `export -f` · `xargs -P` · `printf '%*s'` · `until` · `command -v`
