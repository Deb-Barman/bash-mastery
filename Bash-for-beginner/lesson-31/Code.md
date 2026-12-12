# Lesson 31 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Safe: everything happens in `~/bash-practice/lesson31-demo`, deleted at the end. Needs **GNU sed**. On macOS the script looks for `gsed` (`brew install gnu-sed`) and exits politely if it finds neither.

---

## How the script is built

```bash
demo() {
    printf '\n$ %s\n' "$1"
    bash -c "$1" 2>&1 | head -12 | command sed 's/^/   /'
}
```

`demo "sed 's/a/A/' fruits.txt"` prints the command (after a `$`), then runs it in a fresh `bash -c` and indents the result by three spaces. Because every command is a **literal string written by us**, it is safe; never do this with text from users. The top of the script also finds GNU sed and makes `sed` inside the demos point to it.

The sample files:

| File | Content |
|------|---------|
| `fruits.txt` | 7 fruits, one per line: apple banana cherry date elderberry fig grape |
| `app.conf` | a small config with comments, blank lines, `host`, `port`, `debug`, `log`, `data` |
| `words.txt` | three lines of three words |
| `nums.txt` | `1234567`, `89`, `1000` |
| `block.txt` | `START`, two lines to keep, `END`, `outside` |

---

## Part 1: s, p, d, -n

| Command | Result |
|---------|--------|
| `s/an/AN/` | only the **first** match per line: `bANana` |
| `s/a/A/g` | every match: `bAnAnA` |
| `s/a/A/2` | only the **second** match: `banAna` |
| `-n '2p'` / `-n '2,4p'` | print only those lines |
| `'1d;$d'` | drop the first and the last line |
| `-n '$='` | `=` prints a line number; on `$` that is the **count**: `7` |
| `3q` | quit after line 3, like `head -3` |

---

## Part 2: addresses

- `2~3p` prints lines 2, 5, 8 ... (banana, elderberry)
- `/an/p` prints matching lines
- `'/^#/d;/^$/d'` removes comments and blank lines from `app.conf`
- `/START/,/END/p` prints the block with markers; `{//!p}` prints it **without** them (`//` repeats the last regex, `!` negates)
- `3,+1p` is line 3 and the one after it
- `2,6!d` deletes everything **except** lines 2-6
- `/APPLE/Ip` matches ignoring case

---

## Part 3: the `s` command in depth

| Example | Idea |
|---------|------|
| `s\|/var/log\|/tmp/log\|` | a different delimiter, no escaping of `/` |
| `s/.*/[&]/` | `&` is the whole match: `[apple]` |
| `-E 's/(..) (..) (..)/\3 \2 \1/'` | reverse three words using groups |
| `s/.*/\U&/` | GNU `\U` upper-cases the match |
| `s/\b\(.\)/\u\1/g` | capitalise the first letter of every word |
| `-n 's/^port=\(.*\)/\1/p'` | **extract** a value: `8080` (`-n` plus `p` prints only changed lines) |
| `-E 's/^(host)=.*/\1=0.0.0.0/'` | change a value but keep the key |
| `s/a/&&/;s/e/E/` | two commands in a row: `aapplE` |

Inside the `demo "..."` strings, backslashes are doubled (`\\1`) because the outer shell string needs them; in your terminal you type a single backslash.

---

## Part 4: i, a, c, r, y

`2i` inserts **before** line 2, `2a` appends **after** it, `3c` replaces line 3, and `$r footer.txt` appends a file's contents after the last line. `y/abcdefghij/ABCDEFGHIJ/` transliterates, so `hello world` becomes `HEllo worlD`. `/^debug=/a verbose=true` adds a setting after `debug=...` using an address.

---

## Part 5: in-place editing

| Step | What it shows |
|------|---------------|
| `sed -i.bak 's/^port=.*/port=9090/' work.conf` | edit and keep a backup; `diff work.conf.bak work.conf` shows `port=8080` → `port=9090` |
| `-i -e '...' -e '...'` | two edits in one pass (a change **and** a delete) |
| `sed -i 's/x/y/' a1.txt a2.txt` | one command edits two files |

Always `diff` after an in-place edit: it is the cheapest safety check there is.

---

## Part 6: hold space

| Command | Result |
|---------|--------|
| `-n '1!G;h;$p'` | the file **reversed**: grape, fig, elderberry ... |
| `'$!N;s/\n/ + /'` | joins pairs: `apple + banana`, ... the odd last line stays alone |
| `-n '/cherry/{x;p;x};h'` | prints the line **before** the match: `banana`. The hold space always holds the previous line because of the final `h` |
| `G` | appends an empty hold space after each line: double spacing |
| `-n 'h;n;G;p'` | swaps each pair: `banana` then `apple`, `date` then `cherry` |

---

## Part 7: N, P, D and loops

- `:a;N;$!ba;s/\n/,/g` joins the whole file with commas: `apple,banana,...,grape`
- `:a;s/\B[0-9]\{3\}\>/,&/;ta` adds thousands separators: `1,234,567`, `89`, `1,000`. The `t` branch repeats while the substitution still succeeds
- `/^$/N;/\n$/D` squeezes several blank lines into one (`a`, blank, `b`, blank, `c`)
- `s/[ \t]*$//` removes trailing whitespace (`cat -A` shows `line$`, with no spaces before the `$`)
- `/cherry/{n;d}` deletes the line **after** cherry (date); `-n '/banana/{n;p}'` prints the line after banana

---

## Part 8: script files

`clean.sed` removes comments and blank lines, normalises `name = Asha` to `name=Asha`, and prefixes `export `. Result: `export name=Asha` and `export age=20`. `-e` can be repeated to build a program from pieces.

---

## Part 9: recipes

Comment a line out and another in (`s/^#\(debug\)/\1/;s/^\(host\)/#\1/`), strip colour codes (`\x1b\[[0-9;]*m`), print the first line and quit (`1{p;q}`), turn commas into lines (`s/,/\n/g`), remove tags (`s/<[^>]*>//g`; fine for a demo, never for real HTML), swap `First Last` to `Last, First`, and `--debug` to see how `sed` runs a program.

---

## 🧪 Experiments

1. Print only lines 3 to 5 of `fruits.txt` using `sed -n`, then using `sed '1,2d;6,$d'`.
2. Change `s/a/A/g` to `s/a/A/gI` and `s/A/a/ig` on mixed-case text.
3. Reverse the order of the lines of `words.txt` with the hold-space recipe.
4. Use `-i.bak` on a copy of `app.conf` to comment out every line containing `/var`.
5. Write `numbers.sed` that adds thousands separators and run it with `-f`.
6. Remove the `ta` from the comma recipe and see how many commas you get.
7. Run `sed -n l trail.txt` to see the hidden tab and the end-of-line marker.
8. 🐍 Write the comma recipe in Python with `re.sub` and compare the length.

---

## ✅ New words in this file

`sed -n` `-e` `-E` `-f` `-i` `-i.bak` `-z` `--debug` · `s///g` `s///2` `s///I` `s///p` · `& \1 \U \L \u` · `d p q = i a c r w y l n N P D` · `h H g G x` · `:label b t T` · `0,/re/` `first~step` `addr,+N` `addr!` · `//` (last regex) · `\b \B \< \>`
