# Lesson 31 — `sed` Deep Dive

**Level 8 · Data & Text Wizardry · Time: ~80 minutes**

---

## 🎯 What you will learn

- How `sed` really works: the **pattern space** cycle
- **Addresses**: lines, ranges, patterns, steps, negation
- The `s` command in full: flags, groups, case conversion, delimiters
- `d p q i a c r y =` and `-n`
- **In-place editing** (`-i`) safely
- The **hold space** (`h H g G x`) and **multi-line** editing (`N P D`)
- **Branching** (`b t T`) for loops, and `sed` script files
- Everyday recipes, and when to choose `awk` or Python instead

> `sed` is a **stream editor**: it reads text one line at a time, applies your commands, and prints the result. It never loads the whole file, so it works on gigabytes.

> **Portability:** these lessons use **GNU sed** (Linux, WSL, Git Bash). On macOS the built-in `sed` is BSD and differs (`-i ''`, no `\U`, no `+` step). Install GNU sed with `brew install gnu-sed` and call `gsed`.

---

## 1. The cycle

For **every** input line, `sed` does this:

1. Read the line into the **pattern space** (a buffer).
2. Run your commands on it, in order.
3. Print the pattern space (unless you used `-n`).
4. Go to the next line.

```bash
sed 's/cat/dog/' file          # edit every line, print every line
sed -n '3p' file               # -n = print nothing automatically; p prints line 3
sed -e 's/a/b/' -e 's/c/d/'    # several commands (same as 's/a/b/;s/c/d/')
sed -E 's/(a|b)+/X/'           # -E = extended regex, no backslashes before ( ) + ? |
```

Original files are **never changed** unless you add `-i`.

> 🐍 **Python bridge:** `sed 's/a/b/g'` ↔ `re.sub("a", "b", line)` in `for line in f:`. The pattern space is the loop variable `line`.

---

## 2. Addresses: which lines?

A command can have an **address** in front of it; with none, it applies to every line.

| Address | Meaning |
|---------|---------|
| `5` | line 5 |
| `$` | the last line |
| `2,4` | lines 2 to 4 |
| `3,+2` | line 3 and the 2 after it |
| `2~3` | every 3rd line starting at 2 (2, 5, 8 ...) |
| `/re/` | lines matching the regex |
| `/re/I` | same, ignoring case |
| `/start/,/end/` | from the first match of `start` to the next match of `end` |
| `0,/re/` | up to the **first** match (even if it is on line 1) |
| `addr!` | lines that do **not** match the address |
| `addr{ cmds }` | run several commands on those lines |

```bash
sed -n '2,4p' f              # print lines 2-4
sed '1d;$d' f                # delete first and last line
sed '/^#/d;/^$/d' f          # delete comments and blank lines
sed -n '/START/,/END/p' f    # print a block, markers included
sed -n '/START/,/END/{//!p}' f   # block WITHOUT the marker lines
sed '2,6!d' f                # keep only lines 2-6 (delete everything else)
```

The empty regex `//` means "the last regex used", a handy trick to exclude the markers.

---

## 3. The `s` command

```
s/pattern/replacement/flags
```

| Flag | Meaning |
|------|---------|
| `g` | replace **all** matches in the line (default is the first) |
| `2` | replace only the 2nd match; `2g` = 2nd and after |
| `p` | print the line if a replacement happened (use with `-n`) |
| `I` | ignore case |
| `w file` | write changed lines to `file` |

Replacement tricks:

| Text | Meaning |
|------|---------|
| `&` | the whole match: `s/.*/[&]/` wraps each line |
| `\1` … `\9` | captured groups: `s/\(a\)\(b\)/\2\1/` (with `-E`: `s/(a)(b)/\2\1/`) |
| `\n` | a newline (in the replacement) |
| `\U` `\L` `\u` `\l` `\E` | **GNU**: upper, lower, next-char upper, next-char lower, end |

```bash
sed 's|/var/log|/tmp/log|' f                    # any delimiter works: | , # :
sed -E 's/(\w+) (\w+)/\2, \1/' f                # John Smith → Smith, John
sed 's/.*/\U&/' f                               # UPPER CASE the line
sed 's/\b\(.\)/\u\1/g' f                        # Capitalise Each Word
sed -n 's/^port=\(.*\)/\1/p' app.conf           # EXTRACT a value
sed -E 's/\x1b\[[0-9;]*m//g' f                  # strip terminal colour codes
```

