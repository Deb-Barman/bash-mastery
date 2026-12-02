# Lesson 27 — Resources

## 📋 Cheat Sheet

**Streams:** `0` stdin · `1` stdout · `2` stderr

| Syntax | Meaning |
|--------|---------|
| `cmd > f` / `>> f` | stdout to file (overwrite / append) |
| `cmd 2> f` | stderr to file |
| `cmd > f 2>&1` · `cmd &> f` | both to one file |
| `cmd 2>&1 > f` | ❌ **not** the same: stderr stays on the old stdout |
| `cmd1 \|& cmd2` | pipe both streams |
| `cmd 2> /dev/null` | discard errors |
| `echo msg >&2` | print to stderr |
| `cmd < f` | stdin from file |
| `cmd <<< "text"` | stdin from a string (here-string) |

**Your own descriptors**

| Syntax | Meaning |
|--------|---------|
| `exec 3> f` `exec 3>> f` `exec 3< f` `exec 3<> f` | open |
| `>&3` · `<&3` · `read -u 3 v` | use |
| `exec 3>&-` · `exec 3<&-` | close |
| `exec {fd}> f` | let Bash choose the number (`$fd`) |
| `exec 5>&1; exec > f; ...; exec >&5 5>&-` | save, redirect, restore stdout |

**Here-docs**

```bash
cat << EOF            # expands $vars and $(cmds)
cat << 'EOF'          # literal
cat <<- EOF           # strips leading TABS
cat > file << 'EOF'   # create a file
```

**Process substitution & pipes**

```bash
diff <(sort a) <(sort b)            # read
cmd | tee >(grep X > x.txt) > all   # write
while read -r l; do ...; done < <(cmd)   # loop without a subshell
mkfifo q; writer > q & reader < q; rm q  # named pipe
coproc NAME { cmd; }                 # ${NAME[0]} read, ${NAME[1]} write, $NAME_PID
```

