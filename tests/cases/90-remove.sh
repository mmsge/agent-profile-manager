# shellcheck shell=bash
# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck disable=SC2317  # every case is invoked indirectly by run_case
# shellcheck disable=SC2016  # recording_security generates script text; it must not expand here
#
# remove and remove --purge: retiring a profile when an engagement ends.
#
# This is the only command that deletes anything, so most of what is pinned
# here is what it refuses to do: purge without a terminal, purge on an answer
# that is not exactly the profile name, and purge a path the registry does not
# name or that a symlink could carry somewhere else. Every case runs in a
# throwaway HOME, so nothing real is ever in reach: claude(1) and security(1)
# are stand-ins first on PATH, so no case can reach a real login.

# retiring_profile <name>: a profile with an account and a session, the shape
# of one that has been worked in.
retiring_profile() {
    "$AP" new "$1" >/dev/null 2>&1
    fixture_account "$HOME/.claude-$1" "m@$1.example" "org-$1"
    fixture_transcript "$HOME/.claude-$1" "-U-m-$1" "/U/m/$1"
    stand_ins
    signed_in "$HOME/.claude-$1"
}

# stand_ins: claude(1) and security(1), first on PATH in $HOME/fakebin, for
# every helper below that runs remove. Installed once per HOME.
#
# The Keychain stand-in is a file, $HOME/keychain, one service name per line,
# so a logout can really take an entry out and the closing check can really
# find it gone. It answers existence only, and records every call in
# $HOME/security-calls: a delete, or a -g or -w that would read a secret, is
# refused with 70, and the cases assert the tool never makes one.
#
# The claude stand-in does what F27 says the real `claude auth logout` does:
# it creates the config root if it is missing, deletes the credential file in
# it, and takes the root's entry out of the Keychain. It records each call
# with the root it was pinned to in $HOME/claude-calls. $HOME/claude-exit, if
# present, is the status it fails with instead, having done nothing.
stand_ins() {
    [ -x "$HOME/fakebin/claude" ] && return 0
    mkdir -p "$HOME/fakebin"
    : > "$HOME/keychain"
    {
        printf '#!/bin/sh\n'
        printf 'printf "%%s\\n" "$*" >> "$HOME/security-calls"\n'
        printf 'for a in "$@"; do case "$a" in -g|-w) exit 70 ;; esac; done\n'
        printf 'case "$1" in\n'
        printf '  find-generic-password) shift; svc=""\n'
        printf '    while [ $# -gt 0 ]; do [ "$1" = "-s" ] && { shift; svc="$1"; }; shift; done\n'
        printf '    grep -qxF "$svc" "$HOME/keychain" && exit 0 || exit 44 ;;\n'
        printf '  dump-keychain) sed \x27s/^/    "svce"<blob>="/; s/$/"/\x27 "$HOME/keychain" ;;\n'
        printf '  *) exit 70 ;;\n'
        printf 'esac\n'
    } > "$HOME/fakebin/security"
    {
        printf '#!/bin/sh\n'
        printf 'printf "%%s %%s\\n" "$CLAUDE_CONFIG_DIR" "$*" >> "$HOME/claude-calls"\n'
        printf '[ -f "$HOME/claude-exit" ] && exit "$(cat "$HOME/claude-exit")"\n'
        printf '[ "$*" = "auth logout" ] || exit 64\n'
        printf 'mkdir -p "$CLAUDE_CONFIG_DIR"\n'
        printf 'rm -f "$CLAUDE_CONFIG_DIR/.credentials.json"\n'
        printf 'svc="Claude Code-credentials-$(python3 -c \x27\n'
        printf 'import hashlib, sys, unicodedata\n'
        printf 'print(hashlib.sha256(unicodedata.normalize("NFC", sys.argv[1]).encode()).hexdigest()[:8])\n'
        printf '\x27 "$CLAUDE_CONFIG_DIR")"\n'
        printf 'grep -vxF "$svc" "$HOME/keychain" > "$HOME/keychain.new"\n'
        printf 'mv "$HOME/keychain.new" "$HOME/keychain"\n'
        printf 'echo "Successfully logged out from your Anthropic account."\n'
    } > "$HOME/fakebin/claude"
    chmod +x "$HOME/fakebin/security" "$HOME/fakebin/claude"
}

# signed_in <root>: a login for that root in the stand-in Keychain.
signed_in() {
    cred_service_for "$1" >> "$HOME/keychain"
}

# no_claude_path: a PATH with the stand-in security(1) and python3 but no
# claude, the way a machine with only the desktop app looks.
no_claude_path() {
    mkdir -p "$HOME/noclaude"
    cp "$HOME/fakebin/security" "$HOME/noclaude/security"
    printf '%s\n' "$HOME/noclaude:$(dirname "$(command -v python3)"):/usr/bin:/bin"
}

# handmade_profile <name> <root> <app-data>: a registry entry written by hand,
# which is how a root the tool would never have created gets in front of it.
handmade_profile() {
    mkdir -p "$HOME/.config/agent-profiles"
    printf 'agent=claude\nroot=%s\napp_data=%s\ncreated=2026-09-08\n' "$2" "$3" \
        > "$HOME/.config/agent-profiles/$1.conf"
}

