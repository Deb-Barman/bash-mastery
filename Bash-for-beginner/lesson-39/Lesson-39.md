# Lesson 39 — Archives, Checksums, Encryption & Snapshots

**Level 9 · Systems & DevOps · Time: ~90 minutes**

---

## 🎯 What you will learn

- **`tar`**: create, list, extract, exclude, pipe, and make **incremental** archives
- Compression: `gzip`, `xz`, `zstd`, `zip`, and how to choose
- **Safe extraction** (paths like `../` and absolute names)
- **Checksums** (`sha256sum`) and **manifests** to prove data is intact
- **Encryption** with a passphrase: `gpg --symmetric` and `openssl enc`
- **Snapshot backups** with `rsync --link-dest` (hard links), retention, and **restore tests**
- **Reproducible** archives (same input, same bytes)

> A backup you have never **restored** is only a hope. This lesson builds the habit: *create, verify, restore, compare*.

---

## 1. `tar`: bundling files

`tar` joins many files into **one** file (an "archive" or "tarball"), keeping names, folders, permissions, owners, and times. It does not compress by itself; compression is added with a flag.

```bash
tar -cf backup.tar data                    # c = create, f = file name
tar -tf backup.tar                         # t = list contents (no extraction)
tar -xf backup.tar                         # x = extract here
tar -xf backup.tar -C /tmp/restore         # -C = go to this folder first
tar -xf backup.tar data/docs/readme.txt    # extract ONE member
tar -xf backup.tar --strip-components=1    # drop the top folder: data/docs/x → docs/x
tar -cf b.tar --exclude='*.tmp' --exclude='node_modules' project
tar -cf b.tar -T list.txt                  # archive exactly the files named in list.txt
tar -cvf b.tar data                        # v = verbose (print every file)
tar -tvf b.tar                             # list with sizes, owners, dates
```

Remember **`c`reate, `t`est/list, `x`tract** and always put `f` **last** in a cluster (`-cf name`, never `-fc name`).

> 🐍 **Python bridge:** `tarfile.open('b.tar', 'w')`, `.add('data')`, `.getnames()`, `.extractall(path)`. Python's `shutil.make_archive` is a one-line version.

---

## 2. Compression

| Tool | tar flag | Extension | Speed | Size | Notes |
|------|----------|-----------|-------|------|-------|
| **gzip** | `-z` | `.tar.gz` `.tgz` | fast | medium | everywhere; the safe default |
| **bzip2** | `-j` | `.tar.bz2` | slow | smaller | rarely needed now |
| **xz** | `-J` | `.tar.xz` | **slowest** | **smallest** | great for archives you create once and download often |
| **zstd** | `--zstd` | `.tar.zst` | **very fast** | small | the modern best all-round choice; `-T0` uses all cores |
| **zip** | (separate tool) | `.zip` | medium | medium | the format Windows/macOS users can open |

```bash
tar -czf a.tar.gz dir          tar -xzf a.tar.gz         # gzip
tar -cJf a.tar.xz dir          tar --zstd -cf a.tar.zst dir
tar -tf a.tar.gz               # tar detects the compression when READING; -z is only needed to create
gzip -k file                   # compress but KEEP the original      gzip -9 = best, -1 = fastest
gzip -dc file.gz | head        # decompress to the screen (same as zcat)
xz -T0 -9 file                 # all cores, best ratio
zstd -19 -T0 file              # strong compression, still fast
gzip -t f.gz   xz -t f.xz   zstd -t f.zst      # TEST integrity
zip -r -q out.zip dir          unzip -l out.zip          unzip -q out.zip -d target
```

Already-compressed data (JPEG, MP4, ZIP, PDF) will not shrink further; compressing it only wastes time.

**Streaming:** `tar -cf - dir | tar -xf - -C /other` copies a tree **without** a temporary file and keeps permissions; `tar -czf - dir | ssh host 'cat > backup.tgz'` backs up over the network; `ssh host 'tar -czf - /etc' > etc.tgz` pulls one.

---

## 3. Extracting safely

