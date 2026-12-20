# Lesson 42 — Services & Logs

**Level 9 · Systems & DevOps · Time: ~80 minutes**

---

## 🎯 What you will learn

- What **systemd** does, and the `systemctl` / `journalctl` commands you use every day
- How to write a **service unit** and a **timer unit** (with hardening options)
- How to write a **well-behaved daemon script**: foreground, signals, reload, logging
- **Logging** from scripts: stderr, `logger`, key=value lines, and **`logrotate`**
- Waiting for a service in a script, and **`systemd-run`** for resource-limited one-off jobs
- Debugging "it works in my terminal but not as a service"

> A script that must run **all the time**, or **on a schedule**, should be a *service* managed by the system, not a terminal window or a `nohup ... &` line. The system restarts it, limits it, captures its logs, and stops it cleanly.

> **Safety:** the demo only **writes and checks** unit files in a temp folder. It does not install anything in `/etc` and never talks to your real systemd (a mock `systemctl` is used). Real `logrotate` is tested on files in the demo folder. systemd is Linux-only; macOS uses `launchd` and WSL1 has no systemd.

---

## 1. The everyday commands

```bash
systemctl status app.service            # state, PID, last log lines, exit codes
systemctl start|stop|restart|reload app.service
systemctl enable --now app.service      # start at boot AND now        (disable --now to undo)
systemctl is-active app.service         # prints active / inactive / failed (exit 0 only if active)
systemctl is-enabled app.service
systemctl show -p ActiveState,MainPID app.service        # KEY=VALUE lines (add --value for just the value)
systemctl cat app.service               # show the unit file and drop-ins
systemctl daemon-reload                 # REQUIRED after editing unit files
systemctl list-units --type=service --state=failed       # what is broken?
systemctl list-timers                   # next/last run of every timer
systemctl --user status mything         # per-user services (no root)

journalctl -u app.service               # the service's logs
journalctl -u app.service -f            # follow
journalctl -u app.service -n 50 --no-pager
journalctl -u app.service --since "1 hour ago" --until "10 min ago"
journalctl -u app.service -p err        # only errors and worse
journalctl -b                           # since this boot       (-b -1 = the previous boot)
journalctl -g 'timeout'                 # grep inside messages
journalctl -u app.service -o json | jq -r '.MESSAGE'     # structured output (Lesson 34)
journalctl --disk-usage ; journalctl --vacuum-size=200M  # keep the journal small
```

**Exit status of `systemctl is-active`/`status`:** `0` running, `3` not running, `4` no such unit. Scripts can use these directly: `systemctl is-active --quiet app && echo up`.

---

## 2. Anatomy of a service unit

Files live in `/etc/systemd/system/` (yours), `/usr/lib/systemd/system/` (packages), or `~/.config/systemd/user/` (per-user). Edit overrides safely with `systemctl edit app.service` (creates a drop-in).

```ini
[Unit]
Description=Demo worker
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=appuser
Group=appuser
WorkingDirectory=/opt/app
EnvironmentFile=-/etc/app/app.env
ExecStart=/opt/app/daemon.sh
ExecReload=/bin/kill -HUP $MAINPID
Restart=on-failure
RestartSec=5
TimeoutStopSec=20
SyslogIdentifier=app
# hardening
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
ReadWritePaths=/var/lib/app

[Install]
WantedBy=multi-user.target
```

| Setting | Meaning |
|---------|---------|
| `Type=simple` | the process in `ExecStart` **is** the service (default for scripts that stay in the foreground) |
| `Type=exec` | like `simple`, but "started" only after `exec` succeeds |
| `Type=oneshot` | runs and **exits**; for jobs, used with timers |
| `Type=notify` | the service says `READY=1` via `systemd-notify --ready` |
| `Type=forking` | old-style daemons that background themselves (avoid for new code) |
| `ExecStart=` | **absolute path**, no shell syntax (no `&&`, `|`, `$HOME`). For a shell line use `ExecStart=/bin/bash -c '...'` |
| `Restart=on-failure` | restart after a non-zero exit or a signal (`always`, `on-abnormal`, `no`) |
| `RestartSec=` `StartLimitBurst=` | delay and a limit so a crash loop stops |
| `User=` `Group=` | **never run as root** unless you must |
| `EnvironmentFile=-/path` | `KEY=value` lines; the `-` means "ignore if missing" |
| `StandardOutput=journal` | the default: stdout/stderr go to the journal |
| `TimeoutStopSec=` | wait this long after `SIGTERM`, then `SIGKILL` |
| `WantedBy=multi-user.target` | which target pulls the unit in at boot when you `enable` it |

