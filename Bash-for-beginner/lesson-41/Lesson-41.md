# Lesson 41 — SSH & Remote Fleet Automation

**Level 9 · Systems & DevOps · Time: ~80 minutes**

---

## 🎯 What you will learn

- **Keys**, permissions, the agent, `authorized_keys` options, and `known_hosts`
- **`~/.ssh/config`**: host patterns, jump hosts, multiplexing, and `ssh -G` to see what will be used
- **Scripting with ssh**: non-interactive options, **exit codes**, and the three traps (quoting, stdin, hanging)
- Sending a **script** instead of a one-liner
- A **parallel fleet runner**: many hosts, per-host output, summary, exit status
- Tunnels (`-L -R -D`) and jump hosts (`-J`)
- Security rules for automation

> The demo **never opens a network connection** and never touches your `~/.ssh`. Real tools are used only offline (`ssh-keygen`, `ssh -G`); hosts are simulated by a mock `ssh` that the script writes. Everything works the same against real servers.

---

## 1. Keys and trust

SSH proves **who you are** with a **key pair** (a private key you keep secret, a public key you give out) and proves **who the server is** with its **host key**.

```bash
ssh-keygen -t ed25519 -C "asha@laptop"           # modern default; asks for a passphrase (use one)
ssh-keygen -t ed25519 -N '' -f ./deploy_key       # no passphrase: for unattended automation only
ssh-copy-id -i ~/.ssh/id_ed25519.pub user@host    # append the PUBLIC key to the server's authorized_keys
ssh-keygen -lf ~/.ssh/id_ed25519.pub              # fingerprint:  256 SHA256:abc... (ED25519)
ssh-keygen -y -f ~/.ssh/id_ed25519                # re-derive the public key from the private one
eval "$(ssh-agent -s)" && ssh-add ~/.ssh/id_ed25519      # keep the decrypted key in memory
ssh-add -l                                         # which keys the agent holds
```

| File | Purpose | Mode |
|------|---------|------|
| `~/.ssh/` | the folder | **700** |
| `~/.ssh/id_ed25519` | **private** key | **600** (tools refuse a readable one) |
| `~/.ssh/id_ed25519.pub` | public key | 644 |
| `~/.ssh/config` | your client settings | 600 |
| `~/.ssh/known_hosts` | host keys you have accepted | 644 |
| `~/.ssh/authorized_keys` (on the **server**) | public keys allowed to log in | 600 |

**`authorized_keys` can restrict a key** with options in front of it, which is how you make a safe automation key:

```
command="/usr/local/bin/backup-only",from="10.0.0.0/8",no-port-forwarding,no-agent-forwarding,no-pty ssh-ed25519 AAAA... backup@host
```

That key can only run one command, only from one network, and cannot tunnel.

**`known_hosts`** protects against impersonation: the first connection records the server's key, and any later change raises a loud warning. Tools: `ssh-keyscan -t ed25519 host` (fetch a host key), `ssh-keygen -F host` (find), `ssh-keygen -R host` (remove an old key after a legitimate rebuild).

For scripts: `-o StrictHostKeyChecking=accept-new` trusts **new** hosts but still refuses **changed** keys. **Never** use `StrictHostKeyChecking=no` with `UserKnownHostsFile=/dev/null` in production: it switches the protection off.

> 🐍 **Python bridge:** `paramiko.SSHClient()` / `fabric.Connection("host").run("uptime")` do the same through a library. From Bash you drive the `ssh` binary and its config file.

---

## 2. `~/.ssh/config`

Put host settings in a file instead of long command lines:

```
Host bastion
    HostName 203.0.113.9
    User jump

Host web*
    User deploy
    Port 2222
    ProxyJump bastion              # reach web1, web2... THROUGH the bastion
    IdentityFile ~/.ssh/id_deploy
    IdentitiesOnly yes             # offer only this key

Host *
    ServerAliveInterval 30         # detect dead connections
    ServerAliveCountMax 3
    ControlMaster auto             # share ONE connection between many ssh calls
    ControlPath ~/.ssh/cm-%r@%h:%p
    ControlPersist 10m
```

Rules:

- For every option, the **first** matching `Host` block wins. Put **specific** hosts first and `Host *` **last**.
- Check the result **without connecting**: `ssh -G web1 | grep -iE '^(user|port|hostname|proxyjump) '`. `ssh -F other_config -G host` tests another file.
- `Include ~/.ssh/config.d/*` splits a big config; `Match host web* user deploy` selects by conditions.
- **Multiplexing** (`ControlMaster/ControlPath/ControlPersist`) keeps one authenticated connection open, so the 10th command to the same host runs in milliseconds instead of repeating the handshake. Essential for loops. Close it with `ssh -O exit host`.

