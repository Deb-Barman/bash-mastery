<a name="top"></a>

# 📚 Course Index · Bash-for-beginner

**50 lessons · 11 levels · about 66 hours of hands-on practice**

[🏠 Project overview](/.github/README.md) · [▶️ Start with Lesson 1](lesson-01/Lesson-1.md)

---

## 🧭 Jump to a level

| Level | Focus | Lessons |
|---|---|---|
| 🟢 [1 · Survival](#level-1) | Move around the terminal | 1–4 |
| 🟡 [2 · Power Tools](#level-2) | Combine commands | 5–8 |
| 🟠 [3 · Real Scripting](#level-3) | Write programs | 9–14 |
| 🔴 [4 · Professional](#level-4) | Write safe, clean code | 15–19 |
| 🟣 [5 · Automation](#level-5) | Stop doing manual work | 20–22 |
| ⚫ [6 · Claude Level](#level-6) | Build real tools | 23–24 |
| ⚙️ [7 · Shell Internals](#level-7) | Understand how Bash thinks | 25–30 |
| 🧙 [8 · Data & Text Wizardry](#level-8) | Reshape any data | 31–36 |
| 🐳 [9 · Systems & DevOps](#level-9) | Run real machines | 37–42 |
| 🏗️ [10 · Engineering](#level-10) | Ship tested, secure projects | 43–47 |
| 🤖 [11 · AI-Era Mastery](#level-11) | Build an AI agent | 48–50 |

---

## 📂 Inside every lesson

| File | Use it to |
|---|---|
| `Lesson-N.md` | Learn the concepts, examples and gotchas |
| `Code.md` | Understand the script and try experiments |
| `Code.sh` | Run real, working code |
| `Resources.md` | Practise with exercises, answers and cheat sheets |

> [!TIP]
> Read → Run → Break → Practise. Redo two exercises from memory the next day.

---

<a name="level-1"></a>

## 🟢 Level 1 · Survival

*Move around the terminal · about 3.6 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [01](lesson-01/) | [Meet Bash: Your First Commands](lesson-01/Lesson-1.md) | `echo`, `pwd`, `ls`, `cd` |
| [02](lesson-02/) | [Files & Folders](lesson-02/Lesson-2.md) | `mkdir`, `touch`, `cp`, `mv`, `rm`, `cat` |
| [03](lesson-03/) | [Reading & Finding](lesson-03/Lesson-3.md) | `less`, `head`, `tail`, `wc`, `find`, `grep` |
| [04](lesson-04/) | [Help Yourself](lesson-04/Lesson-4.md) | `man`, `--help`, `type`, `PATH`, history, aliases |

[⬆️ Back to top](#top)

<a name="level-2"></a>

## 🟡 Level 2 · Power Tools

*Combine commands · about 4.1 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [05](lesson-05/) | [Pipes & Redirection](lesson-05/Lesson-5.md) | pipes, `>`, `>>`, `<` |
| [06](lesson-06/) | [Wildcards & Globbing](lesson-06/Lesson-6.md) | `*`, `?`, `[a-z]`, brace expansion |
| [07](lesson-07/) | [Text Tools](lesson-07/Lesson-7.md) | `sort`, `uniq`, `cut`, `tr`, `sed`, `awk` |
| [08](lesson-08/) | [Permissions & Users](lesson-08/Lesson-8.md) | `chmod`, `chown`, `sudo`, `umask` |

[⬆️ Back to top](#top)

<a name="level-3"></a>

## 🟠 Level 3 · Real Scripting

*Write programs · about 7.2 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [09](lesson-09/) | [Your First Real Script](lesson-09/Lesson-9.md) | shebang, running scripts, exit codes |
| [10](lesson-10/) | [Variables & Quoting](lesson-10/Lesson-10.md) | variables, quoting, `$(command)` |
| [11](lesson-11/) | [User Input & Arguments](lesson-11/Lesson-11.md) | `read`, `$1`, `$@`, `$#` |
| [12](lesson-12/) | [Conditions: Making Decisions](lesson-12/Lesson-12.md) | `if`, `[[ ]]`, `case` |
| [13](lesson-13/) | [Loops: Do It Again, and Again](lesson-13/Lesson-13.md) | `for`, `while`, `until` |
| [14](lesson-14/) | [Functions: Reusable Code](lesson-14/Lesson-14.md) | `local`, return values, reusable code |

[⬆️ Back to top](#top)

<a name="level-4"></a>

## 🔴 Level 4 · Professional

*Write safe, clean code · about 6.4 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [15](lesson-15/) | [Arrays](lesson-15/Lesson-15.md) | indexed and associative arrays |
| [16](lesson-16/) | [String Manipulation](lesson-16/Lesson-16.md) | `${var#}`, `${var%}`, `${var//}` |
| [17](lesson-17/) | [Error Handling](lesson-17/Lesson-17.md) | `set -euo pipefail`, `trap` |
| [18](lesson-18/) | [Argument Parsing](lesson-18/Lesson-18.md) | `getopts`, long options, subcommands |
| [19](lesson-19/) | [Regular Expressions](lesson-19/Lesson-19.md) | `grep -E`, `[[ =~ ]]`, `sed -E` |

[⬆️ Back to top](#top)

<a name="level-5"></a>

## 🟣 Level 5 · Automation

*Stop doing manual work · about 3.7 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [20](lesson-20/) | [Processes & Jobs](lesson-20/Lesson-20.md) | background jobs, `wait`, parallel work |
| [21](lesson-21/) | [Scheduling: Run It Without You](lesson-21/Lesson-21.md) | cron, systemd timers, locking |
| [22](lesson-22/) | [Networking & APIs](lesson-22/Lesson-22.md) | `curl`, `jq`, `ssh`, `rsync` |

[⬆️ Back to top](#top)

<a name="level-6"></a>

## ⚫ Level 6 · Claude Level

*Build real tools · about 3.5 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [23](lesson-23/) | [Real Projects](lesson-23/Lesson-23.md) | backup, log analyzer, scaffolder, deployer |
| [24](lesson-24/) | [Mastery](lesson-24/Lesson-24.md) | debugging, speed, portability, testing |

[⬆️ Back to top](#top)

<a name="level-7"></a>

## ⚙️ Level 7 · Shell Internals

*Understand how Bash thinks · about 7.8 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [25](lesson-25/) | [Expansions & Parameter Expansion Deep Dive](lesson-25/Lesson-25.md) | expansion order, `${...}`, `IFS`, globbing |
| [26](lesson-26/) | [Arithmetic & Math](lesson-26/Lesson-26.md) | `$(( ))`, number bases, random numbers |
| [27](lesson-27/) | [File Descriptors & Redirection Mastery](lesson-27/Lesson-27.md) | file descriptors, `exec`, here-docs |
| [28](lesson-28/) | [Subshells, Scope & Environment](lesson-28/Lesson-28.md) | subshells, scope, `export`, `declare` |
| [29](lesson-29/) | [Advanced Functions](lesson-29/Lesson-29.md) | namerefs, callbacks, recursion |
| [30](lesson-30/) | [Signals, Traps & Clean Shutdown](lesson-30/Lesson-30.md) | signals, traps, graceful shutdown |

[⬆️ Back to top](#top)

<a name="level-8"></a>

## 🧙 Level 8 · Data & Text Wizardry

*Reshape any data · about 8.3 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [31](lesson-31/) | [`sed` Deep Dive](lesson-31/Lesson-31.md) | addresses, the `s` command, in-place editing |
| [32](lesson-32/) | [`awk` as a Programming Language](lesson-32/Lesson-32.md) | records, fields, `BEGIN`/`END`, arrays |
| [33](lesson-33/) | [`find`, `xargs` & Parallel](lesson-33/Lesson-33.md) | `find` actions, `xargs`, job pools |
| [34](lesson-34/) | [JSON, CSV & YAML](lesson-34/Lesson-34.md) | `jq`, CSV, YAML |
| [35](lesson-35/) | [Dates, Time & Durations](lesson-35/Lesson-35.md) | epoch, UTC, time zones, `date -d` |
| [36](lesson-36/) | [Coreutils Power Tools](lesson-36/Lesson-36.md) | `sort`, `join`, `comm`, `diff`, `patch` |

[⬆️ Back to top](#top)

<a name="level-9"></a>

## 🐳 Level 9 · Systems & DevOps

*Run real machines · about 8.3 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [37](lesson-37/) | [System Inspection](lesson-37/Lesson-37.md) | processes, `/proc`, memory, disk, ports |
| [38](lesson-38/) | [Git Automation & Hooks](lesson-38/Lesson-38.md) | scriptable Git, hooks, `git bisect` |
| [39](lesson-39/) | [Archives, Checksums, Encryption & Snapshots](lesson-39/Lesson-39.md) | `tar`, compression, checksums, encryption |
| [40](lesson-40/) | [Docker & Containers from Bash](lesson-40/Lesson-40.md) | images, containers, health checks, cleanup |
| [41](lesson-41/) | [SSH & Remote Fleet Automation](lesson-41/Lesson-41.md) | keys, SSH config, parallel fleet runner |
| [42](lesson-42/) | [Services & Logs](lesson-42/Lesson-42.md) | systemd units, `journalctl`, `logrotate` |

[⬆️ Back to top](#top)

<a name="level-10"></a>

## 🏗️ Level 10 · Engineering

*Ship tested, secure projects · about 7.2 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [43](lesson-43/) | [Project Architecture](lesson-43/Lesson-43.md) | `bin/` + `lib/`, modules, layered config |
| [44](lesson-44/) | [Terminal UIs](lesson-44/Lesson-44.md) | ANSI colours, progress bars, key input |
| [45](lesson-45/) | [Testing & CI](lesson-45/Lesson-45.md) | `bats`, mocking, `shellcheck`, `shfmt` |
| [46](lesson-46/) | [Security Hardening](lesson-46/Lesson-46.md) | injection, input validation, temp files |
| [47](lesson-47/) | [Performance Engineering](lesson-47/Lesson-47.md) | measuring, avoiding forks |

[⬆️ Back to top](#top)

<a name="level-11"></a>

## 🤖 Level 11 · AI-Era Mastery

*Build an AI agent · about 6.2 hours*

| # | Lesson | Key topics |
|:-:|---|---|
| [48](lesson-48/) | [Bash + Python Together](lesson-48/Lesson-48.md) | safe argument passing, sharing JSON |
| [49](lesson-49/) | [Bash + AI: Talking to Claude from the Shell](lesson-49/Lesson-49.md) | Messages API, retries, streaming, secrets |
| [50](lesson-50/) | [Capstone: Build `mini-claude`, an Agent in Bash](lesson-50/Lesson-50.md) | agent loop, tool use, safety, testing |

[⬆️ Back to top](#top)

---

## ▶️ Run any lesson

```bash
cd Bash-for-beginner/lesson-10   # from the repository root
bash Code.sh                     # use bash, not sh
```

Scripts that create practice files work inside `~/bash-practice/` and clean up afterwards. To keep the files, comment out the `rm -r "$DEMO"` line near the bottom of the script.

The original roadmap for Lessons 1–24 is in [LESSON.md](LESSON.md).
