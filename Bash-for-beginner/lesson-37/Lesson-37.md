# Lesson 37 — System Inspection

**Level 9 · Systems & DevOps · Time: ~85 minutes**

---

## 🎯 What you will learn

- **Processes**: `ps`, `pgrep`, `pkill`, `top`, process states, parents and trees
- **`/proc`**: the kernel's live view of every process and of the machine
- **Memory**: `free`, `/proc/meminfo`, and what "available" really means
- **Disk**: `df`, `du`, inodes, and finding what fills a disk
- **Ports and files**: `ss`, `lsof`, file descriptors
- **Limits**: `ulimit`, `/proc/PID/limits`, `getconf`
- **Load and CPU**: load average, `uptime`, `vmstat`
- `strace`: watching system calls
- A small **health-check script** that returns exit codes

> When a server misbehaves, the questions are always the same: *what is running, what is it using, what is it talking to, and what is full?* These tools answer them in seconds.

> **Platform note:** this lesson is **Linux** (and WSL). macOS has no `/proc` or `free`; use `ps`, `top`, `vm_stat`, `lsof`, `netstat`, `df`, `du` there. All commands here are read-only and safe.

---

## 1. Processes: `ps`, `pgrep`, `top`

```bash
ps aux                        # every process, BSD style (USER PID %CPU %MEM VSZ RSS TTY STAT START TIME COMMAND)
ps -ef                        # every process, UNIX style (UID PID PPID ...)
ps -ef --forest               # as a tree (parent → children)
ps -p 1234 -o pid,ppid,stat,%cpu,%mem,etime,args     # chosen columns for one process
ps -eo pid,%mem,comm --sort=-%mem | head              # biggest memory users
ps --ppid $$ -o pid,comm                              # children of this shell
pgrep -f 'my-app.py'          # PIDs whose full command line matches
pgrep -x nginx                # exact process NAME
pgrep -c -f pattern           # just count
pkill -TERM -f pattern        # signal them (Lesson 30)
top -b -n1 | head -15         # one snapshot of top, scriptable (-b batch mode)
```

Use `-o` with a trailing `=` to print **values only**, without the header: `ps -p "$pid" -o stat=`. That is what you want in a script.

| `STAT` letter | Meaning |
|---------------|---------|
| `R` | running or runnable |
| `S` | sleeping (waiting for something), the normal state |
| `D` | **uninterruptible** sleep, usually waiting for disk or network; cannot be killed |
| `T` | stopped (Ctrl+Z or `SIGSTOP`) |
| `Z` | **zombie**: finished, but the parent has not collected its exit status |
| `+` `s` `l` `<` `N` | foreground, session leader, multi-threaded, high / low priority |

Important columns: **`PID`**, **`PPID`** (parent), **`%CPU`**, **`%MEM`**, **`RSS`** (real memory in KiB), **`VSZ`** (virtual size, often misleadingly large), **`ETIME`** (running time).

Tip: `pgrep -f pattern` also matches **itself and your own shell** if the pattern appears in their command line. Use the bracket trick `pgrep -f 'my-ap[p]'` or `pgrep -x`. And `exec -a NAME cmd` starts a process under a chosen name, which makes demo and test processes easy to find.

> 🐍 **Python bridge:** `psutil.process_iter(['pid','name','memory_info'])` gives the same information as `ps`; `psutil.Process(pid).status()` is the `STAT` column; `psutil.pids()` is `ls /proc | grep '^[0-9]'`.

---

## 2. `/proc`: the kernel as a file system

On Linux, `/proc` contains **files that are really live kernel data**. Reading them costs nothing and needs no special tool. Each running process `PID` has a folder `/proc/PID/`:

| Path | Contains |
|------|----------|
| `/proc/PID/cmdline` | the command line, arguments separated by **NUL** (`tr '\0' ' '`) |
| `/proc/PID/status` | name, state, `PPid`, `Uid`, memory (`VmRSS`), threads |
| `/proc/PID/cwd` | symlink to its **current directory** |
| `/proc/PID/exe` | symlink to its **program file** |
| `/proc/PID/environ` | its environment, NUL-separated (`tr '\0' '\n'`); readable only by you or root |
| `/proc/PID/fd/` | one symlink per **open file** (`0 1 2` = stdin, stdout, stderr) |
| `/proc/PID/limits` | its resource limits |
| `/proc/PID/io` | bytes read and written |
| `/proc/PID/maps` `smaps` | memory map |
| `/proc/self/` | the process that is reading it (your own shell or command) |
| `/proc/$$/` | the current shell |

System-wide files:

| File | Contains |
|------|----------|
| `/proc/loadavg` | `0.42 0.30 0.25 1/75 157`: load over 1, 5, 15 minutes, running/total tasks, last PID |
| `/proc/uptime` | seconds since boot, and idle seconds |
| `/proc/meminfo` | all memory numbers in kB (`MemTotal`, `MemAvailable`, `Buffers`, `Cached`, `SwapTotal`) |
| `/proc/cpuinfo` | one block per CPU (`grep -c ^processor`) |
| `/proc/stat` `/proc/vmstat` | raw CPU and virtual-memory counters |
| `/proc/mounts` `/proc/net/*` | mounts, network tables |
| `/proc/sys/...` | **tunable** kernel settings (`sysctl`) |

Examples:

```bash
tr '\0' ' ' < /proc/1234/cmdline; echo        # what is PID 1234 really running?
readlink /proc/1234/cwd                       # where is it working?
ls -l /proc/1234/fd                           # what has it open?
tr '\0' '\n' < /proc/1234/environ | grep -i token    # careful: may show secrets
awk '/MemAvailable/ { print $2 / 1024 " MiB" }' /proc/meminfo
```

> `/proc` is the reason Bash scripts can monitor a machine **without installing anything**.

---

## 3. Memory

```bash
free -h                  # human sizes: total used free shared buff/cache available
free -m                  # in MiB
awk '/^MemTotal/ {t=$2} /^MemAvailable/ {a=$2} END { printf "%d%% used\n", (t-a)*100/t }' /proc/meminfo
```

The key column is **`available`**, not `free`. Linux uses spare RAM as a **cache** (`buff/cache`) and gives it back instantly when programs need it, so "free" is always small on a healthy machine. `available` estimates how much programs can really get without swapping.

| Sign | Meaning |
|------|---------|
| high `used`, high `available` | fine: mostly cache |
| low `available`, swap in use and growing | **memory pressure** |
| processes disappearing with exit status `137` | the **OOM killer** stopped them (check `dmesg \| grep -i oom`) |
| one process with huge `RSS` | a leak, or a legitimately big program |

`ps -eo pid,rss,comm --sort=-rss | head` shows who uses the most real memory (`RSS` in KiB).

---

## 4. Disk: `df` and `du`

```bash
df -h                    # every file system: size, used, available, use%, mount point
df -hT                   # plus the file-system type
df -P .                  # POSIX format, ONE line per file system (safe to parse)
df -i                    # INODES: how many files can still be created
du -sh folder            # total size of a folder
du -h --max-depth=1 /var | sort -h       # which sub-folder is big?
du -ah . | sort -rh | head -10           # the ten biggest files and folders
du -sb file              # exact bytes (apparent size)
```

| Question | Tool |
|----------|------|
| Is the disk full? | `df -h` |
| **What** filled it? | `du -h --max-depth=1 \| sort -h`, then go deeper |
| "No space left" but `df` shows space free | **inodes** are used up: `df -i` (millions of tiny files) |
| `df` says full but `du` finds less | a **deleted file is still open** by a process: `lsof +L1` |
| `ls -l` and `du` disagree | `du` counts disk blocks, `ls` the apparent size; **sparse files** differ |

Always script with `df -P`: it avoids line wrapping on long device names and gives fixed columns (`awk 'NR==2 { print $5 }'` is the use%).

