#!/usr/bin/env bash
# ==========================================================
# Lesson 39 - Code.sh
# Topic : archives and compression (tar, gzip, xz, zstd, zip),
#         safe extraction, incremental tar, checksums and
#         manifests, symmetric encryption (gpg, openssl), and
#         hard-link snapshot backups with rsync --link-dest
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson39-demo and
#         cleans up after itself. The passphrase used is a
#         demo value written into the demo folder.
# Needs : tar, gzip, sha256sum (always). Optional: xz, zstd,
#         zip, gpg, openssl, rsync: each part is skipped if
#         its tool is missing.
# ==========================================================

DEMO="$HOME/bash-practice/lesson39-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO"
cd "$DEMO" || exit 1

export LC_ALL=C TZ=UTC
have() { command -v "$1" > /dev/null 2>&1; }
check() { printf '   %-48s -> %s\n' "$1" "$2"; }
yesno() { if "$@" > /dev/null 2>&1; then echo yes; else echo no; fi; }
differs() { ! cmp -s "$1" "$2"; }               # differs A B : files are not identical
bytes() { wc -c < "$1" | tr -d ' '; }
smaller() { (( $(bytes "$1") < $(bytes "$2") )); }   # smaller A B : A is smaller than B

# --- sample data -------------------------------------------
mkdir -p data/docs data/logs "data/my notes"
for i in $(seq 1 200); do echo "2026-10-01 INFO request $i handled ok in 12 ms"; done > data/logs/app.log
printf 'hello\n' > data/docs/readme.txt
printf 'with space\n' > "data/my notes/note one.txt"
head -c 20000 /dev/zero > data/docs/zeros.bin
echo "secret-token-12345" > data/docs/secret.txt

# --- PART 1: tar basics ------------------------------------
echo "== Part 1: tar: create, list, extract =="
tar -cf data.tar data
check 'tar -cf data.tar data' "created, $(bytes data.tar) bytes"
check 'tar -tf lists names (first 3, sorted)' "$(tar -tf data.tar | sort | head -3 | tr '\n' ' ')"
check 'file count in the archive' "$(tar -tf data.tar | grep -vc '/$') files"
mkdir restore1
tar -xf data.tar -C restore1
check 'extract with -C into another folder' "$(yesno diff -r data restore1/data)"
tar -cf part.tar data/docs
check 'archive only one sub-folder' "$(tar -tf part.tar | grep -c .) entries"
tar -cf noexcl.tar --exclude='*.bin' --exclude='logs' data
check '--exclude drops *.bin and logs/' "$(tar -tf noexcl.tar | grep -cE 'zeros.bin|app.log') matches (0 = excluded)"
mkdir restore2
tar -xf data.tar -C restore2 --strip-components=1
check '--strip-components=1 removes the top folder' "$(ls restore2 | tr '\n' ' ')"
tar -xf data.tar -C restore2 data/docs/readme.txt
check 'extract ONE file by name' "$(cat restore2/data/docs/readme.txt)"
echo ""

# --- PART 2: compression -----------------------------------
echo "== Part 2: gzip, xz, zstd, zip =="
tar -czf data.tar.gz data
check 'gzip (-z) is smaller than plain tar' "$(yesno smaller data.tar.gz data.tar)"
check 'gzip -t tests integrity' "$(gzip -t data.tar.gz && echo ok)"
if have xz; then
    tar -cJf data.tar.xz data
    check 'xz (-J) is smaller than plain tar' "$(yesno smaller data.tar.xz data.tar)"
fi
if have zstd; then
    tar --zstd -cf data.tar.zst data
    check 'zstd (--zstd) is smaller than plain tar' "$(yesno smaller data.tar.zst data.tar)"
    check 'zstd -t tests integrity' "$(zstd -tq data.tar.zst && echo ok)"
