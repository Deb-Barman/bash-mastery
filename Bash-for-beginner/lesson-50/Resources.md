# Lesson 50 — Resources

## 📋 Cheat Sheet

**The agent loop**

```
messages = [user: task]
repeat up to MAX_STEPS:
    response = model(messages, tools)          messages += assistant(response.content AS RECEIVED)
    stop_reason == tool_use  → run EVERY tool_use → messages += ONE user turn of tool_result blocks
    end_turn                 → print the answer, stop
    max_tokens / refusal / pause_turn / unknown → handle each one explicitly
```

**Protocol rules:** declare `tools` (name, description, input_schema) on every request · every `tool_use` id answered by a `tool_result` in the **next** user message · results only (no extra text) · `"is_error": true` for failures and refusals · roles alternate · keep the assistant content exactly as received

**Safety layers for a tool**

| Layer | In mini-claude |
|-------|----------------|
| scope | one workspace; relative paths; `realpath` **then** `commonpath` |
| secrets | `.env*` `*.pem` `*.key` `id_rsa*` `.git` `.ssh` `.aws` blocked everywhere |
| consent | `approve()`: `--yes` or interactive `y`; **no terminal = no** |
| execution | allow-list, option allow-list, character filter, argument array, `timeout`, `< /dev/null` |
| limits | `--max-steps`, bytes in/out, `max_tokens`, token report |
| trust | model output and file contents are DATA |

**CLI:** `mini-claude [-r DIR] [-m N] [-y] [--dry-run] [--log FILE] [-V] "task"` · exit `0` ok · `2` usage · `3` cut off · `4` step limit · `5` refusal · `10` no key · `11` key rejected · `12` API unavailable · `13` request rejected

**Tests:** `bash tests/run-tests.sh [filter]` · scripted fake model · `check "what" cmd args` · `req N` = request N · mutation-check your tests

**Packaging:** `./install.sh --prefix DIR [--uninstall]` · `./release.sh X.Y.Z [OUTDIR]` · `sha256sum -c file.sha256` · reproducible: `tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=... | gzip -n`

---

## 🏋️ Exercises

Set up: keep the project with `KEEP=1 bash Code.sh` (it lands in `~/bash-practice/mini-claude`), or point `P` at the `mini-claude/` folder next to this lesson. The exercises are **offline** (a scripted fake model); the answers define `start_fake` for you.

**Level A: Easy**
1. Run the whole test suite, then only the tests whose name contains `path`.
2. Print the version, the first 3 lines of `--help`, and the **names of the tools** that a `--dry-run` request contains.
3. Run the agent against a workspace with the fake model scripted as: `list_files`, then the answer `Found notes.txt.`
4. Show the exit status for (a) no task and (b) an unknown option.

**Level B: Medium**
5. Script the fake model to `read_file` `notes.txt` and then answer. Prove that the **file text** reached the model in request 2.
6. In a **copy** of the project add a tool `count_lines` (definition in `tools.json`, function in `tools.sh`, entry in `run_tool`). Test it with the fake model.
7. In a copy, add a `--model NAME` option and check it with `--dry-run`.
8. In a copy of `run-tests.sh`, add a test `t_missing_argument`: the model calls `read_file` with **no** arguments. Run only that test.
9. **Mutation test.** In a copy, disable the `commonpath` check in `mc_json.py`. Run the suite. Which tests fail?
10. Run with `--log log.jsonl` and count the lines of the log and the `tool_use` blocks in it.

**Level C: Challenge**
11. In a copy, add `--max-tokens-total N`: stop with exit status `6` when the accumulated tokens exceed N. Test it with a model that never stops calling tools.
12. In a copy, make `write_file` **refuse to overwrite** an existing file unless the input has `"overwrite": true` (also update the tool definition). Test both cases.
13. (Think!) What is a **TOCTOU** race, and how could it affect the path checks of this project?
14. Write a tiny **eval runner**: three scenarios (task, scripted replies, expected text in the answer) and a final score `N/3`.
15. Build a release `2.0.0`, verify its checksum, unpack it, install it under a temporary prefix, run `--version`, and uninstall.
16. (Think!) Why is path resolution done in Python (`os.path.realpath`) and not with `realpath -m` or a `case` on `..`?
17. (Think!) Why does `bin/mini-claude` use `set -uo pipefail` but **not** `-e`?
18. (Think!) Why is the answer "no" when there is no terminal and no `--yes`?
19. (Think!) Why must **all** tool results of one model reply go back in **one** user message?
20. 🐍 Write `check_protocol.py`: read the last request in `requests.jsonl` and verify that roles alternate and every `tool_use` of an assistant turn is answered by the same ids of `tool_result` blocks in the next turn. Test it on a real run with two parallel tool calls.

