# Lesson 38 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about a second. Safe: it builds throw-away repositories inside `~/bash-practice/lesson38-demo` and removes them at the end. It **ignores your Git configuration** and never touches your own repositories. Needs `git` 2.28 or newer.

---

## How the demo is made reproducible

```bash
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_PAGER=cat GIT_TERMINAL_PROMPT=0 LC_ALL=C TZ=UTC
```

The first line makes Git **ignore** your global and system config, so your aliases, signing rules and templates cannot change the demo. The pager and prompt settings keep Git from waiting for input.

The helper `commit FILE CONTENT MESSAGE [AUTHOR]` writes a file, stages it, and commits with a **fixed author, committer, and date** (`2026-10-0N`), so histories are the same every run. The `demo` helper (same as in the previous lessons) prints a command and its indented output. The script never prints commit hashes, because they would be noise; it prints their **length** or masks them as `<hash>`.

---

## Part 1: the repository

`git init -q -b main project` creates the repo. Five commits by `alice` and `bob`, and an annotated tag `v1.0.0` after the third.

---

## Part 2: script-friendly commands

| Command | Output |
|---------|--------|
| `rev-parse --is-inside-work-tree` | `true` |
| `basename "$(git rev-parse --show-toplevel)"` | `project` (the repo root) |
| `rev-parse --abbrev-ref HEAD` | `main` |
| `rev-parse --short HEAD \| wc -c` | `8` (7 hex characters plus the newline) |
| `rev-list --count HEAD` | `5` commits |
| `describe --tags --always` | `v1.0.0-2-g<hash>`: two commits after the tag |
| `ls-files` | the four tracked files |
| `config --get user.name` | `Demo` |
| `log --format='%an\|%s'` | author and subject, newest first |
| `cat-file -t HEAD` / `HEAD^{tree}` | `commit` / `tree` |
| `symbolic-ref --short HEAD` | `main` |
| `for-each-ref --format=...` | `main commit` and `v1.0.0 tag` (an annotated tag is its own object) |

---

## Part 3: is the tree clean?

On a clean tree `git status --porcelain` prints **nothing** and `git diff --quiet` returns `0`. Then the script makes three kinds of change: edits `src/app.sh` (unstaged), creates `scratch.txt` (untracked), and stages `staged.txt` (new).

| Command | Result |
|---------|--------|
| `status --porcelain` | ` M src/app.sh`, `A  staged.txt`, `?? scratch.txt`: two status columns (index, working tree) |
| `diff --quiet` | exit status `1`: there are **unstaged** changes |
| `diff --cached --quiet` | exit status `1`: there are **staged** changes |
| `diff --name-only` | `src/app.sh` |
| `diff --cached --name-status` | `A<TAB>staged.txt` |
| `ls-files --others --exclude-standard` | `scratch.txt` (untracked) |
| `is_clean` | `no`, because `status --porcelain` is not empty |
| `status --porcelain -z` | the same entries separated by NUL (shown as `\|`), safe for any file name |

After the script reverts everything, `is_clean` says `yes`.

---

## Part 4: remotes, ahead and behind

`git clone --bare . ../origin.git` makes a local "server", `remote add` + `fetch` connect to it, and `--set-upstream-to` links the branch. Then:

- `remote get-url origin` ends in `origin.git`
- after one new local commit, `rev-list --left-right --count origin/main...HEAD` prints `0<TAB>1`: **behind 0, ahead 1**; `read -r behind ahead < <(...)` splits the two numbers
- after `git push` it prints `0<TAB>0`
- `merge-base --is-ancestor v1.0.0 HEAD` succeeds: the tag is an ancestor of HEAD

---

## Part 5: history queries

By now the repo has six commits. The queries show: custom `%h %an: %s` lines; `shortlog -sn` (alice 4, bob 2); `--author=bob`; `--grep='^feat'` (the two feature commits); **`-S'version 2'`** finds the one commit that *added* the text `version 2` (`fix: update app output`); `v1.0.0..HEAD --format='- %s'` is the raw material of a changelog; `--name-status` shows the files; `--since/--until` picks one day (`feat: add util`); `git show HEAD~1:src/app.sh` prints an old version of a file; `diff --stat` summarises the change since the tag; and `sort | uniq -c` counts commits per e-mail address.

