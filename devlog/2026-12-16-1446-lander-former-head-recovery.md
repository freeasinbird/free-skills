# The Lander Moves a Branch Left at a Former PR Head

A landing checkout held the exact tip a PR had published before. The approved
revision had since folded review fixes into its commits on another machine, so
merging the old tip into the new one changed the tree and `check --head`
stopped at `oid-mismatch`. The operator then had to confirm the old tip, keep
it under a backup ref, and move the checkout by hand. Issue #657 asked the
engine to do that, and only that, when the evidence is complete.

This extends the content proof chosen in
[2026-12-10-1227-land-needless-hand-backs](2026-12-10-1227-land-needless-hand-backs.md).
That proof still runs first and still decides every case it accepts.

## Decisions

- **Chose an exact forge-listed former head over ancestry or prior
  publication.** The move needs the forge to list the local tip as the
  `beforeCommit` or `afterCommit` of a `HeadRefForcePushedEvent` on the same
  PR, read across every timeline page. A tip that only descends from a former
  head holds local commits the forge never saw. A commit published on some
  other branch or PR says nothing about this one. Both still stop
  `oid-mismatch`.
- **Kept `afterCommit` matches.** A commit the PR force-pushed to was its head
  just as much as one it force-pushed from. The evidence needed only
  `beforeCommit`; the backup ref makes the wider match recoverable.
- **Chose to validate the whole timeline before deciding.** One malformed oid
  anywhere returns `LOOKUP_FAILED force-pushes`, even when an earlier entry
  matched. A response that is wrong in part isn't trusted in part.
- **Chose a create-only backup ref, read back, before any move.** The engine
  writes `refs/land/superseded/<pr>/<old tip>` and accepts an existing ref
  only when it already holds the old tip. Any failure stops `backup-failed`
  with nothing moved. Every result after the backup carries `backup_ref`.
  Nothing deletes these refs; a person does.
- **Chose git-visible inactivity as the evidence.** The engine checks it
  before the backup and again right before the move. The branch must still be
  at the old tip, and no worktree may be rebasing it. The head worktree must be
  clean under `git status -uall --porcelain`, with no paused operation, no
  lock, and no `index.lock`. A lock or `index.lock` stops `worktree-busy`. The two
  new guards apply only to this move; the content-proof move and
  `land_rebase` keep their checks.
- **Accepted that git can't see an idle editor or agent session.** Such a
  session has no uncommitted changes, or the clean check would stop. The
  backup ref keeps the old tip, and `checkout --no-overwrite-ignore` refuses
  to overwrite local changes or ignored files, so the session loses nothing.

## Refute-First Findings

One fresh-context reviewer (Claude Opus, the author's provider, since no
project instruction allows sending the change to another provider) tried to
prove the move unsafe. The offline matrix in `scripts/test-land.sh` served as
the second check. Each finding is listed with its outcome.

- **A failed timeline read now changes the old refusal.** Confirmed by trace.
  A tip that fails the content proof once stopped `oid-mismatch` with no forge
  read. Now a failed read returns `LOOKUP_FAILED force-pushes`, which the skill
  treats as a read failure rather than a hand-back. Allowed by explicit
  decision: the contract requires this result, and nothing moves.
- **A commit in the head worktree can still race the checkout.** Confirmed by
  trace. `land_move_branch` checks the tip, then runs `checkout -B`, so a
  commit made between the two is reset away and survives only in the reflog.
  Allowed by explicit decision: the content-proof move and `land_rebase` share
  the same window. The recheck right before the move and the `index.lock`
  guard narrow it to milliseconds. Closing it would mean changing the move
  `land_rebase` also uses, which #657 leaves out of scope.
- **Forge data can't choose the destination.** Disproved by trace. A listed
  oid only releases the current local tip, compared as 40 lowercase hex. The
  destination is always the pinned head, already matched against the fetched
  branch.
- **Hidden local edits could be lost.** Disproved by a check. Files marked
  `assume-unchanged` or `skip-worktree` look clean to `git status`, but the
  checkout refuses to overwrite them and the run stops with both kept.
- **The content-proof move could have changed.** Disproved by trace and
  tests. It runs the same steps in the same order, makes no timeline read,
  and reports no `backup_ref`.
- **A backup ref could collide with other ref scans.** Disproved by trace.
  merge-cleanup's ref scans compare base names or only become more
  conservative with an extra ref.

## Revisit When

- GitHub stops reporting `beforeCommit` or `afterCommit` for force pushes, or
  another forge needs this move. A missing event only causes refusals.
- Git gains a portable signal for a session holding a worktree open.
