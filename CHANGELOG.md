# Changelog

What changed in each release of `agent-profile` (`agpin`), newest first.

Each section is written by the release automation from the pull requests
merged since the release before it, grouped by the release label each one
carried. Pull requests labelled `release:none` (documentation, CI, tests) are
left out. How releases are cut is in
[Contributing](docs/CONTRIBUTING.md#cutting-a-release).

Releases up to and including 0.10.0 predate this file; their notes are on the
[releases page](https://github.com/mmsge/agent-profile-manager/releases).

## 0.11.0 (2026-11-30)

### Features

- Add teams: a per-profile switch for Claude Code's agent teams ([#102](https://github.com/mmsge/agent-profile-manager/pull/102))
- Add .agpin: pick the profile from the directory you are in ([#103](https://github.com/mmsge/agent-profile-manager/pull/103))

### Fixes

- Sign releases under the tag, and verify that before publishing ([#65](https://github.com/mmsge/agent-profile-manager/pull/65))
- Close twelve feature-gap findings in the tool and the sessions server ([#92](https://github.com/mmsge/agent-profile-manager/pull/92))
