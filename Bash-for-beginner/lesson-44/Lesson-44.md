# Lesson 44 — Terminal UIs

**Level 10 · Engineering · Time: ~80 minutes**

---

## 🎯 What you will learn

- **ANSI escape codes** and `tput`: colours, bold, cursor movement
- Printing colour **only when it is safe** (`-t`, `NO_COLOR`, `TERM=dumb`)
- **Width-aware layout** with `printf`, boxes, truncation, UTF-8 pitfalls
- **Progress bars** and **spinners** that redraw one line
- **Reading keys**: `read -n1 -s -t`, decoding arrow keys
- **`confirm`** prompts, **arrow-key menus**, and the built-in **`select`**
- **Restoring the terminal** (cursor, echo, alternate screen) with `trap`
- When to use `fzf`, `whiptail`, or a real TUI library

> A good command-line tool talks to **people** on a terminal and to **programs** in a pipe. The whole skill is knowing which one is reading, and never leaving the terminal in a mess.

---

## 1. ANSI escape sequences

A terminal treats the byte `ESC` (`\e`, octal `033`) followed by `[` as a command. `printf` writes it; the terminal does not display it.

```bash
printf '\e[31mred\e[0m\n'              # \e[31m = red foreground,  \e[0m = reset everything
printf '\e[1;32mbold green\e[0m\n'     # codes combine with ;
```

| Code | Effect | Code | Effect |
|------|--------|------|--------|
| `0` | reset all | `1` `2` `3` `4` `7` | bold, dim, italic, underline, reverse |
| `30`-`37` | foreground black, red, green, yellow, blue, magenta, cyan, white | `40`-`47` | the same as background |
| `90`-`97` | bright foregrounds | `38;5;N` | 256-colour foreground (`N` 0-255) |
| `38;2;R;G;B` | true colour | `48;5;N` `48;2;R;G;B` | backgrounds |

Cursor and screen: `\e[nA` up n lines, `\e[nB` down, `\e[nC` right, `\e[nD` left, `\e[r;cH` move to row/column, `\e[K` clear to end of line, `\e[2K` clear the whole line, `\e[2J` clear the screen, `\e[?25l` hide the cursor, `\e[?25h` show it, and `\r` (carriage return) goes to column 0.

Define them once: `RED=$'\e[31m'; RESET=$'\e[0m'`. `$'...'` is the ANSI-C quote (Lesson 25). To **see** the escapes in a file use `cat -v` (shows `^[[31m`); to remove them use `sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'`.

---

## 2. Colour only when it is safe

If a script writes colour codes into a **pipe, a file, or a CI log**, they appear as garbage (`^[[31m`) and break `grep`. Rules (also see `no-color.org`):

```bash
use_color() { [[ -t 1 && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]]; }

colorize() {                        # colorize red TEXT
    local code
    case $1 in red) code=31 ;; green) code=32 ;; yellow) code=33 ;; *) code=0 ;; esac
    if use_color; then printf '\e[%sm%s\e[0m' "$code" "$2"; else printf '%s' "$2"; fi
}
```

| Test | Meaning |
|------|---------|
| `[[ -t 1 ]]` | **stdout** is a terminal (use `-t 2` for messages sent to stderr) |
| `[[ -t 0 ]]` | **stdin** is a terminal: someone can answer a prompt |
| `NO_COLOR` set | the user asked for no colour |
| `TERM=dumb` or unset | the terminal cannot do it |

Offer `--color=auto|always|never` as the standard override. Keep **data** (stdout) free of colour whenever it may be piped; put coloured status messages on **stderr**.

---

## 3. `tput`: portable terminal control

`tput` looks up the right codes for the current `$TERM` (from the `terminfo` database) instead of hard-coding them:

```bash
tput colors              # number of colours the terminal supports (8, 256, ...)
tput cols ; tput lines   # terminal width and height
tput setaf 1             # red foreground      tput setab 4   # blue background
tput bold ; tput sgr0    # bold ; reset all attributes
tput cup 5 10            # move the cursor to row 5, column 10
tput civis ; tput cnorm  # hide ; show the cursor
tput el                  # clear to end of line        tput ed # clear to end of screen
tput smcup ; tput rmcup  # enter / leave the alternate screen (what vim and less do)
tput sc ; tput rc        # save / restore cursor position
```

Use `tput` for anything that depends on the terminal; raw `\e[...` codes are fine for the very common ones. Always provide a **fallback**, since `tput` can fail when there is no terminal: `width=$(tput cols 2>/dev/null) || width=${COLUMNS:-80}`.

> 🐍 **Python bridge:** `shutil.get_terminal_size()` ↔ `tput cols`; the `rich`, `colorama`, `curses`, and `blessed` libraries wrap the same escape codes; `sys.stdout.isatty()` ↔ `[[ -t 1 ]]`.

---

## 4. Layout

