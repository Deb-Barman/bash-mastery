# Lesson 35 — Resources

## 📋 Cheat Sheet

**Format codes (GNU `date`)**

| Code | Meaning | Code | Meaning |
|------|---------|------|---------|
| `%F` `%T` `%R` | `YYYY-MM-DD` · `HH:MM:SS` · `HH:MM` | `%s` `%N` | epoch seconds · nanoseconds |
| `%Y %m %d` | year, month, day | `%H %M %S` | hour, minute, second |
| `%A %a` `%B %b` | weekday, month names | `%u` `%V` `%G` `%j` | weekday 1-7, ISO week, ISO year, day of year |
| `%Z` `%z` | zone name, `+0530` | `%I %p` `%e` | 12-hour, AM/PM, space-padded day |
| `%-d` `%-m` `%-H` | **no padding** | `%^a` `%_d` | upper-case, space padding |

**Commands**

```bash
date +%s                              # now, epoch
date -u '+%F %T'                      # now, UTC
date -d @1700000000 '+%F %T'          # epoch → text
date -d '2026-10-18' +%s              # text → epoch
date -d '2026-10-18 +10 days' +%F     # arithmetic
date -d '2026-10-18 12:00 tomorrow'   # relative words work with a date
TZ=Asia/Kolkata date -d @N '+%F %T %Z'
date -u -d 'TZ="Asia/Kolkata" 2026-10-18 09:00' '+%F %T %Z'
date -r file '+%F %T'                 # file mtime
stat -c %Y file                       # mtime epoch
touch -d '2026-10-01 12:00 UTC' file
find . -newermt '2026-10-10'
```

**Built-ins (no process):**

```bash
printf '%(%F %T)T\n' -1                # now
printf -v ts '%(%Y%m%d-%H%M%S)T' -1    # into a variable
echo "$EPOCHSECONDS" "$EPOCHREALTIME" "$SECONDS"
```

**What GNU date does NOT do:** weekday words with an explicit date are ignored · `10:00 +90 minutes` (add `UTC`) · `first/last day of month` · `Jan 31 +1 month` overflows (start from the 1st)

**Patterns**

```bash
days=$(( ( $(date -u -d "$b" +%s) - $(date -u -d "$a" +%s) ) / 86400 ))
printf '%02d:%02d:%02d\n' $((s/3600)) $((s%3600/60)) $((s%60))
[[ $d =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ && $(date -d "$d" +%F 2>/dev/null) == "$d" ]]
echo $(( 10#$(date +%m) + 1 ))
```

**macOS/BSD:** `date -r N` · `date -j -f '%Y-%m-%d' X +%s` · `date -v+3d` · `stat -f %m f` · or `brew install coreutils` → `gdate`

---

## 🏋️ Exercises

Set up (and make every answer reproducible):

```bash
mkdir -p ~/bash-practice/ex35 && cd ~/bash-practice/ex35
export TZ=UTC
printf '%s\n' "2026-10-18 10:20:30 START" "2026-10-18 10:45:10 WORK" "2026-10-18 11:00:00 END" > app.log
```

**Level A: Easy**
1. Print today's date as `YYYY-MM-DD`.
2. Print the epoch for `2026-10-18 00:00:00` (UTC).
3. Convert epoch `1700000000` to a readable UTC date and time.
4. Print the weekday **name** of `2026-12-25`.

**Level B: Medium**
5. Print the date 45 days after `2026-10-18`.
6. How many days are there between `2026-10-18` and `2027-03-01`?
7. What is `10:30` in Kolkata as UTC on `2026-10-18`?
8. Format epoch `1700000000` using only Bash (no `date` command).
9. Write `strict_date` that accepts only real dates in the form `YYYY-MM-DD`.
10. Convert `5400` seconds to `H:MM:SS`.

**Level C: Challenge**
11. Write `last_day YEAR MONTH` that prints the number of days in that month (leap-year aware).
12. Write `next_weekday DATE DOW` (`1`=Mon … `7`=Sun) that prints the first such day **after** DATE.
13. Write `is_leap YEAR` that returns success for leap years, using only `date`.
14. Write `elapsed CMD...` that runs a command and prints how many milliseconds it took (`EPOCHREALTIME`).
15. From `app.log`, print the lines at or after `10:30:00` and the duration between the first and last line as `HH:MM:SS`.
16. Make `backup_name PREFIX` that returns `PREFIX-YYYYMMDD-HHMMSS.tar.gz` without starting the `date` program.
17. (Think!) Why does `date -d '2026-01-31 +1 month'` give March 3, and how do you get the end of February?
18. (Think!) Why does `$(( $(date +%m) + 1 ))` fail in August and September but not in October?
19. (Think!) Why should you use `date -u` for day arithmetic?
20. 🐍 Write Python for #6, #12, and #5 and compare.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
date +%F

# 2
date -u -d '2026-10-18 00:00:00' +%s        # 1792281600

# 3
date -u -d @1700000000 '+%F %T'             # 2023-11-14 22:13:20

# 4
date -d 2026-12-25 +%A                       # Friday

# 5
date -d '2026-10-18 +45 days' +%F            # 2026-12-02

# 6
echo $(( ( $(date -u -d 2027-03-01 +%s) - $(date -u -d 2026-10-18 +%s) ) / 86400 ))    # 134

# 7
date -u -d 'TZ="Asia/Kolkata" 2026-10-18 10:30' '+%F %T %Z'      # 2026-10-18 05:00:00 UTC

# 8
printf '%(%F %T)T\n' 1700000000

