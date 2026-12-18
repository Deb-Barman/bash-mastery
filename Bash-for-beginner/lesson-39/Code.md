# Lesson 39 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **4 seconds**. Safe: everything happens in `~/bash-practice/lesson39-demo`, deleted at the end. The passphrase in the script is a demo value stored in the demo folder. Needs `tar`, `gzip`, `sha256sum`; the optional tools (`xz`, `zstd`, `zip`, `gpg`, `openssl`, `rsync`) are each checked, and their part is skipped if the tool is missing.

Because sizes, hashes and inode numbers differ on every machine, each line prints a **property** (`yes`, a count, a known value) in the same `what -> result` layout as Lesson 37. Helpers: `check`, `yesno` (turns a command's success into `yes`/`no` and silences its output), `bytes FILE`, `smaller A B`, and `differs A B`.

Sample data (`data/`): a 200-line repetitive log, a small text file, a file with a **space** in its folder and file name, 20 000 zero bytes, and a "secret" file.

---

## Part 1: tar basics

| Line | Result |
|------|--------|
| `tar -cf data.tar data` | created (about 40 KB; tar pads to 512-byte blocks) |
| `tar -tf` | lists `data/`, `data/docs/`, `data/docs/readme.txt` ... |
| count of files | `5` (directories are excluded by `grep -v '/$'`) |
| `tar -xf ... -C restore1` | the restored copy matches: `diff -r` says `yes` |
| `tar -cf part.tar data/docs` | only one sub-folder (4 entries) |
| `--exclude='*.bin' --exclude='logs'` | `0` matches: both are gone |
| `--strip-components=1` | the top `data/` folder is removed: `docs logs my notes` |
| extracting one named member | `hello` |

---

## Part 2: compression

Gzip, xz and zstd archives are all **smaller than the plain tar** (the data is repetitive text and zeros). `gzip -t` and `zstd -tq` report `ok`. `tar -tf data.tar.gz` works without `-z`: **tar detects the compression when reading**. `zcat` shows the first log line without extracting; `gzip -k` keeps the original. `zip -r -q` and `unzip -l` list nine entries (files and folders), and `unzip -d` restores an identical tree.

---

## Part 3: safe extraction and tar as a copy tool

- The script builds an archive whose member is named `../docs/readme.txt` using `--transform` (GNU tar even warns `Removing leading '../'`). The function `unsafe_members` lists member names that start with `/` or contain a `../` component: it finds the bad one in `evil.tar` and **nothing** in `data.tar`
- `tar -cf - data | tar -xf - -C copy` copies a tree through a pipe; `diff -r` confirms it is identical; `tar -cf - | wc -c` measures an archive without writing a file
- `tar -T list.txt` archives exactly the two files named in the list

---

## Part 4: incremental backups

```bash
tar --listed-incremental=snap.snar -cf level0.tar data     # full
...add one file, change another...
tar --listed-incremental=snap.snar -cf level1.tar data     # only the changes
```

`level0.tar` has 5 files. `level1.tar` has just **`new.txt` and `readme.txt`**. The script deletes `data`, restores `level0` and then `level1` into `inc-restore` (with `--listed-incremental=/dev/null`, which tells tar "this is an incremental restore"), and finds the later file `new.txt`. Order matters.

---

## Part 5: checksums

| Check | Result |
|-------|--------|
| sha256 of nothing | `e3b0c44298fc1c14...` (the well-known empty-input hash) |
| sha256 of `abc` | `ba7816bf8f01cfea...` (the standard test vector) |
| checksum file layout | `64 data.tar.gz`: a 64-character hash, then the name |
| `sha256sum -c` | `data.tar.gz: OK` |
| flip **one byte** with `dd ... conv=notrunc` and check a copy | `copy.tar.gz: FAILED`, exit status `1` |
| manifest of the tree | `6` lines (the five files plus the new one) |
| verify against the manifest | `all OK` |
| after appending to `readme.txt` | `data/docs/readme.txt: FAILED` |
| after deleting `secret.txt` | `data/docs/secret.txt: No such file or directory` |
| `openssl dgst -sha256` | the same hash as `sha256sum` |
| HMAC with a key | a **different** hash: a keyed hash cannot be forged without the key |

The manifest is built with `find ... -print0 | sort -z | xargs -0 sha256sum`: NUL-separated (safe for the file with a space in its name) and sorted (stable order).

---

## Part 6: encryption

The passphrase lives in `pass.txt` (mode `600`) and is given as `-pass file:pass.txt`.

| Test | Result |
|------|--------|
| `openssl enc -aes-256-cbc -pbkdf2 -salt` | the plain text `top secret` appears in the file **0** times |
| decrypt | identical to the original (`cmp -s`) |
| wrong passphrase | fails with status `1` |
| encrypt the same input twice | **different bytes** each time: a random salt |
| `gpg --symmetric --cipher-algo AES256` | uses a private `GNUPGHOME` in the demo folder, `--pinentry-mode loopback --passphrase-file` for no prompt; the file exists, hides the text, decrypts correctly, and a wrong passphrase gives status `2` |
| `tar -czf - data \| openssl enc ... -out data.tgz.enc` | an **encrypted backup in one pipe**; decrypting into `tar -tz` lists `data/` |

`gpgconf --kill gpg-agent` stops the background agent that gpg starts, so no process is left behind.

---

## Part 7: snapshots

`live/` holds five 100 KB files and `config.txt`. `take_snapshot` finds the newest previous snapshot with `ls -1d`, converts it to an **absolute path** with `cd ... && pwd`, and passes it to `--link-dest`.

1. snapshot `2026-10-01` (the first, a plain copy)
2. change `config.txt` to a **different length** and add `added.txt`, then snapshot `2026-10-02`

| Check | Result |
|-------|--------|
| unchanged `file1.dat` | the **same inode** in both snapshots: one copy on disk |
| changed `config.txt` | a **different inode**: its own copy |
| old snapshot content | `version one` |
| new snapshot content | `version two (updated, a different size)` |
| files linked more than once | 12 (the unchanged files, counted once per link) |
| two snapshots cost less than twice one | `yes` (from `du -sk`) |
| `rsync -ain` | a dry run reports that `config.txt` **would** change |
| delete the **old** snapshot | the new one is intact: data lives while any name remains |
| `prune backups 2` with four snapshots | only the newest two remain |
| `rsync -a` restore, then `diff -r live restored` | `yes`: **the restore test passes** |

**Why the config text has a different length:** rsync decides "changed" using **size and modification time**. A first version of the script changed `version one` to `version two`, which has the **same size** and was written in the **same second**, so rsync saw no change and kept the old content. That is a real rsync behavior (use `-c` to compare checksums when it matters), and the script now avoids it so the demo is clear.

---

## Part 8: reproducible archives

`make_archive` uses `--sort=name --mtime=... --owner=0 --group=0 --numeric-owner` and `gzip -n`. The script builds the archive, waits one second, `touch`es a file, builds again: **same hash** (`yes`). The plain `tar | gzip` pipeline, in contrast, changes with the `touch` (`yes` for "differs").

---

## 🧪 Experiments

1. Compare the sizes of `.tar.gz`, `.tar.xz`, and `.tar.zst` for a real folder, and time each with `time`.
2. Make a manifest of a folder, copy the folder with `cp -r`, and verify the copy with `sha256sum -c`.
3. Break `data.tar.gz` by truncating it (`head -c 100`), then run `gzip -t` and `tar -tzf` on it.
4. Run `take_snapshot` three times and use `du -sh backups/*` to see which snapshot "pays" for the shared files.
5. Change `config.txt` in the original script back to **the same length** and see rsync miss it, then add `-c`.
6. Write `verify_backup.sh` that restores the newest snapshot to a temp folder, runs `diff -r`, and exits non-zero on a mismatch.
7. Encrypt a file with `age -p` (if installed) and compare with the `openssl` steps.
8. 🐍 Write a Python version of the manifest (`hashlib`, `os.walk`) and compare it with the shell pipeline.

---

## ✅ New words in this file

`tar -c -t -x -f -C -z -J --zstd --exclude -T --strip-components --transform --listed-incremental --sort --mtime --owner --group --numeric-owner` · `gzip -k -t -n -9` `zcat` · `xz -T0` · `zstd -t -19` · `zip -r` `unzip -l -d` · `sha256sum -c --quiet --ignore-missing` · `b2sum` `sha512sum` · `openssl dgst -hmac` · `openssl enc -aes-256-cbc -pbkdf2 -salt -pass file:` · `gpg --symmetric --batch --pinentry-mode loopback --passphrase-file` `gpgconf --kill gpg-agent` · `rsync -a --link-dest -n -i -c --delete` · `stat -c %i` · `find -links +1` · `head -n -N` · `dd conv=notrunc`
