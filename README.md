# fsh — fish's comforts, POSIX syntax

fsh turns zsh into fish: autosuggestions, syntax highlighting, abbreviations,
fish's prompt, its key bindings, `prevd`/`nextd`, man-page completions and
the rest — while you keep writing ordinary POSIX shell (`export FOO=bar`,
`for x in *; do …; done`, `$(…)`, `2>&1`, heredocs). Snippets from READMEs,
`eval "$(tool init zsh)"` lines and tools that only support bash/zsh all just
work.

It starts **faster than fish**: the first prompt appears in ~5 ms (fish:
12–19 ms on the same machine), and there are no update checks or nags, ever.

```bash
git clone https://github.com/lpuq/fsh.git && cd fsh && ./install.sh
```

Keep the clone around: `fsh update` pulls it and re-runs the installer.

The installer checks for zsh (installing it with your package manager if
needed), fetches the plugins, offers eza / zoxide / fzf, offers a Nerd Font if
you have none, imports your fish history and abbreviations, and can make zsh
your login shell. It asks before each optional step; `./install.sh --yes`
accepts all defaults. Run it again any time — it's idempotent and never
overwrites your settings.

## Why zsh and not bash?

Bash's line editor can't do inline suggestions or live highlighting; the only
way to get them is ble.sh, a line editor written in bash that takes far
longer than fish to start. zsh has a real programmable line editor (zle), so
everything here runs natively, and its syntax is POSIX-compatible for
interactive use. The one difference that commonly matters: zsh doesn't split
unquoted `$vars` on spaces (`setopt SH_WORD_SPLIT` in config.zsh if you want
that; scripts with a `#!/bin/sh` shebang run under sh as usual).

## What you get

| fish | fsh |
|---|---|
| Grey autosuggestions from history, then completions | same; **→**/**End**/**Ctrl+E**/**Ctrl+F** accept, **Alt+→**/**Alt+F** accept a word |
| Syntax highlighting | fish 4's default theme: unknown commands red, args cyan, quotes yellow, valid paths underlined |
| `abbr` | same interface: `--position`, `--regex`, `--command`, `--set-cursor`, `--function`; `-U` saves to disk |
| **↑**/**↓** search history for what you typed | substring search with fish's match highlight |
| **Alt+↑**/**Alt+↓**/**Alt+.** token search | same |
| Prompt `user@host ~/P/fsh (main +*%) [1]>` | same, incl. `[0\|1]` pipestatus and `[SIGINT]`; git status is computed in the background |
| `prevd`, `nextd`, `dirh`, `cdh`, **Alt+←**/**Alt+→** on an empty line | same |
| Multi-line editing: Enter on an unfinished `if` adds a line | same — the whole command stays editable |
| Completion pager with descriptions; smart-case, substring, fuzzy | same; **Shift+Tab** filters as you type |
| Options completed from man pages | same, for commands without a zsh completion (cached) |
| Typing a directory name cds into it | same |
| `funced`, `funcsave`, `fish_add_path`, `history merge`, `--private` | `funced`, `funcsave`, `fish_add_path`/`add_path`, `history merge`, `private` |
| `$CMD_DURATION`, terminal title, OSC 7 / OSC 133 | same; slow commands show their time on the right |
| `fish: Unknown command: foo` | same, plus your distro's "install package X" hint where one exists |
| `open`, coloured `ls`/`grep`, `ll`, `la` | same |

Optional (the installer asks):

- **eza** — `ls` is `eza --icons --group-directories-first`; `ll`, `la`, `lt` (tree).
- **zoxide** — `cd` *is* zoxide: `cd proj` jumps to the directory you use most
  that matches "proj"; real paths behave exactly as before; `cdi` picks
  interactively; `z`/`zi` also work.
