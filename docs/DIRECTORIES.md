# A profile per folder

When every customer has its own folder, the folder can say which account the
work belongs to. A small file named `.agpin` in `~/work/brygga` says "use the
brygga profile here", and from then on anything you start under that folder
is pinned to brygga without you naming it.

This guide covers the file, how the right one is found, the commands that
create and change it, why a file has to be trusted before it counts, and
what does and does not read it. Every output shown is generated from a real
run of the tool.

- [In two minutes](#in-two-minutes)
- [The file](#the-file)
- [How the right file is found](#how-the-right-file-is-found)
- [Creating and changing a file](#creating-and-changing-a-file)
- [Trust](#trust)
- [What reads the file](#what-reads-the-file)
- [When the shell and the folder disagree](#when-the-shell-and-the-folder-disagree)
- [Recipes](#recipes)
- [Command reference](#command-reference)

## In two minutes

You need the guard in your rc file, which [the setup guide](SETUP.md) already
has you add. Then, in the folder that belongs to a customer:

<!-- BEGIN GENERATED: example dir-create (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga
agpin dir create brygga
```

```
Wrote /Users/alex/work/brygga/.agpin: brygga for this folder and all its subfolders.
Trusted on this machine. Change it with agpin dir set or agpin dir edit.
Next: claude, with the guard installed, or agpin run, pins to brygga here.
```
<!-- END GENERATED: example dir-create -->

That is all. Anywhere under `~/work/brygga`, `claude` now pins to `brygga`,
and so does `agpin run` with no profile named. `agpin dir` says what applies
wherever you are standing:

<!-- BEGIN GENERATED: example dir-show (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga/api/src
agpin dir
```

```
This directory uses brygga.
  file     /Users/alex/work/brygga/.agpin
  covers   its folder and all its subfolders
  trusted  yes
This shell is not pinned. claude, with the guard installed, and agpin run pin to brygga here.
```
<!-- END GENERATED: example dir-show -->

If you would like the shell itself to pin and unpin as you `cd`, add the
optional hook described under [Pinning as you move](#pinning-as-you-move).

## The file

A `.agpin` is plain text, one `key: value` per line, so anyone opening it can
tell what it says without knowing the tool. This is the file `dir create`
wrote above:

<!-- BEGIN GENERATED: example dir-file (tools/gen-doc-examples.sh) -->
```sh
cat ~/work/brygga/.agpin
```

```
# Which agpin profile to use here. Written by agpin dir create, and trusted
# on this machine only. Change it with agpin dir set or agpin dir edit.
profile: brygga
include-subfolders: yes
```
<!-- END GENERATED: example dir-file -->

Four keys exist. Only `profile` is required.

| Key | Value | Meaning |
| --- | --- | --- |
| `profile` | a profile name | The profile to use. Required, exactly once. It must be a profile on this machine, as `agpin list` shows them. |
| `include-subfolders` | `yes` or `no` | `yes`, the default, covers the folder holding the file and every folder below it. `no` covers that one folder alone. |
| `only-in` | a subfolder, relative to the file | Covers only the subfolders named, and below them unless `include-subfolders: no`. Repeat the line for more than one. The file's own folder is then not covered, because it is not one of the folders named. |
| `only-valid-at` | an absolute path | The file counts only while it sits in exactly this folder. Copied, moved or cloned anywhere else, it is ignored. |

A file using all four:

<!-- illustrative: the contents of a file, not the output of a command -->
```
# The brygga account, for its two services only
profile: brygga
include-subfolders: yes
only-in: api
only-in: web
only-valid-at: /Users/alex/work/brygga
```

The rules are few and strict:

- **Comments** start with `#` at the start of a line, or after a space at the
  end of one. A `#` with no space before it is part of the value, so a path
  such as `/work/c#1` stays whole.
- **Blank lines** and spaces around the `:` are ignored.
- **Anything else is an error.** A line without a colon, an unknown or
  misspelt key, a key given twice where it may only appear once, a value that
  is not allowed, or no `profile` at all makes the whole file unusable. It is
  not quietly skipped: a misspelt `include-subfolders` that fell back to the
  default would widen the file's reach without anyone noticing. The message
  names the line.
- **`only-in` cannot climb out.** It takes a path inside the file's own
  folder, never `..` and never an absolute path, because a file may only speak
  for what is below it.

## How the right file is found

From the current directory the tool looks for a `.agpin`, then in the parent,
then in its parent, up to `/`. It never looks down into subfolders. The
nearest file that covers the current directory wins.

A file that exists but does not cover where you are standing is skipped, and
the walk goes on upwards. `agpin dir` lists what it skipped and why. Here a
`.agpin` in `docs` names havnelab with `include-subfolders: no`, so it covers
`docs` alone, and `docs/drafts` falls through to the brygga file above:

<!-- BEGIN GENERATED: example dir-show-skipped (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga/docs/drafts
agpin dir
```

```
This directory uses brygga.
  file     /Users/alex/work/brygga/.agpin
  covers   its folder and all its subfolders
  trusted  yes
This shell is not pinned. claude, with the guard installed, and agpin run pin to brygga here.

Passed over on the way up, because they do not cover this directory:
  /Users/alex/work/brygga/docs/.agpin: it does not include subfolders, and this is one
```
<!-- END GENERATED: example dir-show-skipped -->

Two more details:

- **An untrusted file stops the walk.** If the nearest file that covers you
  is not trusted, it is not used, and the file above it is not used instead.
  The nearer file named somebody else, so falling through would pin to an
  account nobody chose for this folder.
- **Symlinks.** The walk follows the path as your shell shows it, so every
  path in a message is one you recognise. Covering, `only-valid-at` and the
  trust list compare paths with symlinks resolved, so a symlinked checkout and
  its target behave the same.

## Creating and changing a file

There are two ways to change a file, and you can mix them freely: one key at
a time from the command line, or the whole file in your editor. Both refuse
to leave a file unusable, and both act on the nearest `.agpin` walking up, so
you can run them from any subfolder.

### Create

`agpin dir create <profile>` writes `./.agpin` and trusts it. Its flags match
the keys:

| Flag | Writes |
| --- | --- |
| *(none)* | `profile: <profile>` and `include-subfolders: yes` |
| `--no-subfolders` | `include-subfolders: no` |
| `--only-in <subfolder>` | `only-in: <subfolder>`; repeat for more |
| `--only-valid-here` | `only-valid-at:` with the current folder |
| `--force` | replace a `.agpin` that is already there |

### One key at a time

`dir set`, `dir unset`, `dir add` and `dir remove` change a single key and
keep every other line, comments included.

<!-- BEGIN GENERATED: example dir-set (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga/api
agpin dir set include-subfolders no
```

```
Changed /Users/alex/work/brygga/.agpin: include-subfolders: no.
It now says: brygga for its folder only, not its subfolders.
Still trusted, since this was the only change.
```
<!-- END GENERATED: example dir-set -->

`only-in` can repeat, so it is added and removed one subfolder at a time
rather than set:

<!-- BEGIN GENERATED: example dir-add (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga
agpin dir add only-in api
agpin dir add only-in web
```

```
Changed /Users/alex/work/brygga/.agpin: only-in: api added.
It now says: brygga for api only, including its subfolders.
Still trusted, since this was the only change.
Changed /Users/alex/work/brygga/.agpin: only-in: web added.
It now says: brygga for api and web only, including their subfolders.
Still trusted, since this was the only change.
```
<!-- END GENERATED: example dir-add -->

| Command | Does |
| --- | --- |
| `agpin dir set profile <name>` | switch the file to another profile |
| `agpin dir set include-subfolders yes\|no` | cover subfolders or not |
| `agpin dir set only-valid-at here` | pin the file to the folder it is in; an absolute path works too |
| `agpin dir unset include-subfolders` | back to the default, `yes` |
| `agpin dir unset only-valid-at` | valid wherever the file is |
| `agpin dir unset only-in` | drop every `only-in`, so the whole folder is covered again |
| `agpin dir add only-in <subfolder>` | cover one more subfolder |
| `agpin dir remove only-in <subfolder>` | stop covering one |

A trusted file stays trusted after one of these, since you made the change
and it is the only thing that changed. A file that was not trusted stays
untrusted: changing one line of a file that arrived in a cloned repository is
not a review of the rest of it. `profile` cannot be unset, because a file
without one means nothing.

### In your editor

`agpin dir edit` opens the nearest `.agpin` in `$VISUAL`, or `$EDITOR`, or
`vi`. With no `.agpin` above you, it opens a template for a new one in the
current folder, listing the keys and the profiles on this machine. In these
examples the editor is a stand-in that prints what it opened, then makes the
one change a reader would and saves:

<!-- BEGIN GENERATED: example dir-edit-template (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/havnelab
agpin dir edit
```

```
Editing /Users/alex/work/havnelab/.agpin with vi
# Which agpin profile to use here. One "key: value" per line; # starts a comment.
# Only profile is required. The others narrow where the file applies:
#
#   include-subfolders: yes|no     yes, the default, covers every folder below too
#   only-in: <subfolder>           only these subfolders, relative to this file; may repeat
#   only-valid-at: <absolute path> ignored anywhere but that folder
#
# Profiles on this machine: brygga havnelab
profile: 
include-subfolders: yes
--- (edited and saved) ---
Created /Users/alex/work/havnelab/.agpin and trusted it: havnelab for its folder and all its subfolders.
```
<!-- END GENERATED: example dir-edit-template -->

You edit a copy. When you save and close, the copy is checked, and it replaces
the file only if it is usable and names a profile that exists. A broken file
is never saved:

<!-- BEGIN GENERATED: example dir-edit-broken (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga
agpin dir edit
```

```
Editing /Users/alex/work/brygga/.agpin with vi
# Which agpin profile to use here. Written by agpin dir create, and trusted
# on this machine only. Change it with agpin dir set or agpin dir edit.
profile: brygga
include-subfolders: yes
--- (edited and saved) ---
That is not a usable .agpin: line 4: unknown key 'include-subfolder' (known: profile, include-subfolders, only-in, only-valid-at)
agpin: nothing was changed
```
<!-- END GENERATED: example dir-edit-broken -->

In a terminal it asks `Edit again? [Y/n]` first and reopens the copy with your
change still in it. Saving trusts the file, because you have just had all of
it in front of you. An editor that takes arguments works too, for example
`EDITOR="code --wait"`.

### Delete

`agpin dir delete` deletes the `.agpin` in the current folder and removes it
from the trust list. It only ever deletes the one in the folder you are in.

## Trust

A `.agpin` is used only once this machine trusts it. A cloned repository can
ship one. It can only name a profile that already exists here, but that is
enough to send one customer's work to another customer's account, so a file
that turned up on its own does nothing until you have looked at it.

What is trusted is the file's path and the sha256 of its exact bytes, kept in
`~/.config/agent-profiles/trusted-agpin`, beside the registry and outside
every config root. So:

| You | The file is |
| --- | --- |
| `agpin dir create` | trusted |
| `agpin dir edit`, then save | trusted |
| `agpin dir set`, `unset`, `add`, `remove` | as trusted as it was before |
| edit it by hand, even one character | not trusted |
| clone, copy or download one | not trusted |
| `agpin dir trust` | trusted, after it is shown to you |
| `agpin dir untrust` | not trusted |

An untrusted file says so wherever it would have been used:

<!-- BEGIN GENERATED: example dir-changed (tools/gen-doc-examples.sh) -->
```sh
cd ~/work/brygga
agpin dir
```

```
No .agpin covers this directory.

Passed over on the way up, because they do not cover this directory:
  /Users/alex/work/brygga/.agpin: it is only for api, and this is none of them
```
<!-- END GENERATED: example dir-changed -->

`agpin dir trust` prints the whole file before it records it, so the review
is in front of you:

<!-- BEGIN GENERATED: example dir-trust (tools/gen-doc-examples.sh) -->
```sh
agpin dir trust ~/work/brygga
```

```
/Users/alex/work/brygga/.agpin:
  | # Which agpin profile to use here. Written by agpin dir create, and trusted
  | # on this machine only. Change it with agpin dir set or agpin dir edit.
  | profile: brygga
  | include-subfolders: yes
  | only-in: api

Trusted: brygga for api only, including its subfolders.
An edit by hand, even one character, needs agpin dir trust again.
```
<!-- END GENERATED: example dir-trust -->

With no path, `dir trust` and `dir untrust` pick the nearest `.agpin` walking
up, whether or not it covers the current folder. Give a folder or the file
itself to pick another.

## What reads the file

A `.agpin` is read by this tool, so it acts only through this tool:

| | With a trusted `.agpin` covering the folder |
| --- | --- |
| `claude`, with the guard | pins to the file's profile instead of refusing. `claude <profile>` still wins. |
| `agpin run`, `shell`, `env` | with no profile named, use the file's. `agpin run -p "..."`, with a flag first, does too. A profile named always wins. |
| `agpin which` | says the folder's profile and file even when the shell is not pinned |
| `agpin which --label` | prints the folder's profile, so the prompt shows the account a run started here would use |
| `agpin autopin` hook | pins the shell as you `cd` in, unpins as you `cd` out |

And what never reads it: `claude` without the guard, `command claude`, the
desktop app, and an IDE started any way other than `agpin code` or
`agpin idea` with a profile named. Nothing is ever written inside a config
root for it either. The file names a profile, never a root, so it cannot
become something two roots share.

### Pinning as you move

One optional line in your rc file:

```sh
eval "$(agpin autopin)"              # bash and zsh
agpin autopin --shell fish | source  # fish
```

`agpin shellrc` prints it, commented out, beside the other lines. With it,
`cd` into a folder a trusted file covers and the shell is pinned to that
profile, with the profile's options such as agent teams. `cd` out and the pin
is taken away again. It only ever removes a pin it made itself. A shell you
pinned by hand, with `eval "$(agpin env ...)"` or `agpin shell`, is left
exactly as it is.

## When the shell and the folder disagree

If the shell is pinned to one profile and a trusted `.agpin` covering the
folder names another, one of the two is wrong, and the tool cannot know which.
So it refuses, rather than write to whichever it happens to be:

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

`agpin run`, `shell` and `env` with no profile named refuse in the same place,
`agpin which` names the file that disagrees, and the autopin hook warns as you
`cd` in. To go ahead, name the profile you mean (`agpin run havnelab`), re-pin
the shell, or use `command claude` to keep the pin you have. If the file is
the wrong one, `agpin dir set profile <name>` fixes it.

## Recipes

**One folder per customer.** The common case: `agpin dir create <profile>`
once in each customer's folder, and nothing else.

```sh
cd ~/work/brygga   && agpin dir create brygga
cd ~/work/havnelab && agpin dir create havnelab
```

**One customer inside another's tree.** A file nearer the current folder
wins, so a `.agpin` in `~/work/brygga/vendor/havnelab` naming havnelab takes
that subtree over from the brygga file above it.

**A shared folder whose subfolders belong to different customers.** Put one
file at the top with `only-in` for each customer's subfolders, or one file
per subfolder. One file per subfolder is easier to read.

**This folder only.** `agpin dir create brygga --no-subfolders`, for a folder
whose subfolders are somebody else's or nobody's.

**A repository you share with colleagues.** If the `.agpin` is committed, add
`only-valid-at` only if every colleague keeps the repository at the same
path; otherwise leave it out. Each colleague trusts the file once on their
own machine, after reading it, and the profile name in it has to exist on
their machine too. A file you would rather keep to yourself belongs in
`.git/info/exclude`.

**A file that should not follow a copy.** `--only-valid-here` when you create
it, or `agpin dir set only-valid-at here` later. A copy of the folder, a
backup restored elsewhere or a clone then carries a file that does nothing.

## Command reference

| Command | Does |
| --- | --- |
| `agpin dir` | which `.agpin` covers this folder, and why; `--explain` adds how the lookup works |
| `agpin dir create <profile> [--no-subfolders] [--only-in SUBFOLDER]... [--only-valid-here] [--force]` | write `./.agpin` and trust it |
| `agpin dir set <key> <value>` | change `profile`, `include-subfolders` or `only-valid-at` in the nearest file |
| `agpin dir unset <key>` | drop `include-subfolders`, `only-valid-at` or every `only-in` |
| `agpin dir add only-in <subfolder>` | cover one more subfolder |
| `agpin dir remove only-in <subfolder>` | stop covering one |
| `agpin dir edit` | open the nearest file, or a template, in your editor; checked and trusted on save |
| `agpin dir trust [path]` | show a file and trust it as it is |
| `agpin dir untrust [path]` | stop trusting a file |
| `agpin dir delete` | delete `./.agpin` and its trust |
| `agpin dir name` | print the profile alone, for scripts; exits 1 when none applies |
| `agpin autopin [--shell bash\|zsh\|fish]` | print the hook that pins the shell as you `cd` |

Every message the commands can print, with its cause and fix, is in
[Troubleshooting](TROUBLESHOOTING.md).
