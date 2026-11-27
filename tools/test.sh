#!/usr/bin/env bash
# End-to-end tests: installs fsh into a throwaway $HOME, then drives real
# interactive zsh sessions through tmux and checks what's on screen.
#   tools/test.sh [filter]      run all tests, or those whose name matches
# Needs: zsh, tmux, git. Never touches your real dotfiles.
set -u
here=$(cd "$(dirname "$0")" && pwd -P)
repo=${here%/tools}
tt=$here/tt
work=$(mktemp -d "${TMPDIR:-/tmp}/fsh-test.XXXXXX")
H=$work/home
filter=${1:-}
pass=0 fail=0 skipped=0
declare -a failed=()

sb() { "$here/sandbox" "$H" "$@"; }
start() { (cd "$H" && TT_W=${TT_W:-100} "$tt" start "$here/sandbox" "$H" zsh -i) && "$tt" wait '> *$' 5 >/dev/null && sleep 0.4; }
keys() { "$tt" keys "$@"; sleep "${DELAY:-0.25}"; }
type_() { "$tt" type "$*"; sleep "${DELAY:-0.25}"; }
run() { "$tt" type "$*"; "$tt" keys Enter; sleep "${DELAY:-0.35}"; }
# The screen as text. Autosuggestion text is dropped (it isn't part of
# the command line) unless -e asks for the raw escapes.
screen() {
  if [[ ${1:-} == -e ]]; then "$tt" shot -e
  else "$tt" shot -e | sed -E $'s/\x1b\\[38;5;201m[^\x1b]*//g; s/\x1b\\[[0-9;]*m//g; s/[[:space:]]+$//'; fi
}
lastline() { screen | grep -v '^$' | tail -n 1; }

t() {  # name — start a test (skipped if it doesn't match the filter)
  current=$1
  [[ -z $filter || $current == *$filter* ]]
}
ok() {  # description regex [shot-args]
  local desc=$1 rx=$2; shift 2
  if screen "$@" | grep -Eq -- "$rx"; then
    pass=$((pass+1)); printf '  \033[32m✓\033[0m %s: %s\n' "$current" "$desc"
  else
    fail=$((fail+1)); failed+=("$current: $desc")
    printf '  \033[31m✗\033[0m %s: %s   (wanted /%s/)\n' "$current" "$desc" "$rx"
    screen "$@" | grep -v '^$' | tail -n 8 | cat -v | sed 's/^/      | /'
  fi
}
not() {  # description regex — the screen must NOT match
  local desc=$1 rx=$2; shift 2
  if screen "$@" | grep -Eq -- "$rx"; then
    fail=$((fail+1)); failed+=("$current: $desc")
    printf '  \033[31m✗\033[0m %s: %s   (unwanted /%s/)\n' "$current" "$desc" "$rx"
    screen "$@" | grep -v '^$' | tail -n 8 | cat -v | sed 's/^/      | /'
  else
    pass=$((pass+1)); printf '  \033[32m✓\033[0m %s: %s\n' "$current" "$desc"
  fi
}
check() {  # description command... — a shell-level assertion
  local desc=$1; shift
  if "$@"; then pass=$((pass+1)); printf '  \033[32m✓\033[0m %s: %s\n' "$current" "$desc"
  else fail=$((fail+1)); failed+=("$current: $desc"); printf '  \033[31m✗\033[0m %s: %s\n' "$current" "$desc"; fi
}
skip() { skipped=$((skipped+1)); printf '  \033[33m-\033[0m %s: %s (skipped)\n' "$current" "$1"; }

echo "Installing into $H"
mkdir -p "$H"
sb sh "$repo/install.sh" --yes --no-chsh --no-nerd-font --no-import-fish >"$work/install.log" 2>&1 ||
  { cat "$work/install.log"; exit 1; }
cat >> "$H/.config/fsh/config.zsh" <<'EOF'
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE=fg=201   # unique, so tests can tell suggestions apart
fsh_cmd_duration=1
abbr -a hw echo hello-abbr
abbr -a gco git checkout
abbr -a L --position anywhere --set-cursor '% | less'
abbr -a --command git co checkout
EOF

