# shellcheck shell=bash
# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck disable=SC2317  # every case is invoked indirectly by run_case
# shellcheck disable=SC2016  # the guard scripts are literal text for bash -c
#
# .agpin: the profile named by the directory, how it is found, when it is
# trusted, and every command that acts on it.

# agpin_fixture: a fresh HOME with two profiles and a tree to stand in.
#   $HOME/w/a       brygga, written and trusted by here
#   $HOME/w/a/x/y   a directory deep under it
#   $HOME/w/b       nothing
agpin_fixture() {
    HOME=$(new_home); export HOME
    "$AP" new brygga >/dev/null 2>&1
    "$AP" new torg >/dev/null 2>&1
    mkdir -p "$HOME/w/a/x/y" "$HOME/w/b"
    (cd "$HOME/w/a" && "$AP" dir create brygga >/dev/null 2>&1)
}

# in_dir <dir> <command...>: run from a directory without moving the suite.
in_dir() {
    (cd "$1" && shift && "$@")
}

# ap_in <dir> [args...]: the tool, unpinned, from a directory.
ap_in() {
    _ai_dir="$1"; shift
    (cd "$_ai_dir" && env -u CLAUDE_CONFIG_DIR -u AGENT_PROFILE_AUTOPIN -u AGENT_PROFILE_AUTOPIN_VARS "$AP" "$@")
}

# with_guard_in <dir> <script>: a shell with the guard installed and a stand-in
# agent that reports its pin, from a directory.
with_guard_in() {
    mkdir -p "$HOME/gbin"
    printf '#!/bin/sh\necho "agent ran: CCD=${CLAUDE_CONFIG_DIR:-unset} $*"\n' > "$HOME/gbin/claude"
    chmod +x "$HOME/gbin/claude"
    (cd "$1" && env -u CLAUDE_CONFIG_DIR PATH="$HOME/gbin:$PATH" \
        "${BASH:-/bin/bash}" -c "eval \"\$($AP guard)\"; $2" 2>&1)
}

# ---------------------------------------------------------------------------
# Writing and the format
# ---------------------------------------------------------------------------

case_here_writes_the_profile_name() {
    agpin_fixture
    assert_equals "profile: brygga
include-subfolders: yes" "$(grep -v '^#' "$HOME/w/a/.agpin")"
}

case_here_refuses_an_unknown_profile() {
    agpin_fixture
    out=$(ap_in "$HOME/w/b" dir create nobody 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "no such profile 'nobody'" || return
    [ ! -e "$HOME/w/b/.agpin" ] || fail "a file was written for an unknown profile"
}

case_here_refuses_to_overwrite_without_force() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" dir create torg 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "already exists naming brygga" || return
    assert_contains "$out" "--force" || return
    ap_in "$HOME/w/a" dir create torg --force >/dev/null 2>&1
    assert_equals "torg" "$(ap_in "$HOME/w/a/x" dir name 2>&1)"
}

case_here_writes_every_setting() {
    agpin_fixture
    ap_in "$HOME/w/b" dir create torg --no-subfolders --only-in api --only-in web/ --only-valid-here >/dev/null 2>&1
    body=$(grep -v '^#' "$HOME/w/b/.agpin")
    assert_equals "profile: torg
include-subfolders: no
only-in: api
only-in: web
only-valid-at: $HOME/w/b" "$body"
}

case_here_rejects_an_only_path_that_climbs_out() {
    agpin_fixture
    for p in ../x /abs a/../../b ..; do
        out=$(ap_in "$HOME/w/b" dir create torg --only-in "$p" 2>&1); status=$?
        assert_status 1 "$status" "--only-in $p: $out" || return
    done
}

case_comments_and_blank_lines_are_ignored() {
    agpin_fixture
    printf '\n# the client\n  profile:   brygga   # trailing comment\n\ninclude-subfolders: yes\n' > "$HOME/w/b/.agpin"
    "$AP" dir trust "$HOME/w/b" >/dev/null 2>&1
    assert_equals "brygga" "$(ap_in "$HOME/w/b" dir name 2>&1)"
}

