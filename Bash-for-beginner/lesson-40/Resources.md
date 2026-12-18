# Lesson 40 — Resources

## 📋 Cheat Sheet

**Core commands**

```bash
docker run -d --name N -p HOST:CTR -v SRC:DST -e K=v --label app=x --restart unless-stopped IMAGE
docker run --rm -it IMAGE sh                              docker run --rm -u "$(id -u):$(id -g)" -v "$PWD":/work -w /work IMAGE cmd
docker exec [-it] N cmd        docker logs --tail 50 -f N       docker cp N:/path .        docker stats --no-stream
docker ps [-a] [-q] [--filter label=k=v] [--filter status=exited] [--format '{{.Names}}']
docker inspect -f '{{.State.Status}}' N       docker inspect -f '{{.State.Health.Status}}' N
docker stop N && docker rm N   (rm -f)         docker build -t name:tag .       docker images / pull / tag / push
docker system df               docker container prune -f --filter until=24h     docker image prune -f
```

**Templates:** `{{.Names}} {{.Image}} {{.Status}} {{.ID}} {{.Ports}}` · `{{json .}}` → `jq` · `{{.State.Status}}` `{{.State.Health.Status}}` · `{{.NetworkSettings.IPAddress}}`

**Exit codes of `docker run`:** the container's own · `125` Docker failed · `126` cannot execute · `127` not found

**Patterns**

```bash
dk() { if (( DRY_RUN )); then printf '[dry-run] docker'; printf ' %q' "$@"; printf '\n'; else "${DOCKER:-docker}" "$@"; fi; }
container_exists()  { docker inspect "$1" > /dev/null 2>&1; }
container_running() { [[ $(docker inspect -f '{{.State.Status}}' "$1" 2> /dev/null) == running ]]; }
mapfile -t names < <(docker ps -a --format '{{.Names}}')
docker ps -a --filter label=app=demo --format '{{.Names}}' | xargs -r docker rm -f
trap 'docker rm -f "$name" > /dev/null 2>&1' EXIT
```

**entrypoint.sh:** `set -euo pipefail` · `: "${VAR:?message}"` · setup · **`exec "$@"`** · Dockerfile: `ENTRYPOINT ["/entrypoint.sh"]` `CMD ["server"]` (JSON form) · `HEALTHCHECK CMD curl -fsS localhost:8080/health || exit 1`

**Compose:** `docker compose up -d --wait` · `ps` · `logs` · `exec` · `down -v` · `config` · `up --abort-on-container-exit --exit-code-from tests`

**Never in a script:** `docker system prune -a --volumes` · `docker rm -f $(docker ps -aq)` · `latest` tags in CI

---

## 🏋️ Exercises

You do **not** need Docker. Create a tiny stand-in program and point the scripts at it with `DOCKER`:

```bash
mkdir -p ~/bash-practice/ex40 && cd ~/bash-practice/ex40
cat > fakedocker << 'EOF'
#!/usr/bin/env bash
case "$*" in
  "ps -a --format {{.Names}}")               printf '%s\n' cache db web ;;
  "ps --format {{.Names}}")                  printf '%s\n' cache web ;;
  "inspect -f {{.State.Status}} web")        echo running ;;
  "inspect -f {{.State.Status}} cache")      echo running ;;
  "inspect -f {{.State.Status}} db")         echo exited ;;
  "inspect -f {{.State.Health.Status}} web") echo healthy ;;
  "inspect web"|"inspect db"|"inspect cache") echo '{}' ;;
  *) echo "fakedocker: no such object or unknown command: $*" >&2; exit 1 ;;
esac
EOF
chmod +x fakedocker
export DOCKER="$PWD/fakedocker"
```

**Level A: Easy**
1. Write `dk` that runs `"$DOCKER" "$@"`, or **prints** the quoted command when `DRY_RUN=1`.
2. Use dry-run to print the command for `run -d --name "my web" -p 8080:80 nginx:1.27`.
3. Write `container_exists NAME` (success if `inspect` works).
4. Put the names of **running** containers into a Bash array and print how many there are.

**Level B: Medium**
5. Write `container_running NAME`.
6. Write `container_status NAME` that prints the state, or `missing`.
7. Build the argument array for a run command where `-p "$PORT:80"` is added **only** when `PORT` is set. Print it in dry-run mode.
8. Print the names of containers that exist but are **not running** (compare the two `ps` lists).
9. Write the dry-run command that runs `shellcheck` from the image `koalaman/shellcheck:stable` on `script.sh` with your user ID and the current folder mounted.
10. Write `entrypoint.sh` that requires `APP_ENV`, prints a message, and then `exec`s its arguments. Test both cases.

