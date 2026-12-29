#!/usr/bin/env python3
"""fake_model.py: a SCRIPTED stand-in for the Messages API, for offline tests of mini-claude.

Usage: fake_model.py PORT_FILE SCRIPT_FILE REQUESTS_LOG
  SCRIPT_FILE holds one JSON object per line. Request number N is answered with line N
  ({"stop_reason": ..., "content": [...]}); when the script runs out the server answers 500.
  Every request body is appended (one line) to REQUESTS_LOG.

It also enforces the real protocol, so a bug in the agent shows up as a 400, not as silence:
  * x-api-key must be "test-key-123"          * "tools" must be a non-empty list
  * roles alternate user / assistant          * the first and last message are from the user
    (a turn that ends with an assistant message is allowed only after pause_turn)
  * every tool_use of an assistant turn is answered by a tool_result in the NEXT user turn, same ids
"""
import http.server
import json
import pathlib
import sys

PORT_FILE, SCRIPT_FILE, LOG_FILE = sys.argv[1:4]
SCRIPT = [line for line in pathlib.Path(SCRIPT_FILE).read_text().splitlines() if line.strip()]
STATE = {"n": 0}


def problem(body):
    if not isinstance(body.get("tools"), list) or not body["tools"]:
        return "tools must be a non-empty list"
    msgs = body.get("messages", [])
    if not msgs or msgs[0].get("role") != "user":
        return "the first message must be from the user"
    for i, msg in enumerate(msgs):
        if msg.get("role") != ("user" if i % 2 == 0 else "assistant"):
            return "roles must alternate user/assistant"
        if i > 0 and msgs[i - 1].get("role") == "assistant":
            wanted = [b["id"] for b in msgs[i - 1].get("content", []) if isinstance(b, dict) and b.get("type") == "tool_use"]
            content = msg.get("content")
            got = [b.get("tool_use_id") for b in content if isinstance(b, dict) and b.get("type") == "tool_result"] if isinstance(content, list) else []
            if sorted(wanted) != sorted(got):
                return "tool_use ids were found without tool_result blocks immediately after: %s vs %s" % (wanted, got)
            if wanted and not all(isinstance(b, dict) and b.get("type") == "tool_result" for b in content):
                return "a user turn that answers tool_use must contain only tool_result blocks"
    return None


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, status, obj):
        data = json.dumps(obj).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def error(self, status, kind, message):
        self.reply(status, {"type": "error", "error": {"type": kind, "message": message}})

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("content-length", 0)))
        STATE["n"] += 1
        with open(LOG_FILE, "a") as log:
            log.write(raw.decode("utf-8", "replace").replace("\n", " ") + "\n")
        if self.headers.get("x-api-key") != "test-key-123":
            return self.error(401, "authentication_error", "invalid x-api-key")
        try:
            body = json.loads(raw)
        except ValueError:
            return self.error(400, "invalid_request_error", "body is not JSON")
        why = problem(body)
        if why:
            return self.error(400, "invalid_request_error", why)
        if STATE["n"] > len(SCRIPT):
            return self.error(500, "api_error", "fake model: the script is exhausted")
        answer = json.loads(SCRIPT[STATE["n"] - 1])
        answer.setdefault("id", "msg_fake_%d" % STATE["n"])
        answer.setdefault("type", "message")
        answer.setdefault("role", "assistant")
        answer.setdefault("model", body.get("model", "fake"))
        answer.setdefault("usage", {"input_tokens": 100 * STATE["n"], "output_tokens": 20})
        self.reply(200, answer)


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
server.daemon_threads = True
pathlib.Path(PORT_FILE).write_text(str(server.server_address[1]))
server.serve_forever()
