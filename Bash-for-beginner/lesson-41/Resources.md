# Lesson 41 — Resources

## 📋 Cheat Sheet

**Keys and trust**

```bash
ssh-keygen -t ed25519 -C comment [-N '' -f file]     ssh-keygen -lf key.pub     ssh-keygen -y -f key
ssh-copy-id -i key.pub user@host                     eval "$(ssh-agent -s)"; ssh-add key; ssh-add -l
ssh-keyscan -t ed25519 host        ssh-keygen -F host        ssh-keygen -R host
chmod 700 ~/.ssh; chmod 600 ~/.ssh/id_* ~/.ssh/config ~/.ssh/authorized_keys
# authorized_keys:  command="...",from="10.0.0.0/8",no-pty,no-port-forwarding ssh-ed25519 AAAA... label
```

**config:** `Host` (patterns, **first match wins**, `Host *` last) · `HostName User Port IdentityFile IdentitiesOnly ProxyJump ServerAliveInterval ControlMaster auto ControlPath ControlPersist Include` · test with **`ssh -F file -G host`**

**Scripting**

```bash
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=15 -o StrictHostKeyChecking=accept-new)
ssh "${SSH_OPTS[@]}" -n host 'cmd'            # -n: stdin from /dev/null
ssh host "ls $(printf '%q' "$dir")"           # safe quoting for the REMOTE shell
ssh host 'echo $HOME'                         # single quotes: expanded remotely
ssh host 'bash -s' -- a b < script.sh         # send a script
ssh host bash <<'EOF' ... EOF                 # quoted here-doc
tar -czf - dir | ssh host 'cat > b.tgz'       rsync -a -e ssh src/ host:/dst/
timeout 60 ssh ...                            # hard limit for the whole job
```

**Exit status:** remote command's status, or **255** = ssh failed (connection, authentication, host key)

**Tunnels / jumps:** `-J bastion` · `-L 5433:db:5432 bastion` · `-R 9000:localhost:3000 host` · `-D 1080` · `-N -f` · `ssh -O exit host`

**Fleet pattern:** hosts file (`grep -vE '^\s*(#|$)'`) → `xargs -P N` → per-host `.out/.err/.rc` → prefixed output + summary → non-zero if any failed

---

## 🏋️ Exercises

Set up (no network needed: a stand-in `ssh` simulates hosts):

```bash
mkdir -p ~/bash-practice/ex41 && cd ~/bash-practice/ex41
cat > fakessh << 'EOF'
#!/usr/bin/env bash
nostdin=0
while (( $# )); do case $1 in -o|-p|-i|-J|-F) shift 2 ;; -n) nostdin=1; shift ;; -*) shift ;; *) break ;; esac; done
host=${1:?host}; shift
case $host in down*) echo "ssh: connect to host $host port 22: Connection timed out" >&2; exit 255 ;; esac
if (( nostdin )); then FAKE_HOST=$host bash -c "$*" < /dev/null
else FAKE_HOST=$host bash -c "$*"; rc=$?; cat > /dev/null; exit "$rc"; fi
EOF
chmod +x fakessh
SSH="$PWD/fakessh"
printf '%s\n' "# web" web1 web2 "" down1 db1 > hosts.txt
mkdir "my docs"; touch "my docs/a.txt" "my docs/b.txt"
```

**Level A: Easy**
1. Generate an ed25519 key **without a passphrase** called `lab_key` and print its fingerprint.
2. Write `lab_config` so that hosts named `app*` use user `deploy` and port `2200`, and everything else uses user `guest`. Show the resolved user and port for `app1` and for `other`, **without connecting**.
3. Print a remote command string that lists the folder `"my docs"` safely (use `printf %q`), and run it through `$SSH`.
4. Show that the exit status of a remote `exit 3` is returned by your `ssh` call.

**Level B: Medium**
5. Rewrite this buggy loop so it visits **all** hosts: `while read -r h; do "$SSH" "$h" 'echo $FAKE_HOST'; done < hosts.txt`
6. Load `hosts.txt` into an array, ignoring comments and blank lines.
7. Write `ssh_ok HOST` that returns success if `true` runs on the host within the safe options (`BatchMode`, `ConnectTimeout`), and use it to list unreachable hosts.
8. Create an `authorized_keys` line that allows `lab_key.pub` only from `10.0.0.0/8`, only to run `/usr/local/bin/backup-only`, with no pty and no forwarding.
9. Send a local script `hello.sh` that prints `host=$FAKE_HOST arg=$1` with `bash -s` and one argument.
10. Show the difference between `$FAKE_HOST` expanded locally (double quotes) and remotely (single quotes).

