#!/usr/bin/env bash
# ==========================================================
# Lesson 41 - Code.sh
# Topic : SSH for scripters: keys and permissions, known_hosts,
#         ~/.ssh/config resolved with "ssh -G", quoting of
#         remote commands, the stdin trap in loops, a parallel
#         "run on many hosts" function with exit-code report
# Run   : bash Code.sh
# Safe  : works ONLY inside ~/bash-practice/lesson41-demo.
#         It never opens a network connection and never touches
#         your ~/.ssh. Hosts are simulated by a MOCK "ssh"
#         program that the script writes itself. Real tools used
#         (offline only): ssh-keygen and "ssh -F FILE -G host".
# Needs : Bash 4+. ssh-keygen / ssh optional (parts are skipped).
# ==========================================================

DEMO="$HOME/bash-practice/lesson41-demo"

if [ -d "$DEMO" ]; then
    rm -r "$DEMO"
fi
mkdir -p "$DEMO/bin"
cd "$DEMO" || exit 1

export LC_ALL=C
have() { command -v "$1" > /dev/null 2>&1; }
check() { printf '   %-52s -> %s\n' "$1" "$2"; }
yesno() { if "$@" > /dev/null 2>&1; then echo yes; else echo no; fi; }

# --- PART 1: keys ------------------------------------------
echo "== Part 1: key pairs, permissions, fingerprints =="
if have ssh-keygen; then
    ssh-keygen -q -t ed25519 -N '' -C 'demo@lesson41' -f demo_key
    check 'ssh-keygen made a private and a public key' "$(ls demo_key demo_key.pub | tr '\n' ' ')"
    check 'private key mode (must be 600)' "$(stat -c %a demo_key 2> /dev/null || stat -f %Lp demo_key)"
    check 'public key starts with the key type' "$(cut -d' ' -f1 demo_key.pub)"
    check 'fingerprint format' "$(ssh-keygen -lf demo_key.pub | awk '{ print $1, substr($2, 1, 7), $NF }')"
    check 'public key can be re-derived from the private one' "$(yesno [ "$(ssh-keygen -y -f demo_key | cut -d' ' -f2)" = "$(cut -d' ' -f2 demo_key.pub)" ])"
    chmod 644 demo_key
    check 'a world-readable private key is refused by ssh tools' "$(ssh-keygen -y -f demo_key 2>&1 | grep -o 'UNPROTECTED PRIVATE KEY FILE' | head -1)"
    chmod 600 demo_key

    echo "-- authorized_keys: one key, with restrictions --"
    key=$(cut -d' ' -f1,2 demo_key.pub)
    printf 'command="/usr/local/bin/backup-only",from="10.0.0.0/8",no-port-forwarding,no-agent-forwarding,no-pty %s backup@lesson41\n' "$key" > authorized_keys
    check 'options come BEFORE the key type on the line' "$(cut -c1-60 authorized_keys | tr -d '\n')..."
    check 'ssh-keygen -lf reads it too' "$(yesno ssh-keygen -lf authorized_keys)"

    echo "-- known_hosts (built offline from our own public key) --"
    printf 'build1.example.com %s\n' "$key" > known_hosts
    printf '[web1.example.com]:2222 %s\n' "$key" >> known_hosts
    check 'ssh-keygen -F finds a host (-f FILE)' "$(ssh-keygen -F build1.example.com -f known_hosts | grep -c 'Host build1.example.com found')"
    check 'ssh-keygen -F with a non-default port' "$(ssh-keygen -F '[web1.example.com]:2222' -f known_hosts | grep -c found)"
    ssh-keygen -R build1.example.com -f known_hosts > /dev/null 2>&1
    check 'ssh-keygen -R removes the old key after a rebuild' "$(grep -c build1 known_hosts) lines left for build1"
else
    echo "   (ssh-keygen not found: install openssh-client to run this part)"
fi
echo ""

# --- PART 2: ~/.ssh/config resolved with ssh -G -----------
echo "== Part 2: what will ssh really use? (ssh -G, no connection) =="
cat > ssh_config << 'EOF'
# first match wins for each option, so put specific hosts BEFORE "Host *"
Host bastion
    HostName 203.0.113.9
    User jump
    IdentityFile ~/.ssh/id_bastion

Host web*
    User deploy
    Port 2222
    ProxyJump bastion
    IdentityFile ~/.ssh/id_deploy
    IdentitiesOnly yes

Host db1
    HostName 10.0.5.20
    User admin
    ForwardAgent no

Host *
    ServerAliveInterval 30
    ServerAliveCountMax 3
    ControlMaster auto
    ControlPath ~/.ssh/cm-%r@%h:%p
    ControlPersist 10m
    User fallbackuser
