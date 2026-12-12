# Recheck Exclusive-Held Units in a Kept-Open Batch

In a batch that `sprint` keeps open, `plan-and-handle` now watches what holds
each unit under `§exclusive-with` and rechecks those units on every wake while
it may launch. Before this, rechecks ran only when a slot freed. A neighbor
frees its slot at handoff, with its PR still open, so its later merge rechecked
nothing. Contract: #596. This closes the finding that
`2026-12-02-0045-plan-and-handle-exclusive-with.md` deferred. It's on the
mandatory-note list, since it changes batch dispatch policy.

## Decisions

- **Chose `plan-and-handle` as the owner of the later start.** It already holds
  the unit's queue position, plan, and launch checks. Rejected: handing the
  unit to `sprint` as a waiting unit. The unit is already queued in the batch,
  and Units Added Mid-Run refuses a queued unit, so two skills would track one
  unit.
- **Split the recheck from the launch.** The recheck only tells `sprint` which
  units pass. They launch in step 7 of its pass, after its stops and its read
  of the default branch, with every launch check run again. Rejected:
  launching from the recheck, which would skip the end time and the red-branch
  stop.
- **Watched the neighbor's PR before its issue.** The hold rests on the open
  PR, and a merge can leave the issue open. The issue is watched only while the
  neighbor has no open PR. `wait-for-handoff.sh` already accepts a PR number,
  so the script didn't change.
- **Rechecked on every wake, not only on a close.** An expired claim or an
  edited Dependencies field clears a hold with nothing closing. The script's
  round limit brings a wake about every 26 minutes, so no timer is needed. The
  cost is one open-issues and one open-PRs read on each such wake.
- **Fell back to the held unit's own issue when nothing else is left to
  watch.** The plan let such a batch wait with no script. The pre-push review
  showed two ordinary paths that then strand the unit: one failed read right
  after the last `CLOSED` line, and a default branch with no answer yet after
  the unit passes. The unit's own issue is open, so the script runs and its
  round limit brings the next recheck. Keeping the last open numbers after a
  failed read isn't enough alone, since the last one may have just closed.
- **Let a failed read in a recheck leave the unit queued.** At launch, a failed
  contract read ends the unit as not dispatched. A recheck on every wake would
  hit that far more often, and one forge error would drop the unit for good.

A batch with no `sprint` still ends with the unit reported as held. A unit that
the review brake holds gets no recheck, as before.

Follow-up: #643. A sprint that stops and restarts doesn't queue an
exclusive-held unit again, so the new watch misses it. Its restart rules
predate this change and are outside #596.

## Revisit When

- The extra reads on each wake become slow or hit API caps.
- `sprint` moves its default-branch read away from launches (#626 edits the
  step after the one changed here).
- `wait-for-handoff.sh` stops accepting a PR number as `--issue`.
