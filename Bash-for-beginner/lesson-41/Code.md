# Lesson 41 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **1 second**. Safe: it works in `~/bash-practice/lesson41-demo`, **never opens a network connection**, and never reads or writes your `~/.ssh`. Real tools are used only **offline**: `ssh-keygen` (makes keys in the demo folder) and `ssh -F FILE -G HOST` (prints the settings ssh *would* use, without connecting). Everything that "connects" goes to a **mock `ssh`** that the script writes into `bin/ssh`. Parts that need the real tools are skipped if they are missing (`openssh-client`).

---

## Part 1: keys

| Line | Result |
|------|--------|
| `ssh-keygen -q -t ed25519 -N '' -f demo_key` | creates `demo_key` and `demo_key.pub` (no passphrase, demo only) |
| private key mode | `600` |
| public key type | `ssh-ed25519` |
| `ssh-keygen -lf` | `256 SHA256:... (ED25519)`: bits, fingerprint, type |
| `ssh-keygen -y -f demo_key` | rebuilds the public key: it matches `demo_key.pub` |
| after `chmod 644 demo_key` | the tools refuse it with `UNPROTECTED PRIVATE KEY FILE`; the script restores `600` |

**authorized_keys:** the script writes a line with options in front of the key (`command=`, `from=`, `no-port-forwarding`, `no-agent-forwarding`, `no-pty`); `ssh-keygen -lf authorized_keys` can read it. **known_hosts:** two entries are built from the demo public key (one with a non-default port written as `[host]:2222`); `ssh-keygen -F` finds each, and `ssh-keygen -R` removes one (`0 lines left for build1`).

---

## Part 2: `ssh -G`

The script writes `ssh_config` with `bastion`, `web*`, `db1`, and `*` blocks, and a helper `cfg HOST OPTION` that runs `ssh -F ssh_config -G HOST` and picks one value with `awk`:

| Query | Result | Why |
|-------|--------|-----|
| `web1 user` | `deploy` | the `Host web*` block |
| `web1 port` | `2222` | same block |
| `web1 proxyjump` | `bastion` | same block |
| `web1 hostname` | `web1` | no `HostName` given, so the name itself |
| `db1 hostname` / `user` | `10.0.5.20` / `admin` | the `Host db1` block |
| `db1 port` | `22` | default |
| `unknownhost user` | `fallbackuser` | only `Host *` matches |
| `web1 user` is not `fallbackuser` | yes | **first match wins** for each option |
| `serveraliveinterval` × `countmax` | `30s x 3` | set in `Host *`, applies to every host |
| `controlmaster` / `controlpersist` | `auto / 600` | multiplexing; `10m` is shown as 600 seconds |
| `-o Port=22` on the command line | `22` | the command line beats the file |
| `-J other.example` | `other.example` | a one-off jump host |

---

## The mock `ssh`

It accepts and ignores common options (`-o X`, `-p N`, `-n`, `-T`...), takes the host name, and then behaves like a real server in the ways that matter:

- host names starting with `down` print `Connection timed out` and exit **255**; names starting with `denied` print `Permission denied (publickey).` and exit **255**
- for other hosts it **joins the arguments with spaces and lets a shell parse them**, exactly like the real remote side (this is what makes the quoting lessons real), with the variable `FAKE_HOST` set to the host name
- unless `-n` was given it then **drains stdin** (`cat > /dev/null`), reproducing the real ssh habit that causes the loop bug in Part 4

A tiny helper `rs` calls it with `-n`, the right default for scripts.

---

## Part 3: quoting

| Call | What the remote side sees |
|------|---------------------------|
| `ssh web1 ls "my dir"` | `ls my dir`: two arguments, so `cannot access 'my'` |
| `ssh web1 'ls "my dir"'` | the quotes travel as text: `file1 file2` |
| `ssh web1 "ls $(printf '%q' "$d")"` | `printf %q` writes `my\ dir`: works for any value |
| `ssh web1 "echo $v"` | `$v` is expanded **locally** first: `a b` |
| `ssh web1 'echo "running on $FAKE_HOST"'` | single quotes: `$FAKE_HOST` is expanded **remotely**: `running on web1` |
| `ssh web2 "echo $(printf '%q' "$v") is on \$FAKE_HOST"` | both: local value, remote variable (`\$` keeps it for the remote side) |

