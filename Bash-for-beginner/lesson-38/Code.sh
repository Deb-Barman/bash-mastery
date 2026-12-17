#!/usr/bin/env bash
# ==========================================================
# Lesson 38 - Code.sh
# Topic : automating Git from Bash: plumbing commands for
#         scripts, status/diff tests, ahead/behind, log
#         queries, hooks (pre-commit, commit-msg), bisect
#         with a test script, version bump and changelog
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson38-demo.
#         It creates throw-away repositories there, ignores
#         your global Git config, and never touches your own
#         repositories.
# Needs : git 2.28+ (for init -b)
# ==========================================================

DEMO="$HOME/bash-practice/lesson38-demo"

if [ -d "$DEMO" ]; then
    rm -rf "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

if ! command -v git > /dev/null 2>&1; then
    echo "git is not installed. Install it first (sudo apt install git)."
    cd "$HOME" && rm -rf "$DEMO"
    exit 0
fi

# Isolate from the user's configuration so results are identical everywhere
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_PAGER=cat GIT_TERMINAL_PROMPT=0
export LC_ALL=C TZ=UTC

demo() {
    printf '\n$ %s\n' "$1"
    bash -c "$1" 2>&1 | head -12 | sed 's/^/   /'
}

# commit helper: commit FILE CONTENT MESSAGE AUTHOR  (fixed dates = reproducible)
n=0
commit() {
    local file=$1 content=$2 msg=$3 who=${4:-alice}
    n=$(( n + 1 ))
    mkdir -p "$(dirname "$file")"
    printf '%s\n' "$content" > "$file"
    git add "$file"
    GIT_AUTHOR_NAME=$who GIT_AUTHOR_EMAIL="$who@example.com" \
    GIT_COMMITTER_NAME=$who GIT_COMMITTER_EMAIL="$who@example.com" \
    GIT_AUTHOR_DATE="2026-10-0${n}T10:00:00" GIT_COMMITTER_DATE="2026-10-0${n}T10:00:00" \
        git commit -q -m "$msg"
}

# --- PART 1: build a small repository ---------------------
echo "== Part 1: a throw-away repository =="
git init -q -b main project
cd project || exit 1
git config user.name "Demo"
git config user.email "demo@example.com"
commit README.md "# Project" "docs: add readme" alice
commit src/app.sh 'echo "version 1"' "feat: add app script" alice
commit src/util.sh 'util() { echo util; }' "feat: add util" bob
git tag -a v1.0.0 -m "first release"
commit src/app.sh 'echo "version 2"' "fix: update app output" bob
commit docs/guide.md "guide" "docs: add guide" alice
echo "   created 5 commits by alice and bob, tag v1.0.0"
echo ""

# --- PART 2: plumbing for scripts --------------------------
echo "== Part 2: stable, script-friendly commands =="
demo "git rev-parse --is-inside-work-tree"
demo "basename \"\$(git rev-parse --show-toplevel)\""
demo "git rev-parse --abbrev-ref HEAD"
demo "git rev-parse --short HEAD | wc -c | tr -d ' '"
demo "git rev-list --count HEAD"
demo "git describe --tags --always | sed 's/-g[0-9a-f]*\$/-g<hash>/'"
demo "git ls-files | sort"
demo "git config --get user.name"
demo "git log --format='%an|%s' | head -3"
demo "git cat-file -t HEAD; git cat-file -t HEAD^{tree}"
demo "git symbolic-ref --short HEAD"
demo "git for-each-ref --format='%(refname:short) %(objecttype)' refs/tags refs/heads"