An archive from someone else can contain **absolute paths** (`/etc/passwd`) or **parent paths** (`../../.bashrc`). GNU `tar` removes leading `/` and `../` by default (you see `Removing leading ...`), but you should still **look before you extract**:

```bash
tar -tf unknown.tar | head -20                              # what is inside?
tar -tf unknown.tar | grep -E '^/|(^|/)\.\.(/|$)' && echo "UNSAFE members"
mkdir /tmp/inspect && tar -xf unknown.tar -C /tmp/inspect   # extract into an empty, throw-away folder
```

Other good habits:

- Extract as a **normal user**, never as root, unless you must restore ownership (`-p`, `--same-owner`).
- Never use `-P` (keep absolute names) with archives you did not create.
- Beware of **symlinks** and device files inside archives.
- `tar -x --no-overwrite-dir --keep-old-files` avoids clobbering existing files.
- For `zip`: `unzip -l` first; modern `unzip` refuses `../`, but check anyway.

---

## 4. Incremental backups with `tar`

GNU `tar` can store **only what changed** since the last run, using a "snapshot file" that remembers the state:

```bash
tar --listed-incremental=snap.snar -cf level0.tar data      # first run: FULL backup (level 0)
# ... files change ...
tar --listed-incremental=snap.snar -cf level1.tar data      # only new/changed files (and deletions are recorded)
```

**Restore in order**, level 0 first, then each later level, using `/dev/null` as the snapshot file:

```bash
tar --listed-incremental=/dev/null -xf level0.tar -C restore
tar --listed-incremental=/dev/null -xf level1.tar -C restore
```

This saves space and time but makes a restore depend on a **chain** of files: lose one and the chain breaks. For most people the hard-link snapshots in section 7 are simpler and more robust.

---

## 5. Checksums: proving data is intact

A **hash** (checksum) is a short fingerprint of the content: change one byte and it changes completely. Use **SHA-256** (`sha256sum`). MD5 and SHA-1 are broken against deliberate tampering (fine only for catching accidental corruption).

```bash
sha256sum file                       # <64 hex characters>  file
sha256sum file > file.sha256         # save it
sha256sum -c file.sha256             # verify: "file: OK" or "FAILED" (exit status 1 on failure)
sha256sum -c --quiet file.sha256     # print only failures
sha256sum -c --ignore-missing sums   # skip files that are not present
printf 'abc' | sha256sum             # hash from stdin; ba7816bf8f01cfea...
openssl dgst -sha256 file            # the same hash with openssl; add -hmac KEY for a KEYED hash (HMAC)
b2sum file   sha512sum file          # other algorithms
```

A **manifest** covers a whole tree:

```bash
find data -type f -print0 | sort -z | xargs -0 sha256sum > MANIFEST.sha256
sha256sum -c --quiet MANIFEST.sha256 && echo "all files intact"
```

`sort -z` makes the order stable. After the check, a changed file shows `FAILED` and a deleted one shows `No such file or directory`.