---

## 3. Scripting with ssh

```bash
ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new -n host 'uptime'
```

| Option | Why |
|--------|-----|
| `-o BatchMode=yes` | never ask for a password or passphrase: fail instead of hanging |
| `-o ConnectTimeout=5` | give up connecting after 5 s |
| `-o ServerAliveInterval=15` | notice a connection that died mid-command |
| `-n` | stdin from `/dev/null` (see trap 2) |
| `-T` / `-t` | no terminal / force one (`-t` for `sudo` prompts and interactive programs) |
| `-q` | quiet (hide banners) |
| `-i key` `-p port` `-J jump` | identity, port, jump host |

### Exit codes

`ssh` returns the **remote command's exit status**. Status **255** means ssh itself failed (cannot connect, permission denied, host key problem). To tell the 255 cases apart, read **stderr**.

### Trap 1: the remote shell parses your command

`ssh` joins your arguments with **spaces** and sends one string, which the **remote shell** parses again:

```bash
ssh host ls "my dir"                  # ❌ remote runs: ls my dir        (two arguments)
ssh host 'ls "my dir"'                # ✅ the quotes are part of the text
ssh host "ls $(printf '%q' "$dir")"   # ✅ safest: printf %q quotes a variable for the remote shell
ssh host "echo $v"                    # $v is expanded LOCALLY, before sending
ssh host 'echo $HOSTNAME'             # single quotes: expanded on the REMOTE side
```

### Trap 2: `ssh` swallows stdin in a loop

```bash
while read -r h; do ssh "$h" uptime; done < hosts.txt      # ❌ only the FIRST host runs
```

`ssh` reads the loop's stdin (the rest of `hosts.txt`) and forwards it to the remote command. Fixes: `ssh -n`, `ssh ... < /dev/null`, or read the list into an array first (`mapfile -t hosts < hosts.txt; for h in "${hosts[@]}"`).

### Trap 3: waiting forever

A dead network can block `ssh` for minutes. Combine `ConnectTimeout`, `ServerAliveInterval`, and an outer `timeout 60 ssh ...`.

### Sending a script, not a one-liner

```bash
ssh host 'bash -s' -- arg1 arg2 < report.sh      # the script is stdin; args arrive after --
ssh host bash <<'EOF'                            # quoted marker: nothing is expanded locally
echo "on $(hostname): $(uptime -p)"
EOF
tar -czf - data | ssh host 'cat > /backup/data.tgz'      # stream a backup (Lesson 39)
ssh host 'tar -czf - /etc' > etc.tgz                      # pull one
rsync -a -e ssh src/ host:/dest/                          # sync (Lesson 39)
scp -p file host:/path/      scp -r host:/dir .           # simple copies
```

---

## 4. Jump hosts and tunnels

```bash
ssh -J bastion web1                      # hop through a bastion (same as ProxyJump in the config)
ssh -L 5433:db1:5432 bastion             # LOCAL forward: localhost:5433 → db1:5432 via bastion
ssh -R 9000:localhost:3000 host          # REMOTE forward: host:9000 → your localhost:3000
ssh -D 1080 host                         # SOCKS proxy on localhost:1080
ssh -N -f -L 5433:db1:5432 bastion       # -N no command, -f go to background (a pure tunnel)
ssh -O check host    ssh -O exit host    # ask the multiplexed master
```

Prefer **`-J` / `ProxyJump`** over agent forwarding to reach inner hosts: the bastion never sees your key.

---

## 5. Fleet automation

Run one command on many hosts, **in parallel**, with per-host output, a summary, and a useful exit status:

```bash
run_one() {                       # run_one HOST COMMAND...
    local host=$1; shift
    ssh "${SSH_OPTS[@]}" -n "$host" "$@" > "results/$host.out" 2> "results/$host.err"
    echo $? > "results/$host.rc"
}
export -f run_one; export SSH_OPTS_STR="..."          # xargs starts new shells: export what they need

grep -vE '^[[:space:]]*(#|$)' fleet.txt \
    | xargs -P 8 -I{} bash -c 'run_one "$@"' _ {} "$cmd"
```

Then print each host's output with a prefix (`sed "s/^/[$host] /"`), count successes, list failures with their status, and **return non-zero if any host failed**. `Code.sh` builds this as `fleet JOBS HOSTFILE COMMAND...`.

