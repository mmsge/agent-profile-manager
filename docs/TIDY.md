# Tidying up after agents

An agent working in parallel makes a worktree and a branch for every task,
and almost never removes either once the pull request merges. A few weeks in,
a folder of customer repositories holds dozens of worktrees nobody is using
and hundreds of branches whose work is already on `main`. `agpin tidy` finds
them, clears out what is finished, and helps you decide about the rest.

It has nothing to do with profiles. It runs `git` and nothing else, and never
reads or writes a config root.

## What it does

Run it from a folder. It looks for git repositories there and below, three
folders deep unless you say otherwise, and for each one sorts every worktree
and every local branch into two piles.

**Finished**, and removed with `--yes`:

- a branch whose work is in the default branch, with no worktree
- a worktree whose branch is in the default branch, with nothing uncommitted
  and nothing untracked in it, together with its branch
- a worktree record whose folder has already been deleted

"In the default branch" covers all three ways a pull request lands: an
ordinary merge, a rebase merge, and a squash merge, which is what most agent
pull requests become. All three are worked out by reading history, never by
writing to it.

**Left alone**, and listed with what to do about each:

- a worktree with uncommitted or untracked changes
- a worktree or branch with commits the default branch does not have
- a locked worktree
- the worktree you are standing in

The default branch is never offered, and neither is a branch checked out in
the main working tree. Remote branches are never touched, so nothing here
changes what anybody else sees.

## Looking first

Plain `agpin tidy` changes nothing. It prints the plan:

<!-- BEGIN GENERATED: example tidy (tools/gen-doc-examples.sh) -->
```sh
cd ~/work
agpin tidy
```

```
~/work/brygga/api  (default branch main)
  prune      1 stale worktree record
  remove     worktree .claude/worktrees/add-export (claude/add-export), squash-merged
  remove     worktree .claude/worktrees/fix-login (claude/fix-login), squash-merged
  delete     branch claude/bump-deps, merged
  delete     branch claude/old-spike, merged
  left alone:
    worktree .claude/worktrees/retry-queue (claude/retry-queue): 1 uncommitted change
      look:    git -C ~/work/brygga/api/.claude/worktrees/retry-queue status
      discard: git -C ~/work/brygga/api worktree remove --force ~/work/brygga/api/.claude/worktrees/retry-queue && git -C ~/work/brygga/api branch -D claude/retry-queue
    branch claude/try-cache: 2 commits not on main, never pushed
      look:    git -C ~/work/brygga/api log --oneline main..claude/try-cache
      discard: git -C ~/work/brygga/api branch -D claude/try-cache

1 other repository had nothing to tidy.
Finished, and safe to remove: 2 worktrees, 2 branches, 1 stale record.
Nothing was changed. Run: agpin tidy --yes
2 items left alone, because deleting them would lose work.
Each has the commands to look and to discard, or run agpin tidy --interactive to go through them.
```
<!-- END GENERATED: example tidy -->

Each item left alone has a `look:` command, which shows what it holds, and a
`discard:` command, which throws it away. Run them yourself, one at a time,
and nothing happens that you did not type.

## Doing it

`--yes` removes the finished pile and lists the rest again:

<!-- BEGIN GENERATED: example tidy-yes (tools/gen-doc-examples.sh) -->
```sh
agpin tidy --yes
```

```
~/work/brygga/api  (default branch main)
  pruned     1 stale worktree record
  removed    worktree .claude/worktrees/add-export
  deleted    branch claude/add-export
  removed    worktree .claude/worktrees/fix-login
  deleted    branch claude/fix-login
  deleted    branch claude/bump-deps
  deleted    branch claude/old-spike
  left alone:
    worktree .claude/worktrees/retry-queue (claude/retry-queue): 1 uncommitted change
      look:    git -C ~/work/brygga/api/.claude/worktrees/retry-queue status
      discard: git -C ~/work/brygga/api worktree remove --force ~/work/brygga/api/.claude/worktrees/retry-queue && git -C ~/work/brygga/api branch -D claude/retry-queue
    branch claude/try-cache: 2 commits not on main, never pushed
      look:    git -C ~/work/brygga/api log --oneline main..claude/try-cache
      discard: git -C ~/work/brygga/api branch -D claude/try-cache

1 other repository had nothing to tidy.
Tidied 2 worktrees, 2 branches, 1 stale record.
2 items left alone, because deleting them would lose work.
Each has the commands to look and to discard, or run agpin tidy --interactive to go through them.
```
<!-- END GENERATED: example tidy-yes -->

