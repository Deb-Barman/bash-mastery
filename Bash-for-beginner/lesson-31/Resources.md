# Lesson 31 — Resources

## 📋 Cheat Sheet

**Options:** `-n` quiet · `-e` add command · `-E` extended regex · `-f file` script · `-i[SUFFIX]` in place · `-s` per-file · `-z` NUL-separated · `--debug`

**Addresses**

| Address | Lines |
|---------|-------|
| `N` · `$` | line N · last line |
| `N,M` · `N,+K` | range · N and K more |
| `first~step` | `2~3` = 2, 5, 8 ... |
| `/re/` · `/re/I` | match · ignore case |
| `/a/,/b/` | block from `a` to `b` |
| `0,/re/` | up to the first match |
| `addr!cmd` | everything except |

**Commands**

| Cmd | Meaning | Cmd | Meaning |
|-----|---------|-----|---------|
| `s/p/r/flags` | substitute | `d` | delete |
| `p` | print | `q` `Q` | quit (print / no print) |
| `i` `a` `c` | insert, append, change | `=` | line number |
| `r file` `w file` | read / write file | `y/abc/xyz/` | transliterate |
| `n` `N` | next line / append next | `P` `D` | print / delete first line of buffer |
| `h` `H` `g` `G` `x` | hold space copy, append, get, append-get, swap | `:l` `b` `t` `T` | label, branch, branch if s succeeded, if not |

**`s` flags and escapes:** `g` all · `N` Nth · `p` print · `I` ignore case · `w f` write · `&` match · `\1..\9` groups · `\U \L \u \l \E` case (GNU) · `\n` newline

**Recipes**

```bash
sed -n '5,10p' f                 # lines 5-10
sed '/^#/d;/^$/d' f              # strip comments and blanks
sed -n 's/^key=\(.*\)/\1/p' f    # extract a value
sed -i.bak 's/old/new/g' f       # edit in place with backup
sed -n '1!G;h;$p' f              # reverse (tac)
sed ':a;N;$!ba;s/\n/,/g' f       # join lines with commas
sed '$!N;/^\(.*\)\n\1$/!P;D' f   # drop adjacent duplicates (uniq)
sed 's/[ \t]*$//' f              # trim trailing blanks
sed = f | sed 'N;s/\n/\t/'       # number the lines
```

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex31 && cd ~/bash-practice/ex31
printf '%s\n' apple banana cherry date elderberry fig grape > fruits.txt
printf '%s\n' "# settings" "host=localhost" "port=8080" "" "debug=false" > app.conf
printf '%s\n' "John Smith" "Mary Jones" "Ali Khan" > names.txt
printf '%s\n' START "keep 1" "keep 2" END other > block.txt
printf '%s\n' a a b b b c a > dups.txt
printf '%s\n' 1234567 89 1000 > nums.txt
```

**Level A: Easy**
1. Replace the **first** `a` with `A` on each line of `fruits.txt`.
2. Print only lines 2 to 4.
3. Show `app.conf` without comments and blank lines.
4. Print the number of lines of `fruits.txt` using `sed`.

**Level B: Medium**
5. Extract the value of `port` from `app.conf` (print only the number).
6. Add the line `# managed by script` at the top of the output of `app.conf`.
7. Copy `app.conf` to `work.conf`; change `debug=false` to `debug=true` **in place with a backup**, then show the difference.
8. Print the content of the `START` … `END` block **without** the marker lines.
9. Turn every `First Last` in `names.txt` into `Last, First`.
10. Number the lines of `fruits.txt` as `1<TAB>apple` using two `sed` commands.

**Level C: Challenge**
11. Reverse the lines of `fruits.txt` using only `sed`.
12. Join all lines of `fruits.txt` with commas using only `sed`.
13. Remove **adjacent** duplicate lines from `dups.txt` (like `uniq`).
14. Add thousands separators to `nums.txt`.
15. In every `.sh` file of a folder rename the function `old_name` to `new_name` (whole word only), keeping `.bak` copies, and show the changes with `diff`.
16. Print each line that matches `cherry` **and** the line after it.
17. (Think!) Why does `sed 's/a/b/' f > f` leave you with an empty file?
18. (Think!) What is the difference between `sed -n '/x/p'` and `sed '/x/p'`?
19. (Think!) Why does `sed 's/a\nb/X/'` never match, and how do you fix it?
20. 🐍 Write Python equivalents for: `sed -n '2,4p'`, `sed 's/a/A/g'`, and `sed '/^#/d'`.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
sed 's/a/A/' fruits.txt

