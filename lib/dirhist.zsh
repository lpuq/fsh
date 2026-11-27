# fish's directory history: every cd is remembered in $dirprev (newest
# last), `prevd`/`nextd` walk back and forth, Alt+Left/Alt+Right do the same
# on an empty command line, and `dirh` / `cdh` show and pick from it.

typeset -ga dirprev dirnext
typeset -gi __fsh_dirhist_moving

__fsh_dirhist_chpwd() {
  (( __fsh_dirhist_moving )) && return
  [[ -n $OLDPWD && $OLDPWD != $PWD ]] || return
  dirprev+=("$OLDPWD")
  (( $#dirprev > 25 )) && shift dirprev
  dirnext=()
}
chpwd_functions+=(__fsh_dirhist_chpwd)

# Move one step from the end of array $1 to the end of array $2, cd'ing there.
__fsh_dirhist_step() {
  local src=$1 dst=$2
  local -a from=("${(@P)src}") to=("${(@P)dst}")
  (( $#from )) || return 1
  __fsh_dirhist_moving=1
  builtin cd -- "$from[-1]"
  local -i rc=$?
  __fsh_dirhist_moving=0
  (( rc )) && return rc
  to+=("$OLDPWD")
  from[-1]=()
  set -A $src "${from[@]}"
  set -A $dst "${to[@]}"
}

__fsh_dirhist_move() {  # prevd|nextd [-l] [N]
  local self=$1 src=$2 dst=$3; shift 3
  local -i list=0 times=1 moved=0 i
  while (( $# )); do
    case $1 in
      (-l|--list) list=1 ;;
      (<->) times=$1 ;;
      (*) print -u2 "$self: The number of positions to skip must be a non-negative integer"; return 1 ;;
    esac
    shift
  done
  for (( i = 0; i < times; i++ )); do
    __fsh_dirhist_step $src $dst || break
    moved=1
  done
  (( list )) && dirh
  (( moved ))
}
prevd() { __fsh_dirhist_move prevd dirprev dirnext "$@" }
nextd() { __fsh_dirhist_move nextd dirnext dirprev "$@" }