# register_applet <name> <applet>: a launcher on disk that the profile's
# registry entry names, which is the state `app` leaves behind.
#
# The launch line is the generated form, so the fixture is a machine doctor is
# happy with. A launcher that was already wrong would make "quiet after a
# purge" prove much less than it looks.
register_applet() {
    _ra_data=$(sed -n 's/^app_data=//p' "$HOME/.config/agent-profiles/$1.conf" | head -1)
    fixture_applet "$2" "$(fixture_launch_line "$HOME/Claude.app" "$(reg_root_of "$1")" "$_ra_data")"
    printf 'applet=%s\n' "$2" >> "$HOME/.config/agent-profiles/$1.conf"
}

# recording_security <bindir>: a stand-in security(1) that writes down every
# call. The tool must never call it, so the marker file is the failure.
recording_security() {
    mkdir -p "$1"
    {
        printf '#!/bin/sh\n'
        printf 'printf "%%s\\n" "$*" >> "$HOME/security-was-called"\n'
        printf 'exit 0\n'
    } > "$1/security"
    chmod +x "$1/security"
}

# plain <args...>: remove without --purge, as if on macOS.
#
# macOS is where the credential is a Keychain entry, so that is where the
# closing report names a security(1) delete. The Linux and Windows shape,
# where the credential is a file inside the root, has its own helpers below.
plain() {
    stand_ins
    AGENT_PROFILE_PLATFORM=Darwin USER=tester PATH="$HOME/fakebin:$PATH" \
        "$AP" remove "$@" 2>&1
}

# plain_nokeychain <args...>: the same, on a platform that has no Keychain.
plain_nokeychain() {
    stand_ins
    USER=tester PATH="$HOME/fakebin:$PATH" "$AP" remove "$@" 2>&1
}

# purge <answer> <args...>: remove --purge, with that answer typed back at the
# confirmation prompt.
#
# AGENT_PROFILE_ASSUME_TTY stands in for a terminal, the same way the picker's
# cases fake one. A real pseudo-terminal would need script(1), whose arguments
# differ between BSD and util-linux, so it would be least reliable on macOS.
purge() {
    _pg_answer="$1"; shift
    stand_ins
    printf '%s\n' "$_pg_answer" | \
        AGENT_PROFILE_ASSUME_TTY=1 AGENT_PROFILE_PLATFORM=Darwin \
        USER=tester PATH="$HOME/fakebin:$PATH" \
        "$AP" remove "$@" --purge 2>&1
}

# purge_nokeychain <answer> <args...>: the same, on a platform that has no
# Keychain, which is where the credential is a file inside the root.
purge_nokeychain() {
    _pgn_answer="$1"; shift
    stand_ins
    printf '%s\n' "$_pgn_answer" | \
        AGENT_PROFILE_ASSUME_TTY=1 USER=tester PATH="$HOME/fakebin:$PATH" \
        "$AP" remove "$@" --purge 2>&1
}

# credential_file <name>: a credential where Linux and Windows really keep
# one, inside the root. Nothing here is a real token, and nothing ever reads
# this file: the cases assert that it is still on the disk afterwards.
credential_file() {
    printf '{"fake":"not-a-real-token"}\n' > "$HOME/.claude-$1/.credentials.json"
}

# rm_doctor: doctor with the stand-in AppleScript tools and the fixture's own
# applet directories, so the launcher rules really run rather than skipping.
rm_doctor() {
    PATH="$HOME/fakebin:$PATH" \
    AGENT_PROFILE_APP_BUNDLE="$HOME/Claude.app" \
    AGENT_PROFILE_APPLET_DIRS="$HOME/Applications:$HOME/Desktop" \
        "$AP" doctor 2>&1
}

# rm_doctor_mac: the same, as if on macOS against a stand-in Keychain. D12 is
# opt-in, so the scan has to be asked for; without --keychain-scan doctor never
# enumerates the Keychain and the orphaned credential is not reported.
rm_doctor_mac() {
    PATH="$HOME/fakebin:$PATH" \
    AGENT_PROFILE_PLATFORM=Darwin \
    USER=tester \
    AGENT_PROFILE_APP_BUNDLE="$HOME/Claude.app" \
    AGENT_PROFILE_APPLET_DIRS="$HOME/Applications:$HOME/Desktop" \
        "$AP" doctor --keychain-scan 2>&1
}

# ---------------------------------------------------------------------------
# remove, with no flags
# ---------------------------------------------------------------------------

case_remove_unregisters_the_profile() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(plain brygga); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Unregistered brygga" || return
    [ -f "$HOME/.config/agent-profiles/brygga.conf" ] && fail "the registry entry survived"
}

# The whole promise of the flagless form: it removes the record and nothing
# else. Anything it deleted here would be data nobody asked it to touch.
case_remove_leaves_every_path_alone() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    plain brygga >/dev/null
    [ -d "$HOME/.claude-brygga" ] || { fail "the root was deleted"; return; }
    [ -f "$HOME/.claude-brygga/projects/-U-m-brygga/s1.jsonl" ] || \
        { fail "the sessions were deleted"; return; }
    [ -d "$HOME/Library/Application Support/Claude-Brygga" ] || \
        { fail "the app data directory was deleted"; return; }
    [ -d "$HOME/Applications/Claude-Brygga.app" ] || fail "the launcher was deleted"
}

