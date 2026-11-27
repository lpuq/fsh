# ~/.config/fsh/config.zsh — your settings, loaded after fsh's defaults so
# anything here wins. It's ordinary zsh, so POSIX sh syntax works as-is.
# Apply changes with `fsh reload`. Updates never touch this file.

# ── Optional tools ────────────────────────────────────────────────────────
# eza: ls with icons · zoxide: cd learns your favourite directories ·
# fzf: fuzzy Ctrl+R. Tools that aren't installed are skipped.
fsh_use @TOOLS@

# ── Abbreviations ─────────────────────────────────────────────────────────
# Expand when you press space or enter, exactly like fish. `abbr -a -U …` at
# the prompt saves one for good; `abbr` lists them all.
# abbr -a g git
# abbr -a gco git checkout
# abbr -a gst git status
# abbr -a L --position anywhere --set-cursor '% | less'
# abbr -a !! --position anywhere --function __fsh_last_command

# ── Environment ───────────────────────────────────────────────────────────
# export EDITOR=nvim
# add_path ~/go/bin            # fish_add_path; remembered across shells

# ── Prompt ────────────────────────────────────────────────────────────────
# fsh_git_status=0             # just (branch), like stock fish
# fsh_cmd_duration=5           # show time taken by commands slower than 5s (0: off)
# fsh_prompt_pwd_dir_length=0  # don't shorten directory names
# fsh_color_cwd=blue           # also: user host host_remote status vcs duration
# fsh_prompt=0                 # bring your own prompt, e.g. starship:
# eval "$(starship init zsh)"

# ── Keys ──────────────────────────────────────────────────────────────────
# fsh_vi_mode                  # fish_vi_key_bindings
# bindkey '^O' some-widget

# ── Colours ───────────────────────────────────────────────────────────────
# fish 4's default theme is applied; change any part of it:
# ZSH_HIGHLIGHT_STYLES[command]=fg=blue   # fish 3 coloured commands blue
# ZSH_HIGHLIGHT_STYLES[unknown-token]=fg=red,bold
# ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE=fg=244

# ── Stricter POSIX behaviour ──────────────────────────────────────────────
# setopt SH_WORD_SPLIT         # split unquoted $vars on spaces, as sh/bash do

# ── Runs once highlighting/suggestions/completion have loaded ─────────────
# fsh_post_init() {
#   compdef _gnu_generic mytool
# }