case_an_unknown_setting_makes_the_file_unusable() {
    # A misspelt key must not quietly become the default and widen the
    # file's reach.
    agpin_fixture
    printf 'profile: brygga\ninclude-subfolder: no\n' > "$HOME/w/b/.agpin"
    out=$(ap_in "$HOME/w/b" dir show 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "unknown key 'include-subfolder'" || return
    out=$("$AP" dir trust "$HOME/w/b" 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "was not trusted"
}

case_a_line_without_a_colon_is_refused() {
    agpin_fixture
    printf 'profile brygga\n' > "$HOME/w/b/.agpin"
    out=$(ap_in "$HOME/w/b" dir show 2>&1)
    assert_contains "$out" "line 1: expected 'key: value', found 'profile brygga'"
}

case_a_file_without_a_profile_is_refused() {
    agpin_fixture
    printf 'include-subfolders: no\n' > "$HOME/w/b/.agpin"
    out=$(ap_in "$HOME/w/b" dir show 2>&1)
    assert_contains "$out" "it has no 'profile:' line"
}

case_include_subfolders_takes_yes_or_no() {
    agpin_fixture
    printf 'profile: brygga\ninclude-subfolders: maybe\n' > "$HOME/w/b/.agpin"
    out=$(ap_in "$HOME/w/b" dir show 2>&1)
    assert_contains "$out" "include-subfolders is yes or no, not 'maybe'"
}

case_a_hash_inside_a_value_is_not_a_comment() {
    agpin_fixture
    mkdir -p "$HOME/w/c#1/sub"
    printf 'profile: torg\nonly-in: sub # the only one\nonly-valid-at: %s\n' "$HOME/w/c#1" > "$HOME/w/c#1/.agpin"
    "$AP" dir trust "$HOME/w/c#1" >/dev/null 2>&1
    assert_equals "torg" "$(ap_in "$HOME/w/c#1/sub" dir name 2>&1)"
}

case_here_remove_deletes_and_forgets() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" dir delete 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    [ ! -e "$HOME/w/a/.agpin" ] || { fail "the file is still there"; return; }
    if grep -q "/w/a/.agpin" "$HOME/.config/agent-profiles/trusted-agpin" 2>/dev/null; then
        fail "the trust entry was kept"
    fi
}

# ---------------------------------------------------------------------------
# Lookup
# ---------------------------------------------------------------------------

case_lookup_finds_the_file_in_a_parent() {
    agpin_fixture
    assert_equals "brygga" "$(ap_in "$HOME/w/a/x/y" dir name 2>&1)"
}

case_lookup_never_looks_into_children() {
    agpin_fixture
    out=$(ap_in "$HOME/w" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_equals "" "$out"
}

case_the_nearest_file_wins() {
    agpin_fixture
    (cd "$HOME/w/a/x" && "$AP" dir create torg >/dev/null 2>&1)
    assert_equals "torg" "$(ap_in "$HOME/w/a/x/y" dir name 2>&1)" || return
    assert_equals "brygga" "$(ap_in "$HOME/w/a" dir name 2>&1)"
}

case_no_subfolders_covers_its_folder_alone() {
    agpin_fixture
    (cd "$HOME/w/a/x" && "$AP" dir create torg --no-subfolders >/dev/null 2>&1)
    assert_equals "torg" "$(ap_in "$HOME/w/a/x" dir name 2>&1)" || return
    # Under it, the file is passed over and the parent's speaks instead.
    assert_equals "brygga" "$(ap_in "$HOME/w/a/x/y" dir name 2>&1)" || return
    out=$(ap_in "$HOME/w/a/x/y" dir show 2>&1)
    assert_contains "$out" "Passed over on the way up" || return
    assert_contains "$out" "it does not include subfolders, and this is one"
}

case_only_in_limits_the_file_to_subfolders() {
    agpin_fixture
    mkdir -p "$HOME/w/b/api/v1" "$HOME/w/b/web"
    (cd "$HOME/w/b" && "$AP" dir create torg --only-in api >/dev/null 2>&1)
    assert_equals "torg" "$(ap_in "$HOME/w/b/api/v1" dir name 2>&1)" || return
    out=$(ap_in "$HOME/w/b/web" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    # Its own directory is not one of the paths named.
    out=$(ap_in "$HOME/w/b" dir show 2>&1)
    assert_contains "$out" "it is only for api, and this is none of them"
}

case_only_in_without_subfolders_is_exact() {
    agpin_fixture
    mkdir -p "$HOME/w/b/api/v1"
    (cd "$HOME/w/b" && "$AP" dir create torg --only-in api --no-subfolders >/dev/null 2>&1)
    assert_equals "torg" "$(ap_in "$HOME/w/b/api" dir name 2>&1)" || return
    out=$(ap_in "$HOME/w/b/api/v1" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out"
}

case_only_valid_at_makes_a_copy_elsewhere_inert() {
    agpin_fixture
    (cd "$HOME/w/b" && "$AP" dir create torg --only-valid-here >/dev/null 2>&1)
    assert_equals "torg" "$(ap_in "$HOME/w/b" dir name 2>&1)" || return
    mkdir -p "$HOME/w/c"
    cp "$HOME/w/b/.agpin" "$HOME/w/c/.agpin"
    out=$("$AP" dir trust "$HOME/w/c" 2>&1)
    assert_contains "$out" "ignored all the same" || return
    out=$(ap_in "$HOME/w/c" dir show 2>&1)
    assert_contains "$out" "it is only valid at $HOME/w/b"
}

case_a_symlinked_path_finds_the_same_file() {
    agpin_fixture
    ln -s "$HOME/w/a" "$HOME/link"
    assert_equals "brygga" "$(ap_in "$HOME/link/x" dir name 2>&1)"
}

case_paths_are_shown_as_the_shell_names_them() {
    # On a Mac the temporary directory is under /var, a symlink to
    # /private/var. A message naming the resolved path would name a
    # directory the reader never typed.
    agpin_fixture
    ln -s "$HOME/w/a" "$HOME/link"
    out=$(cd "$HOME/link/x" && env -u CLAUDE_CONFIG_DIR AGENT_PROFILE_DRY_RUN=1 "$AP" run 2>&1 >/dev/null)
    assert_contains "$out" "Using brygga, from $HOME/link/.agpin"
}

# ---------------------------------------------------------------------------
# Trust
# ---------------------------------------------------------------------------

case_an_untrusted_file_is_not_used() {
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/.agpin"
    out=$(ap_in "$HOME/w/b" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "is not trusted" || return
    assert_contains "$out" "dir trust '$HOME/w/b'"
}

case_an_untrusted_file_does_not_let_a_parent_speak() {
    # Falling through to the parent's file would pin to an account the
    # nearer file did not name.
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/a/x/.agpin"
    out=$(ap_in "$HOME/w/a/x/y" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_not_contains "$out" "brygga"
}

case_trust_makes_it_count() {
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/.agpin"
    out=$(in_dir "$HOME/w/b" "$AP" dir trust 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "  | profile: torg" || return
    assert_equals "torg" "$(ap_in "$HOME/w/b" dir name 2>&1)"
}

case_trust_with_no_path_finds_the_nearest_file_above() {
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/.agpin"
    mkdir -p "$HOME/w/b/deep"
    in_dir "$HOME/w/b/deep" "$AP" dir trust >/dev/null 2>&1
    assert_equals "torg" "$(ap_in "$HOME/w/b/deep" dir name 2>&1)"
}

case_any_edit_needs_trust_again() {
    agpin_fixture
    printf '# a comment\n' >> "$HOME/w/a/.agpin"
    out=$(ap_in "$HOME/w/a" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "changed after it was trusted"
}

case_trust_twice_says_nothing_to_do() {
    agpin_fixture
    out=$("$AP" dir trust "$HOME/w/a" 2>&1)
    assert_contains "$out" "Already trusted"
}

case_untrust_stops_it_counting() {
    agpin_fixture
    out=$("$AP" dir untrust "$HOME/w/a" 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    out=$(ap_in "$HOME/w/a" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "not trusted"
}

case_trust_refuses_a_file_with_another_name() {
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/notes"
    out=$("$AP" dir trust "$HOME/w/b/notes" 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "files named .agpin"
}

case_the_trust_list_lives_outside_every_root() {
    agpin_fixture
    [ -f "$HOME/.config/agent-profiles/trusted-agpin" ] || { fail "no trust list beside the registry"; return; }
    if grep -rq "w/a/.agpin" "$HOME/.claude-brygga" "$HOME/.claude-torg" 2>/dev/null; then
        fail "a root mentions the file"
    fi
}

case_the_trust_list_is_not_a_profile() {
    agpin_fixture
    out=$("$AP" list 2>&1)
    assert_not_contains "$out" "trusted-agpin"
}

case_a_trusted_file_naming_a_missing_profile_says_so() {
    agpin_fixture
    printf 'profile: ghost\n' > "$HOME/w/b/.agpin"
    out=$("$AP" dir trust "$HOME/w/b" 2>&1)
    assert_contains "$out" "no profile 'ghost' on this machine yet" || return
    out=$(ap_in "$HOME/w/b" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "does not exist on this machine"
}

# ---------------------------------------------------------------------------
# run, shell, env
# ---------------------------------------------------------------------------

case_run_with_no_name_uses_the_file() {
    agpin_fixture
    out=$(cd "$HOME/w/a/x" && env -u CLAUDE_CONFIG_DIR AGENT_PROFILE_DRY_RUN=1 "$AP" run 2>/dev/null)
    assert_equals "CLAUDE_CONFIG_DIR=$HOME/.claude-brygga claude" "$out"
}

case_run_with_a_flag_first_uses_the_file() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && env -u CLAUDE_CONFIG_DIR AGENT_PROFILE_DRY_RUN=1 "$AP" run -p "hello" 2>/dev/null)
    assert_equals "CLAUDE_CONFIG_DIR=$HOME/.claude-brygga claude -p hello" "$out"
}

case_run_says_where_the_profile_came_from() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && env -u CLAUDE_CONFIG_DIR AGENT_PROFILE_DRY_RUN=1 "$AP" run 2>&1 >/dev/null)
    assert_contains "$out" "Using brygga, from $HOME/w/a/.agpin"
}

case_run_with_a_name_ignores_the_file() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && AGENT_PROFILE_DRY_RUN=1 "$AP" run torg 2>/dev/null)
    assert_equals "CLAUDE_CONFIG_DIR=$HOME/.claude-torg claude" "$out"
}

case_run_with_a_typo_is_still_no_such_profile() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && AGENT_PROFILE_DRY_RUN=1 "$AP" run brgga 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "no such profile 'brgga'"
}

case_run_with_no_name_and_no_file_says_how() {
    agpin_fixture
    out=$(ap_in "$HOME/w/b" run 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "no .agpin covers this directory" || return
    assert_contains "$out" "dir create <profile>"
}

case_run_refuses_when_the_pin_disagrees() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && CLAUDE_CONFIG_DIR="$HOME/.claude-torg" AGENT_PROFILE_DRY_RUN=1 "$AP" run 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "pinned to torg" || return
    assert_contains "$out" "run brygga"
}

case_run_passes_when_the_pin_agrees() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && CLAUDE_CONFIG_DIR="$HOME/.claude-brygga" AGENT_PROFILE_DRY_RUN=1 "$AP" run 2>/dev/null)
    assert_equals "CLAUDE_CONFIG_DIR=$HOME/.claude-brygga claude" "$out"
}

case_shell_with_no_name_uses_the_file() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && env -u CLAUDE_CONFIG_DIR SHELL=/bin/zsh AGENT_PROFILE_DRY_RUN=1 "$AP" shell 2>/dev/null)
    assert_equals "CLAUDE_CONFIG_DIR=$HOME/.claude-brygga /bin/zsh" "$out"
}

case_env_with_no_name_uses_the_file() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a/x" env 2>/dev/null)
    assert_equals "export CLAUDE_CONFIG_DIR='$HOME/.claude-brygga'" "$out"
}

