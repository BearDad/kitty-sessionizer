function ks
    set session ~/.config/kitty/sessions/$argv[1].kitty-session
    if not test -f "$session"
        echo "No such session: $argv[1]"
        return 1
    end
    __kitty_sessionizer_env
    env -u ZMX_SESSION kitty --session $session </dev/null &>/dev/null & # with ZMX_SESSION, zmx would switch this session
    disown
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self (test -n "$ZMX_SESSION"; and echo --no-response)
end
