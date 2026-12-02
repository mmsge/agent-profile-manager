# shellcheck shell=bash
# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck disable=SC2317  # every case is invoked indirectly by run_case
#
# tidy: finding repositories under a folder, sorting their worktrees and
# branches into finished and left alone, and only ever deleting the first
# pile, and only when asked.

# tidy_git_env: commits that work on a runner with no git identity, and that
# never read the runner's own git configuration.
tidy_git_env() {
    GIT_AUTHOR_NAME=t; GIT_AUTHOR_EMAIL=t@example.invalid
    GIT_COMMITTER_NAME=t; GIT_COMMITTER_EMAIL=t@example.invalid
    GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL GIT_CONFIG_NOSYSTEM
}

# tidy_commit <dir> <file>: one commit adding a file, quietly.
tidy_commit() {
    (cd "$1" && printf '%s\n' "$2" > "$2" && git add "$2" && git commit -q -m "$2")
}

# tidy_fixture: a fresh HOME with a tree of repositories in it.
#
#   $HOME/w/cust/app           main, with origin set up and pushed
#     claude/merged            merged into main, no worktree        -> goes
#     claude/squash            squash-merged, clean worktree        -> goes
#     claude/rebased           rebase-merged, no worktree           -> goes
#     claude/gone              its worktree folder was deleted      -> record pruned, branch goes
#     claude/wip               worktree with an uncommitted file    -> stays
#     claude/idea              one commit nowhere else              -> stays
#     claude/locked            merged, but its worktree is locked   -> stays
#   $HOME/w/other              a repository with nothing to tidy
#   $HOME/w/odd                a repository with no default branch  -> skipped
tidy_fixture() {
    HOME=$(new_home); export HOME
    tidy_git_env
    T="$HOME/w"
    mkdir -p "$T/cust"
    git init -q --bare "$HOME/remote.git"
    git init -q "$T/cust/app"
    A="$T/cust/app"
    (
        cd "$A" || exit 1
        git checkout -q -b main
        tidy_commit . a
        git remote add origin "$HOME/remote.git"
        git push -q -u origin main 2>/dev/null
        git remote set-head origin main

        git checkout -q -b claude/merged; tidy_commit . b
        git checkout -q main; git merge -q --no-ff claude/merged -m merge

        git worktree add -q .claude/worktrees/squash -b claude/squash 2>/dev/null
        tidy_commit .claude/worktrees/squash c
        tidy_commit .claude/worktrees/squash c2
        git merge -q --squash claude/squash >/dev/null; git commit -q -m squash

        # Forked one commit back, so the copy on main is a new commit
        # rather than the same one fast-forwarded.
        git checkout -q -b claude/rebased main~1; tidy_commit . r; tidy_commit . r2
        git checkout -q main; git cherry-pick main~1..claude/rebased >/dev/null 2>&1

        git worktree add -q ../app-wip -b claude/wip 2>/dev/null
        printf 'x\n' > ../app-wip/uncommitted

        git checkout -q -b claude/idea; tidy_commit . i; git checkout -q main

        git worktree add -q ../app-locked -b claude/locked 2>/dev/null
        git worktree lock ../app-locked

        git worktree add -q ../app-gone -b claude/gone 2>/dev/null
        rm -rf ../app-gone

        git push -q origin main 2>/dev/null
    ) || fail "the fixture could not be built"

    git init -q "$T/other"
    (cd "$T/other" && git checkout -q -b main && tidy_commit . x)
    git init -q "$T/odd"
    (cd "$T/odd" && git checkout -q -b develop && tidy_commit . y)
}

# tidy_in <dir> [args...]: the tool from a folder.
tidy_in() {
    _ti_dir="$1"; shift
    (cd "$_ti_dir" && "$AP" tidy "$@")
}

branches_of() {
    git -C "$1" for-each-ref --format='%(refname:short)' refs/heads | tr '\n' ' '
}

# ---------------------------------------------------------------------------
# The plan
# ---------------------------------------------------------------------------

