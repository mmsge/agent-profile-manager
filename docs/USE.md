# Daily use

Everything after setup: the commands, the guard, the picker, pinning a
shell, a profile per directory, completions and the output levels. Every output
shown is generated from a real run of the tool.

## The commands

```sh
agpin                     # ask which profile, and terminal or desktop
agpin new brygga          # create root, app data dir and registry entry
agpin brygga              # run Claude Code pinned to that profile
agpin run brygga          # the same thing, spelled out
agpin shell brygga        # a subshell pinned to that profile
eval "$(agpin env brygga)"  # pin the shell you are already in
agpin which               # what am I pinned to?
agpin teams brygga on     # agent teams for that profile's terminal and IDE sessions
agpin list                # every profile, its account and sessions
agpin doctor              # is the separation actually holding?
agpin doctor --json       # the same audit, as one JSON document
agpin doctor --report audit  # audit.json and audit.md, dated, to hand over
agpin version --check     # am I running the newest release?
agpin desktop brygga      # launch the desktop app pinned
agpin app brygga          # build its Dock launcher
agpin code brygga ~/src/x   # launch VS Code pinned, --app Cursor for Cursor
agpin idea brygga ~/src/x   # the same for the JetBrains IDEs
agpin shellrc             # the rc-file lines, in your own shell's dialect
eval "$(agpin guard)"     # refuse to run the agent unpinned
claude brygga             # with the guard on, this pins and runs
agpin here brygga         # this directory and everything under it use brygga
claude                    # with the guard on and a .agpin above, this pins and runs
```

Adding a fourth account is one command and no edit to any file.

**The tool names itself by whichever name you invoke.** Run it as `agpin` and
every message, error and suggested fix says `agpin`; run it as `agent-profile`
and they say that. That matters because a finding telling you to run a
command not on your `PATH` is worse than no suggestion at all. The built-in
help is the full reference, and it is generated here so it cannot drift:

<!-- BEGIN GENERATED: example help (tools/gen-doc-examples.sh) -->
```sh
agpin help
```

