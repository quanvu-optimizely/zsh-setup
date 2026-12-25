#!/usr/bin/env bash
# Rebuild this zsh setup: Oh My Zsh + theme "cloud" + plugins.
# Usage: ./install.sh            pinned to the captured versions
#        LATEST=1 ./install.sh   newest versions
# Safe to re-run: existing clones are left alone, changed dotfiles are backed up.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/files"
OMZ="$HOME/.oh-my-zsh"
STAMP="$(date +%Y%m%d-%H%M%S)"

for cmd in git zsh; do
  command -v "$cmd" >/dev/null || { echo "Missing '$cmd' (macOS: xcode-select --install)"; exit 1; }
done

clone() { # url dir commit
  if [ -e "$2" ]; then echo "skip (exists): $2"; return; fi
  git clone --quiet "$1" "$2"
  [ -n "${LATEST:-}" ] || git -C "$2" reset --quiet --hard "$3"
  git -C "$2" submodule update --quiet --init --recursive
  echo "installed: $2"
}

install_file() { # source target
  mkdir -p "$(dirname "$2")"
  if [ -f "$2" ]; then
    cmp -s "$1" "$2" && { echo "unchanged: $2"; return; }
    cp -p "$2" "$2.backup-$STAMP"
    echo "backed up: $2.backup-$STAMP"
  fi
  cp "$1" "$2"
  echo "wrote: $2"
}

clone https://github.com/ohmyzsh/ohmyzsh.git "$OMZ" d7e1ad2ea36ab84fd724c60b0dde4241c6ed8d1d
clone https://github.com/zsh-users/zsh-autosuggestions "$OMZ/custom/plugins/zsh-autosuggestions" 85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5
clone https://github.com/olets/zsh-abbr.git "$OMZ/custom/plugins/zsh-abbr" 889f4772c12b9dbe4965bbd56f2572af0a28fa3b
clone https://github.com/zsh-users/zsh-syntax-highlighting.git "$OMZ/custom/plugins/zsh-syntax-highlighting" e6683f20e5c38d3e5447f45845d04ddda75d0f23

install_file "$SRC/plugin-git.plugin.zsh" "$OMZ/custom/plugins/plugin-git/plugin-git.plugin.zsh"
for f in zshrc zshenv zprofile; do
  install_file "$SRC/$f" "$HOME/.$f"
done

case "${SHELL:-}" in
  */zsh) ;;
  *) echo "Setting zsh as default shell"; chsh -s "$(command -v zsh)" ;;
esac

echo "Done. Put your tokens in ~/.zshenv.local, then run: exec zsh"
