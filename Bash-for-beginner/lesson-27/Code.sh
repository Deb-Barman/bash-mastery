#!/usr/bin/env bash
# ==========================================================
# Lesson 27 - Code.sh
# Topic : file descriptors and redirection: 2>&1 order,
#         custom descriptors with exec, save/restore stdout,
#         here-docs, here-strings, process substitution,
#         named pipes (mkfifo), coproc, noclobber
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson27-demo
#         and cleans up after itself.
# Needs : Bash 4+ (Linux, WSL, macOS)
# ==========================================================
# shellcheck disable=SC1083   # {array[1]}>&- is valid Bash, ShellCheck just does not know it

DEMO="$HOME/bash-practice/lesson27-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

# A function that writes to BOTH output streams
noisy() {
    echo "to-stdout"
    echo "to-stderr" >&2
}

# --- PART 1: the three standard streams --------------------
echo "== Part 1: stdout (1) and stderr (2) =="
noisy > out.txt 2> err.txt
echo "out.txt: $(cat out.txt)   err.txt: $(cat err.txt)"
noisy &> both.txt
echo "both.txt (&>): $(tr '\n' ' ' < both.txt)"
noisy 2> /dev/null
echo "   ^ only stdout reached the screen (stderr went to /dev/null)"
echo ""

# --- PART 2: the ORDER of redirections matters -------------
echo "== Part 2: order matters =="
noisy > good.txt 2>&1          # stdout to file, THEN stderr to where stdout is
echo "'> file 2>&1'  file holds: $(tr '\n' ' ' < good.txt)"
noisy 2>&1 > bad.txt | sed 's/^/   stderr went down the pipe: /'
echo "'2>&1 > file'  file holds: $(tr '\n' ' ' < bad.txt)"
echo "   (2>&1 copied stdout's OLD target, the pipe; the file came after)"
noisy |& sed 's/^/   |\& sends both to the pipe: /'
echo ""

# --- PART 3: your own file descriptors ---------------------
echo "== Part 3: exec 3> opens a descriptor =="
exec 3> log.txt                 # open fd 3 for writing, keep it open
echo "first line"  >&3
echo "second line" >&3
for i in 1 2 3; do
    echo "loop item $i" >&3
done
exec 3>&-                       # close fd 3
echo "log.txt has $(wc -l < log.txt) lines:"
sed 's/^/   | /' log.txt

printf 'alpha\nbeta\ngamma\n' > names.txt
exec 4< names.txt               # open fd 4 for reading
read -r -u 4 first              # read ONE line from fd 4
read -r -u 4 second             # the next line (position is remembered)
exec 4<&-
echo "read through fd 4: first=$first second=$second"
echo ""

# --- PART 4: save and restore stdout -----------------------
echo "== Part 4: redirect everything, then restore =="
exec 5>&1                       # fd 5 = a copy of the real stdout
exec > captured.txt             # from now on stdout goes to the file
echo "this line goes to the file"
echo "and so does this one"
exec >&5 5>&-                   # restore stdout, close the copy
echo "back on screen; captured.txt contains:"
sed 's/^/   | /' captured.txt

# same idea for a whole block, using a subshell
( exec > sub.log 2>&1; echo "out"; echo "err" >&2 )
echo "subshell captured: $(tr '\n' ' ' < sub.log)"

# log AND show: tee
{ echo "visible and logged"; echo "problem!" >&2; } 2>&1 | tee run.log | sed 's/^/   tee shows: /'
echo "run.log has $(wc -l < run.log) lines"
echo ""

# --- PART 5: here-documents --------------------------------
echo "== Part 5: here-docs and here-strings =="
user="Asha"
cat << EOF
   expanded : hello $user, 2+3 is $((2 + 3)), user has $(echo "$user" | wc -c) bytes
EOF
cat << 'EOF'
   literal  : hello $user, $(date) stays as typed
EOF
cat <<-EOF
	   dash form: leading TABS are stripped
	   so heredocs can be indented inside functions
EOF