**Level C: Challenge**
11. Write `wait_healthy NAME SECONDS` with the return codes `0` healthy, `1` timeout, `2` no such container, `3` no health check. Test it against `web` (healthy) and `db` (the stub has no health status for it).
12. Write `cleanup_label LABEL` that, for each name from `ps -a`, **prints** (dry-run) the `rm -f` command. Explain why it must not remove everything.
13. Write `run_checked IMAGE CMD...` that runs a container and reports different messages for exit code `125` (Docker error), `126/127` (command problem), `0` (OK), and anything else (the program failed).
14. Write a `Dockerfile` (text only) for a Bash app with the entrypoint script, a non-root user, and a health check, using the **JSON form** for `ENTRYPOINT`/`CMD`.
15. Write `retry N CMD...` and use it (dry-run) for `docker pull`.
16. (Think!) Why is `docker run -d` followed by an immediate `curl` unreliable?
17. (Think!) Why does `exec "$@"` in an entrypoint matter for `docker stop`?
18. (Think!) Why is `-u "$(id -u):$(id -g)"` important when you mount your folder?
19. (Think!) Why should scripts use `--format`/`inspect -f` instead of parsing `docker ps` output?
20. 🐍 Write `container_running` with the Python Docker SDK.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# 1
DRY_RUN=${DRY_RUN:-0}
dk() {
    if (( DRY_RUN )); then
        printf '[dry-run] docker'; printf ' %q' "$@"; printf '\n'
    else
        "$DOCKER" "$@"
    fi
}

# 2
DRY_RUN=1 dk run -d --name "my web" -p 8080:80 nginx:1.27
# [dry-run] docker run -d --name my\ web -p 8080:80 nginx:1.27

# 3
container_exists() { "$DOCKER" inspect "$1" > /dev/null 2>&1; }
container_exists web && echo yes; container_exists ghost || echo no

# 4
mapfile -t running < <("$DOCKER" ps --format '{{.Names}}')
echo "${#running[@]} running: ${running[*]}"

# 5
container_running() { [[ $("$DOCKER" inspect -f '{{.State.Status}}' "$1" 2> /dev/null) == running ]]; }

# 6
container_status() { "$DOCKER" inspect -f '{{.State.Status}}' "$1" 2> /dev/null || echo missing; }
container_status db; container_status ghost

# 7
PORT=8080
args=(run -d --name demo)
[[ -n ${PORT:-} ]] && args+=(-p "$PORT:80")
DRY_RUN=1 dk "${args[@]}" nginx:1.27

# 8
comm -23 <("$DOCKER" ps -a --format '{{.Names}}' | sort) <("$DOCKER" ps --format '{{.Names}}' | sort)     # db

# 9
DRY_RUN=1 dk run --rm -u "$(id -u):$(id -g)" -v "$PWD":/work -w /work koalaman/shellcheck:stable shellcheck script.sh

# 10
cat > entrypoint.sh << 'EOS'
#!/usr/bin/env bash
set -euo pipefail
: "${APP_ENV:?APP_ENV must be set}"
echo "starting in $APP_ENV mode"
exec "$@"
EOS
chmod +x entrypoint.sh
./entrypoint.sh echo hi || echo "refused (status $?)"
APP_ENV=prod ./entrypoint.sh echo hi

# 11
wait_healthy() {
    local name=$1 timeout=$2 status i
    for (( i = 0; i < timeout * 10; i++ )); do
        status=$("$DOCKER" inspect -f '{{.State.Health.Status}}' "$name" 2> /dev/null) || { echo "no such container"; return 2; }
        case $status in
            healthy) echo "healthy"; return 0 ;;
            none)    echo "no health check"; return 3 ;;
        esac
        sleep 0.1
    done
    echo "timed out"; return 1
}
wait_healthy web 2; echo "status $?"        # healthy, 0
wait_healthy db 1;  echo "status $?"        # the stub fails for db → "no such container", 2

# 12
cleanup_label() {      # a real version filters:  ps -a --filter "label=app=$1"
    local n
    while IFS= read -r n; do
        DRY_RUN=1 dk rm -f "$n"
    done < <("$DOCKER" ps -a --format '{{.Names}}')
}
cleanup_label demo
# Without the label filter (as in the stub) this would remove EVERY container, including
# other projects'. The filter limits the damage to what you created.

# 13
run_checked() {
    "$DOCKER" run --rm "$@"
    local rc=$?
    case $rc in
        0)       echo "ok" ;;
        125)     echo "Docker itself failed (daemon, name or port problem)" >&2 ;;
        126|127) echo "the command inside the container cannot run (permission / not found)" >&2 ;;
        *)       echo "the program failed with status $rc" >&2 ;;
    esac
    return "$rc"
}

