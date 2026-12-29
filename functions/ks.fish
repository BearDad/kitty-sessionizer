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
    # Without -u, zmx would switch this session instead of starting one in the new kitty
    if test "$KITTY_SESSIONIZER_ZMX" != 1
        if test -f "$session"
            env -u ZMX_SESSION kitty --session $session </dev/null >/dev/null 2>&1 &
        else
            env -u ZMX_SESSION kitty --working-directory $argv[2] </dev/null >/dev/null 2>&1 &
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
            set name (printf %s (basename -- $dir | string collect) | LC_ALL=C tr -c 'A-Za-z0-9._-' _ | cut -c1-30)
            test "$name" = "$dir"; or set name $name-(printf %s $dir | cksum | string sub -l 4)
        end
        # What kitty runs in new tabs and splits: a zmx shell, with the first number that is not on screen (kd: that
        # does not exist). The lock stops two windows from taking the same one. ksave saves the name from the window
        set new_shell '
            [ $# = 0 ] || exec "$SHELL" "$@";
            kz_tab=$(printf "\t"); kz_min=1; kz_n=1; kz_try=0;
            [ -z "$KITTY_SESSIONIZER_NEW" ] || kz_min=0; unset KITTY_SESSIONIZER_NEW;
            kz_used() { zmx ls 2>/dev/null | grep -F "name=$ZMX_SESSION_PREFIX$0.$kz_n$kz_tab" | grep -q "clients=[$1-9]"; };
            kz_lock=${XDG_RUNTIME_DIR:-/tmp}/kitty-sessionizer-$0;
            until mkdir "$kz_lock" 2>/dev/null || [ $kz_try = 40 ]; do sleep 0.05; kz_try=$((kz_try+1)); done;
            while kz_used $kz_min; do kz_n=$((kz_n+1)); done;
            ( ( kz_try=0; until kz_used 1 || [ $kz_try = 40 ]; do sleep 0.05; kz_try=$((kz_try+1)); done; rmdir "$kz_lock" ) >/dev/null 2>&1 & );
            printf "\033]1337;SetUserVar=zmx=%s\007" "$(printf %s "$0.$kz_n" | base64 | tr -d "\n")";
            exec zmx attach "$0.$kz_n"
        '
        set new_shell "shell=sh -c '"(string join ' ' -- (string split \n -- $new_shell))"' \$KITTY_SESSIONIZER_NAME" # kitty fills in the name
        # PROJECT is for ksave. SHELL is what zmx starts
        set vars KITTY_SESSIONIZER_NAME=$name KITTY_SESSIONIZER_PROJECT=$argv[1] SHELL=(status fish-path)
        if test -f "$session"
            # Give every shell in the saved session its zmx name: the one ksave stored, or else the next free number
            KITTY_SESSIONIZER_NAME=$name command awk '
    BEGIN {
        q = "\047"
        word = "^([^ \"\\\\\\\\" q "]|\\\\\\\\.|\"(\\\\\\\\.|[^\"\\\\\\\\])*\"|" q "[^" q "]*" q ")+ *"
        flag = "^--(dock-skip-focus|keep-focus|dont-take-focus|hold|copy-colors|copy-cmdline|copy-env|allow-remote-control|stdin-add-formatting|stdin-add-line-wrap-markers|hold-after-ssh)$"
    }
    function next_word(   w) {
        if (!match(cmd, word)) return ""
        w = substr(cmd, 1, RLENGTH); cmd = substr(cmd, RLENGTH + 1)
        sub(/ +$/, "", w); return w
    }
    { sub(/^[ \t]+/, "") }
    # kitty reads this from a pipe, so it needs full paths
    $1 == "cd" && $2 != "" && $2 !~ /^[\/~$]/ { dir = FILENAME; sub(/[^\/]*$/, "", dir); sub(/^cd +/, ""); $0 = "cd " dir $0 }
    { line[NR] = $0 }
    $1 == "launch" {
        cmd = $0; opts = next_word(); name = ""
        while (cmd ~ ("^" q "?(-|kitty-unserialize-data=)")) {
            w = next_word(); if (w == "") break
            if (w ~ /^--env=KITTY_SESSIONIZER_NEW=/) continue
            opts = opts " " w
            if (w ~ /^--var=zmx=[A-Za-z0-9._-]+$/) name = substr(w, 11)
            else if (w ~ /^-/ && w !~ /=/ && w !~ flag) opts = opts " " next_word()
        }
        if (cmd ~ /^zmx attach /) { name = cmd; sub(/^zmx attach /, "", name); sub(/ .*/, "", name) }
        else if (cmd ~ /^(([^ ]*\/)?(fish|zsh|bash)( -[A-Za-z-]+)* *)?$/) { shell[NR] = 1; before[NR] = opts; after[NR] = cmd }
        names[NR] = name
        if (match(name, /\.[0-9]+$/)) used[substr(name, RSTART + 1) + 0]
    }
    END {
        for (i = 1; i <= NR; i++) {
            if (shell[i]) {
                if (names[i] == "") { do n++; while (n in used); names[i] = ENVIRON["KITTY_SESSIONIZER_NAME"] "." n }
                line[i] = before[i] " zmx attach " names[i] " " after[i]
            }
            print line[i]
        }
    }
    ' $session | env -u ZMX_SESSION -u KITTY_SESSIONIZER_NEW $vars kitty -o $new_shell --session - >/dev/null 2>&1 &
        else
            env -u ZMX_SESSION -u KITTY_SESSIONIZER_NEW $vars kitty -o $new_shell --working-directory $argv[2] zmx attach $name.1 </dev/null >/dev/null 2>&1 &
        end
    end
    disown
    # Inside zmx this shell outlives the tab, so it must not wait for an answer
    kitty @ close-tab --self (test -n "$ZMX_SESSION"; and echo --no-response)
end
