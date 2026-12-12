#!/usr/bin/env bash
# ==========================================================
# Lesson 31 - Code.sh
# Topic : sed in depth: addresses, s///, delete/print/quit,
#         insert/append/change, in-place editing, hold space,
#         N/P/D multi-line, sed script files, branching
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson31-demo
#         and cleans up after itself.
# Needs : GNU sed (Linux/WSL). On macOS: brew install gnu-sed
#         and the script will use gsed automatically.
# ==========================================================

DEMO="$HOME/bash-practice/lesson31-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

# find a GNU sed
SED="sed"
if ! sed --version 2> /dev/null | grep -q GNU; then
    if command -v gsed > /dev/null 2>&1; then
        SED=gsed
    else
        echo "This lesson needs GNU sed. On macOS run: brew install gnu-sed"
        cd "$HOME" && rm -r "$DEMO"
        exit 0
    fi
fi
export SED
# make plain "sed" inside demo() point to the GNU one
sed() { command "$SED" "$@"; }
export -f sed

# demo "command" : print the command, then its output indented
demo() {
    printf '\n$ %s\n' "$1"
    bash -c "$1" 2>&1 | head -12 | command sed 's/^/   /'
}

# --- sample files ------------------------------------------
printf '%s\n' apple banana cherry date elderberry fig grape > fruits.txt
cat > app.conf << 'EOF'
# server settings
host=localhost
port=8080
debug=false

# paths
log=/var/log/app.log
data=/var/lib/app
EOF
printf '%s\n' "one two three" "alpha beta gamma" "red green blue" > words.txt
printf '%s\n' 1234567 89 1000 > nums.txt
printf '%s\n' START "keep me" "me too" END "outside" > block.txt

# --- PART 1: the basics ------------------------------------
echo "== Part 1: s, p, d, -n =="
demo "sed 's/an/AN/' fruits.txt | head -3"
demo "sed 's/a/A/g' fruits.txt | head -3"
demo "sed 's/a/A/2' fruits.txt | head -3"
demo "sed -n '2p' fruits.txt"
demo "sed -n '2,4p' fruits.txt"
demo "sed '1d;\$d' fruits.txt"
demo "sed -n '\$=' fruits.txt"
demo "sed 3q fruits.txt"

# --- PART 2: addresses -------------------------------------
echo ""
echo "== Part 2: addresses =="
demo "sed -n '2~3p' fruits.txt"
demo "sed -n '/an/p' fruits.txt"
demo "sed '/^#/d;/^\$/d' app.conf"
demo "sed -n '/START/,/END/p' block.txt"
demo "sed -n '/START/,/END/{//!p}' block.txt"
demo "sed -n '3,+1p' fruits.txt"
demo "sed '2,6!d' fruits.txt"
demo "sed -n '/APPLE/Ip' fruits.txt"

# --- PART 3: s/// in depth ---------------------------------
echo ""
echo "== Part 3: the s command =="
demo "sed 's|/var/log|/tmp/log|' app.conf | grep log"
demo "sed 's/.*/[&]/' fruits.txt | head -2"
demo "sed -E 's/([a-z]+) ([a-z]+) ([a-z]+)/\\3 \\2 \\1/' words.txt"
demo "sed 's/.*/\\U&/' fruits.txt | head -2"
demo "sed 's/\\b\\(.\\)/\\u\\1/g' words.txt"
demo "sed -n 's/^port=\\(.*\\)/\\1/p' app.conf"
demo "sed -E 's/^(host)=.*/\\1=0.0.0.0/' app.conf | grep host"
demo "sed 's/a/&&/;s/e/E/' fruits.txt | head -2"

# --- PART 4: insert, append, change ------------------------
echo ""
echo "== Part 4: i, a, c, r, y =="
demo "sed '2i --- before banana ---' fruits.txt | head -4"
demo "sed '2a --- after banana ---' fruits.txt | head -4"
demo "sed '3c REPLACED' fruits.txt | head -4"
printf 'FOOTER\n' > footer.txt
demo "sed '\$r footer.txt' fruits.txt | tail -2"
demo "echo hello world | sed 'y/abcdefghij/ABCDEFGHIJ/'"
demo "sed '/^debug=/a verbose=true' app.conf | grep -A1 debug"

# --- PART 5: in-place editing ------------------------------
echo ""
echo "== Part 5: -i and safety =="
cp app.conf work.conf
sed -i.bak 's/^port=.*/port=9090/' work.conf
echo "   edited work.conf, backup is work.conf.bak"
demo "diff work.conf.bak work.conf"
cp app.conf edit-me.conf
sed -i -e 's/^debug=false/debug=true/' -e '/^#/d' edit-me.conf
demo "diff app.conf edit-me.conf"
printf 'x\n' > a1.txt; printf 'x\n' > a2.txt
sed -i 's/x/y/' a1.txt a2.txt
demo "cat a1.txt a2.txt"

# --- PART 6: hold space ------------------------------------
echo ""
echo "== Part 6: hold space (h H g G x) =="
demo "sed -n '1!G;h;\$p' fruits.txt | head -3"
demo "sed '\$!N;s/\\n/ + /' fruits.txt"
demo "sed -n '/cherry/{x;p;x};h' fruits.txt"
demo "sed G fruits.txt | head -4"
demo "sed -n 'h;n;G;p' fruits.txt | head -4"

# --- PART 7: multi-line and branching ----------------------
echo ""
echo "== Part 7: N P D, labels and loops =="
demo "sed ':a;N;\$!ba;s/\\n/,/g' fruits.txt"
demo "sed ':a;s/\\B[0-9]\\{3\\}\\>/,&/;ta' nums.txt"
printf 'a\n\n\n\nb\n\n\nc\n' > blanks.txt
demo "sed '/^\$/N;/\\n\$/D' blanks.txt"
printf 'line   \t\n  indented\n' > trail.txt
demo "sed 's/[ \\t]*\$//' trail.txt | cat -A"
demo "sed '/cherry/{n;d}' fruits.txt"
demo "sed -n '/banana/{n;p}' fruits.txt"

# --- PART 8: sed script files ------------------------------
echo ""
echo "== Part 8: scripts with -f =="
cat > clean.sed << 'EOF'
# clean.sed: tidy a config file
/^#/d                      # drop comments
/^$/d                      # drop blank lines
s/[[:space:]]*=[[:space:]]*/=/   # remove spaces around =
s/^/export /               # prefix every line
EOF
printf '# note\nname = Asha\n\nage= 20\n' > raw.conf
demo "sed -f clean.sed raw.conf"
demo "sed -n -e '/host/p' -e '/port/p' app.conf"

# --- PART 9: recipes ---------------------------------------
echo ""
echo "== Part 9: everyday recipes =="
demo "sed 's/^#\\(debug\\)/\\1/;s/^\\(host\\)/#\\1/' app.conf | head -3"
demo "sed -E 's/\\x1b\\[[0-9;]*m//g' <<< \$'\\e[31mred\\e[0m text'"
demo "sed -n '1{p;q}' fruits.txt"
demo "echo 'a,b,c' | sed 's/,/\\n/g'"
demo "echo '<b>bold</b> text' | sed 's/<[^>]*>//g'"
demo "echo 'John Smith' | sed -E 's/(\\w+) (\\w+)/\\2, \\1/'"
demo "sed --debug -n '1p' fruits.txt | head -4"

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo ""
echo "Cleaned up. Demo folder removed. Run me again anytime!"