```bash
printf '%-12s %8s\n' "Name" "Size"            # left-align 12, right-align 8
printf '%-*s|%*s\n' 10 "left" 8 "right"       # width taken from an argument
printf '%*s\n' 20 '' | tr ' ' '-'              # a horizontal rule of 20 dashes
printf '%*s%s\n' $(( (20 - ${#t}) / 2 )) '' "$t"      # centre text in 20 columns
trunc() { (( ${#2} > $1 )) && printf '%s...' "${2:0:$1-3}" || printf '%s' "$2"; }   # cut + ellipsis
```

Boxes and tables: build the border with `printf '%*s' N '' | tr ' ' '-'` and the sides with `|`. For ready-made tables use `column -t` (Lesson 36).

**Width pitfall:** `${#s}` counts **characters** only in a **UTF-8 locale**; in `LC_ALL=C` it counts **bytes** (`héllo` is 6). Wide characters (CJK, emoji) occupy **two columns**, and combining accents zero. `printf '%-10s'` pads by **bytes** in many shells: for exact alignment of non-ASCII text use Python (`str.ljust` with `wcwidth`) or keep terminal output ASCII.

---

## 5. Progress bars and spinners

Redraw **one line** with `\r` (back to column 0) and `\e[K` (clear the leftover):

```bash
bar() {                              # bar CURRENT TOTAL [WIDTH]  ->  [#####-----]  50%
    local cur=$1 tot=$2 w=${3:-20} filled pct
    pct=$(( cur * 100 / tot )); filled=$(( cur * w / tot ))
    printf '[%s%s] %3d%%' "$(printf '%*s' "$filled" '' | tr ' ' '#')" "$(printf '%*s' $(( w - filled )) '' | tr ' ' '-')" "$pct"
}

for i in $(seq 0 10); do
    printf '\r%s' "$(bar "$i" 10 30)"
    sleep 0.1
done
printf '\n'
```

A **spinner** shows that something is alive while a command runs:

```bash
spin_run() {                                  # spin_run COMMAND... : returns the command's status
    local pid i=0 f=('|' '/' '-' '\')
    "$@" & pid=$!
    if [[ -t 1 ]]; then                       # animate only for a human
        while kill -0 "$pid" 2> /dev/null; do printf '\r%s working...' "${f[i++ % 4]}"; sleep 0.1; done
        printf '\r\e[K'
    fi
    wait "$pid"
}
```

Rules: animate **only when stdout is a terminal**; otherwise print plain periodic lines (`50% done`) so logs stay readable; avoid `sleep 0.01` in the loop (slow) and update at most every 50-100 ms. Tools like `pv` (pipe viewer), `dialog --gauge`, and `whiptail --gauge` give progress for free.

---

## 6. Reading input

| Command | Does |
|---------|------|
| `read -r line` | one line; `-r` keeps backslashes |
| `IFS= read -r line` | keep leading and trailing spaces |
| `read -n1 key` | return after **one character** (no Enter) |
| `read -s pw` | **do not echo** (passwords) |
| `read -t 5 x` | give up after 5 s (status > 128) |
| `read -p "Name: " x` | show a prompt (written to stderr) |
| `read -rsn1 k` | the usual "wait for a key" combination |
| `read -e` | line editing with arrow keys and history |
| `read -a arr` | split into an array |
| `read -u 3 x` | read from file descriptor 3 |

**Arrow keys** arrive as an **escape sequence** of three bytes: `ESC [ A` (up), `ESC [ B` (down), `ESC [ C` (right), `ESC [ D` (left). Read the first byte, and if it is `ESC` read two more with a short timeout:

```bash
read_key() {
    local k rest
    IFS= read -rsn1 k || return 1
    if [[ $k == $'\e' ]]; then
        IFS= read -rsn2 -t 0.05 rest || true
        case $rest in '[A') echo up; return ;; '[B') echo down; return ;; esac
        echo esc; return
    fi
    [[ -z $k ]] && echo enter || echo "$k"          # Enter arrives as the empty string
}
```

A plain **Esc** key sends one byte, so the short `-t 0.05` timeout is how you tell it from an arrow.

---

## 7. `confirm` and menus

```bash
confirm() {                      # confirm "Delete everything?" [y|n]  -> status 0 = yes
    local prompt=$1 default=${2:-n} reply hint
    [[ $default == y ]] && hint='[Y/n]' || hint='[y/N]'
    [[ -t 0 ]] || { [[ $default == y ]]; return; }          # no terminal: use the default, NEVER hang
    printf '%s %s ' "$prompt" "$hint" >&2
    IFS= read -r -n1 reply || reply=""; printf '\n' >&2
    reply=${reply:-$default}
    [[ $reply == [yY] ]]
}
confirm "Remove 3 files?" n && rm -- "${files[@]}"
```

The **default** is capitalised in the hint (`[y/N]` means Enter = no), destructive actions default to **no**, prompts go to **stderr**, and scripts must work **non-interactively** (`--yes` flag, or a default when `-t 0` is false).

### An arrow-key menu

