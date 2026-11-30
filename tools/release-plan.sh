#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# release-plan.sh: the decisions behind a release, kept apart from GitHub so
# the suite can test them.
#
# .github/workflows/release-pr.yml gathers the pull requests merged since the
# last tag and feeds them in here; this script decides the next version and
# writes the changelog section. It never talks to the network. Every pull
# request is one line on stdin, tab separated:
#
#   <number> TAB <labels, comma separated> TAB <title> TAB <url>
#
# Commands:
#
#   level                     the bump the pull requests ask for: major,
#                             minor, patch or none
#   bump <version> <level>    the version after <version> at that level
#   section <version> <date>  the CHANGELOG.md section for those pull requests
#   insert <changelog> <file> <changelog> with the section in <file> put above
#                             the newest existing release, on stdout
#   notes <changelog> <version>
#                             the body of that version's section, without its
#                             heading, for the GitHub release notes; prints
#                             nothing when the version has no section
#   label-check <labels>      exits 0 when exactly one release:* label is
#                             among the comma-separated labels, and says what
#                             is wrong otherwise
#
# The rule is semantic versioning, applied the same way at 0.x as at 1.x:
# release:major moves X and zeroes Y and Z, release:minor moves Y and zeroes
# Z, release:patch moves Z. release:none leaves the pull request out of the
# version and out of the changelog. A pull request with no release label at
# all, which only happens to ones merged before labels were required, counts
# as a patch and is listed under "Other changes", so it is neither lost nor
# allowed to move the version further than a fix would.

set -u

SELF="${0##*/}"

die() {
    printf '%s: %s\n' "$SELF" "$*" >&2
    exit 1
}

# pr_level <labels>: the level one pull request asks for.
pr_level() {
    case ",$1," in
        *,release:major,*) printf 'major\n' ;;
        *,release:minor,*) printf 'minor\n' ;;
        *,release:patch,*) printf 'patch\n' ;;
        *,release:none,*)  printf 'none\n' ;;
        *)                 printf 'unlabelled\n' ;;
    esac
}

# us_fields: stdin with each tab turned into the ASCII unit separator. Tab
# counts as whitespace to read, which folds two tabs into one, so an empty
# labels column would shift the title into it. The unit separator does not.
US=$(printf '\037')
us_fields() {
    tr '\t' '\037'
}

rank() {
    case "$1" in
        major) printf '3\n' ;;
        minor) printf '2\n' ;;
        patch|unlabelled) printf '1\n' ;;
        *) printf '0\n' ;;
    esac
}

cmd_level() {
    _best=$(us_fields | while IFS=$US read -r _n _labels _title _url || [ -n "${_n:-}" ]; do
        [ -n "${_n:-}" ] || continue
        rank "$(pr_level "$_labels")"
    done | sort -n | tail -1)
    case "${_best:-0}" in
        3) printf 'major\n' ;;
        2) printf 'minor\n' ;;
        1) printf 'patch\n' ;;
        *) printf 'none\n' ;;
    esac
}

cmd_bump() {
    [ $# -eq 2 ] || die "usage: $SELF bump <version> <major|minor|patch>"
    case "$1" in
        *[!0-9.]*|*..*|.*|*.) die "'$1' is not a version like 0.10.0" ;;
    esac
    _x=$(printf '%s' "$1" | cut -d. -f1)
    _y=$(printf '%s' "$1" | cut -d. -f2)
    _z=$(printf '%s' "$1" | cut -d. -f3)
    [ -n "$_x" ] && [ -n "$_y" ] && [ -n "$_z" ] || die "'$1' is not a version like 0.10.0"
    case "$2" in
        major) printf '%s.0.0\n' "$((_x + 1))" ;;
        minor) printf '%s.%s.0\n' "$_x" "$((_y + 1))" ;;
        patch) printf '%s.%s.%s\n' "$_x" "$_y" "$((_z + 1))" ;;
        *) die "level is major, minor or patch, not '$2'" ;;
    esac
}

# group <level> <heading>: the lines of stdin at that level, under a heading,
# or nothing when there are none.
group() {
    _g_lines=$(us_fields | while IFS=$US read -r _n _labels _title _url || [ -n "${_n:-}" ]; do
        [ -n "${_n:-}" ] || continue
        [ "$(pr_level "$_labels")" = "$1" ] || continue
        if [ -n "$_url" ]; then
            printf -- '- %s ([#%s](%s))\n' "$_title" "$_n" "$_url"
        else
            printf -- '- %s (#%s)\n' "$_title" "$_n"
        fi
    done)
    [ -n "$_g_lines" ] || return 0
    printf '\n### %s\n\n%s\n' "$2" "$_g_lines"
}

cmd_section() {
    [ $# -eq 2 ] || die "usage: $SELF section <version> <date>"
    _in=$(cat)
    printf '## %s (%s)\n' "$1" "$2"
    printf '%s\n' "$_in" | group major "Breaking changes"
    printf '%s\n' "$_in" | group minor "Features"
    printf '%s\n' "$_in" | group patch "Fixes"
    printf '%s\n' "$_in" | group unlabelled "Other changes"
}

cmd_insert() {
    [ $# -eq 2 ] || die "usage: $SELF insert <changelog> <section-file>"
    [ -f "$1" ] || die "no changelog at $1"
    [ -f "$2" ] || die "no section at $2"
    # Above the first release heading, so the newest release comes first and
    # the file's own introduction stays where it is. A file with no release
    # yet gets the section at the end.
    awk -v section="$2" '
        !done && /^## / {
            while ((getline line < section) > 0) print line
            print ""
            done = 1
        }
        { print }
        END {
            if (!done) {
                print ""
                while ((getline line < section) > 0) print line
            }
        }
    ' "$1"
}

cmd_notes() {
    [ $# -eq 2 ] || die "usage: $SELF notes <changelog> <version>"
    [ -f "$1" ] || return 0
    awk -v v="$2" '
        /^## / {
            if (inside) exit
            split($0, words, " ")
            if (words[2] == v) { inside = 1; next }
        }
        inside { print }
    ' "$1" | sed '/./,$!d'
}

cmd_label_check() {
    [ $# -eq 1 ] || die "usage: $SELF label-check <labels>"
    _found=""
    _count=0
    _ifs=$IFS
    IFS=','
    for _l in $1; do
        case "$_l" in
            release:major|release:minor|release:patch|release:none)
                _count=$((_count + 1))
                _found="$_found $_l"
                ;;
        esac
    done
    IFS=$_ifs
    if [ "$_count" -eq 1 ]; then
        printf 'Release label:%s\n' "$_found"
        return 0
    fi
    if [ "$_count" -eq 0 ]; then
        printf 'This pull request has no release label.\n'
    else
        printf 'This pull request has %s release labels:%s. It needs exactly one.\n' "$_count" "$_found"
    fi
    printf 'Add one of these, so the next release knows what it contains:\n'
    printf '  release:major  a breaking change: something that worked stops working\n'
    printf '  release:minor  a new feature, backwards compatible\n'
    printf '  release:patch  a fix\n'
    printf '  release:none   nothing a user of the tool sees: docs, CI, tests\n'
    return 1
}

[ $# -ge 1 ] || die "usage: $SELF level|bump|section|insert|notes|label-check ..."
_cmd="$1"; shift
case "$_cmd" in
    level)       cmd_level "$@" ;;
    bump)        cmd_bump "$@" ;;
    section)     cmd_section "$@" ;;
    insert)      cmd_insert "$@" ;;
    notes)       cmd_notes "$@" ;;
    label-check) cmd_label_check "$@" ;;
    *)           die "unknown command '$_cmd'" ;;
esac
