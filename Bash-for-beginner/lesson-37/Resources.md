# Lesson 37 — Resources

## 📋 Cheat Sheet

**Processes**

```bash
ps aux | ps -ef | ps -ef --forest
ps -p PID -o pid,ppid,stat,%cpu,%mem,rss,etime,args      # chosen columns   (use `-o stat=` for value only)
ps -eo pid,%mem,rss,comm --sort=-%mem | head              # top memory
ps --ppid $$ -o pid,comm                                  # children
pgrep -f pattern | pgrep -x name | pgrep -c pattern       # find / count    (pkill to signal)
top -b -n1 | head                                         # snapshot
exec -a NAME cmd                                          # start under a chosen name
```

States: `R` running · `S` sleeping · `D` uninterruptible I/O · `T` stopped · `Z` zombie

**/proc**

| Path | Meaning |
|------|---------|
| `/proc/PID/cmdline` `environ` | NUL-separated: `tr '\0' ' '` |
| `/proc/PID/status` | Name, State, PPid, VmRSS |
| `/proc/PID/{cwd,exe}` | symlinks: `readlink` |
| `/proc/PID/fd/` | open files |
| `/proc/PID/limits` | resource limits |
| `/proc/{loadavg,uptime,meminfo,cpuinfo}` | system numbers |
| `/proc/self` `/proc/$$` | this process, this shell |

**Resources**

```bash
free -h                                  # look at "available"
awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{printf "%d%%\n",(t-a)*100/t}' /proc/meminfo
df -hP | df -i | df -P . | awk 'NR==2{print $5}'
du -sh DIR | du -h --max-depth=1 DIR | sort -h | du -ah DIR | sort -rh | head
ss -ltnp | ss -ltn 'sport = :80' | ss -tn | ss -s
lsof -i :PORT | lsof -p PID | lsof +L1 | lsof +D DIR
(exec 3<>/dev/tcp/HOST/PORT) 2>/dev/null && echo open
ulimit -n -Hn -u -c -a      getconf ARG_MAX
uptime | cat /proc/loadavg | nproc | vmstat 1 5
strace -f -e trace=openat -o out cmd     strace -c cmd
```

