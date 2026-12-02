# Lesson 27 — File Descriptors & Redirection Mastery

**Level 7 · Shell Internals · Time: ~80 minutes**

---

## 🎯 What you will learn

- What a **file descriptor** is, and the three that every program gets
- Why `> file 2>&1` and `2>&1 > file` are **different**
- Opening your own descriptors with `exec 3>file`
- Saving and restoring stdout, and logging a whole script
- **Here-docs** and **here-strings**
- **Process substitution** `<( )` and `>( )`
- **Named pipes** (`mkfifo`) and `coproc`
- `noclobber`, `/dev/null`, `/dev/stderr`, `/dev/tcp`

> A file descriptor (fd) is just a **number** the system gives to an open file or pipe. Redirection means "make fd N point somewhere else".

---

## 1. The three standard streams

| fd | Name | Default | Redirect with |
|----|------|---------|---------------|
| `0` | stdin | keyboard | `< file` |
| `1` | stdout | screen | `> file` or `>> file` |
| `2` | stderr | screen | `2> file` |

```bash
cmd > out.txt          # stdout to a file (overwrite)
cmd >> out.txt         # stdout appended
cmd 2> err.txt         # only errors to a file
cmd > out.txt 2> err.txt     # separate files
cmd &> all.txt         # both to one file (Bash shortcut)
cmd 2> /dev/null       # throw errors away
cmd < input.txt        # read stdin from a file
```

Errors and normal output are **separate streams** on purpose: you can pipe results onward while errors still reach your screen.

> 🐍 **Python bridge:** `sys.stdout.write()` is fd 1, `sys.stderr.write()` is fd 2, `sys.stdin` is fd 0. `print(..., file=sys.stderr)` ↔ `echo ... >&2`.

---

## 2. `>&` means "copy that descriptor"

`2>&1` reads: **make fd 2 point to wherever fd 1 points right now**.

Redirections are processed **left to right**:

```bash
cmd > file 2>&1      # ✅ stdout → file, then stderr → (same place as stdout) = file
cmd 2>&1 > file      # ❌ stderr → (old stdout = screen), THEN stdout → file
```

In the second line the errors still go to the screen (or into a pipe if there is one). That is why the order is a classic interview question.

Shortcuts: `&> file` = `> file 2>&1`, and `cmd1 |& cmd2` = `cmd1 2>&1 | cmd2`.

Print a message **to** stderr: `echo "error: bad input" >&2`. That is the correct way for error messages in scripts.

---

## 3. Your own descriptors with `exec`

Numbers `3` to `9` are free for you. `exec` with only redirections changes the **current shell** instead of running a program.

```bash
exec 3> log.txt          # open fd 3 for writing
echo "start"  >&3
echo "working" >&3
exec 3>&-                # close fd 3

exec 4< names.txt        # open fd 4 for reading
read -r -u 4 first       # reads ONE line; the position is remembered
read -r -u 4 second      # next line
exec 4<&-                # close

exec 5<> data.bin        # read AND write on the same file
```

| Syntax | Meaning |
|--------|---------|
| `exec N> file` | open N for writing (truncate) |
| `exec N>> file` | open N for appending |
| `exec N< file` | open N for reading |
| `exec N<> file` | open N for both |
| `exec N>&-` / `exec N<&-` | close N |
| `>&N` / `<&N` | use descriptor N for this command |
| `exec {fd}> file` | Bash picks a free number and stores it in `$fd` |

Why bother? Opening a file once and writing many times is **faster** than `>> file` on every line, and a `while read` loop can use fd 3 while stdin stays free for the keyboard:

```bash
while read -r line <&3; do
    read -r -p "Delete $line? " answer     # reads from the keyboard
done 3< list.txt
```

---

## 4. Save, redirect, restore

```bash
exec 5>&1                # fd 5 = a copy of the real stdout
exec > captured.txt      # now everything printed goes to the file
echo "inside the file"
exec >&5 5>&-            # restore stdout, close the copy
echo "back on the screen"
```

Easier and safer for a **block**: use a subshell or a group.

```bash
( exec > run.log 2>&1; step_one; step_two )     # everything inside is logged
{ step_one; step_two; } 2>&1 | tee run.log       # logged AND visible
```

Log a whole script from its first line:

```bash
exec > >(tee -a "$HOME/script.log") 2>&1
```

That one uses process substitution (section 6). It is handy, but the `tee` runs **asynchronously**, so output can arrive slightly after the script ends. For critical logs prefer the group-with-pipe form above.

---

## 5. Here-documents and here-strings

A **here-doc** feeds several lines to a command's stdin:

```bash
cat << EOF
Hello $USER, today is $(date +%A).
EOF
```

| Form | Meaning |
|------|---------|
| `<< EOF` | variables and `$( )` **are expanded** |
| `<< 'EOF'` | quoted marker: **everything literal** (best for generating scripts) |
| `<<- EOF` | strips leading **TAB** characters (not spaces), so you can indent |
| `cat > file << EOF` | write a file from a script |
| `cmd << EOF \| other` | a here-doc can feed a pipeline |

```bash
write_config() {
	cat > app.conf <<-EOF
		name=$APP
		port=${PORT:-8080}
	EOF
}
```

(The indentation above must be real tab characters.)

A **here-string** `<<<` feeds one string:

```bash
read -r a b <<< "hello world"      # a=hello b=world
wc -w <<< "one two three"          # 3
grep -c ERROR <<< "$log_text"
```

> Here-strings avoid the **pipe-into-read trap**: `echo "x y" | read a b` loses `a` and `b` because the pipe runs `read` in a subshell (Lesson 28). `read a b <<< "x y"` keeps them.

