# Verified facts

Everything `agent-profile` depends on behaviourally, what the evidence for it
is, and when it was last checked. Claude Code changes monthly and several of
these behaviours are undocumented, so this file is the thing that stops the
tool quietly rotting.

`agent-profile verify` re-checks the ones that can be checked automatically and
tells you which it could not. Run it after an agent update, then update this
file if anything moved.

**Last full review:** 2026-09-07, against Claude Code **2.1.263** and Claude
Desktop **1.46388.4**, on macOS 26.6.2. F01 and F13-F18 were established
separately, during the Tide and Highsoft migrations, on Claude Desktop
**1.44121.4** and Claude Code **2.1.227**. Those are older versions, so read
those facts as a floor rather than a ceiling: they were true at 2.1.227 and
nothing since has contradicted them.

Status values:

| Status | Meaning |
| --- | --- |
| `VERIFIED` | Observed directly, on a real config root or in current documentation |
| `DOCUMENTED` | Stated in current documentation, not independently observed |
| `UNVERIFIED` | Not yet checked. Run the probe |
| `REASONED` | Argued from a verified fact, not directly testable without cost |
| `MOOT` | The question stopped mattering. Kept so the number is not reused |

---

## Claude Code

### F01 Does the desktop app's embedded Claude Code honour `CLAUDE_CONFIG_DIR`?

**Status:** `VERIFIED` 2026-09-07 against Claude Desktop 1.44121.4 and Claude
Code 2.1.227. Answer: **yes**, from the app's process environment.

Established on the target machine during the Tide and Highsoft migrations, and
confirmed twice, once per account. Before the change, a desktop Code session
opened for the Tide account wrote its transcript into `~/.claude/projects/`.
After the app was launched with the variable in its process environment, the
same test wrote under the pinned root and left nothing under `~/.claude`.

This is the fact the whole desktop half rests on, and it is what makes F13 the
mechanism rather than a curiosity: the app has no need of a wrapper script, an
environment editor or a hand-built bundle, because the variable arrives in its
environment and the embedded Claude Code reads it there.

