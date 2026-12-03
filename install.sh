#!/bin/sh
# fsh installer — fish's interactive comforts on zsh. Safe to re-run.
#
#   ./install.sh              interactive: asks before each optional step
#   ./install.sh --yes        accept every default (installs eza, zoxide, fzf)
#   ./install.sh --update     refresh fsh and its plugins, keep all settings
#   ./install.sh --uninstall  remove fsh, restore your previous ~/.zshrc
#
# Choices (otherwise asked, or defaulted with --yes):
#   --with-eza --no-eza  --with-zoxide --no-zoxide  --with-fzf --no-fzf
#   --no-tools           skip all three
#   --nerd-font --no-nerd-font   install a Nerd Font for eza's icons if none found
#   --chsh --no-chsh             make zsh your login shell
#   --import-fish --no-import-fish   bring over fish history/abbreviations/paths
#   --no-sudo            never use sudo: tools go to ~/.local/bin instead
#   --prefix DIR         install location (default ~/.local/share/fsh)

FSH_VERSION=1.0.1

# Plugin versions this release is tested with.
PLUGINS="zsh-users/zsh-syntax-highlighting@0.8.0
zsh-users/zsh-autosuggestions@v0.7.1
zsh-users/zsh-history-substring-search@v1.1.0
zsh-users/zsh-completions@0.36.0"

# ── output ────────────────────────────────────────────────────────────────
if [ -t 1 ]; then
  B=$(printf '\033[1m') D=$(printf '\033[2m') R=$(printf '\033[0m')
  G=$(printf '\033[32m') Y=$(printf '\033[33m') RE=$(printf '\033[31m') C=$(printf '\033[36m')
else
  B= D= R= G= Y= RE= C=
fi
step() { printf '%s==>%s %s%s%s\n' "$C" "$R" "$B" "$*" "$R"; }
ok()   { printf '  %s✓%s %s\n' "$G" "$R" "$*"; }
note() { printf '  %s%s%s\n' "$D" "$*" "$R"; }
warn() { printf '  %s!%s %s\n' "$Y" "$R" "$*" >&2; }
die()  { printf '%serror:%s %s\n' "$RE" "$R" "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# ask "question" default(y|n) → 0 for yes. Reads the terminal even when piped.
ask() {
  if [ "$YES" = 1 ] || ! { [ -t 0 ] || [ -r /dev/tty ]; }; then [ "$2" = y ]; return; fi
  if [ "$2" = y ]; then hint='[Y/n]'; else hint='[y/N]'; fi
  printf '%s?%s %s %s ' "$Y" "$R" "$1" "$hint"
  read -r reply </dev/tty || reply=
  case $reply in
    [Yy]*) return 0 ;;
    [Nn]*) return 1 ;;
    *) [ "$2" = y ] ;;
  esac
}

# ── options ───────────────────────────────────────────────────────────────
YES=0 MODE=install NOSUDO=0
WANT_EZA= WANT_ZOXIDE= WANT_FZF= WANT_FONT= WANT_CHSH= WANT_IMPORT=
PREFIX=${XDG_DATA_HOME:-$HOME/.local/share}/fsh
while [ $# -gt 0 ]; do
  case $1 in
    -y|--yes) YES=1 ;;
    --update) MODE=update YES=1 ;;
    --uninstall) MODE=uninstall ;;
    --with-eza) WANT_EZA=1 ;;       --no-eza) WANT_EZA=0 ;;
    --with-zoxide) WANT_ZOXIDE=1 ;; --no-zoxide) WANT_ZOXIDE=0 ;;
    --with-fzf) WANT_FZF=1 ;;       --no-fzf) WANT_FZF=0 ;;
    --no-tools) WANT_EZA=0 WANT_ZOXIDE=0 WANT_FZF=0 ;;
    --nerd-font) WANT_FONT=1 ;;     --no-nerd-font) WANT_FONT=0 ;;
    --chsh) WANT_CHSH=1 ;;          --no-chsh) WANT_CHSH=0 ;;
    --import-fish) WANT_IMPORT=1 ;; --no-import-fish) WANT_IMPORT=0 ;;
    --no-sudo) NOSUDO=1 ;;
    --prefix) [ $# -ge 2 ] || die "--prefix needs a directory"; PREFIX=$2; shift ;;
    --prefix=*) PREFIX=${1#*=} ;;
    -h|--help) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
  shift