```bash
menu() {                         # menu ITEM... : keys on stdin, prints the chosen item
    local items=("$@") sel=0 key
    local n=${#items[@]}
    while key=$(read_key); do
        case $key in
            up|k)   (( sel = (sel - 1 + n) % n )) ;;
            down|j) (( sel = (sel + 1) % n )) ;;
            enter)  printf '%s\n' "${items[sel]}"; return 0 ;;
            q|esc)  return 1 ;;
        esac
        # on a terminal: redraw the list here, highlighting items[sel] with \e[7m ... \e[0m
    done
}
```

The selection logic is **separate from drawing**, so it can be tested by piping keys into it (see `Code.sh`).

### `select`: a menu in three lines

```bash
PS3="Choose a colour: "
select choice in red green blue quit; do
    case $choice in
        quit) break ;;
        "")   echo "invalid" ;;
        *)    echo "you chose $choice"; break ;;
    esac
done
```

`select` numbers the items, prints the menu and `PS3` to **stderr**, reads a **number**, and sets `$choice` (empty for an invalid number; `$REPLY` holds what was typed). It loops until `break`.

---

## 8. Never leave the terminal broken

A script that hides the cursor, switches off echo, or enters the alternate screen **must** restore them even on Ctrl+C or an error:

```bash
cleanup() {
    tput cnorm 2> /dev/null          # cursor back
    tput rmcup 2> /dev/null          # leave the alternate screen
    stty sane 2> /dev/null           # echo and line mode back
}
trap cleanup EXIT
trap 'exit 130' INT TERM
tput smcup; tput civis; stty -echo
```

If a script dies without this, the user sees an invisible cursor or no echo: fix it with `reset` or `stty sane`. Also handle **terminal resize**: `trap redraw WINCH`.

---

## 9. What to use when

| Need | Tool |
|------|------|
| colour, progress, a confirm, a small menu | plain Bash (this lesson) |
| **fuzzy-select** from a list (files, branches, commands) | **`fzf`**: `git branch | fzf`, `find . -type f | fzf --preview 'head -20 {}'` |
| dialogs, forms, checklists, gauges | `whiptail` / `dialog` (status 0 = OK, the answer arrives on stderr) |
| a full-screen app | Python (`textual`, `rich`, `curses`), Go (Bubble Tea), Rust (ratatui) |
| a pager | `less -R` (keeps colours), `$PAGER` |
| a table | `column -t`, `printf` |

Keep **interactive** features out of code paths used by cron, CI, and pipes: detect with `[[ -t 0 && -t 1 ]]` and fall back to flags, defaults, or plain output.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| colour codes written to a file or pipe | `^[[31m` garbage, `grep` fails | `[[ -t 1 ]]` and `NO_COLOR` |
| prompt in a cron job or CI | hangs forever | `[[ -t 0 ]]` check, default or `--yes` |
| `read` without `-r` | backslashes eaten | `read -r` |
| `read -n1` for Enter | returns the empty string | test `[[ -z $k ]]` |
| arrow key reads as `^[[A` junk | multi-byte sequence | decode `ESC [ A` |
| `echo -e` for escapes | not portable | `printf '%b'` or `$'\e'` |
| hard-coded width 80 | wrong layout | `tput cols`, `COLUMNS`, fallback 80 |
| `${#s}` with accents under `LC_ALL=C` | byte count | UTF-8 locale; know the limits |
| the script hides the cursor and crashes | invisible cursor | `trap cleanup EXIT` |
| `stty -echo` left on | typing is invisible | restore with `stty sane` in the trap |
| animation in a log | thousands of `\r` lines | animate only on a tty |
| spinner with `sleep 0.01` | needless CPU and flicker | 50-100 ms |
| `select` loop that never ends | no `break` | `break` on a valid choice |
| `tput` fails with no terminal | script stops under `set -e` | `2>/dev/null \|\| fallback` |
| menu drawn on stdout | pollutes piped data | draw on stderr or `/dev/tty` |
| `read` from stdin inside a loop fed by a pipe | consumes the data | read from `/dev/tty` for user input |
| password via `read` without `-s` | visible on screen | `read -rs` (and print a newline after) |

---

## ✅ Summary

- ANSI codes: `\e[31m` colours, `\e[0m` reset, `\e[K` clear line, `\r` column 0, `\e[?25l/h` hide/show cursor; `tput setaf/bold/sgr0/cup/cols/civis/smcup` is the portable form
- **Colour only when** `[[ -t 1 ]]`, `NO_COLOR` is unset, and `TERM` is not `dumb`; offer `--color=auto|always|never`
- Layout with `printf '%-*s'`, `%*s`, `tr`; remember bytes vs characters
- Progress: `\r` + text + `\e[K`; spinners only on a tty; return the command's status
- Keys: `read -rsn1`, `-t` timeout, arrow keys = `ESC [ A/B/C/D`; `confirm` defaults to **no** and never hangs without a terminal
- Menus: separate **selection logic** (testable) from drawing; `select` for the simplest case
- **`trap cleanup EXIT`** restores cursor, echo, and the alternate screen
- Use `fzf`, `whiptail`, or a real TUI library when plain Bash is not enough

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
