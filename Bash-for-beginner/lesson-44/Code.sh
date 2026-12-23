#!/usr/bin/env bash
# ==========================================================
# Lesson 44 - Code.sh
# Topic : terminal user interfaces in Bash: ANSI colours and
#         tput, colour that respects tty/NO_COLOR, width-aware
#         layout, progress bars and spinners, reading keys,
#         confirm prompts, arrow-key menus, select, cleanup of
#         terminal state
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson44-demo.
#         All "keyboard input" is fed from pipes, so the demo
#         is deterministic and needs no terminal.
# Needs : Bash 4.3+. tput (ncurses) optional. fzf, whiptail
#         are only mentioned.
# ==========================================================

DEMO="$HOME/bash-practice/lesson44-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

export LC_ALL=C
check() { printf '   %-50s -> %s\n' "$1" "$2"; }
yesno() { if "$@" > /dev/null 2>&1; then echo yes; else echo no; fi; }
vis() { cat -v | tr -d '\n'; }                        # make escape characters visible: ^[[31m
have() { command -v "$1" > /dev/null 2>&1; }

# --- PART 1: ANSI escape codes -----------------------------
echo "== Part 1: ANSI escape sequences =="
ESC=$'\e'
RED="${ESC}[31m"; GREEN="${ESC}[32m"; BOLD="${ESC}[1m"; RESET="${ESC}[0m"
check 'red text, as bytes' "$(printf '%s' "${RED}error${RESET}" | vis)"
check 'bold + green' "$(printf '%s' "${BOLD}${GREEN}ok${RESET}" | vis)"
check '256-colour foreground (colour 208)' "$(printf '%s' "${ESC}[38;5;208mx${RESET}" | vis)"
check 'true colour (RGB 255,128,0)' "$(printf '%s' "${ESC}[38;2;255;128;0mx${RESET}" | vis)"
check 'background, underline, reverse' "$(printf '%s' "${ESC}[44mA${ESC}[4mB${ESC}[7mC${RESET}" | vis)"
check 'cursor up 1 / clear line / carriage return' "$(printf '%s' "${ESC}[1A${ESC}[2K"$'\r' | vis)"
strip_ansi() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
check 'strip_ansi removes all of it' "$(printf '%s' "${BOLD}${RED}plain${RESET} text" | strip_ansi)"
check 'printf %b also understands \e' "$(printf '%b' '\e[32mgreen\e[0m' | vis)"
echo ""

# --- PART 2: colour only when it is safe -------------------
echo "== Part 2: colour only for a human on a terminal =="
use_color() { [[ -t 1 && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]]; }
colorize() {                    # colorize red|green|yellow TEXT
    local code
    case $1 in red) code=31 ;; green) code=32 ;; yellow) code=33 ;; *) code=0 ;; esac
    if use_color; then printf '\e[%sm%s\e[0m' "$code" "$2"; else printf '%s' "$2"; fi
}
check 'stdout is a pipe here, so no colour' "$(colorize red alert | vis)"
check 'use_color is false in a pipe' "$(yesno use_color)"
check 'NO_COLOR convention (no-color.org)' "$(NO_COLOR=1 bash -c '[[ -z ${NO_COLOR:-} ]] && echo colour || echo plain')"
check '[ -t 0 ] and [ -t 1 ] test for a terminal' "$(yesno [ -t 1 ])"
force_color() { printf '\e[%sm%s\e[0m' "$1" "$2"; }
check 'forcing colour into a log file is the bug' "$(force_color 31 x | vis)"
echo "   rule: colour for humans on a tty; plain text for pipes, files, CI logs and NO_COLOR=1"
echo ""

# --- PART 3: tput ------------------------------------------
echo "== Part 3: tput (terminal-independent codes) =="
if have tput; then
    export TERM=${TERM:-xterm}
    [[ $TERM == dumb || $TERM == unknown ]] && TERM=xterm
    check 'tput colors (xterm-256color)' "$(TERM=xterm-256color tput colors)"
    check 'tput setaf 1 (red) produces' "$(TERM=xterm tput setaf 1 | vis)"
    check 'tput bold / sgr0 (reset)' "$(TERM=xterm tput bold | vis) / $(TERM=xterm tput sgr0 | vis)"
    check 'tput cup 5 10 (move cursor to row 5, col 10)' "$(TERM=xterm tput cup 5 10 | vis)"
    check 'tput civis / cnorm (hide / show cursor)' "$(TERM=xterm tput civis | vis) / $(TERM=xterm tput cnorm | vis)"
    check 'tput el (clear to end of line)' "$(TERM=xterm tput el | vis)"
else
    echo "   (tput not found: install ncurses-bin; raw escapes from Part 1 still work)"
fi
term_width() {                  # width with fallbacks: tput -> COLUMNS -> 80
    local w
    w=$(tput cols 2> /dev/null) || w=${COLUMNS:-80}
    [[ $w =~ ^[0-9]+$ ]] || w=80
    echo "$w"
}
check 'term_width is a positive number' "$([[ $(term_width) -gt 0 ]] && echo yes)"
check 'COLUMNS can override when tput cannot ask' "$(COLUMNS=100 bash -c 'echo ${COLUMNS}')"
echo ""

# --- PART 4: layout ----------------------------------------
echo "== Part 4: width-aware layout =="
hr() { printf '%*s\n' "$1" '' | tr ' ' '-'; }
center() {                      # center WIDTH TEXT
    local w=$1 t=$2
    printf '%*s%s\n' $(( (w - ${#t}) / 2 )) '' "$t"
}
box() {                         # box TEXT : a bordered line
    local t=$1 w=$(( ${#1} + 2 ))
    printf '+%s+\n| %s |\n+%s+\n' "$(printf '%*s' "$w" '' | tr ' ' '-')" "$t" "$(printf '%*s' "$w" '' | tr ' ' '-')"
}
trunc() {                       # trunc WIDTH TEXT : cut and add an ellipsis
    local w=$1 t=$2
    if (( ${#t} > w )); then printf '%s...' "${t:0:w-3}"; else printf '%s' "$t"; fi
}
hr 20
center 20 "TITLE"
box "Hello TUI"
check 'trunc 12 "a very long file name.txt"' "$(trunc 12 'a very long file name.txt')"
printf '   %-10s|%8s|%s\n' "left" "right" "x"
printf '   %-*s|%*s|\n' 10 "dyn-left" 8 "dyn-r"
printf '   %s\n' "$(printf '%-12s%8s' 'Name' 'Size')"
printf '   %s\n' "$(printf '%-12s%8d' 'notes.txt' 1024)"
echo "   note: \${#s} counts characters only in a UTF-8 locale; with LC_ALL=C it counts bytes"
check 'bytes vs characters for "héllo" in a C locale' "$(printf 'héllo' | wc -c | tr -d ' ') bytes"
if locale -a 2> /dev/null | grep -qiE '^C\.utf-?8$|^en_US\.utf-?8$'; then
    check '... and in a UTF-8 locale ${#s}' "$(LC_ALL=C.UTF-8 bash -c 's="héllo"; echo ${#s}' 2> /dev/null) characters"
fi
echo ""

# --- PART 5: progress bars and spinners --------------------
echo "== Part 5: progress =="
bar() {                         # bar CURRENT TOTAL WIDTH -> [#####-----] 50%
    local cur=$1 tot=$2 w=${3:-20} filled pct
    pct=$(( cur * 100 / tot ))
    filled=$(( cur * w / tot ))
    printf '[%s%s] %3d%%' "$(printf '%*s' "$filled" '' | tr ' ' '#')" "$(printf '%*s' $(( w - filled )) '' | tr ' ' '-')" "$pct"
}
check 'bar 0 10' "$(bar 0 10 10)"
check 'bar 5 10' "$(bar 5 10 10)"
check 'bar 10 10' "$(bar 10 10 10)"
check 'bar 1 3 (rounding down)' "$(bar 1 3 12)"
frames=""
for i in 0 1 2 3 4; do frames+="$(bar "$i" 4 8)|"; done
check 'five frames of a redraw loop (what \r would overwrite)' "${frames%|}"
spinner_frame() { local f=('|' '/' '-' '\'); printf '%s' "${f[$1 % 4]}"; }
check 'spinner: 9 frames' "$(for i in 0 1 2 3 4 5 6 7 8; do spinner_frame "$i"; done)"
spin_run() {                    # spin_run COMMAND... : spinner while it runs (animation only on a tty)
    local pid i=0
    "$@" & pid=$!
    if [[ -t 1 ]]; then
        while kill -0 "$pid" 2> /dev/null; do printf '\r%s working...' "$(spinner_frame "$i")"; i=$(( i + 1 )); sleep 0.1; done
        printf '\r\e[K'
    fi
    wait "$pid"
}
spin_run sleep 0.3
check 'spin_run returns the command status' "$(spin_run bash -c 'exit 3'; echo "$?")"
echo "   one-line redraw = \\r (go to column 0) + new text + \\e[K (clear the rest of the line)"
echo ""

# --- PART 6: reading keys ----------------------------------
echo "== Part 6: reading input (fed from pipes) =="
read -r -n1 key <<< "y"
check 'read -n1 returns after ONE character' "$key"
read -r -p "" -t 0.2 answer <<< "typed text"
check 'read -r with a here-string' "$answer"
check 'read -t TIMEOUT: no input -> status > 128' "$(read -r -t 0.2 _ < <(sleep 1); echo "status $?")"
check 'read -s hides typing (used for passwords)' "$(read -r -s secret <<< "hunter2"; echo "got ${#secret} chars, nothing was echoed")"
check 'IFS= read -r keeps leading spaces' "$(IFS= read -r line <<< "  padded"; echo "[$line]")"
read_key() {                    # read_key : prints up | down | enter | q | the character
    local k rest
    IFS= read -rsn1 k || return 1
    if [[ $k == $'\e' ]]; then
        IFS= read -rsn2 -t 0.05 rest || true
        case $rest in
            '[A') echo up; return ;;
            '[B') echo down; return ;;
            '[C') echo right; return ;;
            '[D') echo left; return ;;
        esac
        echo esc; return
    fi
    case $k in
        '') echo enter ;;
        *)  echo "$k" ;;
    esac
}
check 'read_key sees an up arrow (ESC [ A)' "$(printf '\e[A' | read_key)"
check 'read_key sees a down arrow' "$(printf '\e[B' | read_key)"
check 'read_key sees Enter' "$(printf '\n' | read_key)"
check 'read_key sees the letter q' "$(printf 'q' | read_key)"
echo ""

# --- PART 7: confirm prompts -------------------------------
echo "== Part 7: confirm =="
confirm() {                     # confirm "Question?" [default y|n] : status 0 = yes
    local prompt=$1 default=${2:-n} reply hint
    [[ $default == y ]] && hint='[Y/n]' || hint='[y/N]'
    if [[ ! -t 0 && -z ${CONFIRM_FROM_STDIN:-} ]]; then      # no terminal: use the default, never hang
        [[ $default == y ]]; return
    fi
    printf '%s %s ' "$prompt" "$hint" >&2
    IFS= read -r -n1 reply || reply=""
    printf '\n' >&2
    reply=${reply:-$default}
    [[ $reply == [yY] ]]
}
ans() { local r; r=$(printf '%s' "$1" | CONFIRM_FROM_STDIN=1 confirm "Delete?" "$2" 2> /dev/null && echo yes || echo no); echo "$r"; }
check 'answer y' "$(ans y n)"
check 'answer n' "$(ans n y)"
check 'just Enter with default n' "$(ans '' n)"
check 'just Enter with default y' "$(ans '' y)"
check 'uppercase Y' "$(ans Y n)"
check 'no terminal (stdin closed): default applies' "$(confirm 'Go?' y < /dev/null 2> /dev/null && echo yes || echo no)"
echo ""

# --- PART 8: an arrow-key menu -----------------------------
echo "== Part 8: a menu driven by keys =="
menu() {                        # menu ITEM... : reads keys from stdin, prints the chosen item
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
check 'Enter at once picks the first item' "$(printf '\n' | menu red green blue)"
check 'down, down, Enter -> third item' "$(printf '\e[B\e[B\n' | menu red green blue)"
check 'down x4 wraps around -> second item' "$(printf '\e[B\e[B\e[B\e[B\n' | menu red green blue)"
check 'up from the first wraps to the last' "$(printf '\e[A\n' | menu red green blue)"
check 'vi keys j/k also work' "$(printf 'jjk\n' | menu red green blue)"
check 'q cancels (status 1)' "$(printf 'q' | menu red green blue; echo "status $?" | tr '\n' ' ')"
echo ""

# --- PART 9: select ----------------------------------------
echo "== Part 9: the built-in select menu =="
pick() {
    local PS3="Choose: " choice
    select choice in "red" "green" "blue" "quit"; do
        case $choice in
            quit) echo "bye"; break ;;
            "")   echo "invalid, try again" ;;
            *)    echo "you chose $choice"; break ;;
        esac
    done
}
check 'select: type 2' "$(printf '2\n' | pick 2> /dev/null)"
check 'select: invalid number, then 3' "$(printf '9\n3\n' | pick 2> /dev/null | tr '\n' ';')"
check 'select: choose quit' "$(printf '4\n' | pick 2> /dev/null)"
check 'select prints its menu to stderr' "$(printf '1\n' | pick 2>&1 > /dev/null | head -1)"
echo ""

# --- PART 10: restoring the terminal -----------------------
echo "== Part 10: always restore terminal state =="
cat > tui_skeleton.sh << 'EOF'
#!/usr/bin/env bash
# skeleton of a full-screen script
cleanup() {
    tput cnorm 2> /dev/null            # show the cursor again
    tput rmcup 2> /dev/null            # leave the alternate screen
    stty sane 2> /dev/null             # restore echo and line mode
}
trap cleanup EXIT
trap 'exit 130' INT TERM
tput smcup 2> /dev/null                # alternate screen (like vim or less)
tput civis 2> /dev/null                # hide the cursor
stty -echo 2> /dev/null                # do not echo typed keys
# ... draw and read keys here ...
EOF
check 'skeleton passes bash -n' "$(yesno bash -n tui_skeleton.sh)"
check 'it restores cursor, screen and echo on EXIT' "$(grep -cE 'cnorm|rmcup|stty sane' tui_skeleton.sh) restore commands"
check 'fzf (fuzzy finder) installed?' "$(have fzf && echo yes || echo 'no (optional)')"
check 'whiptail / dialog installed?' "$(have whiptail && echo whiptail || { have dialog && echo dialog || echo 'no (optional)'; })"
echo "   fzf:       find . -type f | fzf --preview 'head -20 {}'"
echo "   whiptail:  whiptail --yesno 'Continue?' 8 40   (status 0 = yes)"
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
