# fish's small conveniences — colourful ls/grep, ll, la, open, fish_add_path —
# and optional tools switched on with `fsh_use` in config.zsh:
#
#   fsh_use eza      ls → eza --icons (with ll, la, lt)
#   fsh_use zoxide   cd → zoxide: `cd proj` jumps to your most-used match,
#                    plain paths work as always; cdi picks interactively
#   fsh_use fzf      Ctrl+R → fuzzy history search
#
# A tool that isn't installed is silently skipped.

typeset -gU path fpath  # no duplicate PATH entries, like fish

# Directories added with `fish_add_path` / `add_path` (saved across shells).
if [[ -r $FSH_CONFIG/paths ]]; then
  () {
    local line
    local -a pre app
    for line in "${(@f)$(<$FSH_CONFIG/paths)}"; do
      case $line in
        ('a '*) app+=("${line#a }") ;;
        ('p '*) pre+=("${line#p }") ;;
      esac
    done
    path=($pre $path $app)
  }
fi
alias fish_add_path=add_path

# ls: colour, plus type indicators (/ * @) when printing to a terminal.
if [[ $OSTYPE == (darwin|*bsd|dragonfly)* ]]; then
  typeset -g __fsh_ls_color=-G
else
  typeset -g __fsh_ls_color=--color=auto
fi
ls() {
  if [[ -t 1 ]]; then command ls $__fsh_ls_color -F "$@"
  else command ls $__fsh_ls_color "$@"; fi
}
alias ll='ls -lh' la='ls -lAh'
alias grep='grep --color=auto'

fsh_use() {
  local t
  for t; do
    case $t in
      (eza)    (( $+commands[eza] )) && __fsh_cached_source eza $commands[eza] __fsh_gen_eza ;;
      (zoxide) (( $+commands[zoxide] )) && __fsh_cached_source zoxide $commands[zoxide] __fsh_gen_zoxide ;;
      (fzf)    (( $+commands[fzf] )) && __fsh_use_fzf ;;
      (*)      print -u2 "fsh_use: unknown tool '$t' (known: eza zoxide fzf)" ;;
    esac
  done
  return 0
}

__fsh_gen_eza() {
  local icons=--icons
  eza --icons=auto -d / &>/dev/null && icons=--icons=auto
  print -r -- "unfunction ls 2>/dev/null"
  print -r -- "alias ls='eza $icons --group-directories-first'"
  print -r -- "alias ll='ls -l --git' la='ls -la --git' lt='ls --tree --level=2'"
}

__fsh_gen_zoxide() {
  local s
  s=$(zoxide init zsh --cmd cd) || return
  # zoxide's hook forks twice on every cd; record the visit in the background.
  s=${s//'\command zoxide add -- "$(__zoxide_pwd)"'/'{ \command zoxide add -- "$PWD" } &!'}
  print -r -- $s
  print -r -- 'alias z=cd zi=cdi'
}

# fzf's key bindings are loaded the first time Ctrl+R is pressed. Its
# Ctrl+T / Alt+C bindings stay off (those are fish's transpose / capitalize);
# set FZF_CTRL_T_COMMAND / FZF_ALT_C_COMMAND before fsh_use to enable them.
__fsh_use_fzf() {
  zle -N fzf-history-widget __fsh_fzf_lazy
  __fsh_bind fzf-history-widget '^R'
}
__fsh_fzf_lazy() {
  : ${FZF_CTRL_T_COMMAND=} ${FZF_ALT_C_COMMAND=}
  __fsh_cached_source fzf-keys $commands[fzf] __fsh_gen_fzf || return
  (( $+functions[_zsh_autosuggest_bind_widgets] )) && _zsh_autosuggest_bind_widgets
  zle fzf-history-widget
}
__fsh_gen_fzf() {
  local s f
  if s=$(fzf --zsh 2>/dev/null); then
    print -r -- ${s%%'### completion.zsh ###'*}
    return
  fi
  # fzf older than 0.48 ships the script as a file instead
  for f in /usr/share/fzf/shell/key-bindings.zsh /usr/share/fzf/key-bindings.zsh \
      /usr/share/doc/fzf/examples/key-bindings.zsh ~/.fzf/shell/key-bindings.zsh \
      /opt/homebrew/opt/fzf/shell/key-bindings.zsh /usr/local/opt/fzf/shell/key-bindings.zsh; do
    [[ -r $f ]] && { print -r -- "$(<$f)"; return }
  done
  return 1
}
