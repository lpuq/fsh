# Syntax highlighting, autosuggestions and history-substring search, styled
# with fish's default theme. Every value here only applies if config.zsh
# hasn't set it, so override any of them there. The plugins themselves are
# sourced by __fsh_load_plugins right after the first prompt is drawn.

typeset -g __fsh_plugins=$FSH_HOME/plugins

# ── fish 4's default theme for zsh-syntax-highlighting ──────────────────
typeset -gA ZSH_HIGHLIGHT_STYLES
() {
  local k v
  local -A fish=(
    default                         fg=cyan         # fish_color_param
    unknown-token                   fg=9            # fish_color_error (brred)
    reserved-word                   none            # fish_color_keyword → command
    alias                           none            # fish_color_command
    suffix-alias                    none
    global-alias                    none
    builtin                         none
    function                        none
    command                         none
    precommand                      none
    hashed-command                  none
    arg0                            none
    autodirectory                   underline       # fish_color_valid_path
    path                            fg=cyan,underline
    path_prefix                     fg=cyan,underline
    commandseparator                fg=green        # fish_color_end
    redirection                     fg=cyan,bold    # fish_color_redirection
    named-fd                        fg=cyan,bold
    numeric-fd                      fg=cyan,bold
    globbing                        fg=14           # fish_color_operator (brcyan)
    history-expansion               fg=14
    arithmetic-expansion            fg=14
    command-substitution-delimiter  fg=14
    process-substitution-delimiter  fg=14
    back-quoted-argument-delimiter  fg=14
    single-hyphen-option            fg=cyan
    double-hyphen-option            fg=cyan
    single-quoted-argument          fg=yellow       # fish_color_quote
    double-quoted-argument          fg=yellow
    dollar-quoted-argument          fg=yellow
    single-quoted-argument-unclosed fg=yellow
    double-quoted-argument-unclosed fg=yellow
    dollar-quoted-argument-unclosed fg=yellow
    dollar-double-quoted-argument   fg=14           # $var inside "…"
    back-double-quoted-argument     fg=14           # fish_color_escape (brcyan)
    back-dollar-quoted-argument     fg=14
    rc-quote                        fg=14
    assign                          none
    comment                         fg=red          # fish_color_comment
  )
  for k v in ${(kv)fish}; do : ${ZSH_HIGHLIGHT_STYLES[$k]:=$v}; done
}
: ${ZSH_HIGHLIGHT_MAXLENGTH:=512}

# ── autosuggestions: fish_color_autosuggestion, history then completions ──
: ${ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE:=fg=8}
: ${ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE:=256}
(( ${+ZSH_AUTOSUGGEST_STRATEGY} )) || typeset -ga ZSH_AUTOSUGGEST_STRATEGY=(history fsh_completion)
(( ${+ZSH_AUTOSUGGEST_USE_ASYNC} )) || typeset -g ZSH_AUTOSUGGEST_USE_ASYNC=1
typeset -g ZSH_AUTOSUGGEST_MANUAL_REBIND=1  # bind once; rebinding every prompt costs ~1 ms

# ── ↑/↓ search, highlighted like fish_color_search_match ─────────────────
: ${HISTORY_SUBSTRING_SEARCH_HIGHLIGHT_FOUND=fg=white,bold,bg=8}
: ${HISTORY_SUBSTRING_SEARCH_HIGHLIGHT_NOT_FOUND=}
: ${HISTORY_SUBSTRING_SEARCH_ENSURE_UNIQUE=1}

# The stock completion strategy, minus suggestions inside a `# comment`
# (zsh would complete an empty word there and glue a filename onto it).
_zsh_autosuggest_strategy_fsh_completion() {
  [[ $1 == (\#*|*[[:space:]]\#*) ]] || _zsh_autosuggest_strategy_completion "$1"
}

__fsh_load_plugins() {
  local p=$__fsh_plugins
  if [[ -r $p/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
    source $p/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
    precmd_functions+=(__fsh_abbr_highlight_seed)  # after z-sy-h's own precmd hook
    __fsh_abbr_highlight_seed
  fi

  if [[ -r $p/zsh-history-substring-search/zsh-history-substring-search.zsh ]]; then
    source $p/zsh-history-substring-search/zsh-history-substring-search.zsh
    __fsh_bind history-substring-search-up   '^P' '^[[A' '^[OA' "${terminfo[kcuu1]}"
    __fsh_bind history-substring-search-down '^N' '^[[B' '^[OB' "${terminfo[kcud1]}"
    if (( __fsh_vi )); then
      bindkey -M vicmd 'k' history-substring-search-up
      bindkey -M vicmd 'j' history-substring-search-down
    fi
  fi

  if [[ -r $p/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
    source $p/zsh-autosuggestions/zsh-autosuggestions.zsh
    # How each fsh widget affects the suggestion. "ignore" ones call a
    # stock widget that zsh-autosuggestions already tracks.
    ZSH_AUTOSUGGEST_CLEAR_WIDGETS+=(history-substring-search-up history-substring-search-down
      fsh-history-token-search-backward fsh-history-token-search-forward fsh-toggle-comment)
    ZSH_AUTOSUGGEST_IGNORE_WIDGETS+=(fsh-accept-line fsh-expand-abbr-or-self-insert
      fsh-nextd-or-forward-word fsh-prevd-or-backward-word fsh-forward-bigword fsh-backward-bigword
      fsh-backward-kill-token fsh-kill-token fsh-backward-kill-path-component
      fsh-dirh-or-kill-word fsh-undo-or-fg fsh-delete-or-exit fsh-complete-and-search
      fsh-man-page fsh-whatis fsh-list-token fsh-preview-file fsh-clipboard-copy)
    # 0.7.1 shows a late async reply even when the line has changed since
    # (e.g. after Alt+.), gluing unrelated text on. Only show suggestions
    # that really extend the current line.
    _zsh_autosuggest_suggest() {
      emulate -L zsh
      if [[ -n $1 && -n $BUFFER && $1 == "$BUFFER"?* ]]; then
        POSTDISPLAY=${1#"$BUFFER"}
      else
        POSTDISPLAY=
      fi
    }
    _zsh_autosuggest_start
  fi
}
