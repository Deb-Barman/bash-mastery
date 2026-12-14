#!/usr/bin/env bash
# ==========================================================
# Lesson 35 - Code.sh
# Topic : dates, time and durations: date formats, parsing and
#         relative dates, epoch seconds, Bash built-ins
#         (printf %()T, EPOCHSECONDS), time zones, durations,
#         date arithmetic, validation, files and logs
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson35-demo
#         and cleans up after itself.
# Needs : GNU date (Linux, WSL). macOS: brew install coreutils
#         (the script then uses gdate). Bash 4.2+.
# ==========================================================

DEMO="$HOME/bash-practice/lesson35-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

# pick a GNU date
DATE_BIN="date"
if ! date --version 2> /dev/null | grep -q GNU; then
    if command -v gdate > /dev/null 2>&1; then
        DATE_BIN="gdate"
    else
        echo "This lesson needs GNU date. On macOS run: brew install coreutils (gives gdate)"
        cd "$HOME" && rm -r "$DEMO"
        exit 0
    fi
fi
date() { command "$DATE_BIN" "$@"; }
export DATE_BIN
export -f date

# every demo runs in UTC so the output is the same everywhere
export TZ=UTC

demo() {
    printf '\n$ %s\n' "$1"
    bash -c "$1" 2>&1 | head -12 | sed 's/^/   /'
}

EPOCH=1700000000      # 2023-11-14 22:13:20 UTC

# --- PART 1: formatting ------------------------------------
echo "== Part 1: date formats (fixed instant: epoch $EPOCH) =="
demo "date -d @$EPOCH '+%Y-%m-%d %H:%M:%S'"
demo "date -d @$EPOCH '+%F %T'"
demo "date -d @$EPOCH '+%A %d %B %Y'"
demo "date -d @$EPOCH '+day-of-year=%j weekday-number=%u week=%V zone=%Z offset=%z'"
demo "date -d @$EPOCH -I"
demo "date -d @$EPOCH --iso-8601=seconds"
demo "date -d @$EPOCH -R"
demo "date -d @$EPOCH '+%s'"
demo "date -d @$EPOCH '+%e|%d|%-d|%m|%-m'"
demo "date -d @$EPOCH '+%H|%I %p|%-H'"

# --- PART 2: parsing and relative dates --------------------
echo ""
echo "== Part 2: date -d understands English =="
demo "date -d '2026-10-18' +%F"
demo "date -d '2026-10-18 +10 days' +%F"
demo "date -d '2026-10-18 2 weeks ago' +%F"
demo "date -d '2026-10-18 next friday' '+%F %A'   # weekday words are IGNORED when a date is given"
demo "date -d '2026-10-18 12:00 tomorrow' '+%F %T'"
demo "date -d 'Oct 18 2026 3pm' '+%F %T'"
demo "date -d '2026-10-18 10:00 UTC +90 minutes' '+%F %R'"
demo "date -d '2026-12-31 +1 day' +%F"
next_weekday() {                # next_weekday YYYY-MM-DD DOW(1=Mon..7=Sun): first such day AFTER the date
    local dow days
    dow=$(date -d "$1" +%u)
    days=$(( (($2 - dow + 7) % 7) ))
    (( days == 0 )) && days=7
    date -d "$1 +$days days" '+%F %A'
}
export -f next_weekday
demo "next_weekday 2026-10-18 5"
demo "next_weekday 2026-10-23 5"
demo "date -d '2026-10-18' '+%A'"
demo "date -d '2026-10-18 next month' +%F"
demo "date -d 'first day of next month' 2>&1 | cut -c1-60"

# --- PART 3: month arithmetic traps ------------------------
echo ""
echo "== Part 3: month arithmetic is tricky =="
demo "date -d '2026-01-31 +1 month' +%F"
demo "date -d '2026-02-01 +1 month -1 day' +%F"
demo "date -d '2028-02-28 +1 day' +%F"
demo "date -d '2026-02-28 +1 day' +%F"
last_day_of_month() {           # last_day_of_month YEAR MONTH
    date -d "$1-$(printf '%02d' "$2")-01 +1 month -1 day" +%d
}
export -f last_day_of_month
demo "for m in 1 2 4 12; do echo -n \"month \$m: \"; last_day_of_month 2026 \$m; done"