# 2
sed -n '2,4p' fruits.txt

# 3
sed '/^#/d;/^$/d' app.conf

# 4
sed -n '$=' fruits.txt                    # 7

# 5
sed -n 's/^port=\(.*\)/\1/p' app.conf     # 8080

# 6
sed '1i # managed by script' app.conf

# 7
cp app.conf work.conf
sed -i.bak 's/^debug=false/debug=true/' work.conf
diff work.conf.bak work.conf

# 8
sed -n '/START/,/END/{//!p}' block.txt

# 9
sed -E 's/^(\w+) (\w+)$/\2, \1/' names.txt

# 10
sed = fruits.txt | sed 'N;s/\n/\t/'

# 11
sed -n '1!G;h;$p' fruits.txt

# 12
sed ':a;N;$!ba;s/\n/,/g' fruits.txt

# 13
sed '$!N;/^\(.*\)\n\1$/!P;D' dups.txt     # a b c a

# 14
sed ':a;s/\B[0-9]\{3\}\>/,&/;ta' nums.txt

# 15
mkdir -p proj && printf 'old_name() { echo hi; }\nold_name\nbig_old_name\n' > proj/a.sh
sed -i.bak 's/\bold_name\b/new_name/g' proj/*.sh
diff proj/a.sh.bak proj/a.sh              # big_old_name is untouched

# 16
sed -n '/cherry/{p;n;p}' fruits.txt       # cherry, date

# 17
# The shell opens (and empties) f for the > redirect BEFORE sed starts reading it.
# Use: sed -i 's/a/b/' f      or      sed 's/a/b/' f > tmp && mv tmp f

# 18
# Without -n, sed prints every line automatically AND the p prints matches again,
# so matching lines appear twice. -n turns auto-printing off.

# 19
# sed reads ONE line at a time, so the pattern space never contains a newline.
# Join first:  sed 'N;s/a\nb/X/'      or read everything:  sed -z 's/a\nb/X/'

# 20
# for i, line in enumerate(open(f), 1): if 2 <= i <= 4: print(line, end="")
# re.sub("a", "A", line)
# [l for l in lines if not l.startswith("#")]
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| empty file after `sed ... f > f` | redirect truncates first | `-i` or temp file + `mv` |
| lines printed twice | `p` without `-n` | add `-n` |
| `unknown option to 's'` | `/` in text with `/` delimiter | other delimiter: `s\|a/b\|c\|` |
| `unterminated 's' command` | missing last delimiter, or quote problem | check `s/a/b/` has three slashes |
| `$var` not replaced | single quotes | use double quotes **only** when you want the shell to expand |
| `invalid reference \1 on s command's RHS` | no group in the pattern | add `( )` (or `\( \)` without `-E`) |
| `+` or `?` or `\|` do nothing | basic regex | `-E` |
| `sed -i` fails on macOS | BSD syntax | `sed -i ''` or `gsed` |
| changed too many words | no word boundary | `\bword\b` |
| `extra characters after command` | `a`/`i`/`c` text on one line in BSD sed | use GNU sed or the `a\` form |

---

## 💡 Habits of pro coders

1. **Preview first** (no `-i`), then `-i.bak`, then `diff`.
2. **Quote the program in single quotes.**
3. **Pick a delimiter** that is not in your text.
4. **Use `\b` word boundaries** for renames, and `-E` for readable regexes.
5. **Anchor** patterns (`^`, `$`) to avoid surprises.
6. **Write long programs in `-f` files** with comments.
7. **Use a parser** (`jq`, `yq`, `xmllint`) for structured data, never `sed`.

## 📚 Extra resources

- **`man sed`** and the GNU manual: **gnu.org/software/sed/manual/sed.html**
- **grymoire.com/Unix/Sed.html** (the classic sed tutorial)
- **catonmat.net/sed-one-liners-explained-part-one**
- **regex101.com** (test the regex; choose the "PCRE" flavour as an approximation)
- **sed1line.txt**: the famous list of one-liners

## 🧠 Self-check

1. What happens to each line in the sed cycle?
2. Write the address for "every third line starting at line 2" and for "everything except lines 5 to 8".
3. How do you extract just the value of `port=8080`?
4. What are the hold space commands and what does each do?
5. Give the safe routine for editing a file in place.
6. When should you **not** use `sed`?

## ➡️ Next: Lesson 32 — `awk` as a Programming Language (`BEGIN`/`END`, arrays, functions, reports)