---

## Part 4: the stdin trap

Three loops over `hosts.txt` (web1, web2, db1):

| Loop | Output |
|------|--------|
| `while read h; do ssh $h ...; done < hosts.txt` | **only `web1`**: ssh drained the rest of the file |
| the same with `ssh -n` | all three hosts |
| `mapfile -t HOSTS < hosts.txt` then a `for` loop (with `< /dev/null`) | all three: the list is in memory, not on stdin |

This bug is silent: no error, no warning, the script simply processes fewer hosts than you expected.

---

## Part 5: exit codes

| Situation | Status |
|-----------|--------|
| the remote command runs `exit 7` | `7`: ssh passes the remote status through |
| unreachable host (`down1`) | `255` |
| authentication failure (`denied1`) | `255` |

`describe_rc` turns the numbers into words: `0 ok`, `255 ssh/connection problem`, anything else `remote command failed (N)`. Because 255 covers several problems, the script keeps each host's **stderr** separately.

---

## Part 6: the fleet runner

`fleet.txt` has comments, blank lines, and five hosts: `web1`, `web2`, `db1`, `down1`, `denied1`.

1. `grep -vE '^[[:space:]]*(#|$)'` removes comments and blank lines
2. `xargs -P 3 -I{} bash -c 'run_one "$@"' _ {} "$@"` runs up to three hosts at once; `run_one` is **exported** (`export -f`) so the new shells can see it
3. each host writes `results/HOST.out`, `.err`, `.rc`; nothing is shared between jobs
4. the loop prints each host's output with a `[host] ` prefix (in sorted order, so the output is stable even though jobs finish in any order), counts successes, and lists failures with their status

Result: `3 ok, 2 failed (denied1:255 down1:255)`, and the function **returns non-zero** because some hosts failed. The script then shows that `down1.err` holds the timeout message and the `.rc` files hold `0` and `255`.

---

## Part 7: sending a script

`ssh web1 'bash -s' -- first second < report.sh` feeds the script through stdin; `bash -s` reads it, and the arguments after `--` become `$1` and `$2`: `host=web1 arg1=first arg2=second`. A here-doc with a **quoted marker** (`<<'EOF'`) sends text exactly as written: the remote side sees `FAKE_HOST=db1` because the variable is expanded there.

---

## Part 8: timeouts

`timeout 1 bin/slowhost` (a command that sleeps 5 s) is stopped after 1 second with status **124**. With real ssh, combine three layers: `ConnectTimeout` (connecting), `ServerAliveInterval` (a connection that died), and `timeout N ssh ...` (the whole job).

---

## 🧪 Experiments

1. Add `denied2` and `down2` to `fleet.txt` and change the summary to group failures by cause.
2. Make `fleet` accept `-P N` as the first argument and a `--dry-run` that prints the commands.
3. Add a `retry` wrapper (Lesson 29) so that a host that returns 255 is tried twice.
4. Generate a second key and write an `authorized_keys` line limited to `from="192.168.1.0/24"`.
5. In `ssh_config` move `Host *` to the top and run `cfg web1 user` again: see the first-match rule bite.
6. Use `printf %q` to build a remote `grep` command for a pattern containing spaces and a quote.
7. With real servers: set up `ControlMaster auto`, time ten consecutive `ssh host true` calls with and without it.
8. 🐍 Write the fleet runner with Python's `concurrent.futures` and `subprocess`, and compare.

---

## ✅ New words in this file

`ssh-keygen -t ed25519 -N -C -f -l -y -F -R` · `ssh -F -G -n -T -t -q -o -J -L -R -D -N -f -O` · `-o BatchMode=yes ConnectTimeout ServerAliveInterval StrictHostKeyChecking=accept-new` · `ssh-copy-id` `ssh-agent` `ssh-add` `ssh-keyscan` · `~/.ssh/config`: `Host HostName User Port IdentityFile IdentitiesOnly ProxyJump ControlMaster ControlPath ControlPersist ForwardAgent Include Match` · `authorized_keys` options `command= from= no-pty` · `known_hosts` · exit status `255` · `printf %q` · `ssh host 'bash -s' -- args` · `xargs -P` · `export -f` · `timeout`
