# fish's default prompt, ending in zsh's %:   user@host ~/P/fsh (main +*%) [1]%
#
# The branch is read straight out of .git (no fork, so the prompt never
# waits on git). Staged/dirty/untracked marks (+ * %, as in fish_git_prompt)
# come from a background `git status` and are painted in when it finishes.
# Also: terminal title, $CMD_DURATION, OSC 7 (new tabs open in the same
# directory) and OSC 133 prompt marks, all of which fish 4 does too.
#
# Settings (set them in config.zsh):
#   fsh_color_user/host/host_remote/cwd/cwd_root/status/duration  colours
#   fsh_prompt_pwd_dir_length=1  fsh_prompt_pwd_full_dirs=1     like fish
#   fsh_git_status=1     0 shows just the branch (fish's stock look)
#   fsh_cmd_duration=5   show the time taken by commands slower than N s (0: off)
# To use your own prompt, set PROMPT/RPROMPT in config.zsh and add
# `fsh_prompt=0`. starship etc. work too: `fsh_prompt=0` and init it there.

: ${fsh_prompt:=1}
: ${fsh_color_user:=10} ${fsh_color_host:=default} ${fsh_color_host_remote:=yellow}
: ${fsh_color_cwd:=green} ${fsh_color_cwd_root:=red} ${fsh_color_status:=red}
: ${fsh_color_duration:=yellow} ${fsh_color_vcs:=default}
: ${fsh_prompt_pwd_dir_length:=1} ${fsh_prompt_pwd_full_dirs:=1}
: ${fsh_git_status:=1} ${fsh_cmd_duration:=5}

typeset -gi CMD_DURATION __fsh_ran __fsh_git_fd __fsh_git_again
typeset -gF __fsh_cmd_start
typeset -g __fsh_login __fsh_pwd_short __fsh_title_pwd __fsh_status_str
typeset -g __fsh_git_dir __fsh_git_root __fsh_git_branch __fsh_git_op __fsh_git_marks
typeset -g __fsh_git_req __fsh_osc7_pwd

