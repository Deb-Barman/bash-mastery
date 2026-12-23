# Lesson 44 — Resources

## 📋 Cheat Sheet

**Escapes** (`ESC=$'\e'`)

| Code | Effect | Code | Effect |
|------|--------|------|--------|
| `\e[0m` | reset | `\e[1m` `\e[2m` `\e[4m` `\e[7m` | bold, dim, underline, reverse |
| `\e[31m` | red (30-37 colours, 90-97 bright) | `\e[41m` | red background |
| `\e[38;5;Nm` | 256 colours | `\e[38;2;R;G;Bm` | true colour |
| `\e[nA` `\e[nB` `\e[nC` `\e[nD` | cursor up, down, right, left | `\e[r;cH` | move to row, column |
| `\e[K` `\e[2K` | clear to end of line / whole line | `\e[2J` | clear screen |
| `\e[?25l` `\e[?25h` | hide / show cursor | `\r` | back to column 0 |

**tput:** `colors cols lines setaf N setab N bold sgr0 cup R C civis cnorm el ed smcup rmcup sc rc`

**Safe colour:** `[[ -t 1 && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]]` · stdout `-t 1`, stderr `-t 2`, stdin `-t 0`

**read:** `-r` raw · `-n1` one char · `-s` silent · `-t N` timeout (status > 128) · `-p "prompt"` · `-e` line editing · `-a` array · `IFS= read -r` keep spaces · arrows: `$'\e'` then `[A` up `[B` down `[C` right `[D` left · Enter = empty string

**Layout:** `printf '%-12s %8s\n'` · `%-*s` width from argument · `printf '%*s' N '' | tr ' ' -` rule · `${t:0:w-3}...` truncate · `${#s}` = bytes in `LC_ALL=C`, characters in UTF-8

**Progress:** `printf '\r%s' "$(bar i n)"` · end with `printf '\n'` · clear leftovers with `\e[K` · animate only if `[[ -t 1 ]]`

**Menus:** `select x in a b c; do …; break; done` (prompt `PS3`, menu on stderr) · keys → `read_key` → logic separate from drawing

**Restore:** `trap 'tput cnorm; tput rmcup; stty sane' EXIT` · `reset` / `stty sane` fix a broken terminal