case_env_carries_the_profiles_options() {
    agpin_fixture
    "$AP" teams brygga on >/dev/null 2>&1
    out=$(ap_in "$HOME/w/a" env 2>/dev/null)
    assert_contains "$out" "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1"
}

# ---------------------------------------------------------------------------
# which and the label
# ---------------------------------------------------------------------------

case_which_label_shows_the_files_profile_unpinned() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a/x" which --label 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_equals "brygga" "$out"
}

case_which_label_still_fails_with_no_file() {
    agpin_fixture
    out=$(ap_in "$HOME/w/b" which --label 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_equals "" "$out"
}

case_which_label_ignores_an_untrusted_file() {
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/.agpin"
    out=$(ap_in "$HOME/w/b" which --label 2>/dev/null); status=$?
    assert_status 1 "$status" "$out" || return
    assert_equals "" "$out"
}

case_which_label_pinned_is_the_pin() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && CLAUDE_CONFIG_DIR="$HOME/.claude-torg" "$AP" which --label 2>&1)
    assert_equals "torg" "$out"
}

case_which_unpinned_names_the_file() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" which 2>&1)
    assert_contains "$out" "Not pinned, but this directory uses brygga" || return
    assert_contains "$out" "$HOME/w/a/.agpin"
}

case_which_pinned_reports_a_disagreement() {
    agpin_fixture
    out=$(cd "$HOME/w/a" && CLAUDE_CONFIG_DIR="$HOME/.claude-torg" "$AP" which 2>&1)
    assert_contains "$out" "names brygga, so the guarded claude refuses here"
}

