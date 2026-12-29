# shellcheck shell=bash
# agent.sh: the loop.  ask the model -> run the tools it asks for -> send the results back -> repeat.
#
# The conversation lives in a JSON file (messages.json) that the Python helper edits; Bash decides what
# happens next. Exit statuses:  0 done | 3 answer cut off | 4 step limit | 5 refusal/unexpected stop
#                               10-13 API problems (no key, bad key, gave up, other)

say() { printf '%s\n' "$*" >&2; }                  # progress goes to STDERR; the final answer goes to stdout

agent_run() {    # agent_run "task"
    local task=$1 step=0 work rc stop info kind a b c line in_tok=0 out_tok=0
    local spec k id name out err
    local -a tools specs
    work=$(mktemp -d)
    trap 'rm -rf "$work"' RETURN
    printf '%s' "$task" | python3 "$MC_PY" init "$work/messages.json"

    while (( step < MC_MAX_STEPS )); do
        step=$((step + 1))
        MC_MODEL=$AI_MODEL MC_MAX_TOKENS=$AI_MAX_TOKENS python3 "$MC_PY" request \
            "$work/messages.json" "$MC_HOME/tools.json" "$MC_HOME/system.txt" > "$work/req-$step.json"
        if [[ ${MC_DRY_RUN:-0} == 1 ]]; then
            cat "$work/req-$step.json"
            return 0
        fi

        ai_post < "$work/req-$step.json" > "$work/resp-$step.json"; rc=$?
        if (( rc != 0 )); then
            say "mini-claude: the API call failed (status $rc)"
            return $(( rc + 8 ))                    # 2,3,4,5 -> 10,11,12,13
        fi
        [[ -n ${MC_LOG:-} ]] && { cat "$work/resp-$step.json"; echo; } >> "$MC_LOG"

        info=$(python3 "$MC_PY" ingest "$work/messages.json" "$work/resp-$step.json" "$work/step-$step")
        stop="" tools=()
        while IFS=$'\t' read -r kind a b c; do      # a here-string keeps this loop in the CURRENT shell
            case $kind in
                stop) stop=$a ;;
                usage) in_tok=$((in_tok + a)); out_tok=$((out_tok + b)) ;;
                tool) tools+=("$a:$b:$c") ;;
            esac
        done <<< "$info"

        case $stop in
            tool_use)
                if [[ -s $work/step-$step/text.txt ]]; then            # what the model said before calling tools
                    while IFS= read -r line || [[ -n $line ]]; do say "  | $line"; done < "$work/step-$step/text.txt"
                fi
                specs=()
                for spec in "${tools[@]}"; do
                    IFS=: read -r k id name <<< "$spec"
                    out="$work/step-$step/result-$k.txt"
                    if run_tool "$name" "$work/step-$step/tool-$k.json" "$out"; then err=0; else err=1; fi
                    say "[step $step] $name($(python3 "$MC_PY" summary "$work/step-$step/tool-$k.json")) -> $( ((err)) && echo ERROR || echo ok )"
                    specs+=("$id:$out:$err")
                done
                # ONE user message holding a tool_result for EVERY tool_use of this turn (the API requires it)
                python3 "$MC_PY" results "$work/messages.json" "${specs[@]}"
                ;;
            end_turn | stop_sequence)
                cat "$work/step-$step/text.txt"; echo
                say "[done] $step step(s), $in_tok input / $out_tok output tokens"
                return 0
                ;;
            max_tokens)
                cat "$work/step-$step/text.txt"; echo
                say "mini-claude: the answer was cut off (max_tokens); raise AI_MAX_TOKENS"
                return 3
                ;;
            pause_turn)
                say "[step $step] the model paused; continuing"       # resend: the conversation already ends with its turn
                ;;
            refusal)
                cat "$work/step-$step/text.txt"; echo
                say "mini-claude: the model declined the request"
                return 5
                ;;
            *)
                say "mini-claude: unexpected stop_reason '$stop'"
                return 5
                ;;
        esac
    done
    say "mini-claude: no final answer after $MC_MAX_STEPS steps ($in_tok input / $out_tok output tokens)"
    return 4
}
