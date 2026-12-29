#!/bin/sh
# What the fish, zsh and sh versions of the commands share: everything for zmx, and the shortcut to save. See the README.
#
#   open <name> [folder]   ks: start kitty with the saved session <name>, or else with the folder
#   window                 what kitty runs in new tabs and splits: one zmx shell
#   closed <name>          runs after the window of a shell closes, see mark_closed
#   save                   for a shortcut in kitty.conf: ksave, but it works while a program is running
#   anything else          what zmx starts: your shell. It gets this file as $SHELL, to restore it after a reboot
#
# It passes these to itself through kitty and zmx:
#   KITTY_SESSIONIZER_NAME      zmx name of the project. Its shells are NAME.1, NAME.2...
#   KITTY_SESSIONIZER_PROJECT   name of the saved session, for ksave
#   KITTY_SESSIONIZER_SHELL     your real shell
#   KITTY_SESSIONIZER_NEW       set by kd: open a new shell, not one that was closed
#   KITTY_SESSIONIZER_ATTACH    for the windows of the layout: the shell to show, and what to run in it

state=${XDG_STATE_HOME:-$HOME/.local/state}/kitty-sessionizer # NAME.1.closed: you closed only the window of that shell
self=$0

boot_id() { cat /proc/sys/kernel/random/boot_id 2>/dev/null || sysctl -n kern.bootsessionuuid; }

# saved <shell>: is there something from before the last reboot?
saved() {
    [ "$KITTY_SESSIONIZER_RESTORE" = 1 ] && [ -f "$state/$1/boot" ] && [ "$(cat "$state/$1/boot")" != "$(boot_id)" ]
}

# The shells of the project: number, how many windows show it (? if it does not answer) and process id. The ones from
# before a reboot have "program" or "prompt" there: what they had
shells() {
    prefix=$ZMX_SESSION_PREFIX$KITTY_SESSIONIZER_NAME.
    {
        zmx ls 2>/dev/null
        for old in "$state/$prefix"*/boot; do
            old=${old%/boot}
            saved "${old##*/}" || continue
            if [ -n "$(cat "$old/program")" ]; then was=program; else was=prompt; fi
            printf 'name=%s\tpid=%s\tclients=0\n' "${old##*/}" $was
        done
    } | awk -F '\t' -v name="$prefix" '
        {
            windows = match($0, /\tclients=[0-9]+/) ? substr($0, RSTART + 9, RLENGTH - 9) : "?"
            pid = match($0, /\tpid=[0-9a-z]+/) ? substr($0, RSTART + 5, RLENGTH - 5) : "?"
            sub(/^.*name=/, "", $1); n = substr($1, length(name) + 1)
        }
        index($1, name) == 1 && n ~ /^[0-9]+$/ && !seen[n]++ { print n, windows, pid }
    ' | sort -n
}

# busy <process id>: is a program running in this shell?
busy() {
    case $1 in
    program) return 0 ;;
    prompt) return 1 ;;
    esac
    [ "$(ps -o tpgid= -p "$1" | tr -d ' ')" != "$1" ]
}

# ---------------------------------------------------------------------------------------------------------- open

