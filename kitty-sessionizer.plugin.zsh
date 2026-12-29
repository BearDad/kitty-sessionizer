# kitty-sessionizer for zsh. Same commands as the fish version.

# Open a tab in <path>
function kd {
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    if [[ -n "${ZMX_SESSION-}" ]]; then
        kitty @ launch --type=tab --cwd "${1:a}" # kitty's default shell, which is a zmx one in a project
    else
        kitty @ launch --type=tab --cwd "${1:a}" zsh
    fi
}

# Save the current session, named after the current directory
function ksave {
    local session="$HOME/.config/kitty/sessions/${PWD:t}.kitty-session"
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    kitty @ action save_as_session "${(qq)session}" # kitty splits this again at spaces
}

# Load a saved session by name. ksessionizer also gives the project folder, for when there is no saved session
function ks {
    local session="$HOME/.config/kitty/sessions/$1.kitty-session" name dir new_shell
    if [[ ! -f "$session" && -z "${2-}" ]]; then
        echo "No such session: $1"
        return 1
    fi
    if [[ -n "${KITTY_SESSIONIZER_ZMX-}" ]] && ! command -v zmx >/dev/null; then
        echo "KITTY_SESSIONIZER_ZMX is set, but zmx is not installed"
        return 1
    fi
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    # Without -u, zmx would switch this session instead of starting one in the new kitty
    if [[ -z "${KITTY_SESSIONIZER_ZMX-}" ]]; then
        if [[ -f "$session" ]]; then
            env -u ZMX_SESSION kitty --session "$session" </dev/null &>/dev/null &!
        else
            env -u ZMX_SESSION kitty --working-directory "$2" </dev/null &>/dev/null &!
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
            name=$(basename "$dir" | LC_ALL=C tr -c 'A-Za-z0-9._\n-' _ | cut -c1-30)
            [[ "$name" == "$dir" ]] || name=$name-$(printf %s "$dir" | cksum | cut -c1-4)
        fi
        # What kitty runs in new tabs and splits: a zmx shell, with the first number that is not on screen.
        # It stores the name in the kitty window, and ksave saves it
        new_shell='[ $# = 0 ] || exec "$SHELL" "$@"; kz=1; tab=$(printf "\t"); while zmx ls 2>/dev/null | grep -F "name=$ZMX_SESSION_PREFIX$0.$kz$tab" | grep -q "clients=[1-9]"; do kz=$((kz+1)); done; printf "\033]1337;SetUserVar=zmx=%s\007" "$(printf %s "$0.$kz" | base64 | tr -d "\n")"; exec zmx attach "$0.$kz"'
        # kitty fills in $KITTY_SESSIONIZER_NAME
        new_shell="shell=sh -c '$new_shell' \$KITTY_SESSIONIZER_NAME"
        if [[ -f "$session" ]]; then
            _kitty_sessionizer_add_zmx "$name" "$session" |
                env -u ZMX_SESSION KITTY_SESSIONIZER_NAME="$name" kitty -o "$new_shell" --session - &>/dev/null &!
        else
            env -u ZMX_SESSION KITTY_SESSIONIZER_NAME="$name" kitty -o "$new_shell" --working-directory "$2" zmx attach "$name.1" </dev/null &>/dev/null &!
        fi
    fi
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self ${ZMX_SESSION:+--no-response}
}

# Give every shell in the saved session its zmx name: the one ksave stored, or else the next free number
function _kitty_sessionizer_add_zmx {
    KITTY_SESSIONIZER_NAME="$1" awk '
    { line[NR] = $0 }
    $1 == "launch" { while (match($0, /\.[0-9]+/)) { used[substr($0, RSTART + 1, RLENGTH - 1) + 0]; $0 = substr($0, RSTART + RLENGTH) } }
    END {
        q = "\047"
        word = "^([^ \"\\\\" q "]|\\\\.|\"[^\"]*\"|" q "[^" q "]*" q ")+ *"
        for (i = 1; i <= NR; i++) {
            if (line[i] ~ /^launch( |$)/) {
                cmd = substr(line[i], 8); opts = "launch"; name = ""
                while (match(cmd, word)) {
                    w = substr(cmd, 1, RLENGTH); sub(/ +$/, "", w)
                    if (w !~ ("^" q "?(--|kitty-unserialize-data=)")) break
                    cmd = substr(cmd, RLENGTH + 1); opts = opts " " w
                    if (sub("--var=zmx=", "", w)) name = w
                }
                if (cmd ~ /^([^ ]*\/)?(fish|zsh|bash)?$/) {
                    if (name == "") { do n++; while (n in used); name = ENVIRON["KITTY_SESSIONIZER_NAME"] "." n }
                    line[i] = opts " zmx attach " name " " cmd
                }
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

# Completions: found by compinit if it runs later, registered here if it already ran
fpath+=("${${(%):-%x}:A:h}/zsh")
if (( $+functions[compdef] )); then
    autoload -Uz _ks _ksessionizer
    compdef _ks ks
    compdef _ksessionizer ksessionizer
fi