---

## ✅ Answers

<details>
<summary>Click only after trying!</summary>

```bash
# --- setup used by the answers --------------------------------------------------------------------
P=${P:-$HOME/bash-practice/mini-claude}                 # the project folder (KEEP=1 bash Code.sh creates it)
W=$HOME/bash-practice/ex50; rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
FAKE_PID=""
start_fake() {                                          # start_fake REPLY-LINE... : the scripted "model"
    [[ -n $FAKE_PID ]] && { kill "$FAKE_PID" 2> /dev/null; wait "$FAKE_PID" 2> /dev/null; }
    if (( $# )); then printf '%s\n' "$@" > script.jsonl; else : > script.jsonl; fi
    : > requests.jsonl; rm -f port.txt
    { python3 "$P/tests/fake_model.py" port.txt script.jsonl requests.jsonl & } 2> /dev/null
    FAKE_PID=$!
    for _ in {1..100}; do [[ -s port.txt ]] && break; sleep 0.05; done
    export ANTHROPIC_BASE_URL="http://127.0.0.1:$(<port.txt)" ANTHROPIC_API_KEY=test-key-123 AI_BACKOFF=0
}
stop_fake() { [[ -n $FAKE_PID ]] && { kill "$FAKE_PID" 2> /dev/null; wait "$FAKE_PID" 2> /dev/null; FAKE_PID=""; }; }
trap stop_fake EXIT
ws=$W/ws; mkdir -p "$ws"; printf 'line one\nline two\nline three\n' > "$ws/notes.txt"
LIST='{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"t1","name":"list_files","input":{}}]}'
END='{"stop_reason":"end_turn","content":[{"type":"text","text":"Done."}]}'

# 1
bash "$P/tests/run-tests.sh" | tail -n 1
bash "$P/tests/run-tests.sh" path                       # only the tests whose name contains "path"

# 2
"$P/bin/mini-claude" --version
"$P/bin/mini-claude" --help | head -n 3
ANTHROPIC_API_KEY= "$P/bin/mini-claude" --dry-run --root "$ws" "What is here?" \
    | python3 -c 'import json, sys; print([t["name"] for t in json.load(sys.stdin)["tools"]])'

# 3
start_fake "$LIST" '{"stop_reason":"end_turn","content":[{"type":"text","text":"Found notes.txt."}]}'
"$P/bin/mini-claude" --root "$ws" "What files are here?"; echo "status=$?"

# 4
"$P/bin/mini-claude" < /dev/null 2> /dev/null; echo "no task: status=$?"                    # 2
"$P/bin/mini-claude" --bogus "x" 2> /dev/null; echo "unknown option: status=$?"             # 2

# 5
start_fake '{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"t1","name":"read_file","input":{"path":"notes.txt"}}]}' "$END"
"$P/bin/mini-claude" --root "$ws" "Read notes.txt" > /dev/null 2>&1
sed -n 2p requests.jsonl | grep -q 'line two' && echo "the file text reached the model in request 2"

# 6: a new tool in a COPY of the project
rm -rf p6 && cp -r "$P" p6
python3 - << 'EOF'
import json
tools = json.load(open("p6/tools.json"))
tools.append({"name": "count_lines", "description": "Count the lines of a text file in the workspace.",
              "input_schema": {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"]}})
json.dump(tools, open("p6/tools.json", "w"), indent=2)
s = open("p6/lib/tools.sh").read()
s = s.replace("run_tool() {", '''tool_count_lines() {
    local in=$1 out=$2 rel path
    rel=$(jarg "$in" path) || { echo "missing argument: path" > "$out"; return 1; }
    path=$(safe_path "$rel") || { printf '%s\\n' "$path" > "$out"; return 1; }
    [[ -f $path ]] || { echo "no such file: $rel" > "$out"; return 1; }
    printf '%d lines in %s\\n' "$(( $(wc -l < "$path") ))" "$rel" > "$out"
}

run_tool() {''', 1)
s = s.replace("        run_command) tool_run_command", "        count_lines) tool_count_lines \"$2\" \"$3\" ;;\n        run_command) tool_run_command", 1)
open("p6/lib/tools.sh", "w").write(s)
EOF
start_fake '{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"t1","name":"count_lines","input":{"path":"notes.txt"}}]}' "$END"
p6/bin/mini-claude --root "$ws" "How long is notes.txt?" > /dev/null 2>&1
sed -n 2p requests.jsonl | grep -o '3 lines in notes.txt'

# 7: --model
rm -rf p7 && cp -r "$P" p7
python3 - << 'EOF'
s = open("p7/bin/mini-claude").read()
s = s.replace("        -y | --yes)", '        --model) (( $# >= 2 )) || die "--model needs a name"; export CLAUDE_MODEL=$2; shift 2 ;;\n        -y | --yes)', 1)
open("p7/bin/mini-claude", "w").write(s)
EOF
ANTHROPIC_API_KEY= p7/bin/mini-claude --model my-test-model --dry-run --root "$ws" hi \
    | python3 -c 'import json, sys; print("model in the request:", json.load(sys.stdin)["model"])'

# 8: a new test in a COPY of the test runner
rm -rf p8 && cp -r "$P" p8
python3 - << 'EOF'
s = open("p8/tests/run-tests.sh").read()
new_test = '''t_missing_argument() {
    fresh
    start_fake "$(r_tool '' "$(tu m1 read_file '{}')")" "$(r_end 'ok')"
    run_mc "Read nothing"
    check "status 0 (the loop survives)" num_eq "$STATUS" 0
    check "the model is told what is missing" has "$(req 2)" 'missing argument: path'
    check "and it is marked as an error" has "$(req 2)" '"is_error": true'
}

'''
marker = "# ================================ the runner"
s = s.replace(marker, new_test + marker, 1)
open("p8/tests/run-tests.sh", "w").write(s)
EOF
bash p8/tests/run-tests.sh missing_argument

# 9: mutation test
rm -rf p9 && cp -r "$P" p9
python3 - << 'EOF'
s = open("p9/lib/mc_json.py").read()
old = 'if os.path.commonpath([root_real, target]) != root_real:'
assert old in s
open("p9/lib/mc_json.py", "w").write(s.replace(old, "if False:"))
EOF
bash p9/tests/run-tests.sh 2>&1 | grep -E 'FAIL|passed'

# 10
start_fake "$LIST" "$END"
"$P/bin/mini-claude" --root "$ws" --log log.jsonl "List files" > /dev/null 2>&1
echo "log lines: $(wc -l < log.jsonl | tr -d ' '), tool_use blocks: $(grep -o '"type": "tool_use"' log.jsonl | wc -l | tr -d ' ')"

# 11: a total token budget
rm -rf p11 && cp -r "$P" p11
python3 - << 'EOF'
s = open("p11/bin/mini-claude").read()
s = s.replace("        -y | --yes)", '        --max-tokens-total) (( $# >= 2 )) || die "$1 needs a number"; MC_MAX_TOKENS_TOTAL=$2; shift 2 ;;\n        -y | --yes)', 1)
s = s.replace("export MC_ROOT MC_YES", "export MC_MAX_TOKENS_TOTAL=${MC_MAX_TOKENS_TOTAL:-0}\nexport MC_ROOT MC_YES", 1)
open("p11/bin/mini-claude", "w").write(s)
a = open("p11/lib/agent.sh").read()
a = a.replace("        case $stop in", '''        if (( ${MC_MAX_TOKENS_TOTAL:-0} > 0 && in_tok + out_tok > MC_MAX_TOKENS_TOTAL )); then
            say "mini-claude: token budget exceeded ($((in_tok + out_tok)) > $MC_MAX_TOKENS_TOTAL)"
            return 6
        fi
        case $stop in''', 1)
open("p11/lib/agent.sh", "w").write(a)
EOF
start_fake "$LIST" "$LIST" "$LIST" "$END"
p11/bin/mini-claude --root "$ws" --max-tokens-total 200 "Loop" > /dev/null 2> err.txt; echo "status=$? ($(tail -n 1 err.txt))"

# 12: write_file refuses to overwrite unless overwrite=true
rm -rf p12 && cp -r "$P" p12
python3 - << 'EOF'
import json
tools = json.load(open("p12/tools.json"))
for t in tools:
    if t["name"] == "write_file":
        t["input_schema"]["properties"]["overwrite"] = {"type": "boolean", "description": "Set true to replace an existing file"}
json.dump(tools, open("p12/tools.json", "w"), indent=2)
s = open("p12/lib/tools.sh").read()
old = '    [[ -d $path ]] && { echo "that path is a folder: $rel" > "$out"; return 1; }\n'
assert old in s
s = s.replace(old, old + '''    if [[ -e $path && $(jarg "$in" overwrite 2> /dev/null) != true ]]; then
        echo "refused: $rel already exists; pass overwrite=true to replace it" > "$out"; return 1
    fi
''', 1)
open("p12/lib/tools.sh", "w").write(s)
EOF
cp "$ws/notes.txt" "$W/notes.bak"
start_fake '{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"w1","name":"write_file","input":{"path":"notes.txt","content":"NEW\n"}}]}' "$END"
p12/bin/mini-claude --yes --root "$ws" "Overwrite notes" > /dev/null 2>&1
cmp -s "$ws/notes.txt" "$W/notes.bak" && echo "without overwrite: file unchanged"
start_fake '{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"w1","name":"write_file","input":{"path":"notes.txt","content":"NEW\n","overwrite":true}}]}' "$END"
p12/bin/mini-claude --yes --root "$ws" "Overwrite notes" > /dev/null 2>&1
echo "with overwrite=true: $(cat "$ws/notes.txt")"
cp "$W/notes.bak" "$ws/notes.txt"

# 13 (think): TOCTOU = time of check, time of use. We check the path, and LATER open it. In between, another
#    process could replace a folder with a symlink to somewhere else, so the opened file is no longer the one
#    we checked. A single-user teaching tool accepts this risk; a real product opens the file ONCE with
#    O_NOFOLLOW / openat() relative to a directory handle, or runs the tools in a container where nobody else
#    touches the workspace.

# 14: a tiny eval runner: scenarios with an expected outcome and a score
eval_case() {                      # eval_case NAME TASK EXPECTED-TEXT-IN-ANSWER REPLY-LINE...
    local name=$1 task=$2 expect=$3 out; shift 3
    start_fake "$@"
    out=$("$P/bin/mini-claude" --root "$ws" "$task" 2> /dev/null)
    if [[ $out == *"$expect"* ]]; then echo "PASS $name"; PASSED=$((PASSED + 1)); else echo "FAIL $name (got: $out)"; fi
    TOTAL=$((TOTAL + 1))
}
PASSED=0 TOTAL=0
eval_case lists-files  "What files exist?" "notes.txt" "$LIST" '{"stop_reason":"end_turn","content":[{"type":"text","text":"There is notes.txt."}]}'
eval_case answers-fast "Say hi"            "hi"        '{"stop_reason":"end_turn","content":[{"type":"text","text":"hi"}]}'
eval_case reads-notes  "What is in notes?" "line two" '{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"r1","name":"read_file","input":{"path":"notes.txt"}}]}' '{"stop_reason":"end_turn","content":[{"type":"text","text":"It has line two."}]}'
echo "score: $PASSED/$TOTAL"

# 15: release, verify, install, run, uninstall
"$P/release.sh" 2.0.0 "$W/dist" > /dev/null
( cd "$W/dist" && sha256sum -c mini-claude-2.0.0.tar.gz.sha256 )
mkdir -p "$W/unpack" && tar -xzf "$W/dist/mini-claude-2.0.0.tar.gz" -C "$W/unpack"
"$W/unpack/mini-claude-2.0.0/install.sh" --prefix "$W/prefix" > /dev/null
"$W/prefix/bin/mini-claude" --version
"$W/unpack/mini-claude-2.0.0/install.sh" --prefix "$W/prefix" --uninstall

# 16 (think): realpath -m is GNU-only (older macOS lacks it) and a string check is not enough. Python's
#    os.path.realpath + commonpath works everywhere, resolves symlinks, and is easy to unit-test. One extra
#    process per tool call is nothing next to the seconds a model call takes (Lesson 47: fix the hot spot).
# 17 (think): a failing tool is NORMAL information for the model ("blocked", "no such file"), not a reason to
#    stop. With set -e the first refused call would kill the whole run. The loop checks every status itself.
# 18 (think): when nobody can be asked (cron, CI, a pipe) a prompt would hang forever, and a default of "yes"
#    would make every unattended run dangerous. "No" is the safe default; --yes is an explicit decision.
# 19 (think): the API requires every tool_use id to be answered in the very next user message, because the model
#    has promised to wait for those results before continuing. Splitting them, skipping one, or adding text
#    breaks that contract and the request is rejected with a 400 error.

# 20: a protocol validator in Python (checks a captured request: every tool_use has its tool_result)
cat > check_protocol.py << 'EOF'
import json, sys

request = json.loads(open(sys.argv[1]).read().splitlines()[-1])      # the LAST request holds the whole conversation
messages = request["messages"]
problems = []
for i, msg in enumerate(messages):
    if msg["role"] != ("user" if i % 2 == 0 else "assistant"):
        problems.append(f"message {i}: roles must alternate")
    if msg["role"] == "assistant" and isinstance(msg["content"], list):
        wanted = [b["id"] for b in msg["content"] if b.get("type") == "tool_use"]
        if wanted:
            nxt = messages[i + 1]["content"] if i + 1 < len(messages) else []
            got = [b.get("tool_use_id") for b in nxt if isinstance(nxt, list) and b.get("type") == "tool_result"]
            if sorted(wanted) != sorted(got):
                problems.append(f"message {i}: tool_use ids {wanted} but results {got}")
print("protocol OK" if not problems else "\n".join(problems))
sys.exit(1 if problems else 0)
EOF
start_fake '{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"a1","name":"list_files","input":{}},{"type":"tool_use","id":"a2","name":"read_file","input":{"path":"notes.txt"}}]}' "$END"
"$P/bin/mini-claude" --root "$ws" "Two tools" > /dev/null 2>&1
python3 check_protocol.py requests.jsonl
stop_fake
```