**Other tools:** `fzf` (fuzzy select) · `whiptail`/`dialog` (dialogs) · `column -t` · `less -R` · `pv` · Python `rich`, `textual`, `curses`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex44 && cd ~/bash-practice/ex44
ESC=$'\e'; RED="${ESC}[31m"; GREEN="${ESC}[32m"; BOLD="${ESC}[1m"; RESET="${ESC}[0m"
vis() { cat -v | tr -d '\n'; echo; }
```

**Level A: Easy**
1. Print the word `ok` in green and bold, then reset, and show the raw bytes with `vis`.
2. Write `strip_ansi` (a `sed` filter) and test it on a coloured string.
3. Write `use_color` that is true only when stdout is a terminal, `NO_COLOR` is unset, and `TERM` is not `dumb`.
4. Print a 30-character horizontal rule and the text `REPORT` centred in 30 columns.

**Level B: Medium**
5. Write `colorize COLOR TEXT` that uses `use_color` and prints plain text otherwise. Show that it prints plain text in a pipe.
6. Write `bar CURRENT TOTAL WIDTH` returning `[####------]  40%`.
7. Write `trunc WIDTH TEXT` that shortens long text with `...`.
8. Write `confirm PROMPT [y|n]` that uses the default for Enter, and never waits when stdin is not a terminal. Test it with piped input.
9. Write `read_key` that prints `up`, `down`, `enter`, or the character. Test it with piped bytes.
10. Use `select` to choose between `start`, `stop`, `quit` and feed the input from a pipe.

**Level C: Challenge**
11. Write `menu ITEM...` driven by keys (arrows, `j`/`k`, Enter, `q`) with **wrap-around**, returning the chosen item; test it with piped keys.
12. Write `spin_run COMMAND...` that animates only on a terminal and returns the command's exit status.
13. Write a `cleanup` + `trap` skeleton that hides the cursor and disables echo and restores both on exit and on Ctrl+C.
14. Write `table` that reads `name size` pairs from stdin and prints a header, aligned columns, and a total line.
15. Write `countdown N` that prints `N..1` on one line (using `\r` and `\e[K`) and is plain, one line per second, when stdout is not a terminal.
16. (Think!) Why must a script avoid colour codes when its output goes to a file or pipe?
17. (Think!) Why does `confirm` check `[[ -t 0 ]]`, and what happens in cron without that check?
18. (Think!) How does a program tell an **Esc** key from the **up arrow**?
19. (Think!) Why must `trap cleanup EXIT` restore `stty` and the cursor?
20. 🐍 Write the progress bar and the confirm prompt in Python (`tqdm`/`input`) and compare with the Bash versions.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
printf '%s' "${BOLD}${GREEN}ok${RESET}" | vis

# 2
strip_ansi() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
printf '%s' "${RED}error${RESET} done" | strip_ansi; echo

# 3
use_color() { [[ -t 1 && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]]; }

# 4
printf '%*s\n' 30 '' | tr ' ' '-'
t="REPORT"; printf '%*s%s\n' $(( (30 - ${#t}) / 2 )) '' "$t"

# 5
colorize() {
    local code
    case $1 in red) code=31 ;; green) code=32 ;; yellow) code=33 ;; *) code=0 ;; esac
    if use_color; then printf '\e[%sm%s\e[0m' "$code" "$2"; else printf '%s' "$2"; fi
}
colorize red alert | vis                      # plain "alert" in a pipe

# 6
bar() {
    local cur=$1 tot=$2 w=${3:-20} filled pct
    pct=$(( cur * 100 / tot )); filled=$(( cur * w / tot ))
    printf '[%s%s] %3d%%' "$(printf '%*s' "$filled" '' | tr ' ' '#')" "$(printf '%*s' $(( w - filled )) '' | tr ' ' '-')" "$pct"
}
bar 4 10 10; echo

# 7
trunc() { local w=$1 t=$2; if (( ${#t} > w )); then printf '%s...' "${t:0:w-3}"; else printf '%s' "$t"; fi; }
trunc 10 "a long file name.txt"; echo          # a long ...

# 8
confirm() {
    local prompt=$1 default=${2:-n} reply hint
    [[ $default == y ]] && hint='[Y/n]' || hint='[y/N]'
    if [[ ! -t 0 && -z ${CONFIRM_FROM_STDIN:-} ]]; then [[ $default == y ]]; return; fi
    printf '%s %s ' "$prompt" "$hint" >&2
    IFS= read -r -n1 reply || reply=""; printf '\n' >&2
    reply=${reply:-$default}
    [[ $reply == [yY] ]]
}
printf 'y' | CONFIRM_FROM_STDIN=1 confirm "Go?" n 2> /dev/null && echo yes || echo no      # yes
printf '\n' | CONFIRM_FROM_STDIN=1 confirm "Go?" n 2> /dev/null && echo yes || echo no     # no
confirm "Go?" y < /dev/null 2> /dev/null && echo yes || echo no                            # yes (default)

# 9
read_key() {
    local k rest
    IFS= read -rsn1 k || return 1
    if [[ $k == $'\e' ]]; then
        IFS= read -rsn2 -t 0.05 rest || true
        case $rest in '[A') echo up; return ;; '[B') echo down; return ;; esac
        echo esc; return
    fi
    [[ -z $k ]] && echo enter || echo "$k"
}
printf '\e[A' | read_key; printf '\e[B' | read_key; printf '\n' | read_key; printf 'x' | read_key

# 10
pick() { local PS3="Action: " c; select c in start stop quit; do [[ -n $c ]] && { echo "chosen: $c"; break; }; done; }
printf '2\n' | pick 2> /dev/null

# 11
menu() {
    local items=("$@") sel=0 key
    local n=${#items[@]}
    while key=$(read_key); do
        case $key in
            up|k)   (( sel = (sel - 1 + n) % n )) ;;
            down|j) (( sel = (sel + 1) % n )) ;;
            enter)  printf '%s\n' "${items[sel]}"; return 0 ;;
            q|esc)  return 1 ;;
        esac
    done
    return 1
}
printf '\e[B\e[B\e[B\n' | menu red green blue         # red (wrapped around)
printf '\e[A\n' | menu red green blue                  # blue
printf 'q' | menu red green blue; echo "status $?"     # 1

