#!/usr/bin/env bash
# Link this repo's config files into the home folder, then offer the optional
# part: Claude and Codex settings.
#
# Anything already sitting where a link goes is backed up under
# ~/.dotfiles-backup at the same path, never deleted. Running it again is safe:
# links that are already correct are left alone.

set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
expected="$HOME/repos/dotfiles"

# .zshrc refers to ~/repos/dotfiles by path, so the repo has to live there.
if [ "$repo" != "$expected" ]; then
  echo "This repo is at $repo, but .zshrc expects it at $expected." >&2
  echo "Move it there and run this again." >&2
  exit 1
fi

# Backups go outside the original folder on purpose: one left in
# ~/.claude/skills would load as a second copy of the skill.
back_up() {
  local path="$1"
  local backup="$HOME/.dotfiles-backup/${path#"$HOME"/}"

  # A later backup of the same path gets the next free number, so earlier ones
  # are kept.
  if [ -e "$backup" ] || [ -L "$backup" ]; then
    local n=2
    while [ -e "$backup.$n" ] || [ -L "$backup.$n" ]; do
      n=$((n + 1))
    done
    backup="$backup.$n"
  fi
  mkdir -p "$(dirname "$backup")"
  mv "$path" "$backup"
  echo "backup  $path -> $backup"
}

link() {
  local from="$repo/$1" to="$2"

  # Already the same file: linked directly, or reached through a parent folder
  # that is itself a link into this repo. Backing it up would move the repo's
  # own file.
  if [ "$to" -ef "$from" ]; then
    echo "ok      $to"
    return
  fi

  if [ -e "$to" ] || [ -L "$to" ]; then
    back_up "$to"
  fi

  mkdir -p "$(dirname "$to")"
  ln -s "$from" "$to"
  echo "linked  $to"
}

# For files that get edited in place after install (settings.json by Claude Code
# itself): they are copied, not linked, so those edits stay out of the repo.
copy_once() {
  local from="$repo/$1" to="$2"

  if [ "$to" -ef "$from" ]; then
    echo "warning $to is a link to this repo's copy, so edits to it change the repo" >&2
    return
  fi

  # A link that points nowhere is in the way too: -e does not see it, and cp
  # would write through it to wherever it points.
  if [ -L "$to" ] && [ ! -e "$to" ]; then
    back_up "$to"
  elif [ -e "$to" ]; then
    echo "kept    $to (already there, not updated)"
    return
  fi

  mkdir -p "$(dirname "$to")"
  cp "$from" "$to"
  echo "copied  $to"
}

# The answer defaults to no, and so does running without a terminal.
confirm() {
  local answer=""
  if [ -t 0 ]; then
    read -r -p "$1 [y/N] " answer || true
  fi
  case "$answer" in
    y | Y | yes | Yes | YES) return 0 ;;
    *) return 1 ;;
  esac
}

link .zshrc            "$HOME/.zshrc"
link .gitconfig        "$HOME/.gitconfig"
link .gitignore_global "$HOME/.gitignore_global"
link nvim              "$HOME/.config/nvim"
link cmux              "$HOME/.config/cmux"
link ghostty           "$HOME/.config/ghostty"
# Kept in mise-global/, not mise/: mise treats a mise/config.toml in the folder
# you are in as that folder's own config, and refuses to run until it is trusted.
copy_once mise-global/config.toml "$HOME/.config/mise/config.toml"
# Makes pnpm refuse package versions published less than seven days ago.
copy_once pnpm/rc "$HOME/Library/Preferences/pnpm/rc"

if confirm "Also install Claude and Codex settings?"; then
  # Hooks and skills are linked one by one, so others already in those folders
  # stay where they are.
  for hook in "$repo"/claude/hooks/*; do
    name="$(basename "$hook")"
    link "claude/hooks/$name" "$HOME/.claude/hooks/$name"
  done
  for skill in "$repo"/claude/skills/*/; do
    name="$(basename "$skill")"
    link "claude/skills/$name" "$HOME/.claude/skills/$name"
  done
  copy_once claude/CLAUDE.md     "$HOME/.claude/CLAUDE.md"
  copy_once claude/settings.json "$HOME/.claude/settings.json"
else
  echo "skipped Claude and Codex settings"
fi
