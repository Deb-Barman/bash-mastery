# Lesson 37 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **2 seconds**. Safe and read-only: it works in `~/bash-practice/lesson37-demo`, starts two short-lived helper processes (a `sleep` and a tiny web server on `127.0.0.1:18737`), and stops both. Linux/WSL only (on macOS it explains that `/proc` is missing and exits). `ss`, `lsof`, `strace`, and `python3` are optional; each part is skipped if its tool is missing.

---

## Why the output shows `yes` and `no` instead of numbers

Memory, PIDs, and load differ on every machine and every second. So the script prints **checks that are true everywhere**, such as "this value is a number", "the parent is this script", "the header is `PID COMMAND`". Each line has the form:

```
   what is being tested        -> result
```

Three tiny helpers keep the script readable: `check` prints the aligned line, `yesno` turns a command's success into `yes`/`no`, and `matches TEXT REGEX` / `in_range N MIN MAX` wrap tests that `[[ ]]` and `(( ))` would otherwise need. (`[[ ... ]]` is shell syntax, not a command, so it cannot be passed as an argument to `yesno`; the helper functions solve that.)

A `cleanup` function with an `EXIT` trap (Lesson 30) kills the helpers and removes the demo folder however the script ends.

---

## Part 1: the machine

`uname -s` prints `Linux`. The other checks: `nproc` is a number, `hostname` is not empty, `id -un` equals `whoami`, and the number of `processor` lines in `/proc/cpuinfo` equals `nproc`.

---

## Part 2: `ps` and `pgrep`

The script starts a helper with the trick

```bash
LESSON37_MARK=visible bash -c 'exec -a lesson37-target sleep 60' &
```

`exec -a NAME` runs `sleep` but **renames argv[0]** to `lesson37-target`, so it is easy to find; the variable in front puts `LESSON37_MARK` into its environment (used in Part 3). `$!` is its PID.

| Check | Result |
|-------|--------|
| `ps -p PID -o comm=` | `sleep` (the real program name) |
| `ps -p PID -o args=` | `lesson37-target 60` (the renamed command line) |
| `ps -p PID -o stat=` | `S`: sleeping |
| its `ppid` is `$$` | yes, started by this script |
| `pgrep -f lesson37-target` | finds exactly that PID |
| `pgrep -c -f 'lesson37-targe[t]'` | `1`; the `[t]` bracket trick stops the pattern from matching the `pgrep` command line itself |
| `ps aux` header | `USER PID %CPU %MEM` |
| `ps -eo pid,comm` header | `PID COMMAND` |
| `ps --ppid $$` | lists the children of this script |
| `--sort=-%mem` and `--forest` | sorting and the tree drawing (`\_`) both work |

---

## Part 3: `/proc`

Everything below is read straight from `/proc/<helper PID>/`:

| File | Check |
|------|-------|
| `cmdline` | `lesson37-target 60`; the arguments are NUL-separated, so `tr '\0' ' '` makes it readable |
| `status` | `Name: sleep State: S (sleeping)` |
| `cwd` | a symlink to this folder, compared with `$PWD`: yes |
| `exe` | `sleep`: the real program, even though `argv[0]` was renamed |
| `environ` | contains `LESSON37_MARK=visible` |
| `fd/` | at least three entries (stdin, stdout, stderr) |

System files: `/proc/loadavg` has 5 fields, `/proc/uptime` starts with seconds as `N.NN`, `/proc/meminfo` has `MemTotal ... kB`, and `/proc/$$/comm` says `bash`.

---

## Part 4: memory

`free -m` prints `total used free shared buff/cache available`. The function

```bash
mem_used_pct() {
    awk '/^MemTotal/ { t = $2 } /^MemAvailable/ { a = $2 } END { printf "%d", (t - a) * 100 / t }' /proc/meminfo
}
```

computes "percent in use" from **MemAvailable**, the honest number (it counts the reclaimable cache as available). The check confirms the result is between 0 and 100. The last check proves that `ps -eo rss --sort=-rss` puts a number in the first row.

---

## Part 5: `df` and `du`

- `df -P .` always prints a fixed header (`Filesystem 1024-blocks Used Available Capacity Mounted on`); the use% is read with `awk 'NR == 2 { gsub("%", "", $5); print $5 }'` and checked to be a number
- `df -i` shows the **inode** columns
- the script creates `tree/small/one.bin` (1 MiB) and `tree/big/two.bin` (2 MiB):
  - `du -sk tree` is between 3072 and 3200 KiB (3 MiB of data plus folder overhead), `du -sh tree` shows `3.1M`
  - `du --max-depth=1` lists `tree`, `tree/big`, `tree/small` biggest first (sorted with `sort -rn`)
  - `du -ak | sort -rn | head -2` finds the largest entries: the folder `tree`, then `tree/big`
  - `du -sb` gives the exact `2097152` bytes

