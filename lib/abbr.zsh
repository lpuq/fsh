# Abbreviations, with the same interface as fish's `abbr`: a word that is
# replaced by its expansion when you press space or enter, so the history
# (and anyone reading over your shoulder) sees the real command.
#
#   abbr -a gco git checkout                      # expands as a command
#   abbr -a --position anywhere -- -C --color     # expands anywhere
#   abbr -a L --position anywhere --set-cursor '% | less'
#   abbr -a --command git co checkout             # only as `git co`
#   abbr -a !! --position anywhere --function __fsh_last_command
#   abbr -a mdview --regex '.+\.md' --function view_md
#   abbr -a -U gp git push                        # -U: also save it to disk
#
# Ctrl+Space inserts a space without expanding.

typeset -gA __fsh_abbr_exp __fsh_abbr_pos __fsh_abbr_cur __fsh_abbr_fn \
  __fsh_abbr_rx __fsh_abbr_cmd __fsh_abbr_seq __fsh_abbr_saved
typeset -gi __fsh_abbr_n __fsh_abbr_placed __fsh_abbr_loading
typeset -g __fsh_abbr_file=$FSH_CONFIG/abbreviations.zsh

abbr() {
  emulate -L zsh
  local mode=add pos=command cursor= fn= rx= save=0 name
  local -a cmds args
  [[ $# -eq 0 ]] && mode=show
  # Options may come before or after NAME, as in fish. After NAME, only the
  # long options are recognised, so `abbr gl git log -p --stat` keeps its flags.
  while (( $# )); do
    if (( $#args )) && [[ $1 != --(position|set-cursor|regex|command|function)(=*|) ]]; then
      args+=("$1"); shift; continue
    fi
    case $1 in
      (-a|--add)     mode=add ;;
      (-e|--erase)   mode=erase ;;
      (-l|--list)    mode=list ;;
      (-s|--show)    mode=show ;;
      (-q|--query)   mode=query ;;
      (--rename)     mode=rename ;;
      (-h|--help)    mode=help ;;
      (-U|--universal) save=1 ;;
      (-g|--global)  ;;
      (-p|--position) pos=$2; shift ;;
      (--position=*) pos=${1#*=} ;;
      (-r|--regex)   rx=$2; shift ;;
      (--regex=*)    rx=${1#*=} ;;
      (-c|--command) cmds+=($2); shift ;;
      (--command=*)  cmds+=(${1#*=}) ;;
      (-f|--function) fn=$2; shift ;;
      (--function=*) fn=${1#*=} ;;
      (--set-cursor) cursor=% ;;
      (--set-cursor=*) cursor=${1#*=} ;;
      (--) shift; args+=("$@"); break ;;
      (-?*) print -u2 "abbr: unknown option: $1"; return 2 ;;
      (*) args+=("$1") ;;
    esac
    shift
  done
  set -- "${args[@]}"

  case $mode in
    (help)
      print -r -- "usage: abbr [-a] [-U] [--position command|anywhere] [--regex PATTERN]" \
        "[--command CMD] [--set-cursor[=MARKER]] (-f FUNCTION | EXPANSION...) NAME"
      print -r -- "       abbr --erase NAME... | --rename OLD NEW | --query NAME... | --list | --show"
      ;;
    (list) print -rl -- ${(on)${(k)__fsh_abbr_exp}} ;;
    (show)
      for name in ${(@ko)__fsh_abbr_seq}; do __fsh_abbr_show $name; done
      ;;
    (query)
      (( $# )) || return 1
      for name; do (( $+__fsh_abbr_exp[$name] )) || return 1; done
      ;;
    (erase)
      local -i rc=0 dirty=0
      for name; do
        if (( ! $+__fsh_abbr_exp[$name] )); then
          print -u2 "abbr --erase: no such abbreviation: $name"; rc=1; continue
        fi
        (( $+__fsh_abbr_saved[$name] )) && dirty=1
        unset "__fsh_abbr_exp[$name]" "__fsh_abbr_pos[$name]" "__fsh_abbr_cur[$name]" \
          "__fsh_abbr_fn[$name]" "__fsh_abbr_rx[$name]" "__fsh_abbr_cmd[$name]" \
          "__fsh_abbr_seq[$name]" "__fsh_abbr_saved[$name]"
      done
      (( dirty )) && __fsh_abbr_write
      return rc
      ;;
    (rename)
      (( $# == 2 )) || { print -u2 "abbr --rename: expected OLD NEW"; return 2 }
      (( $+__fsh_abbr_exp[$1] )) || { print -u2 "abbr --rename: no such abbreviation: $1"; return 1 }
      (( $+__fsh_abbr_exp[$2] )) && { print -u2 "abbr --rename: abbreviation $2 already exists"; return 1 }
      local arr
      for arr in exp pos cur fn rx cmd seq saved; do
        eval "if (( \${+__fsh_abbr_$arr[\$1]} )); then
          __fsh_abbr_$arr[\$2]=\${__fsh_abbr_$arr[\$1]}; unset \"__fsh_abbr_$arr[\$1]\"
        fi"
      done
      (( $+__fsh_abbr_saved[$2] )) && __fsh_abbr_write
      ;;
    (add)
      name=$1; shift
      [[ -n $name ]] || { print -u2 "abbr: missing abbreviation name"; return 2 }
      [[ $pos == (command|anywhere) ]] || { print -u2 "abbr: --position must be 'command' or 'anywhere'"; return 2 }
      if [[ -n $fn ]]; then
        (( $# )) && { print -u2 "abbr: --function takes no expansion"; return 2 }
      else
        (( $# )) || { print -u2 "abbr: missing expansion for '$name'"; return 2 }
      fi
      (( $#cmds )) && pos=anywhere
      __fsh_abbr_exp[$name]=${fn:-"$*"}
      __fsh_abbr_pos[$name]=$pos
      __fsh_abbr_seq[$name]=$(( ++__fsh_abbr_n ))
      if [[ -n $cursor ]]; then __fsh_abbr_cur[$name]=$cursor; else unset "__fsh_abbr_cur[$name]"; fi
      if [[ -n $fn ]]; then __fsh_abbr_fn[$name]=$fn; else unset "__fsh_abbr_fn[$name]"; fi
      if [[ -n $rx ]]; then __fsh_abbr_rx[$name]=$rx; else unset "__fsh_abbr_rx[$name]"; fi
      if (( $#cmds )); then __fsh_abbr_cmd[$name]=${(pj:\0:)cmds}; else unset "__fsh_abbr_cmd[$name]"; fi
      if (( save )); then
        __fsh_abbr_saved[$name]=1
        (( __fsh_abbr_loading )) || __fsh_abbr_write
      fi
      ;;
  esac
}

# Print one abbreviation as the `abbr` command that recreates it.
__fsh_abbr_show() {
  local name=$1 c
  local -a out=(abbr -a)
  (( $+__fsh_abbr_saved[$name] )) && out+=(-U)
  if [[ -n $__fsh_abbr_cmd[$name] ]]; then
    for c in ${(0)__fsh_abbr_cmd[$name]}; do out+=(--command ${(q-)c}); done
  elif [[ $__fsh_abbr_pos[$name] == anywhere ]]; then
    out+=(--position anywhere)
  fi
  [[ -n $__fsh_abbr_rx[$name] ]] && out+=(--regex ${(q-)__fsh_abbr_rx[$name]})
  [[ -n $__fsh_abbr_cur[$name] ]] && out+=(--set-cursor=${(q-)__fsh_abbr_cur[$name]})
  if [[ -n $__fsh_abbr_fn[$name] ]]; then
    out+=(--function ${(q-)__fsh_abbr_fn[$name]} -- ${(q-)name})
  else
    out+=(-- ${(q-)name} ${(q-)__fsh_abbr_exp[$name]})
  fi
  print -r -- "${out[*]}"
}

# Rewrite the file holding `abbr -U` abbreviations (fish's universal abbrs).
__fsh_abbr_write() {
  local name
  {
    print -r -- "# Abbreviations saved with \`abbr -U\`. Managed by fsh — edits are overwritten;"
    print -r -- "# put hand-written abbreviations in config.zsh instead."
    for name in ${(@ko)__fsh_abbr_saved}; do __fsh_abbr_show $name; done
  } >| $__fsh_abbr_file
}

# Is the word after $1 in command position? Sets REPLY to '' if so, or to
# the command whose argument it would be.
__fsh_abbr_cmdof() {
  local -a t=(${(z)1})
  local -i i=$#t j
  local w
  while (( i > 0 )); do
    case $t[i] in
      (';'|';;'|'|'|'||'|'&&'|'&'|'|&'|'&!'|'&|'|'('|'{'|'}'|'!'|'`'|'$('|\
       if|then|else|elif|do|while|until|time|coproc) break ;;
    esac
    (( i-- ))
  done
  for (( j = i + 1; j <= $#t; j++ )); do
    w=$t[j]
    [[ $w == [[:alpha:]_]*=* || $w == (command|builtin|exec|noglob|nocorrect|env|sudo|doas|run0) ]] && continue
    REPLY=$w
    return
  done
  REPLY=
}

# Which abbreviation (if any) applies to word $1 typed after text $2?
__fsh_abbr_match() {
  local tok=$1 n best=
  local -i seq=-1
  if (( $+__fsh_abbr_exp[$tok] )) && [[ -z $__fsh_abbr_rx[$tok] ]]; then
    best=$tok seq=$__fsh_abbr_seq[$tok]
  fi
  if (( $#__fsh_abbr_rx )); then
    (( $+modules[zsh/pcre] )) || zmodload zsh/pcre 2>/dev/null && setopt localoptions re_match_pcre
    for n in ${(k)__fsh_abbr_rx}; do
      (( __fsh_abbr_seq[$n] > seq )) || continue
      [[ $tok =~ "^(${__fsh_abbr_rx[$n]})\$" ]] && best=$n seq=$__fsh_abbr_seq[$n]
    done
  fi
  [[ -n $best ]] || return 1
  local REPLY
  __fsh_abbr_cmdof "$2"
  if [[ -n $__fsh_abbr_cmd[$best] ]]; then
    [[ -n $REPLY ]] && (( ${${(0)__fsh_abbr_cmd[$best]}[(Ie)${REPLY:t}]} )) || return 1
  elif [[ $__fsh_abbr_pos[$best] != anywhere && -n $REPLY ]]; then
    return 1
  fi
  typeset -g __fsh_abbr_hit=$best
}

# Expand the word before the cursor if it is an abbreviation.
__fsh_abbr_expand() {
  emulate -L zsh
  __fsh_abbr_placed=0
  (( $#__fsh_abbr_exp )) || return 1
  local tok=${LBUFFER##*[[:space:]\;\|\&\<\>\(\)\`]}
  [[ -n $tok ]] || return 1
  local pre=${LBUFFER%"$tok"}
  __fsh_abbr_match "$tok" "$pre" || return 1
  local name=$__fsh_abbr_hit exp
  if [[ -n $__fsh_abbr_fn[$name] ]]; then
    exp=$("$__fsh_abbr_fn[$name]" "$tok") || return 1
  else
    exp=$__fsh_abbr_exp[$name]
  fi
  local marker=$__fsh_abbr_cur[$name]
  if [[ -n $marker && $exp == *"$marker"* ]]; then
    LBUFFER=$pre${exp%%"$marker"*}
    RBUFFER=${exp#*"$marker"}$RBUFFER
    __fsh_abbr_placed=1
  else
    LBUFFER=$pre$exp
  fi
}

# Space and the other command terminators expand, then insert themselves —
# unless the expansion placed the cursor (--set-cursor), as in fish.
__fsh_abbr_self_insert() {
  if __fsh_abbr_expand && (( __fsh_abbr_placed )); then
    (( $+widgets[autosuggest-clear] )) && zle autosuggest-clear
    return
  fi
  zle self-insert
}
__fsh_space_noexpand() { [[ -n $BUFFER ]] && LBUFFER+=' ' }
zle -N fsh-expand-abbr-or-self-insert __fsh_abbr_self_insert
zle -N fsh-insert-space __fsh_space_noexpand

# The `!!` example from fish's manual works out of the box with this helper.
__fsh_last_command() { print -r -- ${history[$((HISTCMD-1))]} }

# Highlight abbreviations like commands (as fish does) instead of as unknown
# words: zsh-syntax-highlighting caches each command word's type and clears
# that cache before every prompt, so we refill it with our names.
__fsh_abbr_highlight_seed() {
  (( ${+_zsh_highlight_main__command_type_cache} )) || return 0
  local n
  for n in ${(k)__fsh_abbr_exp}; do
    [[ -z $__fsh_abbr_rx[$n] && -z $__fsh_abbr_cmd[$n] ]] || continue
    (( $+commands[$n] || $+functions[$n] || $+aliases[$n] || $+builtins[$n] )) && continue
    _zsh_highlight_main__command_type_cache[$n]=command
  done
}
