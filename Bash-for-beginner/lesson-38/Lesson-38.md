# Lesson 38 — Git Automation & Hooks

**Level 9 · Systems & DevOps · Time: ~85 minutes**

---

## 🎯 What you will learn

- **Plumbing vs porcelain**: which Git commands are safe to parse in a script
- Testing the repository state: clean tree, staged changes, branch, ahead/behind
- Asking the **history**: `log` formats, `shortlog`, `-S`, `--grep`, ranges
- **Hooks**: `pre-commit`, `commit-msg`, `pre-push`, and how to share them with a team
- **`git bisect run`**: let a test script find the commit that broke something
- **Release scripts**: version bump, tags, changelog, `git archive`
- Safety rules for scripts that touch repositories

> Git was built to be scripted. Every porcelain command (`git status`, `git log`) sits on small **plumbing** commands that print stable, machine-friendly text. Learn which is which, and Git becomes a database you can query from Bash.

---

## 1. Porcelain, plumbing, and stable output

| Kind | Meant for | Output |
|------|-----------|--------|
| **Porcelain** (`git status`, `git log`, `git branch`) | humans | can change between Git versions, colours, paging, locale |
| **Plumbing** (`rev-parse`, `rev-list`, `for-each-ref`, `cat-file`, `ls-files`, `diff-tree`) | scripts | stable |
| **Porcelain with a script flag** (`status --porcelain`, `log --format=`, `diff --name-only`, `branch --show-current`) | scripts | stable |

Rules for scripts:

- Never parse the default output of `git status` or `git branch`. Use `--porcelain`, `--format`, or a plumbing command.
- Add `-z` where names may contain spaces or newlines (NUL-separated, like `find -print0`).
- Set `GIT_PAGER=cat` (or use `--no-pager`) so no pager appears when output is a pipe.
- Use **`git -C /path ...`** instead of `cd /path && git ...`. It leaves your working directory alone.

> 🐍 **Python bridge:** this is like using `subprocess.run([...])` or a library (GitPython, dulwich, pygit2) instead of scraping a terminal screenshot. Same rule: ask for the **data**, not the pretty text.

---

## 2. Querying the repository

```bash
git rev-parse --is-inside-work-tree        # true / false (exit 128 if not a repo)
git rev-parse --show-toplevel              # absolute path of the repo root
git rev-parse --abbrev-ref HEAD            # branch name (or HEAD when detached)
git branch --show-current                  # branch name (empty when detached)
git rev-parse HEAD                         # full commit hash
git rev-parse --short HEAD                 # short hash
git symbolic-ref --short HEAD              # branch, fails when detached
git rev-list --count HEAD                  # number of commits
git describe --tags --always               # v1.0.0-2-g1a2b3c4   (tag, commits since, hash)
git describe --tags --abbrev=0             # the latest tag only
git config --get user.name                 # one config value
git remote get-url origin                  # URL of a remote
git ls-files                               # tracked files        (--others --exclude-standard = untracked)
git for-each-ref --format='%(refname:short) %(objecttype)' refs/tags
git cat-file -t HEAD                       # object type: commit
git show HEAD~1:path/to/file               # a file as it was in another commit
git merge-base --is-ancestor A B           # exit 0 if A is an ancestor of B
```

---

## 3. Is the tree clean? Status for scripts

```bash
git status --porcelain            # empty output = clean; otherwise two status letters + path
git status --porcelain -z         # NUL-separated (safe for odd names)
git diff --quiet                  # exit 1 if there are UNSTAGED changes to tracked files
git diff --cached --quiet         # exit 1 if there are STAGED changes
git diff --name-only              # names of changed files
git diff --cached --name-status   # staged: A added, M modified, D deleted, R renamed
git ls-files --others --exclude-standard    # untracked files (not ignored)
```

| `--porcelain` code | Meaning |
|--------------------|---------|
| ` M file` | modified in the working tree, not staged |
| `M  file` | staged modification |
| `A  file` | staged new file |
| `?? file` | untracked |
| `UU file` | merge conflict |

```bash
is_clean() { [[ -z $(git status --porcelain) ]]; }

require_clean() {
    is_clean || { echo "working tree is not clean" >&2; return 1; }
}
```

Note that `git diff --quiet` ignores **untracked** files, so a "clean" check that must include them uses `status --porcelain`.

### Ahead and behind

```bash
git fetch -q origin
read -r behind ahead < <(git rev-list --left-right --count origin/main...HEAD)
echo "behind=$behind ahead=$ahead"
```

`origin/main...HEAD` (three dots) with `--left-right --count` prints two numbers: commits only on the remote (**behind**) and only local (**ahead**).

---

## 4. Asking the history

