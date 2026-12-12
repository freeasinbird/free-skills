# A Paused Rebase of the Head Hands Back One PR

`land.sh` moved a PR's local head branch while another worktree was paused
partway through rebasing it. Git lists that worktree as detached, so the scan
for the head's worktree missed it, and the owner's next
`git rebase --continue` failed on the ref lock. No commit was lost, but the
owner had to recover by hand. The 2026-12-10 note recorded this gap and left
it to #638.

`check --head` and a rebasing `land` now read every worktree's
`rebase-merge/head-name` and `rebase-apply/head-name` before the branch moves.
They stop `op-in-progress` when one names it.

## Decisions

- **Chose handing back the one PR over ending the batch.** The paused rebase
  belongs to that PR's owner and blocks no other PR. A paused operation in the
  primary checkout still ends the batch, because it stops every PR. This is
  the same split `dirty-tree` already uses.
- **Chose never to continue or abort the rebase.** Its resolutions are the
  owner's work, and an abort would discard them.
- **Chose skipping a worktree that is missing from disk over stopping.** The
  guard visits every registered worktree, so one stale registration could
  otherwise stop every PR.
- **Left out `rebase-merge/update-refs`.** A paused
  `git rebase --update-refs` lists other branches it will move, and its
  `--continue` can fail the same way. The issue covers only the branch being
  rebased.

## Refute-First Findings

A same-provider reviewer in a fresh context tried to refute the first draft.
No instruction allows sending the change to another provider.

- **Confirmed and fixed: a bare main repository stopped valid PRs.** With
  `safe.bareRepository=explicit`, resolving the git directory of a bare main
  repository fails, so the guard stopped `LOOKUP_FAILED`. It now reads a
  listed path that has no `.git` as the git directory itself. That also keeps
  it finding a rebase in a `--separate-git-dir` main checkout, which git lists
  by its git directory.
- **Confirmed, allowed by decision: a worktree moved with plain `mv` is
  missed.** Git still lists the old path, so the guard can't tell it from a
  deleted worktree, which the contract skips. `git worktree move` or
  `git worktree repair` keeps the listing right.
- **Confirmed, allowed by decision: a branch checked out under another case
  is missed.** On a case-insensitive filesystem, `git checkout Feat` records
  `refs/heads/Feat`. The existing scan for the head's worktree compares names
  exactly too, so a fix belongs to both and is a follow-up.
- **Confirmed, declined: a `rebase-merge` directory with its permissions
  removed is skipped.** Git creates that directory readable by its owner, so
  this needs a manual `chmod`. An unreadable `head-name` still stops.
- **Confirmed, declined: a separate clone at a deleted worktree's path can
  stop the PR.** It must be rebasing its own branch of the same name, and the
  stop moves nothing.
- **Confirmed, allowed by decision: one broken worktree can end a batch.** A
  linked worktree whose `.git` file points at a repository that has moved stops
  `LOOKUP_FAILED`, which ends the batch when a rerun fails too. Its rebase
  state can't be read through it, so the guard can't show the move is safe.
  `git worktree repair` clears it.
- **Confirmed, allowed by decision: a worktree that lost its `.git` file is
  missed.** It counts as missing from disk, as the plan says.

The last two came from the pre-push review of the commit, which found no
blocker. Both reviewers suggested reading the state from the repository's
`worktrees/` directory instead. That would see moved, broken, and deleted
worktrees alike, so it would need its own rule for skipping the deleted ones.

## Revisit When

Revisit when a landing moves a branch under a rebase again, or when git stores
a rebase's branch name somewhere else.
