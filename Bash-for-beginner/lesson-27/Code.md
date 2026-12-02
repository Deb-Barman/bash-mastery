# Lesson 27 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Safe: everything happens in `~/bash-practice/lesson27-demo`, deleted at the end. Works on Linux, WSL and macOS (the `/proc` part is skipped where `/proc` does not exist). It needs Bash 4+ for `&>`, `|&` and `coproc`.

A helper function writes to **both** streams, so you can see where each one goes:

```bash
noisy() {
    echo "to-stdout"
    echo "to-stderr" >&2
}
```

---

## Part 1: stdout and stderr

| Command | What happens |
|---------|--------------|
| `noisy > out.txt 2> err.txt` | each stream into its own file |
| `noisy &> both.txt` | both streams in one file |
| `noisy 2> /dev/null` | only `to-stdout` appears on screen |

---

## Part 2: the order matters

This is the most useful part of the lesson.

| Command | File holds | Where stderr went |
|---------|-----------|-------------------|
| `noisy > good.txt 2>&1` | `to-stdout to-stderr` | into the file |
| `noisy 2>&1 > bad.txt \| sed ...` | `to-stdout` only | **down the pipe** (it copied stdout's old target) |
| `noisy \|& sed ...` | n/a | both streams go down the pipe |

Read `2>&1 > bad.txt` slowly: first fd 2 is pointed at "whatever fd 1 is now" (the pipe), and only then is fd 1 sent to the file. The `sed` prefix makes the stray error line visible. In `sed` the replacement `\&` is needed to print a literal `&` (a bare `&` means "the matched text").

---

## Part 3: your own descriptors

```bash
exec 3> log.txt
echo "first line" >&3
...
exec 3>&-
```

`exec 3> log.txt` opens the file **once**; each `>&3` writes to it, even inside a `for` loop. The log ends with 5 lines. `exec 3>&-` closes it.

Reading works the same way: `exec 4< names.txt`, then `read -r -u 4 first` and `read -r -u 4 second` return `alpha` and `beta`. The file **position is remembered** between reads, which is what makes this different from `head -1 names.txt` run twice.

---

## Part 4: save and restore stdout

```bash
exec 5>&1             # copy of the screen
exec > captured.txt   # redirect for the rest of the script
echo "..."            # goes to the file
exec >&5 5>&-         # put the screen back and close the copy
```

Then two simpler tools: `( exec > sub.log 2>&1; ... )` captures a block inside a subshell and restores automatically when it ends, and `{ ...; } 2>&1 | tee run.log` writes to the file **and** shows the lines (each prefixed by `tee shows:`).

---

## Part 5: here-docs and here-strings

| Form | In the script | Output |
|------|---------------|--------|
| `<< EOF` | uses `$user`, `$((2 + 3))`, `$(...)` | `hello Asha, 2+3 is 5, user has 5 bytes` (the count includes the newline that `echo` adds) |
| `<< 'EOF'` | same text, quoted marker | `$user` and `$(date)` appear **exactly as typed** |
| `<<- EOF` | two lines starting with a TAB | tabs are removed, the lines print without them |
| `cat > settings.conf << EOF` | inside `write_config()` | writes `name=Asha` and `home=...` |
| `read -r a b <<< "hello world"` | here-string | `word1=hello word2=world` |
| `wc -w <<< "one two three four"` | here-string | `4` |

The `<<-` lines in `Code.sh` begin with real **tab** characters. If your editor turns tabs into spaces, `<<-` will not strip them and the here-doc will not end.

---

## Part 6: process substitution

- `diff <(sort a.txt) <(sort b.txt)` compares two **sorted** versions without temp files. It reports `pear` vs `kiwi` at the end.
- `comm -23` and `comm -13` list lines found only in `a` or only in `b` (`comm` needs sorted input, which `<(sort ...)` provides).
- The loop-variable test:

| Version | Result |
|---------|--------|
| `printf ... \| while read` | `total=0` (loop in a subshell, its changes are lost) |
| `while read ... done < <(printf ...)` | `total=6` (loop in your shell) |

- `tee >(grep -c ERROR > errors.count)` sends one copy of the stream to a counting command in the background. The script waits `0.3` seconds for it to finish, then prints `2`.

---

## Part 7: named pipe

```bash
mkfifo jobs.pipe
{ for i in 1 2 3; do echo "job-$i"; done; } > jobs.pipe &
writer=$!
while read -r job; do ...; done < jobs.pipe
wait "$writer"
rm jobs.pipe
```

The writer is started in the **background** (`&`) because opening a FIFO for writing blocks until a reader appears. The loop reads `job-1`, `job-2`, `job-3`, and ends when the writer finishes. `$!` is the PID of the last background job; `wait` collects it.

---

## Part 8: coproc

`coproc SHOUT { while IFS= read -r line; do printf '%s\n' "${line^^}"; done; }` starts a small Bash loop as a helper (pure Bash, so nothing is buffered; an external `awk` would need `fflush()` and, for `mawk`, `-W interactive`). `${SHOUT[1]}` is where we **write**, `${SHOUT[0]}` is where we **read**.

- send `hello coproc` → receive `HELLO COPROC`
- send `second line` → receive `SECOND LINE`
- `read -t 2` gives up after 2 seconds, so the demo can never hang
- `exec {SHOUT[1]}>&-` closes our write end, the helper sees end-of-input and exits, and Bash then unsets `SHOUT_PID` (the script prints `gone`)

---

## Part 9: safety switches and special files

| Test | Result |
|------|--------|
| `set -o noclobber` then `echo oops > keep.txt` | blocked (the check runs in a subshell so it cannot stop the script) |
| `echo forced >\| keep.txt` | `>\|` overrides noclobber, the file now says `forced` |
| `{ echo "..." > /dev/stderr; } 2> /dev/null` | the message is hidden: `/dev/stderr` is just fd 2 |
| `(exec 3<> /dev/tcp/127.0.0.1/9)` | connection refused, caught by `if` |
| `exec 7> /dev/null` then test `/proc/$$/fd/7` | `yes`: descriptor 7 is open, then closed again |

`$$` is the PID of the current shell. Port 9 on your own machine is almost always closed, so the demo shows the "closed" branch without touching the network.

---

## 🧪 Experiments

1. Swap the order in Part 2 on a command of your own: `ls /nope > f 2>&1` and `ls /nope 2>&1 > f`.
2. Open two descriptors, write to both, and run `ls -l /proc/$$/fd` before closing them.
3. Change `<< 'EOF'` to `<< EOF` and see what gets expanded.
4. Replace spaces by tabs in the `<<-` lines, then by spaces, and watch what breaks.
5. Compare `diff a b` with `diff <(sort a) <(sort b)` on unsorted files.
6. Make the FIFO demo a two-worker queue: start two readers and see which one gets each job.
7. Use `exec {fd}> file` and print `$fd` to see the number Bash chose.
8. 🐍 Write the logging part in Python with `open()` once and `file.write()` many times, then compare.

---

## ✅ New words in this file

`>` `>>` `<` `2>` `&>` `2>&1` `|&` · `exec N>` `exec N<` `exec N>&-` `exec {fd}>` · `read -u` · `<< EOF` `<< 'EOF'` `<<- EOF` `<<<` · `<( )` `>( )` · `mkfifo` · `coproc` · `set -o noclobber` `>|` · `/dev/null` `/dev/stderr` `/dev/tcp` · `/proc/$$/fd` · `$!` `$$` · `tee`
