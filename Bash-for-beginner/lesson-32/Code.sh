#!/usr/bin/env bash
# ==========================================================
# Lesson 32 - Code.sh
# Topic : awk as a programming language: records and fields,
#         patterns, BEGIN/END, variables, arrays, string
#         functions, printf reports, joins, user functions,
#         script files, and a few gawk extras
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson32-demo
#         and cleans up after itself.
# Needs : any awk (gawk, mawk, macOS awk). The last part uses
#         gawk-only features and is skipped if gawk is absent.
# ==========================================================

DEMO="$HOME/bash-practice/lesson32-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

# demo "command": print it, then its output indented
demo() {
    printf '\n$ %s\n' "$1"
    bash -c "$1" 2>&1 | head -14 | sed 's/^/   /'
}

# --- sample files ------------------------------------------
cat > emp.txt << 'EOF'
Asha eng 5200
Ravi ops 4100
Meena eng 6100
Kabir hr 3900
Lina ops 4500
Omar eng 5800
EOF
cat > sales.csv << 'EOF'
region,product,qty,price
north,widget,10,2.50
south,gadget,5,10.00
north,gadget,3,10.00
east,widget,7,2.50
south,widget,12,2.50
east,gizmo,2,25.00
EOF
cat > access.log << 'EOF'
10.0.0.1 GET /index.html 200 512
10.0.0.2 GET /about.html 404 128
10.0.0.1 POST /login 302 64
10.0.0.3 GET /index.html 200 512
10.0.0.2 GET /missing 404 128
10.0.0.1 GET /index.html 200 512
10.0.0.4 GET /api/data 500 32
EOF
printf "%s\n" "widget 2.50" "gadget 10.00" "gizmo 25.00" "sprocket 1.50" > prices.txt
printf '%s\n' "widget 4" "gizmo 1" "gadget 2" > orders.txt

# --- PART 1: records and fields ----------------------------
echo "== Part 1: fields, NR, NF =="
demo "awk '{ print \$1, \$3 }' emp.txt | head -3"
demo "awk '{ print NR \": \" \$0 }' emp.txt | head -2"
demo "awk '{ print NF, \$NF }' emp.txt | head -2"
demo "awk -F, 'NR > 1 { print \$2 }' sales.csv | head -3"
demo "awk -v OFS=' | ' '{ print \$1, \$2, \$3 }' emp.txt | head -2"
demo "echo 'a b c' | awk '{ \$2 = \"X\"; print }'"
demo "echo 'a:b;c' | awk -F'[:;]' '{ print \$3, \$2, \$1 }'"

# --- PART 2: patterns --------------------------------------
echo ""
echo "== Part 2: patterns select records =="
demo "awk '\$3 > 5000' emp.txt"
demo "awk '/eng/ { print \$1 }' emp.txt"
demo "awk '\$2 == \"ops\" && \$3 > 4200' emp.txt"
demo "awk 'NR == 2, NR == 4 { print NR, \$1 }' emp.txt"
demo "awk '\$1 ~ /^[AK]/ { print \$1 }' emp.txt"
demo "awk '\$1 !~ /i/ { print \$1 }' emp.txt"
demo "awk 'END { print NR \" records\" }' emp.txt"

# --- PART 3: BEGIN / END and arithmetic --------------------
echo ""
echo "== Part 3: BEGIN, END, totals =="
demo "awk '{ s += \$3 } END { printf \"total=%d avg=%.1f\\n\", s, s / NR }' emp.txt"
demo "awk 'NR == 1 { min = max = \$3 } \$3 < min { min = \$3 } \$3 > max { max = \$3 } END { print \"min\", min, \"max\", max }' emp.txt"
demo "awk 'BEGIN { print \"Name\", \"Pay\" } { print \$1, \$3 } END { print \"--done--\" }' emp.txt | head -3"
demo "awk 'BEGIN { print 7 / 2, int(7 / 2), 7 % 2, 2 ^ 10 }'"

# --- PART 4: arrays ----------------------------------------
echo ""
echo "== Part 4: associative arrays =="
demo "awk '{ sum[\$2] += \$3 } END { for (d in sum) print d, sum[d] }' emp.txt | sort"
demo "awk '{ n[\$2]++ } END { for (d in n) print d, n[d] }' emp.txt | sort"
demo "awk '{ code[\$4]++ } END { for (c in code) print c, code[c] }' access.log | sort"
demo "awk '{ bytes[\$1] += \$5 } END { for (ip in bytes) print ip, bytes[ip] }' access.log | sort -k2,2nr | head -2"
demo "printf '%s\n' a b a c b a | awk '!seen[\$0]++'"
demo "echo 'the cat the dog the end' | awk '{ for (i = 1; i <= NF; i++) w[\$i]++ } END { for (k in w) print w[k], k }' | sort -rn | head -2"
demo "awk 'BEGIN { n = split(\"a,b,c\", parts, \",\"); print n, parts[1], parts[n] }'"
demo "awk 'BEGIN { a[1,2] = \"x\"; for (k in a) { split(k, ij, SUBSEP); print ij[1], ij[2], a[k] } }'"
demo "awk '{ r[NR] = \$1 } END { for (i = NR; i >= 1; i--) print r[i] }' emp.txt | head -3"

