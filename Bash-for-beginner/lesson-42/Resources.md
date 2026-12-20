# Lesson 42 — Resources

## 📋 Cheat Sheet

**systemctl / journalctl**

```bash
systemctl status|start|stop|restart|reload U      systemctl enable --now U      systemctl disable --now U
systemctl is-active U (0 running, 3 not, 4 no unit)       systemctl show -p ActiveState,MainPID U [--value]
systemctl cat U    systemctl daemon-reload    systemctl list-units --failed    systemctl list-timers    systemctl --user ...
systemctl edit U (drop-in)    systemctl reset-failed U
journalctl -u U [-f] [-n 50] [--since "1 hour ago"] [-p err] [-b] [-g text] [-o json] [--no-pager]
journalctl --disk-usage    journalctl --vacuum-size=200M
```

**Unit skeleton**

```ini
[Unit]    Description=…  After=network-online.target
[Service] Type=simple  User=app  WorkingDirectory=/opt/app  EnvironmentFile=-/etc/app/app.env
          ExecStart=/opt/app/daemon.sh  ExecReload=/bin/kill -HUP $MAINPID
          Restart=on-failure  RestartSec=5  TimeoutStopSec=20
          NoNewPrivileges=yes  ProtectSystem=strict  ProtectHome=yes  PrivateTmp=yes  ReadWritePaths=/var/lib/app
[Install] WantedBy=multi-user.target
```

Timer: `[Timer] OnCalendar=*-*-* 02:30:00  Persistent=true  RandomizedDelaySec=300` + `[Install] WantedBy=timers.target`; enable the **timer**. Check: `systemd-analyze verify|security|calendar`.

**Daemon script rules:** foreground · log to stderr as `key=value` · `trap` TERM/INT (stop flag), HUP (reload), USR1 (status) · `sleep N & wait $! || true` · config from environment · `exec` for launchers · no pidfile, no `nohup`

**Logging:** `logger -t tag -p user.err "msg"` (`-s` also stderr) · `cmd 2>&1 | systemd-cat -t tag` · `level=info msg="..." key=value`

**logrotate:** `daily|weekly|size 100M` · `rotate N` · `compress` `delaycompress` · `missingok` `notifempty` · `create MODE USER GROUP` · `copytruncate` · `postrotate … endscript` · test `logrotate -d conf`, force `logrotate -f -s state conf`

**systemd-run:** `--user --unit=N -p MemoryMax=500M -p CPUQuota=50% cmd` · `--scope` · `--on-active=30s` · `--wait --collect --pipe`

**Failure codes:** `203/EXEC` path or permission · `217/USER` no such user · `200/CHDIR` no folder · read-only file system → `ReadWritePaths`

---

## 🏋️ Exercises

Set up:

```bash
mkdir -p ~/bash-practice/ex42 && cd ~/bash-practice/ex42
rm -rf logs && mkdir logs
```

**Level A: Easy**
1. Write a service unit `hello.service` that runs `/usr/local/bin/hello.sh` as user `hello`, restarts on failure after 3 seconds, and can be enabled for `multi-user.target`.
2. Write a timer `hello.timer` that starts it every day at 06:00, even if the machine was off at that time.
3. Write the `journalctl` command that shows the last 20 error-level lines of `hello.service` from today.
4. Print a log line in the `level=… msg="…"` format with a helper function `log LEVEL MESSAGE`.

**Level B: Medium**
5. Write a daemon `tick.sh` that prints `tick N` to stderr every 0.2 s and stops **cleanly** (exit 0, prints `bye`) on `SIGTERM`. Test it: start it, stop it after one second, and print its exit status.
6. Extend it so `SIGHUP` prints `reloaded` and `SIGUSR1` prints the current tick count. Run it with `set -e` and make sure a HUP does **not** kill it.
7. Write a logrotate config for `logs/app.log`: weekly, keep 4, compress with `delaycompress`, create mode 0640, and a postrotate that creates `logs/hup.done`. Validate it with the debug mode.
8. Force a rotation three times (append a line each time) and show the resulting file names.
9. Write `svc_state UNIT` that prints the value of `ActiveState` using `systemctl show -p ActiveState --value`, with a fallback of `unknown` when systemctl is not available.
10. Print (do not run) the `systemd-run` command that runs `./build.sh` in the background as `build-job` with a 1 GB memory limit.