# --- PART 4: Bash built-ins (no fork) ----------------------
echo ""
echo "== Part 4: built-ins: printf %()T, EPOCHSECONDS =="
printf '   printf %%(%%F %%T)T %s -> %(%F %T)T\n' "$EPOCH" "$EPOCH"
printf -v today '%(%Y-%m-%d)T' -1
echo "   printf -v today '%(%Y-%m-%d)T' -1  -> looks like a date: $([[ $today =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && echo yes)"
diff=$(( $(command "$DATE_BIN" +%s) - EPOCHSECONDS ))
echo "   EPOCHSECONDS matches date +%s (within 1 s): $(( diff >= 0 && diff <= 1 ? 1 : 0 )) (1 = yes)"
echo "   EPOCHREALTIME has microseconds: $([[ $EPOCHREALTIME =~ ^[0-9]+\.[0-9]{6}$ ]] && echo yes)"
SECONDS=0; sleep 1
echo "   SECONDS after sleep 1: $SECONDS"
start=$(date +%s%N)
sleep 0.2
elapsed_ms=$(( ($(date +%s%N) - start) / 1000000 ))
echo "   elapsed time with date +%s%N (at least 200 ms): $(( elapsed_ms >= 200 ? 1 : 0 )) (1 = yes)"

# --- PART 5: time zones ------------------------------------
echo ""
echo "== Part 5: time zones =="
if [ -e /usr/share/zoneinfo/Asia/Kolkata ]; then
    demo "for z in UTC Asia/Kolkata America/New_York Europe/London Asia/Tokyo; do printf '%-18s ' \$z; TZ=\$z date -d @$EPOCH '+%F %H:%M %Z (%z)'; done"
    demo "date -d 'TZ=\"Asia/Kolkata\" 2026-10-18 09:00' '+%F %T %Z'"
    demo "TZ=Asia/Kolkata date -d '2026-10-18 09:00 UTC' '+%F %T %Z'"
    demo "TZ=America/New_York date -d '2026-01-15 12:00 UTC' '+winter offset %z'; TZ=America/New_York date -d '2026-07-15 12:00 UTC' '+summer offset %z'"
else
    echo "   (no /usr/share/zoneinfo here: install tzdata to try zone conversions)"
fi