> 🐍 **Python bridge:** `shutil.disk_usage('/')` is `df`; `os.walk` plus `os.path.getsize` is `du`; `psutil.disk_partitions()` is `df -a`.

---

## 5. Ports, sockets, and open files

```bash
ss -ltn                  # TCP LISTENing sockets, numeric        (l listening, t tcp, n no name lookup)
ss -ltnp                 # ... and the owning process (needs root for other users' processes)
ss -tn                   # established TCP connections
ss -s                    # summary counts
ss -ltn 'sport = :8080'  # who listens on 8080?
lsof -i :8080            # which process uses port 8080?
lsof -nP -iTCP -sTCP:LISTEN    # all TCP listeners (-n no DNS, -P no port names)
lsof -p 1234             # every file process 1234 has open
lsof +D /var/log         # who has files open in this folder
lsof +L1                 # open files with ZERO links (deleted but still held)
```

`netstat -tlnp` is the older equivalent of `ss -ltnp`. Bash can also **test a port** with no extra tools (Lesson 27):

```bash
(exec 3<> /dev/tcp/127.0.0.1/8080) 2> /dev/null && echo "open" || echo "closed"
```

A **file descriptor** is just a number for an open file, pipe, or socket. Every process has a limit on how many it may hold (section 6). Count yours: `ls /proc/$$/fd | wc -l`.

---

## 6. Limits: `ulimit`

`ulimit` shows and sets **per-process resource limits** for the shell and everything it starts.

```bash
ulimit -a                # all limits
ulimit -n                # max open files (soft)              ulimit -Hn   # hard limit
ulimit -u                # max processes                      ulimit -c    # core file size
ulimit -v                # virtual memory                     ulimit -t    # CPU seconds
( ulimit -n 64; ./prog ) # lower it for ONE program (the subshell keeps your shell unchanged)
grep 'open files' /proc/PID/limits      # a running process's limits
getconf ARG_MAX          # longest allowed command line (why `rm *` can fail)
getconf PAGESIZE         # memory page size
```

- **Soft** limit: the active one; a process may raise it up to the **hard** limit.
- Raising the hard limit needs root; permanent changes go in `/etc/security/limits.conf` or the systemd unit (`LimitNOFILE=`).
- Typical failures: `Too many open files` (raise `-n` or close files), `Cannot fork` / `Resource temporarily unavailable` (process limit `-u`), `Argument list too long` (`ARG_MAX`; use `find -exec +` or `xargs`).

---

## 7. Load and CPU

```bash
uptime                   # 14:30  up 12 days,  load average: 0.52, 0.48, 0.45
cat /proc/loadavg        # the same numbers, scriptable
nproc                    # number of CPU cores
vmstat 1 5               # five one-second samples: processes, memory, swap, I/O, CPU (us sy id wa)
top -b -n1 | head -5     # snapshot;  htop is the friendlier interactive version
iostat -x 1 3            # disk activity (package sysstat)
```

**Load average** = the average number of processes that are running **or waiting** for a CPU (on Linux also those waiting for disk). Compare it with the **core count**:

| Load / cores | Reading |
|--------------|---------|
| below 0.7 | comfortable |
| about 1.0 | fully busy but keeping up |
| above 2 | queues are forming: investigate |
| high load, low `us+sy` and high **`wa`** in `vmstat` | waiting on **disk I/O**, not CPU |

`vmstat` columns: `r` runnable, `b` blocked, `si/so` swap in/out (should be ~0), `us sy id wa st` = user, system, idle, I/O wait, stolen (virtual machines).

---

## 8. `strace`: watch the system calls

`strace` prints every request a program makes to the kernel. It answers "what file is it trying to open?" and "why does it hang?":

```bash
strace -f -e trace=openat -o trace.out cmd args     # which files does it open? (-f follow children)
strace -c cmd                                       # summary: time and count per system call
strace -p 1234                                      # attach to a running process (needs permission)
strace -e trace=network curl example.com            # only network calls
```