Use checksums to verify: **downloads** (compare with the publisher's hash, obtained over a trusted channel), **backups** after copying, **transfers** between machines, and **"did this file change?"** questions. A checksum proves *integrity*, not *authenticity*: for authenticity use signatures (`gpg --verify`, `minisign`, `cosign`).

> 🐍 **Python bridge:** `hashlib.sha256(open(f,'rb').read()).hexdigest()` (or chunked reads for big files). The manifest idea is a `{path: digest}` dict.

---

## 6. Encryption with a passphrase

For a backup you want **only you** to read. Two common tools:

```bash
# gpg (symmetric = one passphrase, no keys needed)
gpg --symmetric --cipher-algo AES256 -o secret.gpg secret.txt          # prompts for a passphrase
gpg -d -o secret.txt secret.gpg                                        # decrypt

# openssl enc
openssl enc -aes-256-cbc -pbkdf2 -salt -in secret.txt -out secret.enc          # prompts
openssl enc -d -aes-256-cbc -pbkdf2 -in secret.enc -out secret.txt
```

In a **script** the passphrase must come from somewhere that is **not the command line**: a file with mode `600`, a file descriptor, or an environment variable you immediately unset.

```bash
openssl enc -aes-256-cbc -pbkdf2 -salt -pass file:pass.txt -in in -out out
gpg --batch --yes --pinentry-mode loopback --passphrase-file pass.txt --symmetric -o out in
```

Anything on the command line (`-pass pass:SECRET`, `--passphrase SECRET`) is visible to every user through `ps` and ends up in shell history.

An **encrypted backup in one pipeline**:

```bash
tar -czf - data | openssl enc -aes-256-cbc -pbkdf2 -salt -pass file:pass.txt -out data.tgz.enc
openssl enc -d -aes-256-cbc -pbkdf2 -pass file:pass.txt -in data.tgz.enc | tar -tz       # list
```

Facts to know:

- `-pbkdf2` makes the passphrase → key step strong (use it with `openssl enc`).
- A random **salt** means encrypting the same file twice gives different bytes.
- A **wrong passphrase** fails with a non-zero status (not always with a helpful message).
- **There is no recovery** if you lose the passphrase.
- `openssl enc` (CBC) does **not authenticate**: tampering may go unnoticed. `gpg` and the modern tool **`age`** (`age -p`, or `age -r PUBLIC_KEY`) include integrity checks and are better for serious use. Also keep the **checksum** of the encrypted file.
- For team or automated use prefer **public-key** encryption (`gpg -e -r key` or `age -r`), so no shared passphrase is needed on the backup server.

---

## 7. Snapshot backups with `rsync --link-dest`

`rsync` copies only what changed. With **`--link-dest`** it builds a new dated folder that looks like a **full copy** but **hard-links** every unchanged file to the previous snapshot. Each snapshot is complete and browsable, yet costs only the space of the changes.

```bash
rsync -a --link-dest=/backups/2026-10-01 /data/ /backups/2026-10-02/
```

| Option | Meaning |
|--------|---------|
| `-a` | archive: recursive, keeps permissions, times, symlinks, owner |
| `--link-dest=DIR` | hard-link unchanged files from `DIR` (use an **absolute** path) |
| `-n` (`--dry-run`) with `-i` | show what **would** be copied, change nothing |
| `--delete` | remove files from the destination that vanished from the source |
| `--exclude='*.tmp'` | skip patterns |
| `-c` | decide by **checksum** instead of size+time (slow, thorough) |
| `-z` | compress during network transfer |
| `-e ssh` | use SSH (`rsync -a src/ user@host:/path/`) |
| `--info=progress2` | overall progress |

A **trailing slash** matters: `rsync -a src/ dest/` copies the **contents** of `src` into `dest`; `rsync -a src dest/` creates `dest/src`.

```bash
take_snapshot() {                       # take_snapshot SRC DEST NAME
    local src=$1 dest=$2 name=$3 prev
    mkdir -p "$dest"
    prev=$(ls -1d "$dest"/*/ 2> /dev/null | sort | tail -1)
    if [[ -n $prev ]]; then
        rsync -a --link-dest="$(cd "$prev" && pwd)" "$src"/ "$dest/$name/"
    else
        rsync -a "$src"/ "$dest/$name/"
    fi
}
take_snapshot /data /backups "$(date +%F-%H%M)"
```

**How hard links make this work:** a file's data lives in one **inode**; a name is just a pointer. Two snapshots can point to the same inode, so unchanged files take space **once**, and deleting an old snapshot only removes its names (the data stays while any name remains). That is why you can delete the oldest snapshot safely.

**Retention** (keep the newest N):

```bash
prune() { ls -1d "$1"/*/ | sort | head -n "-$2" | xargs -r rm -rf; }      # GNU head -n -N
prune /backups 7
```

Checks: `stat -c %i file` shows the inode (equal inodes = shared data), `find backups -type f -links +1` lists hard-linked files, `du -sh backups/*` counts a hard-linked file only for the **first** snapshot it meets.

**Limits:** hard links work only **within one file system** (not across a network share that lacks them, and not on exFAT/FAT drives). **rsync decides "changed" by size and modification time**, so an edit that keeps the same size **and** time can be missed; use `-c` if that matters. A snapshot on the **same disk** does not protect against disk failure: also keep a copy elsewhere (the "3-2-1" rule: 3 copies, 2 kinds of media, 1 off-site).

### The restore test

```bash
rsync -a /backups/2026-10-04/ /tmp/restore-test/
diff -r /data /tmp/restore-test && echo "restore verified"
```

Automate it (cron / systemd timer) and alert on failure.

---

## 8. Reproducible archives

By default, tarring the same files twice gives **different bytes**: file order, modification times, owners, and gzip's own timestamp all change. For builds and for checksums you want **identical** output:

```bash
tar --sort=name --mtime='2026-10-01 00:00:00 UTC' --owner=0 --group=0 --numeric-owner -cf - dir | gzip -n > dir.tar.gz
```

`--sort=name` fixes the order, `--mtime` and `--owner/--group` remove machine-specific data, and `gzip -n` leaves out the name and time inside the gzip header. Two runs (even after `touch`) now give the **same SHA-256**, which lets you verify a release byte for byte.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `tar -fc name` | `f` takes the next word | `-cf name` (f last) |
| `tar -czf out.tar.gz .` inside the target folder | the archive includes itself | write it elsewhere, or `--exclude` |
| extracting unknown archives into `/` or a real folder | overwrites files | list first, extract into an empty temp folder |
| absolute paths in the archive (`-P`) | restores to the original location | omit `-P` |
| forgetting the trailing `/` in `rsync src dest` | extra nested folder | `src/` |
| `rsync --delete` with a wrong source | wipes the destination | `-n` dry run first |
| `--link-dest` with a **relative** path | links are not created (or wrong) | absolute path |
| rsync skips a changed file | same size and time | `-c`, or `--checksum` for critical data |
| snapshots on one disk only | disk dies, all copies die | add an off-site copy |
| `md5sum` for security | collisions are possible | `sha256sum` |
| comparing a hash by eye | mistakes | `sha256sum -c` |
| checksum file created with a path, verified from another folder | `No such file` | `cd` to the same base, or use relative names |
| passphrase on the command line | visible in `ps`, history | file `600`, fd, or prompt |
| `openssl enc` without `-pbkdf2` | weak key derivation, warning | add `-pbkdf2` |
| encrypting, then losing the passphrase | data lost for good | store it in a password manager |
| never testing restore | a corrupt backup is discovered during the disaster | restore test + `diff -r` on a schedule |
| `gzip file` removes the original | surprise | `gzip -k` |
| `tar` of live databases | inconsistent files | dump first (`pg_dump`, `mysqldump`) or snapshot the volume |
| `zip` loses Unix permissions and owners | restored files lack the execute bit | use `tar` for Unix to Unix |
| different tar versions (GNU vs BSD) | some flags missing (`--sort`, `--listed-incremental`) | `gtar` on macOS |

---

## ✅ Summary

- `tar -cf / -tf / -xf`, `-C`, `--exclude`, `-T`, `--strip-components`; compression flags `-z -J --zstd`; **list before extracting** unknown archives
- gzip = universal, xz = smallest, zstd = fast and small, zip = for Windows/macOS users; test with `gzip -t`, `xz -t`, `zstd -t`
- `tar -cf - dir | tar -xf - -C dest` copies trees; `--listed-incremental` makes chained incremental backups
- `sha256sum` + `-c` verify files; a **manifest** (`find ... -print0 | sort -z | xargs -0 sha256sum`) verifies a tree; checksums prove integrity, not authenticity
- Encrypt with `gpg --symmetric` or `openssl enc -pbkdf2`; give passphrases through **files**, never arguments; prefer `age`/`gpg` for authenticated encryption
- **`rsync -a --link-dest=PREV src/ dest/NAME/`** gives dated, browsable, space-efficient snapshots; prune with `head -n -N`; **always run a restore test**
- Reproducible archives: `--sort=name --mtime=... --owner=0 --group=0 --numeric-owner` + `gzip -n`

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