**Health-check template:** thresholds from env (`X=${X:-90}`) · one line per check · `exit "$status"`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex37 && cd ~/bash-practice/ex37
mkdir -p tree/a tree/b; head -c 500000 /dev/zero > tree/a/x.bin; head -c 900000 /dev/zero > tree/b/y.bin
```

**Level A: Easy**
1. Print the number of CPU cores and the host name.
2. Print the PID of your shell and the PID of its parent.
3. Show the 3 processes that use the most memory (PID, %MEM, command).
4. Show how full the file system of the current folder is (a single percentage).

**Level B: Medium**
5. Start `sleep 120 &`. From `/proc/PID/` print its name, state, parent PID, and command line. Then stop it.
6. Print the percentage of memory in use, calculated from `/proc/meminfo`.
7. List the sub-folders of `tree` by size, biggest first.
8. Show how many file descriptors your shell has open, open one more with `exec`, and show the new count.
9. Print your soft and hard open-files limits, then lower the soft limit to 64 **for one command only**.
10. Check whether anything listens on TCP port 22, once with `ss` and once with `/dev/tcp`.

**Level C: Challenge**
11. Write `proc_info PID` that prints name, state, PPID, resident memory (`VmRSS`), working directory, and number of open files.
12. Write `top_mem N` that prints the N biggest memory users as `PID MB COMMAND`.
13. Write `port_owner PORT` that prints the program listening on a port (use `ss`, fall back to `lsof`).
14. Extend a health check with a custom check (for example "`/tmp` has at least 100 MB free") that sets the exit status to 1 when it fails.
15. Create a file, keep it open with `exec 8<`, delete it, and find it with `lsof +L1` or `ls -l /proc/$$/fd`. Then close it.
16. (Think!) Why does a healthy Linux server show very little **free** memory?
17. (Think!) `df` says the disk is 100% full but `du` adds up to far less. Why, and how do you find the cause?
18. (Think!) A server has load average 8.0. Is that bad? What else do you need to know?
19. (Think!) Why can you not `kill` a zombie, and what do you do about it?
20. 🐍 Write Python (`psutil`) for #3 and #6 and compare with the shell versions.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
nproc; hostname

# 2
echo "shell $$, parent $PPID"

# 3
ps -eo pid,%mem,comm --sort=-%mem | head -4

# 4
df -P . | awk 'NR == 2 { print $5 }'

# 5
sleep 120 &
pid=$!
grep -E '^(Name|State|PPid):' /proc/$pid/status
tr '\0' ' ' < /proc/$pid/cmdline; echo
kill "$pid"

# 6
awk '/^MemTotal/ { t = $2 } /^MemAvailable/ { a = $2 } END { printf "%d%%\n", (t - a) * 100 / t }' /proc/meminfo

# 7
du -k --max-depth=1 tree | sort -rn

# 8
ls /proc/$$/fd | wc -l
exec 9< /etc/hostname
ls /proc/$$/fd | wc -l           # one more
exec 9<&-

# 9
echo "soft $(ulimit -Sn) hard $(ulimit -Hn)"
( ulimit -n 64; ulimit -n )

# 10
ss -ltn 'sport = :22' | grep -c LISTEN
(exec 3<> /dev/tcp/127.0.0.1/22) 2> /dev/null && echo open || echo closed

# 11
proc_info() {
    local pid=$1
    [[ -d /proc/$pid ]] || { echo "no such process: $pid" >&2; return 1; }
    awk '/^(Name|State|PPid|VmRSS):/ { printf "%s %s %s\n", $1, $2, $3 }' "/proc/$pid/status"
    echo "cwd: $(readlink "/proc/$pid/cwd")"
    echo "open files: $(ls "/proc/$pid/fd" 2> /dev/null | wc -l)"
}
proc_info $$

# 12
top_mem() { ps -eo pid,rss,comm --sort=-rss | awk -v n="${1:-5}" 'NR > 1 && NR <= n + 1 { printf "%s %d MB %s\n", $1, $2 / 1024, $3 }'; }
top_mem 3

# 13
port_owner() {
    if command -v ss > /dev/null; then
        ss -ltnp "sport = :$1" 2> /dev/null | grep -o 'users:(("[^"]*"' | head -1 | cut -d'"' -f2
    else
        lsof -nP -iTCP:"$1" -sTCP:LISTEN 2> /dev/null | awk 'NR == 2 { print $1 }'
    fi
}
python3 -m http.server 18999 --bind 127.0.0.1 > /dev/null 2>&1 & srv=$!
sleep 1; port_owner 18999; kill "$srv"

# 14
status=0
free_mb=$(df -Pm /tmp | awk 'NR == 2 { print $4 }')
if (( free_mb >= 100 )); then echo "[OK  ] /tmp has ${free_mb} MB free"
else echo "[WARN] /tmp has only ${free_mb} MB free"; status=1; fi
exit_status=$status        # in a script: exit "$status"

# 15
echo "data" > temp.txt
exec 8< temp.txt
rm temp.txt
ls -l /proc/$$/fd/8              # ... -> /path/temp.txt (deleted)
lsof +L1 2> /dev/null | grep temp.txt
exec 8<&-                        # closing it frees the disk space

# 16
# Linux uses spare RAM as a file cache and hands it back instantly when programs need it.
# "free" is small by design; the "available" column is the number that matters.

# 17
# A deleted file that a process still has open keeps using disk space but has no name
# for du to count. lsof +L1 lists it; restart or signal that process (or truncate via
# : > /proc/PID/fd/N) to release the space.

# 18
# It depends on the number of cores (nproc). 8.0 is fine on 16 cores (0.5 per core) and a
# serious queue on 2 cores. Also check vmstat: high "wa" means waiting on disk, not CPU.

# 19
# A zombie has already exited; it only keeps its entry until the PARENT collects the exit
# status with wait(). Signal or fix the parent (or restart it); when the parent dies,
# init adopts and reaps the zombies.

# 20
# import psutil
# top = sorted(psutil.process_iter(['pid','name','memory_percent']), key=lambda p: -p.info['memory_percent'])[:3]
# m = psutil.virtual_memory(); print(round((m.total - m.available) * 100 / m.total))
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `pgrep` returns your own shell | pattern in your command line | `pgrep -x`, or `'na[m]e'` |
| `ps aux \| grep x` shows the grep | grep matches itself | `grep '[x]'` or `pgrep` |
| `df` output breaks in `awk` | long device names wrap | `df -P` |
| "No space left" yet `df -h` shows free space | inodes exhausted | `df -i` |
| `/proc/PID/environ: Permission denied` | another user's process | `sudo` |
| `ss -p` shows no names | not root | `sudo ss -ltnp` |
| `free` looks nearly full | cache counted as used | read `available` |
| `lsof` hangs | DNS lookups | `lsof -nP` |
| `ulimit -n N` : `Operation not permitted` | above the hard limit | lower N, or raise the hard limit as root |
| `strace: ptrace: Operation not permitted` | containers / yama | run with permission, or `sudo` |
| script works on Linux, fails on macOS | no `/proc`, `free` | use `vm_stat`, `ps`, `sysctl` there |
| `Argument list too long` | `ARG_MAX` | `find -exec +`, `xargs` |
| parsing `top` interactively | not for scripts | `top -b -n1` or `ps` |

---

## 💡 Habits of pro coders

1. **Look before you kill:** `ps`, `/proc/PID/cmdline`, `lsof -p`, then signal.
2. **Read `available`, not `free`.**
3. **Use `df -P` and `ps -o field=`** for parseable output.
4. **Check inodes** as well as blocks.
5. **Compare load with `nproc`** and look at `vmstat`'s `wa`.
6. **Prefer `/proc` and `ss`** in scripts that must run on minimal servers.
7. **Make checks read-only, thresholded, and exit-coded.**
8. **Stop what you start:** helpers get an `EXIT` trap.

## 📚 Extra resources

- **`man proc`** (every `/proc` file explained), **`man ps`**, **`man ss`**, **`man lsof`**
- **`man ulimit`** (bash builtin: `help ulimit`), **`man 5 limits.conf`**
- **brendangregg.com/linuxperf.html** (Linux performance tools map) and his "60-second analysis" checklist
- **`man strace`**, **jvns.ca/blog/2015/04/14/strace-zine**
- **psutil.readthedocs.io** (Python equivalents)

## 🧠 Self-check

1. What do the `STAT` letters `S`, `D`, `Z` mean?
2. Where do you find a process's command line, working directory, and open files in `/proc`?
3. Which memory number should you watch, and why not `free`?
4. How do you find out what filled a disk, and what if `df -i` is at 100%?
5. How do you find who listens on port 8080?
6. How do you interpret a load average of 4.0?

## ➡️ Next: Lesson 38 — Git Automation & Hooks (plumbing, hooks, `bisect run`, release scripts)
