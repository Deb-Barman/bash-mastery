# Lesson 39 — Resources

## 📋 Cheat Sheet

**tar**

```bash
tar -cf a.tar dir            # create          tar -tf a.tar        # list         tar -xf a.tar -C dest   # extract
tar -czf a.tar.gz dir        # gzip            tar -cJf a.tar.xz dir  # xz         tar --zstd -cf a.tar.zst dir
tar -xf a.tar member         # one file        tar -xf a.tar --strip-components=1
tar -cf a.tar --exclude='*.tmp' dir          tar -cf a.tar -T list.txt
tar -cf - dir | tar -xf - -C dest            # copy a tree
tar --listed-incremental=s.snar -cf l0.tar dir   # full, then repeat with l1.tar for changes
tar --listed-incremental=/dev/null -xf l0.tar    # restore (levels in order)
tar --sort=name --mtime='2026-10-01 UTC' --owner=0 --group=0 --numeric-owner -cf - dir | gzip -n   # reproducible
```

**Compression:** `gzip -k -9 -t` · `xz -T0 -9 -t` · `zstd -19 -T0 -t` · `zcat f.gz` · `zip -r -q o.zip dir` · `unzip -l o.zip` · `unzip -q o.zip -d dest`

**Safety:** `tar -tf x.tar | grep -E '^/|(^|/)\.\.(/|$)'` finds unsafe members · extract into an **empty temp folder** · never `-P` for foreign archives

**Checksums**

```bash
sha256sum f > f.sha256        sha256sum -c f.sha256        sha256sum -c --quiet --ignore-missing sums
find dir -type f -print0 | sort -z | xargs -0 sha256sum > MANIFEST
openssl dgst -sha256 f        openssl dgst -sha256 -hmac KEY f
```

**Encrypt** (passphrase from a **file**, never the command line)

```bash
openssl enc -aes-256-cbc -pbkdf2 -salt -pass file:pw -in f -out f.enc
openssl enc -d -aes-256-cbc -pbkdf2 -pass file:pw -in f.enc -out f
gpg --batch --yes --pinentry-mode loopback --passphrase-file pw --symmetric -o f.gpg f
gpg --batch --yes --pinentry-mode loopback --passphrase-file pw -d -o f f.gpg
tar -czf - dir | openssl enc -aes-256-cbc -pbkdf2 -salt -pass file:pw -out dir.tgz.enc
```

**rsync snapshots**

```bash
rsync -a --link-dest=/abs/path/prev  src/  dest/NEW/       # hard-link what did not change
rsync -ain src/ dest/                                      # dry run with itemised changes
rsync -a --delete src/ dest/                               # mirror (dry-run first!)
stat -c %i f      find . -type f -links +1                 # inode / hard-linked files
ls -1d dest/*/ | sort | head -n -7 | xargs -r rm -rf       # keep the newest 7
rsync -a snap/ restore/ && diff -r src restore             # restore test
```

