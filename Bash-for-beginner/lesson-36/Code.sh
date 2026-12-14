#!/usr/bin/env bash
# ==========================================================
# Lesson 36 - Code.sh
# Topic : coreutils power tools: sort, uniq, cut, paste, tr,
#         join, comm, diff/patch, column, fold/fmt, nl/tac/rev,
#         split/csplit, head/tail tricks, wc, seq, numfmt, cmp
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson36-demo
#         and cleans up after itself.
# Needs : GNU coreutils (Linux, WSL). A few options differ on
#         macOS (brew install coreutils). column is optional.
# ==========================================================

DEMO="$HOME/bash-practice/lesson36-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

# deterministic sorting for every demo
export LC_ALL=C

demo() {
    printf '\n$ %s\n' "$1"
    bash -c "$1" 2>&1 | head -12 | sed 's/^/   /' | sed -e '$a\'
}

# --- sample files ------------------------------------------
printf '%s\n' "asha 29 siliguri" "ravi 35 kolkata" "meena 41 siliguri" "kabir 23 delhi" "lina 35 mumbai" > people.txt
printf '%s\n' "asha 88" "kabir 71" "meena 95" "omar 60" "ravi 72" > scores.txt
printf '%s\n' 10 9 100 2 33 > nums.txt
printf '%s\n' 1K 2M 512 3G 10K > sizes.txt
printf '%s\n' 1.10 1.2 1.9 1.10.1 > versions.txt
printf '%s\n' apple banana apple cherry banana apple > fruit.txt
printf '%s\n' "the quick brown fox" "the lazy dog" "the end" > text.txt
printf '%s\n' red green blue > a.txt
printf '%s\n' 1 2 3 > b.txt

# --- PART 1: sort ------------------------------------------
echo "== Part 1: sort =="
demo "sort nums.txt | tr '\\n' ' '"
demo "sort -n nums.txt | tr '\\n' ' '"
demo "sort -nr nums.txt | tr '\\n' ' '"
demo "sort -k2,2n people.txt"
demo "sort -k2,2nr -k1,1 people.txt"
demo "sort -t' ' -k3,3 -u people.txt | cut -d' ' -f3 | tr '\\n' ' '"
demo "sort -h sizes.txt | tr '\\n' ' '"
demo "sort -V versions.txt | tr '\\n' ' '"
demo "sort -c nums.txt; echo \"status \$? (1 = not sorted)\""
demo "printf 'b\\nA\\na\\nB\\n' | sort -f | tr '\\n' ' '"
demo "sort -m <(printf '1\\n4\\n') <(printf '2\\n3\\n') | tr '\\n' ' '"

# --- PART 2: uniq ------------------------------------------
echo ""
echo "== Part 2: uniq needs sorted input =="
demo "uniq fruit.txt | tr '\\n' ' '"
demo "sort fruit.txt | uniq | tr '\\n' ' '"
demo "sort fruit.txt | uniq -c"
demo "sort fruit.txt | uniq -d"
demo "sort fruit.txt | uniq -u"
demo "sort fruit.txt | uniq -c | sort -rn | head -2"
demo "printf 'A\\na\\nb\\n' | sort | uniq -i | tr '\\n' ' '"

# --- PART 3: cut, paste, tr --------------------------------
echo ""
echo "== Part 3: cut, paste, tr =="
demo "cut -d' ' -f1,3 people.txt | head -2"
demo "cut -d' ' -f2 --complement people.txt | head -2"
demo "cut -c1-3 people.txt | tr '\\n' ' '"
demo "paste a.txt b.txt"
demo "paste -d, a.txt b.txt"
demo "paste -sd, a.txt"
demo "paste - - < nums.txt"
demo "echo 'Hello World' | tr 'a-z' 'A-Z'"
demo "echo 'Hello World' | tr -d 'lo'"
demo "echo 'a    b     c' | tr -s ' '"
demo "echo 'Tel: +91 (98) 765-4321' | tr -cd '[:digit:]'; echo"
demo "echo 'abc' | tr 'abc' 'xyz'"

# --- PART 4: join and comm ---------------------------------
echo ""
echo "== Part 4: join (like SQL) and comm (set operations) =="
sort people.txt > p.sorted
sort scores.txt > s.sorted
demo "join p.sorted s.sorted"
demo "join -o 1.1,1.3,2.2 p.sorted s.sorted"
demo "join -a1 -e '-' -o 1.1,2.2 p.sorted s.sorted"
demo "join -v1 p.sorted s.sorted | cut -d' ' -f1 | tr '\\n' ' '"
demo "join -v2 p.sorted s.sorted"
cut -d' ' -f1 p.sorted > names1.txt
cut -d' ' -f1 s.sorted > names2.txt
demo "comm names1.txt names2.txt"
demo "comm -12 names1.txt names2.txt | tr '\\n' ' '"
demo "comm -23 names1.txt names2.txt | tr '\\n' ' '"
demo "comm -13 names1.txt names2.txt | tr '\\n' ' '"

