function ksave
    set name (basename (pwd))
    # In a zmx project, always use the project's name: another one would make two projects share shells
    test -n "$ZMX_SESSION"; and set -q KITTY_SESSIONIZER_PROJECT; and set name $KITTY_SESSIONIZER_PROJECT
    set session ~/.config/kitty/sessions/$name.kitty-session
    __kitty_sessionizer_env
    # kitty only trusts the folder of a shell at its prompt, and this one is busy with ksave
    if test -n "$ZMX_SESSION"
        printf '\033]7;kitty-shell-cwd://%s\007\033]133;A\007' "$PWD" && sleep 0.1
    end
    kitty @ action save_as_session (string escape --no-quoted $session) # kitty splits this again at spaces
end