EOF
if have ssh; then
    cfg() { ssh -F ssh_config -G "$1" 2> /dev/null | awk -v k="$2" '$1 == k { $1 = ""; print substr($0, 2); exit }'; }
    check 'web1: user (from "Host web*")' "$(cfg web1 user)"
    check 'web1: port' "$(cfg web1 port)"
    check 'web1: proxyjump' "$(cfg web1 proxyjump)"
    check 'web1: hostname (no HostName set: same as given)' "$(cfg web1 hostname)"
    check 'db1: hostname and user' "$(cfg db1 hostname) / $(cfg db1 user)"
    check 'db1: port (default 22)' "$(cfg db1 port)"
    check 'other: user comes from "Host *"' "$(cfg unknownhost user)"
    check 'web1: user is NOT fallbackuser (first match wins)' "$(yesno [ "$(cfg web1 user)" != fallbackuser ])"
    check 'keepalive from "Host *" applies to everyone' "$(cfg web1 serveraliveinterval)s x $(cfg web1 serveralivecountmax)"
    check 'multiplexing: controlmaster / controlpersist' "$(cfg web1 controlmaster) / $(cfg web1 controlpersist)"
    check 'overriding on the command line: -o Port=22' "$(ssh -F ssh_config -o Port=22 -G web1 2> /dev/null | awk '$1 == "port" { print $2 }')"
    check 'one-off jump host: -J' "$(ssh -F ssh_config -J other.example -G db1 2> /dev/null | awk '$1 == "proxyjump" { print $2 }')"
else
    echo "   (ssh not found: install openssh-client to run this part)"
fi
echo ""

# --- the mock ssh ------------------------------------------
cat > bin/ssh << 'MOCK'
#!/usr/bin/env bash
# MOCK ssh: no network. "Hosts" are names; the command runs locally with FAKE_HOST set.
nostdin=0
while (( $# )); do
    case $1 in
        -o|-p|-i|-J|-F|-l) shift 2 ;;
        -n) nostdin=1; shift ;;
        -T|-t|-q|-x|-a|-A) shift ;;
        -*) shift ;;
        *) break ;;
    esac
done
host=${1:?usage: ssh [options] host command}; shift
host=${host#*@}
case $host in
    down*)   echo "ssh: connect to host $host port 22: Connection timed out" >&2; exit 255 ;;
    denied*) echo "$host: Permission denied (publickey)." >&2; exit 255 ;;
esac
# real ssh joins the arguments with spaces and the REMOTE shell parses the result
cmd="$*"
if (( nostdin )); then
    FAKE_HOST=$host bash -c "$cmd" < /dev/null
else
    FAKE_HOST=$host bash -c "$cmd"
    rc=$?
    cat > /dev/null            # real ssh forwards (and so drains) its stdin
    exit "$rc"
fi
MOCK
chmod +x bin/ssh
SSH="$DEMO/bin/ssh"

# --- PART 3: quoting remote commands -----------------------
echo "== Part 3: the REMOTE shell parses what you send =="
rs() { "$SSH" -n "$@"; }                 # ssh with stdin closed (-n), the right default in scripts
mkdir "my dir"
touch "my dir/file1" "my dir/file2"
check 'ssh host ls "my dir"  (WRONG: two words remotely)' "$(rs web1 ls "my dir" 2>&1 | head -1 | cut -c1-48)"
check "ssh host 'ls \"my dir\"'  (quotes sent as text)" "$(rs web1 'ls "my dir"' | tr '\n' ' ')"
d="my dir"
check 'printf %q builds a safe remote command' "$(rs web1 "ls $(printf '%q' "$d")" | tr '\n' ' ')"
v="a b"
check 'local $v expanded BEFORE sending (double quotes)' "$(rs web1 "echo $v" | tr -d '\n')"
check 'remote $FAKE_HOST (single quotes: expanded THERE)' "$(rs web1 'echo "running on $FAKE_HOST"' | tr -d '\n')"
check 'both together: local value, remote variable' "$(rs web2 "echo $(printf '%q' "$v") is on \$FAKE_HOST" | tr -d '\n')"
echo ""

# --- PART 4: the stdin trap in loops -----------------------
echo "== Part 4: ssh inside 'while read' eats the rest of the list =="
printf '%s\n' web1 web2 db1 > hosts.txt
echo "-- buggy loop (ssh reads the loop's stdin) --"
while read -r h; do
    "$SSH" "$h" 'echo "  reached $FAKE_HOST"'
