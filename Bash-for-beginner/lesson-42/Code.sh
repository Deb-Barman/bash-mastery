#!/usr/bin/env bash
# ==========================================================
# Lesson 42 - Code.sh
# Topic : services and logs: writing systemd unit files and a
#         timer, a unit-file linter, a well-behaved daemon
#         script (signals, logging, reload), logger, logrotate
#         (tested for real), a systemctl wait helper, and
#         systemd-run command lines
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson42-demo.
#         It never installs a service and never touches
#         /etc or your real systemd. "systemctl" is simulated
#         by a mock; unit files are only written and checked.
# Needs : Bash 4+. logrotate, logger, systemd-analyze are
#         optional (each part is skipped if missing).
# ==========================================================

DEMO="$HOME/bash-practice/lesson42-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO/bin"
cd "$DEMO" || exit 1

export LC_ALL=C
have() { command -v "$1" > /dev/null 2>&1; }
check() { printf '   %-52s -> %s\n' "$1" "$2"; }
yesno() { if "$@" > /dev/null 2>&1; then echo yes; else echo no; fi; }

# pull in anything a failed run leaves behind
BG=()
cleanup() {
    local p
    for p in "${BG[@]}"; do kill "$p" 2> /dev/null; wait "$p" 2> /dev/null; done
    cd "$HOME" || true
    rm -rf -- "$DEMO"
}
trap cleanup EXIT

# --- PART 1: unit files ------------------------------------
echo "== Part 1: a service unit and a timer unit =="
cat > app.service << 'EOF'
[Unit]
Description=Demo worker (Lesson 42)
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
StandardOutput=journal
StandardError=journal
SyslogIdentifier=app
# hardening
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
ReadWritePaths=/var/lib/app

[Install]
WantedBy=multi-user.target
EOF
cat > app-backup.service << 'EOF'
[Unit]
Description=Nightly backup job

[Service]
Type=oneshot
ExecStart=/opt/app/backup.sh
EOF
cat > app-backup.timer << 'EOF'
[Unit]
Description=Run the backup every night

[Timer]
OnCalendar=*-*-* 02:30:00
Persistent=true
RandomizedDelaySec=300

[Install]
WantedBy=timers.target
EOF
check 'app.service sections' "$(grep -o '^\[[A-Za-z]*\]' app.service | tr '\n' ' ')"
check 'app-backup.timer sections' "$(grep -o '^\[[A-Za-z]*\]' app-backup.timer | tr '\n' ' ')"