done

SRC=$(cd "$(dirname "$0")" && pwd -P) || die "can't find the installer's directory"
CONFIG_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/fsh
STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/fsh
BIN_DIR=$HOME/.local/bin
ZDOT=${ZDOTDIR:-$HOME}
STAMP=$(date +%Y%m%d-%H%M%S)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/fsh-install.XXXXXX") || die "can't create a temporary directory"
trap 'rm -rf "$TMP"' EXIT INT TERM

# ── platform ──────────────────────────────────────────────────────────────
OS=$(uname -s)
case $(uname -m) in
  x86_64|amd64) ARCH=x86_64 ;;
  aarch64|arm64) ARCH=aarch64 ;;
  armv7*|armv6*) ARCH=armv7 ;;
  *) ARCH=$(uname -m) ;;
esac

PM=
for p in brew apt-get dnf yum pacman zypper apk xbps-install emerge pkg nix-env; do
  if have "$p"; then PM=$p; break; fi
done
[ "$OS" = Darwin ] && ! have brew && PM=

SUDO=
if [ "$(id -u)" != 0 ] && [ "$PM" != brew ] && [ "$PM" != nix-env ]; then
  if [ "$NOSUDO" = 1 ]; then SUDO=none
  elif have sudo; then SUDO=sudo
  elif have doas; then SUDO=doas
  else SUDO=none
  fi
fi

# pm_install PACKAGE — install with the system package manager.
pm_install() {
  [ -n "$PM" ] && [ "$SUDO" != none ] || return 1
  case $PM in
    brew)         brew install "$1" ;;
    apt-get)      $SUDO apt-get install -y "$1" || { $SUDO apt-get update && $SUDO apt-get install -y "$1"; } ;;
    dnf|yum)      $SUDO "$PM" install -y "$1" ;;
    pacman)       $SUDO pacman -S --needed --noconfirm "$1" ;;
    zypper)       $SUDO zypper --non-interactive install "$1" ;;
    apk)          $SUDO apk add "$1" ;;
    xbps-install) $SUDO xbps-install -y "$1" ;;
    emerge)       $SUDO emerge --noreplace "$1" ;;
    pkg)          $SUDO pkg install -y "$1" ;;
    nix-env)      nix-env -iA "nixpkgs.$1" ;;
    *) return 1 ;;
  esac
}

fetch() {  # URL FILE
  if have curl; then curl -fsSL --retry 2 -o "$2" "$1"
  elif have wget; then wget -q -O "$2" "$1"
  else return 1
  fi
}

# gh_release REPO REGEX DEST_DIR — fetch the newest release asset whose
# file name matches REGEX into DEST_DIR, unpacked.
gh_release() {
  fetch "https://api.github.com/repos/$1/releases/latest" "$TMP/release.json" || return 1
  url=$(grep -o '"browser_download_url": *"[^"]*"' "$TMP/release.json" |
        sed 's/.*"\(https[^"]*\)"/\1/' | grep -E "$2" | head -n 1)
  [ -n "$url" ] || return 1
  rm -rf "$3" && mkdir -p "$3"
  fetch "$url" "$3/asset" || return 1
  case $url in
    *.zip) have unzip && unzip -q -o "$3/asset" -d "$3" ;;
    *.tar.xz) tar -xJf "$3/asset" -C "$3" ;;
    *) tar -xzf "$3/asset" -C "$3" ;;
  esac
}

