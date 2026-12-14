# Lesson 35 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Safe: everything happens in `~/bash-practice/lesson35-demo`, deleted at the end. Needs **GNU `date`**: on macOS it looks for `gdate` (`brew install coreutils`) and exits politely if it finds neither. Takes about 2 seconds.

Two choices make the output **identical on every machine**:

- `export TZ=UTC` at the top: every demo runs in UTC
- all demos use a **fixed instant**, epoch `1700000000` = `2023-11-14 22:13:20 UTC`, or fixed dates, instead of "now"

Where the script *does* use "now" (Parts 4 and 10), it prints the **result of a check** (`yes`, `1`) rather than a clock reading. The script also wraps `date` in a function so that `gdate` can be used transparently, and exports it with `export -f` so the `demo` helper's `bash -c` can see it.

---

## Part 1: formats

| Command | Result |
|---------|--------|
| `+%Y-%m-%d %H:%M:%S` | `2023-11-14 22:13:20` |
| `+%A %d %B %Y` | `Tuesday 14 November 2023` |
| `%j %u %V %Z %z` | day 318 of the year, weekday 2 (Tuesday), ISO week 46, `UTC`, `+0000` |
| `-I` | `2023-11-14` |
| `--iso-8601=seconds` | `2023-11-14T22:13:20+00:00` |
| `-R` | `Tue, 14 Nov 2023 22:13:20 +0000` (email format) |
| `+%s` | back to `1700000000` |
| `%e\|%d\|%-d\|%m\|%-m` | `14\|14\|14\|11\|11`; the `-` flag removes padding (it matters for days 1-9) |
| `%H\|%I %p\|%-H` | `22\|10 PM\|22` |

---

## Part 2: parsing English

`date -d` turns text into an instant: `+10 days` → `2026-10-28`, `2 weeks ago` → `2026-10-04`, `12:00 tomorrow` → `2026-10-19 12:00:00`, `Oct 18 2026 3pm` → `15:00:00`, `10:00 UTC +90 minutes` → `11:30`, `2026-12-31 +1 day` → `2027-01-01`.

Three **real** behaviours the demo shows on purpose:

1. `'2026-10-18 next friday'` prints `2026-10-18 Sunday`: with an explicit date, the weekday word is **ignored**. The function `next_weekday` computes it instead: `dow=$(date -d "$1" +%u)`, then `days=(( (target - dow + 7) % 7 ))`, and `7` if the result is `0`. From Sunday 2026-10-18 the next Friday (`5`) is `2026-10-23`; from that Friday, the next Friday is `2026-10-30`.
2. Without the `UTC`, `10:00 +90 minutes` is **invalid**, because `+90` is read as a time-zone offset.
3. `'first day of next month'` is **invalid** in GNU date (it is PHP syntax). `2026-10-18 next month` works and gives `2026-11-18`.

---

## Part 3: month arithmetic

| Command | Result | Why |
|---------|--------|-----|
| `2026-01-31 +1 month` | `2026-03-03` | February 31 does not exist; the extra days overflow into March |
| `2026-02-01 +1 month -1 day` | `2026-02-28` | start from the **1st**, then step back: the last day of February |
| `2028-02-28 +1 day` | `2028-02-29` | leap year |
| `2026-02-28 +1 day` | `2026-03-01` | not a leap year |

`last_day_of_month 2026 M` applies the pattern: `31, 28, 30, 31` for months 1, 2, 4, 12. `printf '%02d'` pads the month so the date string is valid.

---

## Part 4: Bash built-ins

- `printf '%(%F %T)T' 1700000000` formats an epoch with **no process started**: `2023-11-14 22:13:20`
- `printf -v today '%(%Y-%m-%d)T' -1` stores today's date; the script checks it looks like `YYYY-MM-DD`
- `EPOCHSECONDS` equals `date +%s` within one second (prints `1`)
- `EPOCHREALTIME` has six decimals (microseconds)
- `SECONDS=0; sleep 1` then `$SECONDS` is `1`
- `date +%s%N` (nanoseconds) times `sleep 0.2`: at least 200 ms elapsed

---

## Part 5: time zones

The same instant, `1700000000`, printed in five zones:

| Zone | Local time |
|------|-----------|
| UTC | `2023-11-14 22:13` |
| Asia/Kolkata | `2023-11-15 03:43 IST (+0530)`: next day, half-hour offset |
| America/New_York | `2023-11-14 17:13 EST (-0500)` |
| Europe/London | `2023-11-14 22:13 GMT` |
| Asia/Tokyo | `2023-11-15 07:13 JST (+0900)` |