done < hosts.txt
echo "-- fixed with ssh -n --"
while read -r h; do
    "$SSH" -n "$h" 'echo "  reached $FAKE_HOST"'
done < hosts.txt
echo "-- fixed with a separate file descriptor (or mapfile) --"
mapfile -t HOSTS < hosts.txt
for h in "${HOSTS[@]}"; do
    "$SSH" "$h" 'echo "  reached $FAKE_HOST"' < /dev/null
done
echo ""

# --- PART 5: exit codes -------------------------------------
echo "== Part 5: exit codes tell you WHAT failed =="
rs web1 'exit 7'; rc=$?
check 'remote command exit 7 -> ssh returns' "$rc  (the remote command's own status)"
rs down1 true 2> /dev/null; rc=$?
check 'host unreachable -> ssh returns' "$rc  (255 = ssh itself failed)"
rs denied1 true 2> /dev/null; rc=$?
check 'permission denied -> ssh returns' "$rc  (255 again: read stderr to tell them apart)"
describe_rc() {
    case $1 in
        0) echo "ok" ;;
        255) echo "ssh/connection problem" ;;
        *) echo "remote command failed ($1)" ;;
    esac
}
check 'describe_rc 0 / 255 / 7' "$(describe_rc 0) | $(describe_rc 255) | $(describe_rc 7)"
echo ""

# --- PART 6: run on many hosts, in parallel ----------------
echo "== Part 6: a small fleet runner =="
cat > fleet.txt << 'EOF'
# web servers
web1
web2

# database and trouble makers
db1
down1
denied1
EOF
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new)

run_one() {                     # run_one HOST COMMAND... : output to results/HOST.out, status to .rc
    local host=$1; shift
    "$SSH" "${SSH_OPTS[@]}" -n "$host" "$@" > "results/$host.out" 2> "results/$host.err"
    echo $? > "results/$host.rc"
}
export -f run_one
export SSH SSH_OPTS_STR="${SSH_OPTS[*]}"

fleet() {                       # fleet JOBS HOSTFILE COMMAND... : returns 0 only if every host succeeded
    local jobs=$1 file=$2; shift 2
    rm -rf results; mkdir results
    grep -vE '^[[:space:]]*(#|$)' "$file" \
        | xargs -P "$jobs" -I{} bash -c 'run_one "$@"' _ {} "$@"
    local host rc ok=0 bad=0 failed=()
    while IFS= read -r host; do
        rc=$(< "results/$host.rc")
        sed "s/^/   [$host] /" "results/$host.out"
        if (( rc == 0 )); then ok=$(( ok + 1 )); else bad=$(( bad + 1 )); failed+=("$host:$rc"); fi
    done < <(grep -vE '^[[:space:]]*(#|$)' "$file" | sort)
    echo "   summary: $ok ok, $bad failed ${failed[*]:+(${failed[*]})}"
    (( bad == 0 ))
}
fleet 3 fleet.txt 'echo "uptime check on $FAKE_HOST"; true'
echo "   fleet returned status $? (non-zero because some hosts failed)"
check 'stderr of a failed host is kept separately' "$(cat results/down1.err)"
check 'the .rc files hold the statuses' "$(cat results/web1.rc results/down1.rc | tr '\n' ' ')"
echo ""

# --- PART 7: sending a script, not a one-liner -------------
echo "== Part 7: ssh host 'bash -s' < script.sh =="
cat > report.sh << 'EOF'
#!/usr/bin/env bash
# runs on the remote side; arguments arrive after "--"
echo "host=$FAKE_HOST arg1=$1 arg2=$2"
EOF
check "ssh host 'bash -s' -- ARGS < report.sh" "$("$SSH" web1 'bash -s' -- first second < report.sh)"
check 'here-doc with a quoted marker: nothing expanded locally' "$("$SSH" db1 bash <<'EOF'
echo "remote sees FAKE_HOST=$FAKE_HOST"
EOF
)"
echo ""

# --- PART 8: timeouts --------------------------------------
echo "== Part 8: never wait forever =="
cat > bin/slowhost << 'EOF'
#!/usr/bin/env bash
sleep 5
EOF
chmod +x bin/slowhost
start=$SECONDS
timeout 1 bin/slowhost; rc=$?
check 'timeout 1 on a slow command: status' "$rc  (124 = timed out, took $(( SECONDS - start )) s)"
echo "   with real ssh combine: -o ConnectTimeout=5 (connect), ServerAliveInterval (dead links), timeout N (whole job)"
echo ""

# --- CLEANUP -----------------------------------------------
cd "$HOME" || exit 1
rm -r "$DEMO"
echo "Cleaned up. Demo folder removed. Run me again anytime!"
