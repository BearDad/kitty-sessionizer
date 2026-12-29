# Tab completion for bash. Source it from ~/.bashrc

# kitty does not load its shell integration inside zmx. Load the part that reports the prompt and the current folder,
# for ksave and new_window_with_cwd. It needs bash 4 and does not work with "set -u"
if [ -n "${ZMX_SESSION-}" ] && [ "${BASH_VERSINFO[0]}" -ge 4 ] && [[ $- != *u* ]] &&
    [ -r "${KITTY_INSTALLATION_DIR-}/shell-integration/bash/kitty.bash" ]; then
    KITTY_SHELL_INTEGRATION="no-cursor no-title no-complete no-sudo"
    source "$KITTY_INSTALLATION_DIR/shell-integration/bash/kitty.bash"
fi

_ks() {
    local session name typed
    typed=${2//\\/} # "my\ proj" -> "my proj"
    COMPREPLY=()
    for session in ~/.config/kitty/sessions/*.kitty-session; do
        [[ -f $session ]] || continue
        name=${session##*/}
        name=${name%.kitty-session}
        [[ $name == "$typed"* ]] || continue
        # readline keeps an open quote, so only escape unquoted words
        [[ ${COMP_WORDS[COMP_CWORD]} == [\"\']* ]] || name=$(printf '%q' "$name")
        COMPREPLY+=("$name")
    done
}
complete -F _ks ks
complete -o dirnames kd ksessionizer