---

## Part 6: ports

If `python3` is available and port `18737` is free (tested with `/dev/tcp`), the script starts `python3 -m http.server 18737 --bind 127.0.0.1` in the background, waits until the port opens (a loop that polls every 0.1 s, with a limit), and shows:

| Tool | Result |
|------|--------|
| bash `/dev/tcp` | the port is open |
| `ss -ltn "sport = :18737"` | exactly one `LISTEN` line |
| `ss -ltnp` | the owner is `python3` |
| `lsof -nP -iTCP:18737 -sTCP:LISTEN` | the command column says `python3` |

Then it stops the server and confirms the port is **closed** again.

---

## Part 7: file descriptors

`ls /proc/$$/fd | wc -l` counts the shell's open descriptors. After `exec 9< /etc/hostname` the count goes up by one (`5 -> 6`), and `readlink /proc/$$/fd/9` shows `/etc/hostname`. `exec 9<&-` closes it again. `lsof -p $$` prints its header `COMMAND PID USER FD ...`.

---

## Part 8: limits

- `ulimit -n` is a number; the **hard** limit (`-Hn`) is at least the **soft** one (`-Sn`)
- `( ulimit -n 64; ulimit -n )` prints `64`, and **outside** the subshell the limit is unchanged
- a child shell with `ulimit -n 20` tries to open 40 files with `command exec {fd}< file`; the loop **fails before reaching 40**. (`command` makes a failing `exec` return an error instead of ending the shell)
- `/proc/PID/limits` has a `Max open files` row; `getconf PAGESIZE` is `4096` on typical systems; `getconf ARG_MAX` is large

---

## Part 9: load

`uptime` shows `load average`; `/proc/loadavg` divided by `nproc` gives load per core; `vmstat 1 2 | tail -1 | wc -w` counts the columns (18 on this kernel; it may differ on yours); `top -b -n1` starts with the word `top`.

---

## Part 10: `strace`

If `strace` exists and works here (containers sometimes forbid tracing, and the script tests that with `strace -o /dev/null true`):

- `strace -f -e trace=openat -o trace.out cat /etc/hostname` records the files `cat` opens; the script confirms there are `openat` lines and that `/etc/hostname` appears in them
- `strace -c` writes a summary table whose first line starts with `% time`

---

## Part 11: the health check

The script writes `healthcheck.sh` with a here-doc and runs it. Features to notice:

- **thresholds from the environment with defaults:** `DISK_MAX=${DISK_MAX:-90}`
- one function, `report OK|WARN message`, prints `[OK  ]` or `[WARN]` and sets `status=1` on any warning
- checks: disk use of `/` (from `df -P`), memory (from `/proc/meminfo`), load per core (`awk` does the decimal comparison and its **exit status** feeds `if`), and zombie count (`ps -eo stat= | grep -c '^Z'`)
- the final line `exit "$status"` makes the script usable by cron, CI, and `if`

The demo runs it twice. With the defaults, every check passes and the exit status is `0`. With `DISK_MAX=0 MEM_MAX=0` the disk and memory lines turn into `[WARN]` and the exit status becomes `1`. The `mask` function replaces the actual numbers with `NN%`, `N.NN`, and `N`, so the output looks the same on every machine.

---

## 🧪 Experiments

1. Run `ps -ef --forest | head -20` in your terminal and find your shell in the tree.
2. Start `sleep 300 &`, then read its `cmdline`, `status`, and `fd` in `/proc`, and kill it.
3. Make `healthcheck.sh` also check that **port 22 or 80 is listening** (use `ss -ltn`).
4. Add a check that fails if more than 5 processes are in state `D`.
5. Create a file with `dd if=/dev/zero of=big bs=1M count=200`, hold it open with `exec 8< big`, delete it, and find it with `lsof +L1`.
6. Use `ulimit -n 16` in a subshell and run a loop that opens files until it fails.
7. Add a `--json` option to the health check that prints the results with `jq -n` (Lesson 34).
8. 🐍 Write the same checks with `psutil` in Python and compare the code length.

---

## ✅ New words in this file

`ps -eo -p -o stat= --sort --forest --ppid` · `pgrep -f -x -c` · `exec -a` · `/proc/PID/{cmdline,status,cwd,exe,environ,fd,limits}` · `/proc/{loadavg,uptime,meminfo,cpuinfo}` · `free -m -h` · `df -P -i -h` · `du -sk -sh -sb --max-depth -ak` · `ss -ltn -ltnp` · `lsof -i -p +L1` · `/dev/tcp` · `ulimit -n -Hn -Sn` · `getconf` · `uptime` `vmstat` `top -b -n1` · `strace -f -e trace= -c -o` · `command exec` · `readlink`