case_remove_names_the_root_with_its_session_count() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    fixture_transcript "$HOME/.claude-brygga" "-U-m-second" "/U/m/second"
    out=$(plain brygga)
    assert_contains "$out" "$HOME/.claude-brygga" || return
    assert_contains "$out" "2 session(s)" || return
    assert_contains "$out" "rm -rf '$HOME/.claude-brygga'"
}

# The order is part of the answer: root, app data, launcher, credential, which
# is the order they matter in and the order they are deleted in.
case_remove_lists_everything_left_in_order() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    out=$(plain brygga)
    # grep -E for the alternation and cut for the label column, because BSD sed
    # has no \| and would quietly match nothing on the platform this targets.
    got=$(printf '%s\n' "$out" \
        | grep -E '^  (config root|app data|launcher|credential) ' \
        | cut -c3-14 | sed 's/  *$//' | tr '\n' ' ')
    assert_equals "config root app data launcher credential " "$got"
}

case_remove_prints_the_delete_command_for_each_path() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    out=$(plain brygga)
    assert_contains "$out" "rm -rf '$HOME/.claude-brygga'" || return
    assert_contains "$out" "rm -rf '$HOME/Library/Application Support/Claude-Brygga'" || return
    assert_contains "$out" "rm -rf '$HOME/Applications/Claude-Brygga.app'"
}

# The service name has to be the one cred_info derives, or the command printed
# deletes nothing and the reader believes the credential is gone.
case_remove_names_the_keychain_service_cred_info_derives() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(plain brygga)
    assert_contains "$out" \
        "security delete-generic-password -s '$(cred_service_for "$HOME/.claude-brygga")' -a 'tester'"
}

# The tool never touches credentials, and an offboarding command is the last
# place to make an exception. It prints the command and does not run it.
case_remove_never_calls_security() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    recording_security "$HOME/fakebin"
    plain brygga >/dev/null
    [ -f "$HOME/security-was-called" ] && \
        fail "security was called" "$(cat "$HOME/security-was-called")"
}

case_remove_rejects_an_unknown_profile() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(plain nosuch); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "no such profile 'nosuch'" || return
    [ -f "$HOME/.config/agent-profiles/brygga.conf" ] || fail "it removed something else"
}

case_remove_needs_a_profile_name() {
    HOME=$(new_home); export HOME
    out=$(plain); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "usage:"
}

case_remove_rejects_an_unknown_option() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(plain brygga --wipe); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "unknown option '--wipe'" || return
    [ -f "$HOME/.config/agent-profiles/brygga.conf" ] || fail "it acted before reading the flags"
}

# ---------------------------------------------------------------------------
# --purge: the refusals
# ---------------------------------------------------------------------------

# No script may ever purge. The typed confirmation is the whole safety
# mechanism, and a prompt nobody can answer is not one.
case_purge_refuses_when_stdin_is_not_a_terminal() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(printf 'brygga\n' | USER=tester "$AP" remove brygga --purge 2>&1); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "--purge needs a terminal" || return
    [ -d "$HOME/.claude-brygga" ] || { fail "it deleted the root anyway"; return; }
    [ -f "$HOME/.config/agent-profiles/brygga.conf" ] || fail "it removed the registry entry anyway"
}

case_purge_aborts_on_a_mistyped_name() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(purge "bryggaa" brygga); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "Aborted" || return
    assert_not_contains "$out" "Deleted" || return
    [ -d "$HOME/.claude-brygga" ] || { fail "it deleted the root"; return; }
    [ -d "$HOME/Library/Application Support/Claude-Brygga" ] || \
        { fail "it deleted the app data directory"; return; }
    [ -f "$HOME/.config/agent-profiles/brygga.conf" ] || fail "it removed the registry entry"
}

# A prefix is not the name. Accepting one would mean the confirmation is
# testing that somebody typed roughly the right thing.
case_purge_aborts_on_a_prefix_of_the_name() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(purge "bouve" brygga); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "Aborted" || return
    [ -d "$HOME/.claude-brygga" ] || fail "it deleted the root"
}

case_purge_aborts_on_a_different_case() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(purge "Brygga" brygga); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "Aborted" || return
    [ -d "$HOME/.claude-brygga" ] || fail "it deleted the root"
}

case_purge_aborts_on_an_empty_answer() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(purge "" brygga); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "Aborted" || return
    [ -d "$HOME/.claude-brygga" ] || fail "it deleted the root"
}

# A symlink is refused rather than followed. Deleting it would either take the
# data it points at, which was never this profile's, or leave that data behind
# while reporting the root gone.
case_purge_refuses_a_symlinked_root() {
    HOME=$(new_home); export HOME
    mkdir -p "$HOME/elsewhere"
    printf 'someone else\n' > "$HOME/elsewhere/keep.txt"
    ln -s "$HOME/elsewhere" "$HOME/.claude-link"
    handmade_profile link "$HOME/.claude-link" "$HOME/data-link"
    out=$(purge "link" link); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "it is a symlink" || return
    [ -f "$HOME/elsewhere/keep.txt" ] || { fail "it deleted what the symlink pointed at"; return; }
    [ -L "$HOME/.claude-link" ] || { fail "it deleted the symlink"; return; }
    # The closing list has to name what is really still there.
    assert_contains "$out" "Left on this machine"
}