# 9
strict_date() {
    [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && [[ $(date -d "$1" +%F 2> /dev/null) == "$1" ]]
}
strict_date 2026-02-28 && echo ok
strict_date 2026-02-30 || echo bad

# 10
s=5400
printf '%d:%02d:%02d\n' $(( s / 3600 )) $(( s % 3600 / 60 )) $(( s % 60 ))    # 1:30:00

# 11
last_day() { date -d "$1-$(printf '%02d' "$2")-01 +1 month -1 day" +%d; }
last_day 2028 2        # 29
last_day 2026 2        # 28

# 12
next_weekday() {
    local dow days
    dow=$(date -d "$1" +%u)
    days=$(( ($2 - dow + 7) % 7 ))
    (( days == 0 )) && days=7
    date -d "$1 +$days days" '+%F %A'
}
next_weekday 2026-10-18 1        # 2026-10-19 Monday

# 13
is_leap() { date -d "$1-02-29" > /dev/null 2>&1; }
is_leap 2028 && echo leap
is_leap 2026 || echo common

# 14
elapsed() {
    local start=$EPOCHREALTIME
    "$@"
    echo "took $(( (${EPOCHREALTIME/./} - ${start/./}) / 1000 )) ms" >&2
}
elapsed sleep 0.3

# 15
awk '$2 >= "10:30:00"' app.log
first=$(date -u -d "$(head -1 app.log | cut -c1-19)" +%s)
last=$(date -u -d "$(tail -1 app.log | cut -c1-19)" +%s)
s=$(( last - first ))
printf '%02d:%02d:%02d\n' $(( s / 3600 )) $(( s % 3600 / 60 )) $(( s % 60 ))        # 00:39:30

# 16
backup_name() { printf '%s-%(%Y%m%d-%H%M%S)T.tar.gz\n' "$1" -1; }
backup_name db

# 17
# February 31 does not exist, so the extra days overflow into March. Add the month to the
# FIRST of the month and then step back: date -d '2026-02-01 +1 month -1 day' (Feb 28).

# 18
# %m gives "08" and "09"; a leading 0 means OCTAL in Bash arithmetic and 8 and 9 are not
# octal digits. "10", "11", "12" are fine. Use 10#$(date +%m) or date +%-m.

# 19
# In a local zone a "day" can be 23 or 25 hours on a daylight-saving change, so dividing
# by 86400 can be off. UTC has no DST, so every day is exactly 86400 seconds.

# 20
# from datetime import date, timedelta
# print((date(2027,3,1) - date(2026,10,18)).days)                  # 134
# print(date(2026,10,18) + timedelta(days=45))                      # 2026-12-02
# d = date(2026,10,18); print(d + timedelta(days=(1 - d.isoweekday()) % 7 or 7))
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `date: invalid date '...'` | unsupported phrase, or `+90` read as zone | use `UTC +90 minutes`; build "first day" yourself |
| `value too great for base (error token is "08")` | `%m`/`%d` with leading zero in `$(( ))` | `10#$m` or `%-m` |
| wrong day count across a DST change | local-time division | `date -u` |
| Jan 31 + 1 month = Mar 3 | month overflow | start from the 1st |
| weekday ignored | explicit date plus "next friday" | compute with `%u` |
| output differs between machines | locale or zone | `LC_ALL=C`, `TZ=UTC` |
| `date: illegal option -- d` | macOS date | `gdate` / BSD flags |
| `%N` prints `N` | BSD date | `EPOCHREALTIME` or `gdate` |
| script is slow in a loop | `date` per iteration | `printf '%(...)T'` |
| file name with `:` breaks tools | `%T` in a name | `%H%M%S` |
| log lines do not sort | non-ISO format | convert or use epoch |
| cron job runs at the wrong hour | server zone differs | set `TZ` / use UTC |

---

## 💡 Habits of pro coders

1. **Epoch or UTC for logic, local only for display.**
2. **ISO 8601** everywhere in files, logs, and file names (`%Y%m%d-%H%M%S`).
3. **`date -u` for arithmetic**, `Region/City` names for zones, never `EST`/`IST`.
4. **Validate by round trip**, not just "date accepted it".
5. **`10#` or `%-m`** for date parts in arithmetic.
6. **Use built-ins** (`printf '%(...)T'`, `EPOCHSECONDS`) inside loops.
7. **Set `TZ` and `LC_ALL`** explicitly in tests so results are reproducible.
8. **Let `cron`/systemd schedule**, not `sleep` loops.

## 📚 Extra resources

- **`man date`**, and the GNU manual, chapter "Date input formats": **gnu.org/software/coreutils/manual**
- **`man 3 strftime`** (the format codes)
- **iana.org/time-zones** and `ls /usr/share/zoneinfo`
- **en.wikipedia.org/wiki/ISO_8601**
- **crontab.guru** (cron expressions), **`man systemd.time`**
- **zachholman.com/talk/utc-is-enough-for-everyone-right** (why time zones are hard)

## 🧠 Self-check

1. What is epoch time, and why compute with it?
2. Name three things GNU `date -d` does **not** do the way you might expect.
3. Why does `$(( $(date +%m) + 1 ))` fail in August?
4. How do you find the number of days between two dates reliably?
5. How do you format the current time without starting a process?
6. Why is ISO 8601 good for logs and file names?

## ➡️ Next: Lesson 36 — Coreutils Power Tools (`sort`, `join`, `comm`, `paste`, `diff`, `patch`, `column`, `split` ...)
