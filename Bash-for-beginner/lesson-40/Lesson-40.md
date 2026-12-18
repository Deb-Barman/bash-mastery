# Lesson 40 — Docker & Containers from Bash

**Level 9 · Systems & DevOps · Time: ~80 minutes**

---

## 🎯 What you will learn

- The container model in 5 minutes: **image**, **container**, **volume**, **network**
- The `docker` commands you script: `run`, `exec`, `ps`, `logs`, `inspect`, `cp`, `rm`, `build`
- **`--format`** templates and **`--filter`**: the scriptable way to read Docker's state
- A **wrapper function with a dry-run mode**, plus `exists` / `running` helpers
- **Waiting for health** with a timeout, and **label-based cleanup** (remove only what you created)
- Running tools in a container without installing them
- Writing a correct **`entrypoint.sh`** (`exec "$@"`, signals, `set -euo pipefail`)
- `docker compose` from scripts, and Podman

> The demo script **does not need Docker**: it writes a small *mock* `docker` program and runs the real lesson functions against it. Everything you learn works unchanged with the real thing, and the mock guarantees the demo never touches your containers.

---

## 1. The model

| Term | Meaning |
|------|---------|
| **Image** | a read-only template (a file system plus a start command), named `repo:tag`, e.g. `nginx:1.27` |
| **Container** | a **running (or stopped) instance** of an image: an isolated process with its own file system view |
| **Volume / bind mount** | storage that **outlives** the container (`-v name:/path` or `-v /host/path:/path`) |
| **Network** | how containers find each other (by **name** on a user-defined network) |
| **Registry** | where images are stored and pulled from (Docker Hub, GHCR, ...) |
| **Dockerfile** | the recipe to build an image |

A container is **not a virtual machine**: it shares the host kernel and is just a process with limits. When its main process exits, the container stops. That main process is **PID 1** inside, which matters for signals (section 7).

---

## 2. Commands you will script

```bash
docker run -d --name web -p 8080:80 nginx:1.27      # start in the background, publish host port 8080 → 80
docker run --rm -it alpine sh                        # interactive, removed when it exits
docker run --rm -v "$PWD":/work -w /work -u "$(id -u):$(id -g)" IMAGE cmd    # run a tool on your files
docker exec web nginx -t                             # run a command inside a RUNNING container (add -it for a shell)
docker logs --tail 50 -f web                         # last 50 lines, then follow
docker ps -a                                         # all containers (without -a: only running)
docker inspect web                                   # full JSON about one object
docker stats --no-stream                             # one-time CPU/memory snapshot
docker cp web:/etc/nginx/nginx.conf .                # copy files out/in
docker stop web && docker rm web                     # stop (SIGTERM, then SIGKILL after 10 s) and remove
docker build -t myapp:1.0 .                          # build an image from ./Dockerfile
docker images ; docker pull alpine:3 ; docker tag A B ; docker push B
docker system df                                     # disk used by images/containers/volumes
```

Important `run` options: `-d` background · `--rm` auto-remove · `--name` · `-p host:container` · `-v src:dst[:ro]` · `-e KEY=val` / `--env-file f` · `--network` · `--restart unless-stopped` · `-u uid:gid` · `-w dir` · `--memory 512m --cpus 1` · `--read-only` · `--label k=v` · `--init` (a tiny init that forwards signals and reaps zombies) · `--health-cmd ...`.

**Exit codes:** `docker run` returns the **container command's exit code**. `125` means Docker itself failed (for example *name already in use*), `126` the command cannot be executed, `127` command not found. `docker wait NAME` prints a stopped container's exit code.

> 🐍 **Python bridge:** the Docker SDK does the same: `client = docker.from_env(); client.containers.run("alpine", "echo hi", remove=True)`. From Bash you drive the **CLI**; the rules for scripting it are the ones below.

---

## 3. Reading state: `--format` and `--filter`

Never parse the pretty table of `docker ps`. Ask for exactly the fields you need with a **Go template**:

```bash
docker ps -a --format '{{.Names}}'                       # names, one per line
docker ps -a --format '{{.Names}} {{.Image}} {{.Status}}'
docker ps -aq                                            # -q = IDs only (good for `docker rm $(...)`)
docker ps -a --filter label=app=demo --filter status=exited --format '{{.Names}}'
docker inspect -f '{{.State.Status}}' web                # running | exited | created | paused ...
docker inspect -f '{{.State.Health.Status}}' web         # starting | healthy | unhealthy (error if no HEALTHCHECK)
docker inspect -f '{{.NetworkSettings.IPAddress}}' web
docker inspect -f '{{json .Config.Env}}' web | jq -r '.[]'        # JSON → jq (Lesson 34)
docker ps -a --format '{{json .}}' | jq -r '.Names'
mapfile -t names < <(docker ps -a --format '{{.Names}}')           # into a Bash array
```