**Level C: Challenge**
11. Write `unit_lint FILE` that reports a warning for: relative `ExecStart`, missing `Restart=`, missing `User=`, and missing `[Install]`. Test it on a good and a bad unit.
12. Write `wait_active UNIT SECONDS` with return codes 0 (active), 1 (timeout), 2 (failed) using a stub `systemctl` that says `activating` twice and then `active`.
13. Extend `tick.sh` with a single-instance lock using `flock`; show that a second copy refuses to start.
14. Write a `Type=notify` friendly start: call `systemd-notify --ready` only when `NOTIFY_SOCKET` is set.
15. Write the `OnCalendar` expressions for: every 15 minutes, every Monday at 09:00, and the first day of each month at midnight. Check them with `systemd-analyze calendar` if available.
16. (Think!) Why must a script run under systemd stay in the foreground?
17. (Think!) Why does `wait $!` under `set -e` kill a daemon when it receives `SIGHUP`, and what is the fix?
18. (Think!) Why does `ExecStart=cd /opt && ./run.sh` not work?
19. (Think!) When do you choose `copytruncate`, and when `postrotate` with `SIGHUP`?
20. 🐍 Write a Python daemon with `signal` and `logging` that behaves like `tick.sh`.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
cat > hello.service << 'EOF'
[Unit]
Description=Hello service

[Service]
Type=simple
User=hello
ExecStart=/usr/local/bin/hello.sh
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

# 2
cat > hello.timer << 'EOF'
[Unit]
Description=Run hello daily

[Timer]
OnCalendar=*-*-* 06:00:00
Persistent=true

[Install]
WantedBy=timers.target
EOF

# 3
journalctl -u hello.service -p err -n 20 --since today --no-pager

# 4
log() { printf 'level=%s msg="%s"\n' "$1" "$2" >&2; }
log info "service started"

# 5
cat > tick.sh << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
stop=0; n=0
trap 'stop=1' TERM INT
trap 'echo reloaded >&2' HUP
trap 'echo "ticks=$n" >&2' USR1
while (( ! stop )); do
    n=$(( n + 1 )); echo "tick $n" >&2
    sleep 0.2 & wait $! || true
done
echo bye >&2
exit 0
EOF
chmod +x tick.sh
./tick.sh 2> tick.log & p=$!
sleep 1; kill -HUP "$p"; sleep 0.3; kill -USR1 "$p"; sleep 0.3; kill -TERM "$p"; wait "$p"; echo "status $?"
tail -3 tick.log                    # ... bye is the last line

# 7
cat > rotate.conf << EOF
$PWD/logs/app.log {
    weekly
    rotate 4
    compress
    delaycompress
    missingok
    notifempty
    create 0640
    postrotate
        touch $PWD/logs/hup.done
    endscript
}
EOF
echo first > logs/app.log
logrotate -d -s state rotate.conf 2>&1 | grep -c 'considering log'

# 8
for i in 1 2 3; do echo "round $i" >> logs/app.log; logrotate -f -s state rotate.conf; done
ls logs

# 9
svc_state() {
    command -v systemctl > /dev/null 2>&1 || { echo unknown; return; }
    systemctl show -p ActiveState --value "$1" 2> /dev/null || echo unknown
}
svc_state ssh

# 10
printf 'systemd-run'; printf ' %q' --user --unit=build-job -p MemoryMax=1G ./build.sh; echo