```
agpin: Agent Profile Manager

Keeps several agent accounts separate on one machine by giving each its own
config root, and audits that the separation actually holds.

USAGE
  agpin                  Ask which profile and where to open it.
  agpin <command> [arguments]

PROFILES
  new <name> [--agent NAME] [--root PATH] [--app-data PATH] [--explain]
                          Create a config root, an app data dir and a registry
                          entry. Nothing is copied into the root from anywhere.
                          Safe to run twice. Default output is a few lines:
                          what happened and the next command. --explain
                          restores the full rationale.
  list [--json]           Every profile with its root, account and session
                          count.
  remove <name> [--purge] Retire a profile. It removes the registry entry and
                          prints everything else the profile still has on this
                          machine, with the command that deletes each one.
                          --purge deletes the root, the app data dir and the
                          launcher too, after you type the name back at a
                          prompt, and only from a terminal. It never touches
                          the credential, in either form.

PINNED EXECUTION
  <name> [args...]        Run the agent's CLI pinned to that profile. A bare
                          profile name is short for run.
  run [name] [args...]    Run the agent's CLI pinned to a profile. With no
                          name, or a first argument that is a flag, the
                          profile comes from the .agpin covering this
                          directory.
  shell [name]            Open an interactive subshell pinned to a profile,
                          or to the .agpin's when no name is given.
  env [name]              Print exports. Use: eval "$(agpin env work)"
                          With no name, the .agpin's profile.
  path <name>             Print a profile's config root.
  which [--label] [--explain]
                          Which profile this shell is pinned to, if any.
                          --explain adds why an unpinned shell matters.
  teams <name> [on|off] [--explain]
                          Turn the agent's experimental agent teams on or off
                          for a profile, or say which it is. Kept in the
                          registry entry, outside the root, and exported by
                          run, shell, env, code and idea. The desktop app has
                          no agent teams, so desktop and app are unchanged.
                          --explain adds what it reaches and what to know
                          before turning it on.

DIRECTORIES
  here                    Which .agpin covers this directory, and why. The
                          lookup walks up through the parents, never down,
                          and the nearest file that covers it wins.
  here <name> [--no-subfolders] [--only-in PATH]... [--only-valid-here] [--force]
                          Write ./.agpin naming a profile, and trust it. It
                          covers this folder and all its subfolders unless
                          --no-subfolders. --only-in limits it to subfolders,
                          relative to here. --only-valid-here makes it count
                          only where it is, so a copy elsewhere is ignored.
                          The file is labelled lines anyone can read:
                            profile: brygga
                            include-subfolders: yes
  here --name             Print the profile alone, for scripts.
  here --remove           Delete ./.agpin and forget that it was trusted.
  trust [path]            Trust a .agpin, exactly as it is now, after showing
                          it. A file is ignored until trusted, and any edit
                          makes it untrusted again. With no path, the nearest
                          .agpin walking up.
  untrust [path]          Stop trusting one.
  autopin [--shell bash|zsh|fish]
                          Print a hook that pins the shell as you cd: into a
                          directory a trusted .agpin covers, and out again.
                          It only ever removes a pin it made. Add to your rc
                          file: eval "$(agpin autopin)"

IDEs
  code <name> [path] [--app NAME] [--new-instance]
                          Launch VS Code pinned to a profile, opening PATH if
                          given. --app names another application in the same
                          family, such as --app Cursor. Refuses when that
                          editor is already running, because the launch would
                          land in the running instance and be pinned to
                          whatever it was started with; --new-instance starts a
                          separate one, with its own settings kept under this
                          profile, so the pin applies anyway. --new-instance
                          is refused for an --app outside the VS Code family,
                          because it works by passing --user-data-dir and an
                          editor that ignores that flag is not separate.
  idea <name> [path] [--app NAME]
                          The same for the JetBrains IDEs, IntelliJ IDEA by
                          default; --app PyCharm and so on. It refuses on a
                          running IDE for the same reason, and has no
                          --new-instance: quit it and run this again.
                          An IDE started any other way runs its Claude Code
                          extension unpinned, because the extension takes the
                          config root from the IDE's own process environment
                          and a Dock or Spotlight launch carries none. doctor
                          reports an installed extension as D16.

DESKTOP
  desktop <name>          Launch the desktop app pinned to a profile. Running
                          agpin with no arguments asks instead.
  app <name> [--applet PATH] [--icon PNG] [--explain]
                          Generate or repair the AppleScript applet that
                          launches a profile from the Dock. Safe to run twice,
                          and it says which of the two happened. --icon takes a
                          1024px PNG; at Dock size only a single initial and a
                          distinct colour per account are legible. --explain
                          restores the full rationale and how to confirm the
                          pin actually took.

SHELL
  shellrc [--shell bash|zsh|fish] [--explain]
                          Print the three lines worth adding to your shell rc
                          file, in one shell's dialect and no other, with the
                          file they belong in. The shell comes from --shell,
                          or from $SHELL; --explain prints all three forms and
                          what each line does. Nothing is written anywhere.
  guard [--shell bash|zsh|fish]
                          Print a shell function that refuses to run the agent
                          unpinned, and turns a leading profile name, or a
                          trusted .agpin covering the directory, into a pinned
                          run. Pinned, it refuses when a .agpin here names
                          another profile. bash and zsh share one form; fish gets
                          its own, chosen by --shell or by reading $SHELL when
                          --shell is not given. Add to your rc file:
                            eval "$(agpin guard)"
  completion bash|zsh|fish
                          Print a completion script covering every subcommand,
                          its flags, and profile names. Profile names are
                          looked up when the shell asks, not baked into the
                          script, so a new profile completes without
                          re-sourcing anything. Add to your rc file:
                            eval "$(agpin completion bash)"    # bash
                            eval "$(agpin completion zsh)"     # zsh
                            agpin completion fish | source     # fish

AUDIT
  doctor [--json] [--report FILE] [--keychain-scan] [--quiet] [--explain]
                          Check that the profiles are actually isolated.
                          --keychain-scan also enumerates the whole login
                          Keychain for orphaned entries (D12), which reads
                          every item's attributes and is slow on a large
                          Keychain, so it is off by default.
                          --json prints the audit as one JSON document.
                          --report writes FILE.json and FILE.md, a dated
                          audit of this machine to hand to someone else.
                          The exit code is the same either way.
                          --quiet prints nothing on a clean run and exits 0;
                          a finding still prints in full and exits as always,
                          for cron and shell hooks. Findings are the product,
                          so --explain adds nothing here today.
                          Schema: docs/AUDIT-SCHEMA.md
  verify [--json] [--quiet] [--explain]
                          Re-check the behavioural assumptions this tool rests
                          on. --quiet and --explain work as they do for doctor.
  explain                 Explain the scheme and where each profile's data
                          lives, in full, always. Not the --explain flag above:
                          this is its own command, for when the reader wants
                          the whole layout rather than one command's rationale.

OTHER
  version [--check]       Print the version. --check compares it against the
                          newest release and exits non-zero when this one is
                          behind. It downloads nothing and installs nothing.
  help

OUTPUT LEVELS
  new, app, which and doctor's and verify's --explain, plus running with
  AGENT_PROFILE_EXPLAIN=1 set, all mean the same thing: print the reasoning
  behind a line, not only the line. Nothing here changes what a command does,
  what it exits with, or what --json or --report FILE contain -- those are
  the same document at every level. Only the terminal gets shorter or longer.

EXIT CODES
  0  success, nothing to report
  1  usage error, unknown profile or agent, missing dependency,
     version --check found a newer release, or remove was aborted or
     could not delete everything it was asked to
  2  doctor found an isolation problem
  3  verify found an assumption that no longer holds
  4  verify could not check something it wanted to check

Nothing is ever shared, copied or symlinked between two config roots.
```
<!-- END GENERATED: example help -->