**Level C: Challenge**
11. Write `fleet HOSTFILE CMD` (serial is fine) that prints each host's output with a `[host]` prefix, then `N ok, M failed`, and returns non-zero if anything failed.
12. Make a parallel version with `xargs -P 3` that writes each host's output, error, and status into separate files.
13. Add a retry (2 attempts) **only** for status 255.
14. Write `dry_run_forward LOCAL_PORT REMOTE_HOST REMOTE_PORT BASTION` that prints the correct `ssh -N -f -L ...` command line.
15. Write `check_key_perms FILE` that fails unless the key file has mode `600`.
16. (Think!) In `~/.ssh/config`, why must `Host *` come last?
17. (Think!) Why can't you tell a connection failure from a permission failure by the exit status alone?
18. (Think!) Why does a `while read` loop that calls `ssh` stop after the first host?
19. (Think!) Why is `ForwardAgent yes` risky, and what do you use instead for inner hosts?
20. 🐍 Write the fleet runner idea with `concurrent.futures.ThreadPoolExecutor` and `subprocess.run`.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
ssh-keygen -q -t ed25519 -N '' -C lab -f lab_key
ssh-keygen -lf lab_key.pub

# 2
cat > lab_config << 'EOF'
Host app*
    User deploy
    Port 2200
Host *
    User guest
EOF
for h in app1 other; do
    echo "$h: $(ssh -F lab_config -G "$h" | awk '$1=="user"||$1=="port" { printf "%s=%s ", $1, $2 }')"
done

# 3
d="my docs"
cmd="ls $(printf '%q' "$d")"
echo "$cmd"                      # ls my\ docs
"$SSH" -n web1 "$cmd"

# 4
"$SSH" -n web1 'exit 3'; echo "status $?"        # 3

# 5
while read -r h; do "$SSH" -n "$h" 'echo $FAKE_HOST'; done < <(grep -vE '^[[:space:]]*(#|$)' hosts.txt)
# -n keeps ssh away from the loop's stdin; the grep drops comments and blank lines

# 6
mapfile -t hosts < <(grep -vE '^[[:space:]]*(#|$)' hosts.txt)
echo "${#hosts[@]} hosts: ${hosts[*]}"

# 7
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=5)
ssh_ok() { "$SSH" "${SSH_OPTS[@]}" -n "$1" true > /dev/null 2>&1; }
for h in "${hosts[@]}"; do ssh_ok "$h" || echo "unreachable: $h"; done

# 8
key=$(cut -d' ' -f1,2 lab_key.pub)
echo "command=\"/usr/local/bin/backup-only\",from=\"10.0.0.0/8\",no-pty,no-port-forwarding,no-agent-forwarding,no-X11-forwarding $key lab" > authorized_keys
ssh-keygen -lf authorized_keys

# 9
printf '%s\n' 'echo "host=$FAKE_HOST arg=$1"' > hello.sh
"$SSH" web1 'bash -s' -- world < hello.sh            # host=web1 arg=world   (no -n: the script IS stdin)

# 10
x=local-value
"$SSH" -n web1 "echo \"expanded here: $x, remote host: \$FAKE_HOST\""
"$SSH" -n web1 'echo "remote host: $FAKE_HOST, and x is [$x]"'

# 11
fleet() {
    local file=$1; shift
    local h ok=0 bad=0 out rc
    while IFS= read -r h; do
        out=$("$SSH" "${SSH_OPTS[@]}" -n "$h" "$@" 2>&1); rc=$?
        [[ -n $out ]] && sed "s/^/[$h] /" <<< "$out"
        (( rc == 0 )) && ok=$(( ok + 1 )) || bad=$(( bad + 1 ))
    done < <(grep -vE '^[[:space:]]*(#|$)' "$file")
    echo "$ok ok, $bad failed"
    (( bad == 0 ))
}
fleet hosts.txt 'echo up on $FAKE_HOST'; echo "status $?"