# ---------------------------------------------------------------------------
# guard
# ---------------------------------------------------------------------------

case_guard_pins_from_the_file() {
    agpin_fixture
    out=$(with_guard_in "$HOME/w/a/x" 'claude --version')
    assert_contains "$out" "Pinning to brygga, from the .agpin here." || return
    assert_contains "$out" "agent ran: CCD=$HOME/.claude-brygga --version"
}

case_guard_still_refuses_without_a_file() {
    agpin_fixture
    out=$(with_guard_in "$HOME/w/b" 'claude --version')
    assert_contains "$out" "Refusing to run claude unpinned" || return
    assert_not_contains "$out" "agent ran"
}

case_guard_says_why_an_untrusted_file_is_not_used() {
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/.agpin"
    out=$(with_guard_in "$HOME/w/b" 'claude --version')
    assert_contains "$out" "is not trusted" || return
    assert_contains "$out" "Refusing to run claude unpinned" || return
    assert_not_contains "$out" "agent ran"
}

case_guard_leading_name_beats_the_file() {
    agpin_fixture
    out=$(with_guard_in "$HOME/w/a" 'claude torg')
    assert_contains "$out" "agent ran: CCD=$HOME/.claude-torg"
}

case_guard_refuses_a_pin_the_file_disagrees_with() {
    agpin_fixture
    out=$(with_guard_in "$HOME/w/a" "export CLAUDE_CONFIG_DIR=$HOME/.claude-torg; claude --version")
    assert_contains "$out" "Refusing to run claude: this shell is pinned to torg" || return
    assert_not_contains "$out" "agent ran"
}

case_guard_passes_a_pin_the_file_agrees_with() {
    agpin_fixture
    out=$(with_guard_in "$HOME/w/a" "export CLAUDE_CONFIG_DIR=$HOME/.claude-brygga; claude --version")
    assert_contains "$out" "agent ran: CCD=$HOME/.claude-brygga --version"
}

case_guard_override_still_runs_against_the_file() {
    agpin_fixture
    out=$(with_guard_in "$HOME/w/a" "export CLAUDE_CONFIG_DIR=$HOME/.claude-torg; command claude --version")
    assert_contains "$out" "agent ran: CCD=$HOME/.claude-torg --version"
}

case_fish_guard_consults_the_file() {
    # No fish to run it in, so the shape is pinned instead.
    agpin_fixture
    out=$("$AP" guard --shell fish 2>&1)
    assert_contains "$out" 'set -l _agpin_here (' || return
    assert_contains "$out" 'dir name)' || return
    assert_contains "$out" 'dir check; or return 1'
}

# ---------------------------------------------------------------------------
# autopin
# ---------------------------------------------------------------------------

# autopin_session <script>: bash with the autopin hook installed, starting
# unpinned in $HOME. The script calls _agpin_autopin after each cd, as the
# prompt would.
autopin_session() {
    (cd "$HOME" && env -u CLAUDE_CONFIG_DIR -u AGENT_PROFILE_AUTOPIN -u AGENT_PROFILE_AUTOPIN_VARS \
        "${BASH:-/bin/bash}" -c "eval \"\$($AP autopin --shell bash)\"; $1" 2>&1)
}

case_autopin_pins_on_the_way_in() {
    agpin_fixture
    out=$(autopin_session "cd $HOME/w/a/x; _agpin_autopin; echo \"CCD=\$CLAUDE_CONFIG_DIR\"")
    assert_contains "$out" "Pinned to brygga, from $HOME/w/a/.agpin" || return
    assert_contains "$out" "CCD=$HOME/.claude-brygga"
}

case_autopin_unpins_on_the_way_out() {
    agpin_fixture
    out=$(autopin_session "cd $HOME/w/a; _agpin_autopin; cd $HOME/w/b; _agpin_autopin; echo \"CCD=\${CLAUDE_CONFIG_DIR:-unset} AUTO=\${AGENT_PROFILE_AUTOPIN:-unset}\"")
    assert_contains "$out" "Unpinned: left the directories that pin brygga." || return
    assert_contains "$out" "CCD=unset AUTO=unset"
}