# Two entries at one root are one account wearing two names, so deleting the
# root while retiring one of them takes the other's data with it.
case_purge_refuses_a_root_another_profile_claims() {
    HOME=$(new_home); export HOME
    mkdir -p "$HOME/.claude-shared"
    handmade_profile aa "$HOME/.claude-shared" "$HOME/data-aa"
    handmade_profile bb "$HOME/.claude-shared" "$HOME/data-bb"
    out=$(purge "aa" aa); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "profile bb names it too" || return
    [ -d "$HOME/.claude-shared" ] || { fail "it deleted a root two profiles claim"; return; }
    [ -f "$HOME/.config/agent-profiles/bb.conf" ] || fail "it removed the other profile"
}

# The registry has to spell a path the way the tool writes it. "$HOME/.." is a
# real directory whose spelling says nothing about where it is, and doctor
# already reports the shape as D10.
case_purge_refuses_a_root_that_is_not_canonical() {
    HOME=$(new_home); export HOME
    mkdir -p "$HOME/.claude-slashy"
    handmade_profile slashy "$HOME/.claude-slashy/" "$HOME/data-slashy"
    out=$(purge "slashy" slashy); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "not canonical" || return
    [ -d "$HOME/.claude-slashy" ] || fail "it deleted the root"
}

case_purge_refuses_a_root_that_is_not_a_directory() {
    HOME=$(new_home); export HOME
    printf 'not a root\n' > "$HOME/.claude-file"
    handmade_profile filey "$HOME/.claude-file" "$HOME/data-filey"
    out=$(purge "filey" filey); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "it is not a directory" || return
    [ -f "$HOME/.claude-file" ] || fail "it deleted the file"
}

# Where a launcher would conventionally be is a guess. Deleting one on a guess
# is deleting a bundle nobody registered, which could be anybody's.
case_purge_leaves_a_launcher_the_registry_does_not_name() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    fixture_applet "$HOME/Applications/Claude-Brygga.app" \
        "$(fixture_launch_line "$HOME/Claude.app" "$HOME/.claude-brygga" "$HOME/x")"
    out=$(purge "brygga" brygga); status=$?
    assert_status 1 "$status" || return
    assert_contains "$out" "the registry entry does not name it" || return
    [ -d "$HOME/Applications/Claude-Brygga.app" ] || { fail "it deleted an unregistered launcher"; return; }
    assert_contains "$out" "rm -rf '$HOME/Applications/Claude-Brygga.app'"
}

# ---------------------------------------------------------------------------
# --purge: what it does when it is allowed to
# ---------------------------------------------------------------------------

case_purge_deletes_the_root_the_app_data_and_the_launcher() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    out=$(purge "brygga" brygga); status=$?
    assert_status 0 "$status" "$out" || return
    [ -e "$HOME/.claude-brygga" ] && { fail "the root survived"; return; }
    [ -e "$HOME/Library/Application Support/Claude-Brygga" ] && \
        { fail "the app data directory survived"; return; }
    [ -e "$HOME/Applications/Claude-Brygga.app" ] && { fail "the launcher survived"; return; }
    [ -e "$HOME/.config/agent-profiles/brygga.conf" ] && { fail "the registry entry survived"; return; }
    assert_contains "$out" "Unregistered brygga"
}

# Nothing is left behind beside the deleted path either. The item is moved
# into a scratch directory before it is deleted, and that has to go too.
case_purge_leaves_nothing_beside_the_root() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    purge "brygga" brygga >/dev/null
    for leftover in "$HOME"/.agent-profile-removing.*; do
        [ -e "$leftover" ] && fail "a scratch directory was left beside the root" "$leftover"
    done
}

case_purge_leaves_another_profile_untouched() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    retiring_profile torg
    purge "brygga" brygga >/dev/null
    [ -d "$HOME/.claude-torg" ] || { fail "it deleted the other root"; return; }
    [ -f "$HOME/.claude-torg/projects/-U-m-torg/s1.jsonl" ] || \
        { fail "it deleted the other profile's sessions"; return; }
    [ -d "$HOME/Library/Application Support/Claude-Torg" ] || \
        { fail "it deleted the other app data directory"; return; }
    [ -f "$HOME/.config/agent-profiles/torg.conf" ] || fail "it removed the other registry entry"
}

# ---------------------------------------------------------------------------
# --purge and the login
#
# A purge logs the account out first, with Claude Code's own command pinned
# to the root, and then reads the login back to show it is gone. The tool
# itself still never reads, writes or deletes a credential: the agent does
# the deleting (docs/FACTS.md F27), and the Keychain is only ever asked
# whether an entry exists, the same lookup doctor makes.
# ---------------------------------------------------------------------------

case_purge_logs_out_pinned_to_the_root() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(purge "brygga" brygga); status=$?
    assert_status 0 "$status" "$out" || return
    assert_equals "$HOME/.claude-brygga auth logout" "$(cat "$HOME/claude-calls" 2>/dev/null)" || return
    assert_contains "$out" "Logged out: CLAUDE_CONFIG_DIR='$HOME/.claude-brygga' claude auth logout"
}