**Extras:** `set -o noclobber` (`>|` forces) · `/dev/null` · `/dev/stderr` · `/dev/tcp/HOST/PORT` · `ls -l /proc/$$/fd` · `lsof -p $$`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex27 && cd ~/bash-practice/ex27
printf 'apple\nbanana\ncherry\n' > fruits.txt
printf 'ERROR a\nINFO b\nERROR c\nWARN d\n' > app.log
```

**Level A: Easy**
1. Run `ls /nonexistent /tmp`, sending normal output to `out.txt` and errors to `err.txt`.
2. Append the result of `date +%F` to `history.txt` twice.
3. Run `ls /nonexistent` so that no error appears on screen.
4. Print the message `error: something broke` to **stderr**.

**Level B: Medium**
5. Send **both** streams of `ls /nonexistent /tmp` to `all.txt` in the right order.
6. Use a here-doc to create `hello.txt` (3 lines, first line contains `$USER` expanded). Then create `literal.txt` where `$USER` stays as typed.
7. Count the characters of `bash` with `wc -c` and a here-string. Why is the answer 5?
8. Use `exec 3>` to write three lines to `fd.txt`, then close the descriptor.
9. Compare `fruits.txt` with its reversed copy (`tac`) using `diff` and process substitution so that the answer is "no differences".
10. Add the numbers `1` to `5` using `while read` fed by `< <(seq 1 5)`.

**Level C: Challenge**
11. Write `run_logged CMD...`: runs any command, shows its output, saves both streams in `run.log`, and **returns the command's exit status**.
12. Split `app.log` into `errors.txt` (lines with ERROR) and `others.txt` in **one pass** with `tee >( ... )`.
13. Make a FIFO `q`. Write `a`, `b`, `c` into it in the background and print them in capital letters from the reading side. Clean up.
14. Write `port_open HOST PORT` using `/dev/tcp` with a 2-second timeout. Test it on `127.0.0.1 9`.
15. In the middle of a script, capture the output of two `echo` commands into `cap.txt` and then **restore** the screen.
16. (Think!) Why does `sort data.txt > data.txt` empty the file? Give two fixes.
17. (Think!) Why does `echo "a b" | read x y; echo "$x"` print an empty line? Give two fixes.
18. (Think!) Why does `<<-` work with tabs but not with spaces?
19. 🐍 Translate: `subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT)` and `with open("log.txt","w") as f: f.write(...)` into Bash.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
ls /nonexistent /tmp > out.txt 2> err.txt

# 2
date +%F >> history.txt
date +%F >> history.txt

# 3
ls /nonexistent 2> /dev/null

# 4
echo "error: something broke" >&2

# 5
ls /nonexistent /tmp > all.txt 2>&1        # or: &> all.txt

# 6
cat > hello.txt << EOF
Hello $USER
second line
third line
EOF
cat > literal.txt << 'EOF'
Hello $USER
second line
third line
EOF

# 7
wc -c <<< "bash"        # 5: the here-string adds a newline after the text

# 8
exec 3> fd.txt
echo one   >&3
echo two   >&3
echo three >&3
exec 3>&-

# 9
diff <(sort fruits.txt) <(tac fruits.txt | sort) && echo "no differences"

# 10
total=0
while read -r n; do (( total += n )); done < <(seq 1 5)
echo "$total"         # 15

# 11
run_logged() {
    "$@" 2>&1 | tee run.log
    return "${PIPESTATUS[0]}"
}
run_logged ls /nonexistent; echo "status: $?"     # status: 2

# 12
tee >(grep ERROR > errors.txt) < app.log | grep -v ERROR > others.txt
sleep 0.3         # let the background grep finish

# 13
mkfifo q
{ echo a; echo b; echo c; } > q &
tr 'a-z' 'A-Z' < q
wait
rm q

# 14
port_open() { timeout 2 bash -c "exec 3<> /dev/tcp/$1/$2" 2> /dev/null; }
port_open 127.0.0.1 9 || echo "closed"

# 15
exec 5>&1
exec > cap.txt
echo "one"
echo "two"
exec >&5 5>&-
cat cap.txt

# 16
# The shell opens (and empties) data.txt for > BEFORE sort starts reading it.
sort data.txt -o data.txt                 # fix 1: let sort write the file itself
sort data.txt > tmp && mv tmp data.txt    # fix 2: temp file, then mv

# 17
# Each side of a pipe runs in a subshell, so x and y are set there and lost.
read -r x y <<< "a b"                     # fix 1: here-string
read -r x y < <(echo "a b")               # fix 2: process substitution

# 18
# <<- strips only TAB characters from the start of lines. Spaces are not stripped,
# which is also why the closing marker must start with tabs only.

# 19
# subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT)   →   cmd > file 2>&1
# with open("log.txt", "w") as f: f.write(...)              →   exec 3> log.txt; echo ... >&3; exec 3>&-
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| errors still on screen | `2>&1 > f` order | `> f 2>&1` |
| file is empty after `cmd > f < f` | `>` truncates first | temp file, then `mv` |
| here-doc never ends | marker indented or has trailing spaces | marker alone at column 0 |
| `$var` stayed literal in here-doc | quoted marker | use `<< EOF` |
| `$var` expanded when I wanted literal | unquoted marker | use `<< 'EOF'` |
| `<<-` does not strip | spaces instead of tabs | real tabs |
| loop variable is empty after the loop | `\| while read` subshell | `done < <(cmd)` |
| script hangs on `mkfifo` | no reader or writer | background one side |
| output hidden after `exec > file` | never restored | `exec 5>&1` first, `exec >&5` later |
| `bad file descriptor` | using a closed or unopened fd | `exec 3> f` before `>&3` |
| `read` on a coproc waits forever | helper buffers its input/output | Bash `while read` helper, `stdbuf -oL`, `awk` `fflush()` (+ `mawk -W interactive`), `read -t` |

---

## 💡 Habits of pro coders

1. **Errors to stderr:** `echo "..." >&2`, always.
2. **Learn the order:** `> file 2>&1`, never the reverse.
3. **Open a log descriptor once** instead of `>>` on every line in a hot loop.
4. **Use `< <(cmd)`** when a loop must change variables.
5. **Quote here-doc markers** (`<< 'EOF'`) when generating other scripts.
6. **Clean up FIFOs** with a `trap` (Lesson 30).
7. **Use `read -t`** around anything that might block.

## 📚 Extra resources

- **`man bash`**, search `REDIRECTION`, `Process Substitution`, `COPROCESSES`
- **mywiki.wooledge.org/BashGuide/InputAndOutput**
- **mywiki.wooledge.org/RedirectionAndFileDescriptors** (the clearest explanation of `2>&1` order)
- **mywiki.wooledge.org/BashFAQ/024** (why variables vanish after a pipe)
- **`man mkfifo`**, **`man tee`**

## 🧠 Self-check

1. What are fd 0, 1, and 2? Which one do error messages use?
2. Explain why `cmd > f 2>&1` and `cmd 2>&1 > f` differ.
3. How do you open fd 3 for writing, use it, and close it?
4. What is the difference between `<< EOF` and `<< 'EOF'`?
5. Why does `cmd | while read x` lose variables, and what is the fix?
6. When would you choose `mkfifo` and when `coproc`?

## ➡️ Next: Lesson 28 — Subshells, Scope & Environment (`( )` vs `{ }`, `export`, `declare`, `source`)
