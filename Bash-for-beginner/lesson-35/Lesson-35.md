# Lesson 35 — Dates, Time & Durations

**Level 8 · Data & Text Wizardry · Time: ~75 minutes**

---

## 🎯 What you will learn

- The three ideas behind all time code: **epoch**, **UTC**, **time zone**
- `date` formats (`%F %T %s %A ...`) and ISO 8601
- `date -d`: parsing and **relative dates** ("+10 days", "tomorrow"), and what it does **not** understand
- Bash built-ins: `printf '%(...)T'`, `EPOCHSECONDS`, `EPOCHREALTIME`, `SECONDS`
- **Time zones** and daylight saving time
- **Durations**: seconds to `HH:MM:SS`, days between dates, age
- Validating dates, the **octal trap**, comparing dates, file times, and log timestamps

> **Rule of thumb:** compute in **epoch seconds** (or UTC), and convert to a human format **only for display**. Most date bugs come from mixing local time, month lengths, and daylight saving.

> **Portability:** this lesson uses **GNU `date`** (Linux, WSL). On macOS install `coreutils` (`brew install coreutils`) and use `gdate`; see the table in section 3.

---

## 1. Three ideas

| Idea | Meaning |
|------|---------|
| **Epoch time** | seconds since `1970-01-01 00:00:00 UTC`: one number for one instant, same everywhere (`date +%s`) |
| **UTC** | the world reference clock, no daylight saving |
| **Time zone** | a **rule set** (`Asia/Kolkata`, `America/New_York`) that turns an instant into a local clock reading, including DST changes |

An **instant** is a point in time. A **local time** like "09:00" is only meaningful together with a zone. Store instants (epoch or ISO with offset), show local times.

**ISO 8601** is the format to use in files, logs, and APIs: `2026-10-18`, `2026-10-18T14:30:00Z`, `2026-10-18T14:30:00+05:30`. It sorts correctly **as plain text**.

> 🐍 **Python bridge:** epoch = `time.time()` / `datetime.timestamp()`, UTC = `datetime.now(timezone.utc)`, zones = `zoneinfo.ZoneInfo("Asia/Kolkata")`. The same rule applies there: store UTC, display local.

---

## 2. Formatting with `date`

```bash
date                              # now, in your local format
date +%s                          # epoch seconds
date -u                           # now in UTC
date '+%Y-%m-%d %H:%M:%S'         # 2026-10-18 14:30:05   (same as '+%F %T')
date -I                           # 2026-10-18            (ISO date)
date --iso-8601=seconds           # 2026-10-18T14:30:05+05:30
date -R                           # RFC 5322 (used in email headers)
date -d @1700000000 '+%F %T'      # epoch → readable
```

| Code | Meaning | Code | Meaning |
|------|---------|------|---------|
| `%Y %m %d` | year, month `01-12`, day `01-31` | `%H %M %S` | 24-hour, minute, second |
| `%F` | `%Y-%m-%d` | `%T` | `%H:%M:%S` |
| `%R` | `%H:%M` | `%I %p` | 12-hour and AM/PM |
| `%A %a` | weekday name, short | `%B %b` | month name, short |
| `%j` | day of year `001-366` | `%u` | weekday number `1`=Mon … `7`=Sun |
| `%V %G` | ISO week number and its year | `%U` | week number (Sunday first) |
| `%s` | epoch seconds | `%N` | nanoseconds (`%s%N` for timing) |
| `%Z %z` | zone name, offset (`+0530`) | `%e` | day, **space**-padded |

GNU extras: a `-` removes padding (`%-d` → `5`, `%-m` → `8`), `_` pads with spaces, `^` upper-cases (`%^a` → `SUN`).

Locale changes names (`%A`). For predictable output in scripts, set `LC_ALL=C` or use numbers.

---

## 3. Parsing and relative dates: `date -d`

`-d` (or `--date`) accepts many English forms:

```bash
date -d '2026-10-18' +%F                     # absolute date
date -d '2026-10-18 +10 days' +%F            # 2026-10-28
date -d '2026-10-18 2 weeks ago' +%F         # 2026-10-04
date -d '2026-10-18 12:00 tomorrow' '+%F %T' # 2026-10-19 12:00:00
date -d 'Oct 18 2026 3pm' '+%F %T'           # 2026-10-18 15:00:00
date -d '2026-10-18 10:00 UTC +90 minutes' +%R   # 11:30
date -d '3 days ago' +%F                     # relative to NOW
date -d 'next friday' +%F                    # relative to NOW
date -d @1700000000                          # from epoch
```

Things that surprise people:

| Surprise | Explanation / fix |
|----------|-------------------|
| `date -d '2026-10-18 next friday'` gives the **same date** | weekday words are **ignored** when an explicit date is given. Compute with `%u` (see `next_weekday` in `Code.sh`) |
| `date -d '10:00 +90 minutes'` is invalid | `+90` after a time is read as a **time zone offset**. Write `10:00 UTC +90 minutes` or `10:00 90 minutes` |
| `date -d 'first day of next month'` is invalid | that phrase is PHP/`strtotime`, **not** GNU date. Build it: `date -d "$(date +%Y-%m-01) +1 month" +%F` |
| `date -d '2026-01-31 +1 month'` gives **March 3** | February 31 does not exist and overflows. Add a month to the **1st**, then adjust |
| `date -d '+1 day'` near a DST change | "one day" is 23 or 25 hours that day. Use UTC (`-u`) for pure arithmetic |

macOS / BSD equivalents:

| Task | GNU | BSD / macOS |
|------|-----|-------------|
| epoch → date | `date -d @N` | `date -r N` |
| parse text | `date -d '2026-10-18' +%s` | `date -j -f '%Y-%m-%d' 2026-10-18 +%s` |
| add 3 days | `date -d '+3 days'` | `date -v+3d` |
| file mtime | `stat -c %Y f` | `stat -f %m f` |
| easiest fix | | `brew install coreutils`, then `gdate` |

---

## 4. Bash built-ins (no `fork`)

Calling `date` starts a new process each time. In a loop that is slow. Bash can format time itself:

```bash
printf '%(%F %T)T\n' -1                 # now        (-1 = current time)
printf '%(%F %T)T\n' 1700000000         # a given epoch
printf -v stamp '%(%Y%m%d-%H%M%S)T' -1  # into a variable, no subshell
echo "$EPOCHSECONDS"                    # epoch seconds (Bash 5.0+)
echo "$EPOCHREALTIME"                   # 1700000000.123456  (microseconds)
echo "$SECONDS"                         # seconds since the script started (assignable)
```

Time a command with `EPOCHREALTIME` (Lesson 30) or with `date +%s%N` (nanoseconds, GNU):

```bash
start=$(date +%s%N); sleep 0.2; echo "$(( ($(date +%s%N) - start) / 1000000 )) ms"
```

`printf '%(...)T'` uses the **local** time zone (or `TZ`) and needs Bash 4.2+.

---

## 5. Time zones

The zone comes from the `TZ` environment variable (names from `/usr/share/zoneinfo`, package `tzdata`):

```bash
TZ=Asia/Kolkata      date '+%F %T %Z'        # now in India
TZ=America/New_York  date -d @1700000000 '+%F %H:%M %Z (%z)'     # an instant in New York
TZ=Asia/Tokyo        date -d '2026-10-18 09:00 UTC' '+%F %T %Z'  # UTC → Tokyo
date -u -d 'TZ="Asia/Kolkata" 2026-10-18 09:00' '+%F %T %Z'      # a LOCAL time elsewhere → UTC
timedatectl                                  # system zone (systemd)
```

| Fact | Consequence |
|------|-------------|
| `Asia/Kolkata` is `+05:30`, `Asia/Kathmandu` is `+05:45` | zones are **not** always whole hours |
| New York is `-0500` in winter and `-0400` in summer | the offset depends on the **date** |
| on the DST change day a local hour is skipped or repeated | "02:30" can mean nothing or two instants |
| `EST`, `IST` are **ambiguous** abbreviations (`IST` = India, Israel, Ireland) | use `Region/City` names |