`TZ="Asia/Kolkata" 2026-10-18 09:00` inside the `-d` text means "09:00 **in Kolkata**": printed in UTC it is `03:30`. `TZ=Asia/Kolkata date -d '2026-10-18 09:00 UTC'` goes the other way: `14:30 IST`. New York's offset is `-0500` in January and `-0400` in July: **daylight saving**. If `tzdata` is missing the script says so and skips the part.

---

## Part 6: durations

| Function / call | Result |
|-----------------|--------|
| `hms 3725` | `01:02:05` |
| `human 183845` | `2d 3h 4m 5s` (division and `%` by 86400, 3600, 60) |
| `human 59` | `59s` (zero parts are skipped) |
| `days_between 2026-10-18 2026-12-25` | `68` (epoch difference in UTC, divided by 86400) |
| reversed arguments | `-68` |
| `days_between 2026-01-01 2027-01-01` | `365` |
| `age_in_years 2000-12-25 2026-10-18` | `25` (birthday not reached yet) |
| `age_in_years 2000-10-18 2026-10-18` | `26` (birthday is today) |

`age_in_years` splits the dates with `IFS=- read` and uses `10#` so months like `08` do not trigger the octal error.

---

## Part 7: validating

- `valid_date` just asks `date -d`: `2026-02-30`, `2026-13-01`, and `not-a-date` are rejected, `2028-02-29` is accepted
- but `valid_date tomorrow` would also succeed. `strict_date` is stricter: it checks the **shape** with a regex and then does the **round trip**: parse, print as `%F`, compare with the input. `26-2-3` and `tomorrow` fail the shape test; `2026-02-30` fails the round trip
- the **octal trap**: `date +%m` for August gives `08`; `$(( m + 1 ))` fails with `value too great for base`; `10#$m` and `%-m` both work. The script trims the file name and line number from the error message so the output is stable

---

## Part 8: comparing and file times

- ISO dates compare and sort correctly as **plain text**
- `touch -d '2026-10-01 12:00 UTC' old.txt` sets file times; `stat -c %Y` shows the epoch (`1790856000`), `date -r` shows it readable
- `find -newermt '2026-10-10'` finds only `new.txt`
- `ls --time-style=long-iso` gives sortable dates
- the age of `old.txt` at 2026-10-18 is `16` days

---

## Part 9: logs

`app.log` has four ISO-stamped lines (a job from 10:20:30 to 11:00:00).

- `awk '$1 " " $2 >= "2026-10-18 10:30:00"'` keeps the two lines from 10:30 on
- `awk '$2 >= "10:21:00" && $2 < "10:50:00"'` is a time window
- gawk only: seconds arithmetic in awk gives `job ran 2370 seconds`, and `mktime` + `strftime` find the weekday (`Sunday`)
- `date -d` on the first and last lines: `39m 30s`, formatted by the `human` function from Part 6

---

## Part 10: file names and waiting

- the backup name pattern `backup-YYYYMMDD-HHMMSS.tar.gz` has no spaces or colons; the script checks the stamp matches `^[0-9]{8}-[0-9]{6}$`
- `seconds_until HH:MM [NOW]` takes an optional "now" so the demo is reproducible: from `08:30:00` to `09:00` is `1800` seconds; from `09:00:01` it wraps to **tomorrow** and gives `86399`

---

## 🧪 Experiments

1. Print the weekday of your own birthday this year and next year.
2. Write `is_leap YEAR` using only `date -d "$YEAR-02-29"`.
3. Show how many days remain until the end of this year.
4. Print the current time in five zones of your choice.
5. Make `human` output `1 day` and `2 days` (singular and plural).
6. Find all files in a folder modified in the last 24 hours, sorted by time.
7. Use `printf '%(%F)T' -1` in a loop of 2000 iterations and compare the time with `$(date +%F)`.
8. 🐍 Write `days_between` and `next_weekday` in Python with `datetime` and compare the length.

---

## ✅ New words in this file

`date` `-d` `-u` `-I` `-R` `-r` `--iso-8601` · `%Y %m %d %H %M %S %F %T %R %A %a %B %j %u %V %Z %z %s %N %e %I %p` · `%-d` `%-m` · `@epoch` · `TZ=` · `printf '%(...)T'` · `EPOCHSECONDS` `EPOCHREALTIME` `SECONDS` · `touch -d` · `stat -c %Y` · `find -newermt` · `ls --time-style` · `mktime` `strftime` · `10#` · `LC_ALL=C`