# --- PART 5: CSV and reports -------------------------------
echo ""
echo "== Part 5: formatted reports =="
demo "awk -F, 'NR > 1 { rev[\$1] += \$3 * \$4 } END { for (r in rev) printf \"%-6s %8.2f\\n\", r, rev[r] }' sales.csv | sort"
demo "awk -F, 'NR > 1 { t += \$3 * \$4 } END { printf \"TOTAL %.2f\\n\", t }' sales.csv"
demo "awk -F, 'NR == 1 { for (i = 1; i <= NF; i++) col[\$i] = i; next } { print \$col[\"product\"], \$col[\"qty\"] }' sales.csv | head -3"
cat > report.awk << 'EOF'
# report.awk: salary report with a user-defined function
function band(pay) {
    if (pay >= 5500) return "high"
    if (pay >= 4300) return "mid"
    return "low"
}
BEGIN { printf "%-8s %-5s %6s  %s\n", "NAME", "DEPT", "PAY", "BAND"; print "-----------------------------" }
{
    printf "%-8s %-5s %6d  %s\n", $1, $2, $3, band($3)
    total += $3
}
END { print "-----------------------------"; printf "%-14s %6d\n", "TOTAL", total }
EOF
demo "awk -f report.awk emp.txt"

# --- PART 6: string functions ------------------------------
echo ""
echo "== Part 6: string functions =="
demo "awk 'BEGIN { s = \"Hello, World\"; print length(s), toupper(s), tolower(s) }'"
demo "awk 'BEGIN { s = \"Hello, World\"; print substr(s, 1, 5), substr(s, 8), index(s, \"World\") }'"
demo "echo 'a-b-c' | awk '{ gsub(/-/, \"+\"); print }'"
demo "echo 'a-b-c' | awk '{ sub(/-/, \"+\"); print }'"
demo "echo 'order 4521 shipped' | awk 'match(\$0, /[0-9]+/) { print substr(\$0, RSTART, RLENGTH), RSTART, RLENGTH }'"
demo "awk 'BEGIN { x = sprintf(\"%05.1f|%-4s|%3d\", 3.14159, \"ab\", 7); print x }'"
demo "echo '  padded  ' | awk '{ gsub(/^ +| +\$/, \"\"); print \"[\" \$0 \"]\" }'"

# --- PART 7: joining two files -----------------------------
echo ""
echo "== Part 7: join with NR==FNR =="
demo "awk 'NR == FNR { price[\$1] = \$2; next } { printf \"%-7s %d x %5.2f = %6.2f\\n\", \$1, \$2, price[\$1], \$2 * price[\$1] }' prices.txt orders.txt"
demo "awk 'NR == FNR { seen[\$1]; next } !(\$1 in seen)' orders.txt prices.txt"

# --- PART 8: shell variables -------------------------------
echo ""
echo "== Part 8: passing values in =="
limit=5000
demo "awk -v min=$limit '\$3 >= min { print \$1 }' emp.txt"
demo "dept=ops; awk -v d=\"\$dept\" '\$2 == d { n++ } END { print d, n }' emp.txt"
demo "HOME_NAME=Asha awk 'BEGIN { print ENVIRON[\"HOME_NAME\"] }'"
demo "awk 'BEGIN { print ARGC, ARGV[1] }' emp.txt"

# --- PART 9: control flow ----------------------------------
echo ""
echo "== Part 9: control flow =="
demo "awk 'BEGIN { for (i = 1; i <= 5; i++) { if (i % 2) continue; printf \"%d \", i }; print \"\" }'"
demo "awk '{ if (\$3 > 5000) tag = \"high\"; else tag = \"normal\"; print \$1, tag }' emp.txt | head -2"
demo "awk 'NR == 3 { print \$1; exit }' emp.txt"
demo "awk '{ print (\$3 > 5000 ? \"HIGH\" : \"ok\"), \$1 }' emp.txt | head -2"
demo "awk '/hr/ { next } { print \$1 }' emp.txt | head -3"

# --- PART 10: gawk extras ----------------------------------
echo ""
echo "== Part 10: gawk-only extras (skipped on other awks) =="
if awk --version 2> /dev/null | grep -q 'GNU Awk'; then
    demo "awk '{ a[NR] = \$3 } END { n = asort(a); print a[1], a[n] }' emp.txt"
    demo "echo 'John Smith' | awk '{ print gensub(/(\\w+) (\\w+)/, \"\\\\2, \\\\1\", \"g\") }'"
    demo "echo 'a,\"b,c\",d' | awk 'BEGIN { FPAT = \"([^,]+)|(\\\"[^\\\"]+\\\")\" } { print NF, \$2 }'"
    demo "awk 'BEGIN { print toupper(substr(\"gawk\", 1, 1)) substr(\"gawk\", 2) }'"
else
    echo "   (this awk is not gawk; install gawk to try asort, gensub, FPAT)"
fi

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo ""
echo "Cleaned up. Demo folder removed. Run me again anytime!"