For servers: run them in **UTC**, log in UTC (or ISO with offset), and convert only when showing people.

---

## 6. Durations and date arithmetic

Convert dates to **epoch**, subtract, divide:

```bash
hms() { printf '%02d:%02d:%02d' $(( $1 / 3600 )) $(( $1 % 3600 / 60 )) $(( $1 % 60 )); }      # 3725 → 01:02:05

days_between() {                               # days_between 2026-10-18 2026-12-25 → 68
    local a b
    a=$(date -u -d "$1" +%s); b=$(date -u -d "$2" +%s)
    echo $(( (b - a) / 86400 ))
}
```

Use `-u` so daylight saving cannot make a "day" 23 or 25 hours. Dividing by 86400 then gives whole days.

Human-readable duration (`183845` → `2d 3h 4m 5s`) is just integer division and `%` with units 86400, 3600, 60 (see `human` in `Code.sh`). Age in years needs a birthday check:

```bash
IFS=- read -r by bm bd <<< "$birth"; IFS=- read -r ty tm td <<< "$today"
age=$(( ty - by ))
(( 10#$tm < 10#$bm || (10#$tm == 10#$bm && 10#$td < 10#$bd) )) && (( age-- ))
```

> 🐍 **Python bridge:** `datetime(2026,12,25) - datetime(2026,10,18)` gives a `timedelta` and `.days`. In Bash there are no date objects, only **numbers**, so you do the same with epoch seconds.

Other useful pieces: the day of week (`date -d 2026-10-18 +%A`), week number (`%V`), leap year check (`date -d 'Feb 29 2028' >/dev/null`), and the last day of a month (`date -d "2026-02-01 +1 month -1 day" +%d`).

---

## 7. Validating dates, and the octal trap

```bash
valid_date() { date -d "$1" > /dev/null 2>&1; }          # accepts "tomorrow", "next week" ...

strict_date() {                                          # accepts ONLY real YYYY-MM-DD dates
    [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && [[ $(date -d "$1" +%F 2> /dev/null) == "$1" ]]
}
strict_date 2026-02-30 || echo "rejected"                # February 30 does not round-trip
```

The **round trip** (parse, then print, then compare) is what catches invalid days.

`%m`, `%d`, `%H` give **zero-padded** numbers, and Bash reads a leading `0` as **octal** (Lesson 26):

```bash
m=$(date +%m)            # "08"
echo $(( m + 1 ))        # error: value too great for base
echo $(( 10#$m + 1 ))    # 9
date +%-m                # "8" (no padding): often the simplest fix
```

---

## 8. Comparing dates and file times

```bash
[[ 2026-10-18 < 2026-11-02 ]] && echo earlier      # ISO strings compare correctly
printf '%s\n' 2026-11-02 2025-12-31 | sort          # and sort correctly
stat -c %Y file                 # modification time, epoch (GNU)    stat -f %m file on BSD
date -r file '+%F %T'           # mtime, readable
touch -d '2026-10-01 12:00 UTC' file                # set a file's time
find . -newermt '2026-10-10'                        # files modified after a date
find . -mtime +30                                   # older than 30 days (Lesson 33)
ls -l --time-style=long-iso                         # sortable dates in listings
echo $(( ( $(date +%s) - $(stat -c %Y file) ) / 86400 ))    # age of a file in days
```

The plain-string comparison works **only** for fixed-width ISO format (`YYYY-MM-DD HH:MM:SS`). `12/31/2025` or `Oct 18` will not sort.

---

## 9. Logs: time ranges and durations

If the log lines start with ISO timestamps, plain `awk` string comparison is enough and **very fast**:

```bash
awk '$1 " " $2 >= "2026-10-18 10:30:00"' app.log                  # everything from 10:30
awk '$2 >= "10:21:00" && $2 < "10:50:00"' app.log                 # a time window on one day
```

