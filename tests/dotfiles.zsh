#!/bin/zsh
#
# Tests for install.sh and the git helpers in oh-my-zsh-custom/git_aliases.zsh.
#
# Nothing here touches the real home folder or a real repository: install.sh
# runs on a copy of this repo inside a temporary home folder, and the git
# helpers run in throwaway repositories with their own git config.
#
# Usage: tests/dotfiles.zsh

set -u

repo="${0:A:h:h}"
work=$(mktemp -d) || exit 2
[[ -n "$work" && -d "$work" ]] || exit 2
trap 'rm -rf "$work"' EXIT
trap 'exit 130' INT TERM

# Run from a git hook, these would point every git command below at the
# repository the hook belongs to.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_PREFIX \
      GIT_CONFIG_COUNT
export GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name "Test" && git config --global user.email "test@example.com"
git config --global init.defaultBranch main

# The file sets up tab completion, which a script does not have.
compdef() { }
source "$repo/oh-my-zsh-custom/git_aliases.zsh"

home="$work/home"
copy="$home/repos/dotfiles"

# A home folder holding nothing but a copy of this repo, where install.sh
# expects it.
fresh_home() {
    rm -rf "$home"
    mkdir -p "$home/repos"
    cp -R "$repo" "$copy"
    rm -rf "$copy/.git"
}

# Runs install.sh with no terminal, so every question is answered no. Leaves its
# output in $out and its exit status in $st.
run_install() {
    out=$(HOME="$home" bash "$copy/install.sh" < /dev/null 2>&1)
    st=$?
}

# new_repo <name>: a repository under $work with one commit, and the shell in it.
new_repo() {
    git init -q "$work/$1" && cd "$work/$1" || return 1
    print one > file && print -l top 2 3 4 5 6 7 8 9 bottom > notes \
        && git add file notes && git commit -q -m first
}

exits_with() { (( st == $1 )) }
prints() { [[ "$out" == *"$1"* ]] }
does_not_print() { [[ "$out" != *"$1"* ]] }

# check <what is expected> <condition ...>
check() {
    local what=$1
    shift
    "$@" && return 0
    print -r -- "      expected: $what"
    print -r -- "$out" | sed 's/^/      | /'
    failed_this=1
}

# --- install.sh --------------------------------------------------------------

test_a_first_install_links_the_config_and_copies_the_settings_meant_to_stay_local() {
    fresh_home
    run_install
    check "exit 0" exits_with 0
    check ".zshrc linked to the repo's" [ "$home/.zshrc" -ef "$copy/.zshrc" ]
    check "the nvim folder linked to the repo's" [ "$home/.config/nvim" -ef "$copy/nvim" ]
    check "the mise settings copied, not linked" [ -f "$home/.config/mise/config.toml" -a ! -L "$home/.config/mise/config.toml" ]
    check "pnpm told to wait seven days for new versions" grep -qx 'minimum-release-age=10080' "$home/Library/Preferences/pnpm/rc"
    check "no Claude settings without a yes" [ ! -e "$home/.claude" ]
}

test_installing_a_second_time_changes_nothing() {
    fresh_home
    run_install
    run_install
    check "exit 0" exits_with 0
    check "nothing linked" does_not_print "linked "
    check "nothing copied" does_not_print "copied "
    check "nothing backed up" does_not_print "backup "
}

test_a_file_already_in_the_way_is_moved_to_the_backup_folder() {
    fresh_home
    print 'mine' > "$home/.gitconfig"
    run_install
    check "exit 0" exits_with 0
    check "the old file kept in the backup folder" grep -qx mine "$home/.dotfiles-backup/.gitconfig"
    check ".gitconfig linked to the repo's" [ "$home/.gitconfig" -ef "$copy/.gitconfig" ]
}

test_a_broken_link_where_a_copied_file_goes_is_replaced_by_the_copy() {
    fresh_home
    mkdir -p "$home/.config/mise"
    ln -s "$home/nowhere" "$home/.config/mise/config.toml"
    run_install
    check "exit 0" exits_with 0
    check "a real file in its place" [ -f "$home/.config/mise/config.toml" -a ! -L "$home/.config/mise/config.toml" ]
    check "the broken link kept in the backup folder" [ -L "$home/.dotfiles-backup/.config/mise/config.toml" ]
}

# --- git helpers -------------------------------------------------------------

test_gwtr_refuses_a_name_that_matches_more_than_one_worktree() {
    new_repo wt-main
    git worktree add -q ../project-auth-experiment -b experiment
    git worktree add -q ../project-auth -b auth
    out=$(gwtr auth --force 2>&1)
    st=$?
    check "a failure status" exits_with 1
    check "the longer name listed" prints "$work/project-auth-experiment"
    check "the shorter name listed" eval '[[ "$out" == *"$work/project-auth"$'"'"'\n'"'"'* || "$out" == *"$work/project-auth" ]]'
    check "the first one still there" [ -d "$work/project-auth-experiment" ]
    check "the second one still there" [ -d "$work/project-auth" ]
}

test_gwtr_removes_the_worktree_whose_folder_has_exactly_that_name() {
    new_repo wt-exact
    git worktree add -q ../exact-auth-experiment -b experiment
    git worktree add -q ../exact-auth -b auth
    out=$(gwtr exact-auth 2>&1)
    check "the named one removed" [ ! -d "$work/exact-auth" ]
    check "the longer-named one still there" [ -d "$work/exact-auth-experiment" ]
}