**Hardening** options shrink the damage a bug or an attacker can do: `NoNewPrivileges`, `ProtectSystem=strict` (read-only file system except `ReadWritePaths`), `ProtectHome`, `PrivateTmp`, `PrivateDevices`, `CapabilityBoundingSet=`, `MemoryMax=`. Rate the result with **`systemd-analyze security app.service`**, and check the syntax with **`systemd-analyze verify app.service`**.

Environment: services start with a **tiny** environment (no `~/.bashrc`, minimal `PATH`). Use absolute paths and set variables in the unit.

---

## 3. A timer (cron's replacement)

A timer starts a **service** on a schedule. Two files with the same base name:

```ini
# app-backup.service
[Service]
Type=oneshot
ExecStart=/opt/app/backup.sh

# app-backup.timer
[Timer]
OnCalendar=*-*-* 02:30:00         # every night at 02:30
Persistent=true                   # if the machine was off, run once at next boot
RandomizedDelaySec=300            # spread the load of many machines

[Install]
WantedBy=timers.target
```

Enable the **timer**, not the service: `systemctl enable --now app-backup.timer`. Check with `systemctl list-timers` and `systemd-analyze calendar '*-*-* 02:30:00'` (shows the next elapse). Other triggers: `OnBootSec=10min`, `OnUnitActiveSec=1h`. Compared with cron you get logging in the journal, `Persistent=`, dependencies, and resource limits for free.

---

## 4. A well-behaved daemon script

Under systemd the script should be **boring**:

```bash
#!/usr/bin/env bash
set -euo pipefail
log() { printf 'level=%s msg="%s"\n' "$1" "$2" >&2; }       # stderr → journal, which adds the timestamp

stop=0
trap 'log info "SIGTERM: shutting down"; stop=1' TERM INT
trap 'load_config' HUP                                       # reload without restarting
trap 'log info "status: ticks=$ticks"' USR1                  # report on demand

load_config
[[ -n ${NOTIFY_SOCKET:-} ]] && systemd-notify --ready        # for Type=notify
while (( ! stop )); do
    do_work
    sleep 1 & wait $! || true                                # interruptible sleep (see below)
done
log info "stopped cleanly"
```

Rules:

1. **Stay in the foreground.** No `&`, no `nohup`, no double-fork, no pid file: systemd tracks the process itself. (Daemonizing makes systemd lose it.)
2. **Log to stdout/stderr**, one event per line, `key=value` fields. Do not add timestamps (the journal does) and do not write your own log file unless you also rotate it.
3. **Handle `SIGTERM`**: finish the current item, clean up (Lesson 30), `exit 0`. Exiting with `143` after a signal is also accepted by systemd as a normal stop for `simple` services, but a clean `0` is better.
4. **Support reload** with `SIGHUP` (`ExecReload=/bin/kill -HUP $MAINPID`).
5. **Read configuration from the environment** (`EnvironmentFile=`), validate it at start (`: "${VAR:?}"`), and fail fast.
6. **Use `exec`** to start the real program when the script is only a launcher, so the program becomes the main PID and receives signals.
7. **Allow only one copy** if needed: `exec 9> /run/app.lock; flock -n 9 || exit 1`.

### The `wait` trap under `set -e`

`sleep 1 & wait $!` lets a trap run **immediately** (Lesson 30). But `wait` then returns **128 + the signal number** (129 for `SIGHUP`), and with `set -e` that status **ends the script**. A daemon that dies on its first reload is a classic bug. Write `wait $! || true`.