# ── uninstall ─────────────────────────────────────────────────────────────
if [ "$MODE" = uninstall ]; then
  step "Uninstalling fsh"
  if [ -f "$ZDOT/.zshrc" ] && grep -q 'fsh.zsh' "$ZDOT/.zshrc"; then
    latest=$(ls -1t "$ZDOT"/.zshrc.pre-fsh* 2>/dev/null | head -n 1)
    if [ -n "$latest" ]; then
      mv -f "$latest" "$ZDOT/.zshrc" && ok "restored $latest → ~/.zshrc"
    else
      mv -f "$ZDOT/.zshrc" "$ZDOT/.zshrc.fsh-removed-$STAMP" && ok "moved fsh's ~/.zshrc aside"
    fi
  fi
  case $PREFIX in
    */fsh) [ -d "$PREFIX" ] && rm -rf "$PREFIX" && ok "removed $PREFIX" ;;
    *) warn "not removing $PREFIX (doesn't look like an fsh directory)" ;;
  esac
  note "Kept your settings ($CONFIG_DIR) and history ($STATE_DIR)."
  note "Tools you installed (eza, zoxide, fzf) were left in place."
  login=$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7)
  case $login in */zsh) note "zsh is still your login shell; switch back with: chsh -s \$(command -v bash)" ;; esac
  exit 0
fi

printf '\n%sfsh%s %s — fish-style zsh\n\n' "$B" "$R" "$FSH_VERSION"

# ── 1. zsh ────────────────────────────────────────────────────────────────
step "Checking for zsh"
zsh_ok() { have zsh && zsh -fc 'autoload -Uz is-at-least && is-at-least 5.8' 2>/dev/null; }
if ! zsh_ok; then
  if have zsh; then warn "zsh $(zsh --version | cut -d' ' -f2) is too old (5.8 or newer needed)"; fi
  if [ -n "$PM" ] && [ "$SUDO" != none ] && ask "Install zsh with $PM?" y; then
    pm_install zsh || die "installing zsh failed — install it yourself, then re-run this script"
  else
    die "fsh needs zsh 5.8 or newer. Install it (e.g. '${PM:-your package manager} install zsh') and re-run."
  fi
fi
ZSH_BIN=$(command -v zsh)
ok "$($ZSH_BIN --version)"

