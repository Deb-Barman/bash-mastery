# mini-claude

A small coding assistant (an **agent loop**) written in Bash, with a little Python for JSON.
It is the capstone of the Bash course: it uses variables, functions, arrays, `case`, here-strings,
process control, traps, `curl`, JSON handling, safe quoting, tests, and the safety rules of Lessons 46-49.

```
you ──task──▶ mini-claude ──request──▶ Messages API (the model)
                  ▲   │                      │
                  │   │◀──── tool_use ───────┘   "please call read_file(path=notes.txt)"
                  │   ▼
                  │  run the tool (Bash): confined paths, allow-lists, approval
                  │   │
                  └───┘  tool_result  (sent back; repeat until the model answers)
```

## Quick start

```bash
export ANTHROPIC_API_KEY=...            # never put the key on the command line
bin/mini-claude --root ~/my-project "List the files and say what this project is"
bin/mini-claude --dry-run "anything"    # print the first request, send nothing
bin/mini-claude --yes --root ./sandbox "Create hello.sh that prints hello"     # approve writes
bash tests/run-tests.sh                 # 18 offline tests (a scripted fake model, no key, no cost)
./install.sh --prefix ~/.local          # install; ./install.sh --uninstall removes it
./release.sh 1.0.0 dist                 # build dist/mini-claude-1.0.0.tar.gz + .sha256 (reproducible)
```

Model name: `CLAUDE_MODEL` (default in `lib/api.sh`; model names change, check the docs).

## The tools (what the model may do)

| Tool | Does | Needs approval |
|------|------|----------------|
| `list_files` | list a folder | no |
| `read_file` | read a text file (first 20,000 bytes) | no |
| `search` | find a fixed text in files (max 50 hits) | no |
| `write_file` | create/overwrite a file (max 100,000 bytes) | **yes** |
| `run_command` | one of `date pwd wc head tail sort`, limited options | **yes** |

## The safety model (in the tools, not in the prompt)

1. **One workspace.** Paths must be relative; `..` and symlinks are resolved first and must stay inside it.
2. **Secrets are invisible:** `.env*`, `*.pem`, `*.key`, `id_rsa*`, `.git`, `.ssh`, `.aws` are blocked in every tool.
3. **Approval** for writes and commands: `--yes`, or an interactive `y`; with no terminal the answer is **no**.
4. **No shell:** commands are checked against an allow-list and a character filter, then run as an argument array.
5. **Limits:** steps (`--max-steps`), output sizes, command timeout, tokens per answer.
6. **The model is not trusted**, and neither is any text it reads. Tests prove an obedient, tricked model still cannot delete anything.

## Layout

```
bin/mini-claude      CLI: options, workspace, exit codes
lib/api.sh           HTTP call with retries (ai_post, from Lesson 49)
lib/tools.sh         the five tools + safety checks
lib/agent.sh         the loop (agent_run)
lib/mc_json.py       JSON + path helper (standard library only)
tools.json           tool definitions sent to the model (name, description, input_schema)
system.txt           the system prompt
tests/fake_model.py  scripted fake API that also enforces the tool-use protocol
tests/run-tests.sh   plain-Bash test runner
install.sh           install under a prefix (launcher in PREFIX/bin)
release.sh           build the release tarball and its SHA-256 file
```

## Exit status

`0` done · `2` usage · `3` answer cut off · `4` step limit · `5` refusal · `10` no key · `11` key rejected ·
`12` API unavailable · `13` request rejected

## Ideas to extend it

`--model` flag · stream the answer · conversation memory between runs (`--resume`) · a `diff` tool ·
a `git_status` tool · token budget (`--max-tokens-total`) · cache tool results · run tools in a container ·
write the same agent in Python with the SDK and compare.
