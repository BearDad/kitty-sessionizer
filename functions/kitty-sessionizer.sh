#!/bin/sh
# What the fish, zsh and sh versions of the commands share: everything for zmx, and the shortcut to save. See the README.
#
#   open <name> [folder]   ks: start kitty with the saved session <name>, or else with the folder
#   window                 what kitty runs in new tabs and splits: one zmx shell
#   save                   for a shortcut in kitty.conf: ksave, but it works while a program is running
#
# It passes these to itself through kitty and zmx:
#   KITTY_SESSIONIZER_NAME      zmx name of the project. Its shells are NAME.1, NAME.2...
#   KITTY_SESSIONIZER_PROJECT   name of the saved session, for ksave
#   KITTY_SESSIONIZER_NEW       set by kd: open a new shell, not one that was closed

# ---------------------------------------------------------------------------------------------------------- open

# Give every shell in a saved session its zmx name: the one ksave stored, or else the next free number
add_zmx() {
    shell_name=${SHELL##*/} awk '
    BEGIN {
        q = "\047"
        word = "^([^ \"\\\\" q "]|\\\\.|\"(\\\\.|[^\"\\\\])*\"|" q "[^" q "]*" q ")+ *"
        flag = "^--(dock-skip-focus|keep-focus|dont-take-focus|hold|copy-colors|copy-cmdline|copy-env|allow-remote-control|stdin-add-formatting|stdin-add-line-wrap-markers|hold-after-ssh)$"
    }
    function next_word(   w) {
        if (!match(cmd, word)) return ""
        w = substr(cmd, 1, RLENGTH); cmd = substr(cmd, RLENGTH + 1)
        sub(/ +$/, "", w); return w
    }
    function add_shell() { line[++n_lines] = "launch"; shell[n_lines] = 1; before[n_lines] = "launch" }
    { sub(/^[ \t]+/, "") }
    # kitty starts a shell in a tab that has none. Say so, for the END part
    $1 == "new_os_window" && !has_shell { add_shell() }
    $1 == "new_tab" || $1 == "new_os_window" { has_shell = 0 }
    $1 == "launch" { has_shell = 1 }
    # kitty reads this from a pipe, so it needs full paths
    $1 == "cd" && $2 != "" && $2 !~ /^[\/~$]/ { dir = FILENAME; sub(/[^\/]*$/, "", dir); sub(/^cd +/, ""); $0 = "cd " dir $0 }
    { line[++n_lines] = $0 }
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
        else if (cmd ~ /^(([^ ]*\/)?(fish|zsh|bash)( -[A-Za-z-]+)* *)?$/) { shell[n_lines] = 1; before[n_lines] = opts; after[n_lines] = cmd
            # the shell that zmx starts anyway
            sub(/ +$/, "", cmd); sub(/.*\//, "", cmd); if (cmd == ENVIRON["shell_name"]) after[n_lines] = "" }
        names[n_lines] = name
        if (match(name, /\.[0-9]+$/)) used[substr(name, RSTART + 1) + 0]
    }
    END {
        if (!has_shell) add_shell()
        for (i = 1; i <= n_lines; i++) {
            if (shell[i]) {
                if (names[i] == "") { do n++; while (n in used); names[i] = ENVIRON["KITTY_SESSIONIZER_NAME"] "." n }
                line[i] = before[i] " zmx attach " names[i] " " after[i]
            }
            print line[i]
        }
    }
    ' "$1"
}

open_project() {
    session=$HOME/.config/kitty/sessions/$1.kitty-session dir=$1 name=
    if [ -f "$session" ]; then
        name=$(sed -nE 's/^launch .*( zmx attach |--var=zmx=)([A-Za-z0-9._-]+)\.[0-9]+( .*)?$/\2/p' "$session" | head -n 1) # the name it already has
    else
        dir=$(CDPATH= cd -P -- "$2" && pwd)
    fi
    if [ -z "$name" ]; then
        # Short and simple, because it becomes a socket path. The digits keep two folders called "web" apart
        name=$(printf %s "${dir##*/}" | LC_ALL=C tr -c 'A-Za-z0-9._-' _ | cut -c1-30)
        [ "$name" = "$dir" ] || name=$name-$(printf %s "$dir" | cksum | cut -c1-4)
    fi
    KITTY_SESSIONIZER_NAME=$name KITTY_SESSIONIZER_PROJECT=$1 KITTY_SESSIONIZER_SCRIPT=$0
    export KITTY_SESSIONIZER_NAME KITTY_SESSIONIZER_PROJECT KITTY_SESSIONIZER_SCRIPT
    # With ZMX_SESSION, zmx would switch this session instead of starting one in the new kitty
    unset ZMX_SESSION KITTY_SESSIONIZER_NEW
    # kitty fills in the variable
    if [ -f "$session" ]; then
        add_zmx "$session" | kitty -o 'shell=sh $KITTY_SESSIONIZER_SCRIPT window' --session -
    else
        exec kitty -o 'shell=sh $KITTY_SESSIONIZER_SCRIPT window' --working-directory "$2" zmx attach "$name.1"
    fi
}

# -------------------------------------------------------------------------------------------------------- window

# in_use <n>: is the shell with this number on screen? For kd: does it exist?
in_use() {
    if [ -n "$new" ]; then
        clients='clients=[0-9]'
    else
        clients='clients=[1-9]'
    fi
    zmx ls 2>/dev/null | grep -F "name=$ZMX_SESSION_PREFIX$KITTY_SESSIONIZER_NAME.$1$(printf '\t')" | grep -qE "$clients|err=" # err: it does not answer, so it is not free
}

open_window() {
    new=$KITTY_SESSIONIZER_NEW n=1 try=0
    unset KITTY_SESSIONIZER_NEW
    # Two windows that open at the same time must not take the same number. The lock is a link to the process id of
    # its owner, which exec keeps
    lock=${XDG_RUNTIME_DIR:-/tmp}/kitty-sessionizer-$KITTY_SESSIONIZER_NAME.lock
    until ln -s $$ "$lock" 2>/dev/null || [ $try = 400 ]; do
        owner=$(readlink "$lock")
        # Left by a window that closed too early. Only one at a time may remove it, or they would remove a new one
        if [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null && mkdir "$lock.old" 2>/dev/null; then
            [ "$owner" != "$(readlink "$lock")" ] || rm "$lock"
            rmdir "$lock.old"
        fi
        sleep 0.05
        try=$((try + 1))
    done
    while in_use $n; do n=$((n + 1)); done
    (
        (
            new=
            until in_use $n; do kill -0 $$ || exit; sleep 0.05; done
            [ "$(readlink "$lock")" != $$ ] || rm "$lock"
        ) >/dev/null 2>&1 &
    )
    # Tell kitty the name, so ksave saves it
    printf '\033]1337;SetUserVar=zmx=%s\007' "$(printf %s "$KITTY_SESSIONIZER_NAME.$n" | base64 | tr -d '\n')"
    exec zmx attach "$KITTY_SESSIONIZER_NAME.$n"
}

# ---------------------------------------------------------------------------------------------------------- save

notify() { notify-send -a kitty "$1" || osascript -e 'on run a' -e 'display notification (item 1 of a)' -e 'end run' "$1"; }

save_project() {
    name=$(basename "$PWD")
    # From the kitty that ks opened. With ZMX_SESSION, this is a kitty that was started inside a project
    [ -n "$ZMX_SESSION" ] || name=${KITTY_SESSIONIZER_PROJECT:-$name}
    session=$HOME/.config/kitty/sessions/$name.kitty-session
    if error=$(kitty @ action save_as_session --save-only "'$(printf %s "$session" | sed "s/'/'\\\\''/g")'" 2>&1); then # kitty splits this again at spaces
        notify "Saved $name"
    else
        notify "Could not save $name: $error"
    fi 2>/dev/null
}

case ${1-} in
open) shift; open_project "$@" ;;
window) if [ $# = 1 ]; then open_window; else shift; exec "$SHELL" "$@"; fi ;;
save) save_project ;;
esac
