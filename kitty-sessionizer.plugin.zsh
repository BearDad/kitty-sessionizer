# kitty-sessionizer for zsh. Same commands as the fish version.

# Open a tab in <path>
function kd {
    kitty @ launch --type=tab --cwd "${1:a}" zsh
}

# Save the current session, named after the current directory
function ksave {
    local session="$HOME/.config/kitty/sessions/${PWD:t}.kitty-session"
    kitty @ action save_as_session "${(qq)session}" # kitty splits this again at spaces
}

# Load a saved session by name
function ks {
    local session="$HOME/.config/kitty/sessions/$1.kitty-session"
    if [[ ! -f "$session" ]]; then
        echo "No such session: $1"
        return 1
    fi
    kitty --session "$session" &!
    kitty @ close-tab --self
}

# Pick a project, then load its session or open a new window there
function ksessionizer {
    local project session
    project=$(find "${1:-$HOME/git}" -maxdepth 3 \( -type d -o -type l \) |
        gum filter --limit 1 --no-sort --fuzzy --placeholder 'Pick a session' --prompt='⚡')
    if [[ -z "$project" ]]; then
        echo "No project found"
        return
    fi
    session="$HOME/.config/kitty/sessions/${project:t}.kitty-session"
    if [[ -f "$session" ]]; then
        kitty --session "$session" &!
    else
        kitty --working-directory "$project" &!
    fi
    kitty @ close-tab --self
}

# Completions: found by compinit if it runs later, registered here if it already ran
fpath+=("${${(%):-%x}:A:h}/zsh")
if (( $+functions[compdef] )); then
    autoload -Uz _ks _ksessionizer
    compdef _ks ks
    compdef _ksessionizer ksessionizer
fi