case_autopin_switches_between_files() {
    agpin_fixture
    (cd "$HOME/w/b" && "$AP" dir create torg >/dev/null 2>&1)
    out=$(autopin_session "cd $HOME/w/a; _agpin_autopin; cd $HOME/w/b; _agpin_autopin; echo \"CCD=\$CLAUDE_CONFIG_DIR\"")
    assert_contains "$out" "Pinned to torg" || return
    assert_contains "$out" "CCD=$HOME/.claude-torg"
}

case_autopin_takes_away_the_options_it_set() {
    agpin_fixture
    "$AP" teams brygga on >/dev/null 2>&1
    out=$(autopin_session "cd $HOME/w/a; _agpin_autopin; echo \"T=\${CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS:-unset}\"; cd $HOME/w/b; _agpin_autopin; echo \"T=\${CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS:-unset}\"")
    assert_contains "$out" "T=1" || return
    assert_contains "$out" "T=unset"
}

case_autopin_never_removes_a_pin_it_did_not_make() {
    agpin_fixture
    out=$(autopin_session "eval \"\$($AP env torg)\"; cd $HOME/w/a; _agpin_autopin; cd $HOME/w/b; _agpin_autopin; echo \"CCD=\$CLAUDE_CONFIG_DIR\"")
    assert_contains "$out" "The pin was not made here, so it is left alone" || return
    assert_contains "$out" "CCD=$HOME/.claude-torg"
}

case_autopin_forgets_a_pin_changed_under_it() {
    # Pinned by the hook, then re-pinned by hand: the hand pin is the user's
    # and leaving the directory must not take it away.
    agpin_fixture
    out=$(autopin_session "cd $HOME/w/a; _agpin_autopin; eval \"\$($AP env torg)\"; cd $HOME/w/b; _agpin_autopin; echo \"CCD=\$CLAUDE_CONFIG_DIR\"")
    assert_contains "$out" "CCD=$HOME/.claude-torg"
}

case_autopin_is_quiet_where_nothing_applies() {
    agpin_fixture
    out=$(autopin_session "cd $HOME/w/b; _agpin_autopin; echo done")
    assert_equals "done" "$out"
}

case_autopin_says_why_an_untrusted_file_is_not_used() {
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/.agpin"
    out=$(autopin_session "cd $HOME/w/b; _agpin_autopin; echo \"CCD=\${CLAUDE_CONFIG_DIR:-unset}\"")
    assert_contains "$out" "is not trusted" || return
    assert_contains "$out" "CCD=unset"
}

case_autopin_hook_installs_once() {
    agpin_fixture
    out=$(autopin_session "eval \"\$($AP autopin --shell bash)\"; echo \"PC=\$PROMPT_COMMAND\"")
    assert_contains "$out" "PC=_agpin_autopin" || return
    assert_not_contains "$out" "_agpin_autopin;_agpin_autopin"
}

case_autopin_hook_keeps_the_exit_status() {
    # The bash hook runs from PROMPT_COMMAND, before a prompt that may show $?.
    agpin_fixture
    out=$(autopin_session "false; _agpin_autopin; echo \"rc=\$?\"")
    assert_contains "$out" "rc=1"
}

case_autopin_step_quotes_for_fish() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" autopin --step --shell fish 2>/dev/null)
    assert_contains "$out" "set -gx CLAUDE_CONFIG_DIR '$HOME/.claude-brygga'" || return
    assert_contains "$out" "set -gx AGENT_PROFILE_AUTOPIN 'brygga'"
}

case_autopin_hooks_have_their_shells_shape() {
    agpin_fixture
    assert_contains "$("$AP" autopin --shell zsh 2>&1)" "add-zsh-hook chpwd _agpin_autopin" || return
    assert_contains "$("$AP" autopin --shell fish 2>&1)" "function _agpin_autopin --on-variable PWD"
}

case_shellrc_offers_autopin_commented_out() {
    HOME=$(new_home); export HOME
    out=$(SHELL=/bin/zsh "$AP" shellrc 2>&1)
    assert_contains "$out" '# eval "$('
    assert_contains "$out" 'autopin)"'
}

# ---------------------------------------------------------------------------
# dir set, unset, add, remove, edit
# ---------------------------------------------------------------------------

# agpin_body <file>: the file without its comment lines.
agpin_body() {
    grep -v '^#' "$1"
}

case_dir_set_changes_a_key_from_a_subfolder() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a/x" dir set include-subfolders no 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Changed $HOME/w/a/.agpin: include-subfolders: no." || return
    assert_equals "profile: brygga
include-subfolders: no" "$(agpin_body "$HOME/w/a/.agpin")"
}

case_dir_set_keeps_a_trusted_file_trusted() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" dir set profile torg 2>&1)
    assert_contains "$out" "Still trusted" || return
    assert_equals "torg" "$(ap_in "$HOME/w/a/x" dir name 2>&1)"
}

case_dir_set_leaves_an_untrusted_file_untrusted() {
    # Changing one line of a cloned file is not a review of the rest of it.
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/.agpin"
    out=$(ap_in "$HOME/w/b" dir set include-subfolders no 2>&1)
    assert_contains "$out" "It was not trusted before, so it is still not" || return
    out=$(ap_in "$HOME/w/b" dir name 2>&1); status=$?
    assert_status 1 "$status" "$out"
}

case_dir_set_keeps_comments() {
    agpin_fixture
    printf '# the client\nprofile: brygga   # since May\n# keep this\n' > "$HOME/w/b/.agpin"
    "$AP" dir trust "$HOME/w/b" >/dev/null 2>&1
    ap_in "$HOME/w/b" dir set include-subfolders no >/dev/null 2>&1
    out=$(cat "$HOME/w/b/.agpin")
    assert_contains "$out" "# the client" || return
    assert_contains "$out" "# keep this" || return
    assert_contains "$out" "profile: brygga   # since May" || return
    assert_contains "$out" "include-subfolders: no"
}

