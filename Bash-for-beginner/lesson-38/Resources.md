# Lesson 38 — Resources

## 📋 Cheat Sheet

**Script-safe queries**

```bash
git rev-parse --is-inside-work-tree | --show-toplevel | --abbrev-ref HEAD | --short HEAD
git branch --show-current            git rev-list --count HEAD
git describe --tags --abbrev=0       git ls-files [--others --exclude-standard]
git status --porcelain [-z]          git diff --quiet | --cached --quiet | --name-only | --name-status
git rev-list --left-right --count origin/main...HEAD       # behind  ahead
git log --format='%h %an %ad %s' --date=short [A..B] [--author= --grep= -S'text' -G're' --since=]
git shortlog -sn                     git show REV:path      git merge-base --is-ancestor A B
git for-each-ref --format='%(refname:short)' refs/heads    git cat-file -s :path   # staged size
```

`git -C DIR ...` instead of `cd` · `GIT_PAGER=cat` · quote paths and use `--`

**Status codes (`--porcelain`):** ` M` modified · `M ` staged · `A ` staged new · `??` untracked · `UU` conflict

**Hooks**

| Hook | Stops? | Argument |
|------|--------|----------|
| `pre-commit` | yes | none (read the index) |
| `commit-msg` | yes | `$1` = message file |
| `pre-push` | yes | remote, URL (+ refs on stdin) |
| `post-commit` `post-merge` `post-checkout` | no | |

Share with `git config core.hooksPath .githooks` · executable + shebang · bypass `--no-verify` · read **staged** content with `git show ":$file"` · list staged files with `git diff --cached --name-only --diff-filter=ACM -z`

**Bisect:** `git bisect start BAD GOOD` · `git bisect run ./test.sh` (0 good, 1-124 bad, **125 skip**, 128+ abort) · `git bisect reset`

**Release:** `git tag -a v1.2.0 -m msg` · `git tag --sort=-v:refname` · `git log PREV..HEAD --format='- %s'` · `git archive --prefix=app/ -o app.tar.gz HEAD` · `git push --force-with-lease`

---

## 🏋️ Exercises

Set up a practice repository (it ignores your Git settings):

```bash
mkdir -p ~/bash-practice/ex38 && cd ~/bash-practice/ex38 && rm -rf r origin.git
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_PAGER=cat
git init -q -b main r && cd r
git config user.name Asha && git config user.email asha@example.com
echo one > a.txt && git add a.txt && git commit -q -m "feat: first"
echo two > b.txt && git add b.txt && git commit -q -m "feat: second"
git tag -a v1.0.0 -m "release one"
echo "password=secret" > c.txt && git add c.txt && git commit -q -m "fix: add config"
echo three >> a.txt && git add a.txt && git commit -q -m "docs: update a"
git clone -q --bare . ../origin.git && git remote add origin ../origin.git && git fetch -q origin
git branch -q --set-upstream-to=origin/main main
```

**Level A: Easy**
1. Print the current branch name and the number of commits.
2. Print the latest tag.
3. List all tracked files.
4. Print `clean` or `dirty` depending on the working tree.

**Level B: Medium**
5. List the files changed in the most recent commit.
6. Print the commit subjects since the tag `v1.0.0`, as a Markdown list.
7. Find the commit that **added** the word `secret`.
8. Print how many commits you are ahead of and behind `origin/main`.
9. Show the content of `a.txt` as it was two commits ago.
10. Create a change and show: unstaged files, staged files, and untracked files, each with its own command.