# 12
spin_run() {
    local pid i=0 f=('|' '/' '-' '\')
    "$@" & pid=$!
    if [[ -t 1 ]]; then
        while kill -0 "$pid" 2> /dev/null; do printf '\r%s working...' "${f[i++ % 4]}"; sleep 0.1; done
        printf '\r\e[K'
    fi
    wait "$pid"
}
spin_run bash -c 'sleep 0.3; exit 4'; echo "status $?"      # 4

# 13
cleanup() { tput cnorm 2> /dev/null; stty sane 2> /dev/null; }
trap cleanup EXIT
trap 'exit 130' INT TERM
tput civis 2> /dev/null; stty -echo 2> /dev/null
# ... your screen loop ...

# 14
table() {
    local name size total=0
    printf '%-12s %8s\n' NAME SIZE
    printf '%s\n' "$(printf '%*s' 21 '' | tr ' ' '-')"
    while read -r name size; do
        printf '%-12s %8d\n' "$name" "$size"; total=$(( total + size ))
    done
    printf '%-12s %8d\n' TOTAL "$total"
}
printf '%s\n' "a.txt 100" "b.txt 2048" | table

# 15
countdown() {
    local i
    for (( i = $1; i >= 1; i-- )); do
        if [[ -t 1 ]]; then printf '\rstarting in %d... \e[K' "$i"; else echo "starting in $i"; fi
        sleep 1
    done
    [[ -t 1 ]] && printf '\r\e[K'
    echo go
}
countdown 2

# 16
# Codes are plain bytes in a file or pipe: they show as ^[[31m, break grep, sort, diff and
# parsers, and fill CI logs with noise. Colour is for a human looking at a terminal.

# 17
# Without it, `read` waits for a keypress that nobody can type: the job hangs forever.
# With the check the default is used (or --yes), so it is safe in cron, CI and pipes.

# 18
# A lone Esc is ONE byte; an arrow key is THREE (ESC [ A). After reading ESC, wait briefly
# (read -t 0.05) for more bytes: none means the Esc key, two more means an arrow key.

# 19
# The script changed the terminal's state (hidden cursor, echo off, alternate screen). If it
# exits or is interrupted without undoing that, the user's shell is left unusable.

# 20
# from tqdm import tqdm
# for _ in tqdm(range(100)): ...
# ok = input("Delete? [y/N] ").strip().lower() == "y"
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `^[[31m` appears in output | escape written to a file/pipe or `echo` without `-e` | `printf`, `[[ -t 1 ]]` |
| script hangs in CI | prompt with no terminal | `[[ -t 0 ]]` check or `--yes` |
| the cursor stays hidden | crash after `civis` | `trap cleanup EXIT`; fix with `tput cnorm` |
| typing invisible after the script | `stty -echo` not restored | `stty sane` in the trap, or run `reset` |
| progress bar leaves residue | shorter text over longer | add `\e[K` |
| `read -n1` returns empty | Enter pressed | handle the empty string |
| arrow keys print `^[[A` | not decoded | read `ESC [ A` |
| table misaligned | non-ASCII characters (bytes vs columns) | ASCII, or measure display width |
| `select` repeats forever | no `break` | `break` after a valid choice |
| `tput: No value for $TERM` | no terminal (cron) | fall back; check `[[ -t 1 ]]` |
| menu text appears in captured output | drawn on stdout | draw on stderr or `/dev/tty` |
| `read` eats piped data | reading user input from stdin inside a pipe loop | `read ... < /dev/tty` |

---

## 💡 Habits of pro coders

1. **Colour for humans only:** `-t`, `NO_COLOR`, `TERM`, and `--color=auto|always|never`.
2. **Data on stdout, messages and UI on stderr.**
3. **Every prompt has a default and a non-interactive path** (`--yes`, `-t 0`).
4. **Separate logic from drawing** so menus can be tested with piped keys.
5. **`trap cleanup EXIT`** whenever you change the terminal state.
6. **Use `tput`** or documented escapes, with width fallbacks.
7. **Animate only on a tty**; plain progress lines in logs.
8. **Reach for `fzf`/`whiptail`** (or Python) when the UI gets complex.

## 📚 Extra resources

- **`man terminfo`**, **`man tput`**, **`man console_codes`** (every escape sequence)
- **no-color.org** and **bixense.com/clicolors** (colour conventions)
- **github.com/junegunn/fzf** (fuzzy finder, with a great README)
- **invisible-island.net/xterm/ctlseqs/ctlseqs.html** (control sequences reference)
- **github.com/charmbracelet/gum** (shell-friendly prompts and spinners)
- **rich.readthedocs.io**, **textual.textualize.io**

## 🧠 Self-check

1. What are `\e[31m`, `\e[0m`, `\e[K`, and `\r`?
2. When is it right to print colour codes, and which tests decide it?
3. How do you read one key without Enter, and how do you recognise an arrow key?
4. Why should every prompt have a default and a non-interactive fallback?
5. What must a script restore when it changes cursor, echo, or screen mode?
6. What does `select` do, and where does it print its menu?

## ➡️ Next: Lesson 45 — Testing & CI (`bats`, mocking, `shellcheck`, `shfmt`, GitHub Actions, `pre-commit`)
