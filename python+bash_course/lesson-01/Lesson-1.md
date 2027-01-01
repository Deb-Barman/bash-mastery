# Lesson 1: The Claude Loop and the Heredoc Driver

> **Promise:** after this lesson you can write a program from Bash, run it, and prove it worked, in one pass.

## 🎯 What you will learn
- The six-step loop: **explore → plan → edit → run → verify → report**
- Three ways to run Python from Bash: `python3 -c`, `python3 - <<'EOF'`, and a file
- Why `<<'EOF'` (quoted) and `<<EOF` (unquoted) behave differently
- How to check that your own work is correct before you say "done"

## 1. The loop
Every task Claude does, from fixing a bug to taking a screenshot, follows the same six steps.

| Step | Question | Bash / Python example |
|---|---|---|
| **Explore** | What is already here? | `ls`, `git status`, `python3 --version` |
| **Plan** | What exactly will I change? | One sentence, written down |
| **Edit** | Make the change | `cat > file <<'EOF'` or `Path.write_text` |
| **Run** | Does it execute? | `python3 file.py` |
| **Verify** | Is the output what I expected? | Compare, check exit code |
| **Report** | Tell the truth | PASS / FAIL and what you saw |

> Skipping *verify* is the most common beginner mistake. "It ran" is not the same as "it is correct".

## 2. Three ways to run Python from Bash
```bash
python3 -c 'print(sum(range(1, 11)))'      # 1. one-liner, inside single quotes

python3 - <<'EOF'                           # 2. the program comes from stdin
for n in range(3):
    print(n)
EOF

python3 script.py                           # 3. a real file
```
Use `-c` for tiny checks, `python3 - <<'EOF'` for short programs you will not keep, and a file when you want to run it again or hand it to someone.

## 3. The heredoc driver (Pattern #1)
A **heredoc** feeds several lines of text to a command.
```bash
cat > /tmp/hello.py <<'EOF'
print("hello from a file made by Bash")
EOF
python3 /tmp/hello.py
```
The word after `<<` is the **delimiter**. The text stops at a line that contains only that word.

### The quote that matters
| Written as | Bash does | Use when |
|---|---|---|
| `<<'EOF'` | Touches **nothing**. `$HOME`, `` `date` `` and `\n` stay literal | Writing code (almost always) |
| `<<EOF` | Expands `$VAR`, `$(cmd)`, `$((1+1))` | Writing a config where you *want* values filled in |

Python code is full of `$`, backticks and backslashes (regexes, f-strings), so **default to `<<'EOF'`**.

Two details:
- `<<-EOF` removes leading **tabs** (not spaces) so you can indent inside a function.
- If the content itself contains a line `EOF`, pick another delimiter such as `<<'PYEND'`.

## 4. Check your work
```bash
out="$(python3 square.py 7)"
[[ "$out" == "49" ]] && echo PASS || { echo "FAIL: got $out"; exit 1; }
```
`$(...)` captures what the program printed. `[[ ... ]]` compares. `exit 1` makes the failure visible to whoever called your script.

## 5. Python can run the loop too
`Code.py` does the whole loop with `pathlib` and `subprocess.run([...])`. Passing a **list** means no shell is involved, so spaces and `$` in names cannot cause surprises.

## 🧰 How Claude does it
```bash
cat > /tmp/check.py <<'EOF'
import sys
data = open(sys.argv[1]).read()
print("lines:", data.count("\n"))
EOF
python3 /tmp/check.py notes.txt
```
Write a throwaway driver with a quoted heredoc, run it right away, read the real output, and only then decide what to change.

## ✅ Check yourself
1. What does `<<'EOF'` stop Bash from doing?
2. Which of `-c`, `python3 -`, and a file is best for a script you will run tomorrow?
3. Why is "it printed something" not enough to call a task done?

## ➡️ Next
Lesson 2 gives every project its own clean Python environment.