For arithmetic **inside awk**, split the time yourself (`t[1]*3600 + t[2]*60 + t[3]`) or use gawk's `mktime("YYYY MM DD HH MM SS")` and `strftime(fmt, epoch)`.

Calling `date -d` once **per line** of a big log is slow (one process per line). Convert in awk, or convert only the first and last line:

```bash
first=$(date -d "$(head -1 app.log | cut -c1-19)" +%s)
last=$(date -d "$(tail -1 app.log | cut -c1-19)" +%s)
echo "$(( last - first )) seconds"
```

---

## 10. File names and waiting until a time

```bash
backup="backup-$(date +%Y%m%d-%H%M%S).tar.gz"      # sortable, no spaces or colons in the name
printf -v stamp '%(%Y%m%d)T' -1                    # without starting `date`

seconds_until() {                                  # seconds until the next HH:MM
    local now t
    now=$(date +%s); t=$(date -d "$1" +%s)
    (( t <= now )) && t=$(date -d "$1 tomorrow" +%s)
    echo $(( t - now ))
}
sleep "$(seconds_until 09:00)"                     # wait for 9 o'clock
```

For real scheduling use `cron` (`0 9 * * *`), `systemd` timers (Lesson 42), or `at`. A `sleep`-based loop drifts and dies with the shell.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `$(( $(date +%m) + 1 ))` in August | octal error (`08`) | `10#$m` or `%-m` |
| `date -d '2026-10-18 next friday'` | weekday ignored | compute with `%u` |
| `date -d '10:00 +90 minutes'` | `+90` is a time zone | add `UTC` or drop the `+` |
| `date -d 'first day of next month'` | not supported by GNU date | `"$(date +%Y-%m-01) +1 month"` |
| `date -d '2026-01-31 +1 month'` | March 3 | add to the 1st, subtract a day if needed |
| dividing local times by 86400 across DST | a day off by an hour | use `date -u` |
| `EST`/`IST` abbreviations | ambiguous | `Asia/Kolkata` style names |
| `date` called in a loop of thousands | very slow | `printf '%(...)T'` or awk `strftime` |
| comparing `12/31/2025` strings | wrong order | ISO format |
| local time stored in a file | unreadable after a DST or zone change | UTC or ISO with offset |
| `%j`, `%U`, `%V` mixed up | wrong week numbers | `%V` + `%G` for ISO weeks |
| `date +%s%N` on macOS | prints a literal `N` | `gdate` or `EPOCHREALTIME` (Bash 5) |
| 32-bit systems | epoch overflows in **2038** | use 64-bit systems |
| `sleep` until 9:00 in a script | misses DST, dies with the shell | `cron` / systemd timer |
| `touch -d` and `date -d` with other locales | month names fail | `LC_ALL=C` or numeric dates |
| leap seconds | ignored by `date` (`%S` can be `60` only in rare logs) | do not worry |

---

## ✅ Summary

- Compute in **epoch seconds / UTC**, display in a zone; use **ISO 8601** (sortable) in files and logs
- `date '+%F %T'`, `%s`, `%A`, `%j`, `%u`, `%V`, `%Z %z`; `-I`, `--iso-8601=seconds`, `-u`
- `date -d` parses `+10 days`, `tomorrow`, `@epoch`; weekday words are **ignored** with an explicit date, `+90` after a time is a **zone**, and "first day of" is **unsupported**
- Month arithmetic overflows (Jan 31 + 1 month = Mar 3): start from the 1st
- Bash built-ins: `printf '%(%F %T)T' -1`, `EPOCHSECONDS`, `EPOCHREALTIME`, `SECONDS` (no process started)
- Zones: `TZ=Region/City date ...`; offsets depend on the date (DST); avoid `EST`/`IST`
- Durations: epoch difference with `date -u`, integer division for `d/h/m/s`, **round-trip** to validate
- Watch the **octal trap** with `%m`, `%d`, `%H`; use `10#` or `%-m`
- Logs: compare ISO text in `awk`; do not call `date` per line

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
