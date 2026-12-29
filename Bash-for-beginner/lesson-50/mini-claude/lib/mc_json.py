#!/usr/bin/env python3
"""mc_json.py: the JSON and path helper of mini-claude (Python standard library only).

Usage: mc_json.py COMMAND ARGS...
  init MSGS                       (task on stdin)  start a conversation file
  request MSGS TOOLS SYSTEM       print the API request body (needs MC_MODEL, MC_MAX_TOKENS)
  ingest MSGS RESP OUTDIR         add the assistant turn; write text and tool inputs; print a report
  results MSGS ID:FILE:ERR ...    add ONE user turn holding every tool_result
  get FILE KEY                    print one value from a JSON file (exit 1 if missing)
  summary FILE                    one readable line describing a tool input
  resolve ROOT REL                print the safe absolute path, or explain on stderr (exit 1)
"""
import fnmatch
import json
import os
import signal
import sys

signal.signal(signal.SIGPIPE, signal.SIG_DFL)

DENY_NAMES = [".env", ".env.*", "*.pem", "*.key", "id_rsa*", "id_ed25519*", "*.p12", ".netrc", "credentials*"]
DENY_DIRS = {".git", ".ssh", ".aws", ".gnupg"}


def load(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def save(path, data):
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle)


def fail(message):
    print(message, file=sys.stderr)
    sys.exit(1)


def cmd_init(msgs_file):
    save(msgs_file, [{"role": "user", "content": sys.stdin.read()}])


def cmd_request(msgs_file, tools_file, system_file):
    with open(system_file, encoding="utf-8") as handle:
        system = handle.read().strip()
    body = {
        "model": os.environ["MC_MODEL"],
        "max_tokens": int(os.environ["MC_MAX_TOKENS"]),
        "system": system,
        "tools": load(tools_file),
        "messages": load(msgs_file),
    }
    print(json.dumps(body))


def cmd_ingest(msgs_file, resp_file, outdir):
    resp = load(resp_file)
    content = resp.get("content", [])
    msgs = load(msgs_file)
    msgs.append({"role": "assistant", "content": content})   # keep the blocks exactly as the API sent them
    save(msgs_file, msgs)
    os.makedirs(outdir, exist_ok=True)
    text = "".join(b.get("text", "") for b in content if b.get("type") == "text")
    with open(os.path.join(outdir, "text.txt"), "w", encoding="utf-8") as handle:
        handle.write(text)
    usage = resp.get("usage", {})
    print("stop\t%s" % resp.get("stop_reason", ""))
    print("usage\t%d\t%d" % (usage.get("input_tokens", 0), usage.get("output_tokens", 0)))
    number = 0
    for block in content:
        if block.get("type") == "tool_use":
            number += 1
            save(os.path.join(outdir, "tool-%d.json" % number), block.get("input", {}))
            print("tool\t%d\t%s\t%s" % (number, block["id"], block["name"]))


def cmd_results(msgs_file, *specs):
    blocks = []
    for spec in specs:
        tool_id, rest = spec.split(":", 1)
        path, err = rest.rsplit(":", 1)
        with open(path, encoding="utf-8", errors="replace") as handle:
            text = handle.read()
        block = {"type": "tool_result", "tool_use_id": tool_id, "content": text or "(no output)"}
        if err == "1":
            block["is_error"] = True
        blocks.append(block)
    msgs = load(msgs_file)
    msgs.append({"role": "user", "content": blocks})
    save(msgs_file, msgs)


def cmd_get(path, key):
    value = load(path).get(key)
    if value is None:
        sys.exit(1)
    sys.stdout.write(value if isinstance(value, str) else json.dumps(value))   # no newline added


def cmd_summary(path):
    data = load(path)
    parts = []
    for key, value in data.items():
        text = str(value).replace("\n", " ")
        parts.append("%s=%s" % (key, text[:40] + ("..." if len(text) > 40 else "")))
    print(", ".join(parts))


def cmd_resolve(root, rel):
    if not rel or "\0" in rel:
        fail("empty or invalid path")
    if os.path.isabs(rel):
        fail("absolute paths are not allowed: use a path relative to the workspace")
    root_real = os.path.realpath(root)
    target = os.path.realpath(os.path.join(root_real, rel))        # resolves symlinks and ".." first
    if os.path.commonpath([root_real, target]) != root_real:
        fail("blocked: that path is outside the workspace")
    parts = os.path.relpath(target, root_real).split(os.sep)
    if any(part in DENY_DIRS for part in parts):
        fail("blocked: access to that folder is not allowed")
    base = os.path.basename(target)
    if any(fnmatch.fnmatch(base, pattern) for pattern in DENY_NAMES):
        fail("blocked: that file looks like a secret")
    print(target)


COMMANDS = {"init": cmd_init, "request": cmd_request, "ingest": cmd_ingest, "results": cmd_results,
            "get": cmd_get, "summary": cmd_summary, "resolve": cmd_resolve}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
        fail(__doc__)
    COMMANDS[sys.argv[1]](*sys.argv[2:])