# The logout comes after the typed name, never before it.
case_purge_aborted_never_logs_out() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    purge "nope" brygga >/dev/null
    [ -f "$HOME/claude-calls" ] && { fail "an aborted purge ran claude" "$(cat "$HOME/claude-calls")"; return; }
    grep -qxF "$(cred_service_for "$HOME/.claude-brygga")" "$HOME/keychain" || \
        fail "an aborted purge removed the login"
}

# On a Mac the login is the Keychain entry, and the closing check reads it
# back: logged out, and no command left over to run by hand.
case_purge_on_macos_ends_with_the_keychain_entry_gone() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    service=$(cred_service_for "$HOME/.claude-brygga")
    out=$(purge "brygga" brygga); status=$?
    assert_status 0 "$status" "$out" || return
    grep -qxF "$service" "$HOME/keychain" && { fail "the Keychain entry survived"; return; }
    assert_contains "$out" "logged out" || return
    assert_contains "$out" "Keychain entry $service" || return
    assert_contains "$out" "Nothing that belonged to brygga is left on this machine." || return
    assert_not_contains "$out" "security delete-generic-password"
}

# The tool asks the Keychain whether an entry exists and nothing else. A
# delete, or a -g or -w that would read the secret, is the failure.
case_purge_only_asks_the_keychain_whether_an_entry_exists() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    purge "brygga" brygga >/dev/null
    calls=$(cat "$HOME/security-calls" 2>/dev/null)
    [ -n "$calls" ] || { fail "the login was never read back"; return; }
    printf '%s\n' "$calls" | grep -v '^find-generic-password -s ' >/dev/null && \
        { fail "security was called for more than existence" "$calls"; return; }
    case "$calls" in
        *" -g"*|*" -w"*) fail "security was asked for a secret" "$calls" ;;
    esac
}

# Off macOS the login is the file inside the root, and the logout deletes it,
# so the root goes whole instead of being emptied around it.
case_purge_off_macos_logs_out_and_deletes_the_root_whole() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    credential_file brygga
    out=$(purge_nokeychain "brygga" brygga); status=$?
    assert_status 0 "$status" "$out" || return
    [ -e "$HOME/.claude-brygga" ] && { fail "the root survived" "$out"; return; }
    [ -e "$HOME/Library/Application Support/Claude-Brygga" ] && \
        { fail "the app data directory survived"; return; }
    [ -e "$HOME/Applications/Claude-Brygga.app" ] && { fail "the launcher survived"; return; }
    [ -e "$HOME/.config/agent-profiles/brygga.conf" ] && { fail "the registry entry survived"; return; }
    assert_contains "$out" "logged out" || return
    assert_not_contains "$out" "security delete-generic-password" || return
    assert_not_contains "$out" "D12"
}

# A Mac can hold the file form too, and the logout takes that as well.
case_purge_on_macos_logs_out_a_credential_file_too() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    credential_file brygga
    out=$(purge "brygga" brygga); status=$?
    assert_status 0 "$status" "$out" || return
    [ -e "$HOME/.claude-brygga" ] && fail "the root survived" "$out"
}

# The agent creates its root when it starts, logout included. A root that was
# already gone must not come back because the logout made it again.
case_purge_deletes_a_root_the_logout_recreated() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    rm -rf "$HOME/.claude-brygga"
    out=$(purge "brygga" brygga); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$(cat "$HOME/claude-calls")" "auth logout" || return
    [ -e "$HOME/.claude-brygga" ] && fail "the logout left a fresh root behind" "$out"
}

# A logout that fails still lets the data go, keeps the credential file where
# it is, says so with the commands that end it, and exits non-zero, because
# a login is still on the machine.
case_purge_when_the_logout_fails_keeps_the_login_and_says_so() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    credential_file brygga
    printf '1\n' > "$HOME/claude-exit"
    out=$(purge_nokeychain "brygga" brygga); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "the logout failed (exit 1)" || return
    [ -f "$HOME/.claude-brygga/.credentials.json" ] || { fail "the credential file was deleted"; return; }
    [ -e "$HOME/.claude-brygga/projects" ] && { fail "the sessions survived"; return; }
    assert_contains "$out" "STILL HERE" || return
    assert_contains "$out" "CLAUDE_CONFIG_DIR='$HOME/.claude-brygga' claude auth logout" || return
    assert_contains "$out" "rm -f '$HOME/.claude-brygga/.credentials.json'"
}

# The same on a Mac: the Keychain entry is still there, so the closing check
# says so, and both ways to end it are printed.
case_purge_when_the_logout_fails_on_macos_names_the_keychain_entry() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    service=$(cred_service_for "$HOME/.claude-brygga")
    printf '1\n' > "$HOME/claude-exit"
    out=$(purge "brygga" brygga); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "STILL HERE login" || return
    assert_contains "$out" "security delete-generic-password -s '$service' -a 'tester'" || return
    [ -e "$HOME/.claude-brygga" ] && fail "the root survived a failed logout" "$out"
}