---

## 5. Logging

| Tool | Use |
|------|-----|
| `echo "..." >&2` | simplest: let the service manager capture it |
| `logger -t app -p user.err "disk full"` | send to syslog/journal with a tag and priority; `-s` also prints to stderr |
| `some_cmd 2>&1 \| systemd-cat -t mytool` | send any command's output to the journal |
| `journalctl -t app` / `-u app` | read it back |

Priorities (low number = more serious): `emerg alert crit err warning notice info debug`. Format logs as **one line per event with `key=value`** (`level=error msg="..." host=db1 code=17`): easy to read, grep, and parse with `awk` or `jq`. Never log secrets, tokens, or full request bodies.

### `logrotate`

A log file that nobody trims eventually fills the disk. `logrotate` (run daily by a system timer or cron) renames, compresses, and deletes old logs according to a config such as `/etc/logrotate.d/app`:

```
/var/log/app/app.log {
    daily
    rotate 14
    compress
    delaycompress
    missingok
    notifempty
    create 0640 appuser appuser
    postrotate
        systemctl kill -s HUP app.service
    endscript
}
```

| Directive | Meaning |
|-----------|---------|
| `daily` `weekly` `size 100M` | when to rotate |
| `rotate 14` | keep 14 old files, delete older |
| `compress` / `delaycompress` | gzip old files / wait one cycle (the newest rotated file stays plain: good for programs that still hold it open) |
| `missingok` `notifempty` | no error if absent; skip empty logs |
| `create MODE USER GROUP` | create a fresh empty log after renaming |
| `copytruncate` | copy then truncate in place, for programs that **cannot** reopen their log (may lose a few lines) |
| `postrotate ... endscript` | tell the program to reopen its log (`SIGHUP`) |

**Test before trusting:** `logrotate -d /path/conf` (debug, changes nothing), `logrotate -f -s /tmp/state /path/conf` (force; `-s` uses a private state file). After rotation files look like `app.log`, `app.log.1`, `app.log.2.gz`, `app.log.3.gz`. Services that log to the **journal** do not need `logrotate`; limit the journal with `SystemMaxUse=` in `journald.conf` or `journalctl --vacuum-size`.

> 🐍 **Python bridge:** `logging.getLogger().info("...")` ↔ `logger -t`; `RotatingFileHandler` ↔ `logrotate`; `signal.signal(SIGHUP, reload)` ↔ `trap ... HUP`; the `sdnotify` package ↔ `systemd-notify --ready`.

---

## 6. Waiting for a service, and `systemd-run`

```bash
wait_active() {                    # wait_active UNIT SECONDS : 0 active, 1 timeout, 2 failed
    local unit=$1 timeout=$2 state i
    for (( i = 0; i < timeout * 20; i++ )); do
        state=$(systemctl is-active "$unit")
        case $state in
            active) return 0 ;;
            failed) return 2 ;;
        esac
        sleep 0.05
    done
    return 1
}
```

`systemctl start` returns when the unit is *started*, which for `Type=simple` can be before it is *ready*. For a stronger guarantee use `Type=notify`, or wait for health, or for the port.

**`systemd-run`** makes a **transient** unit, without writing a file. It is the neat way to run a one-off command with limits:

```bash
systemd-run --user --unit=myjob -p MemoryMax=500M -p CPUQuota=50% ./heavy.sh   # background, limited
systemd-run --user --scope -p MemoryMax=1G ./build.sh                           # foreground, in a limited cgroup
systemd-run --user --on-active=30s --unit=later /usr/bin/echo done              # run once in 30 s (a transient timer)
systemd-run --user --wait --collect --pipe ./task.sh                            # wait, return its exit status, clean up
```

---

## 7. Debugging a unit

