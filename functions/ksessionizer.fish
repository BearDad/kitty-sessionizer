function ksessionizer
    if test -n "$KITTY_SESSIONIZER_ZMX"; and not command -q zmx
        echo "KITTY_SESSIONIZER_ZMX is set, but zmx is not installed"
        return 1
    end
    if test -n "$argv[1]"
        set project (find $argv[1] -maxdepth 3 -type d,l | gum filter --limit 1 --no-sort --fuzzy --placeholder 'Pick a session' --prompt='⚡')

    else 
        set project (find ~/git -maxdepth 3 -type d | gum filter --limit 1 --no-sort --fuzzy --placeholder 'Pick a session' --prompt='⚡')
    end
    if test -z "$project"
        echo "No project found"
        return
    end
    set session ~/.config/kitty/sessions/(basename $project).kitty-session
    __kitty_sessionizer_env
    if test -f "$session"
        env -u ZMX_SESSION kitty --session $session </dev/null &>/dev/null &
        disown
    else if test -n "$KITTY_SESSIONIZER_ZMX"
        # name plus a few digits from the full path, so two folders called "web" do not share a session
        set dir (builtin realpath -- $project)
        set name (basename $dir | cut -c1-30)-(printf %s $dir | cksum | string sub -l 4)
        env -u ZMX_SESSION kitty --working-directory $project zmx attach $name </dev/null &>/dev/null &
        disown
    else 
        env -u ZMX_SESSION kitty --working-directory $project </dev/null &>/dev/null &
        disown
    end
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self (test -n "$ZMX_SESSION"; and echo --no-response)
end
