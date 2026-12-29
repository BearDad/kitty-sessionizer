# kitty-sessionizer for zsh. Same commands as the fish version.

# Open a tab in <path>
function kd {
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    if [[ -n "${ZMX_SESSION-}" && "${KITTY_SESSIONIZER_ZMX-}" == 1 ]]; then
        kitty @ launch --type=tab --cwd "${1:a}" --env KITTY_SESSIONIZER_NEW=1 # a new zmx shell, see new_shell in ks
    else
        kitty @ launch --type=tab --cwd "${1:a}" zsh
    fi
}

# Save the current session, named after the current directory. In a zmx project, always named after the project:
# another name would make two projects share shells
function ksave {
    local name=${PWD:t}
    [[ -z "${ZMX_SESSION-}" ]] || name=${KITTY_SESSIONIZER_PROJECT:-$name}
    local session="$HOME/.config/kitty/sessions/$name.kitty-session"
    if [[ -n "${ZMX_SESSION-}" ]]; then
        eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
        # kitty only trusts the folder of a shell at its prompt, and this one is busy with ksave
        printf '\033]7;kitty-shell-cwd://%s\007\033]133;A\007' "$PWD" && sleep 0.1
    fi
    kitty @ action save_as_session "${(qq)session}" # kitty splits this again at spaces
}