fi
check 'tar auto-detects compression when reading' "$(tar -tf data.tar.gz | head -1)"
gzip -k data/logs/app.log
check 'zcat reads a .gz without extracting it' "$(zcat data/logs/app.log.gz | head -1 | cut -c1-30)"
check 'gzip -k keeps the original file' "$(yesno [ -f data/logs/app.log ])"
rm -f data/logs/app.log.gz
if have zip && have unzip; then
    zip -r -q data.zip data
    check 'zip -r then unzip -l lists files' "$(unzip -l data.zip | tail -1 | awk '{ print $2, $3 }')"
    mkdir restore3
    unzip -q data.zip -d restore3
    check 'unzip -d extracts elsewhere' "$(yesno diff -r data restore3/data)"
fi
echo "   rule of thumb: gzip = fast and universal, xz = smallest and slow, zstd = fast and small"
echo ""

# --- PART 3: safe extraction and tar in pipes --------------
echo "== Part 3: safe extraction, and tar as a copy tool =="
tar -cf evil.tar --transform 's,^data/,../,' data/docs/readme.txt 2> /dev/null
unsafe_members() { tar -tf "$1" 2> /dev/null | grep -E '^/|(^|/)\.\.(/|$)'; }
check 'archive with a ../ member is detected' "$(unsafe_members evil.tar | head -1)"
check 'a normal archive has no unsafe member' "$(unsafe_members data.tar | wc -l | tr -d ' ') found"
mkdir copy
tar -cf - data | tar -xf - -C copy
check 'tar | tar copies a tree (keeps names and modes)' "$(yesno diff -r data copy/data)"
check 'tar -cf - | wc -c : size without a file' "$(tar -cf - data | wc -c | tr -d ' ') bytes"
printf 'data/docs/readme.txt\ndata/docs/secret.txt\n' > list.txt
tar -cf fromlist.tar -T list.txt
check 'tar -T FILE archives exactly the listed files' "$(tar -tf fromlist.tar | wc -l | tr -d ' ') files"
echo ""

# --- PART 4: incremental backups with tar ------------------
echo "== Part 4: incremental tar (--listed-incremental) =="
tar --listed-incremental=snap.snar -cf level0.tar data
echo "added later" > data/docs/new.txt
echo "changed" >> data/docs/readme.txt
tar --listed-incremental=snap.snar -cf level1.tar data
check 'level 0 holds everything (files)' "$(tar -tf level0.tar | grep -vc '/$')"
check 'level 1 holds only new and changed files' "$(tar -tf level1.tar | grep -v '/$' | sort | tr '\n' ' ')"
rm -rf data
mkdir inc-restore
tar --listed-incremental=/dev/null -xf level0.tar -C inc-restore
tar --listed-incremental=/dev/null -xf level1.tar -C inc-restore
check 'restore = level 0 then level 1, in order' "$(cat inc-restore/data/docs/new.txt)"
mv inc-restore/data data
echo ""

# --- PART 5: checksums -------------------------------------
echo "== Part 5: sha256sum, manifests, verification =="
check 'sha256 of empty input (known value)' "$(printf '' | sha256sum | cut -c1-16)..."
check 'sha256 of "abc" (known value)' "$(printf 'abc' | sha256sum | cut -c1-16)..."
sha256sum data.tar.gz > data.tar.gz.sha256
check 'checksum file format: hash + two spaces + name' "$(awk '{ print length($1), $2 }' data.tar.gz.sha256)"
check 'sha256sum -c verifies' "$(sha256sum -c data.tar.gz.sha256 2> /dev/null)"
cp data.tar.gz copy.tar.gz
printf 'X' | dd of=copy.tar.gz bs=1 seek=20 conv=notrunc status=none
sed 's/data.tar.gz/copy.tar.gz/' data.tar.gz.sha256 > copy.sha256
check 'one changed byte is detected' "$(sha256sum -c copy.sha256 2> /dev/null || true)"
check 'exit status of a failed check' "$(sha256sum -c --quiet copy.sha256 > /dev/null 2>&1; echo $?)"
find data -type f -print0 | sort -z | xargs -0 sha256sum > MANIFEST.sha256
check 'manifest of a whole tree: lines' "$(wc -l < MANIFEST.sha256 | tr -d ' ')"
check 'verify the tree against the manifest' "$(sha256sum -c --quiet MANIFEST.sha256 && echo all OK)"
echo "tampered" >> data/docs/readme.txt
check 'after editing a file, the check fails for' "$(sha256sum -c MANIFEST.sha256 2> /dev/null | grep -v ': OK' | head -1)"
rm data/docs/secret.txt
check 'a deleted file is reported as' "$(sha256sum -c MANIFEST.sha256 2>&1 | grep -i 'secret' | head -1 | sed 's/^sha256sum: //')"
if have openssl; then
    check 'openssl dgst agrees with sha256sum' "$(yesno [ "$(printf 'abc' | openssl dgst -sha256 | awk '{ print $NF }')" = "$(printf 'abc' | sha256sum | cut -d' ' -f1)" ])"
    check 'HMAC (keyed hash) differs from plain hash' "$(yesno [ "$(printf 'abc' | openssl dgst -sha256 -hmac key | awk '{ print $NF }')" != "$(printf 'abc' | sha256sum | cut -d' ' -f1)" ])"