## Just asking

Run it with no arguments and it asks:

<!-- illustrative: the picker needs a terminal, and its prompts and the answers typed at them cannot be captured from a pipe -->
```
Which profile?
  1) brygga
  2) havnelab
  3) torg

Profile [1-3, Return to cancel]: 2

Where?
  1) desktop app
  2) terminal
  3) subshell

Open [1-3, Return to cancel]: 1
```

Five characters and two keystrokes, which beats `agpin desktop havnelab` when
you open pinned apps all day. "subshell" is the third surface: a pinned
interactive shell, the same one `agpin shell havnelab` opens, for when you
want more than one command against that profile without leaving the terminal.

An empty answer cancels rather than defaulting to the first profile: silently
picking one is how you end up in the wrong account without noticing.

The prompt only appears on a terminal. Piped or scripted, the bare command
still prints help and exits non-zero exactly as before, so nothing reading the
output can hang waiting for an answer.

## Pinning a shell

`run` pins one invocation. `shell` opens a subshell that stays pinned until
you `exit`. `env` prints the export for the shell you are already in:

<!-- BEGIN GENERATED: example env (tools/gen-doc-examples.sh) -->
```sh
agpin env brygga
```

```
export CLAUDE_CONFIG_DIR='/Users/alex/.claude-brygga'
```
<!-- END GENERATED: example env -->

`which` says what the current shell is pinned to, derived from the pinned
root every time rather than from anything stored:

<!-- BEGIN GENERATED: example which-pinned (tools/gen-doc-examples.sh) -->
```sh
eval "$(agpin env brygga)"
agpin which
```

```
Pinned to brygga
  agent     claude
  CLAUDE_CONFIG_DIR=/Users/alex/.claude-brygga
  profile   brygga
```
<!-- END GENERATED: example which-pinned -->

<!-- BEGIN GENERATED: example which-unpinned (tools/gen-doc-examples.sh) -->
```sh
agpin which
```

```
Not pinned to any profile.
Pin with: eval "$(agpin env <profile>)"
```
<!-- END GENERATED: example which-unpinned -->

`which --label` prints the label and nothing else, and exits non-zero when
nothing is pinned, which is what makes it safe in a prompt:

```sh
PROMPT='$(agpin which --label 2>/dev/null) %~ %# '
```

