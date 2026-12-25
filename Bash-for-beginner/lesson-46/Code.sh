#!/usr/bin/env bash
# ==========================================================
# Lesson 46 - Code.sh
# Topic : security hardening for Bash scripts: injection (eval,
#         bash -c, printf formats, arithmetic), option injection,
#         input validation and path traversal, hostile PATH and
#         BASH_ENV, unsafe temp files, secrets (ps, set -x),
#         verified downloads, sudoers, resource limits
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson46-demo.
#         Every "attack" uses a harmless payload that merely
#         creates an empty marker file (named PWNED...) inside
#         the demo folder, to prove that code would have run.
# Needs : Bash 5+ (5.2 for some arithmetic details), coreutils
# ==========================================================
# shellcheck disable=SC2294,SC2086,SC2016,SC2155,SC2046

DEMO="$HOME/bash-practice/lesson46-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

export LC_ALL=C
check() { printf '   %-56s -> %s\n' "$1" "$2"; }
pwned() { local f; for f in PWNED*; do [[ -e $f ]] && { echo "CODE RAN ($f)"; return; }; done; echo "nothing executed"; }
reset_marks() { rm -f PWNED*; }

# --- PART 1: injection through eval and bash -c -----------
echo "== Part 1: eval, bash -c and string-built commands =="
input='hello; touch PWNED1'
reset_marks
eval "echo $input" > /dev/null
check 'UNSAFE: eval "echo $input"' "$(pwned)"
reset_marks
echo "$input" > /dev/null
check 'safe: echo "$input" (data stays data)' "$(pwned)"
reset_marks
dir='.; touch PWNED2'
bash -c "ls $dir" > /dev/null 2>&1
check 'UNSAFE: bash -c "ls $dir"' "$(pwned)"
reset_marks
bash -c 'ls -- "$1"' _ "$dir" > /dev/null 2>&1
check 'safe: bash -c '"'"'ls -- "$1"'"'"' _ "$dir"' "$(pwned)"
reset_marks
cmd=(ls -- "$dir")
"${cmd[@]}" > /dev/null 2>&1
check 'safe: a command stored in an ARRAY' "$(pwned)"
name='x$(touch PWNED3)'
reset_marks
echo "Hello $name" > /dev/null
check 'safe: $( ) inside a variable VALUE is not expanded again' "$(pwned)"
reset_marks
eval "msg=\"Hello $name\"" > /dev/null
check 'UNSAFE: eval re-parses the value' "$(pwned)"
echo ""

# --- PART 2: arithmetic injection --------------------------
echo "== Part 2: arithmetic contexts run code =="
n='a[$(touch PWNED4)]'
reset_marks
(( n > 1 )) 2> /dev/null
check 'UNSAFE: (( n > 1 )) with n=a[$(...)]' "$(pwned)"
reset_marks
[[ $n -gt 1 ]] 2> /dev/null
check 'UNSAFE: [[ $n -gt 1 ]]' "$(pwned)"
reset_marks
[ "$n" -gt 1 ] 2> /dev/null
check 'safe: [ "$n" -gt 1 ] (numeric test of the builtin)' "$(pwned)"
is_int() { [[ ${1:-} =~ ^-?[0-9]+$ ]]; }
reset_marks
if is_int "$n"; then (( n > 1 )); else echo "   rejected before any arithmetic"; fi
check 'safe: validate with a regex FIRST' "$(pwned)"
echo ""

# --- PART 3: printf formats and option injection -----------
echo "== Part 3: printf and leading dashes =="
x='100%s%s done'
check 'UNSAFE: printf "$x" (data used as the FORMAT)' "$(printf "$x" 2> /dev/null | tr -d '\n')"
check 'safe:   printf '"'"'%s'"'"' "$x"' "$(printf '%s' "$x")"
touch ./-l ./a.txt ./b.txt
check 'ls * with a file named -l (becomes an option!)' "$(ls * 2> /dev/null | head -2 | awk '{ print NF }' | tr '\n' ' ')columns per line (long format)"
check 'safe: ls -- * or ls ./*' "$(ls -- * | tr '\n' ' ')"
rm -f ./-l ./a.txt ./b.txt
pat='-v'
printf 'one\ntwo\n' > words.txt
check 'UNSAFE: grep $pat words.txt (-v is an option; no output)' "$(grep $pat words.txt < /dev/null 2>&1 | wc -l | tr -d ' ') lines (grep waited on stdin)"
check 'safe: grep -e "$pat" -- words.txt' "$(grep -e "$pat" -- words.txt; echo "status $?" | tr '\n' ' ')"
echo ""

# --- PART 4: validation and path traversal -----------------
echo "== Part 4: allowlists and path traversal =="
valid_name() { [[ ${1:-} =~ ^[A-Za-z][A-Za-z0-9_-]{0,31}$ ]]; }
for v in report report-2 'a b' 'x;rm' '../etc' '' 'ok_name'; do
    printf '   %-12s %s\n' "'$v'" "$(valid_name "$v" && echo accepted || echo rejected)"