# --- PART 6: durations -------------------------------------
echo ""
echo "== Part 6: durations =="
hms() { printf '%02d:%02d:%02d' $(( $1 / 3600 )) $(( $1 % 3600 / 60 )) $(( $1 % 60 )); }
human() {                       # human SECONDS -> 2d 3h 4m 5s
    local s=$1 out="" d h m
    d=$(( s / 86400 )); h=$(( s % 86400 / 3600 )); m=$(( s % 3600 / 60 )); s=$(( s % 60 ))
    (( d > 0 )) && out+="${d}d "
    (( h > 0 )) && out+="${h}h "
    (( m > 0 )) && out+="${m}m "
    out+="${s}s"
    echo "$out"
}
export -f hms human
demo "hms 3725"
demo "human 183845"
demo "human 59"
days_between() {                # days_between YYYY-MM-DD YYYY-MM-DD
    local a b
    a=$(date -u -d "$1" +%s); b=$(date -u -d "$2" +%s)
    echo $(( (b - a) / 86400 ))
}
export -f days_between
demo "days_between 2026-10-18 2026-12-25"
demo "days_between 2026-12-25 2026-10-18"
demo "days_between 2026-01-01 2027-01-01"
age_in_years() {                # age_in_years BIRTH-DATE ON-DATE
    local by bm bd ty tm td age
    IFS=- read -r by bm bd <<< "$1"; IFS=- read -r ty tm td <<< "$2"
    age=$(( ty - by ))
    (( 10#$tm < 10#$bm || (10#$tm == 10#$bm && 10#$td < 10#$bd) )) && (( age-- ))
    echo "$age"
}
export -f age_in_years
demo "age_in_years 2000-12-25 2026-10-18"
demo "age_in_years 2000-10-18 2026-10-18"

# --- PART 7: validation and the octal trap -----------------
echo ""
echo "== Part 7: validating dates =="
valid_date() { date -d "$1" > /dev/null 2>&1; }
export -f valid_date
demo "for d in 2026-02-28 2026-02-30 2028-02-29 2026-13-01 not-a-date; do valid_date \$d && echo \"\$d valid\" || echo \"\$d INVALID\"; done"
strict_date() {                 # strict_date YYYY-MM-DD : round-trip check
    [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && [[ $(date -d "$1" +%F 2> /dev/null) == "$1" ]]
}
export -f strict_date
demo "for d in 2026-02-28 2026-02-30 26-2-3 'tomorrow'; do strict_date \"\$d\" && echo \"\$d strict-valid\" || echo \"\$d rejected\"; done"
echo "-- the octal trap (Lesson 26) with date parts --"
m=$(date -d 2026-08-05 +%m)
echo "   date +%m gives '$m'"
( echo "   without 10#: $(( m + 1 ))" ) 2>&1 | sed 's/^[^:]*: line [0-9]*: /   error: /'
echo "   with 10#:    $(( 10#$m + 1 ))"
echo "   or use %-m:  $(date -d 2026-08-05 +%-m)"

# --- PART 8: comparing, sorting, files ---------------------
echo ""
echo "== Part 8: comparing dates and file times =="
# shellcheck disable=SC2050
[[ 2026-10-18 < 2026-11-02 ]] && echo "   ISO dates compare correctly as plain strings: 2026-10-18 < 2026-11-02"
echo "   sort puts ISO dates in order: $(printf '%s\n' 2026-11-02 2025-12-31 2026-01-15 | sort | tr '\n' ' ')"
touch -d '2026-10-01 12:00 UTC' old.txt
touch -d '2026-10-15 12:00 UTC' new.txt
demo "stat -c '%Y %n' old.txt"
demo "date -r old.txt '+%F %T'"
demo "find . -type f -newermt '2026-10-10' -name '*.txt'"
demo "ls -l --time-style=long-iso old.txt new.txt | awk '{ print \$6, \$7, \$8 }'"
echo "   age of old.txt in days at 2026-10-18: $(( ($(date -d 2026-10-18 +%s) - $(stat -c %Y old.txt)) / 86400 ))"

# --- PART 9: logs ------------------------------------------
echo ""
echo "== Part 9: time in log files =="
cat > app.log << 'EOF'
2026-10-18 10:20:30 START job
2026-10-18 10:21:05 step one done
2026-10-18 10:45:10 step two done
2026-10-18 11:00:00 END job
EOF
demo "awk '\$1 \" \" \$2 >= \"2026-10-18 10:30:00\"' app.log"
demo "awk '\$2 >= \"10:21:00\" && \$2 < \"10:50:00\" { print \$2, \$3, \$4 }' app.log"
if awk --version 2> /dev/null | grep -q 'GNU Awk'; then
    demo "awk '{ split(\$2, t, \":\"); s = t[1] * 3600 + t[2] * 60 + t[3]; if (NR == 1) first = s; last = s } END { printf \"job ran %d seconds\\n\", last - first }' app.log"
    demo "awk '{ gsub(/[-:]/, \" \"); print strftime(\"%A\", mktime(\$1 \" \" \$2 \" \" \$3 \" 0 0 0\")); exit }' app.log"
else
    echo "   (strftime/mktime need gawk; the plain string comparisons above work in any awk)"
fi
first=$(date -d "$(sed -n 1p app.log | cut -c1-19)" +%s)
last=$(date -d "$(sed -n '$p' app.log | cut -c1-19)" +%s)
echo "   duration with date -d: $(human $(( last - first )))" 2> /dev/null || true

# --- PART 10: filenames and waiting ------------------------
echo ""
echo "== Part 10: timestamps in file names, sleeping until a time =="
stamp=$(command "$DATE_BIN" +%Y%m%d-%H%M%S)
echo "   name pattern backup-YYYYMMDD-HHMMSS.tar.gz, no colons or spaces: $([[ $stamp =~ ^[0-9]{8}-[0-9]{6}$ ]] && echo ok)"
seconds_until() {               # seconds_until HH:MM [NOW]
    local now t n
    now=${2:-$(command "$DATE_BIN" '+%F %T')}
    n=$(date -d "$now" +%s)
    t=$(date -d "${now%% *} $1" +%s)
    (( t <= n )) && t=$(date -d "${now%% *} $1 tomorrow" +%s)
    echo $(( t - n ))
}
export -f seconds_until
demo "seconds_until 09:00 '2026-10-18 08:30:00'"
demo "seconds_until 09:00 '2026-10-18 09:00:01'"
echo "   (a real script would then do: sleep \"\$(seconds_until 09:00)\")"

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo ""
echo "Cleaned up. Demo folder removed. Run me again anytime!"