The label is stored nowhere, so it cannot drift away from the root it names;
an unpinned shell shows no label rather than a stale one. That guarantee, and
the one root where it has to work differently, are explained in
[A prompt that cannot lie](DESIGN.md#a-prompt-that-cannot-lie). If the label
is calling `agpin` on every command more often than you would like,
[Faster: caching the label per shell](DESIGN.md#faster-caching-the-label-per-shell)
has a zsh and a starship form that only call out when `CLAUDE_CONFIG_DIR`
actually changes.

A per-command pin, `CLAUDE_CONFIG_DIR=… claude`, pins that one invocation
without ever touching the shell's own environment, so the prompt keeps
showing whatever the shell was already pinned to, or nothing. Run `agpin
which` for the true state of the invocation you are about to make, not the
prompt.

## Agent teams

Claude Code's [agent teams](https://code.claude.com/docs/en/agent-teams), one
session leading several teammate sessions, are experimental and off by
default. They are turned on by one variable in the process environment, which
is the thing this tool already controls per profile, so the switch is per
profile and lives in the registry entry, outside the root:

<!-- BEGIN GENERATED: example teams-on (tools/gen-doc-examples.sh) -->
```sh
agpin teams brygga on
```

```
Agent teams on for brygga.
From now on agpin run, shell, env, code and idea export CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1.
Not the desktop app: it has no agent teams, so desktop and app are unchanged.
Next: agpin run brygga
```
<!-- END GENERATED: example teams-on -->

From then on `run`, `shell`, `code` and `idea` carry the variable beside the
root, and `env` prints it as a second export:

<!-- BEGIN GENERATED: example teams-env (tools/gen-doc-examples.sh) -->
```sh
agpin env brygga
```

```
export CLAUDE_CONFIG_DIR='/Users/alex/.claude-brygga'
export CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1
```
<!-- END GENERATED: example teams-env -->

`agpin teams brygga` with no state says which it is, `off` turns it back off,
and `--explain` on any of the three prints what the switch reaches and what
to know before throwing it. A shell pinned with `env` before the change keeps
the exports it was given until it is pinned again, and `which` reports the
variable from the environment, never from the registry, for the same reason
it derives the label from the root.

**The desktop app is not covered.** The Claude Code documentation is plain
that agent teams "are available in the CLI, not in Desktop", so `desktop` and
`app` are unchanged by the switch: a launcher carrying a variable the app
ignores would claim more than it does. Three more things, all from the same
documentation and quoted in [F26](FACTS.md#f26-agent-teams-are-one-variable-and-the-desktop-app-has-none):
`claude -p` ignores the variable; a root whose own `settings.json` sets it
to `0` stays off, because a settings file wins over an export for this
variable and this tool never reads a root's settings to say so; and enabling
it changes ordinary delegation, so a subagent the agent names becomes a
teammate and teams can form without being asked for. Whether the second
`--env` that `code` and `idea` add reaches the editor the way the first does
is the one part not yet checked on a Mac, and F26 says how to check it.

Nothing is written inside the root for any of this. Setting the variable in
the root's `settings.json` `env` block would reach the same sessions, but it
means rewriting a file that carries hooks and permission rules this tool does
not understand, which is why that stays on the not-built list in
[Design notes](DESIGN.md#not-built-and-deliberately).

## Refusing to run unpinned

```sh
eval "$(agpin guard)"
```

This is the only real mitigation for the one hole the audit cannot close. An
unpinned run writes to the default root, and if a profile owns that root,
`doctor` can no longer tell the two apart. Stopping the run is what is left.

The function refuses, names the profiles you have, and shows how to pin:

<!-- BEGIN GENERATED: example guard-refusal (tools/gen-doc-examples.sh) -->
```sh
eval "$(agpin guard)"
claude
```

```
Refusing to run claude unpinned.
Nothing is pinned, so this would write to the default root,
under whichever account last logged in there.

Name one to use it, for example: claude <profile> [args...]

Profiles on this machine:
  brygga
  havnelab

Or pin the shell: eval "$(agpin env <profile>)"
Override:         command claude [args...]
```
<!-- END GENERATED: example guard-refusal -->

An explicit `command claude` still works, because an escape hatch you can see
beats one people find by deleting the guard from their rc file.

**A leading profile name is the shortcut**, so the refusal is rarely the end of
it:

```sh
claude brygga              # runs pinned to brygga
claude torg --continue     # arguments after the name are passed straight on
```

The tool takes the same shortcut, so `agpin brygga` is short for
`agpin run brygga`. There a subcommand always wins: every command is matched
before the fallback, so a profile named `doctor` or `app` cannot shadow one,
and the worst case is that it needs the explicit `run` form.

This applies **only when nothing is pinned**, and that is what makes it safe:
the alternative on that path is a refusal, so there is no working invocation
for it to shadow. Once a shell is pinned, the argument is left alone, because
`claude` takes a prompt there and stealing a word that happened to match a
profile name would break it.

It is printed rather than installed, and re-derived on every shell start, for
the same reason the prompt label is: a copy in a dotfile drifts from the tool,
and this one would drift silently.

**fish gets its own form**, because fish functions are not bash or zsh
functions:

```fish
agpin guard --shell fish | source
```

Same refusal, same leading-profile-name shortcut, same `command claude`
escape hatch, spelled in fish: `$argv` rather than `"$@"`, `$status` rather
than `"$?"`. With no `--shell`, `guard` reads `$SHELL` and chooses the bash and
zsh form unless it ends in `fish`, so `eval "$(agpin guard)"` and
`agpin guard --shell fish | source` both do the right thing without you having
to say which shell you are in.

What the guard cannot see, scripts, cron jobs, MCP servers that spawn the CLI
and the `command claude` hatch itself, is listed in
[What this does not protect against](LIMITS.md).

## A profile per directory

When every customer lives under its own directory, the directory can say which
account the work belongs to. A file named `.agpin` names the profile for the
directory it sits in and, by default, everything under it:

<!-- BEGIN GENERATED: example here-write (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga
agpin here brygga
```

```
Wrote /Users/alex/work/brygga/.agpin: brygga for this folder and all its subfolders.
Trusted on this machine. Edit it by hand and it needs agpin trust again.
Next: claude, with the guard installed, or agpin run, pins to brygga here.
```
<!-- END GENERATED: example here-write -->

From then on, anywhere under `~/work/brygga`, `claude` with the guard
installed and `agpin run` with no name both pin to `brygga`, and the prompt
label shows `brygga` even before the shell is pinned. `agpin shell` and
`eval "$(agpin env)"` take the profile from the file the same way. A profile
named on the command line always wins over the file.

**The lookup walks up, never down.** From the current directory it checks
each parent in turn, and the nearest file that covers the current directory
wins. `agpin here` says which file that is, and which it passed over on the
way:

<!-- BEGIN GENERATED: example here-report (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga/api/src
agpin here
```

```
This directory uses brygga.
  file     /Users/alex/work/brygga/.agpin
  covers   its folder and all its subfolders
  trusted  yes
This shell is not pinned. claude, with the guard installed, and agpin run pin to brygga here.
```
<!-- END GENERATED: example here-report -->

**The file** is labelled lines, one `key: value` per line, so anyone opening
it can tell what it says without knowing the tool. Only `profile:` is
required:

<!-- illustrative: the contents of a file, not the output of a command -->
```
# Which agpin profile to use here
profile: brygga
include-subfolders: yes             # yes, the default: every folder below too; no: this folder alone
only-in: api                        # only these subfolders, relative to the file; may repeat
only-in: web
only-valid-at: /Users/alex/work/brygga   # ignored anywhere but this folder
```

| Key | Value | Meaning |
| --- | --- | --- |
| `profile` | a profile name | The profile to use. Required, once. |
| `include-subfolders` | `yes` or `no` | `yes`, the default, covers every folder below as well. `no` covers the one folder alone. |
| `only-in` | a subfolder, relative to the file | Covers only these subfolders, and below them unless `include-subfolders: no`. May repeat. The file's own folder is then not covered. |
| `only-valid-at` | an absolute path | The file counts only while it sits in exactly this folder. |

`agpin here brygga --only-in api --only-in web --only-valid-here` writes the
same file, and `--no-subfolders` writes `include-subfolders: no`. A `#`
starts a comment at the start of a line or after a space, so a path with a
`#` in it stays whole. A file that does not cover the current directory is
skipped, and the walk goes on to the parents, so a file with
`include-subfolders: no` in a subfolder does not hide the one above it from
the folders beside it.

`only-valid-at` is for files that travel. A copy, a move or a clone of a
repository that carries one is inert anywhere but the folder it names.
Unknown keys, a misspelt one included, make the file unusable rather than
ignored, since a typo that quietly fell back to the default would widen its
reach, and the message names the line.

**A file counts only once it is trusted.** A cloned repository can ship a
`.agpin`. It can only name a profile that already exists on this machine, but
that is enough to send one customer's work to another customer's account.
`agpin here` trusts the file it writes. Anything else, and any edit at all, is
ignored until `agpin trust` has shown it to you and recorded it:

<!-- BEGIN GENERATED: example here-changed (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga
agpin here
```

```
No .agpin covers this directory.

Passed over on the way up, because they do not cover this directory:
  /Users/alex/work/brygga/.agpin: it is only for api, and this is none of them
```
<!-- END GENERATED: example here-changed -->

<!-- BEGIN GENERATED: example here-trust (tools/gen-doc-examples.sh) -->
```sh
agpin trust ~/work/brygga
```

```
/Users/alex/work/brygga/.agpin:
  | # Which agpin profile to use here. Written by agpin here, and trusted
  | # on this machine only: edit it, and it needs agpin trust again.
  | profile: brygga
  | include-subfolders: yes
  | only-in: api

Trusted: brygga for api only, including its subfolders.
Any edit to it, even one character, needs agpin trust again.
```
<!-- END GENERATED: example here-trust -->

The trust list holds each file's path and the sha256 of its exact bytes, in
`~/.config/agent-profiles/trusted-agpin`, beside the registry and outside every
root. `agpin untrust` takes a file off it, and `agpin here --remove` deletes
the file in the current directory and its entry together. An untrusted file
stops the walk where it is: the parent's file does not get to speak instead,
because the nearer file named somebody else.

**A pin and a file that disagree are refused.** With the shell pinned to one
profile in a directory whose file names another, one of the two is wrong, and
the tool cannot know which:

<!-- BEGIN GENERATED: example guard-agpin (tools/gen-doc-examples.sh) -->
```sh
eval "$(agpin guard)"
eval "$(agpin env brygga)"
cd ~/work/havnelab
claude
```

```
Refusing to run claude: this shell is pinned to brygga, and /Users/alex/work/havnelab/.agpin names havnelab.
One of the two is wrong, and running would write to whichever it is.
Use the directory's:  agpin run havnelab
Or keep the pin:      command claude [args...]
```
<!-- END GENERATED: example guard-agpin -->

`agpin run`, `shell` and `env` with no name refuse in the same place, and
`agpin which` names the file that disagrees.

**Pinning as you move** is one more line in the rc file, and it is optional:

```sh
eval "$(agpin autopin)"            # bash and zsh
agpin autopin --shell fish | source  # fish
```

With it, `cd` into a directory a trusted file covers and the shell is pinned to
that profile, with the profile's options such as agent teams; `cd` out and the
pin is taken away again. It only ever removes a pin it made itself. A shell
pinned by hand, with `env` or `shell`, is left exactly as it is, with a warning
when a directory disagrees, and the guard then refuses there until they agree.
`agpin shellrc` prints the line commented out beside the other three.

**What it does not reach.** A `.agpin` is read by this tool, so it acts only
through this tool: the guard, `run`, `shell`, `env`, `which` and `autopin`.
`claude` without the guard, `command claude`, the desktop app, and an IDE
started any way but `agpin code` or `agpin idea` with a profile named never
look at it. Nothing is written inside a root for it either: the file names a
profile, never a root, so it cannot become something two roots share.

## Completions

```sh
eval "$(agpin completion bash)"     # bash
eval "$(agpin completion zsh)"      # zsh
agpin completion fish | source      # fish
```

Tab-completes every subcommand, its flags, and profile names, whichever name
you invoke it as. Profile names are looked up by calling back into `agpin` at
completion time rather than being written into the script, so a profile
created after you last sourced it still completes; nothing needs re-sourcing
except when a new release adds a subcommand.

Printed rather than installed, for the same reason `guard` is: this tool never
writes to a completion directory or your rc file. Add the line above to it
yourself, once, and `agpin shellrc` prints it beside the other two lines worth
having, already in the right dialect for your shell.

## Output levels

Default output states what happened and the next command, in a few lines,
because `new`, `app` and `which` run many times over a profile's life and the
reader has seen the reasoning before. `--explain` on any of those, or on
`doctor` and `verify`, restores the full rationale, and setting
`AGENT_PROFILE_EXPLAIN=1` does the same for every command at once. Compare
`agpin new brygga` and `agpin new brygga --explain` in
[the setup guide](SETUP.md#step-2-create-one-profile-per-account).

`doctor --quiet` and `verify --quiet` go the other way: nothing at all on a
clean run, and the exit code carries the answer, for cron entries and shell
hooks. A finding still prints in full.

<!-- BEGIN GENERATED: example doctor-quiet (tools/gen-doc-examples.sh) -->
```sh
agpin doctor --quiet
```
<!-- END GENERATED: example doctor-quiet -->

Neither level changes what a command does, what it exits with, or what
`--json` and `--report FILE` contain: those are the same document at every
level. Only the terminal gets shorter or longer. `--quiet` wins over
`--explain` whichever order they are given in. How that falls out of the way
output is produced is in [One stream, two renderings](DESIGN.md#one-stream-two-renderings)
and [the audit schema](AUDIT-SCHEMA.md).

## explain

`agpin explain` states the scheme in plain language and shows where this
machine's data currently lives, for when you come back to this in six months.
It is the whole layout, always, and not the `--explain` flag above:

<!-- BEGIN GENERATED: example explain (tools/gen-doc-examples.sh) -->
```sh
agpin explain
```

```
THE SCHEME

A profile is one account, kept apart from every other account by giving it its
own config root. The root is chosen by an environment variable, and everything
the agent stores goes under it: settings, session transcripts, auto memory,
commands, skills, agents, plugins, plans, backups, the credential and the state
file. Two profiles therefore share no file at all.

Credentials are keyed to the root path. That is what makes separate roots give
genuinely separate logins, and it is also why a root can never be moved or
renamed: doing so invalidates its login. Create a new profile instead.

Pinning to the default root is not the same as not pinning. When the variable
is set, the state file moves inside the root, so the two produce different
layouts. Anything that runs with nothing pinned writes to the default root,
which is exactly what doctor reports.

TWO IDENTITIES, AND THEY CAN DISAGREE

A profile has two of them. The app data directory selects the desktop app's own
login, the one whose name you see in the app. The config root selects where its
embedded agent writes. They are independent, and they have already been seen
disagreeing: the app showed the right account for weeks while its sessions were
writing into another account's root. So the app naming an account is not
evidence that anything is pinned. Read both, always.

The terminal and the desktop are pinned by different means. In a terminal the
variable is exported, by run, shell or env. The desktop app gets it through
`open --env`, which is what `desktop` runs and what the applet `app` generates
contains. There is no third way that works: a bundle wrapping a shell script
never launches, and running the app binary from a terminal kills it when the
shell exits.

One more asymmetry worth knowing. A status line shows which root a terminal
session is using, but the desktop pane renders none, so there is no equivalent
indicator inside the app. For the desktop, the launcher is the guarantee and
doctor's D13 is the check.

NOTHING IS SHARED

No symlinks, no shared parent, no copied settings, no seeding a new root from an
old one, no template. A new root holds nothing from any other profile. That
means it also has none of the hooks or guardrails your other profiles have, and
the fix for that is to set them up in the new root directly, never to copy them
across.

WHAT THIS TOOL STORES

Only the registry, at the path shown below, outside every config root. One
plain key=value file per profile holding the agent, the root, the app data
directory, the applet that launches it and the creation date. Nothing else. The
label you see in a prompt is
derived from the pinned root every time it is needed, so it cannot drift away
from the root it names.

The tool never reads, writes or moves a credential, never edits the agent's own
state files, and never migrates data between roots.

ON THIS MACHINE

  registry    /Users/alex/.config/agent-profiles

  claude
    variable       CLAUDE_CONFIG_DIR
    binary         claude
    default root   /Users/alex/.claude
    unpinned state /Users/alex/.claude.json
    desktop app    /Applications/Claude.app

  profiles
    brygga       root      /Users/alex/.claude-brygga
                 app data  /Users/alex/Library/Application Support/Claude-Brygga
                 launcher  (none; agpin app brygga)
    havnelab     root      /Users/alex/.claude-havnelab
                 app data  /Users/alex/Library/Application Support/Claude-Havnelab
                 launcher  (none; agpin app havnelab)

AFTER AN AGENT UPDATE

  Run: agpin verify
  It re-checks the behavioural assumptions this tool rests on and says
  which it could not check. The answers and their evidence are recorded
  in docs/FACTS.md in the repository.

  There is no single agent version on a machine like this. Each desktop
  profile downloads its own copy under its app data directory, so they
  update independently of each other and of the CLI.
```
<!-- END GENERATED: example explain -->