case_dir_set_refuses_what_would_break_the_file() {
    agpin_fixture
    before=$(cat "$HOME/w/a/.agpin")
    for args in "profile ghost" "include-subfolders maybe" "only-valid-at relative/path" "colour blue"; do
        # shellcheck disable=SC2086  # two words on purpose
        out=$(ap_in "$HOME/w/a" dir set $args 2>&1); status=$?
        assert_status 1 "$status" "dir set $args: $out" || return
    done
    assert_equals "$before" "$(cat "$HOME/w/a/.agpin")"
}

case_dir_set_only_in_points_at_add() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" dir set only-in x 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "dir add only-in x"
}

case_dir_set_only_valid_at_here_is_the_files_folder() {
    agpin_fixture
    ap_in "$HOME/w/a/x/y" dir set only-valid-at here >/dev/null 2>&1
    assert_contains "$(cat "$HOME/w/a/.agpin")" "only-valid-at: $HOME/w/a"
}

case_dir_set_says_when_nothing_changes() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" dir set include-subfolders yes 2>&1)
    assert_contains "$out" "already says that"
}

case_dir_set_with_no_file_says_how_to_start() {
    agpin_fixture
    out=$(ap_in "$HOME/w/b" dir set include-subfolders no 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "no .agpin here or in any parent directory"
}

case_dir_unset_drops_a_key() {
    agpin_fixture
    ap_in "$HOME/w/a" dir set only-valid-at here >/dev/null 2>&1
    out=$(ap_in "$HOME/w/a" dir unset only-valid-at 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_not_contains "$(cat "$HOME/w/a/.agpin")" "only-valid-at"
}

case_dir_unset_refuses_profile() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" dir unset profile 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "profile is required"
}

case_dir_add_and_remove_only_in() {
    agpin_fixture
    mkdir -p "$HOME/w/a/api" "$HOME/w/a/web"
    ap_in "$HOME/w/a" dir add only-in api >/dev/null 2>&1
    ap_in "$HOME/w/a" dir add only-in web/ >/dev/null 2>&1
    assert_equals "profile: brygga
include-subfolders: yes
only-in: api
only-in: web" "$(agpin_body "$HOME/w/a/.agpin")" || return
    ap_in "$HOME/w/a" dir remove only-in api >/dev/null 2>&1
    assert_equals "profile: brygga
include-subfolders: yes
only-in: web" "$(agpin_body "$HOME/w/a/.agpin")" || return
    assert_equals "brygga" "$(ap_in "$HOME/w/a/web" dir name 2>&1)"
}

case_dir_add_twice_says_nothing_to_do() {
    agpin_fixture
    mkdir -p "$HOME/w/a/api"
    ap_in "$HOME/w/a" dir add only-in api >/dev/null 2>&1
    out=$(ap_in "$HOME/w/a" dir add only-in api 2>&1)
    assert_contains "$out" "already has only-in: api"
}

case_dir_remove_what_is_not_there_fails() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" dir remove only-in api 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "has no only-in: api to remove"
}

case_dir_add_refuses_a_path_that_climbs_out() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a" dir add only-in ../b 2>&1); status=$?
    assert_status 1 "$status" "$out"
}

# fake_editor <name> <shell commands on "$1">: an EDITOR for the suite.
fake_editor() {
    printf '#!/bin/sh\n%s\n' "$2" > "$HOME/$1"
    chmod +x "$HOME/$1"
    printf '%s\n' "$HOME/$1"
}