# a git repo with one staged, one modified and one untracked file
repo_dir=$H/repo
mkdir -p "$repo_dir" && (cd "$repo_dir" && git init -q -b main &&
  echo a > tracked && git add tracked && git -c user.email=t@t -c user.name=t commit -qm init &&
  echo b >> tracked && echo c > staged && git add staged && echo d > untracked)
clean_dir=$H/clean
mkdir -p "$clean_dir" && (cd "$clean_dir" && git init -q -b trunk &&
  git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init)
mkdir -p "$H/Documents/projects/alpha" "$H/notexec"
echo 'echo hi' > "$H/notexec/script.sh"

echo; echo "Prompt and status"
if t prompt; then
  start
  ok "fish-style prompt" '^[^ ]+@[^ ]+ ~>$'
  run false
  ok "failed status shown" '~ \[1\]>$'
  run 'true | false'
  ok "pipestatus shown" '~ \[0\|1\]>$'
  run 'false | true'
  ok "no status when the pipeline succeeds" '^[^ ]+@[^ ]+ ~>$'
  type_ 'sleep 5'; keys Enter; keys C-c
  ok "signal name shown" '\[SIGINT\]>$'
  run 'sleep 1.2'; sleep 1.2
  ok "slow command's duration on the right" ' 1\.[0-9]s$'
  check "terminal title is the short cwd" test "$("$tt" title)" = "~"
  run 'cd /usr/share/doc'
  ok "pwd shortened like fish" '/u/s/doc>$'
fi

if t git; then
  start
  run "cd $repo_dir"; sleep 0.6
  ok "branch + staged/dirty/untracked marks" '\(main \+\*%\)>$'
  run "cd $clean_dir"; sleep 0.6
  ok "clean repo shows just the branch" '\(trunk\)>$'
  run 'git checkout -q --detach'; sleep 0.6
  ok "detached HEAD shows the commit" '\([0-9a-f]{7}\.\.\.\)>$'
  run 'git checkout -q trunk'; sleep 0.4
  run 'cd ~'; sleep 0.3
  not "no git info outside a repo" '\(.*\)>$'
fi

echo; echo "Abbreviations"
if t abbr; then
  start
  type_ 'gco '
  ok "expands in command position" '> git checkout$'
  keys C-e; keys C-u; type_ 'echo gco '
  ok "not as an argument" '> echo gco$'
  keys C-e; keys C-u; type_ 'gco'; keys C-Space
  ok "ctrl-space inserts a plain space" '> gco$'
  keys C-e; keys C-u; type_ 'git co '
  ok "--command abbreviation" '> git checkout$'
  keys C-e; keys C-u; type_ 'ls L '
  ok "--set-cursor places the cursor" '> ls  \| less$'
  keys C-e; keys C-u; run hw
  ok "expands on enter too" '^hello-abbr$'
  run 'abbr -a -U pp echo persisted'
  check "abbr -U saved to disk" grep -q 'pp' "$H/.config/fsh/abbreviations.zsh"
  start
  run pp
  ok "saved abbreviation in a new shell" '^persisted$'
  type_ 'gco'
  not "abbreviation isn't highlighted as an error" 'gco.*\[9[01]m|\[91mgco' -e
fi

echo; echo "Autosuggestions and history"
if t suggest; then
  start
  run 'echo unique-xyz'
  run 'echo alpha beta gamma'
  type_ 'echo uni'
  ok "suggestion from history" 'echo .*uni.*\[38;5;201mque-xyz' -e
  keys Right
  ok "→ accepts it" '> echo unique-xyz$'
  keys C-e; keys C-u; type_ 'echo al'; keys M-f
  ok "Alt+F accepts one word" 'alpha.*\[38;5;201m beta gamma' -e
  keys C-e; keys C-u; type_ 'xyz'; keys Up
  ok "↑ searches by substring" '> echo unique-xyz$'
  keys C-e; keys C-u; type_ 'ls '; keys M-.
  ok "Alt+. inserts an earlier token" '> ls gamma$'
  keys C-e; keys C-u; type_ 'echo be'; keys M-Up
  ok "Alt+↑ token search" '> echo beta$'
  keys C-e; keys C-u; type_ 'echo hi # comment'
  not "no suggestions inside comments" 'comment.*\[38;5;201m' -e
  keys C-e; keys C-u; run 'history search unique'
  ok "history search" 'echo unique-xyz'
  start
  type_ 'xyz'; keys Up
  ok "a new shell has the earlier history" '> echo unique-xyz$'
  keys C-e; keys C-u; run 'echo after-restart'
  check "new commands are written to the history file" grep -q 'after-restart' "$H/.local/state/fsh/history"