# --- PART 3: is the tree clean? ----------------------------
echo ""
echo "== Part 3: status and diff for scripts =="
demo "git status --porcelain; echo \"[clean tree prints nothing]\""
demo "git diff --quiet; echo \"git diff --quiet status: \$?\""
echo 'echo "version 3"' > src/app.sh
echo "notes" > scratch.txt
echo "new" > staged.txt && git add staged.txt
demo "git status --porcelain"
demo "git diff --quiet; echo \"unstaged changes? status: \$? (1 = yes)\""
demo "git diff --cached --quiet; echo \"staged changes?   status: \$? (1 = yes)\""
demo "git diff --name-only"
demo "git diff --cached --name-status"
demo "git ls-files --others --exclude-standard"
is_clean() { [[ -z $(git status --porcelain) ]]; }
is_clean && echo "   is_clean: yes" || echo "   is_clean: no (changes present)"
demo "git status --porcelain -z | tr '\\0' '|'; echo"
git checkout -q -- src/app.sh
git reset -q staged.txt
rm -f scratch.txt staged.txt
is_clean && echo "   after cleanup, is_clean: yes"
echo ""

# --- PART 4: a remote and ahead/behind ---------------------
echo "== Part 4: remotes, ahead and behind =="
git clone -q --bare . ../origin.git
git remote add origin ../origin.git
git fetch -q origin
git branch -q --set-upstream-to=origin/main main
demo "git remote get-url origin | sed 's#.*/##'"
commit docs/more.md "more" "docs: more docs" alice
demo "git rev-list --left-right --count origin/main...HEAD"
read -r behind ahead < <(git rev-list --left-right --count origin/main...HEAD)
echo "   behind=$behind ahead=$ahead  (after one local commit)"
git push -q origin main
demo "git rev-list --left-right --count origin/main...HEAD"
demo "git merge-base --is-ancestor v1.0.0 HEAD && echo 'v1.0.0 is an ancestor of HEAD'"
echo ""

# --- PART 5: asking the history ----------------------------
echo "== Part 5: history queries =="
demo "git log --format='%h %an: %s' | sed 's/^[0-9a-f]* //'"
demo "git shortlog -sn HEAD"
demo "git log --author=bob --format=%s"
demo "git log --grep='^feat' --format=%s"
demo "git log -S'version 2' --format=%s"
demo "git log v1.0.0..HEAD --format='- %s'"
demo "git log --name-status --format='%s' -2 | grep -v '^\$'"
demo "git log --since='2026-10-03' --until='2026-10-04' --format=%s"
demo "git show HEAD~1:src/app.sh"
demo "git diff v1.0.0 HEAD --stat | tail -1"
demo "git log --format=%ae | sort | uniq -c | sort -rn"
echo ""

# --- PART 6: hooks -----------------------------------------
echo "== Part 6: hooks (pre-commit and commit-msg) =="
mkdir -p .githooks
cat > .githooks/pre-commit << 'EOF'
#!/usr/bin/env bash
# pre-commit: block FIXME markers and shell syntax errors in what is STAGED
status=0
while IFS= read -r -d '' file; do
    if git show ":$file" | grep -q 'FIXME'; then
        echo "pre-commit: FIXME found in $file" >&2
        status=1
    fi
    if [[ $file == *.sh ]] && ! git show ":$file" | bash -n 2> /dev/null; then
        echo "pre-commit: syntax error in $file" >&2
        status=1
    fi
done < <(git diff --cached --name-only --diff-filter=ACM -z)
exit "$status"
EOF
cat > .githooks/commit-msg << 'EOF'
#!/usr/bin/env bash
# commit-msg: require "type: subject" (the file with the message is $1)
pattern='^(feat|fix|docs|chore|test): .{3,}'
if ! head -1 "$1" | grep -Eq "$pattern"; then
    echo "commit-msg: use 'type: subject' where type is feat|fix|docs|chore|test" >&2
    exit 1
fi
EOF
chmod +x .githooks/pre-commit .githooks/commit-msg
git config core.hooksPath .githooks
demo "git config core.hooksPath"