| Symptom (in `systemctl status`) | Likely cause |
|---------------------------------|--------------|
| `status=203/EXEC` | `ExecStart` path wrong, file not executable, or a bad shebang |
| `status=217/USER` | the `User=` does not exist |
| `status=200/CHDIR` | `WorkingDirectory` missing |
| `status=226/NAMESPACE`, "Read-only file system" | a hardening option (`ProtectSystem`) blocks a path: add `ReadWritePaths=` |
| `status=1/FAILURE` | your script failed: read `journalctl -xeu app` |
| restarts in a loop, then "start request repeated too quickly" | crash loop: fix the cause, `systemctl reset-failed` |
| works in the terminal, not as a service | different `PATH`, no `HOME`, different user, no tty, SELinux, hardening |
| edited the unit, no change | forgot `systemctl daemon-reload` |
| enabled but not started at boot | missing/incorrect `[Install]` section |

Reproduce the service environment: `sudo -u appuser env -i PATH=/usr/bin:/bin bash -c '/opt/app/daemon.sh'`, or run it with `systemd-run --pty -p User=appuser /opt/app/daemon.sh`.

Without systemd: **cron** (`@reboot`, schedules), **supervisor**, **runit**/**s6**, **OpenRC**, `launchd` on macOS (a `.plist` in `~/Library/LaunchAgents`), and in containers the **entrypoint** is PID 1 (Lesson 40).

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `nohup script &` instead of a service | no restart, no logs, no limits | unit file |
| `ExecStart=daemon.sh` (relative) | `203/EXEC` | absolute path |
| `ExecStart=cmd1 && cmd2` or `$HOME` | no shell: not interpreted | `/bin/bash -c '...'`, or a wrapper script |
| forgot `daemon-reload` | old unit still used | `systemctl daemon-reload` |
| daemonizing (`&`, double-fork) with `Type=simple` | systemd thinks the service exited | stay in the foreground |
| `sleep 60` in the main loop | `systemctl stop` takes 60 s or is killed | `sleep 60 & wait $! \|\| true` |
| `wait` under `set -e` returns 129 on a reload | the daemon dies | `\|\| true` |
| running as root | big blast radius | `User=` + hardening |
| missing `Restart=` | a crash means downtime | `Restart=on-failure` |
| no `RestartSec`/limits | a crash loop burns CPU | `RestartSec=5`, `StartLimitBurst` |
| own log file without rotation | disk fills | log to the journal, or add `logrotate` |
| `copytruncate` for everything | lost lines | `postrotate` + `SIGHUP` when the program supports it |
| logrotate config untested | silent failures | `logrotate -d`, then `-f` in a test folder |
| timestamps inside journald lines | duplicates | log message only |
| secrets in unit files | world-readable (`systemctl cat`) | `EnvironmentFile` mode 600, `LoadCredential=` |
| `ProtectSystem=strict` without `ReadWritePaths` | writes fail | list the paths |
| enabling the **service** of a timer | it also runs at boot | enable the **timer** only |
| `Persistent=false` on important timers | missed runs while off | `Persistent=true` |
| editing `/usr/lib/systemd/system/*` | overwritten by updates | `systemctl edit` drop-in |

---

## ✅ Summary

- `systemctl start/stop/restart/reload/enable --now/is-active/show/cat/daemon-reload`, `journalctl -u UNIT -f -n --since -p -b -o json`
- A **service unit** has `[Unit]`, `[Service]` (`Type`, absolute `ExecStart`, `User`, `Restart`, `EnvironmentFile`, hardening), `[Install]`; verify with `systemd-analyze verify` and rate with `systemd-analyze security`
- A **timer** triggers a `Type=oneshot` service; enable the timer, use `Persistent=true`
- A good daemon script: foreground, logs to stderr (`key=value`), `trap` TERM/HUP/USR1, interruptible `sleep & wait $! || true`, config from the environment
- Logging: `logger`, `systemd-cat`, the journal; **`logrotate`** for plain files (`rotate`, `compress`, `delaycompress`, `create`, `postrotate`), tested with `-d` and `-f`
- `systemd-run` for transient, resource-limited jobs; debug with `status`, `journalctl -xeu`, and the exit-code table

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**. After Lesson 42 you finish **Level 9: Systems & DevOps** and move on to **Level 10: Engineering**, starting with project architecture.
