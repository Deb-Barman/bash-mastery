# Lesson 1: Resources

## Cheat sheet
| Task | Command |
|---|---|
| Run a one-liner | `python3 -c 'print(1 + 1)'` |
| Run a heredoc program | `python3 - <<'EOF'` ... `EOF` |
| Write a file, literal | `cat > f <<'EOF'` |
| Write a file, with expansion | `cat > f <<EOF` |
| Capture output | `out="$(cmd)"` |
| Check output | `[[ "$out" == "x" ]]` |
| Python's version | `python3 --version` |
| Which Python | `command -v python3` |

## Exercises
1. Write `hello.py` with a heredoc that prints your name, run it, and verify the output with `[[ ]]`.
2. Using `python3 -c`, print the number of seconds in a day.
3. Make a heredoc that writes a file containing the literal text `$HOME`. Then make one that writes your real home folder.
4. Change `Code.py` so the report also shows how long `run` took (hint: `time.perf_counter()`).
5. Write a script `loop.sh` that creates a Python file, runs it, and prints PASS or FAIL.

## Answers
1. `cat > hello.py <<'EOF'` → `print("Deb")` → `EOF`, then `out="$(python3 hello.py)"; [[ "$out" == "Deb" ]] && echo PASS`.
2. `python3 -c 'print(24 * 60 * 60)'` prints `86400`.
3. Literal: `<<'EOF'` with `$HOME` inside. Real: `<<EOF` with `$HOME` inside.
4. Take `t = time.perf_counter()` before `run(...)`, subtract after, and append a report row.
5. Combine the heredoc, `python3`, and the `[[ ]]` check from this lesson.

## Common errors
| Message | Cause | Fix |
|---|---|---|
| `warning: here-document ... delimited by end-of-file` | The closing `EOF` is missing, misspelled, or indented | Put `EOF` alone at the start of its line |
| `SyntaxError: unterminated string literal` | A quote broke because Bash changed your text (unquoted heredoc) | Use `<<'EOF'` |
| `can't open file ... No such file or directory` | Wrong path or wrong folder | `pwd`, then `ls` |
| `python3: command not found` | Python is not installed or not on `PATH` | Install Python 3.11+ |

## Habits
- Default to `<<'EOF'`.
- Always run what you just wrote.
- Print the real output before claiming success.
- Prefer `subprocess.run([...])` with a list over a string.