# 14
cat > Dockerfile << 'EOS'
FROM debian:12-slim
RUN apt-get update && apt-get install -y --no-install-recommends bash curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home app
COPY entrypoint.sh app.sh /usr/local/bin/
USER app
HEALTHCHECK --interval=10s --timeout=3s CMD curl -fsS http://localhost:8080/health || exit 1
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["/usr/local/bin/app.sh"]
EOS

# 15
retry() {
    local times=$1 n=1; shift
    until "$@"; do
        (( n >= times )) && { echo "gave up after $n tries" >&2; return 1; }
        (( n++ )); sleep 1
    done
}
DRY_RUN=1 retry 3 dk pull alpine:3

# 16
# `run -d` returns as soon as the container is CREATED. The program inside needs time to
# start and open its port, so an immediate curl usually fails. Wait for the health status
# or for the port, with a timeout.

# 17
# docker stop sends SIGTERM to PID 1. With `exec "$@"` the server replaces the shell and
# IS PID 1, so it receives the signal and can shut down cleanly. Without exec the shell
# stays PID 1 and does not forward it; Docker waits 10 s and then kills everything.

# 18
# Without it the container runs as root and creates root-owned files in your mounted folder,
# which you then cannot edit or delete without sudo.

# 19
# The table layout, column widths and wording change between Docker versions and locales;
# --format and inspect -f return exactly the fields you ask for.

# 20
# import docker
# def container_running(name):
#     try: return docker.from_env().containers.get(name).status == "running"
#     except docker.errors.NotFound: return False
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `Cannot connect to the Docker daemon` | daemon not running, or no permission | start Docker; add your user to the `docker` group or use `sudo` |
| `the input device is not a TTY` | `-t` in a script or CI | use `-i` only |
| `docker: Error response ... name is already in use` (125) | a container with this name exists | `docker rm -f NAME`, or a unique name |
| `port is already allocated` | host port busy | another `-p` port |
| container exits at once | the command finished, or crashed | `docker logs NAME`, `docker inspect -f '{{.State.ExitCode}}'` |
| `exec format error` | wrong CPU architecture or missing shebang | `--platform`, check the first line |
| `bash: not found` on Alpine | Alpine has only `sh` | `apk add bash` or POSIX sh |
| permission denied on a mounted folder | root vs your user, or SELinux | `-u UID:GID`; `:z` on SELinux |
| `docker stop` takes 10 seconds | PID 1 ignores SIGTERM | `exec "$@"`, `--init`, JSON-form `CMD` |
| `curl` fails right after `run -d` | service not ready | wait for health / port |
| disk full | images, stopped containers, volumes pile up | `docker system df`; targeted prunes |
| service cannot reach another | using `localhost` | use the service name on a shared network |
| empty `docker ps -q` makes `docker rm` fail | no arguments | `xargs -r` |

---

## 💡 Habits of pro coders

1. **One `dk` wrapper** with `DRY_RUN`, logging, and `DOCKER=podman` support.
2. **Ask for data**: `--format`, `inspect -f`, `-q`, `jq`.
3. **Label what you create** and clean up by label, with `trap ... EXIT`.
4. **Never `run -d` and go on**: wait for health with a timeout and clear return codes.
5. **Pin image versions**; keep secrets out of images.
6. **`exec "$@"`** in entrypoints; JSON-form `ENTRYPOINT`; run as non-root.
7. **Use `-u "$(id -u):$(id -g)"`** and `--rm` for tool containers.
8. **Test the script logic with a stub**, as this lesson does.

## 📚 Extra resources

- **docs.docker.com/reference/cli/docker** (every command) and **docs.docker.com/engine/containers/run**
- **docs.docker.com/reference/dockerfile** (`HEALTHCHECK`, `ENTRYPOINT`, `USER`)
- **docs.docker.com/compose** and **docs.podman.io**
- **github.com/krallin/tini** (the tiny init) and **hadolint** (a Dockerfile linter, also runs as a container)
- **12factor.net** (configuration through environment variables)

## 🧠 Self-check

1. What is the difference between an image and a container?
2. How do you read a container's state in a script, without parsing a table?
3. Why wait for health instead of sleeping a fixed time after `run -d`?
4. How do you remove only your own containers?
5. What does `exec "$@"` do in an entrypoint, and why does it matter for `docker stop`?
6. What do the exit codes `125`, `126`, and `127` of `docker run` mean?

## ➡️ Next: Lesson 41 — SSH & Remote Fleet Automation (`~/.ssh/config`, keys, multiplexing, jump hosts, run-on-many-hosts)