# Load a saved session by name. ksessionizer also gives the project folder, for when there is no saved session
function ks {
    local session="$HOME/.config/kitty/sessions/$1.kitty-session" name dir new_shell
    if [[ ! -f "$session" && -z "${2-}" ]]; then
        echo "No such session: $1"
        return 1
    fi
    if [[ "${KITTY_SESSIONIZER_ZMX-}" == 1 ]] && ! command -v zmx >/dev/null; then
        echo "KITTY_SESSIONIZER_ZMX is set, but zmx is not installed"
        return 1
    fi
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    # Without -u, zmx would switch this session instead of starting one in the new kitty
    if [[ "${KITTY_SESSIONIZER_ZMX-}" != 1 ]]; then
        if [[ -f "$session" ]]; then
            env -u ZMX_SESSION kitty --session "$session" </dev/null >/dev/null 2>&1 &!
        else
            env -u ZMX_SESSION kitty --working-directory "$2" </dev/null >/dev/null 2>&1 &!
        fi
    else
        dir=$1
        if [[ -f "$session" ]]; then
            name=$(sed -nE 's/^launch .*( zmx attach |--var=zmx=)([A-Za-z0-9._-]+)\.[0-9]+( .*)?$/\2/p' "$session" | head -n 1) # the name it already has
        else
            dir=${2:A}
        fi
        if [[ -z "$name" ]]; then
            # Short and simple, because it becomes a socket path. The digits keep two folders called "web" apart
            name=$(printf %s "${dir:t}" | LC_ALL=C tr -c 'A-Za-z0-9._-' _ | cut -c1-30)
            [[ "$name" == "$dir" ]] || name=$name-$(printf %s "$dir" | cksum | cut -c1-4)
        fi
        # What kitty runs in new tabs and splits: a zmx shell, with the first number that is not on screen (kd: that
        # does not exist). The lock stops two windows from taking the same one. ksave saves the name from the window
        new_shell='
            [ $# = 0 ] || exec "$SHELL" "$@";
            kz_tab=$(printf "\t"); kz_min=1; kz_n=1; kz_try=0;
            [ -z "$KITTY_SESSIONIZER_NEW" ] || kz_min=0; unset KITTY_SESSIONIZER_NEW;
            kz_used() { zmx ls 2>/dev/null | grep -F "name=$ZMX_SESSION_PREFIX$0.$kz_n$kz_tab" | grep -q "clients=[$1-9]"; };
            kz_lock=${XDG_RUNTIME_DIR:-/tmp}/kitty-sessionizer-$0;
            until mkdir "$kz_lock" 2>/dev/null || [ $kz_try = 40 ]; do sleep 0.05; kz_try=$((kz_try+1)); done;
            while kz_used $kz_min; do kz_n=$((kz_n+1)); done;
            ( ( kz_try=0; until kz_used 1 || [ $kz_try = 40 ]; do sleep 0.05; kz_try=$((kz_try+1)); done; rmdir "$kz_lock" ) >/dev/null 2>&1 & );
            printf "\033]1337;SetUserVar=zmx=%s\007" "$(printf %s "$0.$kz_n" | base64 | tr -d "\n")";
            exec zmx attach "$0.$kz_n"
        '
        new_shell="shell=sh -c '${new_shell//$'
'/ }' \$KITTY_SESSIONIZER_NAME" # kitty fills in the name
        # PROJECT is for ksave. SHELL is what zmx starts
        local vars=(KITTY_SESSIONIZER_NAME="$name" KITTY_SESSIONIZER_PROJECT="$1" SHELL="$(command -v zsh)")
        if [[ -f "$session" ]]; then
            _kitty_sessionizer_add_zmx "$name" "$session" |
                env -u ZMX_SESSION -u KITTY_SESSIONIZER_NEW "${vars[@]}" kitty -o "$new_shell" --session - >/dev/null 2>&1 &!
        else
            env -u ZMX_SESSION -u KITTY_SESSIONIZER_NEW "${vars[@]}" kitty -o "$new_shell" --working-directory "$2" zmx attach "$name.1" </dev/null >/dev/null 2>&1 &!
        fi
    fi
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self ${ZMX_SESSION:+--no-response}
}

# Give every shell in the saved session its zmx name: the one ksave stored, or else the next free number
function _kitty_sessionizer_add_zmx {
    KITTY_SESSIONIZER_NAME="$1" awk '
    BEGIN {
        q = "\047"
        word = "^([^ \"\\\\" q "]|\\\\.|\"(\\\\.|[^\"\\\\])*\"|" q "[^" q "]*" q ")+ *"
        flag = "^--(dock-skip-focus|keep-focus|dont-take-focus|hold|copy-colors|copy-cmdline|copy-env|allow-remote-control|stdin-add-formatting|stdin-add-line-wrap-markers|hold-after-ssh)$"
    }
    function next_word(   w) {
        if (!match(cmd, word)) return ""
        w = substr(cmd, 1, RLENGTH); cmd = substr(cmd, RLENGTH + 1)
        sub(/ +$/, "", w); return w
    }
    { sub(/^[ \t]+/, "") }
    # kitty reads this from a pipe, so it needs full paths
    $1 == "cd" && $2 != "" && $2 !~ /^[\/~$]/ { dir = FILENAME; sub(/[^\/]*$/, "", dir); sub(/^cd +/, ""); $0 = "cd " dir $0 }
    { line[NR] = $0 }
    $1 == "launch" {
        cmd = $0; opts = next_word(); name = ""
        while (cmd ~ ("^" q "?(-|kitty-unserialize-data=)")) {
            w = next_word(); if (w == "") break
            if (w ~ /^--env=KITTY_SESSIONIZER_NEW=/) continue
            opts = opts " " w
            if (w ~ /^--var=zmx=[A-Za-z0-9._-]+$/) name = substr(w, 11)
            else if (w ~ /^-/ && w !~ /=/ && w !~ flag) opts = opts " " next_word()
        }
        if (cmd ~ /^zmx attach /) { name = cmd; sub(/^zmx attach /, "", name); sub(/ .*/, "", name) }
        else if (cmd ~ /^(([^ ]*\/)?(fish|zsh|bash)( -[A-Za-z-]+)* *)?$/) { shell[NR] = 1; before[NR] = opts; after[NR] = cmd }
        names[NR] = name
        if (match(name, /\.[0-9]+$/)) used[substr(name, RSTART + 1) + 0]
    }
    END {
        for (i = 1; i <= NR; i++) {
            if (shell[i]) {
                if (names[i] == "") { do n++; while (n in used); names[i] = ENVIRON["KITTY_SESSIONIZER_NAME"] "." n }
                line[i] = before[i] " zmx attach " names[i] " " after[i]
            }
            print line[i]
        }
    }
    ' "$2"
}

# Pick a project, then load its session or open a new window there
function ksessionizer {
    local project
    project=$(find "${1:-$HOME/git}" -maxdepth 3 \( -type d -o -type l \) |
        gum filter --limit 1 --no-sort --fuzzy --placeholder 'Pick a session' --prompt='⚡')
    if [[ -z "$project" ]]; then
        echo "No project found"
        return
    fi
    ks "${project:t}" "$project"
}

# kitty does not load its shell integration inside zmx. Load the part that reports the prompt and the current folder,
# for ksave and new_window_with_cwd. fish reports them on its own
if [[ -n "${ZMX_SESSION-}" && -r "${KITTY_INSTALLATION_DIR-}/shell-integration/zsh/kitty-integration" ]]; then
    KITTY_SHELL_INTEGRATION="no-cursor no-title no-complete no-sudo"
    autoload -Uz -- "$KITTY_INSTALLATION_DIR/shell-integration/zsh/kitty-integration"
    kitty-integration
    unfunction kitty-integration
fi

# Completions: found by compinit if it runs later, registered here if it already ran
fpath+=("${${(%):-%x}:A:h}/zsh")
if (( $+functions[compdef] )); then
    autoload -Uz _ks _ksessionizer
    compdef _ks ks
    compdef _ksessionizer ksessionizer
fi