**3-2-1 rule:** 3 copies, 2 media types, 1 off-site. **Test restores.**

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex39 && cd ~/bash-practice/ex39
rm -rf project && mkdir -p project/src project/logs "project/my docs"
seq 1 500 > project/src/numbers.txt; echo "hello" > "project/my docs/read me.txt"
for i in 1 2 3; do echo "log line $i" > project/logs/day$i.log; done
printf 'my-demo-passphrase\n' > pass.txt; chmod 600 pass.txt
```

**Level A: Easy**
1. Create a gzip-compressed archive `project.tar.gz` of `project` and list its contents.
2. Extract it into a new folder `restore/`.
3. Compute the SHA-256 of `project.tar.gz`, save it in a file, and verify it.
4. Show only the **first five** member names without extracting.

**Level B: Medium**
5. Create an archive of `project` that **excludes** `*.log` files.
6. Make a `.zip` of `project` and list what is inside it.
7. Make a manifest of the `project` tree, change one file, and show the failure.
8. Encrypt `project/src/numbers.txt` with `openssl` using `pass.txt`, decrypt it, and prove it is identical.
9. Write `unsafe_members FILE.tar` that prints members starting with `/` or containing `..`.
10. Copy `project` to `copy/` using `tar` through a pipe, and verify with `diff -r`.

**Level C: Challenge**
11. Make a level-0 and a level-1 incremental backup of `project`, delete `project`, and restore both levels.
12. Write `take_snapshot SRC DEST NAME` using `rsync --link-dest` and show that unchanged files share an inode between two snapshots.
13. Write `verify_backup.sh SNAPSHOT SOURCE`: restore into a temp folder, run `diff -r`, clean up, and exit non-zero on a mismatch.
14. Create an **encrypted** tar backup in one pipeline and verify that the decrypted listing contains `project/src/numbers.txt`.
15. Produce a reproducible archive of `project` and show that two builds have the same SHA-256.
16. (Think!) Why can you delete the oldest snapshot without damaging the newer ones?
17. (Think!) Why is a passphrase on the command line a bad idea, and what do you use instead?
18. (Think!) Why is a backup that you have never restored risky?
19. (Think!) Why might `rsync` miss a changed file, and what option makes it check the content?
20. 🐍 Write Python (`tarfile`, `hashlib`) for #1 and #3 and compare.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
tar -czf project.tar.gz project
tar -tzf project.tar.gz

# 2
mkdir restore && tar -xzf project.tar.gz -C restore

# 3
sha256sum project.tar.gz > project.tar.gz.sha256
sha256sum -c project.tar.gz.sha256

# 4
tar -tf project.tar.gz | head -5

# 5
tar -czf nolog.tar.gz --exclude='*.log' project
tar -tzf nolog.tar.gz | grep -c '\.log'          # 0

# 6
zip -r -q project.zip project
unzip -l project.zip

# 7
find project -type f -print0 | sort -z | xargs -0 sha256sum > MANIFEST.sha256
echo "changed" >> project/src/numbers.txt
sha256sum -c MANIFEST.sha256 2> /dev/null | grep -v ': OK'
sed -i '$d' project/src/numbers.txt           # undo: remove the added last line

# 8
openssl enc -aes-256-cbc -pbkdf2 -salt -in project/src/numbers.txt -out numbers.enc -pass file:pass.txt
openssl enc -d -aes-256-cbc -pbkdf2 -in numbers.enc -out numbers.dec -pass file:pass.txt
cmp project/src/numbers.txt numbers.dec && echo identical

# 9
unsafe_members() { tar -tf "$1" | grep -E '^/|(^|/)\.\.(/|$)'; }
unsafe_members project.tar.gz || echo "none"

# 10
mkdir copy && tar -cf - project | tar -xf - -C copy
diff -r project copy/project && echo identical

# 11
tar --listed-incremental=s.snar -cf level0.tar project
echo "new file" > project/src/new.txt; echo "more" >> project/logs/day1.log
tar --listed-incremental=s.snar -cf level1.tar project
tar -tf level1.tar | grep -v '/$'              # only the new/changed files
rm -rf project
mkdir inc && tar --listed-incremental=/dev/null -xf level0.tar -C inc \
           && tar --listed-incremental=/dev/null -xf level1.tar -C inc
mv inc/project project

# 12
take_snapshot() {
    local src=$1 dest=$2 name=$3 prev
    mkdir -p "$dest"                      # rsync creates the last folder only, not the parents
    prev=$(ls -1d "$dest"/*/ 2> /dev/null | sort | tail -1)
    if [[ -n $prev ]]; then
        rsync -a --link-dest="$(cd "$prev" && pwd)" "$src"/ "$dest/$name/"
    else
        rsync -a "$src"/ "$dest/$name/"
    fi
}
take_snapshot project backups 2026-10-01
echo "changed again" >> project/logs/day2.log
take_snapshot project backups 2026-10-02
stat -c '%i %n' backups/2026-10-0{1,2}/src/numbers.txt     # same inode number twice
stat -c '%i %n' backups/2026-10-0{1,2}/logs/day2.log       # different inodes

# 13
cat > verify_backup.sh << 'EOF'
#!/usr/bin/env bash
# usage: verify_backup.sh SNAPSHOT_DIR SOURCE_DIR
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
rsync -a "$1"/ "$tmp"/
if diff -r "$2" "$tmp" > /dev/null; then
    echo "restore verified"
else
    echo "RESTORE MISMATCH" >&2
    exit 1
fi
EOF
chmod +x verify_backup.sh
./verify_backup.sh backups/2026-10-02 project; echo "status $?"

# 14
tar -czf - project | openssl enc -aes-256-cbc -pbkdf2 -salt -pass file:pass.txt -out project.tgz.enc
openssl enc -d -aes-256-cbc -pbkdf2 -pass file:pass.txt -in project.tgz.enc | tar -tz | grep numbers.txt

# 15
build() { tar --sort=name --mtime='2026-10-01 00:00:00 UTC' --owner=0 --group=0 --numeric-owner -cf - project | gzip -n | sha256sum | cut -c1-16; }
a=$(build); touch project/src/numbers.txt; sleep 1; b=$(build); [[ $a == "$b" ]] && echo "same hash"

# 16
# A file's data lives in an inode; each snapshot's file name is just a hard link to it. The
# data stays on disk as long as ANY name points to it, so removing one snapshot's names does
# not touch the data that newer snapshots still reference.

# 17
# Command-line arguments are visible to all users via `ps` and are saved in shell history.
# Use a file with mode 600 (-pass file:..., --passphrase-file), a file descriptor, or a prompt.

# 18
# Backups fail silently: wrong paths, missing files, corrupt media, lost passphrase. Only a
# restore + comparison (diff -r, checksums) proves that you can actually recover.

# 19
# By default rsync treats a file as unchanged when size and modification time match. A same-
# size edit within the same second looks identical. Use -c (--checksum) to compare content.

# 20
# import tarfile, hashlib
# with tarfile.open("project.tar.gz", "w:gz") as t: t.add("project")
# print(tarfile.open("project.tar.gz").getnames()[:5])
# print(hashlib.sha256(open("project.tar.gz", "rb").read()).hexdigest())
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `tar: Removing leading '/' from member names` | absolute paths when creating | normal and safe; archive relative paths |
| `tar: Cowardly refusing to create an empty archive` | no files given | check the arguments |
| archive contains itself | output file inside the archived folder | write it elsewhere or `--exclude` |
| `gzip: stdin: not in gzip format` | wrong tool for the file | `file name` to check the type |
| `sha256sum: WARNING: 1 computed checksum did NOT match` | file changed or corrupted | re-download / restore |
| `sha256sum -c`: `No such file or directory` | verifying from another folder | `cd` to the right folder |
| rsync copied into `dest/src/` | missing trailing slash on `src/` | `rsync -a src/ dest/` |
| `--link-dest` made full copies | relative path or other file system | absolute path, same file system |
| rsync did not update a file | same size and time | `-c` |
| `bad decrypt` | wrong passphrase or options | same cipher, `-pbkdf2`, same passphrase |
| `gpg: signing failed: Inappropriate ioctl` | no terminal for a passphrase | `--batch --pinentry-mode loopback` |
| `tar: option --zstd not recognized` | old tar | `tar -I zstd -cf ...` |
| zip lost the execute bit | zip does not keep Unix modes well | use `tar` |

---

## 💡 Habits of pro coders

1. **Create, verify, restore, compare:** every backup job ends with a check.
2. **List before extract**, extract unknown archives into an empty temp folder.
3. **Pick the tool for the job:** gzip (universal), zstd (fast), xz (smallest), zip (sharing).
4. **Keep a SHA-256 next to every artifact** and verify on arrival.
5. **Never put secrets on the command line**; use `600` files or prompts.
6. **Use `rsync --link-dest` snapshots** with pruning, plus one off-site copy.
7. **Dry-run first** (`rsync -n`, `tar -t`) before any destructive step.
8. **Build reproducible artifacts** so hashes can be compared.

## 📚 Extra resources

- **`man tar`** and **gnu.org/software/tar/manual** (incremental backups, `--transform`)
- **`man rsync`** and **rsync.samba.org** (`--link-dest`, filters)
- **`man sha256sum`**, **`man openssl-enc`**, **`man gpg`**
- **github.com/FiloSottile/age** (modern file encryption) and **restic.net** / **borgbackup.org** (full backup tools with dedup and encryption)
- **reproducible-builds.org**: why identical bytes matter
- **backblaze.com/blog/the-3-2-1-backup-strategy**

## 🧠 Self-check

1. What do `c`, `t`, `x`, `f`, and `-C` mean in `tar`?
2. How do you check an unknown archive for unsafe paths before extracting?
3. What does a manifest let you prove, and what does a checksum **not** prove?
4. Why is a passphrase on the command line unsafe? Where does it go instead?
5. How does `rsync --link-dest` save space, and what are its limits?
6. What is the final step of every backup job?

## ➡️ Next: Lesson 40 — Docker & Containers from Bash (`docker run/exec/ps/logs`, health checks, safe cleanup, compose)