# A clone with one older stash, whose origin has since changed the top of notes.
clone_with_an_older_stash() {
    new_repo "$1-origin"
    git clone -q "$work/$1-origin" "$work/$1" && cd "$work/$1" || return 1
    print older >> file && git stash -q
    older_stash=$(git rev-parse refs/stash)
    ( cd "$work/$1-origin" && sed -i '' 's/^top$/top from upstream/' notes && git commit -q -am second )
}

pulled_the_new_commit() { [[ "$(git log -1 --format=%s)" == second ]] }
older_stash_untouched() { [[ "$(git stash list | wc -l | tr -d ' ')" == 1 && "$(git rev-parse refs/stash)" == "$older_stash" ]] }

test_gspsp_with_nothing_to_stash_leaves_an_older_stash_alone() {
    clone_with_an_older_stash clean
    out=$(gspsp 2>&1)
    check "the new commit pulled" pulled_the_new_commit
    check "the older stash untouched" older_stash_untouched
    check "the working tree still clean" git diff --quiet
}

test_gspsp_brings_local_changes_back_after_a_pull_that_touches_the_same_file() {
    # git refuses this pull while the file has local changes, so they have to
    # be stashed first.
    clone_with_an_older_stash dirty
    sed -i '' 's/^bottom$/bottom, edited here/' notes
    out=$(gspsp 2>&1)
    check "the new commit pulled" pulled_the_new_commit
    check "the upstream change in the file" grep -qx 'top from upstream' notes
    check "the local change back in place" grep -qx 'bottom, edited here' notes
    check "the older stash untouched" older_stash_untouched
}

test_gspsp_leaves_an_older_stash_alone_when_only_untracked_files_are_new() {
    clone_with_an_older_stash untracked
    print scratch > untracked-file
    out=$(gspsp 2>&1)
    check "the new commit pulled" pulled_the_new_commit
    check "the older stash untouched" older_stash_untouched
    check "the untracked file still there" [ -f untracked-file ]
}

test_gspsp_pops_its_own_stash_when_another_one_is_made_during_the_pull() {
    # Stashes are shared between worktrees. The hook stands in for another
    # worktree stashing while this one is pulling.
    clone_with_an_older_stash racing
    print '#!/bin/sh\necho from-elsewhere >> file && git stash -q' > .git/hooks/post-merge
    chmod +x .git/hooks/post-merge
    sed -i '' 's/^bottom$/bottom, edited here/' notes
    out=$(gspsp 2>&1)
    check "the local change back in place" grep -qx 'bottom, edited here' notes
    check "the other stash not applied here" eval '! grep -q from-elsewhere file'
    check "the other stash and the older one both kept" [ "$(git stash list | wc -l | tr -d ' ')" = 2 ]
}

test_gspsp_says_the_changes_are_still_stashed_when_the_pull_fails() {
    clone_with_an_older_stash diverged
    print local > local-file && git add local-file && git commit -q -m local
    sed -i '' 's/^bottom$/bottom, edited here/' notes
    out=$(gspsp 2>&1)
    check "a line saying where the changes are" prints "still in the stash"
    check "the changes kept in a stash" [ "$(git stash list | wc -l | tr -d ' ')" = 2 ]
}

test_gspsp_leaves_an_older_stash_alone_when_only_a_submodule_has_changes() {
    # git reports the tree as changed, but has nothing of its own to stash.
    new_repo sub-source
    new_repo withsub-origin
    git -c protocol.file.allow=always submodule --quiet add "$work/sub-source" sub && git commit -q -m "add sub"
    git -c protocol.file.allow=always clone -q --recurse-submodules "$work/withsub-origin" "$work/withsub" 2>/dev/null
    cd "$work/withsub" || return 1
    print older >> file && git stash -q
    older_stash=$(git rev-parse refs/stash)
    ( cd "$work/withsub-origin" && print upstream > upstream-file && git add upstream-file && git commit -q -m second )
    print changed >> sub/file
    check "the submodule really has a change" eval '[[ -n "$(git status --porcelain sub)" ]]'
    out=$(gspsp 2>&1)
    check "the new commit pulled" pulled_the_new_commit
    check "the older stash untouched" older_stash_untouched
}

test_gcmsg_keeps_a_long_url_in_one_piece() {
    new_repo msg
    print two >> file && git add file
    url="https://example.com/a/very/long/path/that-goes-on/and-on/and-on/well-past-fifty-characters"
    out=$(print -r -- "fix: shorten the path"$'\n\n'"See $url" | gcmsg 2>&1)
    check "the commit made" [ "$(git log -1 --format=%s)" = "fix: shorten the path" ]
    check "the URL unbroken in the message" eval 'git log -1 --format=%B | grep -qF "$url"'
}

# -----------------------------------------------------------------------------

failures=0
for t in ${(ok)functions[(I)test_*]}; do
    failed_this=0
    out=""
    # A test that gives up during its setup counts as failed.
    $t || failed_this=1
    cd "$work"
    if (( failed_this )); then
        print -r -- "FAIL  $t"
        (( failures++ ))
    else
        print -r -- "ok    $t"
    fi
done

print
if (( failures > 0 )); then
    print -r -- "$failures test(s) failed"
    exit 1
fi
print -r -- "all tests passed"