case_dir_edit_saves_and_trusts() {
    agpin_fixture
    printf 'profile: torg\n' > "$HOME/w/b/.agpin"
    ed=$(fake_editor ed 'printf "include-subfolders: no\n" >> "$1"')
    out=$(cd "$HOME/w/b" && EDITOR="$ed" "$AP" dir edit 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Saved $HOME/w/b/.agpin and trusted it" || return
    assert_equals "torg" "$(ap_in "$HOME/w/b" dir name 2>&1)"
}

case_dir_edit_prefers_visual() {
    agpin_fixture
    ed=$(fake_editor ed 'exit 0')
    vis=$(fake_editor vis 'sed "s/^include-subfolders: yes/include-subfolders: no/" "$1" > "$1.x" && mv "$1.x" "$1"')
    out=$(cd "$HOME/w/a" && EDITOR="$ed" VISUAL="$vis" "$AP" dir edit 2>&1)
    assert_contains "$out" "with $vis" || return
    assert_contains "$(cat "$HOME/w/a/.agpin")" "include-subfolders: no"
}

case_dir_edit_never_saves_a_broken_file() {
    agpin_fixture
    before=$(cat "$HOME/w/a/.agpin")
    ed=$(fake_editor ed 'printf "colour: blue\n" >> "$1"')
    out=$(cd "$HOME/w/a" && EDITOR="$ed" "$AP" dir edit </dev/null 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "unknown key 'colour'" || return
    assert_contains "$out" "nothing was changed" || return
    assert_equals "$before" "$(cat "$HOME/w/a/.agpin")"
}

case_dir_edit_refuses_an_unknown_profile() {
    agpin_fixture
    ed=$(fake_editor ed 'sed "s/^profile: .*/profile: ghost/" "$1" > "$1.x" && mv "$1.x" "$1"')
    out=$(cd "$HOME/w/a" && EDITOR="$ed" "$AP" dir edit </dev/null 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "there is no profile 'ghost'"
}

case_dir_edit_offers_to_reopen_on_a_terminal() {
    # The first save is broken, the second is fixed: answering y reopens it.
    agpin_fixture
    ed=$(fake_editor ed 'if grep -q "colour" "$1"; then grep -v colour "$1" > "$1.x"; mv "$1.x" "$1"; else printf "colour: blue\n" >> "$1"; fi')
    out=$(cd "$HOME/w/a" && printf 'y\n' | EDITOR="$ed" AGENT_PROFILE_ASSUME_TTY=1 "$AP" dir edit 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Edit again?" || return
    assert_not_contains "$(cat "$HOME/w/a/.agpin")" "colour"
}

case_dir_edit_starts_a_template_where_there_is_none() {
    agpin_fixture
    ed=$(fake_editor ed 'sed "s/^profile: *$/profile: torg/" "$1" > "$1.x" && mv "$1.x" "$1"')
    out=$(cd "$HOME/w/b" && EDITOR="$ed" "$AP" dir edit 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Created $HOME/w/b/.agpin and trusted it" || return
    assert_contains "$(cat "$HOME/w/b/.agpin")" "Profiles on this machine: brygga torg" || return
    assert_equals "torg" "$(ap_in "$HOME/w/b" dir name 2>&1)"
}

case_dir_edit_of_an_untouched_template_writes_nothing() {
    agpin_fixture
    ed=$(fake_editor ed 'exit 0')
    out=$(cd "$HOME/w/b" && EDITOR="$ed" "$AP" dir edit </dev/null 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "profile has no value" || return
    [ ! -e "$HOME/w/b/.agpin" ] || fail "a file was written"
}

case_dir_edit_with_no_changes_says_so() {
    agpin_fixture
    ed=$(fake_editor ed 'exit 0')
    out=$(cd "$HOME/w/a" && EDITOR="$ed" "$AP" dir edit 2>&1)
    assert_contains "$out" "No changes to $HOME/w/a/.agpin"
}

case_dir_with_an_unknown_subcommand_lists_them() {
    agpin_fixture
    out=$("$AP" dir frobnicate 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "create <profile>"
}

case_bare_dir_shows_what_applies() {
    agpin_fixture
    out=$(ap_in "$HOME/w/a/x" dir 2>&1)
    assert_contains "$out" "This directory uses brygga"
}


run_case "dir create writes the profile name"                       case_here_writes_the_profile_name
run_case "dir create refuses an unknown profile"                    case_here_refuses_an_unknown_profile
run_case "dir create refuses to overwrite without --force"          case_here_refuses_to_overwrite_without_force
run_case "dir create writes every setting"                          case_here_writes_every_setting
run_case "dir create rejects an --only-in path that climbs out"     case_here_rejects_an_only_path_that_climbs_out
run_case "comments and blank lines are ignored"               case_comments_and_blank_lines_are_ignored
run_case "an unknown setting makes the file unusable"         case_an_unknown_setting_makes_the_file_unusable
run_case "a line without a colon is refused"                  case_a_line_without_a_colon_is_refused
run_case "a file without a profile is refused"                case_a_file_without_a_profile_is_refused
run_case "include-subfolders takes yes or no"                 case_include_subfolders_takes_yes_or_no
run_case "a # inside a value is not a comment"                case_a_hash_inside_a_value_is_not_a_comment
run_case "dir delete deletes and forgets"                  case_here_remove_deletes_and_forgets
run_case "lookup finds the file in a parent"                  case_lookup_finds_the_file_in_a_parent
run_case "lookup never looks into children"                   case_lookup_never_looks_into_children
run_case "the nearest file wins"                              case_the_nearest_file_wins
run_case "no subfolders covers its folder alone"              case_no_subfolders_covers_its_folder_alone
run_case "only-in limits the file to subfolders"              case_only_in_limits_the_file_to_subfolders
run_case "only-in without subfolders is exact"                case_only_in_without_subfolders_is_exact
run_case "only-valid-at makes a copy elsewhere inert"         case_only_valid_at_makes_a_copy_elsewhere_inert
run_case "a symlinked path finds the same file"               case_a_symlinked_path_finds_the_same_file
run_case "paths are shown as the shell names them"           case_paths_are_shown_as_the_shell_names_them
run_case "an untrusted file is not used"                      case_an_untrusted_file_is_not_used
run_case "an untrusted file does not let a parent speak"      case_an_untrusted_file_does_not_let_a_parent_speak
run_case "trust makes it count"                               case_trust_makes_it_count
run_case "trust with no path finds the nearest file above"    case_trust_with_no_path_finds_the_nearest_file_above
run_case "any edit needs trust again"                         case_any_edit_needs_trust_again
run_case "trust twice says nothing to do"                     case_trust_twice_says_nothing_to_do
run_case "untrust stops it counting"                          case_untrust_stops_it_counting
run_case "trust refuses a file with another name"             case_trust_refuses_a_file_with_another_name
run_case "the trust list lives outside every root"            case_the_trust_list_lives_outside_every_root
run_case "the trust list is not a profile"                    case_the_trust_list_is_not_a_profile
run_case "a trusted file naming a missing profile says so"    case_a_trusted_file_naming_a_missing_profile_says_so
run_case "run with no name uses the file"                     case_run_with_no_name_uses_the_file
run_case "run with a flag first uses the file"                case_run_with_a_flag_first_uses_the_file
run_case "run says where the profile came from"               case_run_says_where_the_profile_came_from
run_case "run with a name ignores the file"                   case_run_with_a_name_ignores_the_file
run_case "run with a typo is still no such profile"           case_run_with_a_typo_is_still_no_such_profile
run_case "run with no name and no file says how"              case_run_with_no_name_and_no_file_says_how
run_case "run refuses when the pin disagrees"                 case_run_refuses_when_the_pin_disagrees
run_case "run passes when the pin agrees"                     case_run_passes_when_the_pin_agrees
run_case "shell with no name uses the file"                   case_shell_with_no_name_uses_the_file
run_case "env with no name uses the file"                     case_env_with_no_name_uses_the_file
run_case "env carries the profile's options"                  case_env_carries_the_profiles_options
run_case "which --label shows the file's profile unpinned"    case_which_label_shows_the_files_profile_unpinned
run_case "which --label still fails with no file"             case_which_label_still_fails_with_no_file
run_case "which --label ignores an untrusted file"            case_which_label_ignores_an_untrusted_file
run_case "which --label pinned is the pin"                    case_which_label_pinned_is_the_pin
run_case "which unpinned names the file"                      case_which_unpinned_names_the_file
run_case "which pinned reports a disagreement"                case_which_pinned_reports_a_disagreement
run_case "guard pins from the file"                           case_guard_pins_from_the_file
run_case "guard still refuses without a file"                 case_guard_still_refuses_without_a_file
run_case "guard says why an untrusted file is not used"       case_guard_says_why_an_untrusted_file_is_not_used
run_case "guard: a leading name beats the file"               case_guard_leading_name_beats_the_file
run_case "guard refuses a pin the file disagrees with"        case_guard_refuses_a_pin_the_file_disagrees_with
run_case "guard passes a pin the file agrees with"            case_guard_passes_a_pin_the_file_agrees_with
run_case "guard override still runs against the file"         case_guard_override_still_runs_against_the_file
run_case "fish guard consults the file"                       case_fish_guard_consults_the_file
run_case "autopin pins on the way in"                         case_autopin_pins_on_the_way_in
run_case "autopin unpins on the way out"                      case_autopin_unpins_on_the_way_out
run_case "autopin switches between files"                     case_autopin_switches_between_files
run_case "autopin takes away the options it set"              case_autopin_takes_away_the_options_it_set
run_case "autopin never removes a pin it did not make"        case_autopin_never_removes_a_pin_it_did_not_make
run_case "autopin forgets a pin changed under it"             case_autopin_forgets_a_pin_changed_under_it
run_case "autopin is quiet where nothing applies"             case_autopin_is_quiet_where_nothing_applies
run_case "autopin says why an untrusted file is not used"     case_autopin_says_why_an_untrusted_file_is_not_used
run_case "autopin hook installs once"                         case_autopin_hook_installs_once
run_case "autopin hook keeps the exit status"                 case_autopin_hook_keeps_the_exit_status
run_case "autopin --step quotes for fish"                     case_autopin_step_quotes_for_fish
run_case "autopin hooks have their shell's shape"             case_autopin_hooks_have_their_shells_shape
run_case "shellrc offers autopin commented out"               case_shellrc_offers_autopin_commented_out
run_case "dir set changes a key from a subfolder"             case_dir_set_changes_a_key_from_a_subfolder
run_case "dir set keeps a trusted file trusted"               case_dir_set_keeps_a_trusted_file_trusted
run_case "dir set leaves an untrusted file untrusted"         case_dir_set_leaves_an_untrusted_file_untrusted
run_case "dir set keeps comments"                             case_dir_set_keeps_comments
run_case "dir set refuses what would break the file"          case_dir_set_refuses_what_would_break_the_file
run_case "dir set only-in points at add"                      case_dir_set_only_in_points_at_add
run_case "dir set only-valid-at here is the file's folder"    case_dir_set_only_valid_at_here_is_the_files_folder
run_case "dir set says when nothing changes"                  case_dir_set_says_when_nothing_changes
run_case "dir set with no file says how to start"             case_dir_set_with_no_file_says_how_to_start
run_case "dir unset drops a key"                              case_dir_unset_drops_a_key
run_case "dir unset refuses profile"                          case_dir_unset_refuses_profile
run_case "dir add and remove only-in"                         case_dir_add_and_remove_only_in
run_case "dir add twice says nothing to do"                   case_dir_add_twice_says_nothing_to_do
run_case "dir remove of what is not there fails"              case_dir_remove_what_is_not_there_fails
run_case "dir add refuses a path that climbs out"             case_dir_add_refuses_a_path_that_climbs_out
run_case "dir edit saves and trusts"                          case_dir_edit_saves_and_trusts
run_case "dir edit prefers VISUAL"                            case_dir_edit_prefers_visual
run_case "dir edit never saves a broken file"                 case_dir_edit_never_saves_a_broken_file
run_case "dir edit refuses an unknown profile"                case_dir_edit_refuses_an_unknown_profile
run_case "dir edit offers to reopen on a terminal"            case_dir_edit_offers_to_reopen_on_a_terminal
run_case "dir edit starts a template where there is none"     case_dir_edit_starts_a_template_where_there_is_none
run_case "dir edit of an untouched template writes nothing"   case_dir_edit_of_an_untouched_template_writes_nothing
run_case "dir edit with no changes says so"                   case_dir_edit_with_no_changes_says_so
run_case "dir with an unknown subcommand lists them"          case_dir_with_an_unknown_subcommand_lists_them
run_case "bare dir shows what applies"                        case_bare_dir_shows_what_applies