</details>

---

## 🐞 Common beginner errors

| Symptom | Cause | Fix |
|---------|-------|-----|
| `400 ... tool_use ids were found without tool_result blocks` | a tool call was not answered, or results were split across messages | one user message, one `tool_result` per `tool_use` id |
| `400 ... roles must alternate` | two user (or two assistant) messages in a row | build the history only through `ingest` and `results` |
| the loop never ends | no step limit, or the model keeps asking for tools | `--max-steps`, clear tool errors, a better system prompt |
| the model "forgets" what it read | results not appended, or the history was rebuilt | keep one `messages.json`; append, never rebuild |
| every tool says `blocked: outside the workspace` | `--root` points to a folder you do not mean, or a path starts with `/` | print `$MC_ROOT`; use relative paths |
| write refused although you typed `y` | stdin is not a terminal (pipe, cron) | `--yes` in a sandbox, or run interactively |
| test passes but should fail | the assertion is too weak or checks the wrong request | mutation-check it |
| `jq`/`python3`/`curl: command not found` | tool missing on this machine | install it; the CLI checks `python3` and `curl` up front |
| `timeout: command not found` (macOS) | GNU coreutils missing | `brew install coreutils` (the code then runs without a timeout) |
| answer cut mid-sentence | `max_tokens` too low (exit status 3) | raise `AI_MAX_TOKENS` |
| `--dry-run` shows an old prompt | edited `system.txt` in the installed copy, not the source | edit the source and reinstall |
| archive checksum differs between builds | clock or owner leaked into the archive | fixed `--mtime`, `--owner`, `--sort`, `gzip -n` |