Helper functions every script needs:

```bash
container_exists()  { docker inspect "$1" > /dev/null 2>&1; }
container_running() { [[ $(docker inspect -f '{{.State.Status}}' "$1" 2> /dev/null) == running ]]; }
```

---

## 4. A wrapper with a dry-run mode

Route every Docker call through **one** function. You get a single place to add logging, `sudo`, Podman support, and a **dry run** that prints instead of running:

```bash
DOCKER=${DOCKER:-docker}
DRY_RUN=${DRY_RUN:-0}

dk() {
    if (( DRY_RUN )); then
        printf '[dry-run] docker'; printf ' %q' "$@"; printf '\n'
    else
        "$DOCKER" "$@"
    fi
}

DRY_RUN=1 dk run -d --name web -p 8080:80 nginx:1.27
```

`printf ' %q'` prints each argument **shell-quoted**, so a path with a space shows as `/my\ data` and the line can be pasted back into a terminal. Build argument lists in **arrays**, not strings:

```bash
args=(run -d --name "$name" --label app=demo)
[[ -n ${PORT:-} ]] && args+=(-p "$PORT:80")
dk "${args[@]}" "$image"
```

---

## 5. Health, waiting, and cleanup

### Wait for a container to be healthy

`docker run -d` returns **immediately**, long before the program inside is ready. Wait, with a timeout:

```bash
wait_healthy() {                       # wait_healthy NAME TIMEOUT_SECONDS
    local name=$1 timeout=$2 status i
    for (( i = 0; i < timeout * 10; i++ )); do
        status=$(docker inspect -f '{{.State.Health.Status}}' "$name" 2> /dev/null) || { echo "no such container"; return 2; }
        case $status in
            healthy) return 0 ;;
            none)    echo "no health check defined"; return 3 ;;
        esac
        sleep 0.1
    done
    echo "timed out (last status: $status)"; return 1
}
```

Define the check in the image: `HEALTHCHECK --interval=5s --timeout=3s CMD curl -fsS http://localhost:8080/health || exit 1`. Without a health check, wait for the **port** instead: `until (exec 3<> /dev/tcp/127.0.0.1/8080) 2> /dev/null; do sleep 0.2; done` (Lesson 27), and always limit the loop.

### Clean up only what is yours

Give your containers a **label** and delete by label, never everything:

```bash
docker run -d --label app=demo --name web nginx
docker ps -a --filter label=app=demo --format '{{.Names}}' | xargs -r docker rm -f
trap 'docker rm -f web > /dev/null 2>&1' EXIT          # tests: always clean up (Lesson 30)
```

| Command | Effect | Script rule |
|---------|--------|-------------|
| `docker container prune -f --filter "until=24h"` | removes old stopped containers | acceptable, with a filter |
| `docker image prune -f` | removes dangling images | acceptable |
| `docker system prune -a --volumes` | removes **all** unused images and volumes | **never** in a script |
| `docker rm -f $(docker ps -aq)` | removes **every** container | never |

`docker volume` holds data (databases!): do not prune volumes automatically.

---

## 6. Running tools without installing them

```bash
docker run --rm -u "$(id -u):$(id -g)" -v "$PWD":/work -w /work koalaman/shellcheck:stable shellcheck script.sh
docker run --rm -v "$PWD":/work -w /work python:3.12-slim python -m json.tool data.json
docker run --rm -i alpine:3 sh -c 'cat' < file          # -i passes your stdin in
```

- `-v "$PWD":/work` mounts the current folder; `-w /work` starts there.
- **`-u "$(id -u):$(id -g)"`** makes files created in the container belong to **you**, not root.
- `--rm` leaves nothing behind. Pin versions (`:3.12-slim`), not `latest`, for repeatable results.
- Add `:ro` to a mount that must not be modified: `-v "$PWD":/work:ro`.

---

## 7. Shell scripts inside containers

### `entrypoint.sh`

```bash
#!/usr/bin/env bash
set -euo pipefail
: "${APP_ENV:?APP_ENV must be set}"      # fail fast on missing configuration
echo "starting in $APP_ENV mode"
# ...render config files, wait for the database, run migrations...
exec "$@"                                # REPLACE this shell with the real program
```