case_tidy_without_yes_changes_nothing() {
    tidy_fixture
    before=$(branches_of "$A")
    out=$(tidy_in "$T" 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Nothing was changed" || return
    assert_equals "$before" "$(branches_of "$A")" || return
    [ -d "$A/.claude/worktrees/squash" ] || fail "a dry run removed a worktree"
}

case_tidy_finds_repositories_below_the_folder() {
    tidy_fixture
    out=$(tidy_in "$T" 2>&1)
    assert_contains "$out" "cust/app  (default branch main)" || return
    assert_contains "$out" "1 other repository had nothing to tidy"
}

case_tidy_sorts_merged_squashed_and_rebased_as_finished() {
    tidy_fixture
    out=$(tidy_in "$T" 2>&1)
    assert_contains "$out" "delete     branch claude/merged, merged" || return
    assert_contains "$out" "remove     worktree .claude/worktrees/squash (claude/squash), squash-merged" || return
    assert_contains "$out" "delete     branch claude/rebased, rebase-merged" || return
    assert_contains "$out" "prune      1 stale worktree record" || return
    assert_contains "$out" "delete     branch claude/gone, merged"
}

case_tidy_leaves_unfinished_work_alone_with_commands() {
    tidy_fixture
    out=$(tidy_in "$T" 2>&1)
    assert_contains "$out" "worktree ../app-wip (claude/wip): 1 uncommitted change" || return
    assert_contains "$out" "branch claude/idea: 1 commit not on main, never pushed" || return
    assert_contains "$out" "worktree ../app-locked (claude/locked): locked" || return
    assert_contains "$out" "discard: git -C ~/w/cust/app branch -D claude/idea" || return
    assert_contains "$out" "worktree unlock ~/w/cust/app-locked" || return
    assert_contains "$out" "3 items left alone"
}

case_tidy_names_a_repository_it_skips() {
    tidy_fixture
    out=$(tidy_in "$T" 2>&1)
    assert_contains "$out" "skipped: no default branch found" || return
    assert_contains "$out" "1 repository skipped"
}

case_tidy_never_offers_the_default_branch() {
    tidy_fixture
    out=$(tidy_in "$T" 2>&1)
    assert_not_contains "$out" "branch main," || return
    assert_not_contains "$out" "branch main:"
}

case_tidy_depth_limits_the_search() {
    tidy_fixture
    out=$(tidy_in "$T" --depth 0 2>&1)
    assert_contains "$out" "No git repositories" || return
    out=$(tidy_in "$T" --depth 1 2>&1)
    assert_not_contains "$out" "cust/app" || return
    out=$(tidy_in "$T" --depth 2 2>&1)
    assert_contains "$out" "cust/app"
}

case_tidy_from_inside_a_repository_finds_it() {
    tidy_fixture
    mkdir -p "$A/src/deep"
    out=$(tidy_in "$A/src/deep" 2>&1)
    assert_contains "$out" "claude/merged"
}

case_tidy_leaves_the_worktree_you_are_in() {
    tidy_fixture
    git -C "$A" worktree add -q "$T/cust/app-here" -b claude/here 2>/dev/null
    out=$(tidy_in "$T/cust/app-here" 2>&1)
    assert_contains "$out" "you are in it" || return
    assert_not_contains "$out" "remove     worktree ../app-here"
}

case_tidy_refuses_bad_arguments() {
    tidy_fixture
    out=$(tidy_in "$T" --depth x 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "--depth takes a whole number" || return
    out=$(tidy_in "$T" --bogus 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    out=$(tidy_in "$T" "$T/nope" 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "no such folder"
}

case_tidy_interactive_needs_a_terminal() {
    tidy_fixture
    out=$(tidy_in "$T" --interactive </dev/null 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "needs a terminal"
}

case_tidy_fetch_sees_a_merge_made_on_the_remote() {
    tidy_fixture
    # The branch is pushed and merged elsewhere; this clone has not heard yet.
    (cd "$A" && git checkout -q -b claude/remote && tidy_commit . rm \
        && git push -q origin claude/remote 2>/dev/null && git checkout -q main) || return
    git clone -q "$HOME/remote.git" "$HOME/elsewhere" 2>/dev/null
    (cd "$HOME/elsewhere" && git merge -q --no-ff origin/claude/remote -m merge \
        && git push -q origin main 2>/dev/null) || return
    out=$(tidy_in "$T" 2>&1)
    assert_contains "$out" "branch claude/remote: 1 commit not on main" || return
    out=$(tidy_in "$T" --fetch 2>&1)
    assert_contains "$out" "delete     branch claude/remote, merged" || return
    assert_contains "$out" "tidy --fetch --yes"
}

case_tidy_shortens_paths_when_home_is_a_symlink() {
    # On a Mac TMPDIR, and so a fixture HOME, sits under /var, which is a
    # symlink to /private/var. git reports the physical path; the reader
    # still expects ~/.
    tidy_fixture
    _real="$HOME"
    _link="$(dirname "$_real")/link-$(basename "$_real")"
    ln -s "$_real" "$_link"
    out=$(cd "$_link/w" && HOME="$_link" "$AP" tidy 2>&1)
    rm -f "$_link"
    # shellcheck disable=SC2088  # the literal text the tool prints
    assert_contains "$out" "~/w/cust/app  (default branch main)" || return
    assert_contains "$out" "discard: git -C ~/w/cust/app branch -D claude/idea" || return
    assert_not_contains "$out" "$_real"
}

# ---------------------------------------------------------------------------
# Doing it
# ---------------------------------------------------------------------------

case_tidy_yes_removes_only_what_is_finished() {
    tidy_fixture
    out=$(tidy_in "$T" --yes 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Tidied 1 worktree, 3 branches, 1 stale record" || return
    assert_equals "claude/idea claude/locked claude/wip main " "$(branches_of "$A")" || return
    [ ! -d "$A/.claude/worktrees/squash" ] || fail "the finished worktree is still there"
    [ -f "$T/cust/app-wip/uncommitted" ] || fail "an uncommitted file was lost"
    [ -z "$(git -C "$A" worktree prune --dry-run -v 2>&1)" ] || fail "a stale record is still there"
}

case_tidy_yes_twice_has_nothing_more_to_do() {
    tidy_fixture
    tidy_in "$T" --yes >/dev/null 2>&1
    out=$(tidy_in "$T" 2>&1)
    assert_not_contains "$out" "Finished, and safe to remove" || return
    assert_contains "$out" "3 items left alone"
}

case_tidy_interactive_asks_about_each_leftover() {
    tidy_fixture
    # Do the finished ones, delete the first leftover (the locked worktree,
    # since git lists worktrees by path), keep the second, stop.
    out=$(cd "$T" && printf 'y\n2\n1\n3\n' | AGENT_PROFILE_ASSUME_TTY=1 "$AP" tidy --interactive 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Going through the 3 items left alone" || return
    assert_contains "$out" "Undo: git -C" || return
    # Leftovers are listed worktrees first, in the order git lists them.
    assert_equals "claude/idea claude/wip main " "$(branches_of "$A")" || return
    [ ! -d "$T/cust/app-locked" ] || fail "the worktree chosen for deletion is still there"
    [ -f "$T/cust/app-wip/uncommitted" ] || fail "the worktree chosen to keep lost a file"
}

case_tidy_interactive_return_keeps() {
    tidy_fixture
    out=$(cd "$T" && printf 'n\n\n\n\n' | AGENT_PROFILE_ASSUME_TTY=1 "$AP" tidy --interactive 2>&1)
    assert_contains "$out" "Kept." || return
    assert_contains "$(branches_of "$A")" "claude/merged" || return
    assert_contains "$(branches_of "$A")" "claude/wip"
}

# ---------------------------------------------------------------------------
# The surface
# ---------------------------------------------------------------------------

case_tidy_is_in_help_and_completion() {
    HOME=$(new_home); export HOME
    assert_contains "$("$AP" help 2>&1)" "tidy [PATH] [--depth N]" || return
    assert_contains "$("$AP" completion bash 2>&1)" "--interactive" || return
    assert_contains "$("$AP" completion zsh 2>&1)" "'tidy:" || return
    assert_contains "$("$AP" completion fish 2>&1)" "-a tidy "
}

run_case "tidy without --yes changes nothing"            case_tidy_without_yes_changes_nothing
run_case "tidy finds repositories below the folder"      case_tidy_finds_repositories_below_the_folder
run_case "tidy: merged, squashed, rebased are finished"  case_tidy_sorts_merged_squashed_and_rebased_as_finished
run_case "tidy leaves unfinished work, with commands"    case_tidy_leaves_unfinished_work_alone_with_commands
run_case "tidy names a repository it skips"              case_tidy_names_a_repository_it_skips
run_case "tidy never offers the default branch"          case_tidy_never_offers_the_default_branch
run_case "tidy --depth limits the search"                case_tidy_depth_limits_the_search
run_case "tidy from inside a repository finds it"        case_tidy_from_inside_a_repository_finds_it
run_case "tidy leaves the worktree you are in"           case_tidy_leaves_the_worktree_you_are_in
run_case "tidy refuses bad arguments"                    case_tidy_refuses_bad_arguments
run_case "tidy --interactive needs a terminal"           case_tidy_interactive_needs_a_terminal
run_case "tidy --fetch sees a merge made on the remote"  case_tidy_fetch_sees_a_merge_made_on_the_remote
run_case "tidy shortens paths when HOME is a symlink"    case_tidy_shortens_paths_when_home_is_a_symlink
run_case "tidy --yes removes only what is finished"      case_tidy_yes_removes_only_what_is_finished
run_case "tidy --yes twice has nothing more to do"       case_tidy_yes_twice_has_nothing_more_to_do
run_case "tidy --interactive asks about each leftover"   case_tidy_interactive_asks_about_each_leftover
run_case "tidy --interactive: Return keeps"              case_tidy_interactive_return_keeps
run_case "tidy is in help and every completion"          case_tidy_is_in_help_and_completion
