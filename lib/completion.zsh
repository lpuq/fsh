# Completion that behaves like fish's pager: candidates with descriptions in
# a menu you can move through, matching that falls back from exact to
# smart-case to substring to fuzzy, and — for commands without a zsh
# completion — options read straight from the man page, as fish does.
#
# The zstyles are set here (so config.zsh can override them); compinit
# itself runs just after the first prompt appears (__fsh_compinit).

zstyle ':completion:*' completer _complete _ignored
zstyle ':completion:*' matcher-list '' \
  'm:{[:lower:]}={[:upper:]}' \
  'm:{[:lower:][:upper:]}={[:upper:][:lower:]} l:|=* r:|=*' \
  'm:{[:lower:][:upper:]}={[:upper:][:lower:]} r:|?=**'
zstyle ':completion:*' menu select
zstyle ':completion:*' verbose yes
zstyle ':completion:*' squeeze-slashes true
zstyle ':completion:*' list-dirs-first true
zstyle ':completion:*' rehash true            # notice newly installed commands
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path $FSH_CACHE/compcache
zstyle ':completion:*:messages' format '%F{yellow}%d%f'
zstyle ':completion:*:corrections' format '%F{yellow}%d (errors: %e)%f'
zstyle ':completion:*' select-prompt '%B%F{15}%K{cyan} %l %k%f%b'
zstyle ':completion:*' list-prompt '%B%F{15}%K{cyan} %l — Tab for more %k%f%b'
# fish's pager colours: descriptions in yellow italics, files as in ls.
zstyle ':completion:*:default' list-colors ${(s.:.)LS_COLORS} '=(#b)*( -- *)=0=3;33'
zstyle ':completion:*:descriptions' format ''
zstyle ':completion:*:cd:*' ignore-parents parent pwd
zstyle ':completion:*:functions' ignored-patterns '_*'
zstyle ':completion:*:*:-command-:*:*' ignored-patterns '_*'
zstyle ':completion:*:processes' command "ps -u $USER -o pid,user,comm -w"
zstyle ':completion:*:*:kill:*' menu yes select
zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#)*=0=01;31'
zstyle ':completion:*:manuals' separate-sections true

# Tools often call `compdef` while they initialise, before compinit has run;
# remember those calls and replay them once it has.
typeset -ga __fsh_compdef_queue
compdef() { __fsh_compdef_queue+=("${(j: :)${(@q)@}}") }

__fsh_compinit() {
  autoload -Uz compinit
  local dump=$FSH_CACHE/zcompdump-$ZSH_VERSION d
  local -i fresh=0
  # The compiled dump doubles as the timestamp: compinit leaves an unchanged
  # dump untouched, but we rewrite the .zwc after every rebuild.
  if [[ -s $dump && -s $dump.zwc ]]; then
    fresh=1
    # A new completion file anywhere in $fpath bumps its directory's mtime.
    for d in $fpath; do [[ $d -nt $dump.zwc ]] && { fresh=0; break }; done
  fi
  if (( fresh )); then
    compinit -C -d $dump
  else
    compinit -i -d $dump
    zcompile -R -- $dump 2>/dev/null
  fi
  local def
  for def in $__fsh_compdef_queue; do eval "compdef $def"; done
  unset __fsh_compdef_queue
  compdef __fsh_complete_default -default-
}

# Arguments of commands that have no completion of their own: files, plus
# options from the man page when the word starts with a dash.
__fsh_complete_default() {
  if [[ $PREFIX == -* ]] && (( CURRENT > 1 )) && _fsh_man_options; then
    return 0
  fi
  _default "$@"
}
