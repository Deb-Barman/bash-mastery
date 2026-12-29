# shellcheck shell=bash
# tools.sh: what the model is allowed to DO. The safety lives here, not in the prompt.
#
# Every tool has the same shape:  tool_NAME INPUT_JSON OUTPUT_FILE
#   - reads its arguments from INPUT_JSON (written by the agent loop)
#   - writes its result (or its error message) to OUTPUT_FILE
#   - returns 0 for success, 1 for an error (the model sees is_error = true and can react)
#
# Rules shared by all tools:
#   1. paths are resolved by mc_json.py: relative only, symlinks and ".." resolved FIRST, must stay in the
#      workspace, secret-looking files and .git/.ssh/.aws are blocked
#   2. anything that changes the world (write_file, run_command) needs the user's approval
#   3. outputs are size-limited; commands run with a timeout, no stdin, no shell

MC_PY=${MC_LIB:?MC_LIB is not set}/mc_json.py

jarg() { python3 "$MC_PY" get "$1" "$2"; }                  # jarg INPUT KEY : one value (status 1 if missing)
safe_path() { python3 "$MC_PY" resolve "$MC_ROOT" "$1" 2>&1; }   # prints the absolute path, or the reason

approve() {      # approve "what the model wants to do" : yes only with --yes or an interactive "y"
    local answer
    [[ ${MC_YES:-0} == 1 ]] && return 0
    if [[ -t 0 && -r /dev/tty ]]; then
        read -r -p "mini-claude wants to $1. Allow? [y/N] " answer < /dev/tty
        [[ $answer == [yY]* ]]
    else
        return 1                                            # nobody to ask: the answer is no
    fi
}

tool_list_files() {
    local in=$1 out=$2 rel dir
    rel=$(jarg "$in" path 2> /dev/null) || rel=.
    dir=$(safe_path "$rel") || { printf '%s\n' "$dir" > "$out"; return 1; }
    [[ -d $dir ]] || { echo "not a folder: $rel" > "$out"; return 1; }
    ( cd "$dir" && ls -1Ap | head -n 200 ) > "$out" 2>&1
    [[ -s $out ]] || echo "(empty folder)" > "$out"
}

tool_read_file() {
    local in=$1 out=$2 rel path max=${MC_MAX_READ:-20000}
    rel=$(jarg "$in" path) || { echo "missing argument: path" > "$out"; return 1; }
    path=$(safe_path "$rel") || { printf '%s\n' "$path" > "$out"; return 1; }
    [[ -f $path ]] || { echo "no such file: $rel" > "$out"; return 1; }
    if [[ -s $path ]] && ! LC_ALL=C grep -qI . "$path" 2> /dev/null; then
        echo "binary file: not shown" > "$out"
        return 1
    fi
    head -c "$max" "$path" > "$out"
    (( $(wc -c < "$path") > max )) && printf '\n[truncated after %d bytes]\n' "$max" >> "$out"
    return 0
}

tool_search() {
    local in=$1 out=$2 pattern rel dir
    pattern=$(jarg "$in" pattern) || { echo "missing argument: pattern" > "$out"; return 1; }
    rel=$(jarg "$in" path 2> /dev/null) || rel=.
    dir=$(safe_path "$rel") || { printf '%s\n' "$dir" > "$out"; return 1; }
    [[ -d $dir ]] || { echo "not a folder: $rel" > "$out"; return 1; }
    ( cd "$dir" && grep -rnIF --exclude-dir=.git --exclude-dir=.ssh --exclude-dir=.aws \
        --exclude='.env*' --exclude='*.pem' --exclude='*.key' --exclude='id_rsa*' --exclude='id_ed25519*' \
        -- "$pattern" . | head -n 50 ) > "$out" 2>&1
    [[ -s $out ]] || echo "no matches" > "$out"
}

tool_write_file() {
    local in=$1 out=$2 rel path tmp max=${MC_MAX_WRITE:-100000} size
    rel=$(jarg "$in" path) || { echo "missing argument: path" > "$out"; return 1; }
    path=$(safe_path "$rel") || { printf '%s\n' "$path" > "$out"; return 1; }
    [[ -d $path ]] && { echo "that path is a folder: $rel" > "$out"; return 1; }
    tmp=$(mktemp)
    if ! jarg "$in" content > "$tmp"; then
        rm -f "$tmp"; echo "missing argument: content" > "$out"; return 1
    fi
    size=$(( $(wc -c < "$tmp") ))
    if (( size > max )); then
        rm -f "$tmp"; echo "refused: $size bytes is more than the limit of $max" > "$out"; return 1
    fi
    if ! approve "write $size bytes to $rel"; then
        rm -f "$tmp"; echo "denied: the user did not approve writing $rel" > "$out"; return 1
    fi
    mkdir -p -- "${path%/*}"
    mv -- "$tmp" "$path"
    echo "wrote $size bytes to $rel" > "$out"
}

tool_run_command() {
    local in=$1 out=$2 cmd re='[^A-Za-z0-9 ._/=:@%+,-]' words word opts rc
    local -a runner=()
    cmd=$(jarg "$in" command) || { echo "missing argument: command" > "$out"; return 1; }
    if [[ $cmd =~ $re ]]; then
        echo "refused: only letters, digits, space and . _ / = : @ % + , - are allowed (no pipes, quotes, \$, ;)" > "$out"; return 1
    fi
    read -r -a words <<< "$cmd"
    case ${words[0]:-} in
        date | pwd) (( ${#words[@]} == 1 )) || { echo "refused: ${words[0]} takes no arguments here" > "$out"; return 1; } ;;
        wc) opts=" -l -w -c -m " ;;
        head | tail) opts=" -n " ;;
        sort) opts=" -r -n -u " ;;
        *) echo "refused: '${words[0]:-}' is not on the allow-list (date, pwd, wc, head, tail, sort)" > "$out"; return 1 ;;
    esac
    for word in "${words[@]:1}"; do
        if [[ $word == -* ]]; then
            [[ $opts == *" $word "* ]] || { echo "refused: option $word is not allowed" > "$out"; return 1; }
        elif [[ ! $word =~ ^[0-9]+$ ]]; then
            safe_path "$word" > /dev/null || { echo "refused: argument '$word': $(safe_path "$word")" > "$out"; return 1; }
        fi
    done
    approve "run: ${words[*]}" || { echo "denied: the user did not approve running: ${words[*]}" > "$out"; return 1; }
    command -v timeout > /dev/null 2>&1 && runner=(timeout "${MC_TIMEOUT:-10}")
    ( cd "$MC_ROOT" && "${runner[@]}" "${words[@]}" < /dev/null > "$out.raw" 2>&1 ); rc=$?
    head -c 20000 "$out.raw" > "$out"; rm -f "$out.raw"
    (( rc == 0 )) || { printf '[exit status %d]\n' "$rc" >> "$out"; return 1; }
    [[ -s $out ]] || echo "(no output)" > "$out"
}

run_tool() {     # run_tool NAME INPUT_JSON OUTPUT_FILE
    case $1 in
        list_files) tool_list_files "$2" "$3" ;;
        read_file) tool_read_file "$2" "$3" ;;
        search) tool_search "$2" "$3" ;;
        write_file) tool_write_file "$2" "$3" ;;
        run_command) tool_run_command "$2" "$3" ;;
        *) echo "unknown tool: $1" > "$3"; return 1 ;;
    esac
}
