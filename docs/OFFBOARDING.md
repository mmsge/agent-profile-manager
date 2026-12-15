# When an engagement ends

Engagements end, and the customer's data has to leave the laptop. The
machinery that kept that account separate is exactly what makes it hard to
find: a config root, an app data directory, a Dock launcher and a Keychain
entry, in four different places, none of them named after the customer.
Deleting a registry file by hand and then hunting for the rest is how a
transcript survives on a machine for another two years. Every output shown is
generated from a real run of the tool.

```mermaid
flowchart TD
    D["agpin remove brygga --purge --dry-run"] --> V["shows the whole plan<br/>changes nothing"]
    V --> U["agpin remove brygga --purge"]
    U --> T["you type the name back"]
    T --> L["claude auth logout, pinned to the root<br/>the agent deletes its own login"]
    L --> X["deletes the root with every transcript,<br/>the app data and the launcher"]
    X --> C["reads every item back:<br/>deleted, none or STILL HERE"]
    C --> B["agpin doctor --keychain-scan: quiet"]
    R["agpin remove brygga"] --> E["deletes the registry entry only"]
    E --> P["prints every remaining piece<br/>with the command that deletes it"]
    P --> A["agpin doctor: D06 and D14 until the paths are gone"]
```

The short version: preview with `--dry-run`, run `--purge`, read the
`Checked afterwards` list, then run `agpin doctor --keychain-scan`.

## See it first: --dry-run

`--dry-run` prints what a command would do and changes nothing. It logs
nothing out, deletes nothing and leaves the profile registered. It asks no
question, so it runs where `--purge` itself refuses to, from a script or a
pipe, and its output can be saved and read again on the day:

<!-- BEGIN GENERATED: example remove-dry-run (tools/gen-doc-examples.sh) -->
```sh
agpin remove brygga --purge --dry-run
```

```
Dry run: nothing was changed. Without --dry-run, this would ask you to type
the profile name back, and then:

Log out first:

  log out      CLAUDE_CONFIG_DIR='/Users/alex/.claude-brygga' claude auth logout
               Claude Code's own logout, which deletes the login for this root

Then delete:

  config root  /Users/alex/.claude-brygga
               3 session(s), every chat transcript this profile has
  app data     /Users/alex/Library/Application Support/Claude-Brygga
  launcher     /Users/alex/Applications/Claude-Brygga.app
  registry     /Users/alex/.config/agent-profiles/brygga.conf

Not on this machine, so not deleted by this command:

  Chats in the desktop app and on claude.ai are kept in the account itself.
  Delete them at claude.ai, signed in as that account, or ask whoever
  administers it. The logout ends the login on this machine only; a login
  on another device is not touched.

Run it for real: agpin remove brygga --purge
```
<!-- END GENERATED: example remove-dry-run -->

It is the same list the purge shows before it asks for the name, worked out
the same way, plus what the purge leaves for you: `.agpin` files that still
name the profile, and the chats that live in the account rather than on this
machine. Anything the purge would refuse is listed under `Not deleted`, with
the reason, so there is no surprise on the day. `agpin remove brygga
--dry-run`, without `--purge`, previews the plain form below in the same way.

## remove --purge

`--purge` logs the account out, does the deleting, and then checks:

<!-- BEGIN GENERATED: example remove-purge (tools/gen-doc-examples.sh) -->
```sh
agpin remove brygga --purge
```