# fish's prompt_pwd: shorten every directory but the last N to M characters,
# keeping a leading dot (~/.config/fish → ~/.c/fish).  REPLY ← result.
__fsh_prompt_pwd() {  # [dir] [dir_length] [full_dirs]
  local p=${(D)${1:-$PWD}}
  local -i len=${2:-$fsh_prompt_pwd_dir_length} full=${3:-$fsh_prompt_pwd_full_dirs} i
  if (( len <= 0 )); then REPLY=$p; return; fi
  local -a parts=("${(@s:/:)p}")
  for (( i = 1; i <= $#parts - full; i++ )); do
    if [[ $parts[i] == .* ]]; then parts[i]=${parts[i][1,len+1]}
    else parts[i]=${parts[i][1,len]}; fi
  done
  REPLY=${(j:/:)parts}
}

# user@host, computed once. Yellow host over SSH; (chroot:x) like fish.
__fsh_prompt_login() {
  local host_color=$fsh_color_host chroot=
  [[ -n $SSH_TTY ]] && host_color=$fsh_color_host_remote
  if [[ -r /etc/debian_chroot ]]; then
    local name; IFS= read -r name </etc/debian_chroot
    [[ -n $name ]] && chroot="%F{yellow}(chroot:${name//\%/%%})%f "
  fi
  __fsh_login="$chroot%F{$fsh_color_user}%n%f@%F{$host_color}%m%f"
}

# ── git, without forking ──────────────────────────────────────────────────
__fsh_git_find() {
  local d=$PWD line
  __fsh_git_dir= __fsh_git_root=
  while :; do
    if [[ -d $d/.git ]]; then
      __fsh_git_dir=$d/.git; break
    elif [[ -f $d/.git ]]; then
      IFS= read -r line < $d/.git
      [[ $line == 'gitdir: '* ]] || return
      __fsh_git_dir=${line#gitdir: }
      [[ $__fsh_git_dir == /* ]] || __fsh_git_dir=$d/$__fsh_git_dir
      break
    fi
    [[ $d == / || -z $d ]] && return
    d=${d:h}
  done
  __fsh_git_root=$d
}

__fsh_git_head() {
  local g=$__fsh_git_dir head b= op= step= total=
  __fsh_git_branch= __fsh_git_op=
  [[ -n $g ]] && IFS= read -r head < $g/HEAD 2>/dev/null || return
  if [[ -d $g/rebase-merge ]]; then
    IFS= read -r b < $g/rebase-merge/head-name 2>/dev/null
    IFS= read -r step < $g/rebase-merge/msgnum 2>/dev/null
    IFS= read -r total < $g/rebase-merge/end 2>/dev/null
    if [[ -f $g/rebase-merge/interactive ]]; then op=REBASE-i; else op=REBASE-m; fi
  elif [[ -d $g/rebase-apply ]]; then
    IFS= read -r step < $g/rebase-apply/next 2>/dev/null
    IFS= read -r total < $g/rebase-apply/last 2>/dev/null
    if [[ -f $g/rebase-apply/rebasing ]]; then
      IFS= read -r b < $g/rebase-apply/head-name 2>/dev/null; op=REBASE
    elif [[ -f $g/rebase-apply/applying ]]; then op=AM
    else op=AM/REBASE; fi
  elif [[ -f $g/MERGE_HEAD ]]; then op=MERGING
  elif [[ -f $g/CHERRY_PICK_HEAD ]]; then op=CHERRY-PICKING
  elif [[ -f $g/REVERT_HEAD ]]; then op=REVERTING
  elif [[ -f $g/BISECT_LOG ]]; then op=BISECTING
  fi
  if [[ -z $b ]]; then
    if [[ $head == 'ref: '* ]]; then b=${head#ref: }
    else b="${head[1,7]}..."; fi
  fi
  __fsh_git_branch=${b#refs/heads/}
  [[ -n $op ]] && __fsh_git_op="|$op${step:+ $step/$total}"
}

# ── git status, in the background ─────────────────────────────────────────
__fsh_git_status_compute() {
  builtin cd -q -- $1 2>/dev/null || return
  local line staged= dirty= untracked= ahead= behind= up= has_up=
  command git --no-optional-locks status --porcelain=v2 --branch \
      --ignore-submodules=dirty 2>/dev/null |
  while IFS= read -r line; do
    case $line in
      ('# branch.upstream '*) has_up=1 ;;
      ('# branch.ab '*)
        line=${line#\# branch.ab +}; ahead=${line%% *}; behind=${line##*-} ;;
      ([12]' '*)
        [[ ${line[3]} != . ]] && staged=+
        [[ ${line[4]} != . ]] && dirty='*' ;;
      ('u '*) dirty='*' ;;
      ('? '*) untracked=% ;;
    esac
  done
  if [[ -n $has_up ]]; then
    if (( ahead && behind )); then up='<>'
    elif (( ahead )); then up='>'
    elif (( behind )); then up='<'
    else up='='; fi
  fi
  print -r -- "$staged$dirty$untracked$up"
}

__fsh_git_status_start() {
  (( fsh_git_status )) && [[ -n $__fsh_git_root && -o zle ]] || return
  if (( __fsh_git_fd )); then __fsh_git_again=1; return; fi
  __fsh_git_req=$__fsh_git_root
  exec {__fsh_git_fd}< <(__fsh_git_status_compute $__fsh_git_root)
  zle -F -w $__fsh_git_fd __fsh_git_status_done
}

__fsh_git_status_done() {
  local fd=$1 marks=
  IFS= read -r marks <&$fd
  zle -F $fd
  exec {fd}<&-
  __fsh_git_fd=0
  if [[ $__fsh_git_req == $__fsh_git_root && $marks != $__fsh_git_marks ]]; then
    __fsh_git_marks=$marks
    __fsh_prompt_render
    zle reset-prompt
  fi
  if (( __fsh_git_again )); then
    __fsh_git_again=0
    __fsh_git_status_start
  fi
}
zle -N __fsh_git_status_done

# ── assembling the prompt ─────────────────────────────────────────────────
__fsh_prompt_render() {
  local cwd_color=$fsh_color_cwd suffix='%#' vcs=  # %#: % normally, # as root
  (( EUID == 0 )) && cwd_color=$fsh_color_cwd_root
  if [[ -n $__fsh_git_branch ]]; then
    vcs=" %F{$fsh_color_vcs}(${__fsh_git_branch//\%/%%}${__fsh_git_marks:+ ${__fsh_git_marks//\%/%%}}${__fsh_git_op//\%/%%})%f"
  fi
  local a= b=
  if (( __fsh_fancy )); then a=$'%{\e]133;A\e\\%}' b=$'%{\e]133;B\a%}'; fi
  PROMPT="$a$__fsh_mode_str$__fsh_login %F{$cwd_color}${__fsh_pwd_short//\%/%%}%f$vcs$__fsh_status_str$suffix $b"
}

# [1], [0|1|0] for pipelines, [SIGINT] for signals; bold only when a command
# actually ran (pressing enter on an empty line keeps the old status, dim).
__fsh_prompt_status() {
  local c B=
  local -a parts
  __fsh_status_str=
  [[ ${@[-1]} == (0|141) ]] && return
  (( __fsh_ran )) && B=%B
  for c; do
    (( c > 128 && c - 127 <= $#signals )) && c=SIG${signals[c-127]}
    parts+=("$B$c%b")
  done
  __fsh_status_str=" %F{$fsh_color_status}[${(j:|:)parts}]%f"
}

__fsh_format_duration() {  # ms → 5.2s / 3m 4s / 1h 2m
  local -i s=$(( $1 / 1000 ))
  if (( s < 60 )); then printf -v REPLY '%.1fs' $(( $1 / 1000.0 ))
  elif (( s < 3600 )); then REPLY="$(( s / 60 ))m $(( s % 60 ))s"
  else REPLY="$(( s / 3600 ))h $(( s % 3600 / 60 ))m"; fi
}

__fsh_title() {
  (( __fsh_fancy )) || return
  local t="$*"
  [[ -n $SSH_TTY ]] && t="[${${HOST%%.*}[1,10]}] $t"
  print -rn -- $'\e]0;'"${t//[[:cntrl:]]}"$'\a'
}

__fsh_osc7() {
  (( __fsh_fancy )) && [[ $PWD != $__fsh_osc7_pwd ]] || return
  __fsh_osc7_pwd=$PWD
  emulate -L zsh -o extendedglob
  local LC_ALL=C
  print -rn -- $'\e]7;file://'"$HOST${PWD//(#m)[^A-Za-z0-9\/._~-]/%${(l:2::0:)$(( [##16] #MATCH ))}}"$'\e\\'
}

__fsh_prompt_chpwd() {
  local REPLY
  __fsh_prompt_pwd; __fsh_pwd_short=$REPLY
  __fsh_prompt_pwd $PWD 1 1; __fsh_title_pwd=$REPLY
  local old=$__fsh_git_root
  __fsh_git_find
  [[ $__fsh_git_root != $old ]] && __fsh_git_marks=
}

__fsh_precmd() {
  local -a st=($? $pipestatus)
  local -F now=$EPOCHREALTIME
  if (( __fsh_ran )); then
    CMD_DURATION=$(( (now - __fsh_cmd_start) * 1000 ))
    (( __fsh_fancy )) && print -rn -- $'\e]133;D;'$st[1]$'\a'
  fi
  (( $#st > 1 )) && shift st
  if (( fsh_prompt )); then
    __fsh_prompt_status "${st[@]}"
    __fsh_git_head
    __fsh_prompt_render
    RPROMPT=
    if (( __fsh_ran && fsh_cmd_duration > 0 && CMD_DURATION >= fsh_cmd_duration * 1000 )); then
      local REPLY; __fsh_format_duration $CMD_DURATION
      RPROMPT="%F{$fsh_color_duration}$REPLY%f"
    fi
    __fsh_git_status_start
  fi
  __fsh_ran=0
  __fsh_title $__fsh_title_pwd
  __fsh_osc7
  (( __fsh_t_prompt )) || __fsh_t_prompt=$EPOCHREALTIME
}

__fsh_preexec() {
  __fsh_ran=1
  __fsh_cmd_start=$EPOCHREALTIME
  __fsh_title "${1[1,20]}" $__fsh_title_pwd
  (( __fsh_fancy )) && print -rn -- $'\e]133;C\a'
}

if (( __fsh_fancy )); then
  __fsh_prompt_login
else
  __fsh_login='%n@%m'
fi
__fsh_prompt_chpwd
PS2='%_> '
precmd_functions=(__fsh_precmd $precmd_functions)
preexec_functions+=(__fsh_preexec)
chpwd_functions+=(__fsh_prompt_chpwd)
