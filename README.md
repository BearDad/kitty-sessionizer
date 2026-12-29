# kitty-sessionizer

Fish and zsh functions for managing [kitty](https://sw.kovidgoyal.net/kitty/) terminal sessions —
a tmux-sessionizer-style workflow built on kitty's remote control and session-save features.

![demo](docs/demo.gif)

## Requirements

- kitty with `allow_remote_control` enabled (`kitty.conf`)
- [`gum`](https://github.com/charmbracelet/gum) — used by `ksessionizer` for the fuzzy picker UI

## Functions

### `kd <path>`

Opens a new kitty tab, `cd`'d into `<path>`, running your shell (fish or zsh).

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

## Completions

- `ks` tab-completes against saved session names in `~/.config/kitty/sessions/`.
- `ksessionizer` tab-completes directories.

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

## Notes

kitty's `save_as_session` only captures layout, working directories, and launch commands —
not running process state (no tmux-resurrect-style program revival).

Might try to recreate it later but for now i dont think its necessary