```
Purging profile brygga. This permanently deletes:

  log out      CLAUDE_CONFIG_DIR='/Users/alex/.claude-brygga' claude auth logout
               Claude Code's own logout, which deletes the login for this root

  config root  /Users/alex/.claude-brygga
               3 session(s), every chat transcript this profile has
  app data     /Users/alex/Library/Application Support/Claude-Brygga
  launcher     /Users/alex/Applications/Claude-Brygga.app
  registry     /Users/alex/.config/agent-profiles/brygga.conf

This cannot be undone. Type the profile name to confirm: 
Logged out: CLAUDE_CONFIG_DIR='/Users/alex/.claude-brygga' claude auth logout
Deleted /Users/alex/.claude-brygga
Deleted /Users/alex/Library/Application Support/Claude-Brygga
Deleted /Users/alex/Applications/Claude-Brygga.app

Unregistered brygga

Checked afterwards:

  deleted    config root  /Users/alex/.claude-brygga
  deleted    sessions     3 session(s), with the config root
  deleted    app data     /Users/alex/Library/Application Support/Claude-Brygga
  deleted    launcher     /Users/alex/Applications/Claude-Brygga.app
  deleted    registry     /Users/alex/.config/agent-profiles/brygga.conf
  logged out login        Keychain entry Claude Code-credentials-f241ebcd

Nothing that belonged to brygga is left on this machine.

Not on this machine, so not deleted by this command:

  Chats in the desktop app and on claude.ai are kept in the account itself.
  Delete them at claude.ai, signed in as that account, or ask whoever
  administers it. The logout ends the login on this machine only; a login
  on another device is not touched.

Then run: agpin doctor --keychain-scan
It reads the whole machine again, the Keychain included, so a login or a
path left by anything this command could not see is found there.
```
<!-- END GENERATED: example remove-purge -->

It lists what it is about to do, then asks you to type the profile name back;
the name typed at the prompt is not shown above. Anything else aborts having
done nothing at all: no logout and no delete, and a prefix of the name is not
the name. It refuses outright when stdin is not a terminal, so no script can
purge and no pipeline can answer the question for you.

### The logout

