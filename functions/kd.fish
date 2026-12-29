function kd
    set dir (builtin realpath --no-symlinks -- $argv[1])
    __kitty_sessionizer_env
    if test -n "$ZMX_SESSION"; and test "$KITTY_SESSIONIZER_ZMX" = 1
        kitty @ launch --type=tab --cwd $dir --env KITTY_SESSIONIZER_NEW=1 # a new zmx shell, see kitty-sessionizer.sh
    else
        kitty @ launch --type=tab --cwd $dir fish
    end
end