unit_lint() {                   # unit_lint FILE : print warnings about common mistakes
    local f=$1 w=0 line
    grep -q '^\[Service\]' "$f" || { echo "no [Service] section"; return 1; }
    line=$(grep -m1 '^ExecStart=' "$f")
    if [[ -z $line ]]; then echo "WARN: no ExecStart"; w=1
    elif [[ ${line#ExecStart=} != /* && ${line#ExecStart=} != -/* ]]; then echo "WARN: ExecStart is not an absolute path"; w=1; fi
    grep -q '^Restart=' "$f" || { echo "WARN: no Restart= policy"; w=1; }
    grep -qE '^(User|DynamicUser)=' "$f" || { echo "WARN: runs as root (no User=)"; w=1; }
    grep -q '^StandardOutput=' "$f" || echo "note: StandardOutput not set (journal is the default)"
    grep -q '^\[Install\]' "$f" || { echo "WARN: no [Install] section (cannot be enabled)"; w=1; }
    (( w == 0 )) && echo "OK: no warnings"
    return "$w"
}
check 'unit_lint app.service' "$(unit_lint app.service)"
cat > bad.service << 'EOF'
[Service]
ExecStart=daemon.sh --verbose
EOF
echo "   unit_lint on a careless unit:"
unit_lint bad.service | sed 's/^/      /'
if have systemd-analyze; then
    check 'systemd-analyze verify (real tool) on the timer' "$(systemd-analyze verify ./app-backup.timer 2>&1 | grep -c 'Failed to parse' | sed 's/^0$/no parse errors/')"
else
    echo "   (systemd-analyze not installed here: unit_lint above is a mini version of it)"
fi
echo ""

# --- PART 2: a well-behaved daemon -------------------------
echo "== Part 2: a daemon script that behaves under systemd =="
cat > daemon.sh << 'EOF'
#!/usr/bin/env bash
# daemon.sh: stays in the FOREGROUND, logs to stderr, handles TERM, HUP and USR1
set -euo pipefail

CONF=${CONF:-./app.conf}
interval=0.2
reloads=0
ticks=0
stop=0

log() { printf 'level=%s msg="%s"\n' "$1" "$2" >&2; }       # the journal adds the timestamp

load_config() {
    if [[ -r $CONF ]]; then
        # shellcheck disable=SC1090
        source "$CONF"
        log info "config loaded: greeting=${GREETING:-none}"
    else
        log warn "no config file, using defaults"
    fi
}

on_term() { log info "got SIGTERM, shutting down after $ticks ticks"; stop=1; }
on_hup()  { reloads=$(( reloads + 1 )); load_config; }
on_usr1() { log info "status: ticks=$ticks reloads=$reloads"; }

trap on_term TERM INT
trap on_hup  HUP
trap on_usr1 USR1

load_config
if [[ -n ${NOTIFY_SOCKET:-} ]] && command -v systemd-notify > /dev/null; then
    systemd-notify --ready --status="running"          # Type=notify services say "I am up"
fi
log info "started pid=$$"

while (( ! stop )); do
    ticks=$(( ticks + 1 ))
    sleep "$interval" & wait $! || true                  # interruptible sleep; wait returns 128+N when a trap fires,
                                                         # and under "set -e" that would END the script, hence || true
done
log info "stopped cleanly"
exit 0
EOF
chmod +x daemon.sh
echo 'GREETING=hello' > app.conf
./daemon.sh 2> daemon.log &
dpid=$!
BG+=("$dpid")
for _ in $(seq 1 50); do grep -q 'started' daemon.log 2> /dev/null && break; sleep 0.05; done
sleep 0.5
echo 'GREETING=reloaded' > app.conf
kill -HUP "$dpid"
sleep 0.2
kill -USR1 "$dpid"
sleep 0.2
start_ms=${EPOCHREALTIME/./}
kill -TERM "$dpid"
wait "$dpid"; rc=$?
stop_ms=$(( (${EPOCHREALTIME/./} - start_ms) / 1000 ))
BG=()
check 'the log lines, in order' "$(sed -E 's/pid=[0-9]+/pid=N/; s/ticks=[0-9]+/ticks=N/g' daemon.log | sed 's/msg=//; s/level=//' | tr '\n' '|' | cut -c1-200)"
check 'exit status after SIGTERM (0 = clean)' "$rc"
check 'it stopped quickly (under 1000 ms)' "$(yesno [ "$stop_ms" -lt 1000 ])"
check 'SIGHUP reloaded the config' "$(yesno grep -q 'greeting=reloaded' daemon.log)"
check 'SIGUSR1 printed a status line' "$(grep -c 'status: ticks' daemon.log)"
echo "   (under systemd: ExecReload=/bin/kill -HUP \$MAINPID, and 'systemctl stop' sends SIGTERM)"
echo ""

# --- PART 3: logging from scripts --------------------------
echo "== Part 3: logging =="
if have logger && [ -S /dev/log ]; then
    check 'logger -s writes to stderr as well as syslog' "$(logger -s -t lesson42 -p user.info 'service started' 2>&1 | sed 's/^<[0-9]*>//; s/^[A-Z][a-z]* *[0-9]* *[0-9:]* *[^ ]* //' | cut -c1-40)"
    check 'logger -p user.err sets the priority' "$(logger -s -t lesson42 -p user.err 'disk almost full' 2>&1 | grep -c 'disk almost full')"
else
    echo "   (logger or the /dev/log socket is missing: typical in containers; the syslog calls are skipped)"
fi
log_to_file() {                 # log_to_file LEVEL MESSAGE : "2026-10-19T10:00:00Z level=info msg=..."
    printf '%s level=%s msg="%s"\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2"
}
check 'plain-file logger: timestamp + key=value' "$(log_to_file info 'hello' | sed -E 's/^[0-9T:Z-]+/<timestamp>/')"
check 'filter by level with grep' "$( { log_to_file info a; log_to_file error b; log_to_file info c; } | grep -c 'level=error')"
echo ""

# --- PART 4: logrotate (real) ------------------------------
echo "== Part 4: logrotate =="
if have logrotate; then
    mkdir -p logs
    cat > rotate.conf << EOF
$DEMO/logs/app.log {
    daily
    rotate 3
    compress
    delaycompress
    missingok
    notifempty
    create 0640
    postrotate
        echo "(a postrotate hook runs here: e.g. systemctl kill -s HUP app)" > $DEMO/logs/postrotate.ran
    endscript
}
EOF
    chmod 644 rotate.conf
    for i in 1 2 3; do echo "line $i" >> logs/app.log; done
    list_logs() { local f; for f in logs/app.log*; do printf '%s ' "${f##*/}"; done; }
check 'dry run: logrotate -d examines the log, changes nothing' "$(logrotate -d -s state rotate.conf 2>&1 | grep -c 'considering log') log examined"
    check 'files after the dry run' "$(list_logs)"
    for round in 1 2 3; do
        echo "round $round" >> logs/app.log
        logrotate -f -s state rotate.conf 2> /dev/null
    done
    check 'after 3 forced rotations' "$(list_logs)"
    check 'delaycompress: .1 is plain, .2 is compressed' "$([ -f logs/app.log.1 ] && echo text) / $([ -f logs/app.log.2.gz ] && echo gz)"
    check 'newest rotated file holds the previous round' "$(cat logs/app.log.1)"
    check 'new app.log exists, mode from "create 0640"' "$(stat -c %a logs/app.log 2> /dev/null || stat -f %Lp logs/app.log)"
    check 'postrotate hook ran' "$(yesno [ -s logs/postrotate.ran ])"
    logrotate -f -s state rotate.conf > /dev/null 2>&1
check 'empty log + notifempty: nothing rotated (.1 unchanged)' "$(cat logs/app.log.1)"
else
    echo "   (logrotate not installed: sudo apt install logrotate)"
fi
echo ""

# --- PART 5: wait for a service (mock systemctl) -----------
echo "== Part 5: wait_active, using a mock systemctl =="
cat > bin/systemctl << 'MOCK'
#!/usr/bin/env bash
# mock: "is-active UNIT" says activating twice, then active; "show" prints properties
f=${MOCK_STATE:?}/${*: -1}.calls
case $1 in
    is-active)
        n=$(cat "$f" 2> /dev/null || echo 0); n=$(( n + 1 )); echo "$n" > "$f"
        case ${*: -1} in
            broken.service) echo failed; exit 3 ;;
            missing.service) echo inactive; exit 4 ;;
        esac
        if (( n >= 3 )); then echo active; exit 0; else echo activating; exit 3; fi ;;
    show) echo "ActiveState=active"; echo "SubState=running"; echo "MainPID=4242" ;;
