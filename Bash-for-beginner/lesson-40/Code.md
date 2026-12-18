# Lesson 40 — Code Explained

**Run it:**

```bash
bash Code.sh
```

Takes about **1 second**. Safe, and it **does not need Docker**. The script writes a small program called `bin/docker` (a **mock**) into `~/bash-practice/lesson40-demo/bin/`, and the lesson's functions call that mock through the variable `DOCKER`. The mock stores one file per "container" in a state folder and understands just enough: `run`, `ps` (with `-a`, `-q`, `--filter`, `--format`), `inspect -f`, `stop`, `rm`, `logs`, `version`.

Why a mock? Docker may not be installed, and a demo must never delete your real containers. Because the functions only use `"$DOCKER"`, you can point them at the real program with `DOCKER=docker` and they work unchanged. Part 8 does a tiny **read-only** check of the real Docker if (and only if) it is installed and running.

Helpers: `check` prints `what -> result`, `yesno CMD...` turns success into `yes`/`no`.

---

## The mock in one minute

- `docker run -d --name N --label L --health-after K IMAGE` creates `state/N` containing the image, status `Up 1 second`, the label, the number of health checks after which it becomes healthy, and an inspection counter. It prints a 12-character ID (a SHA-256 of the name) and refuses a duplicate name with **exit 125**, like the real Docker.
- `ps` reads the state files, filters, and fills a **template**: `{{.Names}}`, `{{.Image}}`, `{{.Status}}`, `{{.ID}}` are replaced by simple Bash substitutions.
- `inspect -f '{{.State.Status}}'` prints `running` or `exited`; `{{.State.Health.Status}}` returns `starting` until the counter reaches `--health-after`, then `healthy`; `none` when no health check was requested; a missing container gives an error and exit 1.

---

## Part 1: the wrapper and dry run

`dk` runs `"$DOCKER" "$@"`, or, when `DRY_RUN=1`, **prints** the command with `printf ' %q'`. The output shows `-v /my\ data:/data`: the space is escaped, so the line can be pasted into a terminal. Real scripts route *every* call through such a function.

---

## Part 2: existence and state

| Check | Result |
|-------|--------|
| `container_exists web` before creating | `no` (`inspect` fails) |
| `run -d --name web ...` | prints a 12-character ID |
| `container_exists` / `container_running` | `yes` / `yes` |
| a second `run` with the same name | **status 125**: Docker itself refused |
| after `stop web`: `container_status` | `exited` |
| `container_status ghost` | `missing` (the `|| echo missing` fallback) |

---

## Part 3: `--format` and `--filter`

Three containers exist: `web` (stopped, label `app=demo`), `db` (running, `app=demo`, health check), `cache` (running, `app=other`).

| Command | Result |
|---------|--------|
| `ps -a --format '{{.Names}}'` | `cache db web` |
| `ps` (no `-a`) | only the running ones: `cache db` |
| `{{.Names}} {{.Image}}` | `cache redis:7`, `db postgres:16`, `web nginx:1.27` |
| `--filter label=app=demo` | `db web` |
| `--filter status=Exited` | `web` |
| `ps -a -q \| wc -l` | `3` (IDs only, one per container) |
| `mapfile -t names < <(...)` | a Bash array with 3 items |

The mock accepts options **one at a time** (`-a -q`, not `-aq`); the real Docker accepts both.

---

## Part 4: waiting for health

`wait_healthy NAME SECONDS` polls `inspect -f '{{.State.Health.Status}}'` up to `SECONDS * 10` times:

| Container | Result | Exit status |
|-----------|--------|-------------|
| `db` (healthy after 3 inspections) | `healthy after 3 checks` | 0 |
| `cache` (no health check) | `no health check defined` | 3 |
| `ghost` | `no such container` | 2 |
| `slow` (needs 100 000 inspections) | `timed out (last status: starting)` after 1 second | 1 |

Every path returns a **distinct status**, and the loop is **bounded**: a wait without a timeout can hang a script forever.

---

## Part 5: label-based cleanup

`cleanup_app demo` lists containers with `--filter label=app=demo` and removes each with `rm -f`, counting them: `removed 2` (`web` and `db`). The others, `cache` and `slow`, **survive**. Removing a container that does not exist fails cleanly with status 1. The script's last line is the key rule: never use `docker system prune -a --volumes` in a script.

---

## Part 6: tools in containers

`tool_in_container IMAGE CMD...` builds the standard line: `--rm -u UID:GID -v "$PWD:/work" -w /work IMAGE CMD`, in dry-run mode, so you can **see** the command without Docker. The script masks your real folder and user IDs (`$PWD`, `UID:GID`) so the output is the same everywhere. Two examples: `shellcheck` and `python -m json.tool`.

---

## Part 7: `entrypoint.sh`

The script writes the file from the lesson and runs it:

- `: "${APP_ENV:?APP_ENV must be set}"` with no variable stops the script immediately with a clear message (`APP_ENV: APP_ENV must be set`)
- with `APP_ENV=prod` it prints `starting in prod mode (entrypoint pid=NNN)` and then runs the given command
- **`exec "$@"` replaces the shell**: a command that prints its own PID shows the **same PID** as the entrypoint (`yes`). That is why the real server becomes PID 1 in a container and receives `docker stop`'s signal directly

---

## Part 8: real Docker, read-only

If `docker info` succeeds, the script prints only the **major version** of the client and checks that `docker ps` works. Otherwise it says so and moves on. Nothing is created, changed, or deleted.

---

## 🧪 Experiments

1. Run the script with `DRY_RUN=1` exported and see which parts change.
2. Extend the mock with `docker port NAME` and use it in a `wait_for_port` function.
3. Write `docker_ids_by_label LABEL` that prints container names as a Bash array and test it with the mock.
4. Make `wait_healthy` print a dot every second and return the number of seconds waited.
5. If you have Docker: set `DOCKER=docker` and run Parts 2-5 with a real `nginx:alpine`, `--label app=lesson40`, and then clean up by label.
6. Write a `Dockerfile` for a tiny Bash app with `ENTRYPOINT ["/entrypoint.sh"]` and `CMD ["./app.sh"]`.
7. Write `compose.yml` for two services and a test runner with `--exit-code-from`.
8. 🐍 Write `container_running` with the Python Docker SDK and compare it with the Bash version.

---

## ✅ New words in this file

`docker run -d --rm --name -p -v -e -u -w --label --init` · `exec` `logs` `ps -a -q --filter --format` `inspect -f` `stop` `rm -f` `cp` `build` `stats` · `{{.Names}}` `{{.State.Status}}` `{{.State.Health.Status}}` `{{json .}}` · `HEALTHCHECK` · `ENTRYPOINT` `CMD` · `exec "$@"` · `DRY_RUN` · `printf %q` · `docker compose up --wait down -v config` · exit codes `125 126 127` · `DOCKER=podman`
