# fish's default (emacs-style) key bindings and the widgets behind them.
#
#   →, End, Ctrl+E, Ctrl+F   accept the autosuggestion
#   Alt+→, Alt+F, Ctrl+→     accept one word of it   (Alt+→ on an empty line: nextd)
#   Alt+←, Alt+B             back a word             (Alt+← on an empty line: prevd)
#   ↑ / ↓                    search history for what you've typed
#   Alt+↑ / Alt+↓, Alt+.     search history for the token under the cursor
#   Tab / Shift+Tab          complete / complete and filter as you type
#   Ctrl+R                   history search (fuzzy with fzf)
#   Alt+S  sudo-toggle       Alt+E  edit in $EDITOR   Alt+H/F1  man page
#   Alt+L  list directory    Alt+W  what is this?     Alt+O     view file
#   Alt+P  append `| less`   Alt+#  comment out       Alt+D     dirh (empty line)
#   Ctrl+W kill path part    Alt+⌫  kill token        Ctrl+⌫    kill word
#   Ctrl+Z undo (fg if the line is empty and a job is stopped)   Alt+/  redo
#   Ctrl+X / Ctrl+V          copy the line / paste, via the system clipboard
#   Alt+Enter                newline without running
#
# Rebind anything with `bindkey` in config.zsh; `fsh_vi_mode` there switches
# to vi keys (fish_vi_key_bindings).

bindkey -e
zmodload zsh/terminfo 2>/dev/null

typeset -ga __fsh_binds  # (sequence widget)... replayed by fsh_vi_mode
typeset -gi __fsh_vi=0
typeset -g __fsh_mode_str
__fsh_bind() {  # widget sequence...
  local w=$1 k
  shift
  for k; do
    [[ -n $k ]] || continue
    bindkey -M emacs -- $k $w
    (( __fsh_vi )) && bindkey -M viins -- $k $w
    __fsh_binds+=($k $w)
  done
}

# Everything but whitespace counts as part of a fish "token".
typeset -g __fsh_token_chars='~!@#$%^&*()-_=+[]{}\|;:'\''",.<>/?`'

# ── helpers ───────────────────────────────────────────────────────────────

# Show a command's output above the prompt, like fish's __fish_echo.
__fsh_echo() {
  zle -I
  print
  "$@"
}

