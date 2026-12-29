# kitty-sessionizer

Commands for managing [kitty](https://sw.kovidgoyal.net/kitty/) terminal sessions —
a tmux-sessionizer-style workflow built on kitty's remote control and session-save features. There are native fish and zsh
versions, and scripts for bash and any other shell.

![demo](docs/demo.gif)

## Requirements

- kitty with `allow_remote_control` enabled (`kitty.conf`)
- [`gum`](https://github.com/charmbracelet/gum) — used by `ksessionizer` for the fuzzy picker UI
- Optional: [`zmx`](https://zmx.sh), to [keep projects running](#keep-projects-running-with-zmx-optional) after you
  close them

## Commands

### `kd <path>`

Opens a new kitty tab, `cd`'d into `<path>`, running your shell (the scripts use kitty's default shell).

### `ksave`

Saves the current kitty session (all tabs/windows/layout) to
`~/.config/kitty/sessions/<current-dir-basename>.kitty-session`.

### `ks <name>`

Launches a saved session by name (from `~/.config/kitty/sessions/<name>.kitty-session`) in a
new kitty window, then closes the current tab. Errors out (without closing the current tab)
if no session with that name exists.

### `ksessionizer [path]`

Interactive project picker (tmux-sessionizer style):

- With `path`: searches `path` (depth 3) for directories and symlinks, and offers them via a `gum filter` picker.
- Without `path`: searches `~/git` (depth 3) for directories instead.

Once a project is picked, it loads the matching saved session
(`~/.config/kitty/sessions/<project>.kitty-session`) if one exists, otherwise opens a fresh
kitty window in that directory. Either way, the current tab is closed afterward.

## Shortcuts

| Shortcut | What it does |
| --- | --- |
| `ctrl+shift+s` | Saves the session like `ksave`, without opening the file, and shows a notification |
| `ctrl+shift+m` | Asks for a name and saves the session with it. Enter without a name cancels |

They also work while a program such as nvim is running. A plugin cannot add shortcuts to kitty, so copy these lines to
your `kitty.conf` and reload it with `ctrl+shift+f5`:

```
map ctrl+shift+s launch --type=background --cwd=current --allow-remote-control ~/.config/fish/functions/kitty-sessionizer.sh save
map ctrl+shift+m save_as_session --save-only --base-dir ~/.config/kitty/sessions
```

The path in the first line depends on how you [installed](#install) this:

- fish with Fisher: `~/.config/fish/functions/kitty-sessionizer.sh`
- zsh: `~/.zsh/kitty-sessionizer/functions/kitty-sessionizer.sh`
- bash and other shells: `~/.kitty-sessionizer/functions/kitty-sessionizer.sh`

`ctrl+shift+s` normally pastes the selection, which `shift+insert` does too. `ksessionizer` only finds sessions named
after their folder, so open the ones with another name with `ks <name>`.

## Keep projects running with zmx (optional)

With [zmx](https://zmx.sh), closing a project's window does not stop what is running in it. Pick the project
again and your shell, programs and scrollback are still there. Install zmx 0.8 or newer, then turn it on:

```sh
set -U KITTY_SESSIONIZER_ZMX 1            # fish, run it once
export KITTY_SESSIONIZER_ZMX=1            # zsh or bash, in ~/.zshrc or ~/.bashrc
```

Open projects with `ksessionizer` or `ks` as always. Every tab and split you open in that window is kept too, and
`ksave` saves which one goes where. Sessions you saved before turning this on work as they are. Any value other than
`1` turns it off.

- The project opens with its saved session, and then a tab for each other shell that was open when you closed it.
  Without a saved session, every shell gets a tab.
- If you closed only the window of a shell, it stays closed, unless a program is still running in it. A notification
  tells you how many there are. A new split or tab brings one back, and `kd` always opens a new one.
- The splits and tabs of the saved session always come back, even if you closed them. Run `ksave` to save it without
  them.
- Close the whole kitty window to leave a project. If you close its tabs one by one, only the last one comes back.
- A program started with `&` does not count as running.
- Inside a project, `ksave` always saves under the project's name, whatever folder you are in.
- Each shell gets a name like `my-app-4821.1`. Use `zmx ls` to see what is running and `zmx kill <name>` to stop one.
  Typing `exit` ends it too.
- Windows that a session file starts with a program, such as `launch nvim`, are not kept. Only shells are.
- The shell is fish or zsh if you use that version, and `$SHELL` with the scripts. bash starts as a login shell, so
  make sure your `~/.bash_profile` loads `~/.bashrc`.
- If you turn this off later, your saved sessions open with normal shells again.
- zmx uses `ctrl+\` to detach, which closes the window. If you need that key, for example in nvim, turn it off with
  `set -Ux ZMX_NO_DETACH_KEY 1` in fish or `export ZMX_NO_DETACH_KEY=1` in zsh and bash.
- kitty may ask before closing a zmx window because "zmx" is running. It is safe to say yes.
- While a program such as nvim is running, kitty's `new_window_with_cwd` can open the project folder instead of the
  one you are in. In bash, this and `ksave` need `bash/completion.bash` to know the folder, and bash 4 or
  newer (macOS comes with 3.2).
- If you open the same project twice, both windows show the same shells. Without `listen_on` in `kitty.conf`, `kd` and
  `ksessionizer` then act on both.
- Sessions do not survive a reboot, unless you turn on the next part.

### After a reboot

Nothing can keep programs running while the computer is off, but your projects can come back the way they were. This
needs zmx 1.0 or newer:

```sh
set -U KITTY_SESSIONIZER_RESTORE 1        # fish, run it once
export KITTY_SESSIONIZER_RESTORE=1        # zsh or bash
```

Every shell opened from then on is saved once a minute. After a reboot, open the project as always. Each shell comes
back in its folder, with its old text above a "restored" line, and with the program it was running:

- `nvim`, `vim`, `vi`, `htop`, `btop`, `top`, `less`, `man` and `tail` start on their own.
- Anything else, such as a server, is typed at the prompt but not run. Press enter to run it, or `ctrl+c` to drop it.

To choose which ones start on their own, give the whole list:

```sh
set -U KITTY_SESSIONIZER_AUTORUN nvim htop npm           # fish
export KITTY_SESSIONIZER_AUTORUN="nvim htop npm"         # zsh or bash
```

- **The last 1000 lines of each shell and the command it is running are stored as plain text** in
  `~/.local/state/kitty-sessionizer`, in folders that only you can read. If you print passwords or pass them to a
  command, they end up there too. They are deleted when the shell ends, or after 30 days without opening it.
- What a program had in memory is gone: unsaved files, variables, background jobs. nvim opens with the same
  arguments, not with the files you opened later.
- Of a pipe such as `cat log | grep error`, only the first command comes back.
- The text from before you opened nvim or another full screen program is the one from the last save at the prompt.

## Completions

- `ks` tab-completes against saved session names in `~/.config/kitty/sessions/`.
- `ksessionizer` tab-completes directories.

These work in fish, zsh and bash.

## Install

### fish

Via [Fisher](https://github.com/jorgebucaran/fisher):

```fish
fisher install <your-username>/kitty-sessionizer
# or if you don't want to fork:
fisher install BearDad/kitty-sessionizer

```

### zsh

Clone it and load the plugin from your `.zshrc` (run this in zsh):

```zsh
git clone https://github.com/BearDad/kitty-sessionizer ~/.zsh/kitty-sessionizer
echo 'source ~/.zsh/kitty-sessionizer/kitty-sessionizer.plugin.zsh' >> "${ZDOTDIR:-$HOME}/.zshrc"
```

Then open a new terminal. If the commands are not found, check which `.zshrc` your zsh really reads:
`echo ${ZDOTDIR:-$HOME}/.zshrc`. Some setups, such as HyDE, move it to `~/.config/zsh/`.

Or use a plugin manager, for example `antidote install BearDad/kitty-sessionizer` or
`zinit light BearDad/kitty-sessionizer`.

Tab completion needs zsh's `compinit`, which most setups already run.

### bash

```bash
git clone https://github.com/BearDad/kitty-sessionizer ~/.kitty-sessionizer
cat >> ~/.bashrc <<'EOF'
export PATH="$HOME/.kitty-sessionizer/bin:$PATH"
source ~/.kitty-sessionizer/bash/completion.bash
EOF
```

Then open a new terminal. On macOS, use `~/.bash_profile` instead of `~/.bashrc`.

### Any other shell

The commands in `bin/` are plain `sh` scripts, so they work from any shell. Clone the repo as
above and add its `bin` folder to your `PATH`. For example, in nushell's `config.nu`:

```nu
$env.PATH = ($env.PATH | prepend ("~/.kitty-sessionizer/bin" | path expand))
```

There is no tab completion for these shells.

## Notes

kitty's `save_as_session` only captures layout, working directories, and launch commands, not the programs that are
running. To keep those too, use [zmx](#keep-projects-running-with-zmx-optional).
