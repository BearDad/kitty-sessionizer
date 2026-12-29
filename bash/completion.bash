# Tab completion for bash. Source it from ~/.bashrc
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