# The token around the cursor (fish: commandline -t). REPLY ← token.
__fsh_token() { REPLY=${LBUFFER##*[[:space:]]}${RBUFFER%%[[:space:]]*} }

# The most recent history entry, skipping holes left by removed duplicates.
__fsh_last_command() {
  local -i n
  for (( n = HISTCMD - 1; n > 0 && n > HISTCMD - 50; n-- )); do
    (( $+history[$n] )) && { print -r -- $history[$n]; return }
  done
  return 1
}

__fsh_clip_copy() {  # stdin → system clipboard
  if [[ -n $WAYLAND_DISPLAY ]] && (( $+commands[wl-copy] )); then wl-copy 2>/dev/null
  elif [[ -n $DISPLAY ]] && (( $+commands[xclip] )); then xclip -selection clipboard 2>/dev/null
  elif [[ -n $DISPLAY ]] && (( $+commands[xsel] )); then xsel --clipboard --input 2>/dev/null
  elif (( $+commands[pbcopy] )); then pbcopy
  elif (( $+commands[clip.exe] )); then clip.exe
  elif (( $+commands[termux-clipboard-set] )); then termux-clipboard-set
  else  # OSC 52: most terminals (and tmux, and ssh sessions) understand it
    local data
    data=$(command base64 | command tr -d '\n') && print -rn -- $'\e]52;c;'"$data"$'\a' > /dev/tty
  fi
}

__fsh_clip_paste() {  # system clipboard → stdout
  if [[ -n $WAYLAND_DISPLAY ]] && (( $+commands[wl-paste] )); then wl-paste -n 2>/dev/null
  elif [[ -n $DISPLAY ]] && (( $+commands[xclip] )); then xclip -selection clipboard -o 2>/dev/null
  elif [[ -n $DISPLAY ]] && (( $+commands[xsel] )); then xsel --clipboard --output 2>/dev/null
  elif (( $+commands[pbpaste] )); then pbpaste
  elif (( $+commands[powershell.exe] )); then powershell.exe -NoProfile -Command Get-Clipboard 2>/dev/null | command tr -d '\r'
  elif (( $+commands[termux-clipboard-get] )); then termux-clipboard-get
  else return 1
  fi
}

# After prevd/nextd from a widget: redraw the prompt for the new directory.
__fsh_refresh_prompt() {
  if (( fsh_prompt )); then
    __fsh_git_head
    __fsh_prompt_render
    __fsh_git_status_start
  fi
  __fsh_title $__fsh_title_pwd
  __fsh_osc7
  zle reset-prompt
}

# ── widgets ───────────────────────────────────────────────────────────────

__fsh_accept() {
  if __fsh_abbr_expand && (( __fsh_abbr_placed )); then
    (( $+widgets[autosuggest-clear] )) && zle autosuggest-clear
    return
  fi
  zle accept-line
}

__fsh_newline() {
  __fsh_abbr_expand
  LBUFFER+=$'\n'
}

# An incomplete command (open quote, `if` without `fi`, trailing `|`, ...)
# stays in the editor as one multi-line buffer, as in fish, instead of
# zsh's line-at-a-time continuation prompt.
__fsh_line_init() {
  (( __fsh_vi )) && __fsh_vi_keymap
  [[ -n $PREBUFFER ]] || return 0
  emulate -L zsh -o extendedglob
  local p=${(%)PS1} line
  p=${p//$'\e'\[[0-9;?]#[[:alpha:]]}
  p=${p//$'\e]'[^$'\a'$'\e']#($'\a'|$'\e\\')}
  local -a plines=("${(@f)p}")
  local -i rows=$(( $#plines - 1 )) width first=1
  for line in "${(@f)PREBUFFER%$'\n'}"; do
    width=${(m)#line}
    (( first )) && width+=${(m)#plines[-1]} first=0
    rows+=$(( width ? (width - 1) / COLUMNS + 1 : 1 ))
  done
  # Clear from the prompt's first row down, then step up one more: zle
  # prints a newline when it hands the construct back, which lands the
  # redrawn prompt exactly where the old one was.
  print -rn -- $'\e['$rows$'A\r\e[J\e[A' > /dev/tty
  zle push-line-or-edit
}

__fsh_prevd_or_backward_word() {
  if [[ -z $BUFFER ]]; then
    prevd >/dev/null 2>&1 && __fsh_refresh_prompt
  else
    zle backward-word
  fi
}
__fsh_nextd_or_forward_word() {
  if [[ -z $BUFFER ]]; then
    nextd >/dev/null 2>&1 && __fsh_refresh_prompt
  else
    zle emacs-forward-word
  fi
}

__fsh_backward_kill_token() { local WORDCHARS=$__fsh_token_chars; zle backward-kill-word }
__fsh_kill_token()          { local WORDCHARS=$__fsh_token_chars; zle kill-word }
__fsh_backward_bigword()    { local WORDCHARS=$__fsh_token_chars; zle backward-word }
__fsh_forward_bigword()     { local WORDCHARS=$__fsh_token_chars; zle emacs-forward-word }
__fsh_backward_kill_path_component() {
  local WORDCHARS=${__fsh_token_chars//\/}
  zle backward-kill-word
}

__fsh_dirh_or_kill_word() {
  if [[ -z $BUFFER ]]; then __fsh_echo dirh; else zle kill-word; fi
}

__fsh_undo_or_fg() {
  if [[ -z $BUFFER ]] && (( $#jobstates )); then
    BUFFER=' fg'  # leading space: kept out of history
    zle accept-line
  else
    zle undo
  fi
}

# Toggle sudo (or doas/please/run0) in front of the command; on an empty
# line, bring back the previous command first.
__fsh_prepend_sudo() {
  local cmd
  for cmd in sudo doas please run0 ''; do (( $+commands[$cmd] )) && break; done
  [[ -n $cmd ]] || { zle beep; return }
  [[ -z $BUFFER ]] && { BUFFER=$(__fsh_last_command); CURSOR=$#BUFFER }
  local -i c=$CURSOR
  if [[ $BUFFER == "$cmd "* ]]; then
    BUFFER=${BUFFER#"$cmd "}
    CURSOR=$(( c > $#cmd + 1 ? c - $#cmd - 1 : 0 ))
  else
    BUFFER="$cmd $BUFFER"
    CURSOR=$(( c + $#cmd + 1 ))
  fi
}

# Append (or remove) `|& $PAGER`.
__fsh_paginate() {
  [[ -z $BUFFER ]] && BUFFER=$(__fsh_last_command)
  local pipe=" |& ${PAGER:-less}"
  if [[ $BUFFER == *"$pipe" ]]; then BUFFER=${BUFFER%"$pipe"}; else BUFFER+=$pipe; fi
  CURSOR=$#BUFFER
}

# Comment the line out (and run it, saving it in history for later) or
# uncomment it. On an empty line, recall the newest commented-out command.
__fsh_toggle_comment() {
  local buf=$BUFFER line
  local -i n
  if [[ -z $buf ]]; then
    for (( n = HISTCMD - 1; n > 0 && n > HISTCMD - 5000; n-- )); do
      [[ ${history[$n]-} == '#'* ]] && { buf=$history[$n]; break }
    done
    [[ -n $buf ]] || return
  fi
  local -a lines
  for line in "${(@f)buf}"; do
    if [[ $line == '#'* ]]; then lines+=("${line#\#}"); else lines+=("#$line"); fi
  done
  BUFFER=${(F)lines}
  CURSOR=$#BUFFER
  [[ $BUFFER == '#'* ]] && zle accept-line
}

# fish's __fish_man_page: man page for the command being typed, trying
# `git-commit` for `git commit`. zsh builtins open zshbuiltins at the entry.
__fsh_man_page() {
  local seg=${LBUFFER##*[\;\|\&]}${RBUFFER%%[[:space:]\;\|\&]*}
  local -a args=(${(z)seg})
  args=(${args:#-*})
  while (( $#args > 1 )) && [[ $args[1] == (and|builtin|caffeinate|command|doas|entr|env|exec|if|mosh|nice|nohup|not|or|please|prime-run|run0|setsid|sudo|time|watch|while|xargs|*=*) ]]; do
    shift args
  done
  (( $#args )) || { zle beep; return }
  local main=${(Q)args[1]:t} page= less_opts=$LESS
  if [[ -n $args[2] && $args[2] != */* ]] && man -w "$main-${(Q)args[2]}" &>/dev/null; then
    page=$main-${(Q)args[2]}
  elif [[ $(whence -w -- $main) == *': '(builtin|reserved) ]] && man -w zshbuiltins &>/dev/null; then
    page=zshbuiltins less_opts="$LESS +/^       $main( |\$)"
  elif man -w -- $main &>/dev/null; then
    page=$main
  else
    zle beep; return
  fi
  zle -I
  LESS=$less_opts man -- $page </dev/tty
  zle reset-prompt
}

__fsh_whatis_token() {
  local REPLY; __fsh_token
  local tok=${(Q)REPLY} desc
  [[ -n $tok ]] || return
  case $(whence -w -- $tok) in
    (*': alias')    desc="$tok is an alias for ${aliases[$tok]}" ;;
    (*': function') desc="$tok is a shell function${functions_source[$tok]:+ from ${(D)functions_source[$tok]}}" ;;
    (*': builtin')  desc="$tok - zsh builtin (Alt+H for its manual)" ;;
    (*': reserved') desc="$tok - zsh reserved word" ;;
    (*': command')  desc=$(whatis -- $tok 2>/dev/null) || desc="$tok: nothing appropriate." ;;
    (*)             desc=$(whatis -- $tok 2>/dev/null) || desc="$tok: nothing appropriate." ;;
  esac
  (( $+__fsh_abbr_exp[$tok] )) && desc="$tok is an abbreviation for ${__fsh_abbr_exp[$tok]}"
  __fsh_echo print -r -- $desc
}

# List the directory under the cursor (or the one containing it, or $PWD).
__fsh_list_token() {
  local REPLY; __fsh_token
  local v=${(Q)REPLY} dir=
  v=${v/#\~/$HOME}
  if [[ -n $v && -d $v ]]; then dir=$v
  elif [[ -n $v && ${v:h} != . && -d ${v:h} ]]; then dir=${v:h}
  fi
  __fsh_echo eval "ls${dir:+ -- ${(q)dir}}"
}

# Page through the file under the cursor (or list it, if it's a directory).
__fsh_preview_token() {
  local REPLY; __fsh_token
  local v=${(Q)REPLY}
  v=${v/#\~/$HOME}
  if [[ -d $v ]]; then __fsh_echo eval "ls -- ${(q)v}"
  elif [[ -f $v ]]; then zle -I; ${=PAGER:-less} -- $v </dev/tty; zle reset-prompt
  else zle beep
  fi
}

__fsh_copy_line() {
  print -rn -- $BUFFER | __fsh_clip_copy
}
__fsh_paste() {
  local data
  data=$(__fsh_clip_paste) || { zle quoted-insert; return }  # $() drops trailing newlines
  # inside an open single quote, keep the paste literal (as fish does)
  local q=${LBUFFER//[^\']}
  (( $#q % 2 )) && data=${data//\'/\'\\\'\'}
  LBUFFER+=$data
}

# fish's history-token-search: Alt+↑ / Alt+. cycle through earlier tokens
# from history containing the one under the cursor; Alt+↓ goes back.
typeset -g __fsh_ts_prefix __fsh_ts_left
typeset -ga __fsh_ts_found
typeset -gi __fsh_ts_pos __fsh_ts_ev
__fsh_token_search() {  # 1 = older, -1 = newer
  emulate -L zsh
  if [[ $LASTWIDGET != fsh-history-token-search-(backward|forward) ]]; then
    local tok=${LBUFFER##*[[:space:]]}
    __fsh_ts_prefix=$tok __fsh_ts_left=${LBUFFER%"$tok"}
    __fsh_ts_found=("$tok") __fsh_ts_pos=1 __fsh_ts_ev=$HISTCMD
  fi
  if (( $1 < 0 )); then
    (( __fsh_ts_pos > 1 )) && (( __fsh_ts_pos-- ))
  elif (( __fsh_ts_pos < $#__fsh_ts_found )); then
    (( __fsh_ts_pos++ ))
  else
    local line w
    local -i ev found=0
    for (( ev = __fsh_ts_ev - 1; ev > 0 && !found; ev-- )); do
      line=${history[$ev]-}
      [[ $line == *"$__fsh_ts_prefix"* ]] || continue
      for w in ${(Oa)${(z)line}}; do
        [[ $w == *"$__fsh_ts_prefix"* && $w != (\;|\||\&\&|\|\||\&) ]] || continue
        (( ${__fsh_ts_found[(Ie)$w]} )) && continue
        __fsh_ts_found+=("$w")
        found=1
      done
      __fsh_ts_ev=$ev
    done
    (( found )) || { zle beep; return }
    (( __fsh_ts_pos++ ))
  fi
  LBUFFER=$__fsh_ts_left$__fsh_ts_found[__fsh_ts_pos]
}
__fsh_token_search_older() { __fsh_token_search 1 }
__fsh_token_search_newer() { __fsh_token_search -1 }

# Shift+Tab: open the completion menu with type-to-filter (fish's search).
__fsh_complete_search() {
  local MENUMODE=interactive
  zle menu-select
}

__fsh_delete_or_exit() {
  if [[ -z $BUFFER ]]; then
    zle -I
    exit
  fi
  zle delete-char
}

autoload -Uz edit-command-line
zle -N edit-command-line
zle -N zle-line-init __fsh_line_init
# Widgets get public fsh-* names (rebind them with bindkey in config.zsh).
# zsh-autosuggestions skips widgets whose names start with _, so these
# names are also what lets it keep suggestions in sync.
zle -N fsh-accept-line                      __fsh_accept
zle -N fsh-insert-newline                   __fsh_newline
zle -N fsh-prevd-or-backward-word           __fsh_prevd_or_backward_word
zle -N fsh-nextd-or-forward-word            __fsh_nextd_or_forward_word
zle -N fsh-backward-kill-token              __fsh_backward_kill_token
zle -N fsh-kill-token                       __fsh_kill_token
zle -N fsh-backward-bigword                 __fsh_backward_bigword
zle -N fsh-forward-bigword                  __fsh_forward_bigword
zle -N fsh-backward-kill-path-component     __fsh_backward_kill_path_component
zle -N fsh-dirh-or-kill-word                __fsh_dirh_or_kill_word
zle -N fsh-undo-or-fg                       __fsh_undo_or_fg
zle -N fsh-prepend-sudo                     __fsh_prepend_sudo
zle -N fsh-paginate                         __fsh_paginate
zle -N fsh-toggle-comment                   __fsh_toggle_comment
zle -N fsh-man-page                         __fsh_man_page
zle -N fsh-whatis                           __fsh_whatis_token
zle -N fsh-list-token                       __fsh_list_token
zle -N fsh-preview-file                     __fsh_preview_token
zle -N fsh-clipboard-copy                   __fsh_copy_line
zle -N fsh-clipboard-paste                  __fsh_paste
zle -N fsh-history-token-search-backward    __fsh_token_search_older
zle -N fsh-history-token-search-forward     __fsh_token_search_newer
zle -N fsh-complete-and-search              __fsh_complete_search
zle -N fsh-delete-or-exit                   __fsh_delete_or_exit

# ── bindings ──────────────────────────────────────────────────────────────
# Remove zsh's Ctrl+X-prefixed defaults so Ctrl+X can be fish's copy key.
# (A fixed list, because reading `bindkey -p` would cost a fork.)
for __fsh_k in '^X^B' '^X^F' '^X^J' '^X^K' '^X^N' '^X^O' '^X^U' '^X^V' '^X^X' \
    '^X*' '^X=' '^XG' '^Xg' '^Xr' '^Xs' '^Xu' '^X^R' '^X?' '^XC' '^Xa' '^Xc' \
    '^Xd' '^Xe' '^Xh' '^Xm' '^Xn' '^Xt' '^X~' '^X^E'; do
  bindkey -M emacs -r -- $__fsh_k 2>/dev/null
done
unset __fsh_k

__fsh_bind fsh-accept-line                 '^M' '^J'
__fsh_bind fsh-insert-newline                '^[^M' '^[[13;2u' '^[[27;2;13~'
__fsh_bind fsh-expand-abbr-or-self-insert       ' ' ';' '|' '&' '>' '<' ')'
__fsh_bind fsh-insert-space         '^@' '^[[32;5u'
__fsh_bind fsh-delete-or-exit         '^D'

__fsh_bind beginning-of-line            '^A' '^[[H' '^[OH' '^[[1~' '^[[7~' "${terminfo[khome]}"
__fsh_bind end-of-line                  '^E' '^[[F' '^[OF' '^[[4~' '^[[8~' "${terminfo[kend]}"
__fsh_bind forward-char                 '^F' '^[[C' '^[OC' "${terminfo[kcuf1]}"
__fsh_bind backward-char                '^B' '^[[D' '^[OD' "${terminfo[kcub1]}"
__fsh_bind emacs-forward-word           '^[[1;5C' '^[[5C' '^[Oc'
__fsh_bind backward-word                '^[[1;5D' '^[[5D' '^[Od'
__fsh_bind fsh-nextd-or-forward-word  '^[f' '^[[1;3C' '^[^[[C' '^[[1;9C'
__fsh_bind fsh-prevd-or-backward-word '^[b' '^[[1;3D' '^[^[[D' '^[[1;9D'
__fsh_bind fsh-forward-bigword        '^[[1;2C'
__fsh_bind fsh-backward-bigword       '^[[1;2D'
__fsh_bind up-line-or-history           '^P' '^[[A' '^[OA' "${terminfo[kcuu1]}"
__fsh_bind down-line-or-history         '^N' '^[[B' '^[OB' "${terminfo[kcud1]}"
__fsh_bind beginning-of-history         '^[[5~' "${terminfo[kpp]}"
__fsh_bind end-of-history               '^[[6~' "${terminfo[knp]}"
__fsh_bind fsh-history-token-search-backward     '^[[1;3A' '^[^[[A' '^[[1;9A' '^[.'
__fsh_bind fsh-history-token-search-forward     '^[[1;3B' '^[^[[B' '^[[1;9B'

__fsh_bind delete-char                  '^[[3~' "${terminfo[kdch1]}"
__fsh_bind kill-word                    '^[[3;5~'
__fsh_bind fsh-kill-token             '^[[3;3~'
__fsh_bind fsh-backward-kill-token    '^[^?'
__fsh_bind backward-kill-word           '^[^H'
__fsh_bind fsh-backward-kill-path-component '^W'
__fsh_bind backward-kill-line           '^U'
__fsh_bind kill-line                    '^K'
__fsh_bind fsh-dirh-or-kill-word      '^[d'
# Ctrl+Backspace usually arrives as ^H; leave it alone if Backspace sends ^H.
[[ ${terminfo[kbs]} == $'\b' ]] || __fsh_bind backward-kill-word '^H'

__fsh_bind complete-word                '^I'
__fsh_bind fsh-complete-and-search        '^[[Z' "${terminfo[kcbt]}"
__fsh_bind history-incremental-pattern-search-backward '^R'
__fsh_bind history-incremental-pattern-search-forward  '^S'

__fsh_bind fsh-undo-or-fg             '^Z'
__fsh_bind undo                         '^_' '^[[47;5u'
__fsh_bind redo                         '^[/'
__fsh_bind fsh-prepend-sudo           '^[s'
__fsh_bind edit-command-line            '^[e' '^[v'
__fsh_bind fsh-man-page               '^[h' '^[OP' '^[[11~'
__fsh_bind fsh-whatis           '^[w'
__fsh_bind fsh-list-token             '^[l'
__fsh_bind fsh-preview-file          '^[o'
__fsh_bind fsh-paginate               '^[p'
__fsh_bind fsh-toggle-comment         '^[#'
__fsh_bind fsh-clipboard-copy              '^X'
__fsh_bind fsh-clipboard-paste                  '^V'

# fish's completion pager: arrows/Tab move, Enter picks, Esc backs out,
# Ctrl+S (or /) filters.
zmodload zsh/complist
bindkey -M menuselect '^[[Z' reverse-menu-complete
bindkey -M menuselect '^M' .accept-line
bindkey -M menuselect '^[' send-break
bindkey -M menuselect '^S' history-incremental-search-forward
bindkey -M menuselect '/' history-incremental-search-forward

# vi keys, the way fish_vi_key_bindings does it: the fish bindings above
# work in insert mode, the cursor is a beam in insert mode and a block in
# normal mode, and the prompt starts with [I] / [N] / [V] / [R].
fsh_vi_mode() {
  __fsh_vi=1
  bindkey -v
  local -i i
  for (( i = 1; i < $#__fsh_binds; i += 2 )); do
    bindkey -M viins -- $__fsh_binds[i] $__fsh_binds[i+1]
  done
  bindkey -M viins '^[' vi-cmd-mode
  bindkey -M vicmd 'u' undo '^R' redo
  KEYTIMEOUT=1
  zle -N zle-keymap-select __fsh_vi_keymap
  zle -N zle-line-finish __fsh_vi_line_finish
  __fsh_mode_str='%B%F{green}[I]%f%b '
}
__fsh_vi_line_finish() { (( __fsh_fancy )) && print -n '\e[0 q' }
__fsh_vi_keymap() {
  local shape=6
  case $KEYMAP in
    (vicmd)  __fsh_mode_str='%B%F{red}[N]%f%b ' shape=2 ;;
    (visual) __fsh_mode_str='%B%F{magenta}[V]%f%b ' shape=2 ;;
    (*)      __fsh_mode_str='%B%F{green}[I]%f%b ' ;;
  esac
  [[ $ZLE_STATE == *overwrite* ]] && __fsh_mode_str='%B%F{cyan}[R]%f%b ' shape=4
  (( __fsh_fancy )) && print -n "\e[$shape q"
  if (( fsh_prompt )); then
    __fsh_prompt_render
    [[ $WIDGET == zle-keymap-select ]] && zle reset-prompt
  fi
}