# --- PART 5: diff and patch --------------------------------
echo ""
echo "== Part 5: diff and patch =="
printf '%s\n' one two three four five > v1.txt
printf '%s\n' one 2 three four FIVE six > v2.txt
demo "diff v1.txt v2.txt"
demo "diff -u v1.txt v2.txt | tail -n +3"
demo "diff -q v1.txt v2.txt; echo \"exit status \$?\""
demo "diff v1.txt v1.txt; echo \"exit status \$? (0 = same)\""
demo "diff -y --width=40 v1.txt v2.txt"
diff -u v1.txt v2.txt > change.patch
cp v1.txt work.txt
demo "patch --dry-run work.txt < change.patch"
patch -s work.txt < change.patch
demo "diff work.txt v2.txt && echo 'patched copy equals v2.txt'"
patch -s -R work.txt < change.patch
demo "diff work.txt v1.txt && echo 'reverted to v1.txt'"
mkdir -p dirA dirB
echo same > dirA/x; echo same > dirB/x
echo only-a > dirA/y
echo diff1 > dirA/z; echo diff2 > dirB/z
demo "diff -rq dirA dirB"

# --- PART 6: reshaping text --------------------------------
echo ""
echo "== Part 6: column, fold, fmt, nl, tac, rev =="
if command -v column > /dev/null 2>&1; then
    demo "column -t people.txt"
else
    demo "awk '{ printf \"%-8s %-4s %s\\n\", \$1, \$2, \$3 }' people.txt"
fi
demo "echo 'the quick brown fox jumps over the lazy dog' | fold -w 20 -s"
demo "echo 'the quick brown fox jumps over the lazy dog again and again' | fmt -w 30"
demo "nl -ba a.txt"
demo "nl -ba -w2 -s': ' a.txt"
demo "tac a.txt | tr '\\n' ' '"
demo "echo 'stressed' | rev"
demo "printf 'a\\tb\\n' | expand -t4 | cat -A"
demo "printf '%s\\n' c a b | tee sorted.tmp | sort | tr '\\n' ' '; echo; cat sorted.tmp | tr '\\n' ' '"

# --- PART 7: split, head, tail -----------------------------
echo ""
echo "== Part 7: slicing files =="
seq 1 7 > seven.txt
split -l 3 -d seven.txt part_
demo "ls part_*; head -n 3 part_00 | tr '\\n' ' '; echo; cat part_02"
cat part_* > joined.txt
demo "cmp seven.txt joined.txt && echo 'split + cat gives back the original'"
demo "head -n 3 seven.txt | tr '\\n' ' '"
demo "head -n -2 seven.txt | tr '\\n' ' '"
demo "tail -n 2 seven.txt | tr '\\n' ' '"
demo "tail -n +6 seven.txt | tr '\\n' ' '"
demo "head -c 5 text.txt; echo"
demo "sed -n '3,5p' seven.txt | tr '\\n' ' '"
printf '%s\n' "part one" "---" "part two" "---" "part three" > sections.txt
csplit -s -z -f sec_ sections.txt '/^---$/' '{*}'
demo "ls sec_*; cat sec_01"

# --- PART 8: counting and inspecting -----------------------
echo ""
echo "== Part 8: wc, seq, numfmt, od, checksums =="
demo "wc text.txt"
demo "wc -l < text.txt"
demo "wc -w < text.txt"
demo "wc -L text.txt"
demo "seq -s, 1 5"
demo "seq 10 -3 1 | tr '\\n' ' '"
demo "seq -w 8 11 | tr '\\n' ' '"
demo "yes ok | head -3 | tr '\\n' ' '"
demo "numfmt --to=iec 1536 5242880"
demo "numfmt --from=iec 2K 1M"
demo "basename /home/asha/report.tar.gz .gz; dirname /home/asha/report.tar.gz"
demo "printf 'hi\\n' | od -An -c"
demo "printf 'hi\\n' | sha256sum | cut -c1-16"
demo "shuf -n 3 -i 1-100 | wc -l"

# --- PART 9: recipes ---------------------------------------
echo ""
echo "== Part 9: pipelines you will use every week =="
demo "tr -cs 'a-z' '\\n' < text.txt | sort | uniq -c | sort -rn | head -3"
demo "cut -d' ' -f3 people.txt | sort | uniq -c | sort -rn"
demo "awk '{ print \$2 }' people.txt | sort -n | uniq -d"
demo "sort -k2,2nr people.txt | head -1 | cut -d' ' -f1"
demo "tail -n +2 people.txt | cut -d' ' -f1 | paste -sd'|'"
demo "grep -c siliguri people.txt"
demo "sort people.txt | nl -w1 -s'. ' | head -3"

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo ""
echo "Cleaned up. Demo folder removed. Run me again anytime!"