Design rules:

- Each job writes to **its own files**, never to a shared one (Lesson 33).
- Limit concurrency (`-P 8`); a thousand simultaneous logins can overload a bastion.
- Make remote commands **idempotent** (safe to run twice): `mkdir -p`, `systemctl enable --now`, `rsync`, `grep -q ... || echo ... >> file`.
- **Dry-run first** (print the commands, or run a read-only check).
- Use a **hosts file** with comments and blank lines; keep inventory in one place.
- Log the **start time, host, command, and status** of changes.

When you outgrow this (hundreds of hosts, dependencies, rollbacks), move to **Ansible** (agentless, uses SSH), **Fabric** (Python), or `pssh`/`parallel-ssh`. Bash remains perfect for glue and one-offs.

---

## 6. Security rules for automation

| Rule | Why |
|------|-----|
| one key per purpose, with **`authorized_keys` restrictions** (`command=`, `from=`, `no-pty`) | a stolen key can do very little |
| **passphrase + agent** for humans; unattended keys only on locked-down machines | |
| never `ForwardAgent yes` to hosts you do not fully trust | the host's root can use your agent |
| keep host-key checking **on** (`accept-new` for first contact) | prevents man-in-the-middle |
| **no passwords**: servers should have `PasswordAuthentication no` | brute-force protection |
| private keys mode **600**, never in Git, rotated when people leave | |
| use **ed25519** keys (or ECDSA/RSA ≥ 3072 bits) | |
| do not put secrets in remote commands (visible in `ps` there) | pass through stdin or files |
| use a **bastion** (`ProxyJump`), and consider SSH **certificates** at scale | central control of access |
| audit with `last`, `journalctl -u ssh`, and `ssh-keygen -lf authorized_keys` | |

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| `while read h; do ssh $h ...; done < file` | only the first host runs | `ssh -n` or `< /dev/null` |
| `ssh host ls "my dir"` | the remote shell splits it | `printf %q`, or quote inside quotes |
| expecting `$HOME` to be remote in double quotes | expanded locally | single quotes |
| a script hangs on a password prompt | no `BatchMode` | `-o BatchMode=yes` |
| script hangs on a dead host | no timeouts | `ConnectTimeout`, `ServerAliveInterval`, `timeout` |
| "WARNING: UNPROTECTED PRIVATE KEY FILE" | key mode too open | `chmod 600` |
| "REMOTE HOST IDENTIFICATION HAS CHANGED" | rebuilt server, or an attack | verify, then `ssh-keygen -R host` |
| `StrictHostKeyChecking=no` everywhere | no protection | `accept-new`, manage `known_hosts` |
| `Host *` placed first in the config | its values win over specific hosts | specific blocks first |
| status 255 treated as the remote command's | confusion | 255 = ssh failed; read stderr |
| remote `sudo` fails with "no tty" | needs a terminal | `ssh -t`, or configure `sudo` NOPASSWD for that command |
| output of parallel jobs mixed | shared stdout | per-host files, then merge with a prefix |
| `scp` with a remote glob or spaces | remote shell expansion | `rsync -e ssh`, quote carefully |
| `ssh -f` without `-N` | the command ends immediately | `-N` for pure tunnels |
| too many parallel logins | server refuses (`MaxStartups`) | `-P` limit, multiplexing |
| keys in a repository | leaked forever | `.gitignore`, secret scanning, rotate |

---

## ✅ Summary

- Keys: `ssh-keygen -t ed25519`, private **600**, `authorized_keys` options to restrict a key, `known_hosts` for host trust (`accept-new`, never turn checking off)
- `~/.ssh/config`: patterns, `ProxyJump`, keepalives, **multiplexing**; first match wins; **`ssh -G host`** shows the result offline
- Scripting flags: `BatchMode`, `ConnectTimeout`, `ServerAlive*`, `-n`; exit **255** = ssh failed, otherwise the remote status
- Three traps: the **remote shell parses** the command (use `printf %q`), **stdin** is eaten in loops (`-n`), and **no timeouts**
- Send scripts with `ssh host 'bash -s' -- args < script.sh` or a quoted here-doc; stream tar over ssh; `rsync -e ssh`
- Fleet runner: hosts file, `xargs -P`, per-host output files, prefixed summary, failures listed, non-zero exit
- Jump with `-J`; tunnel with `-L/-R/-D`; keep automation keys restricted

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