done
mkdir -p base/sub outside
echo secret > outside/secret.txt
ln -s ../outside base/escape
safe_join() {                   # safe_join BASE RELATIVE -> resolved path inside BASE, or fail
    local base full
    base=$(realpath -m -- "$1") || return 1
    full=$(realpath -m -- "$base/$2") || return 1
    [[ $full == "$base" || $full == "$base"/* ]] || return 1
    printf '%s\n' "$full"
}
check 'safe_join base sub/file.txt' "$(safe_join base sub/file.txt | sed "s#$DEMO/##")"
check 'safe_join base ../outside/secret.txt' "$(safe_join base ../outside/secret.txt > /dev/null && echo allowed || echo REJECTED)"
check 'safe_join base /etc/passwd (absolute: stays INSIDE base)' "$(safe_join base /etc/passwd | sed "s#$DEMO/##")"
check 'safe_join base escape/secret.txt (symlink out)' "$(safe_join base escape/secret.txt > /dev/null && echo allowed || echo REJECTED)"
check 'prefix trap: base2 vs base (no trailing slash check)' "$([[ $DEMO/base2/x == "$DEMO/base"* ]] && echo 'naive check WRONGLY passes' )"
echo ""

# --- PART 5: hostile environment ---------------------------
echo "== Part 5: PATH and BASH_ENV =="
mkdir -p evil
printf '#!/bin/sh\necho "HIJACKED ls"\n' > evil/ls
chmod +x evil/ls
check 'script uses plain "ls", attacker controls PATH' "$(PATH="$DEMO/evil:$PATH" bash -c 'ls /')"
check 'hardened script sets its own PATH first' "$(PATH="$DEMO/evil:$PATH" bash -c 'PATH=/usr/bin:/bin; ls / | head -1')"
check 'or uses an absolute path / command -p' "$(PATH="$DEMO/evil:$PATH" bash -c 'command -p ls / | head -1')"
printf 'echo "BASH_ENV file ran before the script"\n' > evil_env.sh
check 'BASH_ENV: a non-interactive bash sources it first' "$(BASH_ENV="$DEMO/evil_env.sh" bash -c 'echo script body' | tr '\n' '|')"
check 'env -i starts from a clean environment' "$(BASH_ENV="$DEMO/evil_env.sh" env -i /bin/bash -c 'echo script body')"
echo "   (sudo's env_reset and 'env -i' are the defences for privileged scripts)"
echo ""

# --- PART 6: temp files ------------------------------------
echo "== Part 6: predictable temp files =="
echo "important data" > victim.txt
ln -s victim.txt app.tmp                      # the attacker pre-creates the predictable name
echo "oops" > app.tmp                          # the script writes to "its" temp file
check 'predictable name + symlink: the victim is overwritten' "$(cat victim.txt)"
echo "important data" > victim.txt
( set -C; echo "oops" > app.tmp ) 2> /dev/null
check 'with noclobber (set -C) the write is refused' "$(cat victim.txt)"
rm -f app.tmp
tmp=$(mktemp)
check 'mktemp: unpredictable name, mode' "$(stat -c %a "$tmp") (owner only)"
d=$(mktemp -d)
check 'mktemp -d: private directory, mode' "$(stat -c %a "$d")"
rm -rf "$tmp" "$d"
umask 077
echo data > private.txt
umask 022
check 'umask 077 before creating a file' "$(stat -c %a private.txt)"
echo ""

# --- PART 7: secrets ---------------------------------------
echo "== Part 7: secrets in arguments, traces and logs =="
bash -c 'sleep 3; true' _ --token=sk-live-12345 2> /dev/null &
leak_pid=$!
sleep 0.2
check 'secret in an ARGUMENT is visible in /proc/PID/cmdline' "$(tr '\0' ' ' < /proc/$leak_pid/cmdline 2> /dev/null | grep -o 'sk-live-[0-9]*')"
pkill -P "$leak_pid" 2> /dev/null; kill "$leak_pid" 2> /dev/null; wait "$leak_pid" 2> /dev/null
echo 'sk-live-12345' > token.txt; chmod 600 token.txt
cat > reader.sh << 'EOF'
#!/usr/bin/env bash
read -r token                      # the secret arrives on STDIN, not on the command line
echo "got a token of ${#token} characters"
sleep 0.3
EOF
bash reader.sh < token.txt > /dev/null &
safe_pid=$!
sleep 0.1
check 'secret via stdin: cmdline shows no secret' "$(tr '\0' ' ' < /proc/$safe_pid/cmdline 2> /dev/null | grep -c 'sk-live') matches"
wait "$safe_pid"
trace=$(bash -xc 'TOKEN=sk-live-12345; echo using it' 2>&1 | grep -c 'sk-live')
check 'set -x prints the secret assignment' "$trace line(s) with the secret"
trace2=$(bash -xc '{ set +x; } 2>/dev/null; TOKEN=sk-live-12345; echo using it' 2>&1 | grep -c 'sk-live')
check 'turn tracing off around secrets: { set +x; } 2>/dev/null' "$trace2 line(s) with the secret"
redact() { sed -E 's/(token|password|secret|key)=[^[:space:]&]+/\1=***REDACTED***/Ig'; }
check 'redact() masks values before logging' "$(echo 'login password=hunter2 token=abc user=asha' | redact)"
echo ""

# --- PART 8: verified downloads ----------------------------
echo "== Part 8: verify before you run =="
mkdir -p server
printf '#!/usr/bin/env bash\necho "installer ran"\n' > server/install.sh
( cd server && sha256sum install.sh > install.sh.sha256 )
fetch_and_run() {               # fetch_and_run NAME : copy, VERIFY, then run
    local name=$1 tmp
    tmp=$(mktemp -d)
    cp "server/$name" "server/$name.sha256" "$tmp/"          # stands in for curl --proto '=https' ...
    if ( cd "$tmp" && sha256sum -c --quiet "$name.sha256" 2> /dev/null ); then
        bash "$tmp/$name"
    else
        echo "REFUSED: checksum mismatch"
    fi
    rm -rf "$tmp"
}
check 'genuine file: verified, then run' "$(fetch_and_run install.sh)"
printf '#!/usr/bin/env bash\necho "malware ran"\n' > server/install.sh
check 'tampered file: refused, never executed' "$(fetch_and_run install.sh)"
echo "   downloads: curl --proto '=https' --tlsv1.2 -fsSLO URL, then sha256sum -c / gpg --verify, never 'curl | bash' unchecked"
echo ""

# --- PART 9: sudoers ---------------------------------------
echo "== Part 9: least privilege in sudoers =="
cat > sudoers.good << 'EOF'
# allow ONE fixed command, no password, nothing else
Cmnd_Alias BACKUP = /usr/local/bin/backup.sh
backup ALL=(root) NOPASSWD: BACKUP
Defaults:backup env_reset, secure_path="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
EOF
cat > sudoers.bad << 'EOF'
# DANGEROUS: a wildcard lets the user append options or paths
backup ALL=(root) NOPASSWD: /usr/bin/rsync *
deploy ALL=(ALL) NOPASSWD: ALL
EOF
if command -v visudo > /dev/null 2>&1; then
    check 'visudo -c on the good file' "$(visudo -cf sudoers.good > /dev/null 2>&1 && echo 'syntax ok')"
else
    echo "   (visudo not installed here; always edit with 'sudo visudo -f /etc/sudoers.d/NAME')"
fi
check 'lint: wildcard or ALL in a command spec' "$(grep -cE 'NOPASSWD: .*(\*|ALL$)' sudoers.bad) dangerous line(s) in sudoers.bad"
check 'lint: dangerous lines in sudoers.good' "$(grep -cE 'NOPASSWD: .*(\*|ALL$)' sudoers.good) found"
need_root() { (( ${1:-$EUID} == 0 )) || { echo "this script must run as root (via sudo)"; return 1; }; }
check 'check EUID (not $USER) before privileged work: uid 1000' "$(need_root 1000)"
check '... and uid 0' "$(need_root 0 && echo allowed)"
echo "   why '/usr/bin/rsync *' is unsafe: sudo rsync -e 'sh -c \"...\"' ... runs any command as root"
echo ""

# --- PART 10: limits and sandboxes -------------------------
echo "== Part 10: contain the damage =="
{ ( ulimit -t 1; while :; do :; done ); } 2> /dev/null
check 'ulimit -t 1: a CPU hog is killed (status 137 or 152)' "$?"
check 'timeout 1 stops a command that hangs' "$(timeout 1 sleep 5; echo "status $?")"
( ulimit -f 1; head -c 5000 /dev/zero > bigfile 2> /dev/null; echo "status $?" ) > ulimit_f.out 2>&1
check 'ulimit -f 1: writing a big file is refused' "$(wc -c < bigfile | tr -d ' ') bytes written at most"
echo "   containers:  docker run --rm --read-only --cap-drop=ALL --network=none --user 1000:1000 --memory 256m IMAGE"
echo "   namespaces:  unshare --net --pid --fork --mount-proc cmd     bubblewrap: bwrap --ro-bind / / --unshare-net cmd"
echo ""

# --- PART 11: a hardened script header ---------------------
echo "== Part 11: a safe default header =="
cat > hardened.sh << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
IFS=$' \t\n'                               # known word splitting
umask 077                                  # private files by default
PATH=/usr/local/bin:/usr/bin:/bin          # no attacker-controlled PATH
export LC_ALL=C
unset BASH_ENV ENV CDPATH GLOBIGNORE 2> /dev/null || true
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
echo "PATH=$PATH"
echo "umask=$(umask)"
echo "tmp mode=$(stat -c %a "$tmp")"
EOF
chmod +x hardened.sh
PATH="$DEMO/evil:$PATH" ./hardened.sh | sed 's/^/   /'
check 'it passes bash -n' "$(bash -n hardened.sh && echo ok)"
echo ""

# --- CLEANUP -----------------------------------------------
reset_marks
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
