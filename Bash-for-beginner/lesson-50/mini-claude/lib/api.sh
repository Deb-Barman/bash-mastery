# shellcheck shell=bash
# api.sh: the HTTP layer of mini-claude (the ai_post function of Lesson 49, unchanged).
# Configuration comes from variables; model names change, so keep them out of the code.
AI_BASE=${ANTHROPIC_BASE_URL:-https://api.anthropic.com}
AI_MODEL=${CLAUDE_MODEL:-claude-sonnet-5-5}
AI_VERSION=${ANTHROPIC_VERSION:-2026-10-21}
AI_MAX_TOKENS=${AI_MAX_TOKENS:-2048}

ai_error_message() {   # response body (error JSON) on stdin -> one readable line
    python3 -c '
import json, sys
raw = sys.stdin.read()
try:
    err = json.loads(raw)["error"]
    kind, text = err.get("type", "error"), err.get("message", "")
    print(kind + ": " + text)
except Exception:
    print(raw[:200] or "(empty response)")
'
}

ai_post() {    # ai_post < request.json  -> response JSON on stdout.  Status: 0 ok, 2 no key, 3 auth, 4 gave up, 5 other
    local key=${ANTHROPIC_API_KEY:-} d code attempt=0 ra k v wait_s max=${AI_MAX_ATTEMPTS:-4}
    if [[ ! $key =~ ^[A-Za-z0-9_-]+$ ]]; then
        echo "ai: ANTHROPIC_API_KEY is missing (or has odd characters)" >&2
        return 2
    fi
    d=$(mktemp -d)
    cat > "$d/body"
    local -a args=(-sS --connect-timeout 10 --max-time "${AI_TIMEOUT:-120}" -K -
        -H "anthropic-version: $AI_VERSION" -H "content-type: application/json"
        --data-binary @"$d/body" -D "$d/hdr" -o "$d/out" -w '%{http_code}' "$AI_BASE/v1/messages")
    [[ -n ${AI_DEBUG:-} ]] && { printf 'ai debug: curl' >&2; printf ' %q' "${args[@]}" >&2; printf '\n' >&2; }
    while :; do
        attempt=$((attempt + 1))
        # the key goes in through STDIN (curl -K -), so it never appears in the process list
        code=$(printf 'header = "x-api-key: %s"\n' "$key" | curl "${args[@]}" 2> "$d/curl_err") || code=000
        case $code in
            200) cat "$d/out"; rm -r "$d"; return 0 ;;
            401 | 403) ai_error_message < "$d/out" >&2; rm -r "$d"; return 3 ;;
            000 | 429 | 500 | 502 | 503 | 529)
                if (( attempt >= max )); then
                    echo "ai: giving up after $attempt tries (last status $code): $(ai_error_message < "$d/out" 2>/dev/null)" >&2
                    rm -r "$d"; return 4
                fi
                ra=""
                if [[ -f $d/hdr ]]; then
                    while IFS=: read -r k v; do [[ ${k,,} == retry-after ]] && ra=${v//[[:space:]]/}; done < "$d/hdr"
                fi
                if [[ $ra =~ ^[0-9]+$ ]]; then
                    wait_s=$ra
                else
                    wait_s=$(( ${AI_BACKOFF:-1} << (attempt - 1) ))          # 1, 2, 4, 8 ...
                    wait_s=$(( wait_s + RANDOM % (wait_s / 2 + 1) ))          # + jitter
                fi
                echo "ai: status $code, retry $attempt/$((max - 1)) in ${wait_s}s" >&2
                sleep "$wait_s"
                ;;
            *) echo "ai: HTTP $code: $(ai_error_message < "$d/out")" >&2; rm -r "$d"; return 5 ;;
        esac
    done
}
