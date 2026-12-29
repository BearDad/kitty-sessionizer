# kitty-sessionizer for zsh. Same commands as the fish version.

# Open a tab in <path>
function kd {
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    kitty @ launch --type=tab --cwd "${1:a}" zsh
}

# Save the current session, named after the current directory
function ksave {
    local session="$HOME/.config/kitty/sessions/${PWD:t}.kitty-session"
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    kitty @ action save_as_session "${(qq)session}" # kitty splits this again at spaces
}

# Load a saved session by name
function ks {
    local session="$HOME/.config/kitty/sessions/$1.kitty-session"
    if [[ ! -f "$session" ]]; then
        echo "No such session: $1"
        return 1
    fi
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    env -u ZMX_SESSION kitty --session "$session" </dev/null &>/dev/null &! # or zmx would switch this session
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self ${ZMX_SESSION:+--no-response}
}

# Pick a project, then load its session or open a new window there
function ksessionizer {
    local project session name
    if [[ -n "${KITTY_SESSIONIZER_ZMX-}" ]] && ! command -v zmx >/dev/null; then
        echo "KITTY_SESSIONIZER_ZMX is set, but zmx is not installed"
        return 1
    fi
    project=$(find "${1:-$HOME/git}" -maxdepth 3 \( -type d -o -type l \) |
        gum filter --limit 1 --no-sort --fuzzy --placeholder 'Pick a session' --prompt='⚡')
    if [[ -z "$project" ]]; then
        echo "No project found"
        return
    fi
    session="$HOME/.config/kitty/sessions/${project:t}.kitty-session"
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    if [[ -f "$session" ]]; then
        env -u ZMX_SESSION kitty --session "$session" </dev/null &>/dev/null &!
    elif [[ -n "${KITTY_SESSIONIZER_ZMX-}" ]]; then
        # name plus a few digits from the full path, so two folders called "web" do not share a session
        name="$(printf %s "${project:A:t}" | cut -c1-30)-$(printf %s "${project:A}" | cksum | cut -c1-4)"
        env -u ZMX_SESSION kitty --working-directory "$project" zmx attach "$name" </dev/null &>/dev/null &!
    else
        env -u ZMX_SESSION kitty --working-directory "$project" </dev/null &>/dev/null &!
    fi
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self ${ZMX_SESSION:+--no-response}
}

# Completions: found by compinit if it runs later, registered here if it already ran
fpath+=("${${(%):-%x}:A:h}/zsh")
if (( $+functions[compdef] )); then
    autoload -Uz _ks _ksessionizer
    compdef _ks ks
    compdef _ksessionizer ksessionizer
fi