**Level C: Challenge**
11. Write a `pre-commit` hook that blocks any staged file **larger than 1 MB**. Test it.
12. Write a `commit-msg` hook that requires subjects like `ABC-123: message`. Test it.
13. Create a repo with 10 commits where a bug appears in commit 7, and use `git bisect run` to find it.
14. Write `release.sh` that refuses to run unless the tree is clean, the branch is `main`, and you are not behind `origin/main`; then prints the next patch version.
15. Write `in_repo` (success inside a repository) and `git_dirty` (success when there are uncommitted changes, including untracked files).
16. (Think!) Why should scripts use `git status --porcelain` and not `git status`?
17. (Think!) Why must a pre-commit hook read `git show ":$file"` and not `cat "$file"`?
18. (Think!) Why is `--force-with-lease` safer than `--force`?
19. (Think!) Why should a bisect test script live **outside** the repository (or be committed in every version)?
20. 🐍 Write Python with `subprocess.run` for #1 and #6, and compare.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
echo "$(git branch --show-current), $(git rev-list --count HEAD) commits"

# 2
git describe --tags --abbrev=0

# 3
git ls-files

# 4
[[ -z $(git status --porcelain) ]] && echo clean || echo dirty

# 5
git show --name-only --format= HEAD

# 6
git log v1.0.0..HEAD --format='- %s'

# 7
git log -S'secret' --format='%h %s'

# 8
read -r behind ahead < <(git rev-list --left-right --count origin/main...HEAD)
echo "behind=$behind ahead=$ahead"

# 9
git show HEAD~2:a.txt

# 10
echo more >> b.txt; echo x > new.txt; echo y > staged.txt; git add staged.txt
git diff --name-only                       # b.txt              (unstaged)
git diff --cached --name-only              # staged.txt         (staged)
git ls-files --others --exclude-standard   # new.txt            (untracked)

# 11
mkdir -p .githooks
cat > .githooks/pre-commit << 'EOF'
#!/usr/bin/env bash
status=0
while IFS= read -r -d '' f; do
    size=$(git cat-file -s ":$f")
    if (( size > 1048576 )); then
        echo "pre-commit: $f is $(( size / 1024 )) KiB (limit 1024 KiB)" >&2
        status=1
    fi
done < <(git diff --cached --name-only --diff-filter=ACM -z)
exit "$status"
EOF
chmod +x .githooks/pre-commit; git config core.hooksPath .githooks
head -c 2000000 /dev/zero > huge.bin; git add huge.bin
git commit -m "feat: add huge file"; echo "status $?"      # blocked
git reset -q huge.bin; rm huge.bin

# 12
cat > .githooks/commit-msg << 'EOF'
#!/usr/bin/env bash
head -1 "$1" | grep -Eq '^[A-Z]{2,5}-[0-9]+: .+' || { echo "subject must look like ABC-123: message" >&2; exit 1; }
EOF
chmod +x .githooks/commit-msg
echo t > t.txt; git add t.txt
git commit -m "add t" ; echo "status $?"                 # rejected
git commit -m "ABC-7: add t"; echo "status $?"            # accepted

# 13
git init -q -b main ../bis && cd ../bis
git config user.name A; git config user.email a@example.com
for i in $(seq 1 10); do
    if (( i < 7 )); then echo "ok $i" > state; else echo "bug $i" > state; fi
    git add state; git commit -q -m "commit $i"
done
printf '#!/usr/bin/env bash\ngrep -q "^ok" state\n' > ../bis-test.sh; chmod +x ../bis-test.sh
git bisect start HEAD HEAD~9 > /dev/null
git bisect run ../bis-test.sh | grep 'first bad commit'
git bisect reset > /dev/null 2>&1; cd ../r

# 14
cat > release.sh << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
[[ -z $(git status --porcelain) ]] || { echo "tree is not clean" >&2; exit 1; }
[[ $(git branch --show-current) == main ]] || { echo "not on main" >&2; exit 1; }
git fetch -q origin
read -r behind _ < <(git rev-list --left-right --count origin/main...HEAD)
(( behind == 0 )) || { echo "behind origin/main by $behind commits" >&2; exit 1; }
tag=$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2> /dev/null || echo v0.0.0)
IFS=. read -r ma mi pa <<< "${tag#v}"
echo "next version: v$ma.$mi.$(( pa + 1 ))"
EOF