- **fzf** — **Ctrl+R** becomes fuzzy history search (fish's history pager).

### Keys

All of fish's default bindings:

| | |
|---|---|
| **Alt+S** | add/remove `sudo` (previous command if the line is empty) |
| **Alt+E**, **Alt+V** | edit the line in `$VISUAL`/`$EDITOR` |
| **Alt+H**, **F1** | man page for the command (`git-commit` for `git commit`) |
| **Alt+W** | what is this command? |
| **Alt+L** | list the directory under the cursor |
| **Alt+O** | page the file under the cursor |
| **Alt+P** | append `\|& less` |
| **Alt+#** | comment the line out (it goes into history) / back |
| **Alt+D** | `dirh` on an empty line, else delete word |
| **Ctrl+W** | delete a path component · **Alt+⌫** a whole token · **Ctrl+⌫** a word |
| **Ctrl+Z** / **Alt+/** | undo / redo — Ctrl+Z on an empty line resumes a stopped job |
| **Ctrl+X** / **Ctrl+V** | copy the line / paste (Wayland, X11, macOS, WSL, or OSC 52) |
| **Ctrl+Space** | a space that doesn't expand an abbreviation |
| **Alt+Enter** | newline without running |

Widgets have readable names for rebinding, e.g.
`bindkey '^O' fsh-prepend-sudo`. `fsh_vi_mode` in config.zsh switches to vi
keys, with fish's `[I]`/`[N]` indicator and cursor shapes.

## Configuration

Everything personal lives in `~/.config/fsh/config.zsh` (`fsh config` opens
it) — loaded after fsh's defaults, so whatever you set there wins. The
template it starts from documents every knob: tools, abbreviations, prompt
colours and segments, vi mode, highlight colours, bring-your-own prompt
(starship etc.).

```zsh
abbr -a gco git checkout
add_path ~/go/bin
fsh_git_status=0              # just (branch), like stock fish
ZSH_HIGHLIGHT_STYLES[command]=fg=blue
```

`abbr -U …` and `fish_add_path …` at the prompt are remembered for future
shells; `funcsave name` keeps a function.

### The `fsh` command

```
fsh config | reload | update | times [-v] | bench | doctor | import-fish | recompile | clear-cache
```

`fsh update` updates fsh and its pinned plugins — only when you run it.
`fsh times -v` shows exactly where startup time went.

## How it's fast

- **Two stages.** Only cheap, fork-free setup runs before the first prompt
  (~3 ms of fsh code). compinit, highlighting, suggestions, history search and
  reading your history file happen in a `zle -F` handler that fires the moment
  the prompt is on screen. They're done ~20 ms later (~70 ms with a
  100,000-entry history) — keys pressed meanwhile are queued, not lost.
- **No forks at startup.** The git branch is read straight from `.git`; tool
  init scripts (zoxide, dircolors, fzf) are generated once and cached until the
  binary changes; fzf's bindings load on first Ctrl+R.
- **Bytecode.** fsh and its plugins are compiled with `zcompile`; the
  completion index is rebuilt only when a completion directory changes.
- **Background work.** Dirty/staged/untracked marks come from a background
  `git status`; suggestions are computed asynchronously; zoxide records
  directory visits in the background instead of forking twice on every `cd`.

Measured on this machine (time from launch to prompt in a real pty, median of
30; `tools/bench.py`):

| | first prompt |
|---|---|
| fish 4.6 | 18.4 ms |
| fsh (100k-entry history) | 4.9 ms |
| bash 5.3 with bash-completion | 38.7 ms |

## Uninstalling

```bash
~/.local/share/fsh/install.sh --uninstall
```

Restores the `~/.zshrc` you had before (if any), removes fsh, and keeps your
settings and history. If you made zsh your login shell: `chsh -s $(command -v bash)`.

## Differences from fish worth knowing

- The language is zsh/POSIX, not fish: `set -x FOO bar` is `export FOO=bar`,
  `(cmd)` is `$(cmd)`, `end` is `fi`/`done`. Imported fish *aliases* and
  *history* keep their fish syntax — check the aliases appended to config.zsh.
- An unmatched glob is passed through literally (POSIX behaviour), so
  `curl example.com/?q=1` works without quoting.
- Abbreviations also expand after `sudo`/`doas` (fish doesn't).
- Legacy terminals send the same byte for Ctrl+H and Ctrl+Backspace; fsh treats
  it as Ctrl+Backspace (delete word) unless your Backspace key sends it.

## Layout

```
install.sh        installer / updater / uninstaller (POSIX sh)
fsh.zsh           entry point sourced by ~/.zshrc
lib/              options, abbr, dirhist, prompt, keys, completion, plugins, tools
functions/        commands loaded on first use (fsh, funced, cdh, …)
templates/        config.zsh and .zshrc written on first install
tools/test.sh     end-to-end tests: real shells driven through tmux
tools/bench.py    time-to-prompt benchmark in a pty
```

Plugins (pinned, fetched by the installer): zsh-syntax-highlighting,
zsh-autosuggestions, zsh-history-substring-search, zsh-completions.

## License

MIT — see [LICENSE](LICENSE). The plugins the installer downloads are not part
of this repository and keep their own permissive licenses (BSD, MIT and the
zsh license).
