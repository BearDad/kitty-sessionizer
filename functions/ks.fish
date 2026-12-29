function ks --description 'Load a saved session by name. ksessionizer also gives the project folder, for when there is no saved session'
    set session ~/.config/kitty/sessions/$argv[1].kitty-session
    if not test -f "$session"; and test -z "$argv[2]"
        echo "No such session: $argv[1]"
        return 1
    end
    if test -n "$KITTY_SESSIONIZER_ZMX"; and not command -q zmx
        echo "KITTY_SESSIONIZER_ZMX is set, but zmx is not installed"
        return 1
    end
    __kitty_sessionizer_env
    # Without -u, zmx would switch this session instead of starting one in the new kitty
    if test -z "$KITTY_SESSIONIZER_ZMX"
        if test -f "$session"
            env -u ZMX_SESSION kitty --session $session </dev/null &>/dev/null &
        else
            env -u ZMX_SESSION kitty --working-directory $argv[2] </dev/null &>/dev/null &
        end
    else
        set dir $argv[1]
        set name
        if test -f "$session"
            set name (sed -nE 's/^launch .*( zmx attach |--var=zmx=)([A-Za-z0-9._-]+)\.[0-9]+( .*)?$/\2/p' $session | head -n 1) # the name it already has
        else
            set dir (builtin realpath -- $argv[2])
        end
        if test -z "$name"
            # Short and simple, because it becomes a socket path. The digits keep two folders called "web" apart
            set name (basename $dir | LC_ALL=C tr -c 'A-Za-z0-9._\n-' _ | cut -c1-30)
            test "$name" = "$dir"; or set name $name-(printf %s $dir | cksum | string sub -l 4)
        end
        # What kitty runs in new tabs and splits: a zmx shell, with the first number that is not on screen.
        # It stores the name in the kitty window, and ksave saves it
        set new_shell '[ $# = 0 ] || exec "$SHELL" "$@"; kz=1; tab=$(printf "\t"); while zmx ls 2>/dev/null | grep -F "name=$ZMX_SESSION_PREFIX$0.$kz$tab" | grep -q "clients=[1-9]"; do kz=$((kz+1)); done; printf "\033]1337;SetUserVar=zmx=%s\007" "$(printf %s "$0.$kz" | base64 | tr -d "\n")"; exec zmx attach "$0.$kz"'
        # kitty fills in $KITTY_SESSIONIZER_NAME
        set new_shell "shell=sh -c '$new_shell' \$KITTY_SESSIONIZER_NAME"
        if test -f "$session"
            # Give every shell in the saved session its zmx name: the one ksave stored, or else the next free number
            KITTY_SESSIONIZER_NAME=$name command awk '
    { line[NR] = $0 }
    $1 == "launch" { while (match($0, /\.[0-9]+/)) { used[substr($0, RSTART + 1, RLENGTH - 1) + 0]; $0 = substr($0, RSTART + RLENGTH) } }
    END {
        q = "\047"
        word = "^([^ \"\\\\\\\\" q "]|\\\\\\\\.|\"[^\"]*\"|" q "[^" q "]*" q ")+ *"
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
    ' $session | env -u ZMX_SESSION KITTY_SESSIONIZER_NAME=$name kitty -o $new_shell --session - &>/dev/null &
        else
            env -u ZMX_SESSION KITTY_SESSIONIZER_NAME=$name kitty -o $new_shell --working-directory $argv[2] zmx attach $name.1 </dev/null &>/dev/null &
        end
    end
    disown
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self (test -n "$ZMX_SESSION"; and echo --no-response)
end
