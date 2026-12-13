#!/usr/bin/env bash
# ==========================================================
# Lesson 33 - Code.sh
# Topic : find (tests, prune, actions), safe handling of odd
#         file names, xargs (-n -I -0 -P -r), parallel jobs
#         with a job pool, and everyday recipes
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson33-demo
#         and cleans up after itself.
# Needs : GNU find/xargs/touch (Linux, WSL). macOS: brew install
#         findutils coreutils and use gfind/gxargs/gtouch.
# ==========================================================

DEMO="$HOME/bash-practice/lesson33-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

if ! find --version 2> /dev/null | grep -q GNU; then
    echo "This lesson uses GNU find/xargs. On macOS: brew install findutils coreutils"
    cd "$HOME" && rm -r "$DEMO"
    exit 0
fi

# demo "command": print it, then its output indented
demo() {
    printf '\n$ %s\n' "$1"
    bash -c "$1" 2>&1 | head -12 | sed 's/^/   /'
}

# --- build a small tree ------------------------------------
mkdir -p tree/src/tests tree/docs tree/empty_dir tree/node_modules
cd tree || exit 1
echo "hello"  > a.txt
echo "log 1"  > b.log
echo "log 2"  > c.log
echo "# note" > notes.md
echo "print(1)" > src/main.py
echo "print(2)" > src/util.py
echo "secret"   > src/.hidden
echo "test"     > src/tests/test_main.py
echo "# docs"   > docs/readme.md
echo "x" > "docs/space name.txt"
echo "x" > "docs/it's odd.txt"
echo "x" > $'docs/new\nline.txt'
echo "module" > node_modules/dep.js
head -c 2097152 /dev/zero > big.bin
ln -s a.txt link
touch -d '40 days ago' b.log
touch -d '3 days ago' c.log

# --- PART 1: tests -----------------------------------------
echo "== Part 1: find tests =="
demo "find . -name '*.py' | sort"
demo "find . -iname 'README*' | sort"
demo "find . -type d | sort"
demo "find . -maxdepth 1 -type f | sort"
demo "find . -path '*/tests/*' | sort"
demo "find . -type f ! -name '*.py' -name '*.md' | sort"
demo "find . -type f \\( -name '*.log' -o -name '*.md' \\) | sort"
demo "find . -type l"
demo "find . -empty -type d"
demo "find . -type f -name '.*' | sort"

# --- PART 2: size, time -------------------------------------
echo ""
echo "== Part 2: size and time =="
demo "find . -type f -size +1M"
demo "find . -type f -size -100c | sort | head -3"
demo "find . -type f -mtime +30"
demo "find . -type f -mtime -7 -name '*.log'"
demo "find . -newer b.log -name '*.log'"
demo "find . -type f -perm -u+w -name '*.md'"
demo "find . -type f -printf '%s %p\\n' | sort -rn | head -2"
demo "find . -maxdepth 1 -type f -printf '%f %TY-%Tm-%Td\\n' | sort | head -3 | cut -d' ' -f1"

# --- PART 3: prune ------------------------------------------
echo ""
echo "== Part 3: -prune skips folders =="
demo "find . -name '*.js'"
demo "find . -name node_modules -prune -o -name '*.js' -print"
demo "find . \\( -name node_modules -o -name tests \\) -prune -o -type f -print | sort | head -4"

# --- PART 4: actions ----------------------------------------
echo ""
echo "== Part 4: -exec, -ok, -delete =="
demo "find . -name '*.py' -exec wc -l {} \\; | sort"
demo "find . -name '*.py' -exec echo files: {} +"
demo "find . -type f -name '*.txt' -exec sh -c 'echo \"one call with \$# files\"' _ {} + "
demo "find . -name '*.py' -exec grep -l 'print(2)' {} +"
demo "find . -name '*.md' -execdir basename {} \\; | sort"
cp -r . ../tree-copy
demo "cd ../tree-copy && find . -name '*.log' -delete && find . -name '*.log' | wc -l"
rm -rf ../tree-copy

