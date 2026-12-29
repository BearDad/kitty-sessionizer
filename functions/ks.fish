function ks --description 'Load a saved session by name. ksessionizer also gives the project folder, for when there is no saved session'
    set session ~/.config/kitty/sessions/$argv[1].kitty-session
    if not test -f "$session"; and test -z "$argv[2]"
        echo "No such session: $argv[1]"
        return 1
    end
    if test "$KITTY_SESSIONIZER_ZMX" = 1; and not command -q zmx
        echo "KITTY_SESSIONIZER_ZMX is set, but zmx is not installed"
        return 1
    end
    __kitty_sessionizer_env
    if test "$KITTY_SESSIONIZER_ZMX" = 1
        # The variables may be universal, which other programs do not see
        set vars SHELL=(status fish-path) KITTY_SESSIONIZER_RESTORE=$KITTY_SESSIONIZER_RESTORE
        set -q KITTY_SESSIONIZER_AUTORUN; and set -a vars KITTY_SESSIONIZER_AUTORUN="$KITTY_SESSIONIZER_AUTORUN"
        set script (dirname (builtin realpath (status filename)))/kitty-sessionizer.sh
        env $vars $script open $argv </dev/null >/dev/null 2>&1 &
    else if test -f "$session"
        env -u ZMX_SESSION kitty --session $session </dev/null >/dev/null 2>&1 &
    else
        env -u ZMX_SESSION kitty --working-directory $argv[2] </dev/null >/dev/null 2>&1 &
    end
    disown
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self (test -n "$ZMX_SESSION"; and echo --no-response)
end
