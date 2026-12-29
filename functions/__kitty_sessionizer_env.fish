function __kitty_sessionizer_env --description 'Inside zmx, update the kitty ids: after re-attaching they are old'
    test -n "$ZMX_SESSION"; or return 0
    for line in (zmx print-env .)
        if string match -q -- '-*' $line
            set -e (string sub -s 2 -- $line)
        else
            set -gx (string split -m 1 = -- $line)
        end
    end
end