fi
echo ""

# --- PART 6: encryption ------------------------------------
echo "== Part 6: encryption with a passphrase =="
printf 'demo-passphrase-not-secret\n' > pass.txt
chmod 600 pass.txt
echo "top secret plan" > plain.txt
if have openssl; then
    openssl enc -aes-256-cbc -pbkdf2 -salt -in plain.txt -out plain.enc -pass file:pass.txt 2> /dev/null
    check 'openssl: ciphertext hides the text' "$(grep -c 'top secret' plain.enc) matches"
    openssl enc -d -aes-256-cbc -pbkdf2 -in plain.enc -out plain.dec -pass file:pass.txt 2> /dev/null
    check 'openssl: decrypt gives the original back' "$(yesno cmp -s plain.txt plain.dec)"
    printf 'wrong\n' > wrong.txt
    check 'openssl: a wrong passphrase fails' "$(openssl enc -d -aes-256-cbc -pbkdf2 -in plain.enc -pass file:wrong.txt > /dev/null 2>&1; echo status $?)"
    openssl enc -aes-256-cbc -pbkdf2 -salt -in plain.txt -out plain2.enc -pass file:pass.txt 2> /dev/null
    check 'openssl: same input, different file (random salt)' "$(yesno differs plain.enc plain2.enc)"
fi
if have gpg; then
    export GNUPGHOME="$DEMO/gnupg"
    mkdir -m 700 "$GNUPGHOME"
    gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-file pass.txt \
        --symmetric --cipher-algo AES256 -o plain.gpg plain.txt 2> /dev/null
    check 'gpg --symmetric: file created' "$(yesno [ -s plain.gpg ])"
    check 'gpg: plaintext not visible in the file' "$(grep -c 'top secret' plain.gpg) matches"
    gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-file pass.txt \
        -d -o plain.gpg.dec plain.gpg 2> /dev/null
    check 'gpg: decrypt matches the original' "$(yesno cmp -s plain.txt plain.gpg.dec)"
    check 'gpg: wrong passphrase fails' "$(gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-file wrong.txt -d -o /dev/null plain.gpg > /dev/null 2>&1; echo status $?)"
    gpgconf --kill gpg-agent 2> /dev/null
fi
tar -czf - data | { have openssl && openssl enc -aes-256-cbc -pbkdf2 -salt -pass file:pass.txt -out data.tgz.enc 2> /dev/null; }
if [ -s data.tgz.enc ]; then
    check 'tar | openssl: an encrypted backup in one pipe' "$(bytes data.tgz.enc) bytes"
    check 'decrypt | tar -t reads it back' "$(openssl enc -d -aes-256-cbc -pbkdf2 -pass file:pass.txt -in data.tgz.enc 2> /dev/null | tar -tz | head -1)"
fi
echo "   NEVER put a passphrase on the command line (it shows in ps): use a file, fd, or prompt"
echo ""