# With no claude on PATH nothing can log out. The screen says so before it
# asks, the data still goes, and the login is named with how to end it.
case_purge_without_claude_says_so_beforehand() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    credential_file brygga
    path=$(no_claude_path)
    out=$(printf 'brygga\n' | AGENT_PROFILE_ASSUME_TTY=1 USER=tester PATH="$path" \
        "$AP" remove brygga --purge 2>&1); status=$?
    if PATH="$path" command -v claude >/dev/null 2>&1; then
        fail "precondition: a claude is still on $path"; return
    fi
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "the 'claude' command is not on your PATH" || return
    assert_contains "$out" "holding that one file and nothing else" || return
    [ -f "$HOME/.claude-brygga/.credentials.json" ] || { fail "the credential file was deleted"; return; }
    [ -e "$HOME/.claude-brygga/projects" ] && fail "the sessions survived"
}

# A root another profile also names is not logged out, because that would
# sign the other profile out too.
case_purge_does_not_log_out_a_shared_root() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    handmade_profile torg "$HOME/.claude-brygga" "$HOME/data-torg"
    out=$(purge "brygga" brygga); status=$?
    assert_status 1 "$status" "$out" || return
    [ -f "$HOME/claude-calls" ] && { fail "it logged out a shared root" "$(cat "$HOME/claude-calls")"; return; }
    assert_contains "$out" "not logged out"
}

# What the confirmation screen promises, before the name is typed.
case_purge_says_beforehand_that_it_logs_out() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(purge "wrongname" brygga)
    assert_contains "$out" "Aborted" || return
    assert_contains "$out" "log out      CLAUDE_CONFIG_DIR='$HOME/.claude-brygga' claude auth logout" || return
    assert_contains "$out" "every chat transcript this profile has"
}

# ---------------------------------------------------------------------------
# What a purge checks afterwards
# ---------------------------------------------------------------------------

# Each item is read back off the disk and named: deleted when it was there,
# none when there never was one.
case_purge_checks_every_item_afterwards() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(purge "brygga" brygga)
    assert_contains "$out" "Checked afterwards:" || return
    assert_contains "$out" "deleted    config root  $HOME/.claude-brygga" || return
    assert_contains "$out" "deleted    sessions     1 session(s), with the config root" || return
    assert_contains "$out" "deleted    app data" || return
    assert_contains "$out" "none       launcher" || return
    assert_contains "$out" "deleted    registry" || return
    assert_contains "$out" "logged out login"
}

# A profile that never signed in has no login to end, and says none rather
# than claiming to have logged anything out.
case_purge_of_a_profile_never_signed_in_says_none() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    : > "$HOME/keychain"
    out=$(purge "brygga" brygga); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "none       login"
}

# The account's own chats are not on this machine, and the purge says so
# rather than letting "nothing is left" read as "the history is gone".
case_purge_names_what_stays_in_the_account() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(purge "brygga" brygga)
    assert_contains "$out" "Chats in the desktop app and on claude.ai are kept in the account itself."
}

# .agpin files hold only the name, so they stay, but each one is named with
# the command that deletes it.
case_purge_names_the_agpin_files_that_still_name_it() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    mkdir -p "$HOME/w/b"
    printf 'profile: brygga\n' > "$HOME/w/b/.agpin"
    "$AP" dir trust "$HOME/w/b" >/dev/null 2>&1
    out=$(purge "brygga" brygga)
    assert_contains "$out" ".agpin files that still name brygga" || return
    assert_contains "$out" "$HOME/w/b/.agpin" || return
    [ -f "$HOME/w/b/.agpin" ] || fail "the purge deleted an .agpin file"
}

# ---------------------------------------------------------------------------
# --dry-run
# ---------------------------------------------------------------------------

# Nothing changes: no logout, no delete, the registry entry stays, and it
# needs no terminal because it asks nothing.
case_purge_dry_run_changes_nothing() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    stand_ins
    out=$(AGENT_PROFILE_PLATFORM=Darwin USER=tester PATH="$HOME/fakebin:$PATH" \
        "$AP" remove brygga --purge --dry-run 2>&1 </dev/null); status=$?
    assert_status 0 "$status" "$out" || return
    [ -f "$HOME/claude-calls" ] && { fail "a dry run ran claude"; return; }
    [ -f "$HOME/.claude-brygga/projects/-U-m-brygga/s1.jsonl" ] || { fail "a dry run deleted a session"; return; }
    [ -d "$HOME/Library/Application Support/Claude-Brygga" ] || { fail "a dry run deleted the app data"; return; }
    [ -d "$HOME/Applications/Claude-Brygga.app" ] || { fail "a dry run deleted the launcher"; return; }
    [ -f "$HOME/.config/agent-profiles/brygga.conf" ] || { fail "a dry run unregistered the profile"; return; }
    grep -qxF "$(cred_service_for "$HOME/.claude-brygga")" "$HOME/keychain" || fail "a dry run logged out"
}