Once the name is typed, and before anything is deleted, it runs Claude Code's
own logout pinned to the profile's root,
`CLAUDE_CONFIG_DIR=<root> claude auth logout`. That deletes the login for that
root, the Keychain entry on a Mac and the `.credentials.json` file everywhere
else ([F27](FACTS.md#f27-claude-auth-logout-deletes-the-login-for-the-pinned-root)).
The tool still never reads, writes or deletes a credential itself; the agent
removes its own login, and the tool reads back whether it is gone.

It does not log out a root it is not going to delete, a symlink or a root
another profile also names, because that would sign out an account you did
not ask it to retire. Without a `claude` command on your `PATH` nothing can
log out, and the screen says so before it asks for the name. In both cases,
and when the logout itself fails, the data still goes, the login is listed
under `Left on this machine` with both ways to end it, and the purge exits
non-zero.

### What it deletes, and what it refuses

It deletes only what that profile's own registry entry names, exactly as it
names it. The config root holds every chat transcript the profile has, so the
local history goes with it. A symlink is refused rather than followed, because
what it points at was never this profile's. A root two profiles claim is
refused, because it holds more than the account you are retiring. A launcher
the registry does not name is refused too: where a launcher would
conventionally be is a guess, and a guess is not something to delete.
Everything it declines is printed with the reason and the command, so nothing
is silently retained.

If the login could not be logged out and lives in a `.credentials.json` file,
the root is emptied rather than deleted: everything around that file goes, and
the file is left exactly where it was, because the tool does not delete a
credential itself.

### Checked afterwards

Every item is then read back off the disk, and the login out of the Keychain,
by name and existence only, the same lookup `doctor` makes. Each line says
`deleted` for what was there and is now gone, `none` for what there never was,
and `STILL HERE` for anything that survived. `Nothing that belonged to brygga
is left on this machine` is printed only when every one of them is gone, and
the purge exits 0 only then.

## What is not on this machine

The transcripts on this machine are deleted with the config root. The
account's own chats are not on this machine: conversations in the desktop
app's chat and on claude.ai are kept in the Anthropic account, and no local
command can delete them. Delete those at claude.ai, signed in as that account,
or ask whoever administers it. The logout ends the login on this machine
only; a login on another device is not touched.

`.agpin` files that name the profile hold only its name, so they are left.
Each one the tool has been asked to trust is listed with the `agpin dir
delete` that removes it.

## remove, without --purge

`remove` on its own deletes the registry entry, nothing else, runs nothing,
and prints every remaining piece with the command that deletes it:

<!-- BEGIN GENERATED: example remove (tools/gen-doc-examples.sh) -->
```sh
agpin remove brygga
```

```
Unregistered brygga

Left on this machine:

  config root  /Users/alex/.claude-brygga
               3 session(s)
               rm -rf '/Users/alex/.claude-brygga'

  app data     /Users/alex/Library/Application Support/Claude-Brygga
               rm -rf '/Users/alex/Library/Application Support/Claude-Brygga'

  launcher     /Users/alex/Applications/Claude-Brygga.app
               rm -rf '/Users/alex/Applications/Claude-Brygga.app'

  credential   Claude Code-credentials-f241ebcd
               This tool never touches credentials itself. Claude Code's own logout
               deletes this one:
               CLAUDE_CONFIG_DIR='/Users/alex/.claude-brygga' claude auth logout
               Or delete the Keychain entry directly:
               security delete-generic-password -s 'Claude Code-credentials-f241ebcd' -a 'alex'
               Until it is gone, doctor --keychain-scan counts it as a D12 orphan.

The registry entry is gone, so this command cannot look those paths up again.
The list above is the whole record of them.

Then run: agpin doctor
A root no profile claims is D06 and a launcher no profile claims is D14, so
both go quiet once those paths are gone.
```
<!-- END GENERATED: example remove -->

The registry entry is gone afterwards, so keep that list: it is the whole
record of where the profile's data was. The credential is listed in whichever
form this machine keeps it, with Claude Code's own logout first and the
direct delete second: a `security delete-generic-password` line on a Mac, an
`rm` of the `.credentials.json` file elsewhere. A machine with neither is told
about neither: naming a Keychain service that cannot exist there would send
you looking for something that was never on your disk.

## Then audit what is left

A root no profile claims is D06 and a launcher no profile claims is D14, so
after `remove` on its own both of those are waiting for you:

<!-- BEGIN GENERATED: example doctor-after-remove (tools/gen-doc-examples.sh) -->
```sh
agpin doctor
```

```
D06  a claude config root exists that no profile claims
     /Users/alex/.claude-brygga
     Register it, or remove it if it is left over.
     Unregistered roots are invisible to every other check here.

D14  a claude desktop launcher exists that no profile claims
     /Users/alex/Applications/Claude-Brygga.app
     It pins /Users/alex/.claude-brygga, which no registered
     profile owns. Register that root first with agpin new,
     then point a profile at this launcher with agpin app --applet.
     Until then nothing here audits what it launches.

Orphaned Keychain entries were not checked (D12). Run "agpin doctor --keychain-scan" to check them.

2 finding(s).
```
<!-- END GENERATED: example doctor-after-remove -->

After a purge both are quiet, and so is D12. D12 is the one you have to ask
for: the Keychain scan is opt-in, so plain `doctor` never enumerates the
Keychain. Run `agpin doctor --keychain-scan` after a purge. It counts Keychain
entries whose suffix matches no root on this machine. After a purge that
logged out there is none for the retired profile; after a plain `remove`, or a
purge whose logout did not happen, its entry is exactly such an orphan until
the printed command is run. The suffix is a one-way hash, so nothing can trace
it back to a path. Today the finding is a count;
[issue #61](https://github.com/mmsge/agent-profile-manager/issues/61) is the
change that dates the entries, so a reader can tell dead ones from live ones.

## Then, if the customer wants it in writing

<!-- BEGIN GENERATED: example doctor-report (tools/gen-doc-examples.sh) -->
```sh
agpin doctor --report ~/audits/brygga-2026-09-08
```

```
Orphaned Keychain entries were not checked (D12). Run "agpin doctor --keychain-scan" to check them.

No isolation problems found across 2 profile(s).
Not every rule ran here: D17 was limited.
Run "agpin doctor --json" for the reason under each.
Created /Users/alex/audits
Wrote /Users/alex/audits/brygga-2026-09-08.json
Wrote /Users/alex/audits/brygga-2026-09-08.md
```
<!-- END GENERATED: example doctor-report -->

That writes a dated audit of the machine twice, `brygga-2026-09-08.json` and
`brygga-2026-09-08.md`, from one run. The Markdown is the one to send: it names
the host, the user, the tool version, the agent version and the time, lists
every profile still on the machine, and gives every rule with a status each,
including the ones that did not run and why. It is the answer to a security
officer asking whether their data was kept apart on a consultant's laptop,
which until now could only be a screenshot of prose. The document's fields
are in [the audit schema](AUDIT-SCHEMA.md).
