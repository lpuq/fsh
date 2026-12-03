# fsh — fish's interactive comforts on top of zsh, a POSIX-compatible shell.
#
# This file is sourced from ~/.zshrc. Don't edit it: your settings belong in
# ~/.config/fsh/config.zsh (`fsh config` opens it), which updates never touch.
#
# Startup is split in two so the first prompt appears as fast as fish's:
#   1. now:   options, prompt, key bindings, abbreviations, your config,
#             cached tool inits — all fork-free, ~3 ms.
#   2. later: compinit, syntax highlighting, autosuggestions and history
#             search load the moment the prompt is on screen (zle -F), long
#             before a human can press a key.

[[ -o interactive ]] || return 0
(( ${+__fsh_loaded} )) && return 0
typeset -g __fsh_loaded=1

zmodload zsh/datetime
typeset -gF __fsh_t0=$EPOCHREALTIME __fsh_t_prompt __fsh_t_ready

typeset -g FSH_HOME=${${(%):-%x}:A:h}
typeset -g FSH_VERSION=1.0.1
typeset -g FSH_REPO=https://github.com/lpuq/fsh
typeset -g FSH_CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}/fsh
typeset -g FSH_CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/fsh
typeset -g FSH_STATE=${XDG_STATE_HOME:-$HOME/.local/state}/fsh
[[ -d $FSH_CACHE && -d $FSH_STATE ]] || command mkdir -p -- $FSH_CACHE $FSH_STATE

# Rarely-used commands live in functions/ and are only parsed on first use.
# Your own (`funcsave`) go in ~/.config/fsh/functions and take precedence.
fpath=($FSH_CONFIG/functions $FSH_HOME/functions $fpath)
autoload -Uz $FSH_HOME/functions/*(N.:t) $FSH_CONFIG/functions/*(N.:t)
# Extra completions for tools zsh doesn't cover; zsh's own take precedence.
[[ -d $FSH_HOME/plugins/zsh-completions/src ]] && fpath+=($FSH_HOME/plugins/zsh-completions/src)

# A dumb terminal (Emacs shell, IDE consoles, CI) gets a plain prompt and no
# escape sequences or line-editor extras.
typeset -gi __fsh_fancy=1
[[ $TERM == (dumb|emacs|) ]] && __fsh_fancy=0

# Run `cmd...` once and cache its output as a sourceable file, refreshed
# whenever `binary` is newer than the cache. Tool init scripts cost a
# fork+exec (2-10 ms) each; reading the cached copy costs ~0.1 ms.
__fsh_cached_source() {  # name binary cmd...
  local f=$FSH_CACHE/$1.zsh bin=$2
  shift 2
  if [[ ! -s $f || $bin -nt $f ]]; then
    "$@" >| $f 2>/dev/null || { : >| $f; return 1 }  # empty → retried next time
    zcompile -R -- $f 2>/dev/null
  fi
  source $f
}

# How long each part took (`fsh times -v`). Files are sourced at top level,
# never inside a function, so their `typeset`s stay global.
typeset -ga __fsh_timings
typeset -gF __fsh_lap
__fsh_timed() {  # label command...
  local -F t=$EPOCHREALTIME
  "${@:2}"
  __fsh_timings+=("$1" $(( (EPOCHREALTIME - t) * 1000 )))
}

for __fsh_f in $FSH_HOME/lib/{options,abbr,dirhist,prompt,keys,completion,plugins,tools}.zsh \
    $FSH_CONFIG/config.zsh(N) $FSH_CONFIG/abbreviations.zsh(N); do
  __fsh_lap=$EPOCHREALTIME
  [[ $__fsh_f == */abbreviations.zsh ]] && __fsh_abbr_loading=1
  source $__fsh_f
  __fsh_abbr_loading=0
  __fsh_timings+=("${(D)__fsh_f}" $(( (EPOCHREALTIME - __fsh_lap) * 1000 )))
done
unset __fsh_f

# zsh would read the whole history file before drawing the first prompt
# (~40 ms for 100k entries; fish reads its history lazily). Hold HISTFILE
# back and read it in stage 2 instead.
# Only when this shell will actually reach the prompt (not `zsh -i -c ...`).
if [[ -o zle && -z $ZSH_EXECUTION_STRING$ZSH_SCRIPT && -n $HISTFILE ]] && (( __fsh_fancy )); then
  typeset -g __fsh_histfile=$HISTFILE
  unset HISTFILE
fi

# Stage 2. /dev/null is always readable, so zle runs this handler as soon as
# it starts waiting for input — i.e. right after the first prompt is drawn.
__fsh_deferred_load() {
  local fd=$1
  zle -F $fd
  exec {fd}<&-
  if [[ -n $__fsh_histfile ]]; then
    HISTFILE=$__fsh_histfile
    __fsh_timed '(deferred) history' fc -R
    unset __fsh_histfile
  fi
  __fsh_timed '(deferred) compinit' __fsh_compinit
  __fsh_timed '(deferred) plugins' __fsh_load_plugins
  (( $+functions[fsh_post_init] )) && __fsh_timed '(deferred) fsh_post_init' fsh_post_init
  __fsh_t_ready=$EPOCHREALTIME
  zle -R
  __fsh_recompile_stale
}

if [[ -o zle && -z $ZSH_EXECUTION_STRING$ZSH_SCRIPT ]] && (( __fsh_fancy )); then
  zle -N __fsh_deferred_load
  typeset -gi __fsh_defer_fd
  exec {__fsh_defer_fd}</dev/null
  zle -F -w $__fsh_defer_fd __fsh_deferred_load
fi

# Keep fsh's .zwc files fresh, so the next shell starts from bytecode even
# after an edit. Runs after the prompt; usually a few stats. (Your config
# isn't compiled: zsh compares mtimes to the second, so an edit made in the
# same second as a compile would be ignored — and it's tiny anyway.)
__fsh_recompile_stale() {
  local f digest=$FSH_HOME/functions.zwc
  for f in $FSH_HOME/fsh.zsh $FSH_HOME/lib/*.zsh; do
    [[ -w ${f:h} && ( ! -e $f.zwc || $f -nt $f.zwc ) ]] && zcompile -R -- $f 2>/dev/null
  done
  [[ -w $FSH_HOME ]] || return 0
  for f in $FSH_HOME/functions/*(N.); do
    if [[ ! -e $digest || $f -nt $digest ]]; then
      zcompile -Uz -- $digest $FSH_HOME/functions/*(N.) 2>/dev/null
      break
    fi
  done
}