# Give every shell in a saved session its zmx name: the one ksave stored, or else the next free number
add_zmx() {
    shell_name=${KITTY_SESSIONIZER_SHELL##*/} awk '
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
        cmd = $0; opts = next_word(); name = run = ""
        while (cmd ~ ("^" q "?(-|kitty-unserialize-data=)")) {
            w = next_word(); if (w == "") break
            if (w ~ ("^" q "?--env=KITTY_SESSIONIZER_(NEW|ATTACH)=")) {
                if (w ~ /ATTACH=[^ ]+ /) { run = w; gsub(q, "", run); sub(/^[^ ]+ +/, "", run) }
                continue
            }
            opts = opts " " w
            if (w ~ /^--var=zmx=[A-Za-z0-9._-]+$/) name = substr(w, 11)
            else if (w ~ /^-/ && w !~ /=/ && w !~ flag) opts = opts " " next_word()
        }
        if (cmd == "") cmd = run
        if (cmd ~ /^zmx attach /) { name = cmd; sub(/^zmx attach /, "", name); sub(/ .*/, "", name); sub(/^zmx attach [^ ]+ */, "", cmd) }
        if (cmd ~ /^(([^ ]*\/)?(fish|zsh|bash)( -[A-Za-z-]+)* *)?$/) { shell[n_lines] = 1; before[n_lines] = opts; after[n_lines] = cmd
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
                line[i] = before[i] " " q "--env=KITTY_SESSIONIZER_ATTACH=" names[i] " " after[i] q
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
    KITTY_SESSIONIZER_NAME=$name KITTY_SESSIONIZER_PROJECT=$1 KITTY_SESSIONIZER_SHELL=$SHELL KITTY_SESSIONIZER_SCRIPT=$self
    export KITTY_SESSIONIZER_NAME KITTY_SESSIONIZER_PROJECT KITTY_SESSIONIZER_SHELL KITTY_SESSIONIZER_SCRIPT
    [ "$KITTY_SESSIONIZER_RESTORE" != 1 ] || export SHELL="$self"
    # With ZMX_SESSION, zmx would switch this session instead of starting one in the new kitty
    unset ZMX_SESSION KITTY_SESSIONIZER_NEW KITTY_SESSIONIZER_ATTACH
    find "$state" -mindepth 1 -maxdepth 1 -mtime +30 -exec rm -rf {} + 2>/dev/null # shells that never came back

    # The layout, and then a tab for each shell that it does not have and no window shows. Not for the ones you closed,
    # unless a program is running there. Asked twice, because zmx counts every zmx command as a window for a moment
    layout='' back='' closed=''
    [ ! -f "$session" ] || layout=$(add_zmx "$session")
    for shell in $({ shells; sleep 0.1; shells; } | sort -k 1,1n -k 2,2n | awk '!seen[$1]++ && $2 == "0" { print $1 ":" $3 }'); do
        n=${shell%:*}
        case $layout in *"_ATTACH=$name.$n "*) continue ;; esac
        if [ -e "$state/$ZMX_SESSION_PREFIX$name.$n.closed" ] && ! busy "${shell#*:}"; then closed="$closed $n"; else back="$back $n"; fi
    done
    project=$1
    [ -z "$2" ] || cd -- "$2" || exit
    if [ -z "$layout$back" ]; then
        set -- $closed $(shells | cut -d ' ' -f 1) 1 # there has to be one: the first there is, or else a new one
        back=$1 closed=${closed#" $1"}
    fi
    for n in $back; do
        layout="$layout
new_tab
launch '--env=KITTY_SESSIONIZER_ATTACH=$name.$n '"
    done
    set -- $closed
    [ $# = 0 ] || notify "$project, closed shells: $#. A new split brings one back, and exit ends it" 2>/dev/null
    # kitty fills in the variable
    printf '%s\n' "$layout" | kitty -o 'shell=sh $KITTY_SESSIONIZER_SCRIPT window' --session -
}

# -------------------------------------------------------------------------------------------------------- window

take_lock() {
    # Two windows that open at the same time must not take the same shell. The lock is a link to the process id of its
    # owner
    lock=${XDG_RUNTIME_DIR:-/tmp}/kitty-sessionizer-$KITTY_SESSIONIZER_NAME.lock try=0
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
}

free_lock() { [ "$(readlink "$lock")" != $$ ] || rm "$lock"; }

open_window() {
    if [ -n "$KITTY_SESSIONIZER_ATTACH" ]; then
        set -- $KITTY_SESSIONIZER_ATTACH
    else
        take_lock
        now=$(shells) n=
        # One that no window shows, or else a new one
        [ -n "$KITTY_SESSIONIZER_NEW" ] || n=$(printf '%s\n' "$now" | awk '$2 == "0" { print $1; exit }')
        if [ -z "$n" ]; then n=1; while printf '%s\n' "$now" | grep -q "^$n "; do n=$((n + 1)); done; fi
        set -- "$KITTY_SESSIONIZER_NAME.$n"
        (
            (
                until shells | grep -q "^$n [1-9]"; do kill -0 $$ || exit; sleep 0.05; done
                free_lock
            ) >/dev/null 2>&1 &
        )
    fi
    unset KITTY_SESSIONIZER_NEW KITTY_SESSIONIZER_ATTACH
    # Tell kitty the name, so ksave saves it
    printf '\033]1337;SetUserVar=zmx=%s\007' "$(printf %s "$1" | base64 | tr -d '\n')"
    rm -f "$state/$ZMX_SESSION_PREFIX$1.closed"
    trap : HUP
    zmx attach "$@"
    trap '' HUP # the window is gone, but the next part has to finish
    sh "$self" closed "$1" </dev/null >/dev/null 2>&1 &
}

# If only this window closed, and not the whole project, remember it: the project does not open that shell by itself
mark_closed() {
    sleep 1 # when kitty closes, all of them go
    kill -0 "$KITTY_PID" || return
    take_lock # one at a time, because zmx counts every zmx command as a window
    now=$(shells)
    if printf '%s\n' "$now" | grep -q '^[0-9]* [1-9]' && printf '%s\n' "$now" | grep -q "^${1##*.} 0 "; then
        mkdir -p "$state" && : >"$state/$ZMX_SESSION_PREFIX$1.closed"
    fi
    free_lock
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

# --------------------------------------------------------------------------------------------------------- shell

# The command line of the program that is running in the shell, ready to type again. Nothing at the prompt
running_program() {
    group=$(ps -o tpgid= -p $$ | tr -d ' ')
    [ "$group" -gt 0 ] 2>/dev/null && [ "$group" != $$ ] || return
    # Typing a control character does something: a return would run the command
    if [ -r "/proc/$group/cmdline" ]; then
        [ "$(tr -d '\0' <"/proc/$group/cmdline" | LC_ALL=C tr -cd '\001-\037\177' | wc -c)" -eq 0 ] || return
        tr '\0' '\n' <"/proc/$group/cmdline"
    else
        ps -o args= -p "$group"
    fi | LC_ALL=C awk '
        { word[NR] = $0 }
        END {
            # Only one word: a program without arguments, a title that it wrote there such as "npm run dev", or all
            # that macOS tells. There is no way to know where quotes go, so only if it needs none
            n = NR; while (n > 1 && word[n] == "") n--
            if (n == 1) { if (word[1] ~ /^[A-Za-z0-9_.,:=@%+\/ -]+$/) print word[1]; exit }
            for (i = 1; i <= NR; i++) {
                if (word[i] !~ /^[A-Za-z0-9_.,:@%+\/-][A-Za-z0-9_.,:=@%+\/-]*$/) { gsub(/\047/, "\047\\\047\047", word[i]); word[i] = "\047" word[i] "\047" }
                printf "%s%s", (i > 1 ? " " : ""), word[i]
            }
        }'
}

shell_folder() { readlink "/proc/$$/cwd" 2>/dev/null || lsof -a -p $$ -d cwd -Fn | sed -n 's/^n//p'; }

save_shell() {
    now=$(running_program)
    [ -z "$now" ] || program=
    # Typed after a reboot, but you did not run it yet: keep it for the next time
    printf '%s\n' "${now:-$program}" >"$here/program"
    shell_folder >"$here/folder"
    date '+%d %b %H:%M' >"$here/date"
    # Not while a program such as nvim has the whole screen: then zmx only gives that screen
    zmx history "$session" --vt --scrollback 1000 >"$here/history.new" 2>/dev/null
    if head -n 1 "$here/history.new" | grep -q "$esc\\[?1049h"; then
        rm "$here/history.new"
    else
        mv "$here/history.new" "$here/history"
    fi
    boot_id >"$here/boot"
}

# Types the program again. Only presses Enter for the ones in KITTY_SESSIONIZER_AUTORUN
type_program() {
    try=0
    until stty -a <"$tty" | grep -q -- '-icanon' || [ $try = 100 ]; do sleep 0.1; try=$((try + 1)); done
    enter=
    word=${program%% *}
    case " ${KITTY_SESSIONIZER_AUTORUN-nvim vim vi htop btop top less man tail} " in *" ${word##*/} "*) enter=$(printf '\r') ;; esac
    zmx send "$session" "$program$enter"
}

start_shell() {
    session=$ZMX_SESSION here=$state/$ZMX_SESSION tty=$(tty) program='' esc=$(printf '\033')
    if saved "$session"; then
        # Without the codes that change how the terminal works, only colors
        sed "s/$esc\\[?[0-9;]*[hl]//g; s/$esc\\[[0-9;]*H//g" "$here/history" 2>/dev/null
        printf '\033[0m\r\n\033[2m── restored, saved %s ──\033[0m\r\n' "$(cat "$here/date")"
        cd "$(cat "$here/folder")" 2>/dev/null
        program=$(cat "$here/program")
    fi
    umask_before=$(umask)
    umask 077
    set -m # so ctrl+c and the end of the shell do not stop it
    (
        # zmx adds the prefix to every name, and this one has it
        unset ZMX_SESSION_PREFIX
        mkdir -p "$here"
        echo $$ >"$here/pid"
        [ -z "$program" ] || type_program
        n=0
        while kill -0 $$ 2>/dev/null; do
            [ $((n % 12)) != 0 ] || save_shell
            sleep 5
            n=$((n + 1))
        done
        # The shell ended, so there is nothing to restore. Unless a new one has the name already, or the computer is
        # shutting down: then this stops during the wait
        sleep 1
        [ "$(cat "$here/pid")" != $$ ] || rm -rf "$here"
    ) </dev/null >/dev/null 2>&1 &
    set +m
    umask "$umask_before"
    exec "$SHELL" -l
}

case ${1-} in
open) shift; open_project "$@" ;;
window) if [ $# = 1 ]; then open_window; else shift; exec "$KITTY_SESSIONIZER_SHELL" "$@"; fi ;;
closed) mark_closed "$2" ;;
save) save_project ;;
*)
    export SHELL="${KITTY_SESSIONIZER_SHELL:-/bin/sh}"
    if [ $# = 0 ] && [ -n "$ZMX_SESSION" ]; then start_shell; else exec "$SHELL" "$@"; fi
    ;;
esac
