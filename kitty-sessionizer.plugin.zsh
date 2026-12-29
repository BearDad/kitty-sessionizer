# kitty-sessionizer for zsh. Same commands as the fish version.

_kitty_sessionizer_dir="${${(%):-%x}:A:h}"

# Open a tab in <path>
function kd {
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    if [[ -n "${ZMX_SESSION-}" && "${KITTY_SESSIONIZER_ZMX-}" == 1 ]]; then
        kitty @ launch --type=tab --cwd "${1:a}" --env KITTY_SESSIONIZER_NEW=1 # a new zmx shell, see kitty-sessionizer.sh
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
    local session="$HOME/.config/kitty/sessions/$1.kitty-session"
    if [[ ! -f "$session" && -z "${2-}" ]]; then
        echo "No such session: $1"
        return 1
    fi
    if [[ "${KITTY_SESSIONIZER_ZMX-}" == 1 ]] && ! command -v zmx >/dev/null; then
        echo "KITTY_SESSIONIZER_ZMX is set, but zmx is not installed"
        return 1
    fi
    [[ -z "${ZMX_SESSION-}" ]] || eval "$(zmx print-env -s .)" # after re-attaching, the kitty ids are old
    if [[ "${KITTY_SESSIONIZER_ZMX-}" == 1 ]]; then
        env SHELL="$(whence -p zsh)" KITTY_SESSIONIZER_RESTORE="${KITTY_SESSIONIZER_RESTORE-}" \
            ${KITTY_SESSIONIZER_AUTORUN+KITTY_SESSIONIZER_AUTORUN="$KITTY_SESSIONIZER_AUTORUN"} \
            "$_kitty_sessionizer_dir/functions/kitty-sessionizer.sh" open "$@" </dev/null >/dev/null 2>&1 &!
    elif [[ -f "$session" ]]; then
        env -u ZMX_SESSION kitty --session "$session" </dev/null >/dev/null 2>&1 &!
    else
        env -u ZMX_SESSION kitty --working-directory "$2" </dev/null >/dev/null 2>&1 &!
    fi
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self ${ZMX_SESSION:+--no-response}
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
fpath+=("$_kitty_sessionizer_dir/zsh")
if (( $+functions[compdef] )); then
    autoload -Uz _ks _ksessionizer
    compdef _ks ks
    compdef _ksessionizer ksessionizer
fi