# It shows what the real purge would do, in the order it would do it.
case_purge_dry_run_shows_the_plan() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    out=$(USER=tester PATH="$HOME/fakebin:$PATH" "$AP" remove brygga --purge --dry-run 2>&1 </dev/null)
    assert_contains "$out" "Dry run: nothing was changed." || return
    assert_contains "$out" "CLAUDE_CONFIG_DIR='$HOME/.claude-brygga' claude auth logout" || return
    assert_contains "$out" "config root  $HOME/.claude-brygga" || return
    assert_contains "$out" "app data     $HOME/Library/Application Support/Claude-Brygga" || return
    assert_contains "$out" "launcher     $HOME/Applications/Claude-Brygga.app" || return
    assert_contains "$out" "registry     $HOME/.config/agent-profiles/brygga.conf" || return
    assert_contains "$out" "Chats in the desktop app and on claude.ai" || return
    assert_contains "$out" "Run it for real: agent-profile remove brygga --purge"
}

# What a purge would refuse is in the dry run too, with the reason, so there
# is no surprise on the day.
case_purge_dry_run_shows_what_it_would_refuse() {
    HOME=$(new_home); export HOME
    mkdir -p "$HOME/elsewhere"
    ln -s "$HOME/elsewhere" "$HOME/.claude-link"
    handmade_profile link "$HOME/.claude-link" "$HOME/data-link"
    stand_ins
    out=$(USER=tester PATH="$HOME/fakebin:$PATH" "$AP" remove link --purge --dry-run 2>&1 </dev/null); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Not deleted, and left exactly as it is:" || return
    assert_contains "$out" "it is a symlink" || return
    assert_contains "$out" "not logged out" || return
    [ -L "$HOME/.claude-link" ] || fail "a dry run touched the symlink"
}

# The plain form previews too: what an unregister would leave behind.
case_remove_dry_run_lists_what_would_be_left() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(plain brygga --dry-run); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "Dry run: nothing was changed. Without --dry-run, this would unregister brygga" || return
    assert_contains "$out" "rm -rf '$HOME/.claude-brygga'" || return
    assert_contains "$out" "remove brygga --purge --dry-run" || return
    [ -f "$HOME/.config/agent-profiles/brygga.conf" ] || fail "a dry run unregistered the profile"
}

# ---------------------------------------------------------------------------
# The login, when remove does not purge
# ---------------------------------------------------------------------------

# A plain remove never runs claude: it only unregisters, and prints the
# logout as the first way to end the login.
case_remove_never_logs_out() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    out=$(plain brygga)
    [ -f "$HOME/claude-calls" ] && { fail "a plain remove ran claude"; return; }
    assert_contains "$out" "CLAUDE_CONFIG_DIR='$HOME/.claude-brygga' claude auth logout"
}

# A plain remove off macOS names the file rather than a Keychain that is not
# there, and still deletes nothing.
case_remove_off_macos_names_the_credential_file() {
    HOME=$(new_home); export HOME
    retiring_profile brygga
    credential_file brygga
    out=$(plain_nokeychain brygga)
    assert_contains "$out" "rm -f '$HOME/.claude-brygga/.credentials.json'" || return
    assert_not_contains "$out" "security delete-generic-password" || return
    [ -f "$HOME/.claude-brygga/.credentials.json" ] || fail "remove deleted the credential"
}

# ---------------------------------------------------------------------------
# What doctor says afterwards
# ---------------------------------------------------------------------------

# What a bare remove leaves behind, so the case below cannot pass because
# there was nothing to find in the first place. This is also the argument for
# --purge: unregistering alone turns a tidy machine into two findings.
case_doctor_reports_what_a_bare_remove_leaves() {
    HOME=$(new_home); export HOME
    fake_osa "$HOME/fakebin"
    retiring_profile brygga
    retiring_profile torg
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    before=$(rm_doctor); status=$?
    assert_status 0 "$status" "$before" || return
    plain brygga >/dev/null
    out=$(rm_doctor); status=$?
    assert_status 2 "$status" || return
    assert_contains "$out" "D06" || return
    assert_contains "$out" "D14"
}

# The promise the README makes about offboarding, checked rather than
# asserted: once a profile is purged, the audit has nothing left to find.
case_doctor_is_quiet_after_a_purge() {
    HOME=$(new_home); export HOME
    fake_osa "$HOME/fakebin"
    retiring_profile brygga
    retiring_profile torg
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    purge "brygga" brygga >/dev/null
    out=$(rm_doctor); status=$?
    assert_status 0 "$status" "$out" || return
    assert_contains "$out" "No isolation problems found across 1 profile(s)."
}

# And the Keychain scan with it: the logout took the entry, so D12 has no
# orphan to count, and the other profile's login is untouched.
case_doctor_keychain_scan_is_quiet_after_a_purge() {
    HOME=$(new_home); export HOME
    fake_osa "$HOME/fakebin"
    retiring_profile brygga
    retiring_profile torg
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    purge "brygga" brygga >/dev/null
    grep -qxF "$(cred_service_for "$HOME/.claude-torg")" "$HOME/keychain" || \
        { fail "the other profile's login was removed"; return; }
    out=$(rm_doctor_mac); status=$?
    assert_status 0 "$status" "$out" || return
    assert_not_contains "$out" "D12"
}