With `ENTRYPOINT ["/entrypoint.sh"]` and `CMD ["myserver", "--port", "8080"]` in the Dockerfile, `exec "$@"` runs the command from `CMD`.

**Why `exec` matters:** the container's PID 1 receives `docker stop`'s `SIGTERM`. If the script runs the server as a *child* (no `exec`), the shell stays PID 1, does **not** forward the signal, and Docker kills everything after 10 seconds. With `exec`, the **server is PID 1** and shuts down cleanly. Add `--init` (or `tini`) if your program does not reap child processes.

Other rules for container scripts: write to stdout/stderr (so `docker logs` works), keep **secrets out of the image** (use env vars at run time, secrets, or mounted files), run as a **non-root** `USER`, use a `.dockerignore`, install `bash` explicitly on Alpine (it ships only `sh`), and in a Dockerfile use the **JSON (exec) form** of `ENTRYPOINT`/`CMD` so signals are not swallowed by an extra `sh -c`.

---

## 8. Compose and Podman

```bash
docker compose up -d --wait            # start the stack and wait until services are healthy
docker compose ps --format json | jq -r '.Name'
docker compose logs --tail 20 web
docker compose exec web sh
docker compose down -v                 # stop and remove containers AND named volumes
docker compose config                  # print the final, merged configuration (great for debugging)
docker compose -f compose.yml -f compose.test.yml up --abort-on-container-exit --exit-code-from tests
```

`--exit-code-from tests` makes `compose` return the exit code of the `tests` service, which is how you run **integration tests in CI**. **Podman** is a daemonless, rootless drop-in: `alias docker=podman`, or set `DOCKER=podman` in the wrapper above. Use `docker ps --format` templates in the same way.

---

## ⚠️ Gotchas

| Mistake | Effect | Fix |
|---------|--------|-----|
| parsing `docker ps` table output | breaks on spacing and versions | `--format`, `-q`, `inspect -f` |
| `docker run -d` then using the service at once | not ready yet | `wait_healthy` / wait for the port, with a timeout |
| `docker system prune -a --volumes` in a script | deletes other projects' data | label + filter, never global prune |
| container names hard-coded | collisions between runs | random suffix, or `--rm` and cleanup traps |
| `docker exec -it` in a script or CI | "the input device is not a TTY" | drop `-t` (`-i` only) |
| files created as root in a mounted folder | cannot delete them | `-u "$(id -u):$(id -g)"` |
| `latest` tags | surprise upgrades | pin versions |
| shell-form `CMD myserver` / script without `exec` | no signal handling, slow stop | JSON form, `exec "$@"`, `--init` |
| secrets in `ENV`/`ARG` in the Dockerfile | visible in image history | runtime env, mounted secrets |
| `-p 8080:80` when 8080 is busy | start fails (exit 125) | pick a free port or let Docker choose (`-p 80`, then `docker port`) |
| relying on `localhost` between containers | it is the container itself | use the service **name** on a user network |
| data inside the container | lost with `docker rm` | volumes |
| `docker logs` huge | disk fills | `--tail`, log rotation options |
| Alpine image with a Bash script | `bash: not found` | `apk add bash` or write POSIX `sh` |
| `docker rm -f $(docker ps -aq)` | removes everything | filter by label |
| no `--rm` for throw-away runs | stopped containers pile up | `--rm` |
| non-tty output with colours | escape codes in logs | `NO_COLOR=1` or check `[ -t 1 ]` |

---

## ✅ Summary

- A **container** is an isolated process from an **image**; data that must live on belongs in **volumes**
- Script with `docker run/exec/logs/inspect/ps/rm`, and read state with **`--format`**, **`-q`**, **`--filter`**, `inspect -f`, `{{json .}}` + `jq`
- Route calls through a **`dk` wrapper** with `DRY_RUN` and `printf %q`; build arguments in **arrays**
- `run -d` returns early: **wait for health** (or the port) with a **timeout**
- Clean up by **label**; never global-prune; use `--rm` and `trap ... EXIT`
- Run tools in containers with `-v "$PWD":/work -w /work -u "$(id -u):$(id -g)" --rm`
- In `entrypoint.sh`: `set -euo pipefail`, validate config, **`exec "$@"`**, JSON-form `ENTRYPOINT`
- `docker compose up -d --wait`, `down -v`, `--exit-code-from` for tests; Podman is a drop-in

## ➡️ Next

Open **`Code.md`**, run **`Code.sh`**, then do the exercises in **`Resources.md`**.