---

## Part 6: hooks

The script writes two hooks into `.githooks/` with quoted here-docs (so `$1` and `$file` are **not** expanded while writing), makes them executable, and turns them on with `git config core.hooksPath .githooks`.

| Attempt | Result |
|---------|--------|
| stage `bad.sh` containing `FIXME`, commit `feat: ...` | `pre-commit: FIXME found in src/bad.sh`, **status 1**, nothing is committed |
| stage `broken.sh` (`if true; then echo ok`, which has no `fi`) | `pre-commit: syntax error in src/broken.sh`: `bash -n` on the **staged** content caught it |
| stage `good.sh`, message `added good script` | the pre-commit hook passes, but `commit-msg` rejects the **message** (no `type:` prefix) |
| same file, message `feat: add good script` | committed: `1 file changed, 1 insertion(+)`, status 0 |
| `--no-verify` with a file containing `FIXME` | committed anyway: the hooks were skipped |

`${PIPESTATUS[0]}` inside the demo string shows the status of `git commit` itself rather than of `head` (Lesson 30).

---

## Part 7: `git bisect run`

A second repo gets eight commits (`step 1` ... `step 8`). The first five write `result: ok`, the rest `result: BROKEN`. `test.sh` runs `bash app.sh | grep -q 'result: ok'`: exit `0` means good. The script keeps a copy **outside** the repo (`../bisect-test.sh`) because Git replaces files at every step.

```bash
git bisect start HEAD HEAD~7
git bisect run bash ../bisect-test.sh
```

Result: **`step 6`** is the first bad commit, found in **3 steps** (about log₂ of 8), which the script counts from the lines containing `running` in the log. `git bisect reset` returns to `main`.

---

## Part 8: release helpers

- `bump patch / minor / major` read the latest tag with `describe --tags --abbrev=0 --match 'v[0-9]*'`, split `1.0.0` with `IFS=. read`, and print `v1.0.1`, `v1.1.0`, `v2.0.0`
- `changelog v1.0.0` loops over the types `feat fix docs` and prints `- [feat] add good script`, `- [fix] ...`, `- [docs] ...` using `--grep` and `sed`
- `git tag -a "$(bump minor)"` creates `v1.1.0`; `describe` and `tag --list --sort=-v:refname` confirm it (version-aware order, newest first)
- `git archive --format=tar --prefix=project-v1.1.0/ HEAD | tar -t` lists the files of a clean source snapshot
- `git clean -nd` only **previews** deletions (it lists the untracked `.githooks/` folder)
- `git -C "$DEMO/project" rev-parse --abbrev-ref HEAD` queries a repo without `cd`

---

## 🧪 Experiments

1. Add a `pre-push` hook that refuses to push a branch named `wip`.
2. Extend `pre-commit` to block lines starting with `<<<<<<<` (merge-conflict markers).
3. Make `commit-msg` also reject subjects longer than 72 characters.
4. Write `branch_age.sh` that prints the date of the last commit on every branch (`for-each-ref --format='%(committerdate:short) %(refname:short)'`).
5. Use `git log -S` to find the commit where a word first appeared in your own project.
6. Use `git bisect run` with a test that returns `125` for commits where `app.sh` does not exist.
7. Write `release.sh` that refuses to run unless `is_clean`, the branch is `main`, and you are not behind `origin/main`.
8. 🐍 Write `changelog` in Python with `subprocess.run(['git', 'log', ...])` and compare it with the Bash version.

---

## ✅ New words in this file

`git rev-parse --is-inside-work-tree --show-toplevel --abbrev-ref --short` · `rev-list --count --left-right` · `describe --tags --abbrev=0 --always --match` · `status --porcelain -z` · `diff --quiet --cached --name-only --name-status --diff-filter=ACM --stat` · `ls-files --others --exclude-standard` · `log --format --grep -S --since --until --name-status` · `shortlog -sn` · `show REV:path` · `merge-base --is-ancestor` · `cat-file -t` · `for-each-ref` · `symbolic-ref` · `core.hooksPath` · `pre-commit` `commit-msg` `--no-verify` · `bisect start run reset` · `tag -a` · `archive` · `clean -nd` · `git -C` · `GIT_CONFIG_GLOBAL` `GIT_AUTHOR_DATE`
