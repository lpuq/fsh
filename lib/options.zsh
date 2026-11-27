# Shell options, history and environment, set up to behave like fish.

# ── History ───────────────────────────────────────────────────────────────
# Like fish: each command is written as soon as it finishes, a repeated
# command just moves to the top, and a leading space keeps it out entirely.
# Other open shells pick up new entries with `history merge`.
if [[ -z $HISTFILE ]]; then
  if [[ -f $HOME/.zsh_history ]]; then
    HISTFILE=$HOME/.zsh_history
  else
    HISTFILE=$FSH_STATE/history
  fi
fi
HISTSIZE=100000
SAVEHIST=100000
setopt EXTENDED_HISTORY INC_APPEND_HISTORY_TIME HIST_IGNORE_ALL_DUPS \
  HIST_SAVE_NO_DUPS HIST_FIND_NO_DUPS HIST_IGNORE_SPACE HIST_REDUCE_BLANKS \
  HIST_VERIFY HIST_FCNTL_LOCK

# ── Behaviour ─────────────────────────────────────────────────────────────
setopt AUTO_CD               # type a directory's name to cd into it
setopt INTERACTIVE_COMMENTS  # `# comments` work at the prompt
setopt NO_NOMATCH            # POSIX: an unmatched glob is passed through as-is,
                             # so `curl example.com/?q=1` just works
setopt GLOB_STAR_SHORT       # `**.c` recurses, as in fish
setopt NO_BG_NICE            # background jobs keep normal priority
setopt NO_FLOW_CONTROL       # ctrl-s / ctrl-q are keys, not terminal freezes
setopt NO_BEEP COMBINING_CHARS LONG_LIST_JOBS
setopt COMPLETE_IN_WORD ALWAYS_TO_END LIST_PACKED

# Word motions stop at punctuation, like fish (`foo-bar/baz` is 3 words).
WORDCHARS='_'
KEYTIMEOUT=20
# fish marks output that didn't end in a newline with ⏎ instead of eating it.
PROMPT_EOL_MARK='%F{8}⏎%f'

# ls/completion colours. Computing them forks dircolors, so cache the result.
if [[ -z $LS_COLORS ]] && (( $+commands[dircolors] )); then
  __fsh_cached_source dircolors $commands[dircolors] dircolors -b
fi