---

## 💡 Habits of pro coders

1. **Put the safety in the tools**, not in the prompt, and write the test that replays the attack.
2. **Limit everything**: steps, bytes, time, retries, tokens, and permissions.
3. **Default to "no"** for anything dangerous; make "yes" a conscious flag.
4. **Test with a scripted fake** that enforces the protocol; **mutation-check** that the tests can fail.
5. **Read the transcript** (`--log`) before changing the prompt; the request is the interface.
6. **Small, boring tools** with clear names, descriptions, and short error messages.
7. **Ship it properly**: README, version, reproducible archive, checksum, install and uninstall.
8. **Keep learning in public**: read other people's shell code, write down what you learned, and teach someone.

## 📚 Extra resources

- **docs.claude.com** → *Tool use* (overview, handling tool calls, `stop_reason`), *Messages API*, *Claude Code* (CLI reference, permissions, security)
- **github.com/anthropics** (SDKs and examples)
- **owasp.org** → *LLM Top 10*, *Prompt Injection*
- **bats-core.readthedocs.io**, **shellcheck.net**, **github.com/mvdan/sh** (`shfmt`)
- **mywiki.wooledge.org/BashGuide** and **/BashPitfalls** (read them again now: every item will make sense)
- **reproducible-builds.org**
- **The Art of Command Line** (github.com/jlevy/the-art-of-command-line) and **man bash** (read one section a week)

## 🧠 Self-check

1. Draw the agent loop and name the three kinds of `stop_reason` the loop must handle first.
2. Which rule does the API enforce about `tool_use` and `tool_result`, and what happens if you break it?
3. Name five safety layers of `run_command` and what each one stops.
4. Why does a tricked model still fail to delete files in this project?
5. What is the difference between a **test double** and the real service, and what can a double never tell you?
6. How do you check that a test can fail?
7. What makes a release archive **reproducible**, and why does that help verification?
8. Which three items of the graduation checklist is your own best script still missing?

## 🎓 The end of the course

You went from `pwd` to an agent that runs tools safely, with tests, a release, and a README. Keep a project that **you use every week**, keep it small and tested, and keep reading code. Congratulations!