fi

echo; echo "Directories"
if t dirs; then
  start
  run 'cd /tmp'; run 'cd /usr'
  keys M-Left
  ok "Alt+← goes back" ' /tmp>$'
  keys M-Left
  ok "and back again" ' ~>$'
  keys M-Right
  ok "Alt+→ goes forward" ' /tmp>$'
  run dirh
  ok "dirh lists history" '^ 1\) ~$'
  run /usr/share
  ok "typing a directory cds into it" ' /u/share>$'
  run 'cd ~'
  run 'cd share'
  ok "zoxide jumps to a frecent dir" ' /u/share>$'
  run 'cd ~/Documents/projects'
  run 'cd ~'
  run 'z proj'
  ok "z alias works too" '~/D/projects>$'
fi

echo; echo "Editing"
if t multiline; then
  start
  run 'echo before'
  type_ 'if true; then'; keys Enter; type_ 'echo inside'; keys Enter
  ok "incomplete command stays editable" '^echo inside$'
  ok "output above is untouched" '^before$'
  not "no continuation prompt" 'then>'
  type_ 'fi'; keys Enter
  ok "runs once complete" '^inside$'
  check "redrawn in place (one copy on screen)" test "$(screen | grep -c '^echo inside$')" = 1
fi

if t keys; then
  start
  type_ 'ls'; keys M-s
  ok "Alt+S adds sudo" '> sudo ls$'
  keys M-s
  ok "Alt+S removes it again" '> ls$'
  keys M-p
  ok "Alt+P appends a pager" '> ls \|& less$'
  keys C-e; keys C-u; type_ 'ls /usr/share/doc'; keys C-w
  ok "Ctrl+W kills a path component" '> ls /usr/share/$'
  keys C-e; keys C-u; type_ 'echo foo-bar/baz'; keys M-BSpace
  ok "Alt+Backspace kills the whole token" '> echo$'
  keys C-e; keys C-u; type_ 'echo foo-bar'; keys C-h
  ok "Ctrl+Backspace kills a word" '> echo foo-$'
  keys C-e; keys C-u; type_ 'echo abc'; keys C-z
  not "Ctrl+Z undoes" '> echo abc$'
  keys C-e; keys C-u; type_ 'ls /usr'; keys M-l
  ok "Alt+L lists the directory" 'share'
  ok "…and keeps the line" '> ls /usr$'
  keys C-e; keys C-u; type_ 'echo commented'; keys 'M-#'
  ok "Alt+# runs it as a comment" '> #echo commented$'
  keys 'M-#'
  ok "Alt+# on an empty line brings it back uncommented" '> echo commented$'
  keys C-e; keys C-u; run "export VISUAL='sed -i s/foo/bar/'"
  type_ 'echo foo'; keys M-e
  ok "Alt+E edits in \$VISUAL" '> echo bar$'
  keys C-e; keys C-u; type_ 'git'; keys M-w
  ok "Alt+W describes the command" 'git .*- '
  keys C-e; keys C-u; type_ 'zsh'; keys M-h; sleep 0.5
  ok "Alt+H opens the man page" 'ZSH\(1\)'
  keys q; sleep 0.3
  ok "…and returns to the line" '> zsh$'
  keys C-e; keys C-u; run 'sleep 30'; keys C-z; sleep 0.3
  ok "Ctrl+Z suspends a running job" 'SIGTSTP'
  keys C-z; sleep 0.4
  ok "Ctrl+Z on an empty line resumes it" 'fg|sleep 30'
  keys C-c
fi

