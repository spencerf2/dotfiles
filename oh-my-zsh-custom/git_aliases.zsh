# Git aliases

alias gc="git checkout"
alias gcl="git checkout -"
alias gbr="git branch --sort=-committerdate"
alias ga="git add"
alias gaa="git add -A"
alias gs="git status"
alias gp="git pull"
alias gb="git branch"
alias gbprior="git rev-parse --abbrev-ref @{-1}"
alias gbd="gb -d"
alias gdc="git diff --cached"
# Stash, pull, pop. The pop only happens if the stash saved something. When it
# saves nothing (a clean tree, or changes only in untracked files or a
# submodule), the newest stash is an older, unrelated one.
unalias gspsp 2>/dev/null
gspsp() {
    local before mine
    local -a stashes
    before=$(git rev-parse -q --verify refs/stash)
    git stash || return
    mine=$(git rev-parse -q --verify refs/stash)
    if [[ "$mine" == "$before" ]]; then
        git pull
        return
    fi
    if ! git pull; then
        echo "gspsp: the pull failed, so your changes are still in the stash (git stash list)."
        return 1
    fi
    # Stashes are shared between worktrees, so by now the newest one may be
    # somebody else's. Pop the one made above, wherever it is in the list.
    stashes=( ${(f)"$(git stash list --format=%H)"} )
    git stash pop "stash@{$(( ${stashes[(Ie)$mine]} - 1 ))}"
}

# Git functions

