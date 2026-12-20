# Lesson 42 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **4 seconds**. Safe: everything happens in `~/bash-practice/lesson42-demo`. The script **writes and checks** unit files there, but never installs anything in `/etc` and never talks to your real systemd (it uses a mock `systemctl`). `logrotate` is the **real** program, run on files inside the demo folder with a private state file. `logger` and `systemd-analyze` are used only if present. An `EXIT` trap stops the demo daemon and removes the folder however the script ends.

---

## Part 1: unit files and a linter

The script writes `app.service` (a hardened service), `app-backup.service` (`Type=oneshot`), and `app-backup.timer` (every night at 02:30, `Persistent=true`). A section check lists `[Unit] [Service] [Install]` and `[Unit] [Timer] [Install]`.

`unit_lint FILE` is a **mini version of `systemd-analyze verify`**. It reports:

| Rule | On `app.service` | On the careless `bad.service` |
|------|------------------|-------------------------------|
| has a `[Service]` section | yes | yes |
| `ExecStart` is an **absolute path** | yes | `WARN: ExecStart is not an absolute path` (it says `daemon.sh`) |
| has a `Restart=` policy | yes | `WARN: no Restart= policy` |
| sets `User=` (not root) | yes | `WARN: runs as root (no User=)` |
| has an `[Install]` section | yes | `WARN: no [Install] section (cannot be enabled)` |

Result: `OK: no warnings` for the good unit and four warnings for the bad one. If the real `systemd-analyze` exists, the script also runs `verify` on the timer and reports "no parse errors".

---

## Part 2: the daemon

`daemon.sh` is the lesson's template as a runnable program:

- **stays in the foreground** and writes `level=... msg="..."` lines to **stderr**
- `trap on_term TERM INT` sets a flag, `trap on_hup HUP` reloads `app.conf`, `trap on_usr1 USR1` prints a status line
- `sleep "$interval" & wait $! || true` is an **interruptible sleep**: a signal runs its trap at once. The `|| true` matters: `wait` returns 128 + signal number when interrupted, and with `set -e` that would **end the script** (the first version of this script died with status 129 on its first reload: the bug is now a documented rule)
- calls `systemd-notify --ready` only when systemd gave it a `NOTIFY_SOCKET`

The script starts it in the background, waits for the `started` line, then sends **HUP** (after changing `GREETING=hello` to `GREETING=reloaded`), **USR1**, and finally **TERM**:

| Check | Result |
|-------|--------|
| log lines in order | `config loaded: greeting=hello`, `started pid=N`, `config loaded: greeting=reloaded`, `status: ticks=N reloads=1`, `got SIGTERM, shutting down after N ticks`, `stopped cleanly` (numbers masked) |
| exit status after TERM | `0` |
| stop time | under 1000 ms (it did not finish a long sleep first) |
| reload worked | `yes` |
| status line printed | `1` |

---

## Part 3: logging

If `logger` exists **and** the `/dev/log` socket does (it usually does not in containers), the script sends two messages with `logger -s` (which also prints them to stderr) and shows the tag, message, and priority. Otherwise it says the syslog calls are skipped. The plain-file logger `log_to_file` prints `<timestamp> level=info msg="hello"` (a UTC ISO timestamp, masked here), and `grep -c 'level=error'` filters by level.

---

## Part 4: `logrotate`, for real

The config rotates `logs/app.log`: `daily`, `rotate 3`, `compress`, `delaycompress`, `missingok`, `notifempty`, `create 0640`, and a `postrotate` hook that writes a marker file.

| Step | Result |
|------|--------|
| `logrotate -d -s state rotate.conf` | **debug mode**: it examines `1 log` and **changes nothing** (the folder still holds only `app.log`) |
| three rounds of "append a line, `logrotate -f`" | the folder holds `app.log app.log.1 app.log.2.gz app.log.3.gz` |
| `delaycompress` | `.1` is plain `text`, `.2` is compressed `gz` |
| `app.log.1` | holds `round 3`, the previous round |
| new `app.log` | exists with mode `640` (from `create 0640`) |
| `postrotate` | ran (the marker file exists) |
| forcing a rotation on the now-**empty** log | nothing happens (`notifempty`): `.1` still says `round 3` |

`-f` forces the rotation, `-s state` keeps the state file inside the demo folder instead of `/var/lib/logrotate`.

---

## Part 5: waiting for a service

`bin/systemctl` is a mock. `is-active UNIT` says `activating` for two calls and then `active`; `broken.service` always says `failed` (exit 3); `missing.service` says `inactive` (exit 4); `show` prints `KEY=VALUE` lines.

`wait_active UNIT SECONDS` polls up to `SECONDS * 20` times and returns **0** when active, **2** when failed, **1** on timeout:

| Call | Result |
|------|--------|
| `app.service` | `active after 3 checks` |
| `broken.service` | `unit failed`, status 2 |
| `missing.service` (never starts) | `timed out (state: inactive)` after 1 second |
| `show` parsed with `awk -F=` | `MainPID is 4242` |

The last line tells whether systemd is really running here (`/run/systemd/system` exists).

---

## Part 6: `systemd-run`

`sr` prints the command lines (with `printf %q`) for four typical uses: a background job with `MemoryMax=500M` and `CPUQuota=50%`, a one-shot timer with `--on-active=30s`, a foreground `--scope` build limited to 1 GB, and `--wait --collect --pipe` to run a task, wait for it, and clean up. Nothing is executed.

---

## 🧪 Experiments

1. Add `Type=notify` to `app.service`, make the unit lint complain if `Type=notify` is used without `NotifyAccess` and the script never calls `systemd-notify`.
2. Change `|| true` back to plain `wait $!` in `daemon.sh` and watch the HUP kill it (status 129).
3. Add a `USR2` handler that rotates the daemon's own log file, and test it.
4. Write a logrotate config with `copytruncate` and compare the result with the `postrotate` version.
5. Extend `unit_lint` with a check for `ProtectSystem` and `NoNewPrivileges`.
6. If you have systemd: install `app.service` as a **user** unit (`~/.config/systemd/user/`), run `systemctl --user daemon-reload`, `start`, `status`, `journalctl --user -u app`.
7. Write a timer that runs every 10 minutes after the previous run **finished** (`OnUnitInactiveSec=10min`).
8. 🐍 Write the same daemon in Python with `signal.signal` and `logging`, and compare the length.

---

## ✅ New words in this file

`systemctl start stop restart reload enable --now is-active is-enabled show cat daemon-reload list-timers --user` · `journalctl -u -f -n --since -p -b -g -o json --vacuum-size` · `[Unit] [Service] [Install] [Timer]` · `Type= ExecStart= ExecReload= Restart= RestartSec= User= EnvironmentFile= WantedBy= OnCalendar= Persistent=` · `NoNewPrivileges ProtectSystem ProtectHome PrivateTmp ReadWritePaths` · `systemd-analyze verify security calendar` · `systemd-notify --ready` · `systemd-run --user --scope --wait --collect -p MemoryMax=` · `logger -t -p -s` · `logrotate -d -f -s` (`daily rotate compress delaycompress create notifempty postrotate copytruncate`) · `$MAINPID` · `wait $! || true`
