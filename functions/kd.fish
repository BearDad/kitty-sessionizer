function kd
    kitty @ launch --type=tab --cwd (builtin realpath --no-symlinks -- $argv[1]) fish
end