unalias gcmsg 2>/dev/null
gcmsg() {
  # Piped stdin lets automation commit without touching the clipboard.
  local message_input
  if [ -t 0 ]; then
    message_input=$(pbpaste)
  else
    message_input=$(cat)
  fi

  local formatted
  formatted=$(printf '%s' "$message_input" | /usr/bin/python3 -c "
import sys, textwrap
text = sys.stdin.read().rstrip('\n')
paragraphs = []
current = []
for line in text.split('\n'):
    s = line.lstrip()
    if not s:
        if current:
            paragraphs.append(current)
            current = []
        paragraphs.append([''])
    elif s.startswith('- ') or s.startswith('* '):
        if current:
            paragraphs.append(current)
        current = [s]
    else:
        current.append(s)
if current:
    paragraphs.append(current)
result = []
first = True
for para in paragraphs:
    if para == ['']:
        result.append('')
        continue
    joined = ' '.join(para)
    if first:
        result.append(joined)
        first = False
        continue
    if joined.startswith('* ') or joined.startswith('- '):
        result.append(textwrap.fill(joined, width=50, subsequent_indent='  ',
                                    break_long_words=False, break_on_hyphens=False))
    else:
        result.append(textwrap.fill(joined, width=50,
                                    break_long_words=False, break_on_hyphens=False))
print('\n'.join(result))
")

  if [ -z "$formatted" ]; then
    echo "No commit message (clipboard or piped stdin is empty)."
    return 1
  fi

  echo "--- Commit message ---"
  echo "$formatted"
  echo "----------------------"

  git commit -m "$formatted"
}

function gbpto() {
    git push -u origin $(git branch --show-current)
}

function gbdprior() {
    gbd $(gbprior)
}

# Helper function for git worktree add with proper argument parsing
_git_worktree_add_helper() {
    local worktree_path="$1"
    shift

    # Parse args to insert path in correct position
    # git worktree add [-b <new-branch>] <path> [<commit-ish>]
    if [ "$1" = "-b" ]; then
        local new_branch="$2"
        local base_branch="$3"
        if [ -n "$base_branch" ]; then
            git worktree add -b "$new_branch" "$worktree_path" "$base_branch" || {
                echo "❌ Failed to create worktree: $worktree_path with new branch '$new_branch' from '$base_branch'"
                return 1
            }
            echo "📍 New branch '$new_branch' based on '$base_branch'"
        else
            git worktree add -b "$new_branch" "$worktree_path" || {
                echo "❌ Failed to create worktree: $worktree_path with new branch '$new_branch'"
                return 1
            }
            echo "📍 New branch '$new_branch' based on current HEAD"
        fi
    else
        local existing_branch="$1"
        git worktree add "$worktree_path" "$existing_branch" || {
            echo "❌ Failed to create worktree: $worktree_path from existing branch '$existing_branch'"
            return 1
        }
    fi
}

# Override oh-my-zsh git plugin's `gwta` alias so we can redefine as a function.
unalias gwta 2>/dev/null

# Generic worktree add — creates ../<repo-name>-<worktree-name>
gwta() {
    if [ $# -lt 2 ]; then
        echo "Usage:"
        echo "  gwta <worktree-name> <existing-branch>"
        echo "  gwta <worktree-name> -b <new-branch> [base-branch]"
        echo ""
        echo "Creates worktree at ../<repo-name>-<worktree-name>"
        return 1
    fi

    # Use the main worktree's name (first in `git worktree list`) so gwta works
    # the same from the main trunk or a linked worktree.
    local repo_name=$(basename "$(git worktree list --porcelain | sed -n 's/^worktree //p' | head -1)")
    local worktree_name="$1"
    local worktree_path="../${repo_name}-${worktree_name}"
    shift

    _git_worktree_add_helper "$worktree_path" "$@" || return 1
    cd "$worktree_path"

    # Link shared paths from the source repo, resolving through any existing
    # symlink so the new worktree points directly at the canonical target —
    # chains don't break if an intermediate worktree is later removed.
    for name in .sfs .env tmp; do
        local src="../${repo_name}/${name}"
        if [ -e "$src" ]; then
            local canonical=$(readlink -f "$src")
            ln -s "$canonical" "$name"
            echo "🔗 Linked ${name} → $canonical"
        fi
    done

    ln -s "$HOME/repos/dotfiles/claude/engineering-flow.md" CLAUDE.local.md
    echo "🔗 Linked CLAUDE.local.md → claude/engineering-flow.md"

    # Run an optional per-repo setup hook (e.g. _gwta_post_my_repo) so
    # repo-specific symlinks/installs live with that repo's aliases. Runs from
    # inside the new worktree.
    local hook="_gwta_post_${repo_name//-/_}"
    if typeset -f "$hook" >/dev/null; then
        "$hook"
    fi
}

# Git worktree remove with smart lookup and tab completion
gwtr() {
    if [ $# -eq 0 ]; then
        echo "Available worktrees:"
        git worktree list
        echo ""
        echo "Usage: gwtr <worktree-name-or-path> [flags]"
        return 0
    fi

    local target="$1"
    shift  # Remove first argument, leaving any flags

    # If it's not a path (doesn't contain /), try to find it by name
    if [[ ! "$target" =~ "/" ]]; then
        # Look for worktree paths containing this name. A folder with exactly
        # this name wins; otherwise more than one match is refused, because with
        # --force a wrong guess deletes uncommitted work.
        local -a matches exact
        matches=( ${(f)"$(git worktree list --porcelain | sed -n 's/^worktree //p' | grep -F -- "$target")"} )
        exact=( ${(M)matches:#*/$target} )
        (( ${#exact[@]} == 1 )) && matches=( "${exact[@]}" )
        if (( ${#matches[@]} > 1 )); then
            echo "More than one worktree matches '$target':"
            print -l -- "  ${^matches[@]}"
            return 1
        elif (( ${#matches[@]} == 1 )); then
            echo "🔍 Found worktree: ${matches[1]}"
            target="${matches[1]}"
        fi
    fi

    # Remove the worktree with any additional flags passed
    git worktree remove "$target" "$@" && echo "✅ Removed worktree: $target"
}

# Tab completion for gwtr
_gwtr_completion() {
    local -a worktrees
    # Get all worktree paths except the main one (skip first line)
    worktrees=(${(f)"$(git worktree list --porcelain 2>/dev/null | grep "^worktree " | awk '{print $2}' | tail -n +2)"})

    # Extract just the directory names
    local -a names
    for wt in $worktrees; do
        names+=($(basename "$wt"))
    done

    _describe 'worktree' names
}

compdef _gwtr_completion gwtr

## Checkout the first existing branch from a list, then pull
function _gco_first() {
  git fetch --all
  for branch in "$@"; do
    if git rev-parse --verify "$branch" >/dev/null 2>&1; then
      git checkout "$branch" && git pull
      return
    fi
  done
  echo "None of these branches found: $*"
}
unalias gcm 2>/dev/null
unalias gcd 2>/dev/null
alias gcm='_gco_first master main'
alias gcd='_gco_first develop staging'
