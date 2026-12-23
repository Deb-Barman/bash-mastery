# Lesson 44 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **1 second**. Safe: it works in `~/bash-practice/lesson44-demo`, deleted at the end. It needs **no terminal**: all "keystrokes" are fed from pipes and here-strings, so every result is deterministic. (It is also fine to run it in a real terminal; the checks that test "is stdout a terminal?" print `no` because they run inside `$( )` command substitutions.) `tput` is optional; `fzf` and `whiptail` are only detected, not used.

Helpers: `check` prints `what -> result`, and **`vis`** (`cat -v | tr -d '\n'`) makes invisible escape characters visible: the escape byte shows as `^[` and carriage return as `^M`.

---

## Part 1: ANSI sequences

| Line | What you see |
|------|--------------|
| red text | `^[[31merror^[[0m`: ESC `[31m`, the text, ESC `[0m` |
| bold + green | `^[[1m^[[32mok^[[0m` |
| 256 colours | `^[[38;5;208mx` |
| true colour | `^[[38;2;255;128;0mx` |
| background, underline, reverse | `^[[44m ... ^[[4m ... ^[[7m` |
| cursor up, clear line, carriage return | `^[[1A^[[2K^M` |
| `strip_ansi` | `plain text`: a `sed` regex removes every sequence |
| `printf '%b' '\e[32m...'` | the same escapes via `%b` |

`ESC=$'\e'` uses the ANSI-C quote so the variables hold the real escape byte.

---

## Part 2: colour only when safe

`use_color` is true only if stdout is a terminal, `NO_COLOR` is unset, and `TERM` is not `dumb`. Because the checks run in a pipe, `colorize red alert` prints plain `alert`, `use_color` says `no`, and `NO_COLOR=1` makes a child shell choose `plain`. `force_color` shows the **bug** the rule prevents: the escape codes would land in a log file.

---

## Part 3: `tput`

With `TERM=xterm`, `tput` produces the escapes for you: `setaf 1` gives `^[[31m`, `bold` `^[[1m`, `sgr0` the reset, `cup 5 10` gives `^[[6;11H` (rows and columns are **0-based** in `tput` but **1-based** in the escape), `el` gives `^[[K`; `tput colors` with `xterm-256color` gives `256`. The exact bytes for `civis`/`cnorm` depend on the terminfo entry of your machine; what matters is that `tput` writes the right ones for **your** terminal.

`term_width` shows the fallback chain `tput cols` → `$COLUMNS` → `80`, and `COLUMNS=100` is passed through.

---

## Part 4: layout

`hr 20` is a rule of 20 dashes; `center 20 TITLE` pads with `(width - length) / 2` spaces; `box` draws a border around the text; `trunc 12 'a very long file name.txt'` returns `a very lo...` (9 characters plus an ellipsis). `printf '%-10s|%8s|'` and `printf '%-*s|%*s|' 10 ... 8 ...` align columns with a fixed or **computed** width, and the two-column mini table (`Name`, `Size`) shows the usual pattern. The last two lines make the **byte vs character** point: `héllo` is **6 bytes** in the `C` locale and **5 characters** in a UTF-8 locale.

---

## Part 5: progress

`bar CURRENT TOTAL WIDTH` computes `filled = cur * width / total` and `pct = cur * 100 / total` with integer maths and builds the two halves with `printf '%*s' N '' | tr ' ' '#'`:

| Call | Result |
|------|--------|
| `bar 0 10 10` | `[----------]   0%` |
| `bar 5 10 10` | `[#####-----]  50%` |
| `bar 10 10 10` | `[##########] 100%` |
| `bar 1 3 12` | `[####--------]  33%` (rounded **down**) |