# 15
in_repo()   { git rev-parse --is-inside-work-tree > /dev/null 2>&1; }
git_dirty() { [[ -n $(git status --porcelain) ]]; }

# 16
# Plain `git status` is for people: wording, colours and layout change between Git
# versions and languages. --porcelain is a stable contract meant for programs.

# 17
# A commit records the INDEX (what you staged), not the working file. The file on disk
# may differ (you edited it after `git add`). `git show ":path"` reads the staged blob.

# 18
# --force overwrites the remote branch whatever is there. --force-with-lease refuses if
# the remote has commits you have not seen, so you cannot silently destroy a colleague's work.

# 19
# bisect checks out old commits, which replaces the files in the work tree. A script
# inside the repo could vanish or change at each step and give inconsistent results.

# 20
# import subprocess as sp
# run = lambda *a: sp.run(["git", *a], capture_output=True, text=True, check=True).stdout.strip()
# print(run("branch", "--show-current"), run("rev-list", "--count", "HEAD"))
# print(run("log", "v1.0.0..HEAD", "--format=- %s"))
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| hook does nothing | not executable / wrong name / hooksPath unset | `chmod +x`, check `git config core.hooksPath` |
| hook approves bad code | reads the working file, not the staged one | `git show ":$f"` |
| `fatal: not a git repository` | wrong folder | `git -C DIR` or check `rev-parse` first |
| "clean" check misses new files | `diff --quiet` ignores untracked | `status --porcelain` |
| names with spaces break the loop | no `-z` | `-z` + `read -r -d ''` |
| bisect says "bad revision" | wrong argument order or missing tag | `git bisect start BAD GOOD` |
| bisect result is wrong | flaky test or script inside the repo | deterministic test outside the repo |
| script hangs on a password prompt | credentials needed | `GIT_TERMINAL_PROMPT=0`, use tokens or SSH keys |
| pager opens inside a script | output to a terminal | `GIT_PAGER=cat` |
| detached HEAD prints `HEAD` | not on a branch | `git symbolic-ref -q HEAD` |
| tags sort wrongly | text sort | `--sort=-v:refname` |
| `git push` rejected in a script | non-fast-forward | fetch and rebase, never blind `--force` |
| commit hashes differ between runs | dates and names vary | set `GIT_AUTHOR_DATE`, `GIT_COMMITTER_DATE` |

---

## 💡 Habits of pro coders

1. **Plumbing and `--porcelain` only** in scripts.
2. **`git -C`**, not `cd`.
3. **Quote paths and use `--`**; prefer `-z` with NUL-safe loops.
4. **Hooks check the index** and are **fast**; CI re-checks everything.
5. **Share hooks** with `core.hooksPath` or the `pre-commit` framework.
6. **Dry-run destructive commands** (`clean -nd`, `push --dry-run`).
7. **`--force-with-lease`**, never plain `--force`.
8. **Bisect with a script:** exit 0 / 1 / 125, deterministic, kept outside the work tree.

## 📚 Extra resources

- **git-scm.com/docs**: `git-rev-parse`, `git-status`, `git-log`, `githooks`, `git-bisect`
- **Pro Git** (free): **git-scm.com/book**, chapters "Git Internals" and "Customizing Git: hooks"
- **pre-commit.com**: hook manager (shellcheck, shfmt, many others)
- **conventionalcommits.org**: the commit style used here
- **`man githooks`**, **`man gitrevisions`**

## 🧠 Self-check

1. What is the difference between porcelain and plumbing, and which do scripts use?
2. How do you test for staged changes, unstaged changes, and untracked files?
3. How do you compute ahead and behind counts against a remote branch?
4. Which hook can reject a commit message, and what does it receive?
5. What do the exit codes `0`, `1`, `125` mean to `git bisect run`?
6. Why does a hook use `git show ":$file"`?

## ➡️ Next: Lesson 39 — Archives, Checksums, Encryption & Snapshots (`tar`, `zstd`, `sha256sum`, `gpg`, `rsync --link-dest`)