> 🐍 **Python bridge:** a here-doc is a triple-quoted string, `<< EOF` ↔ an f-string `f"""..."""`, `<< 'EOF'` ↔ a plain `"""..."""`. `<<<` ↔ passing `input="text"` to `subprocess.run`.

---

## 6. Process substitution: a command that looks like a file

`<(command)` runs `command` and gives you a **file name** (really `/dev/fd/63`) that you can read:

```bash
diff <(sort a.txt) <(sort b.txt)          # compare sorted versions, no temp files
comm -23 <(sort a) <(sort b)              # lines only in a
paste <(cut -f1 x) <(cut -f2 y)           # glue columns from two commands
```

It also fixes the loop-variable problem:

```bash
total=0
printf '%s\n' 1 2 3 | while read -r n; do (( total += n )); done
echo "$total"       # 0   ← the loop ran in a subshell

total=0
while read -r n; do (( total += n )); done < <(printf '%s\n' 1 2 3)
echo "$total"       # 6   ✅ the loop runs in YOUR shell
```

`>(command)` is the reverse: a file name that **feeds** `command`:

```bash
logs | tee >(grep ERROR > errors.txt) >(grep WARN > warnings.txt) > all.txt
```

This is **not** POSIX `sh`; it works in Bash, Zsh and Ksh.

---

## 7. Named pipes (FIFOs)

A pipe with a **name in the file system**, so unrelated programs can talk:

```bash
mkfifo jobs.pipe
{ echo job-1; echo job-2; } > jobs.pipe &     # writer: waits until someone reads
while read -r job; do echo "got $job"; done < jobs.pipe
rm jobs.pipe
```

Rules to remember:

- Opening a FIFO **blocks** until the other end is opened, so one side runs in the background.
- Data is not stored on disk; it passes through memory.
- Always `rm` the FIFO afterwards (use `trap`, Lesson 30).

Good for: a simple job queue, a log-reader, connecting two long-running scripts.

---

## 8. `coproc`: a helper you can talk to

```bash
coproc SHOUT { while IFS= read -r line; do printf '%s\n' "${line^^}"; done; }
echo "hello" >&"${SHOUT[1]}"                  # write to its stdin
read -r -u "${SHOUT[0]}" reply                # read from its stdout
echo "$reply"                                  # HELLO
exec {SHOUT[1]}>&-                             # close input → helper exits
```

`${NAME[0]}` is the fd you **read** from, `${NAME[1]}` the fd you **write** to, `$NAME_PID` its process ID. The helper here is a small Bash loop, so nothing is buffered. If you use an external program instead (`awk`, `sed`, `tr`), remember that many programs buffer their input and output when they are not on a terminal, and you would wait forever. Fixes: `stdbuf -oL`, `fflush()` in awk, or `mawk -W interactive` (the default `awk` on Ubuntu/Debian is `mawk`, which also buffers its *input*).

Use `coproc` when you need a **long-lived** helper (a calculator, a database client). For one-shot work a pipe is simpler.

---

## 9. Safety switches and special files

| Tool | What it does |
|------|--------------|
| `set -o noclobber` | `>` refuses to overwrite an existing file; `>\|` forces it |
| `/dev/null` | black hole: writes vanish, reads give end-of-file |
| `/dev/stderr` `/dev/stdout` `/dev/stdin` | the standard fds as file names |
| `/dev/fd/N` | descriptor N as a file name (what `<( )` uses) |
| `/dev/tcp/HOST/PORT` | Bash opens a network connection: `exec 3<>/dev/tcp/example.com/80` |
| `/proc/$$/fd/` | (Linux) every descriptor the current shell has open |
| `lsof -p $$` | the same information with more detail |

A tiny port check using only Bash:

```bash
if (exec 3<> "/dev/tcp/$host/$port") 2> /dev/null; then
    echo "$host:$port is open"
else
    echo "$host:$port is closed"
fi
```

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `cmd 2>&1 > file` | errors do **not** go to the file | `cmd > file 2>&1` |
| `cmd > file < file` | file is truncated **before** it is read | write to a temp file, then `mv` |
| `echo "$x" \| read v` | `v` is lost (subshell) | `read v <<< "$x"` or `< <(cmd)` |
| `<< EOF` containing `$` you meant literally | gets expanded | `<< 'EOF'` |
| `<<-` with spaces for indent | not stripped | use real tabs |
| marker `EOF` indented or followed by spaces | here-doc never ends | `EOF` alone at line start (or tabs with `<<-`) |
| opening a FIFO with no partner | script hangs | run the writer in the background |
| forgetting `exec 3>&-` | descriptor leaks to children | close it |
| `exec > file` in a script with no restore | everything after is hidden | save with `exec 5>&1` first |
| `coproc` output buffered | `read` waits forever | use a Bash `while read` helper, `stdbuf -oL`, `awk` `fflush()` (+ `mawk -W interactive`), or `read -t` |

---

## ✅ Summary

- fd `0` stdin, `1` stdout, `2` stderr; redirections are read **left to right**
- `cmd > file 2>&1` (or `&>`) puts both streams in a file; error messages go out with `>&2`
- `exec N> file` opens your own descriptor, `exec N>&-` closes it, `read -u N` reads from it
- Save stdout with `exec 5>&1`, restore with `exec >&5 5>&-`
- Here-docs (`<<`, `<<'EOF'`, `<<-`) and here-strings (`<<<`) feed text to commands
- `<( )` and `>( )` give commands a file name; `< <(cmd)` fixes the pipe-subshell problem
- `mkfifo` makes a named pipe; `coproc` runs a helper you can talk to
- `noclobber`, `/dev/null`, `/dev/tcp`, and `/proc/$$/fd` are useful extras

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