echo 'echo "TODO list"; FIXME fix this' > src/bad.sh
git add src/bad.sh
demo "git commit -m 'feat: add bad script' 2>&1; echo \"commit status: \$?\""
git reset -q src/bad.sh
rm -f src/bad.sh
echo 'if true; then echo ok' > src/broken.sh
git add src/broken.sh
demo "git commit -m 'feat: add broken script' 2>&1; echo \"commit status: \$?\""
git reset -q src/broken.sh
rm -f src/broken.sh

echo 'echo "good"' > src/good.sh
git add src/good.sh
demo "git commit -m 'added good script' 2>&1; echo \"commit status: \$?\""
demo "git commit -m 'feat: add good script' 2>&1 | head -2; echo \"commit status: \${PIPESTATUS[0]}\""
n=10
echo 'echo "skipping"; FIXME later' > src/skip.sh
git add src/skip.sh
demo "git commit --no-verify -m 'chore: emergency skip of hooks' 2>&1 | head -1"
echo "   (--no-verify skips pre-commit and commit-msg: hooks are a safety net, not security)"
echo ""

# --- PART 7: bisect with a test script ---------------------
echo "== Part 7: git bisect run =="
cd "$DEMO" || exit 1
git init -q -b main bisect-demo
cd bisect-demo || exit 1
git config user.name Demo; git config user.email demo@example.com
n=0
for i in 1 2 3 4 5 6 7 8; do
    if (( i < 6 )); then body="echo 'result: ok'   # step $i"; else body="echo 'result: BROKEN'   # step $i"; fi
    commit app.sh "$body" "step $i" alice
done
cat > test.sh << 'EOF'
#!/usr/bin/env bash
# exit 0 = good, 1-124 = bad, 125 = cannot test this commit
bash app.sh | grep -q 'result: ok'
EOF
chmod +x test.sh
cp test.sh ../bisect-test.sh
git bisect start HEAD HEAD~7 > /dev/null 2>&1
git bisect run bash ../bisect-test.sh > bisect.log 2>&1
culprit=$(git log -1 --format=%s "$(awk '/is the first bad commit/ { print $1; exit }' bisect.log)")
echo "   first bad commit found by 'git bisect run': $culprit"
echo "   steps taken: $(grep -c 'running' bisect.log)"
git bisect reset > /dev/null 2>&1
cd "$DEMO/project" || exit 1
echo ""

# --- PART 8: release helpers -------------------------------
echo "== Part 8: versions, changelog, archive =="
git config --unset core.hooksPath
bump() {                        # bump major|minor|patch  (reads the latest v*.*.* tag)
    local tag major minor patch
    tag=$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2> /dev/null || echo v0.0.0)
    IFS=. read -r major minor patch <<< "${tag#v}"
    case $1 in
        major) echo "v$(( major + 1 )).0.0" ;;
        minor) echo "v${major}.$(( minor + 1 )).0" ;;
        patch) echo "v${major}.${minor}.$(( patch + 1 ))" ;;
        *)     echo "usage: bump major|minor|patch" >&2; return 1 ;;
    esac
}
export -f bump
demo "bump patch"
demo "bump minor"
demo "bump major"
changelog() {                   # changelog FROM_TAG
    local from=$1 type
    for type in feat fix docs; do
        git log "$from"..HEAD --format='%s' --grep="^$type: " | sed "s/^$type: /- [$type] /"
    done
}
export -f changelog
demo "changelog v1.0.0"
new=$(bump minor)
git tag -a "$new" -m "release $new"
demo "git describe --tags --abbrev=0"
demo "git tag --list 'v*' --sort=-v:refname"
demo "git archive --format=tar --prefix=project-$new/ HEAD | tar -t | head -4"
demo "git clean -nd | head -3; echo '(git clean -n only PREVIEWS what -f would delete)'"
demo "git -C \"$DEMO/project\" rev-parse --abbrev-ref HEAD"

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -rf "$DEMO"
echo ""
echo "Cleaned up. Demo folder removed. Run me again anytime!"