Escape the delimiter if it appears in the pattern, or **choose another delimiter**: `s|/a/b|/c/d|` is far easier than `s/\/a\/b/\/c\/d/`.

> 🐍 **Python bridge:** `s/(\w+) (\w+)/\2, \1/` ↔ `re.sub(r"(\w+) (\w+)", r"\2, \1", s)`. `\U&` ↔ `s.upper()`. In `sed` the groups use `\1`; Python also accepts `\1` in the replacement string.

---

## 4. Delete, print, quit, insert, append, change

| Command | Does | Example |
|---------|------|---------|
| `d` | delete the line, start the next cycle | `sed '/^$/d'` |
| `p` | print (use with `-n` or you see it twice) | `sed -n '/ERROR/p'` |
| `q` / `Q` | quit after / without printing | `sed 10q f` (like `head`) |
| `=` | print the line number | `sed -n '$=' f` counts lines |
| `i text` | insert **before** | `sed '2i --- header ---' f` |
| `a text` | append **after** | `sed '/^debug=/a verbose=true' f` |
| `c text` | **replace** the line(s) | `sed '3c REPLACED' f` |
| `r file` | append the contents of a file | `sed '$r footer.txt' f` |
| `w file` | write the line to a file | `sed -n '/ERROR/w errors.txt' f` |
| `y/abc/xyz/` | transliterate characters (like `tr`) | `sed 'y/abc/ABC/'` |
| `l` | print showing invisible characters | `sed -n l f` |

In scripts and older `sed`, `a`, `i`, `c` use the multi-line form: `a\` then the text on the next line. The one-line form shown here is GNU.

---

## 5. In-place editing: `-i`

```bash
sed -i 's/old/new/g' file            # edit the file itself (GNU)
sed -i.bak 's/old/new/g' file        # ...and keep file.bak as a backup
sed -i -e 's/a/b/' -e '/^#/d' file   # several edits at once
sed -i 's/x/y/' a.txt b.txt          # many files in one command
```

A safe routine:

1. **Preview** without `-i`: `sed 's/old/new/g' file | less`
2. Run with a backup: `sed -i.bak ...`
3. **Check** with `diff file.bak file`
4. Delete the backup when you are happy.

Notes:

- macOS/BSD needs an argument: `sed -i '' 's/a/b/' file` (empty string = no backup).
- `-i` replaces the file with a **new one**, so hard links and some permissions can change. Symlinks need `--follow-symlinks`.
- `-s` makes `$` and line numbers apply **per file**; `-i` implies it.
- Never run `sed -i` on a file you cannot restore (use `git` or a backup).

Many files:

```bash
grep -rl 'oldname' src/ | xargs sed -i 's/\boldname\b/newname/g'
find . -name '*.md' -exec sed -i 's/http:/https:/g' {} +
```

`\b` (word boundary) stops `oldname` from changing `bigoldnames`.

---

## 6. The hold space

`sed` has a **second buffer** that survives from line to line: the **hold space**.

| Command | Does |
|---------|------|
| `h` / `H` | **copy** / **append** pattern space → hold space |
| `g` / `G` | **copy** / **append** hold space → pattern space |
| `x` | **swap** the two |

Classic recipes:

```bash
sed -n '1!G;h;$p' f           # reverse the file (like tac)
sed G f                       # double-space (append an empty hold space to each line)
sed -n '/cherry/{x;p;x};h' f  # print the line BEFORE each match
sed -n 'h;n;G;p' f            # swap every pair of lines
```

How `1!G;h;$p` works: on each line (except the first) append the hold space (all earlier lines, reversed) **after** the current line, store that back with `h`, and print only at the end.

---

## 7. Multi-line editing: `N`, `P`, `D`, and loops

| Command | Does |
|---------|------|
| `n` | print the pattern space, then load the **next** line |
| `N` | append the next line to the pattern space (with `\n` between) |
| `P` | print up to the first `\n` |
| `D` | delete up to the first `\n` and restart **without** reading new input |
| `:label` `b label` | define a label / **branch** (goto) |
| `t label` | branch **if a substitution succeeded** since the last input line |
| `T label` | branch if it did **not** |

```bash
sed '$!N;s/\n/ + /' f                   # join pairs of lines
sed ':a;N;$!ba;s/\n/,/g' f              # join ALL lines with commas
sed ':a;s/\B[0-9]\{3\}\>/,&/;ta' f      # 1234567 → 1,234,567  (loop until nothing changes)
sed '/^$/N;/\n$/D' f                    # squeeze repeated blank lines
sed '/cherry/{n;d}' f                   # delete the line AFTER a match
sed 's/[ \t]*$//' f                     # strip trailing whitespace
```

`:a;N;$!ba;...` reads the **whole file** into the pattern space first, so it is not suitable for gigabyte files. For those use `tr '\n' ','` or `paste -sd,`.

`-z` treats the input as **NUL-separated**: the whole file is one "line", so `sed -z 's/\n/,/g' f` also works for multi-line patterns.

---

## 8. Script files and debugging

For anything longer than a one-liner write a script file:

```sed
# clean.sed
/^#/d                         # drop comments
/^$/d                         # drop blank lines
s/[[:space:]]*=[[:space:]]*/=/   # normalise "a = b" to "a=b"
s/^/export /                  # prefix every line
```

Run with `sed -f clean.sed raw.conf`. In a file, commands are separated by **newlines** and `#` starts a comment. A script whose first line is `#n` behaves like `sed -n`.