# 11
unit_lint() {
    local f=$1 w=0 line
    line=$(grep -m1 '^ExecStart=' "$f")
    [[ ${line#ExecStart=} == /* ]] || { echo "WARN: ExecStart is not an absolute path"; w=1; }
    grep -q '^Restart=' "$f"         || { echo "WARN: no Restart="; w=1; }
    grep -qE '^(User|DynamicUser)=' "$f" || { echo "WARN: no User="; w=1; }
    grep -q '^\[Install\]' "$f"      || { echo "WARN: no [Install]"; w=1; }
    (( w == 0 )) && echo "OK"
    return "$w"
}
unit_lint hello.service
printf '[Service]\nExecStart=run.sh\n' > bad.service; unit_lint bad.service

# 12
mkdir -p stub; calls=stub/n; echo 0 > "$calls"
cat > stub/systemctl << 'EOF'
#!/usr/bin/env bash
n=$(( $(cat stub/n) + 1 )); echo "$n" > stub/n
if (( n >= 3 )); then echo active; exit 0; else echo activating; exit 3; fi
EOF
chmod +x stub/systemctl
wait_active() {
    local unit=$1 timeout=$2 state i
    for (( i = 0; i < timeout * 20; i++ )); do
        state=$(stub/systemctl is-active "$unit")
        case $state in active) return 0 ;; failed) return 2 ;; esac
        sleep 0.05
    done
    return 1
}
wait_active x.service 2; echo "status $?"

# 13
cat > single.sh << 'EOF'
#!/usr/bin/env bash
exec 9> /tmp/tick-demo.lock
flock -n 9 || { echo "already running" >&2; exit 1; }
sleep 1
EOF
chmod +x single.sh; ./single.sh & sleep 0.2; ./single.sh; wait

# 14
[[ -n ${NOTIFY_SOCKET:-} ]] && command -v systemd-notify > /dev/null && systemd-notify --ready

# 15
# every 15 minutes:                *:0/15
# every Monday at 09:00:           Mon *-*-* 09:00:00
# first day of each month, 00:00:  *-*-01 00:00:00
# check:  systemd-analyze calendar '*:0/15'

# 16
# systemd tracks the process it started. If the script backgrounds itself (&, nohup, double
# fork), the main process exits at once and systemd believes the service has stopped.

# 17
# `wait` returns 128 + signal number (129 for SIGHUP) when a trapped signal interrupts it.
# `set -e` treats that non-zero status as a failure and exits. Write `wait $! || true`.

# 18
# ExecStart does not run a shell, so `cd` and `&&` mean nothing. Use WorkingDirectory=/opt
# and ExecStart=/opt/run.sh, or ExecStart=/bin/bash -c 'cd /opt && ./run.sh'.

# 19
# postrotate + SIGHUP is clean when the program can reopen its log file. copytruncate is the
# fallback for programs that cannot; it may lose lines written during the copy.

# 20
# import signal, logging, time
# stop = False
# def term(*_): global stop; stop = True
# signal.signal(signal.SIGTERM, term)
# logging.basicConfig(level="INFO", format="level=%(levelname)s msg=%(message)s")
# n = 0
# while not stop: n += 1; logging.info("tick %d", n); time.sleep(0.2)
# logging.info("bye")
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `status=203/EXEC` | relative path, not executable, wrong shebang | absolute `ExecStart`, `chmod +x` |
| unit change has no effect | no reload | `systemctl daemon-reload` |
| `Unit ... not found` | wrong folder or name | `/etc/systemd/system/NAME.service` |
| service restarts forever | crash loop | read `journalctl -xeu`, add `RestartSec`, limits |
| works by hand, fails as a service | different `PATH`, user, `HOME`, hardening | absolute paths, `Environment=`, test with `env -i` |
| "Read-only file system" | `ProtectSystem=strict` | `ReadWritePaths=` |
| `systemctl stop` is slow | script ignores SIGTERM or sleeps in the foreground | `trap`, `sleep & wait $! \|\| true` |
| daemon dies on reload | `wait` under `set -e` | `\|\| true` |
| timer never fires | timer not enabled / wrong `OnCalendar` | `systemctl enable --now X.timer`, `systemd-analyze calendar` |
| logs missing | stdout not captured | write to stderr/stdout; `journalctl -u` |
| log file grows forever | no rotation | `logrotate` or the journal |
| logrotate "error: skipping because of insecure permissions" | log folder writable by others | fix owner/mode, or `su user group` directive |

---

## 💡 Habits of pro coders

1. **Services, not `nohup`.** Foreground processes, `Restart=on-failure`, a non-root `User=`.
2. **Absolute paths** and explicit environment in units.
3. **Log to stdout/stderr** as `key=value`; let the journal timestamp and store it.
4. **Handle TERM, HUP, USR1**; use the interruptible `sleep & wait $! || true`.
5. **Harden units** (`ProtectSystem`, `NoNewPrivileges`, `PrivateTmp`) and check with `systemd-analyze security`.
6. **Prefer timers** to cron for new jobs: `Persistent=true` and journal logs.
7. **Test `logrotate -d` and `-f`** in a scratch folder.
8. **Always `daemon-reload`**; keep edits in drop-ins (`systemctl edit`).

## 📚 Extra resources

- **`man systemd.service`**, **`man systemd.exec`**, **`man systemd.timer`**, **`man systemd.time`**, **`man systemctl`**, **`man journalctl`**
- **`man systemd-analyze`**, **`man systemd-run`**, **`man systemd-notify`**
- **`man logrotate`** and **`man logger`**
- **freedesktop.org/software/systemd/man** (always-current manual)
- **wiki.archlinux.org/title/Systemd** (practical tips)

## 🧠 Self-check

1. What do the exit statuses 0, 3, and 4 of `systemctl is-active` mean?
2. Why must `ExecStart` be an absolute path, and why does it not understand `&&`?
3. What are the five rules of a well-behaved daemon script?
4. Why enable the `.timer` and not the `.service`?
5. What do `rotate 14`, `delaycompress`, and `postrotate` do?
6. How do you find out why a unit failed with `203/EXEC`?

## ➡️ Next: Lesson 43 — Project Architecture (`lib/` modules, source guards, `.env` and INI parsing, plugins, dispatch tables)
## 🎉 You have completed **Level 9: Systems & DevOps**!