# 12
run_one() {
    local h=$1; shift
    "$SSH" "${SSH_OPTS[@]}" -n "$h" "$@" > "res/$h.out" 2> "res/$h.err"; echo $? > "res/$h.rc"
}
export -f run_one; export SSH; export SSH_OPTS_STR="${SSH_OPTS[*]}"
rm -rf res; mkdir res
grep -vE '^[[:space:]]*(#|$)' hosts.txt | xargs -P 3 -I{} bash -c 'run_one "$@"' _ {} 'echo hi from $FAKE_HOST'
paste -d' ' <(ls res/*.rc) <(cat res/*.rc)

# 13
ssh_retry() {
    local host=$1; shift
    local try rc
    for try in 1 2; do
        "$SSH" "${SSH_OPTS[@]}" -n "$host" "$@"; rc=$?
        (( rc != 255 )) && return "$rc"      # only a connection failure is retried
        echo "attempt $try failed for $host" >&2; sleep 0.2
    done
    return 255
}
ssh_retry down1 true; echo "status $?"

# 14
dry_run_forward() {
    printf 'ssh -N -f -L %s:%s:%s %s\n' "$1" "$2" "$3" "$4"
}
dry_run_forward 5433 db1.internal 5432 bastion.example.com

# 15
check_key_perms() {
    local mode
    mode=$(stat -c %a "$1" 2> /dev/null || stat -f %Lp "$1")
    [[ $mode == 600 ]] || { echo "$1 has mode $mode, expected 600" >&2; return 1; }
}
check_key_perms lab_key && echo ok; chmod 644 lab_key; check_key_perms lab_key; chmod 600 lab_key

# 16
# For each option ssh uses the FIRST matching Host block. A `Host *` at the top would set
# User/Port first, so later specific blocks could never override them.

# 17
# Both are reported as status 255 (ssh itself failed). Read ssh's stderr: "Connection timed out",
# "Connection refused" or "Permission denied (publickey)" tell them apart.

# 18
# ssh reads the loop's stdin (the rest of the host file) and forwards it to the remote command,
# so `read` finds nothing left. Use ssh -n, < /dev/null, or read the hosts into an array first.

# 19
# With agent forwarding, anyone with root on the remote host can use your agent to log in
# elsewhere as you. Use ProxyJump (-J) to reach inner hosts through a bastion instead.

# 20
# from concurrent.futures import ThreadPoolExecutor
# import subprocess
# def run(h): r = subprocess.run(["ssh","-o","BatchMode=yes","-n",h,"uptime"], capture_output=True, text=True); return h, r.returncode, r.stdout
# with ThreadPoolExecutor(8) as ex: results = list(ex.map(run, hosts))
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `WARNING: UNPROTECTED PRIVATE KEY FILE` | mode too open | `chmod 600 key` |
| `Permission denied (publickey)` | key not offered / not authorized | `ssh -v host`, check `authorized_keys`, `IdentityFile`, `IdentitiesOnly` |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | server rebuilt, or an attack | verify, then `ssh-keygen -R host` |
| script hangs | password prompt or dead network | `BatchMode`, `ConnectTimeout`, `timeout` |
| loop stops after first host | ssh ate stdin | `-n` |
| `ls: cannot access 'my'` | remote shell split the name | `printf %q` |
| `sudo: no tty present` | needs a terminal | `ssh -t`, or sudoers rule |
| `Too many authentication failures` | agent offers many keys | `IdentitiesOnly yes`, `-i key` |
| `Host key verification failed` in automation | key not in `known_hosts` | `accept-new` or pre-load with `ssh-keyscan` |
| config setting ignored | an earlier block matched first | specific hosts first, `Host *` last |
| `Bad owner or permissions on ~/.ssh/config` | config writable by others | `chmod 600` |
| `kex_exchange_identification: Connection closed` | too many parallel logins | lower `-P`, use multiplexing |
| output interleaved | parallel jobs share stdout | per-host files |

---

## 💡 Habits of pro coders

1. **`BatchMode`, `ConnectTimeout`, `-n`** in every scripted ssh call.
2. **Look at stderr** when the status is 255.
3. **`printf %q`** for anything that goes into a remote command string.
4. **Test config with `ssh -G`**; keep specific hosts first.
5. **Use `ProxyJump`, not agent forwarding.**
6. **Restrict automation keys** in `authorized_keys`.
7. **Per-host result files**, a prefixed summary, and a meaningful exit status.
8. **Make remote steps idempotent** and dry-run before changing a fleet.

## 📚 Extra resources

- **`man ssh`**, **`man ssh_config`**, **`man sshd_config`**, **`man ssh-keygen`**, **`man authorized_keys`** (see `sshd(8)`)
- **wiki.archlinux.org/title/OpenSSH** (excellent practical notes)
- **man.openbsd.org/ssh_config** (always current)
- **docs.ansible.com** (when you outgrow Bash) and **fabfile.org**
- **`man pssh`** / `parallel-ssh`

## 🧠 Self-check

1. What do the permissions of `~/.ssh` and the private key have to be?
2. How do you see which user and port ssh will use for a host, without connecting?
3. What does exit status 255 mean, and how do you find the real cause?
4. Why does ssh inside `while read` stop the loop, and how do you fix it?
5. How do you pass a value with spaces safely to a remote command?
6. Name three protections for an unattended automation key.

## ➡️ Next: Lesson 42 — Services & Logs (`systemd` units, `journalctl`, `logrotate`, `systemd-run`, a well-behaved daemon script)