# --- PART 7: snapshots with rsync --link-dest --------------
echo "== Part 7: snapshot backups that share unchanged files =="
if have rsync; then
    mkdir -p live backups
    for i in 1 2 3 4 5; do head -c 100000 /dev/zero | tr '\0' "$i" > "live/file$i.dat"; done
    echo "version one" > live/config.txt

    take_snapshot() {           # take_snapshot SRC DEST NAME
        local src=$1 dest=$2 name=$3 prev
        prev=$(ls -1d "$dest"/*/ 2> /dev/null | sort | tail -1)
        if [[ -n $prev ]]; then
            rsync -a --link-dest="$(cd "$prev" && pwd)" "$src"/ "$dest/$name/"
        else
            rsync -a "$src"/ "$dest/$name/"
        fi
    }
    take_snapshot live backups 2026-10-01
    echo "version two (updated, a different size)" > live/config.txt
    echo "brand new" > live/added.txt
    take_snapshot live backups 2026-10-02
    inode() { stat -c %i "$1"; }
    check 'snapshots made' "$(ls backups | tr '\n' ' ')"
    check 'unchanged file shares ONE inode (hard link)' "$(yesno [ "$(inode backups/2026-10-01/file1.dat)" = "$(inode backups/2026-10-02/file1.dat)" ])"
    check 'changed file has its own copy' "$(yesno [ "$(inode backups/2026-10-01/config.txt)" != "$(inode backups/2026-10-02/config.txt)" ])"
    check 'old snapshot still holds the OLD content' "$(cat backups/2026-10-01/config.txt)"
    check 'new snapshot holds the new content' "$(cat backups/2026-10-02/config.txt)"
    check 'files linked more than once' "$(find backups -type f -links +1 | wc -l | tr -d ' ')"
    s1=$(du -sk backups/2026-10-01 | cut -f1)
    both=$(du -sk backups | cut -f1)
    check 'two full-looking snapshots cost less than 2x' "$(yesno [ "$both" -lt $(( s1 * 2 )) ])"
    check 'rsync -ain: a dry run lists what WOULD change' "$(echo 'again' > live/config.txt; rsync -ain live/ backups/2026-10-02/ | grep -c config.txt) change(s)"
    rm -rf backups/2026-10-01
    check 'delete the OLD snapshot: new one is intact' "$(yesno [ -s backups/2026-10-02/file1.dat ])"
    take_snapshot live backups 2026-10-03
    take_snapshot live backups 2026-10-04
    prune() {                   # prune DEST KEEP : keep the newest KEEP snapshots
        ls -1d "$1"/*/ | sort | head -n "-$2" | xargs -r rm -rf
    }
    prune backups 2
    check 'prune keeps the newest 2' "$(ls backups | tr '\n' ' ')"
    mkdir restored
    rsync -a backups/2026-10-04/ restored/
    check 'restore test: restored copy equals the source' "$(yesno diff -r live restored)"
else
    echo "   (rsync is not installed: skipping the snapshot demo)"
fi
echo ""

# --- PART 8: reproducible archives -------------------------
echo "== Part 8: the same input gives the same archive =="
mkdir -p repro/b repro/a
echo one > repro/a/1.txt; echo two > repro/b/2.txt
make_archive() {
    tar --sort=name --mtime='2026-10-01 00:00:00 UTC' --owner=0 --group=0 --numeric-owner \
        -cf - repro | gzip -n
}
a=$(make_archive | sha256sum | cut -c1-16)
sleep 1
touch repro/a/1.txt
b=$(make_archive | sha256sum | cut -c1-16)
check 'two builds (even after touch) have the same hash' "$(yesno [ "$a" = "$b" ])"
c=$(tar -cf - repro | gzip | sha256sum | cut -c1-16)
sleep 1
touch repro/a/1.txt
d=$(tar -cf - repro | gzip | sha256sum | cut -c1-16)
check 'a plain tar | gzip changes with every touch' "$(yesno [ "$c" != "$d" ])"
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
