# Cleanup Runs Past the Caller's Own Head Worktree

Chose to let `merge-cleanup.sh` finish every step that doesn't touch the
merged head's worktree when that worktree holds the caller's directory, over
stopping the whole run before mutation. The owner chose this option in chat.
The session that wrote a PR often runs its cleanup from inside the head
worktree, and the early stop left the base unsynced, the remote head
undeleted, stacked children not retargeted, and the prune undone, all for a
worktree the run would never remove anyway.

## Decisions

- **Revised, not overturned: "Removal ends the preflight"
  (`2026-11-18-2346-cleanup-removes-clean-head-worktree.md`).** That note
  stopped a kept worktree before any mutation. The reason holds for a dirty or
  owner-kept worktree, which still stops early. For the caller's own worktree
  the early stop protected nothing: no later step reads or writes that
  worktree, and the local branch it checks out is kept.
- **Rejected handing the removal to a subagent.** The hazard is the session's
  working directory, not who runs `git worktree remove`
  (`2026-07-26-1433-worktree-removal-location.md`). A native subagent shares
  the parent's directory, so it either trips the same `--caller-dir` guard or
  strands the parent. A separate session in another checkout would turn the
  accepted risk "another live session loses its directory" into the normal
  path for the caller. It would also need delegation, which skills must gate.
- **Reused `head-worktree-present` for the final stop, over a new guard.**
  land-approved-prs already records the path and leaves the local branch on
  that stop; its handling stays correct, and redoing the base fast-forward it
  prescribes is harmless. The new `worktree` value `kept_caller` and
  `local_branch` value `kept_caller_worktree` tell the cases apart.
- **The sweep's verdict decides, not a second test.** The script continues
  only when `worktree-sweep.sh` reports the head worktree as `self` and the
  worktree it found is the one it judged. Every other kept reason stops as
  before.
- **Accepted that a dirty or locked caller worktree also continues.** The
  sweep classifies `self` before it checks locks or cleanliness. Nothing in
  the run touches that worktree's files, and the kept local branch was
  already verified at the merged head, so the remote delete loses nothing a
  push can't restore. The test pins this with an untracked file that must
  survive.
- **The skill tells the agent not to `cd` out and rerun.** A platform may put
  the session back in its starting directory, which a rerun would delete. A
  later run from another directory, or the owner's sweep and a rerun,
  finishes the job.

## Refute-First Pass

One fresh-context reviewer tried to break the change by reading and running
it.

- **Confirmed and accepted:** a dirty or locked caller worktree continues
  past the point where the brief said it stops. It's now a decision above,
  documented in `SKILL.md`, and covered by the test.
- **Confirmed and fixed:** land-approved-prs said a kept parent worktree
  means nothing has retargeted yet; with `kept_caller` the run already
  retargeted the children.
- **Confirmed and fixed:** "a worktree sweep followed by a rerun" could lead
  the same session to sweep its own directory away. It now names the owner's
  sweep from another directory.
- **Disproved:** the sweep's own-directory `self` verdict can't reach this
  path, since the script calls the sweep only for a head worktree that isn't
  `--checkout`. No other `WORKTREE` line can feed the parse, since
  `--remove-head` prints only the head branch's worktree and duplicates stop
  earlier. Later steps run in `--checkout` and skip the local branch. Reruns
  from inside repeat `kept_caller` harmlessly, and reruns from outside
  remove the worktree. No machine consumer parses the new values.

Revisit when a later step of the run must touch the head worktree or its
branch, or when the sweep classifies `self` after a check that can fail.
