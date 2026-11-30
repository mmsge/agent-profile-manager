# shellcheck shell=bash
# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck disable=SC2317  # every case is invoked indirectly by run_case
#
# tools/release-plan.sh: the version the release pull request proposes, and
# the changelog it writes. The workflows around it only fetch and push; every
# decision is made here, so it is tested here.

PLAN="$ROOT/tools/release-plan.sh"

# plan <args...>: the script under the interpreter the suite runs under.
plan() {
    "${BASH:-/bin/bash}" "$PLAN" "$@"
}

# prs <number|labels|title>...: TSV lines for stdin. The url is made up.
# Split on | because the label names themselves contain colons.
prs() {
    for _p in "$@"; do
        _n=${_p%%|*}; _rest=${_p#*|}
        _l=${_rest%%|*}; _t=${_rest#*|}
        printf '%s\t%s\t%s\thttps://example.test/pull/%s\n' "$_n" "$_l" "$_t" "$_n"
    done
}

case_level_is_the_largest_label() {
    out=$(prs "1|release:patch|a" "2|release:minor|b" "3|release:none|c" | plan level)
    assert_equals "minor" "$out" || return
    out=$(prs "1|release:patch|a" "2|release:major|b" | plan level)
    assert_equals "major" "$out"
}

case_level_is_none_when_nothing_is_released() {
    out=$(prs "1|release:none|a" "2|release:none|b" | plan level)
    assert_equals "none" "$out" || return
    out=$(printf '' | plan level)
    assert_equals "none" "$out"
}

case_an_unlabelled_pr_counts_as_a_patch() {
    out=$(prs "1||old" "2|release:none|docs" | plan level)
    assert_equals "patch" "$out"
}

case_other_labels_do_not_count() {
    out=$(prs "1|bug,documentation,release:none|a" | plan level)
    assert_equals "none" "$out"
}

case_bump_follows_semver() {
    assert_equals "0.11.0" "$(plan bump 0.10.0 minor)" || return
    assert_equals "0.10.1" "$(plan bump 0.10.0 patch)" || return
    assert_equals "1.0.0" "$(plan bump 0.10.3 major)" || return
    assert_equals "2.4.0" "$(plan bump 2.3.9 minor)" || return
    assert_equals "0.10.10" "$(plan bump 0.10.9 patch)"
}

case_bump_refuses_what_is_not_a_version() {
    for v in v0.10.0 0.10 0..1 0.10.0-rc1 ""; do
        out=$(plan bump "$v" minor 2>&1); status=$?
        assert_status 1 "$status" "bump '$v': $out" || return
    done
    out=$(plan bump 0.10.0 none 2>&1); status=$?
    assert_status 1 "$status" "$out"
}

case_section_groups_by_label() {
    out=$(prs "5|release:patch|Fix a thing" "6|release:minor|Add a thing" \
              "7|release:major|Rename a thing" "8|release:none|Docs" "9||Old" \
          | plan section 1.0.0 2026-12-01)
    assert_equals "## 1.0.0 (2026-12-01)

### Breaking changes

- Rename a thing ([#7](https://example.test/pull/7))

### Features

- Add a thing ([#6](https://example.test/pull/6))

### Fixes

- Fix a thing ([#5](https://example.test/pull/5))

### Other changes

- Old ([#9](https://example.test/pull/9))" "$out"
}

case_section_leaves_out_empty_groups() {
    out=$(prs "1|release:patch|Fix" | plan section 0.10.1 2026-12-01)
    assert_not_contains "$out" "### Features" || return
    assert_contains "$out" "### Fixes"
}

case_an_empty_labels_column_keeps_the_title() {
    # Two tabs in a row must not fold into one and shift the title left.
    out=$(prs "9||The title" | plan section 0.10.1 2026-12-01)
    assert_contains "$out" "- The title ([#9](https://example.test/pull/9))"
}

case_insert_puts_the_newest_first() {
    HOME=$(new_home); export HOME
    printf '# Changelog\n\nIntro.\n\n## 0.10.0 (2026-09-01)\n\nOld.\n' > "$HOME/CHANGELOG.md"
    printf '## 0.11.0 (2026-12-01)\n\n### Features\n\n- New\n' > "$HOME/section.md"
    out=$(plan insert "$HOME/CHANGELOG.md" "$HOME/section.md")
    assert_equals "# Changelog

Intro.

## 0.11.0 (2026-12-01)

### Features

- New

## 0.10.0 (2026-09-01)

Old." "$out"
}

case_insert_into_a_changelog_with_no_release_yet() {
    HOME=$(new_home); export HOME
    printf '# Changelog\n\nIntro.\n' > "$HOME/CHANGELOG.md"
    printf '## 0.11.0 (2026-12-01)\n\n- New\n' > "$HOME/section.md"
    out=$(plan insert "$HOME/CHANGELOG.md" "$HOME/section.md")
    assert_contains "$out" "Intro.

## 0.11.0 (2026-12-01)"
}

case_notes_are_one_versions_section() {
    HOME=$(new_home); export HOME
    printf '# Changelog\n\n## 0.11.0 (2026-12-01)\n\n### Features\n\n- New\n\n## 0.10.0 (2026-09-01)\n\nOld.\n' > "$HOME/CHANGELOG.md"
    out=$(plan notes "$HOME/CHANGELOG.md" 0.11.0)
    assert_equals "### Features

- New" "$(printf '%s\n' "$out" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')" || return
    assert_not_contains "$out" "Old."
}

case_notes_for_a_version_without_a_section_are_empty() {
    HOME=$(new_home); export HOME
    printf '# Changelog\n\n## 0.10.0 (2026-09-01)\n\nOld.\n' > "$HOME/CHANGELOG.md"
    assert_equals "" "$(plan notes "$HOME/CHANGELOG.md" 0.11.0)" || return
    assert_equals "" "$(plan notes "$HOME/nowhere.md" 0.11.0)"
}

case_label_check_wants_exactly_one() {
    out=$(plan label-check "bug,release:minor" 2>&1); status=$?
    assert_status 0 "$status" "$out" || return
    out=$(plan label-check "bug" 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "no release label" || return
    out=$(plan label-check "" 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    out=$(plan label-check "release:minor,release:patch" 2>&1); status=$?
    assert_status 1 "$status" "$out" || return
    assert_contains "$out" "has 2 release labels"
}

case_label_check_explains_every_label() {
    out=$(plan label-check "" 2>&1)
    for l in release:major release:minor release:patch release:none; do
        assert_contains "$out" "$l" || return
    done
}

case_the_changelog_points_at_how_releases_are_cut() {
    # CHANGELOG.md links into CONTRIBUTING.md; the link checker covers the
    # anchor, this covers the file being where the release workflow reads it.
    [ -f "$ROOT/CHANGELOG.md" ] || { fail "no CHANGELOG.md at the root"; return; }
    assert_contains "$(cat "$ROOT/CHANGELOG.md")" "docs/CONTRIBUTING.md#cutting-a-release"
}

run_case "level is the largest label"                     case_level_is_the_largest_label
run_case "level is none when nothing is released"         case_level_is_none_when_nothing_is_released
run_case "an unlabelled pull request counts as a patch"   case_an_unlabelled_pr_counts_as_a_patch
run_case "other labels do not count"                      case_other_labels_do_not_count
run_case "bump follows semantic versioning"               case_bump_follows_semver
run_case "bump refuses what is not a version"             case_bump_refuses_what_is_not_a_version
run_case "the section groups by label"                    case_section_groups_by_label
run_case "the section leaves out empty groups"            case_section_leaves_out_empty_groups
run_case "an empty labels column keeps the title"         case_an_empty_labels_column_keeps_the_title
run_case "insert puts the newest release first"           case_insert_puts_the_newest_first
run_case "insert into a changelog with no release yet"    case_insert_into_a_changelog_with_no_release_yet
run_case "notes are one version's section"                case_notes_are_one_versions_section
run_case "notes for a version without a section are empty" case_notes_for_a_version_without_a_section_are_empty
run_case "label-check wants exactly one"                  case_label_check_wants_exactly_one
run_case "label-check explains every label"               case_label_check_explains_every_label
run_case "the changelog points at how releases are cut"   case_the_changelog_points_at_how_releases_are_cut
