# A Skill to Fix Handed-Back PRs

`fix-handed-back-prs` takes the PRs a landing batch handed back, rechecks each
against the current default branch, reworks them, and re-adds the approval
label only on the owner's word in that session. Contract: #552. It builds on
the rule in `2026-11-30-1517-delegated-re-approval.md`.

## Owner Decisions (2026-11-30)

- **The name is `fix-handed-back-prs`.**
- **A new skill over a mode of `land-approved-prs`.** A landing batch never
  re-approves, so the two can't share a session's rules.
- **Wait for green before the label swap.** Approval binds to the head at the
  label event, so a red head would come straight back.
- **A blanket "re-approve what you fix" covers a decision-class PR** only when
  the owner answered that PR's question in the same session.
- **The exception is recorded in the existing rules,** as #553 did.

## Decisions

- **Chose the paired swap as the evidence of a hand-back,** because the lander
  leaves no marker. One account adds the hand-back label and removes the
  approval label within 60 seconds, in either order, and the approval had been
  added by an account at the record's permission. The two real hand-backs
  (freeside-ai/freeside#3906 and #3908) carry both events in one second. An
  owner who swaps by hand within a minute looks like a lander. Rejected: a
  marker on the lander's comment, which is a change to another skill.
- **Chose the first removal in the window, with no approval event after it.** The contract's
  definition didn't say so. The refute-first review showed that an approval
  added again and then withdrawn still matched the older pair, and
  `reapprove.sh` granted it. The pre-push review then found the same inside the
  60-second window. The latest word on approval now decides.
- **Chose the engine's green rule** over branch protection's required checks:
  every check run and status success, neutral, or skipped, at least one, and
  two agreeing reads. Otherwise a PR this skill re-approves could come back as
  `checks-failed`.
- **Chose a reread after the edit, and a reversal,** over trusting the edit. `gh`
  may apply the two labels as two requests, and the head can move in between.
  A half-done swap writes nothing more, because the lander's filter 3 refuses
  both leftovers. A moved head is undone in one edit.
- **Chose to flag an undone swap over trusting its pair.** A reversal is a
  paired swap too, and it dates from after the push that caused it, so a later
  session would see the foreign head as the hand-back's own. The list reports
  `swap_undone` when the removed approval came with a removal of the hand-back
  label and lasted ten minutes or less. Both heads are then unknown, and the
  owner says whose head it is. A first approval handed back quickly doesn't
  match, because no hand-back label came off first.
- **Chose Not here for `original-base-unknown`,** where the plan read the log
  from the merge base. The log misses what landed before that base, and the
  next batch stops at the same guard, so the PR would come straight back.
- **Counted a push between the approval and the hand-back as foreign,** unless
  the batch made it. The contract's definition starts at the hand-back. A
  foreign push before a `lease-failed` hand-back would then be the head that a
  blanket word re-approves, although nobody approved it. The script reports both
  heads, and the prompt asks whose push it was, since a batch pushes too.
- **Let triage rerun failed jobs once,** as the plan did, though the contract
  calls triage read-only. A request only to diagnose reruns nothing.
- **Copied the read helpers** from `list-ready.sh` and `ci_read` from `land.sh`.
  Sharing them is a non-goal of #552. The two copies already exist side by side.
- **Chose `git checkout --no-overwrite-ignore -B` over `git reset --keep`** to
  move a clean branch. The plan named the reset. The prompt audit reproduced
  both it and `git rebase` replacing an ignored local file. Before the
  rebase, the prompt checks out each commit that the rebase builds on, with that
  flag, so Git does the refusing. A hand-written path matcher came first. Four
  reviews in a row each found a path it missed (a middle commit, a file against
  a directory, quoted names, invalid UTF-8), so it was replaced, not patched.
- **Chose a missing `.git` to mean a missing worktree.** `git -C` on such a
  directory answers for the repository around it. In a nested worktree that is
  the primary checkout, so the script reported the primary as clean, and the
  prompt's move would have reset its branch.
- **Rejected one delegate per PR,** and any use of `plan-and-handle`. Triage
  reads every PR against one tip and owns the question round, so it stays in
  one session.

## Refute-First Outcomes

Fixed in this unit, with a case in the matrices unless it says otherwise:

- **A missing `.git`,** and the withdrawn approval, both above.
- **A malformed reread** that was reported as though nothing had been written.
- **The undone swap** that hid a foreign push.
- **Labels swapped away and back** during the check wait.
- **A foreign push** between the approval and the hand-back.
- **An unfinished cherry-pick series,** and an unresolved review thread, which
  the lander's filter excludes after this skill's list stops showing the PR.
- **A plain push before the hand-back on a PR that conflicts.** It leaves no run
  and no event, so both recorded heads agreed and only `head_oid` differed.
- **An ignored file** that a commit in the middle of the rebase would replace.
  The check is in the prompt, so no matrix covers it.

The wording of `swap-failed` now says what the reread showed, and a reversal
that only half worked says so too.

After five pre-push rounds that each found a blocker, the choice was to continue.
Each blocker was reachable and material, and the fifth round's main fix removed
code.

Declined:

- **A PR that closes during the edit still prints `OK`.** Only open PRs land,
  and the approval is for the head the owner authorized.
- **A reversal can undo an owner's own swap** when this script's edit failed
  outright and the owner swapped by hand on a moved head in that moment. It
  errs toward no approval.
- **An empty check-runs page beside one green status passes.** It takes a
  forge answer gh doesn't give, and `land.sh`'s `ci_read` is the same.
- **A remote on another host with the same owner and name** would lend its
  record. The pair and the role are still read from the host that is written.
- **A worktree whose `.git` file points nowhere** stops the whole list. It fails
  closed and names the directory.
- **A lagging reread on GitHub** could miss a push between the script's last head
  read and the label event. The lander's filter 4 would take that push as the
  approved head, so the reread after the edit is the only guard. It fails only
  when the forge serves a stale head at that moment, and no read can rule it out.
- **A worktree on a local branch of another name** that tracks the PR's branch
  isn't found. The lease protects the push, and the rework touches no file in
  that worktree.
- **Directory-rename detection can write a path no commit holds.** An ignored
  file at exactly that path would be replaced. Turning detection off would
  change the rebase for every PR.

Revisit when `gh pr edit` with both flags stops making two label events close
together, or when the lander's comment gains a marker.