# ── 2. fsh itself ─────────────────────────────────────────────────────────
step "Installing fsh to $PREFIX"
mkdir -p "$PREFIX" "$CONFIG_DIR" "$STATE_DIR" || die "can't create $PREFIX"
if [ "$SRC" != "$(cd "$PREFIX" && pwd -P)" ]; then
  for item in fsh.zsh lib functions templates install.sh README.md LICENSE; do
    [ -e "$SRC/$item" ] || continue
    rm -rf "$PREFIX/$item.new"
    cp -R "$SRC/$item" "$PREFIX/$item.new" && rm -rf "$PREFIX/$item" && mv "$PREFIX/$item.new" "$PREFIX/$item" ||
      die "copying $item failed"
  done
  # Stale bytecode from a previous version must not shadow the new files.
  rm -f "$PREFIX"/*.zwc "$PREFIX"/lib/*.zwc "$CONFIG_DIR"/*.zwc
  printf '%s\n' "$SRC" > "$PREFIX/.source"
fi
ok "fsh $FSH_VERSION"

# ── 3. plugins ────────────────────────────────────────────────────────────
step "Fetching plugins"
mkdir -p "$PREFIX/plugins"
printf '%s\n' "$PLUGINS" | while IFS=@ read -r repo tag; do
  name=${repo#*/} dest=$PREFIX/plugins/${repo#*/}
  if [ -f "$dest/.fsh-version" ] && [ "$(cat "$dest/.fsh-version")" = "$tag" ]; then
    ok "$name $tag (already there)"; continue
  fi
  rm -rf "$TMP/$name"
  if have git && git -c advice.detachedHead=false clone -q --depth 1 --branch "$tag" \
      "https://github.com/$repo.git" "$TMP/$name" 2>/dev/null; then
    rm -rf "$TMP/$name/.git"
  else
    mkdir -p "$TMP/$name" && fetch "https://github.com/$repo/archive/refs/tags/$tag.tar.gz" "$TMP/$name.tgz" &&
      tar -xzf "$TMP/$name.tgz" -C "$TMP/$name" --strip-components=1 ||
      { warn "couldn't download $name — fsh works without it; re-run later to retry"; continue; }
  fi
  # tests and demo data aren't needed at runtime (zsh-syntax-highlighting ships hundreds)
  rm -rf "$TMP/$name/tests" "$TMP/$name/spec" "$TMP/$name/images" "$TMP/$name"/highlighters/*/test-data
  printf '%s\n' "$tag" > "$TMP/$name/.fsh-version"
  rm -rf "$dest" && mv "$TMP/$name" "$dest" && ok "$name $tag"
done

# ── 4. optional tools ─────────────────────────────────────────────────────
# Each is installed with the package manager when possible, otherwise as a
# prebuilt binary from its GitHub releases into ~/.local/bin (no root needed).
TOOLS=
install_tool() {  # name repo asset-regex
  if have "$1"; then ok "$1 already installed"; return 0; fi
  if [ -n "$PM" ] && [ "$SUDO" != none ]; then
    note "installing $1 with ${SUDO:+$SUDO }$PM …"
    if pm_install "$1" >"$TMP/$1.log" 2>&1 && have "$1"; then ok "$1 installed with $PM"; return 0; fi
  fi
  note "$1: not available from ${PM:-a package manager}; trying a release binary"
  if gh_release "$2" "$3" "$TMP/$1"; then
    bin=$(find "$TMP/$1" -type f -name "$1" | head -n 1)
    if [ -n "$bin" ]; then
      mkdir -p "$BIN_DIR" && cp "$bin" "$BIN_DIR/$1" && chmod 755 "$BIN_DIR/$1" &&
        { ok "$1 installed to $BIN_DIR"; return 0; }
    fi
  fi
  warn "couldn't install $1 — install it yourself later; fsh picks it up automatically"
  return 1
}

if [ "$OS" = Darwin ]; then
  ZOX_RX="$ARCH-apple-darwin\\.tar\\.gz$" FZF_RX="darwin_$( [ "$ARCH" = x86_64 ] && echo amd64 || echo arm64 )\\.(tar\\.gz|zip)$" EZA_RX='^$'
else
  case $ARCH in x86_64) FA=amd64 ;; aarch64) FA=arm64 ;; *) FA=$ARCH ;; esac
  ZOX_RX="$ARCH-unknown-linux-musl(eabihf)?\\.tar\\.gz$"
  EZA_RX="eza_$ARCH-unknown-linux-(gnu|musl)\\.tar\\.gz$"
  [ "$ARCH" = armv7 ] && EZA_RX='eza_arm-unknown-linux-gnueabihf\.tar\.gz$'
  FZF_RX="linux_$FA\\.tar\\.gz$"
fi

if [ "$MODE" = install ]; then
  step "Optional tools"
  pick() {  # var tool description
    eval "cur=\${$1}"
    if [ -n "$cur" ]; then [ "$cur" = 1 ]; return; fi
    if have "$2"; then ask "Use $2 ($3)? It's already installed." y
    elif [ -n "$PM" ] && [ "$SUDO" != none ]; then ask "Install $2 ($3) with ${SUDO:+$SUDO }$PM?" y
    else ask "Install $2 ($3) to ~/.local/bin?" y; fi
  }
  if pick WANT_EZA eza "ls with icons and colours: ls → eza --icons"; then
    install_tool eza eza-community/eza "$EZA_RX" && TOOLS="$TOOLS eza"
  fi
  if pick WANT_ZOXIDE zoxide "a cd that learns: cd → zoxide, 'cd proj' jumps to your project"; then
    install_tool zoxide ajeetdsouza/zoxide "$ZOX_RX" && TOOLS="$TOOLS zoxide"
  fi
  if pick WANT_FZF fzf "fuzzy Ctrl+R history search"; then
    install_tool fzf junegunn/fzf "$FZF_RX" && TOOLS="$TOOLS fzf"
  fi
  TOOLS=${TOOLS# }

  # eza's icons need a Nerd Font in the terminal.
  case " $TOOLS " in *" eza "*)
    if have fc-list && ! fc-list : family 2>/dev/null | grep -qiE 'nerd|( |^)NF( |,|$)'; then
      warn "no Nerd Font found, so eza's icons would show up as boxes"
      want=$WANT_FONT
      [ -z "$want" ] && { ask "Download and install the JetBrainsMono Nerd Font (just for you, no sudo)?" y && want=1; }
      if [ "$want" = 1 ]; then
        fontdir=$HOME/.local/share/fonts/JetBrainsMonoNerdFont
        [ "$OS" = Darwin ] && fontdir=$HOME/Library/Fonts/JetBrainsMonoNerdFont
        if fetch https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz "$TMP/font.tar.xz" &&
            mkdir -p "$fontdir" && tar -xJf "$TMP/font.tar.xz" -C "$fontdir"; then
          have fc-cache && fc-cache -f "$fontdir" >/dev/null 2>&1
          ok "installed — now pick 'JetBrainsMono Nerd Font' in your terminal's settings"
        else
          warn "font download failed; get one from https://www.nerdfonts.com"
        fi
      fi
    fi ;;
  esac
fi

# ── 5. dotfiles ───────────────────────────────────────────────────────────
step "Configuring"
if [ ! -f "$CONFIG_DIR/config.zsh" ]; then
  sed "s|@TOOLS@|${TOOLS:-eza zoxide fzf}|" "$PREFIX/templates/config.zsh" > "$CONFIG_DIR/config.zsh"
  [ -z "$TOOLS" ] && sed -i.bak 's/^fsh_use /# fsh_use /' "$CONFIG_DIR/config.zsh" && rm -f "$CONFIG_DIR/config.zsh.bak"
  ok "created ~/.config/fsh/config.zsh (your settings live here)"
else
  ok "kept your ~/.config/fsh/config.zsh"
  for t in $TOOLS; do
    grep -Eq "^[^#]*fsh_use.*(^| )$t( |\$)" "$CONFIG_DIR/config.zsh" ||
      note "to enable $t, add to config.zsh:  fsh_use $t"
  done
fi

if [ -f "$ZDOT/.zshrc" ] && grep -q 'fsh.zsh' "$ZDOT/.zshrc"; then
  ok "~/.zshrc already loads fsh"
else
  if [ -e "$ZDOT/.zshrc" ]; then
    backup=$ZDOT/.zshrc.pre-fsh
    [ -e "$backup" ] && backup=$backup-$STAMP
    mv "$ZDOT/.zshrc" "$backup" && ok "backed up your old ~/.zshrc to ${backup#"$HOME"/}"
    note "(copy anything you still want from it into ~/.config/fsh/config.zsh)"
  fi
  sed "s|@PREFIX@|$PREFIX|" "$PREFIX/templates/zshrc" > "$ZDOT/.zshrc"
  ok "wrote ~/.zshrc"
fi

# Debian/Ubuntu's global zshrc runs a slow, redundant compinit.
if [ -r /etc/zsh/zshrc ] && grep -q '^[^#]*compinit' /etc/zsh/zshrc &&
    ! grep -qs 'skip_global_compinit' "$ZDOT/.zshenv"; then
  printf '%s\n' '# skip the system-wide compinit; fsh runs a faster one' 'skip_global_compinit=1' >> "$ZDOT/.zshenv"
  ok "~/.zshenv: skip the system's slow compinit"
fi

# zsh login shells read ~/.zprofile, not ~/.profile; keep ~/.profile working.
if [ -f "$HOME/.profile" ] && [ ! -e "$ZDOT/.zprofile" ]; then
  printf '%s\n' '# Load ~/.profile (written for sh) so login shells keep its settings.' \
    "[[ -r ~/.profile ]] && emulate sh -c '. ~/.profile'" > "$ZDOT/.zprofile"
  ok "~/.zprofile: load your ~/.profile"
fi

# A release binary went to ~/.local/bin: make sure it's on PATH.
if [ -d "$BIN_DIR" ] && ! printf '%s' ":$PATH:" | grep -q ":$BIN_DIR:"; then
  grep -qs " $BIN_DIR\$" "$CONFIG_DIR/paths" || printf 'p %s\n' "$BIN_DIR" >> "$CONFIG_DIR/paths"
  ok "added ~/.local/bin to PATH"
fi

# ── 6. bytecode ───────────────────────────────────────────────────────────
step "Compiling for fast startup"
# shellcheck disable=SC2016
"$ZSH_BIN" -fc '
  setopt extendedglob nullglob
  for f in $1/fsh.zsh $1/lib/*.zsh $1/plugins/*/*.zsh $1/plugins/*/highlighters/*/*.zsh; do
    zcompile -R -- $f
  done
  zcompile -Uz -- $1/functions.zwc $1/functions/*(.)
' fsh "$PREFIX" && ok "done"
# Build the completion index now, so the first shell doesn't have to.
"$ZSH_BIN" -i -c '__fsh_compinit' </dev/null >/dev/null 2>&1 && ok "completion index built"

# ── 7. fish → fsh ─────────────────────────────────────────────────────────
if [ "$MODE" = install ] && have fish; then
  fish_data=${XDG_DATA_HOME:-$HOME/.local/share}/fish
  has_fish_stuff=0
  [ -s "$fish_data/fish_history" ] && has_fish_stuff=1
  [ -n "$(fish -c 'abbr --list; alias; printf "%s\n" $fish_user_paths' 2>/dev/null)" ] && has_fish_stuff=1
  if [ "$has_fish_stuff" = 1 ]; then
    step "Your fish setup"
    want=$WANT_IMPORT
    [ -z "$want" ] && { ask "Import your fish history, abbreviations, aliases and paths?" y && want=1; }
    [ "$want" = 1 ] && "$ZSH_BIN" -i -c 'fsh import-fish' </dev/null 2>&1 | sed 's/^/  /'
  fi
fi

# ── 8. login shell ────────────────────────────────────────────────────────
if [ "$MODE" = install ]; then
  login=$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7)
  [ -z "$login" ] && [ "$OS" = Darwin ] && login=$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | cut -d' ' -f2)
  case $login in
    */zsh) ok "zsh is already your login shell" ;;
    *)
      step "Login shell"
      want=$WANT_CHSH
      [ -z "$want" ] && { ask "Make zsh your login shell (instead of ${login:-your current one})?" y && want=1; }
      if [ "$want" = 1 ]; then
        if ! grep -qx "$ZSH_BIN" /etc/shells 2>/dev/null; then
          if [ "$SUDO" != none ]; then
            printf '%s\n' "$ZSH_BIN" | $SUDO tee -a /etc/shells >/dev/null
          else
            warn "$ZSH_BIN isn't listed in /etc/shells; ask an admin to add it"
          fi
        fi
        if have chsh && chsh -s "$ZSH_BIN"; then ok "login shell is now $ZSH_BIN (applies to new logins)"
        elif [ "$SUDO" != none ] && have usermod && $SUDO usermod -s "$ZSH_BIN" "$(id -un)"; then ok "login shell is now $ZSH_BIN"
        else warn "couldn't change it — run: chsh -s $ZSH_BIN"; fi
      else
        note "skipped — start fsh any time by running: zsh"
      fi ;;
  esac
fi

# ── done ──────────────────────────────────────────────────────────────────
printf '\n%sAll set.%s ' "$G$B" "$R"
if [ "$MODE" = update ]; then
  printf 'Updated to fsh %s. Run %sfsh reload%s in open shells.\n\n' "$FSH_VERSION" "$B" "$R"
  exit 0
fi
printf 'Start it now with:  %sexec zsh%s\n\n' "$B" "$R"
cat <<EOF
  ${B}Try:${R}  type a few letters of an old command and press → to accept the grey suggestion
        ↑ searches history for what you've typed · Tab opens the completion menu
        abbr -a gco git checkout   then type ${B}gco${R} and a space
        Alt+← / Alt+→ on an empty line walk back and forth through directories
        Alt+S adds sudo · Alt+E opens the line in \$EDITOR · Alt+H shows the man page

  ${B}Settings:${R} fsh config   ${B}Help:${R} fsh help   ${B}Speed:${R} fsh times
EOF