# --- PART 5: odd file names ---------------------------------
echo ""
echo "== Part 5: spaces, quotes and newlines in names =="
demo "n=0; for f in \$(find docs -name '*.txt'); do n=\$((n+1)); done; echo \"for-in-\\\$(find) saw \$n items (wrong, there are 3 files)\""
demo "find docs -name '*.txt' -print0 | xargs -0 -n1 echo | wc -l   # 4 lines for 3 files: the newline in a name"
demo "n=0; while IFS= read -r -d '' f; do n=\$((n+1)); done < <(find docs -name '*.txt' -print0); echo \"read -d '' saw \$n files\""
demo "find docs -name '*.txt' -print0 | tr -cd '\\0' | wc -c   # counts the NUL separators: exactly 3"
demo "find docs -name '*.txt' -print0 | xargs -0 ls -1d | cat -A | head -4"

# --- PART 6: xargs ------------------------------------------
echo ""
echo "== Part 6: xargs =="
demo "printf '%s\\n' 1 2 3 4 5 | xargs"
demo "printf '%s\\n' 1 2 3 4 5 | xargs -n 2"
demo "printf '%s\\n' a b c | xargs -I{} echo 'item <{}>'"
demo "printf '' | xargs echo run-anyway"
demo "printf '' | xargs -r echo never-runs; echo 'status:' \$?"
demo "printf '%s\\n' a b | xargs -t echo hi"
demo "echo 'a b c' | xargs -n1 | wc -l"
demo "printf 'x\\0y\\0' | xargs -0 -n1 echo got"
demo "xargs --show-limits < /dev/null 2>&1 | grep -i 'maximum length of command' | head -1 | sed 's/[0-9]\\{3,\\}/<big number>/'"

# --- PART 7: parallel with xargs -P -------------------------
echo ""
echo "== Part 7: running things in parallel =="
slow() { sleep 0.5; echo "done $1"; }
export -f slow
start=$EPOCHREALTIME
printf '%s\n' 1 2 3 4 | xargs -I{} bash -c 'slow {}' > /dev/null
serial_ms=$(( (${EPOCHREALTIME/./} - ${start/./}) / 1000 ))
start=$EPOCHREALTIME
printf '%s\n' 1 2 3 4 | xargs -P4 -I{} bash -c 'slow {}' | sort | sed 's/^/   /'
parallel_ms=$(( (${EPOCHREALTIME/./} - ${start/./}) / 1000 ))
echo "   4 jobs of 0.5s: one at a time took >= 1800 ms? $(( serial_ms >= 1800 )) (1 = yes)"
echo "   with -P4 they took under 1200 ms?             $(( parallel_ms < 1200 )) (1 = yes)"

echo "-- a job pool with wait -n (at most 3 at once) --"
pool_run() {                    # pool_run MAXJOBS CMD ARGS...
    local max=$1; shift
    while (( $(jobs -rp | wc -l) >= max )); do
        wait -n
    done
    "$@" &
}
job() { sleep 0.2; echo "job $1 finished"; }
for i in 1 2 3 4 5 6; do
    pool_run 3 job "$i"
done > pool.out
wait
sort pool.out | sed 's/^/   /'
if command -v parallel > /dev/null 2>&1 && parallel --version 2> /dev/null | grep -q 'GNU parallel'; then
    demo "parallel -j2 echo item-{} ::: a b c | sort"
    demo "parallel --keep-order 'sleep 0.\$((4 - {})); echo {}' ::: 1 2 3"
else
    echo "   (GNU parallel is not installed; xargs -P covers most needs)"
fi

# --- PART 8: recipes ----------------------------------------
echo ""
echo "== Part 8: everyday recipes =="
echo "same" > dup1.txt; echo "same" > dup2.txt; echo "other" > uniq.txt
demo "find . -type f -name '*.txt' -not -path './docs/*' -exec sha256sum {} + | sort | uniq -w64 -D | cut -c67- "
demo "find . -type f | sed 's/.*\\.//' | sort | uniq -c | sort -rn | head -3"
demo "find . -type f -printf '%s %p\\n' | sort -rn | head -1 | cut -d' ' -f2"
cp -r src perm-test
demo "cd perm-test && find . -type d -exec chmod 755 {} + && find . -type f -exec chmod 644 {} + && stat -c '%a' main.py"
rm -rf perm-test
cp -r docs edit-test
demo "cd edit-test && find . -name '*.md' -exec sed -i 's/# docs/# Documentation/' {} + && cat readme.md"
rm -rf edit-test
demo "find . -type f -name '*.log' -mtime +30 -printf 'would delete: %f\\n'"
demo "grep -rl 'print' --include='*.py' . | sort"

# --- CLEANUP ------------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo ""
echo "Cleaned up. Demo folder removed. Run me again anytime!"