```bash
git log --format='%h %an %ad %s' --date=short     # custom columns: %H hash %h short %an author %ae email %ad date %s subject
git log --format='%s' v1.0.0..HEAD                # everything since a tag
git log --author=bob --format=%s                  # by author
git log --grep='^feat' --format=%s                # by message (regex)
git log -S'version 2' --format=%s                 # commits that added/removed this TEXT (the "pickaxe")
git log -G'regex' --format=%s                     # commits whose diff matches a regex
git log --since='2026-10-01' --until='2026-10-31'
git log --name-status --format=%s -5              # which files changed
git log -- path/to/file                           # history of one file
git shortlog -sn HEAD                             # commits per author, most first
git log --format=%ae | sort | uniq -c | sort -rn  # the same with a pipeline
git diff v1.0.0 HEAD --stat                       # summary of changes
git blame -L 10,20 file                           # who wrote these lines
```

Pickaxe (`-S`) is the answer to *"when did this line or word appear (or disappear)?"*.

---

## 5. Hooks

A **hook** is a script Git runs at a certain moment. Put an **executable** file with the right name in `.git/hooks/`:

| Hook | Runs | Can stop it? | Gets |
|------|------|--------------|------|
| `pre-commit` | before the commit is created | **yes** (non-zero exit) | nothing (inspect the index) |
| `prepare-commit-msg` | before the message editor opens | yes | message file, source |
| `commit-msg` | after you wrote the message | **yes** | path of the message file (`$1`) |
| `post-commit` | after the commit | no | nothing |
| `pre-push` | before `git push` sends anything | **yes** | remote name, URL; refs on stdin |
| `post-merge` `post-checkout` | after a merge / checkout | no | |
| `pre-rebase` | before a rebase | yes | |

Facts about hooks:

- They are **local**: `.git/hooks` is not part of the repository. To **share** them, keep them in the repo (for example `.githooks/`) and run `git config core.hooksPath .githooks`.
- A hook can be any language; Bash is the usual choice. It must start with a shebang and be **executable** (`chmod +x`).
- Bypass: `git commit --no-verify` and `git push --no-verify`. Hooks are a **safety net for honest mistakes, not security**. Enforce real rules in CI as well.
- Keep them **fast** (seconds), or people will bypass them.

### The most important rule: check what is **staged**

`git commit` records the **index**, not your working directory. A hook that reads the working file can approve a version you are not committing. Read the staged blob with `git show ":path"`:

```bash
#!/usr/bin/env bash
# .githooks/pre-commit
status=0
while IFS= read -r -d '' file; do
    if git show ":$file" | grep -q 'FIXME'; then
        echo "pre-commit: FIXME found in $file" >&2; status=1
    fi
    if [[ $file == *.sh ]] && ! git show ":$file" | bash -n 2> /dev/null; then
        echo "pre-commit: syntax error in $file" >&2; status=1
    fi
done < <(git diff --cached --name-only --diff-filter=ACM -z)
exit "$status"
```

`--diff-filter=ACM` lists only **A**dded, **C**opied, **M**odified files (deleted files cannot be read), and `-z` keeps odd names safe. The loop collects **all** problems before exiting, which is friendlier than stopping at the first.

```bash
#!/usr/bin/env bash
# .githooks/commit-msg   ($1 is the file containing the message)
head -1 "$1" | grep -Eq '^(feat|fix|docs|chore|test): .{3,}' || {
    echo "use 'type: subject' (feat|fix|docs|chore|test)" >&2
    exit 1
}
```

Good pre-commit checks: `bash -n` / `shellcheck` on staged scripts, a formatter, blocking `FIXME`, secrets (`AKIA[0-9A-Z]{16}`, `BEGIN PRIVATE KEY`), large files, and merge-conflict markers (`^<<<<<<<`). The **pre-commit framework** (`pre-commit.com`) manages hooks for you, including `shellcheck` and `shfmt`.

---

## 6. `git bisect run`: let a script find the bug

Something worked in version A and is broken in B. `bisect` does a **binary search** through the commits between them: about log₂(N) steps.

```bash
git bisect start HEAD v1.0.0          # bad = HEAD, good = v1.0.0
git bisect run ./test.sh              # Git checks out each candidate and runs your script
git bisect reset                      # go back to where you were
```

Your `test.sh` must exit:

| Exit status | Meaning |
|-------------|---------|
| `0` | this commit is **good** |
| `1`-`124`, `126`-`127` | this commit is **bad** |
| **`125`** | **cannot test** this commit (does not build): skip it |
| `128`+ | abort the bisect |

Make the test **fast and deterministic**, run it from the repository root, and keep it **outside** the work tree (or committed in all versions), because Git replaces the files at each step. For 1000 commits `bisect` needs only about 10 runs.

---

## 7. Release helpers