esac
MOCK
chmod +x bin/systemctl
mkdir -p mockstate
export MOCK_STATE="$DEMO/mockstate"
SYSTEMCTL="$DEMO/bin/systemctl"
wait_active() {                 # wait_active UNIT SECONDS : 0 active, 1 timeout, 2 failed
    local unit=$1 timeout=$2 state i
    for (( i = 0; i < timeout * 20; i++ )); do
        state=$("$SYSTEMCTL" is-active "$unit")
        case $state in
            active) echo "active after $(( i + 1 )) checks"; return 0 ;;
            failed) echo "unit failed"; return 2 ;;
        esac
        sleep 0.05
    done
    echo "timed out (state: $state)"; return 1
}
check 'wait_active app.service' "$(wait_active app.service 2)"
check 'wait_active broken.service' "$(wait_active broken.service 2; echo "status $?" | tr '\n' ' ')"
check 'wait_active missing.service (inactive, never starts)' "$(wait_active missing.service 1 | tail -1)"
check 'systemctl show -p properties: parse KEY=VALUE' "$("$SYSTEMCTL" show app.service | awk -F= '$1 == "MainPID" { print "MainPID is " $2 }')"
check 'real tools: is systemd running here?' "$(if [ -d /run/systemd/system ]; then echo yes; else echo 'no (containers, WSL1, macOS)'; fi)"
echo ""

# --- PART 6: systemd-run command lines ---------------------
echo "== Part 6: transient units with systemd-run (command lines only) =="
sr() { printf '   systemd-run'; printf ' %q' "$@"; printf '\n'; }
sr --user --unit=myjob --property=MemoryMax=500M --property=CPUQuota=50% ./heavy.sh
sr --user --on-active=30s --unit=later /usr/bin/echo 'done'
sr --user --scope -p MemoryMax=1G ./build.sh
sr --user --wait --collect --pipe ./task.sh
echo "   --scope runs in the foreground inside a resource-limited cgroup; --on-active makes a one-shot timer;"
echo "   --wait waits and returns the job's exit status; --collect removes the unit afterwards"
echo ""

# --- CLEANUP -----------------------------------------------
# (the EXIT trap stops any helper and removes the demo folder)
echo "Cleaned up. Demo folder removed. Run me again anytime!"
