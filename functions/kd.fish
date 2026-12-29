function kd
    set dir (builtin realpath --no-symlinks -- $argv[1])
    __kitty_sessionizer_env
    if test -n "$ZMX_SESSION"
        kitty @ launch --type=tab --cwd $dir # kitty's default shell, which is a zmx one in a project
    else
        kitty @ launch --type=tab --cwd $dir fish
    end
end