write_config() {
    cat > settings.conf << EOF
name=$user
home=$HOME
EOF
}
write_config
echo "   settings.conf has $(wc -l < settings.conf) lines"

# here-string: feed a string to stdin
read -r word1 word2 <<< "hello world"
echo "   here-string: word1=$word1 word2=$word2"
count=$(wc -w <<< "one two three four")
echo "   word count via <<<: $count"
echo ""

# --- PART 6: process substitution --------------------------
echo "== Part 6: <( ) and >( ) =="
printf '%s\n' pear apple fig > a.txt
printf '%s\n' apple fig kiwi > b.txt
echo "-- diff of two SORTED streams, no temp files --"
diff <(sort a.txt) <(sort b.txt) | sed 's/^/   /'
echo "-- comm: only in a / only in b --"
comm -23 <(sort a.txt) <(sort b.txt) | sed 's/^/   only in a: /'
comm -13 <(sort a.txt) <(sort b.txt) | sed 's/^/   only in b: /'

echo "-- the pipe-into-while trap (variable lost) --"
total=0
printf '%s\n' 1 2 3 | while read -r n; do (( total += n )); done
echo "   pipe version: total=$total (the loop ran in a subshell)"
total=0
while read -r n; do (( total += n )); done < <(printf '%s\n' 1 2 3)
echo "   < <(...) version: total=$total"

echo "-- >( ) splits one stream in two --"
printf '%s\n' ok ERROR ok ERROR ok | tee >(grep -c ERROR > errors.count) > /dev/null
sleep 0.3
echo "   errors counted by >(): $(cat errors.count)"
echo ""

# --- PART 7: named pipes (FIFO) ----------------------------
echo "== Part 7: mkfifo, a pipe with a name =="
mkfifo jobs.pipe
{
    for i in 1 2 3; do echo "job-$i"; done
} > jobs.pipe &                 # writer waits until a reader opens the pipe
writer=$!
while read -r job; do
    echo "   worker got: $job"
done < jobs.pipe
wait "$writer"
rm jobs.pipe
echo ""

# --- PART 8: coproc ----------------------------------------
echo "== Part 8: coproc, a helper process you talk to =="
coproc SHOUT { while IFS= read -r line; do printf '%s\n' "${line^^}"; done; }
echo "hello coproc" >&"${SHOUT[1]}"
read -r -t 2 -u "${SHOUT[0]}" reply
echo "   sent 'hello coproc', received '$reply'"
echo "second line"  >&"${SHOUT[1]}"
read -r -t 2 -u "${SHOUT[0]}" reply
echo "   sent 'second line', received '$reply'"
exec {SHOUT[1]}>&-              # close our write end so the helper sees end-of-input and exits
wait                            # reap it
echo "   after closing: SHOUT_PID is '${SHOUT_PID:-gone}' (Bash unsets it)"
echo ""

# --- PART 9: safety switches and special files -------------
echo "== Part 9: noclobber, /dev/stderr, /dev/tcp, /proc =="
echo "original" > keep.txt
set -o noclobber
if ( echo "oops" > keep.txt ) 2> /dev/null; then
    echo "   overwrote (unexpected)"
else
    echo "   noclobber blocked '>' on an existing file"
fi
echo "forced" >| keep.txt
echo "   '>|' forces it: $(cat keep.txt)"
set +o noclobber

{ echo "to the error stream" > /dev/stderr; } 2> /dev/null
echo "   (/dev/stderr is just fd 2 as a file name; that line was hidden above)"

if (exec 3<> /dev/tcp/127.0.0.1/9) 2> /dev/null; then
    echo "   port 9 is open (unusual)"
else
    echo "   /dev/tcp/127.0.0.1/9: connection refused, handled with if"
fi

if [ -d "/proc/$$/fd" ]; then
    exec 7> /dev/null
    echo "   this script has descriptor 7 open: $( [ -e /proc/$$/fd/7 ] && echo yes || echo no )"
    exec 7>&-
else
    echo "   (no /proc here, for example macOS)"
fi
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
