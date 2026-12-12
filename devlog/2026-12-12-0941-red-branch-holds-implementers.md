# Hold Only Implementers While the Default Branch Is Red

A sprint on 2026-12-04 launched nothing for 29 minutes after the owner's go,
though nothing was wrong with the default branch (#626). The owner's verdict
was that a sprint that behaves this way is broken. This note revises two
decisions in the [sprint skill note](2026-11-30-1422-sprint-skill.md).

## Evidence

- **A cancellation read as a failure.** The tip's checks were still running,
  so sprint read its first parent. There, a gate job had concluded `failure`
  only because a job it needs was cancelled by the next push. The workflow
  run and its check suite both concluded `cancelled`.
- **The hold reached planners.** The batch's first step was two planners.
  They read the repository and write only issue text, so a red branch can't
  harm their work.

## Decisions

- **Chose to read a failure inside a cancelled check suite as cancelled,**
  revising "any failed check on the default branch's tip as red". That
  decision assumed that a cancelled run shows only cancelled checks. A gate
  job that needs a cancelled job breaks the assumption. A failure in a suite
  that ran to completion is still red.
- **Accepted that a real failure can hide in a cancelled suite.** A test can
  fail before a newer push cancels its run. The newer tip's own run shows the
  failure if it's still there, but an implementer may start before that run
  ends.
- **Kept a partly cancelled commit as a pass,** as #626 asks: it gives the
  same answer as a commit with no failure. The pre-push review showed two
  costs. The read stops at such a parent, so a red commit behind it stays
  unseen. And a tip whose own run was cancelled by hand clears the hold,
  though no newer run retests it. Reading on past any cancelled commit would
  close both, but #626 rules out changing the parent fallback.
- **Chose to read the runs before the suites.** A suite that finishes
  cancelling between the two reads then still counts as cancelled.
- **Chose a hold on implementers over a stop,** revising the red default
  branch's place among the stops. A stop's reason is that it makes every
  later start worse. A red branch does that only to work cut from it, and it
  clears without the owner. A stop also needed their word to restart.
- **Chose to watch each held unit's own issue,** over a timer or a faster
  retry. The wait script runs only while it has a branch or an issue to
  watch, so a hold with nothing else running would strand the unit. The cost
  is that a held sprint looks again about every 26 minutes.

## Revisit When

- A real failure hidden by a cancelled suite lets an implementer start from a
  broken tip.
- Holds often outlast the branch's recovery by most of a wait round.