# Where the logout failed, the entry is still there and D12 counts it, so the
# audit cannot report a clean machine while a login is left on it.
case_doctor_still_reports_a_keychain_entry_the_logout_left() {
    HOME=$(new_home); export HOME
    fake_osa "$HOME/fakebin"
    retiring_profile brygga
    retiring_profile torg
    register_applet brygga "$HOME/Applications/Claude-Brygga.app"
    printf '1\n' > "$HOME/claude-exit"
    purge "brygga" brygga >/dev/null
    out=$(rm_doctor_mac); status=$?
    assert_status 2 "$status" "$out" || return
    assert_contains "$out" "D12" || return
    assert_contains "$out" "1 Keychain credential entr(ies) belong to no known root" || return
    for rule in D04 D05 D06 D07 D13 D14 D15; do
        assert_not_contains "$out" "$rule" || return
    done
}

run_case "remove unregisters the profile"             case_remove_unregisters_the_profile
run_case "remove leaves every path alone"             case_remove_leaves_every_path_alone
run_case "remove names the root and its sessions"     case_remove_names_the_root_with_its_session_count
run_case "remove lists what is left, in order"        case_remove_lists_everything_left_in_order
run_case "remove prints a delete command per path"    case_remove_prints_the_delete_command_for_each_path
run_case "remove names the derived Keychain service"  case_remove_names_the_keychain_service_cred_info_derives
run_case "remove never calls security"                case_remove_never_calls_security
run_case "remove rejects an unknown profile"          case_remove_rejects_an_unknown_profile
run_case "remove needs a profile name"                case_remove_needs_a_profile_name
run_case "remove rejects an unknown option"           case_remove_rejects_an_unknown_option
run_case "--purge refuses without a terminal"         case_purge_refuses_when_stdin_is_not_a_terminal
run_case "--purge aborts on a mistyped name"          case_purge_aborts_on_a_mistyped_name
run_case "--purge aborts on a prefix of the name"     case_purge_aborts_on_a_prefix_of_the_name
run_case "--purge aborts on a different case"         case_purge_aborts_on_a_different_case
run_case "--purge aborts on an empty answer"          case_purge_aborts_on_an_empty_answer
run_case "--purge refuses a symlinked root"           case_purge_refuses_a_symlinked_root
run_case "--purge refuses a shared root"              case_purge_refuses_a_root_another_profile_claims
run_case "--purge refuses a non-canonical root"       case_purge_refuses_a_root_that_is_not_canonical
run_case "--purge refuses a root that is a file"      case_purge_refuses_a_root_that_is_not_a_directory
run_case "--purge leaves an unregistered launcher"    case_purge_leaves_a_launcher_the_registry_does_not_name
run_case "--purge deletes root, app data and applet"  case_purge_deletes_the_root_the_app_data_and_the_launcher
run_case "--purge leaves nothing beside the root"     case_purge_leaves_nothing_beside_the_root
run_case "--purge leaves another profile untouched"   case_purge_leaves_another_profile_untouched
run_case "--purge logs out pinned to the root"        case_purge_logs_out_pinned_to_the_root
run_case "an aborted --purge never logs out"          case_purge_aborted_never_logs_out
run_case "--purge on macOS ends logged out"           case_purge_on_macos_ends_with_the_keychain_entry_gone
run_case "--purge only asks the Keychain if"          case_purge_only_asks_the_keychain_whether_an_entry_exists
run_case "--purge off macOS logs out, root goes"      case_purge_off_macos_logs_out_and_deletes_the_root_whole
run_case "--purge on macOS logs out a file too"       case_purge_on_macos_logs_out_a_credential_file_too
run_case "--purge deletes a root logout recreated"    case_purge_deletes_a_root_the_logout_recreated
run_case "--purge with a failed logout says so"       case_purge_when_the_logout_fails_keeps_the_login_and_says_so
run_case "--purge failed logout on macOS"             case_purge_when_the_logout_fails_on_macos_names_the_keychain_entry
run_case "--purge without claude says so first"       case_purge_without_claude_says_so_beforehand
run_case "--purge does not log out a shared root"     case_purge_does_not_log_out_a_shared_root
run_case "--purge says beforehand it logs out"        case_purge_says_beforehand_that_it_logs_out
run_case "--purge checks every item afterwards"       case_purge_checks_every_item_afterwards
run_case "--purge with no login says none"            case_purge_of_a_profile_never_signed_in_says_none
run_case "--purge names what stays in the account"    case_purge_names_what_stays_in_the_account
run_case "--purge names .agpin files naming it"       case_purge_names_the_agpin_files_that_still_name_it
run_case "--purge --dry-run changes nothing"          case_purge_dry_run_changes_nothing
run_case "--purge --dry-run shows the plan"           case_purge_dry_run_shows_the_plan
run_case "--purge --dry-run shows refusals"           case_purge_dry_run_shows_what_it_would_refuse
run_case "remove --dry-run lists what is left"        case_remove_dry_run_lists_what_would_be_left
run_case "remove never logs out"                      case_remove_never_logs_out
run_case "remove off macOS names the file"            case_remove_off_macos_names_the_credential_file
run_case "doctor reports what a bare remove leaves"   case_doctor_reports_what_a_bare_remove_leaves
run_case "doctor is quiet after a purge"              case_doctor_is_quiet_after_a_purge
run_case "doctor Keychain scan quiet after purge"     case_doctor_keychain_scan_is_quiet_after_a_purge
run_case "doctor reports a login logout left"         case_doctor_still_reports_a_keychain_entry_the_logout_left