echo; echo "Highlighting"
if t highlight; then
  start
  type_ 'nosuchcmd123 arg'
  ok "unknown command in red" '\[91mnosuchcmd123' -e
  ok "arguments in cyan" '\[36marg' -e
  keys C-e; keys C-u; type_ 'echo "q $HOME" > /dev/null # hi'
  ok "quotes yellow" '\[33m"q ' -e
  ok "variables in quotes bright cyan" '\[96m\$HOME' -e
  ok "valid paths underlined" '\[4m.*/dev/null' -e
  ok "comments red" '\[31m# hi' -e
  keys C-e; keys C-u; type_ 'ls'
  not "valid command isn't red" '\[9[01]mls' -e
fi

echo; echo "Completion"
if t complete; then
  start
  type_ 'ls /us'; keys Tab
  ok "Tab completes a path" '> ls /usr/$'
  keys Tab; keys Tab
  ok "a menu of candidates appears" 'share/'
  keys C-g; keys C-u
  type_ 'cd doc'; keys Tab
  ok "case-insensitive" '> cd Documents/$'
  keys C-e; keys C-u; type_ 'cd ments'; keys Tab
  ok "substring matching" '> cd Documents/$'
  keys C-e; keys C-u; type_ 'git statu'; keys Tab
  ok "git subcommands" '> git status$'
  keys C-e; keys C-u; type_ 'col --'; keys Tab; sleep 0.8
  if screen | grep -q -- '--no-backspaces\|--spaces\|--tabs'; then ok "options from man pages" '--(no-backspaces|spaces|tabs)'
  else skip "man-page options (col has a zsh completion here, or no man page)"; fi
fi

echo; echo "Tools"
if t tools; then
  start
  run "cd $H; ls"
  ok "ls is eza" 'Documents'
  run 'type ls'
  ok "aliased to eza --icons" 'eza --icons'
  run "$H/notexec/script.sh"
  ok "non-executable file explained" 'permission denied'
  run nosuchcmd123
  ok "unknown command, fish-style" 'Unknown command: nosuchcmd123'
  run 'echo foo?bar'
  ok "unmatched globs pass through (POSIX)" '^foo\?bar$'
  keys C-r; sleep 0.6
  ok "Ctrl+R opens fzf" '[0-9]+/[0-9]+'
  keys Escape; sleep 0.3
fi

echo; echo "Commands"
if t commands; then
  start
  run 'myfn() { echo myfn-works }'
  run 'funcsave myfn'
  check "funcsave wrote the file" test -f "$H/.config/fsh/functions/myfn"
  mkdir -p "$H/mybin"
  run "add_path $H/mybin"
  check "add_path remembered" grep -q "$H/mybin" "$H/.config/fsh/paths"
  start
  run myfn
  ok "saved function in a new shell" '^myfn-works$'
  run 'print -l $path | grep -c mybin'
  ok "saved path in a new shell" '^1$'
  run private
  ok "private mode" 'Private mode on'
  run private
  ok "private mode off" 'Private mode off'
  run 'fsh doctor'
  ok "fsh doctor" 'zsh 5'
  run 'fsh times'
  ok "fsh times" 'first prompt: +[0-9.]+ ms'
fi

echo; echo "Modes"
if t vimode; then
  cp "$H/.config/fsh/config.zsh" "$work/config.bak"
  echo fsh_vi_mode >> "$H/.config/fsh/config.zsh"
  start
  ok "vi insert-mode indicator" '^\[I\] '
  keys Escape; sleep 0.2
  ok "normal-mode indicator" '^\[N\] '
  cp "$work/config.bak" "$H/.config/fsh/config.zsh"
fi
if t dumb; then
  (cd "$H" && TERM_OVERRIDE=dumb "$tt" start "$here/sandbox" "$H" zsh -i) && sleep 0.6
  not "no escape sequences on a dumb terminal" $'\e\\]' -e
  ok "plain prompt" '@.* ~>'
fi

"$tt" stop
echo
printf 'passed %d, failed %d, skipped %d\n' $pass $fail $skipped
if (( fail )); then printf '  - %s\n' "${failed[@]}"; echo "work dir kept: $work"; exit 1; fi
find "$work" -mindepth 1 -delete 2>/dev/null; rmdir "$work" 2>/dev/null
exit 0