```bash
bump() {                              # bump major|minor|patch  from the latest tag
    local tag major minor patch
    tag=$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2> /dev/null || echo v0.0.0)
    IFS=. read -r major minor patch <<< "${tag#v}"
    case $1 in
        major) echo "v$(( major + 1 )).0.0" ;;
        minor) echo "v${major}.$(( minor + 1 )).0" ;;
        patch) echo "v${major}.${minor}.$(( patch + 1 ))" ;;
    esac
}

changelog() {                         # grouped by commit type
    local from=$1 type
    for type in feat fix docs; do
        git log "$from"..HEAD --format=%s --grep="^$type: " | sed "s/^$type: /- [$type] /"
    done
}

new=$(bump minor)
git tag -a "$new" -m "release $new"                    # annotated tag
git push origin "$new"
git archive --format=tar.gz --prefix="app-$new/" -o "app-$new.tar.gz" HEAD     # a clean source tarball
git tag --list 'v*' --sort=-v:refname                  # newest version first (version-aware sort)
```

The **Conventional Commits** style (`feat:`, `fix:`, `docs:`) used here makes the changelog and the next version number computable from the history: `feat` means a minor bump, `fix` a patch, `BREAKING CHANGE` a major bump.

---

## 8. Safe scripting with Git

| Rule | Why |
|------|-----|
| use `git -C "$dir"` | no `cd`, no surprises |
| quote everything: `git add -- "$file"` | names with spaces; `--` stops option parsing |
| dry-run first: `git clean -nd`, `git push --dry-run`, `git merge --no-commit` | destructive commands should show what they would do |
| **never** `git reset --hard`, `git clean -fdx`, or `git push --force` without a check | they destroy work; prefer `--force-with-lease` |
| check `is_clean` before scripts that switch branches or rebase | avoid mixing work |
| `git config` in scripts: use `-c user.name=X -c user.email=Y` for one command | do not change the user's global config |
| set `GIT_TERMINAL_PROMPT=0` in CI | fail instead of hanging on a password prompt |
| use `GIT_AUTHOR_DATE` / `GIT_COMMITTER_DATE` in tests | reproducible hashes |
| never commit secrets; rotate them if you did | history is forever |
| in `post-*` hooks do not rely on failure to stop anything | they cannot |

Useful extras: `git worktree add ../fix-branch branch` (a second checkout without cloning), `git stash` (careful in scripts: easy to forget), `git restore`/`git switch` (the modern commands for `checkout`), and `GIT_DIR`/`GIT_WORK_TREE` for unusual layouts.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| parsing `git status` / `git branch` text | breaks with colours, locales, new versions | `--porcelain`, `--show-current`, `--format` |
| `git diff --quiet` as "clean check" | ignores untracked files | `[[ -z $(git status --porcelain) ]]` |
| hook not running | not executable, wrong name, or wrong `core.hooksPath` | `chmod +x`; `git config core.hooksPath` |
| hook checks the working file | not what is being committed | `git show ":$file"` |
| hook lists deleted files | read error | `--diff-filter=ACM` |
| names with spaces break the loop | newline-based loop | `-z` plus `read -r -d ''` |
| `--no-verify` habit | hooks are ignored | also check in CI |
| slow `pre-commit` | people skip it | only check staged files, keep it under a few seconds |
| bisect test script inside the repo changes | Git overwrites it between steps | keep it outside or committed everywhere |
| bisect test returns 128+ by accident | aborts the run | return `1` for bad, `125` for skip |
| `git tag` without `-a` | lightweight tag, no message, `describe` may ignore it | `git tag -a` |
| sorting tags with `sort` | `v1.10` before `v1.2` | `--sort=-v:refname` / `sort -V` |
| `git push --force` in a script | overwrites others' work | `--force-with-lease` |
| `git clean -fd` unreviewed | deletes untracked files for good | `git clean -nd` first |
| setting `user.name` globally from a script | changes the developer's config | `git -c ...` or repo-local `git config` |
| pager waits for a key in a script | hangs | `GIT_PAGER=cat` or `--no-pager` |
| detached HEAD | `--abbrev-ref` prints `HEAD` | check `git symbolic-ref -q HEAD` |

---

## ✅ Summary

- Use **plumbing** (`rev-parse`, `rev-list`, `for-each-ref`, `ls-files`) and **script flags** (`--porcelain`, `--format`, `--name-only`, `-z`), never default human output
- Clean-tree tests: `status --porcelain` for everything, `diff --quiet` / `diff --cached --quiet` for tracked changes; `rev-list --left-right --count A...B` for ahead/behind
- History: `log --format`, `--grep`, `-S` (pickaxe), `A..B` ranges, `shortlog -sn`
- **Hooks** are executables in `.git/hooks` or `core.hooksPath`; `pre-commit` and `commit-msg` can reject; inspect the **staged** content with `git show ":file"`; `--no-verify` bypasses them
- **`git bisect run ./test.sh`**: exit `0` good, `1-124` bad, `125` skip
- Release scripting: `describe`, version bump, annotated tags, changelog from `log A..B`, `git archive`
- Be safe: `git -C`, quote paths, `--`, dry runs, `--force-with-lease`, no global config changes

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