Look for lines with `= -1 ENOENT` (file not found) or `EACCES` (permission denied): they explain most "it just doesn't work" mysteries. `ltrace` does the same for library calls, and `lsof`/`/proc` show the *current* state while `strace` shows the *history*. strace slows the program down, and may be blocked inside containers.

---

## 9. A health-check script

Combine the tools into a small check with **exit codes**, which cron, monitoring systems, and `if` can use:

```bash
#!/usr/bin/env bash
DISK_MAX=${DISK_MAX:-90}  MEM_MAX=${MEM_MAX:-90}  LOAD_MAX=${LOAD_MAX:-2}   # thresholds, overridable
status=0
report() { printf '[%-4s] %s\n' "$1" "$2"; [[ $1 == OK ]] || status=1; }

disk=$(df -P / | awk 'NR==2 { gsub("%","",$5); print $5 }')
(( disk <= DISK_MAX )) && report OK "disk: ${disk}%" || report WARN "disk: ${disk}% (limit ${DISK_MAX}%)"
# ... memory from /proc/meminfo, load from /proc/loadavg / nproc, zombies from ps ...
exit "$status"
```

Good monitoring scripts: **read only**, have **thresholds you can override with environment variables**, print **one line per check**, and exit `0` (OK) or non-zero (problem). `Code.sh` builds a complete version.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| reading `free` as "free memory is low" | normal: the cache uses it | watch **available** |
| `pgrep -f name` matches your own command | false positive | `pgrep -x`, or `'na[m]e'` |
| `ps aux \| grep name` lists the `grep` | extra line | `pgrep`, or `grep '[n]ame'` |
| parsing `df -h` output | wraps long names, unit suffixes | `df -P`, or `df --output=pcent` |
| `df` full but `du` finds little | deleted but open file | `lsof +L1`, restart the process |
| `No space left` with free blocks | out of **inodes** | `df -i`, delete tiny files |
| `kill -9` on a `D` state process | does nothing | fix the I/O problem |
| killing a zombie | it is already dead | signal or fix its **parent** |
| `/proc/PID/environ` on others' processes | permission denied | run as that user or root |
| `ss -p` shows no process | needs root for others | `sudo` |
| treating load average as CPU percent | load counts waiting processes | compare with `nproc` |
| `ulimit -n 100000` fails | above the hard limit | raise the hard limit as root |
| `ulimit` change not permanent | applies to this shell only | `limits.conf` / systemd `LimitNOFILE` |
| `strace` on production | slows the target | short runs, `-e trace=...` |
| `lsof` slow | DNS or huge trees | `-n -P`, narrow with `-p` / `-i` |
| `watch`-ing heavy commands | load of its own | longer interval (`watch -n 10`) |
| monitoring by `sleep` loop in a shell | dies with the session | systemd timer / cron (Lesson 42) |

---

## ✅ Summary

- `ps -eo ... --sort`, `ps -p PID -o stat=`, `pgrep -f/-x`, `top -b -n1`; states `R S D T Z`
- **`/proc`**: `/proc/PID/{cmdline,status,cwd,exe,environ,fd,limits}`, `/proc/{loadavg,uptime,meminfo,cpuinfo}`: monitoring with no extra tools
- Memory: watch **`available`**, not `free`; `ps --sort=-rss`; OOM kills appear as exit `137`
- Disk: `df -hP`, `df -i`, `du -h --max-depth=1 | sort -h`; deleted-but-open files: `lsof +L1`
- Ports and files: `ss -ltnp`, `lsof -i :PORT`, `lsof -p PID`, `/dev/tcp` tests, `/proc/PID/fd`
- Limits: `ulimit -n/-u/-Hn`, `/proc/PID/limits`, `getconf ARG_MAX`
- Load: compare with `nproc`; `vmstat` shows I/O wait; `strace -f -e trace=openat` shows what a program touches
- Wrap the checks in a script with thresholds and an **exit status**

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