The "five frames" line joins the frames with `|`: on a terminal each frame would **overwrite** the previous one using `\r`. `spinner_frame N` picks `| / - \` by `N % 4` (nine frames: `|/-\|/-\|`). `spin_run COMMAND...` starts the command in the background, animates **only if stdout is a terminal**, then `wait`s, so it **returns the command's own status** (`3` here).

---

## Part 6: reading keys

| Test | Result |
|------|--------|
| `read -n1 key <<< "y"` | `y`: one character |
| `read -r` from a here-string | the whole line |
| `read -t 0.2` with no data | status **142** (greater than 128 = timed out) |
| `read -s secret` | 7 characters read, nothing echoed |
| `IFS= read -r line` | keeps the leading spaces |
| `read_key` with `ESC [ A` | `up` |
| `read_key` with `ESC [ B` | `down` |
| `read_key` with a newline | `enter` (Enter arrives as the **empty** string) |
| `read_key` with `q` | `q` |

`read_key` reads one byte; if it is `ESC` it reads two more with a **50 ms timeout**, which is how a lone Esc key is told from an arrow key.

---

## Part 7: `confirm`

The function prints the prompt to stderr, reads **one character**, and uses the **default** (shown capitalised in the hint) for plain Enter. If stdin is not a terminal it returns the default **without waiting**, so a cron job cannot hang. For testing, the environment variable `CONFIRM_FROM_STDIN=1` allows reading from a pipe.

| Input | Default | Result |
|-------|---------|--------|
| `y` | n | `yes` |
| `n` | y | `no` |
| Enter | n | `no` |
| Enter | y | `yes` |
| `Y` | n | `yes` |
| stdin closed (`< /dev/null`) | y | `yes` (the default applies) |

---

## Part 8: a menu driven by keys

`menu red green blue` reads keys through `read_key`, keeps `sel`, wraps around with `(sel + 1) % n` and `(sel - 1 + n) % n`, and prints the item on Enter:

| Keys typed | Chosen item |
|------------|-------------|
| Enter | `red` |
| down, down, Enter | `blue` |
| down ×4, Enter | `green` (wrapped around) |
| up, Enter | `blue` (wrapped to the end) |
| `j`, `j`, `k`, Enter | `green` (vi-style keys) |
| `q` | cancelled, status 1 |

Because **selection logic and drawing are separate**, the whole menu is tested without a terminal: a real version redraws the list after each key, highlighting the selected line with `\e[7m ... \e[0m`.

---

## Part 9: `select`

Feeding `2` gives `you chose green`; feeding `9` then `3` gives `invalid, try again` and then `you chose blue` (an invalid number sets `$choice` to the empty string, and `select` asks again); `4` runs the `quit` branch (`bye`). `select` prints its numbered menu (`1) red` ...) and the `PS3` prompt to **stderr**, which the last check captures.

---

## Part 10: restoring the terminal

The script writes `tui_skeleton.sh`: a `cleanup` function (`tput cnorm`, `tput rmcup`, `stty sane`), `trap cleanup EXIT`, `trap 'exit 130' INT TERM`, then `tput smcup`, `tput civis`, `stty -echo`. The checks confirm it passes `bash -n` and contains the three restore commands. It also reports whether `fzf`, `whiptail`, or `dialog` are installed (they are optional) and prints one-line examples of using them.

---

## 🧪 Experiments

1. Run `Code.sh` in a real terminal and in a pipe (`bash Code.sh | cat`) and compare Part 2.
2. Write `draw_menu` that prints the items with the selected one in reverse video (`\e[7m`), and call it after each key.
3. Add `--color=auto|always|never` to a small script of yours.
4. Make `bar` print `\r` so a loop redraws it on a real terminal; try it with `seq 0 20`.
5. Add the left/right arrows to `read_key` and use them to switch tabs.
6. Write a `countdown 10` that updates one line every second and restores the cursor on Ctrl+C.
7. Use `select` to choose a file from `*.txt` and `cat` it.
8. 🐍 Write the progress bar with `rich.progress` or `tqdm` and compare the code size.

---

## ✅ New words in this file

`\e[31m` `\e[0m` `\e[K` `\e[2K` `\e[?25l` `\r` · `$'\e'` · `printf '%b'` · `cat -v` · `[[ -t 0 ]]` `[[ -t 1 ]]` · `NO_COLOR` · `tput colors cols lines setaf setab bold sgr0 cup civis cnorm el smcup rmcup` · `printf '%-*s'` `%*s` · `read -n1 -s -t -p -e -a -u -rsn1` · `select` `PS3` `REPLY` · `stty sane -echo` · `trap ... EXIT WINCH` · `fzf` `whiptail` `dialog`
