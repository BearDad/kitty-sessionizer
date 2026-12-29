function kd
    __kitty_sessionizer_env
    kitty @ launch --type=tab --cwd (builtin realpath --no-symlinks -- $argv[1]) fish
end