Run it again and only the items left alone remain:

<!-- BEGIN GENERATED: example tidy-again (tools/gen-doc-examples.sh) -->
```sh
agpin tidy
```

```
~/work/brygga/api  (default branch main)
  left alone:
    worktree .claude/worktrees/retry-queue (claude/retry-queue): 1 uncommitted change
      look:    git -C ~/work/brygga/api/.claude/worktrees/retry-queue status
      discard: git -C ~/work/brygga/api worktree remove --force ~/work/brygga/api/.claude/worktrees/retry-queue && git -C ~/work/brygga/api branch -D claude/retry-queue
    branch claude/try-cache: 2 commits not on main, never pushed
      look:    git -C ~/work/brygga/api log --oneline main..claude/try-cache
      discard: git -C ~/work/brygga/api branch -D claude/try-cache

1 other repository had nothing to tidy.
2 items left alone, because deleting them would lose work.
Each has the commands to look and to discard, or run agpin tidy --interactive to go through them.
```
<!-- END GENERATED: example tidy-again -->

A worktree removed this way loses its ignored files too, `node_modules` and
build output, but also an ignored `.env`. If an agent's worktree holds
something ignored that you want, copy it out first.

## Going through the rest

`--interactive` asks about the finished pile once, then goes through every
item left alone, one at a time. For each it shows the uncommitted files and
the commits that exist nowhere else, up to ten of each, then asks:

<!-- illustrative: needs a terminal, and commit hashes differ on every run -->
```
~/work/brygga/api: branch claude/try-cache
  2 commits not on main, never pushed
    4f1c2ab cache-2
    9e07d13 cache
  1) Keep it
  2) Delete it, losing 2 commits
  3) Stop going through these

What now? [1-3, Return to cancel]: 2
  Deleted branch claude/try-cache. Undo: git -C ~/work/brygga/api branch claude/try-cache 4f1c2ab
```

Return keeps an item, so a stray keypress never deletes anything. Every
deleted branch prints the command that brings it back, which works for as
long as git keeps unreachable commits, a few weeks by default. Uncommitted
changes in a deleted worktree have no such undo.

`--interactive` needs a terminal. Piped or scripted, it refuses rather than
reading answers from somewhere unexpected.

## Options

| | |
| --- | --- |
| `PATH` | Where to start looking. This folder by default. Run from inside a repository with nothing below it, it tidies that repository. |
| `--depth N` | How many folders below `PATH` a repository may be. 3 by default; 0 means `PATH` itself only. `node_modules` and `~/Library` are never searched. |
| `--fetch` | Run `git fetch --prune origin` in each repository first, so a branch merged on the remote since your last fetch counts as finished. A repository whose fetch fails is skipped rather than judged on a stale view. |
| `--yes`, `-y` | Remove the finished pile. Without it nothing changes. |
| `--interactive`, `-i` | Ask about the finished pile, then about each item left alone. |

## What it cannot tell

**Squash merges after a conflict.** A squash merge is recognised by the whole
branch's change matching one commit on the default branch. If the merge
needed a conflict resolved, or the default branch changed the same lines
first, the two no longer match, and the branch is left alone as unmerged.
That is the safe direction to be wrong in: `--interactive` shows the commits,
and the remote branch being gone, which is said beside it, is usually the
hint that it did merge.

**The default branch.** It is whatever `origin/HEAD` names, or else the first
of `main`, `master`, `hovud` and `trunk` that exists. A repository with
neither is skipped, and says so. `git remote set-head origin --auto` sets
`origin/HEAD` when a clone lacks it.

**Whether an agent is still working.** A worktree with nothing uncommitted
whose branch is merged looks finished whether or not an agent has it open.
Lock a worktree that must not be touched: `git worktree lock PATH`.