The docs say only that on macOS the app "reads your shell profile, such as
`~/.zshrc` or `~/.bashrc`, to extract `PATH` and a fixed set of Claude Code
variables, but other variables you export there are not picked up"
([desktop](https://code.claude.com/docs/en/desktop)). That set is not
published, and this fact is about the process environment rather than the shell
profile, so the two do not conflict.

**How to re-check:** launch a profile with `agent-profile desktop <name>`,
start a Code session in the app, then run the leak test:

```sh
find "$HOME"/.claude* -name '*.jsonl' -mmin -3
```

The path it prints is the root actually in use.

### F02 Does the app's local environment editor set `CLAUDE_CONFIG_DIR` early enough?

**Status:** `MOOT`. It only ever mattered if F01 was negative, and F01 is
positive. The heading is kept because F-numbers are referenced by hand from
`agent-profile verify`, the README and the test suite, so the number must not
be reused.

For the record, the editor is per app data directory: environment dropdown,
hover **Local**, gear icon. Nothing in this tool touches it.

### F03 What is the Keychain service and account naming for a non-default root?

**Status:** `VERIFIED` 2026-09-07 against 2.1.263, from the implementation and
confirmed against real entries.

**Established in a session that ran in parallel with the migrations, and not
yet cross-checked against them.** The migration notes still list the Keychain
naming as unknown, simply because neither session saw the other. The evidence
below is the stronger of the two, so it stands; `tools/probe-claude-desktop.sh`
re-reads these three entries on the machine so the two records are reconciled
rather than merely assumed compatible.

The service name is built as:

```
"Claude Code" + OAUTH_FILE_SUFFIX + "-credentials" + suffix
```

`OAUTH_FILE_SUFFIX` is empty by default (`-custom-oauth` and `-local-oauth`
exist for other sign-in modes). `suffix` is empty when `CLAUDE_CONFIG_DIR` is
unset, and otherwise a dash followed by the **first 8 hex characters of
sha256** over the **NFC-normalized raw value of the variable**. The account is
`$USER`.

Confirmed against three real entries on the target machine:

| Path | sha256[:8] | Present |
| --- | --- | --- |
| `/Users/markus.mg/.claude` | `1c128223` | yes |
| `/Users/markus.mg/.claude-bouvet` | `2241c977` | yes |
| `/Users/markus.mg/.claude-tide` | `4c36052e` | yes |

Two consequences the audit depends on.

**The suffix is present whenever the variable is set at all**, not when it
differs from the default. So `CLAUDE_CONFIG_DIR=~/.claude` is a *different
login* from leaving it unset, stored under a different entry. This is the
credential half of F10, and D11 reports it.

**The hash covers the literal string, not a resolved path.** A trailing slash,
a relative path or a non-NFC spelling is a different login. That is why `new`
normalizes a root before storing it, and why D10 reports a stored root that is
not in canonical form.

D05 uses this to check a credential exactly, with
`security find-generic-password -s <service> -a $USER`, discarding the output
and reading only the exit status. Never `-g`, so no secret is touched.

### F04 What does `~/Applications/Claude Code URL Handler.app` launch?

**Status:** `VERIFIED` 2026-09-07. It is a leak path.

Established in the same parallel session as F03, and carries the same caveat:
the migration notes still list it as untested. The probe re-reads the bundle
identifier and executable for that reason.

Bundle identifier `com.anthropic.claude-code-url-handler`, claiming the
`claude-cli` URL scheme, executing a Mach-O binary at `Contents/MacOS/claude`.

It is launched by LaunchServices, which passes no environment from any shell,
so a `claude-cli://` link cannot carry a config root and opens against the
default root whatever this tool has configured.

D09 reports the handler's presence for this reason. There is no fix available
from this tool: the remedy is to open a project through a pinned shell rather
than by clicking a link.

**This does not condemn `open`.** The handler leaks because a URL carries no
place to put a variable, not because launching through LaunchServices makes one
impossible. `open --env` injects one explicitly (F13), which is exactly why the
desktop launcher uses `open` and not the app binary. Exec'ing the binary from
an interactive shell is the route that fails outright (F15).

### F05 Does an app update replace or relocate the Claude binary?

**Status:** baseline recorded 2026-09-07. Needs a second reading after an
update to answer the question.

| | |
| --- | --- |
| Bundle | `/Applications/Claude.app` |
| `CFBundleShortVersionString` | 1.46388.4 |
| `CFBundleExecutable` | Claude |
| Binary | `/Applications/Claude.app/Contents/MacOS/Claude` |
| inode | 29735765 |
| size | 120064 |

The path is the conventional one and the executable name is stable in the
bundle metadata, so resolving it through `CFBundleExecutable` rather than
hard-coding `Claude` is the cheap safeguard. Re-run the probe after the next
desktop update and compare.

This matters less than it did. `desktop` and the applets generated by `app`
launch with `open -n -a /Applications/Claude.app`, which resolves the bundle
rather than a binary inside it, so no executable path is hard-coded anywhere on
the launch path. The reading is kept because the probe still needs to know
whether a bundle moved.

### F06 Can a config root be relocated without losing its login?

**Status:** `REASONED`, answer: **no**.

It follows from F09: the credential is keyed to the root path, so a root at a
new path reads a different Keychain entry and a different `.credentials.json`.

Not tested directly, because confirming it costs a real login. That is why the
tool has no `rename` and no `move`, and why `new` refuses to repoint an
existing profile rather than silently relocating it.

### F07 What identifies the signed-in account for a root?

**Status:** `VERIFIED` 2026-09-07 against 2.1.263.

`<root>/.claude.json` holds an `oauthAccount` object with `emailAddress`,
`accountUuid` and `organizationUuid`. Observed directly on a live root.

`organizationUuid` is the better discriminator when one person holds accounts
at several organisations, so `list` reports both.

Independently confirmed during the migrations, which read
`oauthAccount.emailAddress` out of two live roots to label them. `email` and
then `accountUuid` are the fallbacks if the field is ever absent.

**Re-checked by:** `agent-profile verify`, automatically.

### F08 A config root owns almost everything

**Status:** `DOCUMENTED`.

Setting `CLAUDE_CONFIG_DIR` moves `settings.json`, `projects/` (transcripts and
auto memory), `commands/`, `skills/`, `agents/`, `plugins/`, `plans/`,
`backups/`, `.credentials.json` and `.claude.json` under it. "If you set
`CLAUDE_CONFIG_DIR`, every `~/.claude` path on this page lives under that
directory instead"
([.claude directory](https://code.claude.com/docs/en/claude-directory)).

The [env-vars](https://code.claude.com/docs/en/env-vars) entry explicitly
blesses this use: "Useful for running multiple accounts side by side."

### F09 Credentials are keyed to the config root path

**Status:** `DOCUMENTED`, quoted verbatim.

"If you've set the `CLAUDE_CONFIG_DIR` environment variable, Claude Code keeps
the `.credentials.json` file under that directory instead, including the file
the macOS fallback writes, and keys the macOS Keychain entry to that directory
too, so a session with a different `CLAUDE_CONFIG_DIR` reads a different entry."
([authentication](https://code.claude.com/docs/en/authentication))

Two consequences the whole design rests on: separate roots give genuinely
separate logins, and moving a root invalidates its login (F06).

### F10 Setting the variable to the default path is not a no-op

**Status:** `VERIFIED` 2026-09-07 against 2.1.263.

Running the CLI with `CLAUDE_CONFIG_DIR` pointed at a throwaway root wrote
`.claude.json` and `backups/` **inside that root**. So the state file does move
under the variable, and `CLAUDE_CONFIG_DIR=~/.claude` produces a different
layout from leaving the variable unset.

F03 shows the same split applies to credentials: the hashed Keychain entry
exists whenever the variable is set, including when it is set to the default
path, and that is a separate login from the unsuffixed entry.

Independently confirmed on disk during the migrations, which found three state
files coexisting: `~/.claude.json` at 104 KB written by unpinned invocations
including the desktop app, `~/.claude/.claude.json` at 45 KB written by an alias
that set `CLAUDE_CONFIG_DIR=~/.claude` and **holding a different account**, and
`~/.claude-tide/.claude.json` alongside them. Two files, two accounts, one
directory apart.

This is why `doctor` never treats "pinned to the default root" as equivalent to
"unpinned", and why D01 and D11 are separate rules with separate causes.

**The converse costs the audit a rule.** A profile registered *at* the default
root writes to exactly where an unpinned run writes, in the same layout. On
disk the two are then indistinguishable, so D01 cannot fire for that agent ever
again and `doctor` sees less than it appears to. It is not a defect and there
is no setting that recovers it; it follows from this fact.

Nor can it be undone by moving the root, because of F06. So `new` says it
plainly at registration time, while it is still a choice, and D02 and D03
become the only rules still watching unpinned use. Observed on a real machine,
where one of three accounts lives at `~/.claude`.

### F11 Transcripts record their own working directory

**Status:** `VERIFIED` 2026-09-07 against 2.1.263.

Every `user`, `assistant` and `attachment` record in
`<root>/projects/<dir>/<session-id>.jsonl` carries `cwd` as an absolute path,
alongside `version`, `gitBranch` and `sessionId`. Observed directly: encoded
directory `-home-user-claude-profile-manager`, recorded `cwd`
`/home/user/claude-profile-manager`.

**This is what `doctor`'s D03 rests on.** If `cwd` ever disappears from
transcripts, D03 stops detecting cross-root leakage and would pass silently,
which is the worst possible failure for this tool. `verify` checks it
explicitly for that reason.

**Re-checked by:** `agent-profile verify`, automatically.

### F12 A project directory name is not decodable

**Status:** `DOCUMENTED` and `VERIFIED`.

"`<project>` is your working directory path with non-alphanumeric characters
replaced by `-`", truncated to 200 characters with a hash appended past that
([sessions](https://code.claude.com/docs/en/sessions)).

So `my_repo`, `my-repo` and `my.repo` all encode identically. The mapping is
many-to-one and cannot be inverted. Never try; read `cwd` (F11) instead.

`CLAUDE_CODE_PROJECT_DIR_NAME` (Claude Code 2.1.234 or later) additionally lets
a session name its project directory outright, with no relation to any path
([env-vars](https://code.claude.com/docs/en/env-vars)). `doctor`'s D08 reports
when it sees one, because the name then says nothing at all.

**Re-checked by:** `agent-profile verify`, automatically.

### F13 `open --env` injects a variable through launchd

**Status:** `VERIFIED` 2026-09-07. This is the entire desktop mechanism.

macOS `open` takes environment variables directly. Verbatim from `open --help`
on the target machine, typo included:

```
--env VAR      Add an enviroment variable to the launched process, where VAR is
               formatted AAA=foo or just AAA for a null string value.
```

**`--env` must come before `--args`**, because everything after `--args` is
passed to the application rather than to `open`. Get the order wrong and the
app launches unpinned while looking correct, which is the exact failure this
tool exists to prevent. That is why the ordering is asserted in the test suite
rather than only commented.

The working form, as the `do shell script` line of an AppleScript applet:

```applescript
do shell script "open -n -a \"/Applications/Claude.app\" --env \"CLAUDE_CONFIG_DIR=/Users/<user>/.claude-tide\" --args --user-data-dir=\"/Users/<user>/Library/Application Support/Claude-Tide\" > /dev/null 2>&1 &"
```

Verified twice, for two separate accounts. `open` hands off to launchd, so the
app is fully detached: it needs no `nohup`, and it survives closing the
terminal that started it.

Note what this does *not* say. `open` passes nothing it inherits from the
invoking shell; a variable reaches the app only because `--env` puts it there
explicitly. Both halves matter, and confusing them is what produced the wrong
sentence F04 used to carry.

**Re-checked by:** `agent-profile verify`, automatically. If `--env` ever
disappears, `desktop`, `app` and D13 are all invalid at once, so `verify`
reports it as broken rather than unchecked.

### F14 A bundle whose executable is a shell script does not launch

**Status:** `VERIFIED` 2026-09-07. Answer: **do not re-attempt this.**

A hand-built `.app` with `CFBundleExecutable` pointing at a `#!/bin/bash`
script fails on current macOS. The Dock icon bounces indefinitely and never
launches, and macOS raises "Support Ending for Intel-based Apps - This version
of 'Claude' will not open in a future release of macOS."

A shell script has no Mach-O header, so LaunchServices cannot determine the
bundle's architecture and treats it as Intel. The wrapper's launch identity
also conflicts with the app it `exec`s, so the launch never completes. An
`X-Y-Z` architecture key in `Info.plist` does not fix it.

AppleScript applets are the launcher form that works. They launch cleanly and
appear in the Dock. This is why `app` generates and patches applets with
`osacompile` rather than assembling a bundle, and why it will never grow a
`--bundle` mode.

### F15 The app binary cannot be launched from an interactive shell

**Status:** `VERIFIED` 2026-09-07.

```sh
CLAUDE_CONFIG_DIR=... /Applications/Claude.app/Contents/MacOS/Claude --user-data-dir=... &
```

produces `zsh: error on TTY read: Input/output error`, then `1 jobs SIGHUPed`,
and the shell exits, killing the app. It inherits the terminal's stdin and
Electron does not tolerate that.

Fully detaching it (`nohup`, `</dev/null`, `disown`) would work, but F13 means
the tool never needs this path, so it does not have one.

### F16 The desktop Code pane does not render a custom status line

**Status:** `VERIFIED` 2026-09-07.

Tested directly with a working `statusLine` command configured in a root: the
bar appears in terminal sessions and is absent in the desktop app.

So a status line is a **terminal-only** identity indicator, and anything
promising a visible per-root label has to scope itself to the terminal and say
so. The desktop needs a different tell, and today that is the leak test under
F01 plus the applet audit in D13.

Two related negatives from the same investigation, worth recording because both
look plausible and neither works:

- A status line script that lives inside a config root is tamper-proof by
  construction: it can only run while that root is in use, so its label cannot
  name the wrong account. That property is real and is why the status line is
  the right terminal mechanism.
- The **zsh prompt cannot** show the pinned root when the pin is per-command
  (`CLAUDE_CONFIG_DIR=... claude`), because the variable never enters the shell
  and the prompt only redraws after the command exits. A prompt indicator
  requires actually pinning the shell, which is `agent-profile env` or
  `agent-profile shell`, not `agent-profile run`. This is what
  `which --label` is for, and it exits non-zero when unpinned precisely so an
  unpinned shell shows nothing rather than something stale.

### F17 Each app profile carries its own Claude Code

**Status:** `VERIFIED` 2026-09-07.

The desktop app downloads its own copy of Claude Code per `--user-data-dir`,
at `<app data dir>/claude-code/<version>/`. Observed:
`.../Claude-Tide/claude-code/2.1.258/` while the CLI on the same machine was
2.1.227.

So app profiles are version-independent of each other **and** of the CLI, and
there is no single "Claude Code version" for a machine. Anything reporting one
number would be misleading. It also means each app profile updates on its own
schedule, so an assumption can break for one profile and hold for the rest.

### F18 A profile has two identities and they can disagree

**Status:** `VERIFIED` 2026-09-07.

`--user-data-dir` selects the app's own login. `CLAUDE_CONFIG_DIR` selects the
config root its embedded Claude Code writes to. They are independent.

During the leak, `--user-data-dir` was working correctly the whole time: the
app's login showed the right account while its Claude Code sessions were
writing into another account's root. The app said Tide and meant it, and the
transcripts still went somewhere else.

So "the app says Tide" is not evidence that Code is pinned, and any report that
shows one identity must show the other beside it. `explain` states this, and it
is why `new` records `app_data` and `root` as two separate registry keys rather
than deriving one from the other.

### F26 Agent teams are one variable, and the desktop app has none

**Status:** `DOCUMENTED` 2026-09-24 for the switch, its reach and the desktop
gap, quoted verbatim. `UNVERIFIED` for a second `--env` on one `open` line.

This is the fact `teams` rests on. Claude Code's agent teams, one session
leading several teammate sessions, are off unless one variable says
otherwise, and the documentation names both places it can be set:

"Agent teams are experimental and disabled by default. Enable them by setting
`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` in your settings.json or environment.
Without that variable, no team is set up at session start, no team directories
are written, and Claude does not spawn or propose teammates."
([agent teams](https://code.claude.com/docs/en/agent-teams))

The process environment is the one this tool already controls per profile,
which is why `teams` puts the variable there rather than into the root's
`settings.json`. Four consequences, each from the same page:

- **The desktop app is out.** From the desktop page: "Agent teams:
  coordinated teams, where Claude as the team lead assigns tasks to teammates
  from a shared task list, are available in the CLI, not in Desktop."
  ([desktop](https://code.claude.com/docs/en/desktop)). So `desktop` and
  `app` do not carry the variable, on purpose: an applet line carrying a
  variable the app ignores would be a launcher claiming more than it does,
  and D13 audits that line.
- **Only interactive sessions.** "Spawning teammates also requires an
  interactive session. In non-interactive mode with the `-p` flag, including
  Agent SDK sessions, Claude doesn't spawn teammates." A pinned `claude -p`
  carries the variable and ignores it.
- **A settings file wins over the export.** Under "Claude spawns teammates
  instead of subagents": "Setting the variable to `0` in your user
  `settings.json` overrides a shell export." So a root whose `settings.json`
  sets it to `0` stays off however the profile is switched, and this tool
  does not read the root to say so: settings-content validation is on the
  not-built list in `docs/DESIGN.md`.
- **It changes ordinary delegation.** "Enabling agent teams also changes
  ordinary delegation. Claude may name a subagent on its own, and while agent
  teams are enabled, a subagent that Claude names launches as a teammate, so
  teams can form even when you didn't ask for one." This is why `teams
  --explain` says so before the switch is thrown.

Where a team's files land is the same page: "Team config:
`~/.claude/teams/{team-name}/config.json`" and "Task list:
`~/.claude/tasks/{team-name}/`". The `tasks/` directory is listed on the
`.claude` directory page, which F08 quotes as moving under `CLAUDE_CONFIG_DIR`
whole, so a team's task list stays inside its profile's root. `teams/` is not
on that page; it is removed when the session ends, and nothing here depends
on where it lived.

**The one unverified part.** `code` and `idea` carry the switch as a second
`--env` on the same `open` line, before `--args`. F13 quotes `open --help`
on `--env` as a single flag and says nothing about repeating it. Nothing has
checked on a Mac that the second `--env` reaches the process as the first
does. If it does not, the IDE launches with the root pinned and agent teams
off, which is safe, and the switch is silently short of what `teams`
claims for `code` and `idea`.

**How to re-check.** On a Mac, with agent teams on for a profile, launch an
IDE with `agpin code <profile>` and, in a Claude Code session inside it, ask
for a teammate. A teammate appearing means the second `--env` arrived. Or,
without an IDE, launch any application that shows its environment:

```sh
open -n -a Terminal --env A=1 --env B=2
env | grep -E '^(A|B)='
```

Both lines printing means `--env` repeats. Change the status above to
`VERIFIED` with the date and macOS version, or, if only `A` prints, open an
issue: `code` and `idea` then need a different way to carry the switch.

### F27 `claude auth logout` deletes the login for the pinned root

**Status:** `VERIFIED` 2026-12-15 on Linux against Claude Code **2.1.347**,
for the credential file. `UNVERIFIED` on macOS, for the Keychain entry.

This is the fact `remove --purge` rests on when it logs a profile out. The
command is the agent's own: `claude auth --help` lists `login`, `logout` and
`status`, and `claude auth logout --help` describes it as "Log out from your
Anthropic account", with no options.

Observed in throwaway roots, each run with `env -i` so that no variable from
the machine could reach it, and `CLAUDE_CONFIG_DIR` set to the root:

- **It deletes the credential file in the pinned root.** A root holding a
  `.credentials.json` (a stand-in, not a real token) lost that file and
  nothing else of what it held. The command printed `Successfully logged out
  from your Anthropic account.` and exited 0.
- **It succeeds when there is nothing to log out.** Run again on the same
  root, it printed the same line and exited 0. So the exit status says the
  command ran, not that a login existed, and the tool reads the login back
  instead of trusting it.
- **It creates a missing root.** Pinned to a path that did not exist, it
  created the directory with a `.claude.json` and a `backups/` directory in
  it. That is why a purge deletes the root again when the logout recreated it.
- **It needs no network.** Under `env -i` the machine's proxy was gone, so no
  request could have left, and it still succeeded. Nothing here shows a token
  being revoked on Anthropic's side; what it does is remove the login from
  this machine.

`claude auth status --json` was not usable as a check in that environment: it
reported `loggedIn: true` from a credential the host supplied outside the
root, before and after. The tool therefore checks the login the way doctor
does, by the file's existence and the Keychain entry's existence.

**The unverified part.** On a Mac the login is the Keychain entry
`Claude Code-credentials-<hash>` (F09), and nothing has yet watched
`claude auth logout` delete it. A purge does not depend on it: it looks the
entry up afterwards, by name and existence only, and reports `STILL HERE`
and exits non-zero if the logout left it.

**How to re-check.** On a Mac, with a throwaway profile that has signed in:

```sh
R=$(agpin path throwaway)
S="Claude Code-credentials-$(printf '%s' "$R" | shasum -a 256 | cut -c1-8)"
security find-generic-password -s "$S" -a "$USER" >/dev/null && echo present
CLAUDE_CONFIG_DIR="$R" claude auth logout
security find-generic-password -s "$S" -a "$USER" >/dev/null || echo gone
```

`present` then `gone` means the logout deletes the Keychain entry: change the
status above to `VERIFIED` with the date and versions. `present` twice means
it does not, and a purge on a Mac will report the login as `STILL HERE`;
open an issue.

---

## IDE extensions

The Claude Code extensions for VS Code, Cursor and the JetBrains IDEs are a
launch path of their own: they start a Claude Code session from inside the IDE,
so the shell guard is not involved and the desktop launcher is not involved
either. F19 to F21 are what this tool needs to know about them.

**How this section was established.** No IDE was installed on the machine that
wrote it, and it was not macOS, so nothing here was observed at runtime.
Everything below was read out of the shipped artifacts themselves, downloaded
and unpacked on 2026-09-09:

| Artifact | Version | Where it came from |
| --- | --- | --- |
| `anthropic.claude-code` VSIX, `linux-x64` | 2.1.266 | VS Code Marketplace |
| `anthropic.claude-code` VSIX, `darwin-arm64` | 2.1.266 | VS Code Marketplace |
| `Anthropic.claude-code` VSIX, `darwin-arm64` | 2.1.266 | Open VSX, the registry Cursor installs from |
| `claude-code-jetbrains-plugin-0.1.14-beta.zip` | 0.1.14-beta | JetBrains Marketplace, plugin id 27310, `com.anthropic.code.plugin` |
| The Claude Code CLI binary | 2.1.266 | Installed on the machine that wrote this |

Two identities were checked, because they are what make the reading
transferable.

**The macOS extension is the same code as the one that was read.** The
`darwin-arm64` VSIX ships a byte-identical `extension.js` and `package.json` to
the `linux-x64` one. Their file lists differ in exactly one entry, the
`resources/audio-capture/<arch>-<platform>/audio-capture.node` native module,
and the only other difference is the content of
`resources/native-binary/claude`, which is each platform's own build of the
agent. So a statement about the extension's JavaScript is a statement about the
macOS build.

**Cursor installs the same extension.** The `darwin-arm64` VSIX from Open VSX,
the registry Cursor draws from, is byte-identical to the one from the VS Code
Marketplace, `9a8ffa7418e54636b8667f6d6934e1aa85f3669a13dd48b0db94e54c6c2a29b8`.
There is no separate Cursor build to read.

Reading a shipped artifact is stronger evidence than reading documentation and
weaker than watching a real session land in a root. Each entry below says which
of the two it is, and gives the command that settles it on a real Mac.

### F19 Do the IDE extensions honour `CLAUDE_CONFIG_DIR` from the IDE's process environment?

**Status:** `VERIFIED` 2026-09-09 from the shipped extension and plugin, at
Claude Code 2.1.266 and JetBrains plugin 0.1.14-beta. Answer: **yes for VS Code
and Cursor**, and **the question does not arise in that form for JetBrains**,
which never spawns the CLI itself.

**VS Code and Cursor.** The extension bundles its own copy of the CLI and
spawns it. The environment that child gets is built in one function in
`extension/extension.js`, quoted in full:

```js
function v9($){let Q=Yu$(F1("environmentVariables")),J={...process.env};
if($)J.PATH=$;J.MCP_CONNECTION_NONBLOCKING="true",J.CLAUDE_CODE_ENABLE_TASKS="0";
for(let X of Q)if(X.name)J[X.name]=X.value||"";
return J.CLAUDE_CODE_ENTRYPOINT="claude-vscode",delete J.CLAUDECODE,
delete J.CLAUDE_CODE_CHILD_SESSION,delete J.TRACEPARENT,delete J.TRACESTATE,J}
```

It starts from `{...process.env}`, the extension host's own environment, and
the only four variables it removes are `CLAUDECODE`,
`CLAUDE_CODE_CHILD_SESSION`, `TRACEPARENT` and `TRACESTATE`.
`CLAUDE_CONFIG_DIR` is not one of them, so it is inherited. That result is the
env of the spawn: the binary resolver returns
`{pathToClaudeCodeExecutable, executableArgs, env}` with `env` set to this
function's return value.

The extension reads the variable for itself as well:

```js
function z8(){if(process.env.CLAUDE_CONFIG_DIR)return process.env.CLAUDE_CONFIG_DIR;
return O7.join(XI.homedir(),".claude")}
```

so the config home it uses for user settings, plans, output styles, the live
session registry and its own IDE lock file follows the same variable.

The bundled CLI is a real one, not a wrapper: `resources/native-binary/claude`
in the `linux-x64` VSIX is byte-identical to the installed Claude Code 2.1.266
on the machine that read it,
`19842705e989393fce936804df6d2ab034860e24b8f8880357981d87ffd83fac`. The
documentation says the same thing in one sentence: "The extension bundles its
own copy of the CLI (command-line interface) for the chat panel"
([vs-code](https://code.claude.com/docs/en/vs-code)).

**The consequence is F17's consequence, one layer out.** The pin has to be in
the IDE's *process* environment, exactly as it has to be in the desktop app's
(F01). A Dock, Spotlight or Launchpad launch of VS Code carries no
`CLAUDE_CONFIG_DIR`, so the extension's sessions write to the default root. The
same documentation page says as much about a different variable: "If you have
`ANTHROPIC_API_KEY` set in your shell but still see the sign-in prompt, VS Code
may not have inherited your shell environment. Launch VS Code from a terminal
with `code .` so it inherits your environment variables" (same page).

**JetBrains.** The plugin does not spawn Claude Code at all. It opens a shell
widget in the IDE's own terminal and types the configured command into it:
`TerminalUtil.openClaudeInTerminal` calls `createShellWidget` and then
`sendCommandToExecute(claudeCommand)`. The documentation states the same: "The
plugin runs the `claude` command in your IDE's integrated terminal and connects
to it. It does not bundle its own copy of the CLI, so install both pieces"
([jetbrains](https://code.claude.com/docs/en/jetbrains)).

So the CLI it starts is the one on `PATH`, run by an interactive shell that
sources your rc file. **A `guard` function in that rc file does see this call**,
which the VS Code path never does. What the plugin itself adds to the terminal
environment is two variables and no more:
`TerminalCustomizer.customizeCommandAndEnvironment` puts
`ENABLE_IDE_INTEGRATION=true` and `CLAUDE_CODE_SSE_PORT=<port>` into the map and
returns the command unchanged. Everything else the terminal gets is inherited
from the IDE process, and then whatever the rc file does on top of it.

**Partly verified at runtime, on a Mac, 2026-09-09.** The environment half is
now observed rather than read. `agent-profile code <profile> <path>` on macOS
put `CLAUDE_CONFIG_DIR` into the VS Code process: the integrated terminal in
the window it opened printed the profile's root. So `open --env` does reach the
IDE process, which is the part this tool controls.

The same test found a defect, and it is recorded here because it changes what
this fact means in practice. **The pin only applies when the editor was not
already running.** Launched with VS Code already up, `open -n` starts a new
process, that process finds the running instance over VS Code's own socket,
hands it the folder and exits. The window belongs to the older instance and
carries the environment the older instance was started with. Two windows opened
from two different profiles both reported the first profile's root, which is
the leak this tool exists to prevent, arriving through the command meant to
stop it. `agent-profile code` now refuses to launch into a running editor and
offers `--new-instance`, which uses a separate `--user-data-dir` so the
instance cannot be forwarded to.

Both halves of that fix were then confirmed on the same Mac, later the same
day. With VS Code open, `agent-profile code <profile> <path>` refused and named
the two ways forward, so the running check answers correctly on macOS rather
than only against the stand-in `pgrep` the tests use. Run again with
`--new-instance`, it launched, and VS Code wrote a complete user data tree into
`~/Library/Application Support/Claude-<Profile>/ide/Visual-Studio-Code`,
`User`, `Cache`, `logs`, `machineid` and the rest, timestamped at the launch.
That directory is the evidence the instance was genuinely separate: a forwarded
launch writes nothing of its own. It also sits where `remove --purge` already
deletes, so an offboarding takes that editor state with it.

**Verified at runtime on 2026-09-14**, macOS 26.6.2, VS Code extension
2.1.270, on a machine with two profiles and a default root that itself held
the tide account (a stray `~/.claude.json`, reported by D02). That last detail
is what makes the test mean something: a window launched with `code tide`
showed the tide account in the extension's Account & Usage panel, which proves
nothing, because the unpinned root would have shown the same. A window
launched with `code highsoft` showed `markus@highsoft.com`, organisation
Highsoft Tech, and highsoft is held by `.claude-highsoft` alone. The extension
read the variable from the process environment `open --env` gave the IDE and
opened the pinned root. Nothing was typed in either window.

Two things about that check, so the next one is done right:

- **Opening the panel is not a launch.** `.claude-highsoft/.claude.json` kept
  its three-day-old timestamp through the whole test, so the state file's
  modification time cannot stand in for the account panel. Only a session that
  runs the CLI writes there.
- **Restricted Mode hides the extension entirely.** A folder VS Code has not
  seen before opens untrusted, the extension does not activate, and the
  command palette finds nothing named Claude. Trust the folder first, from the
  banner or the Restricted Mode item in the status bar, and the commands and
  the activity-bar icon appear.

**How to re-check,** on a Mac with the IDE and the extension installed. Quit
the editor first, or the command will refuse: see the defect above. Use a
profile whose account the default root does not hold, or the answer is
ambiguous.

```sh
agent-profile code <name> ~/src/some-project
```

Trust the folder, open the Claude Code panel, open Account & Usage, and read
the email. For the JetBrains side the command is `agent-profile idea <name>
~/src/some-project` and the panel is the plugin's own. Repeat the same test
after launching the IDE from the Dock instead; the two answers should differ,
and that difference is the whole reason D16 exists.

### F20 Does any of them expose a setting for the config root?

**Status:** `VERIFIED` 2026-09-09 from the shipped artifacts, and `VERIFIED`
2026-09-14 in the VS Code settings UI at extension 2.1.270 on macOS 26.6.2.
Answer: **both do, and they are not the same kind of setting.** The VS Code one
pins the CLI. The JetBrains one pins nothing at all. No setting in either names
the config root itself.

**VS Code and Cursor: `claudeCode.environmentVariables`.** Declared in the
extension's `package.json` as an array of `{name, value}` objects at `machine`
scope, described as "Environment variables to set when launching Claude." In
`v9()` above, the loop that applies it runs *after* `{...process.env}`, so a
`CLAUDE_CONFIG_DIR` entry there overrides the inherited value rather than
losing to it. Setting it does pin the CLI the extension spawns.

**It pins only half the extension.** `z8()`, quoted under F19, reads
`process.env` directly and never consults the setting. So an IDE launched
unpinned, with `claudeCode.environmentVariables` naming a root, ends up with
the spawned CLI writing to that root while the extension's own config home, its
user settings, plans, session registry and IDE lock file, stays on the default
one. That is F18's two-identities problem in a second place, and it is why this
tool pins the IDE's process environment with `open --env` rather than writing
this setting.

There is also `claudeCode.claudeProcessWrapper`, "Executable path used to
launch the Claude process", which replaces the bundled binary outright. Nothing
in this tool touches it, and a wrapper is another way an installation can
differ from what D16 assumes.

**Observed in the settings UI on 2026-09-14**, with the filter
`@ext:anthropic.claude-code`: sixteen settings at User scope, and none of them
is a config directory, root or profile. Beside the two above they are Allow
Dangerously Skip Permissions, Archive Inactive Sessions, Autosave, Disable
Login Prompt, Enable New Conversation Shortcut, Enable Reopen Closed Session
Shortcut, Focus View, Hide Onboarding, Initial Permission Mode, Preferred
Location, Respect Git Ignore, Use Ctrl Enter To Send, Use Python Environment
and Use Terminal. At Workspace scope the list drops to ten: Environment
Variables, Claude Process Wrapper, Allow Dangerously Skip Permissions, Archive
Inactive Sessions, Focus View and Initial Permission Mode are not offered
there. That is the `machine` scope from the manifest, seen from the front, and
it means a per-project pin through workspace settings is not possible even for
the CLI half. The Environment Variables description now adds "Prefer setting
environment variables in Claude's settings.json", which cannot set the root
either: that file is read from inside the root, so a `CLAUDE_CONFIG_DIR` in it
would be found only by a session already pinned there.

**JetBrains: a `Config directory` setting that is not a pin.** The plugin's
settings hold a `claudeConfigDir` string, shown as **Settings → Tools → Claude
Code [Beta] → Config directory**, with this comment, verbatim from the plugin
jar: "Custom Claude config directory. This should be set to the same value as
the CLAUDE_CONFIG_DIR environment variable."

The comment is accurate, and worth reading twice. The setting is read in
exactly one place, `LockFileUtil.ensureLockFileDirectory()`, which picks a
directory in this order: the setting, then `System.getenv("CLAUDE_CONFIG_DIR")`,
then `~/.claude`, and appends `ide` to it. It decides where the plugin writes
`<dir>/ide/<port>.lock`, and nothing else. It is never put into the terminal
environment, and no other class in the plugin reads it. The documentation
describes the same lock file from the CLI's side: "Each IDE start generates a
fresh random auth token, writes it to a lock file at `~/.claude/ide/<port>.lock`
[...] If `CLAUDE_CONFIG_DIR` is set, the lock file is written to
`$CLAUDE_CONFIG_DIR/ide/` instead"
([jetbrains](https://code.claude.com/docs/en/jetbrains)).

**So filling it in pins nothing.** Someone who finds "Config directory" in the
plugin settings and fills it in has told the plugin where to leave a lock file
for a CLI that is pinned some other way. Their sessions still go wherever the
terminal's `CLAUDE_CONFIG_DIR` says. The JetBrains documentation page does not
list this setting at all, which makes the misreading likelier rather than less
likely.

**How to re-check:** in VS Code, open Settings with Cmd+comma and filter with
`@ext:anthropic.claude-code`; confirm Environment Variables is still there,
still absent at Workspace scope, and that nothing new names a directory or
root; then confirm in the extension's `package.json` that it is still applied
after `process.env`. In a JetBrains IDE, Settings → Tools → Claude Code [Beta],
and confirm the Config directory comment still says it mirrors the variable
rather than sets it.

### F21 Where does each extension record its installed presence on disk?

**Status:** `VERIFIED` 2026-09-09 for the JetBrains plugin directory name and
for the VS Code extension id; `VERIFIED` 2026-09-14 for the VS Code extensions
directory, observed on macOS 26.6.2 as
`~/.vscode/extensions/anthropic.claude-code-2.1.270-darwin-arm64`, with the
previous build's `anthropic.claude-code-2.1.268-darwin-arm64` still beside it
after an update, which is why D16 reported VS Code twice (#58); `UNVERIFIED`
for Cursor's extensions directory. This is what D16 scans, so the mixed status
matters.

**The extension id is `anthropic.claude-code`.** The CLI hard-codes it in both
directions, as the string it looks for and the one it installs:

```js
var uoo="anthropic.claude-code";
... (await Be(n,["--list-extensions"],{env:hQe()})).stdout?.includes(uoo)
... await Be(n,["--force","--install-extension","anthropic.claude-code"],{env:hQe()})
```

The same path covers Cursor: the CLI's IDE table gives `cursor`, `windsurf` and
`vscode` the kind `vscode`, and the kind is what selects this branch. The VSIX
manifest confirms the two halves, `Publisher="Anthropic"` and `Id="claude-code"`.

**`--list-extensions` is the authoritative check, and this tool will not use
it.** It is what the CLI itself asks, and it stays right whatever the
extensions directory has been moved to. It also means running the IDE's own
binary, which is a different class of act from what `doctor` does: `doctor`
reads the filesystem and asks the Keychain about named services. So D16 reads
directories instead, and this entry records that a directory is the weaker of
the two answers.

**VS Code:** `~/.vscode/extensions`, per the VS Code documentation, which gives
`%USERPROFILE%\.vscode\extensions` on Windows and `~/.vscode/extensions` on
macOS and Linux, and adds: "You can change the location by launching VS Code
with the `--extensions-dir <dir>` command-line option"
([extension-marketplace](https://code.visualstudio.com/docs/configure/extensions/extension-marketplace)).
Inside it, an extension is a directory whose name begins with its id. D16
matches `anthropic.claude-code-*` rather than a full name, because the version
and, for a platform-specific build such as this one, the target platform are
appended, and pinning the exact suffix would make the rule wrong on the next
release.

**Cursor:** `~/.cursor/extensions`, by the same convention, Cursor being a VS
Code fork. **This is the one path in this section with no source behind it.** No
Cursor documentation naming it was found, and no Cursor install was available
to look at. D16 looks there, and it may be looking in the wrong place.

**JetBrains:** a directory named `claude-code-jetbrains-plugin` under an IDE
config directory's `plugins`. The name is verified twice over: it is the
top-level directory inside the marketplace zip, and it is the constant the CLI
looks for, `var Jro="claude-code-jetbrains-plugin"`. The directories the CLI
searches on macOS are, verbatim from its own source:

```js
case"darwin":if(r.push(QT(n,"Library","Application Support","JetBrains"),
QT(n,"Library","Application Support")),
e.toLowerCase()==="androidstudio")r.push(QT(n,"Library","Application Support","Google"));break;
```

with `n` the home directory. It then matches each entry against the product
name (`IntelliJIdea`, `IdeaIC`, `PyCharm`, `WebStorm`, `PhpStorm`, `RubyMine`,
`CLion`, `GoLand`, `Rider`, `DataGrip`, `AppCode`, `DataSpell`, `Aqua`,
`Gateway`, `Fleet`, `AndroidStudio`), appends `plugins`, and checks for the
plugin directory inside. So on macOS the full path is

```
~/Library/Application Support/JetBrains/<Product><Version>/plugins/claude-code-jetbrains-plugin
```

and D16 scans those three roots one level deep for
`*/plugins/claude-code-jetbrains-plugin`.

**What D16 cannot see.** An extensions directory moved with `--extensions-dir`,
a portable install, a JetBrains Toolbox layout that puts the config somewhere
else, and a remote or Dev Container install, where the extension lives on the
other machine entirely. Each of those makes D16 quiet on a machine that does
have the extension, which is a false negative rather than a false alarm.
`verify` reports F21 as unchecked rather than passing when it finds no
extensions directory at all, so silence from D16 is at least labelled.

**How to re-check:**

```sh
code --list-extensions | grep anthropic.claude-code
cursor --list-extensions | grep anthropic.claude-code
ls -d ~/.vscode/extensions/anthropic.claude-code-*
ls -d ~/.cursor/extensions/anthropic.claude-code-*
ls -d ~/Library/Application\ Support/JetBrains/*/plugins/claude-code-jetbrains-plugin
```

If the first two find the extension and the last three find nothing, the
directory layout has moved and D16 is looking in the wrong place.

---

## Direct launches of the desktop app

The applets `app` builds are the only pinned way to open Claude Desktop. The
app's own icon is not: a tile in the Dock, a Spotlight or Launchpad hit, or an
Open at Login entry all go through LaunchServices, which passes no environment
from any shell, so the app comes up with no `CLAUDE_CONFIG_DIR` and with its
default data directory (F04 and F13 are the same mechanism seen from the other
side). D17 and D18 are what report those two, and F22 is what they rest on.

This section was written on Linux on 2026-09-12 from Apple's published
behaviour and from the shape `defaults` prints, and the rules were exercised
against a stand-in `defaults` in `tests/cases/32-desktop-audit.sh`. On
2026-09-14 it was checked on **macOS 26.6.2**, against a real Dock, the real
default data directory, and a real pinned launch, with the embedded Claude Code
at 2.1.270. Each status below says which of those it rests on, and what is
still open is listed as such.

### F22 How are the Dock and the login items read?

**Status:** `VERIFIED` 2026-09-14 on macOS 26.6.2 for the Dock read, the key,
the field and its encoding all observed; `VERIFIED` 2026-09-14 that the login
items cannot be listed without a dialogue, from `sfltool` itself; `REASONED`
for the other three ways in, which were not tried. This is what D17 reads.
D17's finding has only been observed staying quiet on a Dock without the app
in it; the firing branch has run against the stand-in only.

**The Dock is read with one command, and one field of its answer.**

```sh
defaults read com.apple.dock persistent-apps
```

That prints the pinned applications as an old-style property list, one
dictionary per tile. Each tile's `tile-data` holds a `file-data` dictionary
whose `_CFURLString` is the application's location as a percent-encoded
`file://` URL with a trailing slash, e.g.
`"file:///Applications/Claude.app/"`. D17 reads that field, percent-decodes
it, drops the `file://` prefix and the trailing slash, and compares the result
against `agent_def app_bundle` (by default `/Applications/Claude.app`,
overridable with `AGENT_PROFILE_APP_BUNDLE`). A match is the finding.

**Observed on 26.6.2**, on a Dock with fourteen tiles: every tile carried the
field, always quoted, always with the trailing slash, and always followed by
`"_CFURLStringType" = 15;`. Spaces arrive as `%20`
(`file:///Applications/Visual%20Studio%20Code.app/`) and a literal `+` stays a
`+` (`file:///Applications/Bouvet%20Self%20Service+.app/`), which is why the
decoder is `unquote` and not `unquote_plus`. System apps sit under
`/System/Applications/`, and the two applets that machine keeps in its Dock
appeared with their full paths on the Desktop, so a tile is reported wherever
the bundle lives. `Claude.app` itself was not pinned, and D17 stayed quiet,
which is the correct answer for that Dock.

Three things about that reading are deliberate:

- **The `book` blob beside it is never decoded.** Each tile also carries an
  alias record, `book = {length = 620, bytes = 0x626f6f6b...}`, which encodes
  the same path in a private format. One spelling of the answer is enough, and
  the readable one is the right one to take.
- **The value may be quoted or bare.** An old-style plist quotes a string only
  when it holds a character it could not take bare, so the parser accepts both
  spellings rather than assuming the quoted one. Every value observed so far
  was quoted; the bare spelling is still only a reading of the format.
- **`defaults` failing is not an empty Dock.** A missing domain or key exits
  non-zero, and D17 reports itself as `not_run` in that case instead of
  reporting a clean Dock. An empty Dock exits zero with `( )` and is a pass.

**What is still not established:** that `defaults read` reflects a Dock the
user has just changed, rather than a cached copy the Dock process has not yet
written out; and whether `persistent-others` or `recent-apps` can hold an
application tile that should count too. D17 reads `persistent-apps` alone.

**The login items are not read at all, and that is the honest answer.** On
macOS 13 Ventura and later the list a user sees under System Settings →
General → Login Items is owned by Background Task Management, and every way to
enumerate it costs something this tool will not spend:

| Way in | Why not |
| --- | --- |
| `sfltool dumpbtm` | Asks for the `system.privilege.admin` right through an Authorization Services dialogue, and prints nothing when that is cancelled (observed 2026-09-14 on 26.6.2: `Error obtaining right system.privilege.admin ... errAuthorizationCanceled`). Not root in the `sudo` sense, but a prompt on every run, which `doctor` will not raise |
| `osascript -e 'tell application "System Events" to get the path of every login item'` | Triggers an Automation consent dialogue the first time, is slow, and lists only the old LSSharedFileList-style items, not one registered through `SMAppService`. Not tried |
| `~/Library/Application Support/com.apple.backgroundtaskmanagementagent/BackgroundItems-v*.btm` | A private binary format, and unreadable without Full Disk Access. Not tried |
| `~/Library/LaunchAgents/*.plist` | A real login-start mechanism, but not the one an app's own "Open at Login" checkbox uses on current macOS. Not tried |

So D17 checks the Dock, and reports itself as `limited` on macOS with the
reason naming the login items, rather than passing on a question it never
asked. If a no-privilege, no-prompt read of the Background Task Management
list ever exists, this is the entry to change. Until then the login items are
checked by eye, under System Settings → General → Login Items & Extensions.

### What a direct launch leaves behind

**Status:** `VERIFIED` 2026-09-14 on macOS 26.6.2 for the directory, its
contents by name, and the claim D18 rests on, that a pinned launch never
touches it; the account branch was observed not to apply on that machine and
stays `UNVERIFIED` as a possibility. This is what D18 reads.

`--user-data-dir` selects the app's own data directory, and per-profile ones
are at `~/Library/Application Support/Claude-<Name>` (F17, F18). With no
`--user-data-dir`, an Electron app uses `~/Library/Application
Support/<app name>`, which for this app is
**`~/Library/Application Support/Claude`**. Every launch that had no applet in
front of it therefore shares that one directory, and it is the only trace such
a launch leaves before its embedded Claude Code has written a transcript for
D01 to find.

**Observed on 26.6.2:** the directory exists, mode 700, forty-five entries.
Beside the Chromium profile (`Cookies`, `DIPS`, `Local Storage`, `Network
Persistent State`, `Preferences`, `TransportSecurity` and their caches) it
holds the app's own `config.json` and `claude_desktop_config.json`, a
`claude-code` directory with one versioned copy of the embedded agent per
update seen (`2.1.260`, `2.1.266`, `2.1.270`), `claude-code-sessions`,
`local-agent-mode-sessions`, `claude-code-vm` and `vm_bundles`. There is no
`.claude.json` at its top level, and `claude-code` is a store of binaries, not
a config root, so D18's account branch did not apply and the timestamp branch
fired, naming the directory and its modification time.

**A pinned launch leaves it alone, at start, in use and at quit.** This is
the claim D18 makes, and the one worth the experiment. On 2026-09-14 the
unpinned instance was quit and the Tide applet clicked within the same second:
the default directory's `Cookies`, `fcache`, `sentry`, `Network Persistent
State`, `TransportSecurity` and `Cookies-journal` were stamped 13:38:52, and
`ps -o lstart=` put the applet's process, running with
`--user-data-dir=.../Claude-Tide`, at 13:38:53. From then on the pinned
instance wrote to `Claude-Tide` (13:40 and later) while nothing in the default
directory moved, through several minutes of use and twenty seconds after Cmd+Q.
So the writes at 13:38:52 were the unpinned instance flushing its Chromium
state on shutdown, and the directory's modification time is, in practice, when
an unpinned instance last quit. D18's premise holds and its timestamp means
what the finding says it means.

D18 reports that directory when it exists and holds any entry at all. It reads
names, never contents, with one exception: if a `.claude.json` is there it
reads the `oauthAccount` block, which is the same email and organisation id
`list` already prints for a root, so the finding can name the account rather
than only a path. The app is not known to store an account that way, and on the
machine above it did not. Its own login is Electron state, in the Keychain and
in the directory's cookie and local-storage files, none of which this tool will
open. So the fallback is the one that fires: the directory and its modification
time, and the finding says in as many words that this is the weaker answer.
The account branch stays in case a future build writes a state file there.

**How to re-check, on a Mac.** One command per line; an interactive zsh does
not take a trailing `#` comment.

```sh
defaults read com.apple.dock persistent-apps | grep _CFURLString
sfltool dumpbtm 2>&1 | head -3
ls -la ~/Library/Application\ Support/Claude
ls ~/Library/Application\ Support/Claude/.claude.json
```

The first should print one line per pinned application; none at all on a Dock
that has applications in it means D17 is reading a key that no longer exists.
The second should raise an authorisation dialogue and, cancelled, print an
error rather than a list; a list as an ordinary user means the login-item half
of D17 can be written and this entry is out of date. The last should fail; a
file there means D18's account branch is live and should be marked `VERIFIED`.

To re-check the pinned-launch claim, quit every Claude Desktop instance, open
one from an applet, then compare the process start time against the default
directory's newest files, to the second:

```sh
ps -axo pid,lstart,args | grep -i '[C]laude.app/Contents/MacOS/Claude'
ls -lT ~/Library/Application\ Support/Claude | sort -k6,9 | tail -3
```

Only a process carrying `--user-data-dir` should be listed, and every file in
the default directory should predate its start. Use the pinned instance, quit
it, and list again; nothing should have moved.

---

## MCP servers, and the sessions server

Written on Linux on 2026-09-15 against Claude Code **2.1.272**, in a throwaway
config root under `$TMPDIR`, for the sessions server design in
[docs/proposals/2026-09-15-sessions-mcp.md](proposals/2026-09-15-sessions-mcp.md).
Linux is not a Mac: the CLI is the same program, but what it fetches, what it
writes before a login and how the desktop app's embedded copy behaves were not
observed there. Each entry says what a Mac check would settle.

### F23 What does `claude mcp add --scope user` write into a pinned root?

**Status:** `VERIFIED` 2026-09-15 on Linux against 2.1.272 for the file, the
key and its shape; `UNVERIFIED` on macOS, and `UNVERIFIED` anywhere for what
happens before a first login on a real machine, see below.

With `CLAUDE_CONFIG_DIR` pointed at an empty throwaway directory,

```sh
claude mcp add --scope user sessions -- sh -c 'true'
```

printed `File modified: <root>/.claude.json` and wrote, at the top level of
that file:

```json
{"mcpServers": {"sessions": {"type": "stdio", "command": "sh",
                              "args": ["-c", "true"], "env": {}}}}
```

`claude mcp remove --scope user sessions` took the entry out again, leaving
`"mcpServers": {}`. `claude mcp get sessions` reports the scope as
`User config (available in all your projects)`.

The other two scopes are wrong for a per-root server. `--scope local`, the
default, lands under `projects[<cwd>].mcpServers` in the same file, keyed by
the directory the command ran in. `--scope project` writes `.mcp.json` into
that directory, which every profile and everyone else on the repository would
then share.

**The root was not empty afterwards.** Beside `.claude.json` the run created
`backups/`, `policy-limits.json`, `policy-limits.json.stamp.json` and
`remote-settings.json`. The documentation describes the last two as fetched
caches, "Cached copy of server-managed settings for your organization" and
"Cached feature policy settings for your organization"
([.claude directory](https://code.claude.com/docs/en/claude-directory)), so a
`mcp add` may make a network request. On the hosted environment this was run
in, the new state file also carried an `oauthAccount` block, supplied to the
CLI by that environment rather than by a login. Whether either happens on a
Mac that has never logged in to that root is the open question, and it
matters: `list` reads `oauthAccount` to name a root's account.

**How to re-check, on a Mac.** Point the variable at an empty directory,
register and remove a harmless server, and list what appeared. Run the four
lines one at a time.

```sh
export CLAUDE_CONFIG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/agpin-mcp-XXXXXX")
claude mcp add --scope user probe -- sh -c 'true'
ls -A "$CLAUDE_CONFIG_DIR"
python3 -c 'import json,os; d=json.load(open(os.environ["CLAUDE_CONFIG_DIR"]+"/.claude.json")); print(sorted(d)); print(d.get("mcpServers"))'
```

Then `claude mcp remove --scope user probe`, `rm -rf "$CLAUDE_CONFIG_DIR"` and
`unset CLAUDE_CONFIG_DIR`. If `oauthAccount` is in the printed key list on a
machine that never logged in there, this entry is out of date and `list` needs
a guard. Watch the network while the `add` runs if the question of a fetch
matters to you.

### F24 Does a stdio MCP server inherit `CLAUDE_CONFIG_DIR` from the pinned process?

**Status:** `VERIFIED` 2026-09-15 on Linux against 2.1.272, and `VERIFIED`
2026-09-15 on macOS for the desktop app's embedded copy, Claude Code 2.1.270,
in a Code tab session. Answer: **yes**, together with the rest of the parent's
environment, on both.

A server registered as in F23, whose command was `sh -c 'env > <file>'`, was
started by `claude mcp list` run with `CLAUDE_CONFIG_DIR` pointed at the
throwaway root. The file it wrote held 138 variables, among them
`CLAUDE_CONFIG_DIR=<the throwaway root>`, `HOME`, `PATH`, `PWD` and every
`CLAUDE_*` variable of the parent process. The `env` object in the
registration was empty, so nothing in the registration supplied the value: it
came from the process that started the server. The documentation adds that
Claude Code sets `CLAUDE_PROJECT_DIR` in the spawned server's environment to
the project root ([mcp](https://code.claude.com/docs/en/mcp)).

**This is what the sessions server's isolation rests on.** A server that
reads the variable sees the root its Claude Code sees, and a launcher that
compares the variable against the root it was registered for can refuse to
serve the wrong one. The same inheritance also means a stdio server sees
every other variable in the session's environment, which is a reason for the
server to read exactly one of them.

**The desktop app does the same, from the pinned root's state file.** The
documentation says the app "re-delivers stdio servers from `~/.claude.json`
to the embedded CLI in local sessions"
([desktop](https://code.claude.com/docs/en/desktop)), which left open whether
it reads the literal home path or the pinned root. Observed on 2026-09-15 on
the macOS machine the 2026-09-14 checks in this file were made on, with the
app launched through a profile's applet and its embedded Claude Code at
2.1.270: a Code tab session's MCP panel listed the sessions server as
"Connected, 6 tools", and a probe registered only in the profile's own
`<root>/.claude.json`, `sh -c 'env > /tmp/envprobe-profile.txt'`, was started
too, appearing as "Failed to connect: Connection closed", which is a server
that wrote its file and exited. That file held
`CLAUDE_CONFIG_DIR=<the profile's root>`. Both entries were labelled
"Configured in your Claude Code user settings (~/.claude.json)" in the panel;
that wording is the app's name for the user scope, not the path it read,
because nothing was registered in the home directory's file at the time. Two
things about that session are worth knowing: servers connect at session
start, so a session opened before `mcp on` never shows the server, and the
app has to have been launched pinned, since a running instance keeps the
environment it started with (F19 records the same trap for VS Code).

**How to re-check.** `claude mcp list` starts every registered server, so no
login is needed. Pin the variable to a throwaway root, register a server that
writes its environment to a file, list, and read the file. One command per
line.

```sh
export CLAUDE_CONFIG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/agpin-mcp-XXXXXX")
claude mcp add --scope user envprobe -- sh -c "env > $CLAUDE_CONFIG_DIR/env.txt"
claude mcp list
grep '^CLAUDE_CONFIG_DIR=' "$CLAUDE_CONFIG_DIR/env.txt"
```

The `list` reports the probe as failed to connect, which is expected: it
exits without speaking the protocol. The `grep` should print the throwaway
path. Then `rm -rf "$CLAUDE_CONFIG_DIR"` and `unset CLAUDE_CONFIG_DIR`.

For the desktop, register the same probe pinned to a real profile's root,
quit the app, relaunch it through that profile's applet, open a new Code tab
session and send one message, then read the file and remove the probe. One
command per line.

```sh
R="$HOME/.claude-brygga"
CLAUDE_CONFIG_DIR="$R" claude mcp add --scope user envprobe -- sh -c 'env > /tmp/envprobe-profile.txt'
grep CLAUDE_CONFIG_DIR /tmp/envprobe-profile.txt
CLAUDE_CONFIG_DIR="$R" claude mcp remove --scope user envprobe
```

The `grep` printing that profile's root is the fact. A file that never
appears means the app is no longer delivering user-scope servers from the
pinned root, and the sessions server has stopped working in the desktop.

### F25 Where do subagent transcripts live, and how are they tied to their session?

**Status:** `DOCUMENTED` for the location, `VERIFIED` 2026-09-15 on Linux
against 2.1.272 for the file names and the record keys.

The documentation lists `projects/<project>/<session>/subagents/` as
"Subagent conversation transcripts, removed with the parent session
transcript when it ages out", beside `projects/<project>/<session>/tool-results/`,
"Large tool outputs spilled to separate files"
([.claude directory](https://code.claude.com/docs/en/claude-directory)).

Observed after one subagent ran: `<session-id>/subagents/agent-<id>.jsonl`
and `agent-<id>.meta.json` beside it. The subagent's `user`, `assistant` and
`attachment` records carry the same keys as the parent's, `sessionId`,
`timestamp`, `cwd`, `gitBranch`, `version`, `uuid`, `parentUuid` and
`isSidechain`, plus `agentId`. In the parent transcript, the `user` record
that carries the subagent's result has a `toolUseResult` object naming
`agentId` and `agentType`. So the link runs both ways by key name, and a
reader can page a subagent's transcript as a child of exactly one session.

**How to re-check.** In any pinned session, run one subagent, then list the
session's directory by name only.

```sh
find "$CLAUDE_CONFIG_DIR/projects" -path '*/subagents/*' -name '*.jsonl'
```

A path of the shape above means the layout holds. Nothing in this check reads
a transcript's content.

---

## Windows

**No Windows machine has been probed.** Everything in this section was read out
of the published documentation on 2026-09-07, or argued from it. Nothing here
was observed on a running Windows install, so nothing here is `VERIFIED` and
nothing here should be implemented on the strength of a `REASONED` or
`UNVERIFIED` entry alone.

The documentation pages carry no version stamp of their own. The most recent
releases they name a requirement against are Claude Code **v2.1.261** and
Claude Desktop **v1.37937.0**, so they describe at least those. Which versions
a given Windows machine is actually running is a separate question, and F17
applies there too: each desktop profile carries its own copy of Claude Code and
updates on its own schedule.

`tools/probe-claude-windows.ps1` answers W01 to W06 on a real machine. Run it
there, paste its output back into this section, and change the statuses it
settles.

### W01 Does Claude Code on Windows honour `CLAUDE_CONFIG_DIR`?

**Status:** `DOCUMENTED`. Answer: **yes**, as far as the documentation goes.

The Windows default root and the override are stated in one breath:

"On Windows, `~/.claude` resolves to `%USERPROFILE%\.claude`. If you set
`CLAUDE_CONFIG_DIR`, every `~/.claude` path on this page lives under that
directory instead."
([.claude directory](https://code.claude.com/docs/en/claude-directory))

The variable's own entry names no platform, and blesses this exact use:

"Override the configuration directory (default: `~/.claude`). All settings,
session history, and plugins are stored under this path. For credentials, see
where Claude Code stores credentials. Useful for running multiple accounts side
by side: for example, `alias claude-work='CLAUDE_CONFIG_DIR=~/.claude-work
claude'`. Set it in your shell, user settings, or managed settings. Ignored in
project and local settings" ([env-vars](https://code.claude.com/docs/en/env-vars))

The same page documents how a variable is set on Windows, in both shells:

```powershell
$env:API_TIMEOUT_MS = "1200000"
claude
```

```batch
set API_TIMEOUT_MS=1200000
claude
```

The uninstall instructions confirm where an unpinned Windows install writes,
which is F10's default case with a Windows path:

```powershell
Remove-Item -Path "$env:USERPROFILE\.claude" -Recurse -Force
Remove-Item -Path "$env:USERPROFILE\.claude.json" -Force
```

([setup](https://code.claude.com/docs/en/setup))

So the variable is documented as platform-neutral and F08 holds with Windows
paths substituted. What is **not** documented is what a Windows *value* may
look like: whether a backslash path, a forward-slash path, a drive-relative
path or a UNC path is accepted, whether Claude Code normalises the string, and
whether a trailing backslash makes a different root. That mattered enormously
on macOS, where the credential is keyed to the literal string (F03), so `new`
normalises before storing. A port cannot reuse `canonical_path` as it stands:
that function is `os.path.normpath` over a POSIX string and knows nothing about
backslashes or drive letters.

**How to re-check:** run the probe. It runs the CLI with the variable pointed
at a throwaway root and lists what appears inside it.

### W02 Where does the credential live without a Keychain, and is Windows Credential Manager used?

**Status:** `DOCUMENTED` for the location and the protection, `UNVERIFIED` for
the access control actually on the file. Answer: `.credentials.json` inside the
root, protected by file permissions, and the Credential Manager is not used.

Quoted verbatim:

"On Windows, credentials are stored in
`%USERPROFILE%\.claude\.credentials.json` and inherit the access controls of
your user profile directory, which restricts the file to your user account by
default."
([authentication](https://code.claude.com/docs/en/authentication))

"If you've set the `CLAUDE_CONFIG_DIR` environment variable, Claude Code keeps
the `.credentials.json` file under that directory instead, including the file
the macOS fallback writes, and keys the macOS Keychain entry to that directory
too, so a session with a different `CLAUDE_CONFIG_DIR` reads a different
entry." (same page, and the same sentence F09 rests on)

"**Secure credential storage**: API keys and tokens are stored in the macOS
Keychain when available, and protected by file permissions on Windows and
Linux." ([security](https://code.claude.com/docs/en/security))

"Claude Code stores sensitive options in the macOS Keychain instead, falling
back to `~/.claude/.credentials.json` when the Keychain rejects the write; on
platforms without a supported keychain, it stores them in
`~/.claude/.credentials.json`."
([settings-reference](https://code.claude.com/docs/en/settings-reference))

The Credential Manager appears nowhere in the documentation, and the security
page is a positive statement rather than a silence: on Windows the protection
**is** the file permissions. Take that as the answer until a probe contradicts
it.

Four consequences for the audit. The first three are `REASONED` from the
quotes above. The fourth is quoted.

**D05 gets simpler and stays exact.** It becomes a test for
`<root>\.credentials.json` and needs no equivalent of `security
find-generic-password`. It still must never read the file.

**D10, D11 and D12 lose their subject.** All three exist because of the macOS
Keychain naming in F03. With no keychain entry there is no hash over a literal
path, so a trailing backslash costs nothing at the credential level, there is
no separate credential trace left by pinning to the default root, and there are
no stray entries belonging to no known root. What replaces D11 on Windows, if
anything, is an open design question rather than a fact.

**D07 has no Windows meaning as written.** Mode 700 is a POSIX concept. The
Windows equivalent is an access control list granting the user alone, and the
documentation leans on inheritance from the profile directory to get it. A root
created outside that directory, on a second drive for instance, inherits that
location's access control list instead, and nothing then restricts a credential
file to one account. A port must read the actual list rather than assume the
sentence above applies wherever a root happens to sit.

**Plaintext is plaintext on every platform.** "Transcripts and history are not
encrypted at rest. OS file permissions are the only protection."
([.claude directory](https://code.claude.com/docs/en/claude-directory))

**How to re-check:** the probe reports whether a credential file appeared in
the throwaway root and prints its access control list. It never reads the
file's content, and it never prints anything from inside it.

### W03 Does Claude Desktop for Windows take `--user-data-dir`, where is it installed, and where is its data directory?

**Status:** `UNVERIFIED`, all three. The values below are reported by others,
recorded so the probe knows where to look, and are not evidence.

**The flag is undocumented on every platform.** `--user-data-dir` appears
nowhere in the Claude Code or Claude Desktop documentation. On macOS the tool
uses it on the strength of direct observation (F13, F17, F18), not of a
published contract. On Windows it is unknown whether the app accepts it, and
the harder half of the question is whether a launcher can hand it over at all
(W05).

**Installation.** The enterprise deployment article describes an MSIX package.
Claude "is packaged as a per-user application"; `Add-AppxPackage -Path
"Claude.msix"` registers it for the current user and
`Add-AppxProvisionedPackage -Online -PackagePath "Claude.msix" -SkipLicense`
stages it for every user on the device
([Deploy Claude Desktop for Windows](https://support.claude.com/en/articles/12622703-deploy-claude-desktop-for-windows)).
Microsoft says where such a package lands and how immovable it is: "App
packages are installed on a per-user basis instead of system-wide. The default
location for new packages on a new machine is under `C:\Program
Files\WindowsApps\<package_full_name>`, with the executable named
*app_name.exe*", and "After deployment, package files are marked read-only, and
are heavily locked down by the operating system (OS)."
([Understanding how packaged desktop apps run on Windows](https://learn.microsoft.com/windows/msix/desktop/desktop-to-uwp-behind-the-scenes))

**Data directory.** Two public issues on the Claude Code tracker report
`%APPDATA%\Claude\` as the desktop app's data directory. One reports that the
packaged process actually reads
`C:\Users\<user>\AppData\Local\Packages\Claude_pzs8sxrjxfjjc\LocalCache\Roaming\Claude\`
while the app's own "Edit Config" button opens the unvirtualised
`%APPDATA%\Claude\`, on Claude Desktop 1.1.3189.0 installed from
`C:\Program Files\WindowsApps\Claude_1.1.3189.0_x64__pzs8sxrjxfjjc\app\Claude.exe`
([issue 26073](https://github.com/anthropics/claude-code/issues/26073)). The
other asks for a way to move `%APPDATA%\Claude\` elsewhere and states there is
none ([issue 57998](https://github.com/anthropics/claude-code/issues/57998)).
Neither is documentation and neither was observed here.

The redirection itself is documented behaviour for a packaged app: "All newly
created files and folders in the user's `AppData` folder (for example,
`C:\Users\<user_name>\AppData`) are written to a private per-user, per-app
location; but merged at runtime to appear in the real `AppData` location."
(same Microsoft page)

**Why this is worse than the macOS case.** On macOS the app data directory is
an ordinary directory and `--user-data-dir` moves it, which is what makes two
app logins possible at once. If Windows redirects `AppData` per package, then a
directory this tool inspects from outside the package may not be the directory
the app reads, and an audit that lists `%APPDATA%` and reports a clean
separation would be reading the wrong files entirely. That is F18's lesson with
a second failure mode stacked on it: the two identities can disagree, and one
of them may not even be where it appears to be.

**How to re-check:** the probe prints the installed package, the executable
path, both candidate data directories, and what appears in each after a launch
with `--user-data-dir` pointed at a throwaway directory.

### W04 Does the desktop app's embedded Claude Code read `CLAUDE_CONFIG_DIR` from the app's process environment?

**Status:** `UNVERIFIED`. This is F01 asked again for Windows, and F01 is the
fact the entire desktop half rests on. It is cheap to settle on a real machine
and it must not be assumed.

Two things point the right way. Neither settles it.

Documented, on what the app inherits:

"The desktop app does not always inherit your full shell environment. On macOS,
when you launch the app from the Dock or Finder, it reads your shell profile,
such as `~/.zshrc` or `~/.bashrc`, to extract `PATH` and a fixed set of Claude
Code variables, but other variables you export there are not picked up. On
Windows, the app inherits user and system environment variables but does not
read PowerShell profiles."
([desktop](https://code.claude.com/docs/en/desktop))

Read that sentence carefully. "User and system environment variables" are the
two scopes Windows keeps in the registry, not a variable placed in the
environment of one launch. Read that way, it promises that a variable written
with `[Environment]::SetEnvironmentVariable(..., "User")` reaches the app, and
that is the one thing a profile manager must never write, because a user-scope
variable pins every process that account starts, this tool's other profiles
included. What the sentence does not say either way is whether one launch's own
environment reaches the app, which is the question W04 asks.

Documented, on the app running the same code:

"If you already use the Claude Code CLI, Desktop runs the same underlying
engine with a graphical interface." (same page)

So the argument runs: the engine reads the variable (W01), and the app is
documented to inherit environment variables on Windows. What is missing is
whether a variable injected into one launch reaches the app process at all,
which is exactly what W05 says is open, and whether the embedded Claude Code
reads it there rather than a value the app resolved for itself.

Until a probe answers this, no Windows desktop launcher should ship. A launcher
that pins nothing looks identical to one that works, which is the whole reason
this file exists: during the migration F18 records, the app named the right
account for weeks while its sessions wrote into another account's root.

**How to re-check:** the probe launches the app with the variable in the
process environment and `--user-data-dir` at a throwaway directory, waits for
the throwaway root to change, and asks whether a Code session was really
started before it draws any conclusion. Nothing is written until a session
runs, so quitting early looks exactly like the app ignoring the variable. The
leak test needs no probe at all:

```powershell
Get-ChildItem "$env:USERPROFILE\.claude*" -Recurse -Filter *.jsonl -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-3) }
```

### W05 Which launcher form carries the variable, does it survive a pin, and what is the Windows ordering trap?

**Status:** `UNVERIFIED` for the launcher form and for the pin. `REASONED` for
the three traps, each argued from the documentation quoted below.

macOS has one working answer, `open --env` (F13), and one trap, `--env` after
`--args`. Windows has no `open`. A launcher there has to put the variable into
an environment itself and then start the app, and each available form has a
defect.

| Form | How it carries the variable | Known problem |
| --- | --- | --- |
| `.cmd` file | `set "CLAUDE_CONFIG_DIR=..."` then `start "" "<app>" --user-data-dir=...` | A console window appears while it runs. It carries no icon of its own and is not a shortcut, so pinning it is awkward at best. |
| `.ps1` script | `$env:CLAUDE_CONFIG_DIR = '...'` then `Start-Process` | Double-clicking a `.ps1` opens it in an editor rather than running it, and the execution policy can refuse it. It needs a wrapper before it is a launcher. |
| Shortcut whose target is `cmd /c set ... && start ...` | as the `.cmd` | Has an icon and lives in the Start Menu. Whether a pin keeps the target is the open question. |

**Trap one, and the closest thing to `--env` after `--args`: `setx`.** It is
the obvious way to make the variable stick and it is exactly wrong. Verbatim,
stray word included: "This command writes variables to the master environment
in the registry. Variables set with **setx** variables are available in future
command windows only, not in the current command window."
([setx](https://learn.microsoft.com/windows-server/administration/windows-commands/setx))
So a launcher built on `setx` pins nothing in the run it belongs to, and pins
every later process of that account to one root, which is the opposite of what
a profile manager is for. It also tests as working, because the next window the
tester opens has the variable. The per-window form is the one to use: "The
**set** command, which is internal to the command interpreter (Cmd.exe), sets
user environment variables for the current console window only." (same page)
`[Environment]::SetEnvironmentVariable(..., "User")` has the same defect as
`setx`, and it is what the env-vars page recommends for making a variable
permanent, so the wrong advice is one page away from the right one.

**Trap two: `start` takes a window title first.** Its first parameter is
`"title"`, "Specifies the title to display in the **Command Prompt** window
title bar"
([start](https://learn.microsoft.com/windows-server/administration/windows-commands/start)).
So `start "C:\Program Files\Claude\Claude.exe" --user-data-dir=...` reads
correctly, contains every right string, and launches nothing: the quoted
program path is eaten as a title. The empty first argument, `start "" "C:\..."`,
is the fix. This is the same shape of mistake as `--env` after `--args`, and
the lesser of the two, because it fails loudly.

**Trap three, and the one that may sink the whole approach: shell activation
inherits nothing.** If the app is an MSIX package (W03), a Start Menu entry or
a taskbar pin does not run an executable path. It activates the package by its
Application User Model ID. Microsoft treats activation by that identifier and
launching through an execution alias as different things: "`--with-alias`
Launch the app using its execution alias instead of AUMID activation. The app
runs in the current terminal with inherited stdin/stdout/stderr."
([winapp CLI](https://learn.microsoft.com/windows/apps/dev-tools/winapp-cli/usage))
An activated app is not a child of whatever asked for it, so a variable in the
asking process has no obvious route into it. If that holds, a Start Menu or
taskbar launch is the Windows version of F04's URL handler: a launch path that
cannot carry a config root at all, which the audit can report and cannot fix.
Whether Claude Desktop registers an execution alias, whether that alias takes
`--user-data-dir`, and whether either route carries the environment, are the
three things the probe has to find out.

**Pinning.** Windows identifies what to pin by the Application User Model ID on
the shortcut or the window, and that identifier is also what groups an
application's windows under one taskbar button
([Application User Model IDs](https://learn.microsoft.com/windows/win32/shell/appids)).
A launcher that starts the app through `cmd` produces windows owned by the app
and carrying the app's identity, so the taskbar button the user sees is the
app's own, and pinning that button pins the app rather than the launcher. Since
that pin is what a person will reach for every morning, a launcher that only
works when started from its own shortcut is a launcher that stops being used.
Whether pinning the shortcut file itself preserves the wrapper is what the
probe asks the human to try.

**How to re-check:** the probe writes a `.cmd` launcher and a shortcut to it
into a throwaway directory, proves mechanically whether that form carries the
variable into a process it starts, launches the app through it, and then asks
the reader to pin the shortcut and report what happened. The `.ps1` form is not
tested, because a script that cannot be double-clicked is not a launcher.

### W06 Do the transcript layout and the `cwd` field match F11 and F12, and how is a Windows path encoded?

**Status:** `DOCUMENTED` for the layout and the encoding rule, `REASONED` for
what a drive letter and backslashes become, `UNVERIFIED` for the `cwd` field.

"By default, Claude Code stores transcripts as JSONL at
`~/.claude/projects/<project>/<session-id>.jsonl`, where `<project>` is your
working directory path with non-alphanumeric characters replaced by `-`. For a
working directory whose converted name exceeds 200 characters, Claude Code
truncates the name to 200 characters and appends a hash of the full path, so
the directory name stays within filesystem limits."
([sessions](https://code.claude.com/docs/en/sessions))

With W01's root, that is
`%USERPROFILE%\.claude\projects\<project>\<session-id>.jsonl`, or the same
under a pinned root.

**The encoding rule is platform-neutral, and every character that makes a
Windows path a Windows path is non-alphanumeric.** So `C:\Users\me\src\my-repo`
encodes to `C--Users-me-src-my-repo`: the colon and both separators all become
the same dash. F12's warning gets worse rather than better. Every project on
one drive shares a prefix, and `C:\a\b`, `C:/a/b` and `C-\a\b` collide. Never
try to decode a project directory name; read `cwd`.

That is reasoned from the rule, not observed. Whether Claude Code encodes the
path as typed or after normalising it, and what it makes of a UNC path, which
opens with two separators, is unknown.

**`cwd` is the field D03 reads**, and D03 is the rule that catches real
leakage. F11 records it as observed, on macOS and on Linux. The sessions page
declines to promise it anywhere: "Each line is a JSON object for a message,
tool use, or metadata entry. The entry format is internal to Claude Code and
changes between versions, so scripts that parse these files directly can break
on any release." So on Windows it is unverified until somebody looks.

Two consequences a port must handle even once `cwd` is confirmed present.

**Path comparison changes meaning.** The value will be a Windows path, and
Windows path comparison is case-insensitive: `C:\Src\app` and `c:\src\app` are
one directory. D03 compares paths textually today, so a direct port would miss
a leak between two roots that spell the same directory differently, and D03
failing to find a leak is the worst outcome this tool has.

**D08 still applies.** `CLAUDE_CODE_PROJECT_DIR_NAME` names the project
directory outright, and its documented rules already carry a Windows clause:
"Use 1-64 letters, digits, hyphens, or underscores: don't use a Windows device
name such as `con`." (same page)

**How to re-check:** the probe prints the project directory names under the
throwaway root and the `cwd`, `sessionId` and `version` fields of the first
transcript it finds.

### How these move forward

Someone has to run the probe on Windows, with Claude Code installed and the
desktop app signed in, and paste the output back here.

```powershell
powershell -ExecutionPolicy Bypass -File tools\probe-claude-windows.ps1
```

That settles W02, W03, W04 and W06, and confirms W01 on a real machine rather
than on a documentation page. W05 needs one extra minute from a person: pin the
launcher the probe leaves behind, launch from the pin, and run the leak test to
see which root the session wrote to.

Until then the cross-platform rewrite has a specification with holes in it: the
access control list in W02, the whole of W03, W04 and W05, and the `cwd` field
in W06. W04 is the one that decides whether the Windows desktop half can exist
in the shape the macOS one has.

---

## Prompt-cost timings

Issue #27 asked to measure `agpin which --label` and `agpin guard` under
`/bin/bash` on macOS, since the README puts the first in a shell prompt and the
second runs once per shell start. That measurement could not be taken here:
this session runs in a Linux container, under bash 5.2.21, on container
hardware with no relation to a Mac's. Every number below is from that
environment, not from macOS or from bash 3.2, and is labelled as such rather
than presented as the answer the issue asked for.

**Method.** A loop of 300 calls to `bin/agent-profile which --label` (pinned
to a throwaway `CLAUDE_CONFIG_DIR`) and to `bin/agent-profile guard`, timed
with the shell's `time` builtin, `AGENT_PROFILE_REGISTRY` pointed at an empty
throwaway directory. Repeated twice; the two runs agreed to within about 5%.

**Before the fast path below existed** (script size at the time: 3792 lines):

| Call | Total, 300 runs | Per call |
| --- | --- | --- |
| `bash -c 'exit 0'` (process-start floor) | 0.65s | 2.2 ms |
| `which --label`, pinned | 4.71s | 15.7 ms |
| `which --label`, unpinned | 4.33s | 14.4 ms |
| `guard` | 5.53s | 18.4 ms |
| `bash -n` (parse only, no exec) | 2.19s | 7.3 ms |

**After** the fast path added in this change:

| Call | Total, 300 runs | Per call |
| --- | --- | --- |
| `which --label`, pinned | 0.82s | 2.7 ms |
| `which --label`, unpinned | 1.10s | 3.7 ms |
| `which` (no `--label`, unchanged slow path) | 4.77s | 15.9 ms |

**Reasoning about the decision, given the platform mismatch.** The issue's
threshold is ten milliseconds. The pinned `which --label` measured here, before
the change, was 15.7 ms: 57% past the threshold, on bash 5.2, a materially
faster interpreter than bash 3.2, running on container hardware rather than a
Mac. Nothing about bash 3.2 being older suggests it would parse this script
*faster* than 5.2 does; if anything a script this reliant on command
substitution (`$(...)` forks a subshell per use, and this file uses it
heavily) is exactly the pattern an older, less optimized interpreter tends to
be slower at, not faster. So while the exact millisecond figure on a real Mac
is unmeasured, this is not a case where the platform difference could
plausibly flip the answer from "under ten milliseconds" to "over": the Linux
number was already over, on the faster of the two bash versions. The fast path
was implemented on that basis rather than left provisional.

`guard` was measured for completeness, since the issue named it, but it runs
once per shell start rather than once per prompt, so its 18.4 ms is a one-time
cost at login and was not judged to need a fast path of its own.

**What this does not establish, and how to check it.** The actual number on
the platform this tool supports. On a Mac, with this repository checked out:

```sh
N=300
time ( i=0; while [ "$i" -lt "$N" ]; do bin/agent-profile which --label >/dev/null 2>&1; i=$((i+1)); done )
time ( i=0; while [ "$i" -lt "$N" ]; do bin/agent-profile guard >/dev/null 2>&1; i=$((i+1)); done )
```

run under `/bin/bash` (the system one, for the bash-3.2 numbers the issue
actually asked for) with `CLAUDE_CONFIG_DIR` pinned to a throwaway directory.
`hyperfine 'bin/agent-profile which --label'` if it is installed. Divide the
first `time` result by 300 and compare against ten milliseconds and against
the pinned figure above; update this section rather than adding a new one.

---

## Release signing

What a release artifact's Sigstore certificate names, which is what
`tools/install.sh`, `tools/update-homebrew-formula.sh` and README.md all check
it against. Issue #63.

**Status:** `VERIFIED` 2026-09-14 for the three releases published so far, by
reading the certificate out of each published bundle and by running `cosign
verify-blob` 2.4.1 against both identities. `REASONED` for releases cut after
that date: the mechanism is documented and the workflow now checks itself, but
no release has been cut since the change.

**What the published releases carry.** v0.8.0, v0.9.0 and v0.10.0, which is
every release to date, name the branch and not the tag:

```
URI:https://github.com/mmsge/agent-profile-manager/.github/workflows/release.yml@refs/heads/hovud
```

Both bundles in each release, the tarball's and the one for `SHA256SUMS`, carry
that same identity. `cosign verify-blob` against `@refs/tags/` fails on all of
them with "none of the expected identities matched what was in the certificate,
got subjects [...release.yml@refs/heads/hovud]", and against
`@refs/heads/hovud$` prints `Verified OK`. So the signatures are sound and the
identity they carry is not the one the project promised: anyone who followed
the README's advice to install `cosign` could not install any release with the
one-liner, and the Homebrew formula job failed for the same reason after
v0.10.0.

**Why.** Keyless signing is an OIDC token exchanged for a short-lived
certificate, and the token names the ref the run was started from, not what the
run checked out and not what it tagged afterwards. All three releases were cut
from the Actions tab, where the run's ref was `refs/heads/hovud` and the tag was
created at the end of the run.

**What changed on 2026-09-14.** `.github/workflows/release.yml` no longer builds
anything on a branch. A manual run validates, creates the tag, and starts the
same workflow again on `refs/tags/<tag>`; that second run builds, signs and
publishes, so the certificate names the tag. After signing and before
publishing, the workflow verifies both bundles with the identity and issuer it
reads out of `tools/install.sh`, and fails rather than publishing something the
documented command would reject. The tag now exists before the build, so a
failed run deletes it when no release exists for it yet.

**How to re-check**, for any release, on a machine with `cosign`:

```sh
tag=v0.10.0
version="${tag#v}"
base=https://github.com/mmsge/agent-profile-manager/releases/download/$tag
curl -fsSL -O "$base/agent-profile-$version.tar.gz"
curl -fsSL -O "$base/agent-profile-$version.tar.gz.sigstore"
cosign verify-blob \
    --bundle "agent-profile-$version.tar.gz.sigstore" \
    --certificate-identity-regexp '^https://github\.com/mmsge/agent-profile-manager/\.github/workflows/release\.yml@refs/tags/' \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com \
    "agent-profile-$version.tar.gz"
```

For v0.8.0, v0.9.0 and v0.10.0 that fails, and the same command with
`@refs/heads/hovud$` in place of `@refs/tags/` succeeds. For anything cut after
2026-09-14 it should succeed as written; if it does not, the release workflow
published something its own verification step should have stopped, and that is
the thing to go and look at.

Without `cosign`, the certificate can be read straight out of the bundle, which
is how the three above were established:

```sh
jq -r .cert "agent-profile-$version.tar.gz.sigstore" | openssl base64 -d -A \
    | openssl x509 -noout -text | grep -o 'URI:.*'
```

---

## After an agent update

1. `agent-profile verify`
2. If it reports anything broken, fix the tool before trusting `doctor` again.
3. If the desktop app updated, `bash tools/probe-claude-desktop.sh` and compare
   against F05. Do this per profile, not once: F17 means each app profile
   carries its own Claude Code and updates on its own schedule, so an
   assumption can break for one profile while holding for the others.
4. Confirm a real desktop session still lands in the right root (F01):

   ```sh
   agent-profile desktop <name>     # start a Code session in the app, then
   find "$HOME"/.claude* -name '*.jsonl' -mmin -3
   ```

5. If an IDE extension is installed, do the same for it (F19). The VS Code
   extension bundles a copy of the agent of its own, so it is a third thing
   that updates on its own schedule, and the extension can move ahead of the
   CLI on `PATH`.

   ```sh
   agent-profile code <name> ~/src/some-project    # or: idea
   find "$HOME"/.claude* -name '*.jsonl' -mmin -3
   ```

   Then launch the same IDE from the Dock and run the `find` again. The two
   answers should differ. If they stop differing, F19 has changed and what D16
   tells a reader to do is wrong.

6. Update the "Last full review" line and the affected entries above.