Debug with GNU `sed --debug`, which prints the parsed program and the pattern space after each command, and `sed -n l` to reveal tabs (`\t`) and the end of line (`$`).

---

## 9. Choosing the right tool

| Task | Best tool |
|------|-----------|
| substitute, delete, print lines in a file or stream | **`sed`** |
| work with **columns** and arithmetic | `awk` (Lesson 32) |
| edit JSON/YAML/CSV correctly | `jq`, `yq`, `mlr` (Lesson 34), never regex |
| complex multi-line rewrite or lookahead | `perl -0pe` or Python |
| change one value in a config the safe way | `sed -i.bak` + `diff` |

> **Never parse HTML, JSON or YAML with `sed`.** Regular expressions cannot follow nesting; use a parser.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `sed 's/a/b/' f > f` | file is emptied before it is read | `sed -i`, or write to a temp file and `mv` |
| `sed -n '/x/p'` without `-n` | lines print twice | add `-n` |
| `sed s/a b/c/` unquoted | shell splits it | always quote: `'s/a b/c/'` |
| double quotes with `$` or `` ` `` | shell expands them first | use single quotes (`"…"` only when you **want** a variable) |
| `/` inside the pattern | broken command | `s\|a/b\|c\|` |
| `.` or `*` unescaped | matches too much | `\.` or use a character class |
| `+ ? ( ) { } \|` in basic regex | taken literally | use `-E` |
| `\n` in the **pattern** of a plain `s` | never matches (lines are read one by one) | `N` first, or `sed -z` |
| `sed -i` on macOS with no argument | `extra characters` error | `sed -i ''` or use `gsed` |
| `\U \L \u` or `-i` without arg | work on GNU only | state the requirement or use `perl` |
| `s/old/new/` renames `bigold` too | no word boundaries | `s/\bold\b/new/` |
| editing a file in a loop that reads it | races | write to a temp file |
| `sed '/a/,/b/d'` when `b` never appears | deletes to the end of file | check the end marker exists |

---

## ✅ Summary

- `sed` reads one line into the **pattern space**, runs commands, prints, repeats
- **Addresses**: `N`, `$`, `N,M`, `N,+K`, `first~step`, `/re/`, `/a/,/b/`, `!`
- `s/pat/rep/flags`: `g`, `N`, `p`, `I`; `&`, `\1`, `\U \L \u`; any delimiter
- `d p q = i a c r w y l`, with `-n` to silence auto-printing
- **`-i.bak`** edits in place with a backup; preview and `diff` first
- **Hold space** (`h H g G x`) remembers lines; **`N P D`** work on several lines; **`:a … ta`** makes loops
- Put long programs in a `-f script.sed` file; debug with `--debug` and `l`
- Use `sed` for **text lines**, `awk` for **columns**, a **parser** for JSON/YAML/HTML

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
