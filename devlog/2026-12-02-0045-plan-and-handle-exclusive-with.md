# Enforce `exclusive-with` at Implementer Launch

`plan-and-handle` now checks `exclusive-with` in Dependencies right before each
implementer launch, via a new `§exclusive-with` section in
`skills/plan-and-handle/references/request-sources.md`. Previously, only
callers such as `standup` and `fixit` checked it before starting a batch, which
missed relations written by planners mid-batch and direct or tracker requests.
Contract: #560. This is on the mandatory-note list, since it governs forge
trust boundaries and batch dispatch policy.

## Decisions

- **Chose live reads at launch, failing closed.** Before each launch (after the
  review brake and `§contract-standing`, before Place Each Launch),
  `plan-and-handle` saves fresh open-issues and open-PRs reads, rereading past
  1000 items when full. It reads missing launched batch units directly, checks
  comments only for paired neighbors, and checks host-listed sessions where
  available. Issue and PR numbers passed to commands must be all digits and
  come from the saved reads or the batch's own list. Failed,
  truncated, or missing reads, and unparseable entries on the unit or any
  occupied issue, hold the unit as `exclusive-with unreadable: <reason>`.
  Rejected: opening-time reads, which miss mid-batch writes.
- **Bound the relation both ways and serialized launches.** Matching `standup`
  and `fixit`, `exclusive-with` binds both units whichever states it and whoever
  wrote it. Prose covers every unit it could mean, and an unparseable entry
  covers every unit, so any occupied issue carrying one is a neighbor of every
  unit. `§holder-standing` applies without ever clearing a hold. Implementers
  launch one at a time, recording each launch or `unknown` result before
  checking the next queued unit.
- **Applied live occupancy to every paired issue.** Live evidence (a linked
  open PR, an active claim or planning reservation, or another unfinished
  host-listed thread or running batch) marks any paired issue occupied, batch
  or outside. This batch's own planner threads, planner reservations, and
  implementer threads are judged by batch state, not as live evidence. Batch
  state only adds occupancy for launched, unmerged units and never removes
  outside live occupancy; planning, queued, not dispatched, and held units add
  no batch occupancy on their own.
- **Kept held units queued and rechecked on free slots and resume.** A hold
  launches nothing, starts no second planner, and keeps the unit in its list
  position so later non-conflicting units can use free slots. Each time a slot
  frees and the queue reaches the unit (or before any launch in a resumed
  session), `§contract-standing` and `§exclusive-with` run again. Rejected:
  making holds final at once, which would strand a unit whose outside claim
  expires or whose outside PR closes mid-batch.
- **Added an end-of-batch exception for exclusive-held queues.** When every
  remaining queued unit is held by `§exclusive-with` and no `sprint` keeps the
  batch open, route 1 treats the queue as empty so the batch ends instead of
  waiting on human merges. Units still held at the end are recorded as held for
  `exclusive-with` and reported with their latest reason. After the batch ends,
  never launch a unit held for `exclusive-with` from that batch, whatever a
  later answer resumes. Starting a held unit after its neighbor merges remains
  `sprint`'s job.
- **Kept exclusive checks in `standup`, `sprint`, and `fixit`.** Their earlier
  checks still populate Held rows, `sprint`'s wait list, and `fixit`'s ranking,
  and avoid wasted planning on units that already conflict. `plan-and-handle`'s
  check acts as the launch-time safety net. Rejected: dropping the callers'
  checks, which would degrade reports and waste planner runs; checking only
  before planning, which would still miss mid-batch writes or forbid planning
  exclusive units side by side.
- **Aligned callers with the new end-of-batch held state.** `fixit` now maps
  `exclusive-with` holds to `not reached (reason)` and notes the launch check.
  `standup` stops counting ended-batch `exclusive-with` holds as occupied or as
  able to launch later.

## Refute-First Findings

A fresh-context reviewer tried to break every launch path, and a
prompt-crafter critique audited the wording. Six dry runs of the new eval
presentations then ran in fresh contexts.

- **Confirmed and fixed: fail-open on garbled entries.** An unparseable entry
  on an occupied issue didn't pair it with anything, so the unit launched. Now
  such an entry covers every unit, as in `standup` and `fixit`.
- **Confirmed and fixed: batch state hid live occupancy.** A queued batch unit
  with another session's PR counted as free. Live evidence from outside this
  batch now applies to every paired issue; this batch's own planner and
  implementer threads are judged by batch state, so exclusive units can still
  be planned side by side.
- **Confirmed and fixed: launches after the batch ended.** An answer that
  resumed an ended batch, or a resumed session reading its state file, could
  launch a held unit. Both now forbid it.
- **Confirmed and fixed: smaller gaps.** These were digit-only issue and PR
  numbers before commands, the resume rule's circular wording, the sprint-stop
  precedence, the brake order in Refill, and the clearing acts named for a
  hold resting on several entries or sources.
- **Confirmed and deferred: no recheck on a merge in a kept-open batch.**
  Rechecks run when a slot frees, and a merge frees nothing, so a unit held in
  a batch that `sprint` keeps open can wait until `sprint` closes it. The
  orchestrator now tells the owner what holds it. The fix needs `sprint` and
  `plan-and-handle` to agree on an owner, so it's #596.
- **Declined: moving every placement rule into `SKILL.md`.** The section's
  placement and recheck lines repeat `SKILL.md`, as `§contract-standing` does,
  and they agree today.
- **Disproved:** two exclusive units launching from one snapshot, a merged
  neighbor holding falsely, unsupported `gh` JSON fields, and route 2 ending
  early with held units queued.
- **Dry runs:** All six presentations met their required actions and none of
  their forbidden ones. One run reported a hold needing both clearing acts
  when either sufficed; the clearing-act rule above came from it.

## Revisit When

- #556 lands a launch-time occupancy reread; fold the two launch reads into one
  set of saved files so each launch reads the forge once.
- Target repositories routinely exceed 1000 open issues or PRs and higher-limit
  rereads become slow or hit API caps.
- #596 settles who rechecks a held unit when its neighbor merges in a batch
  `sprint` keeps open.
- The project retires `exclusive-with` or changes its format.

Related notes: `2026-12-01-1652-contract-standing.md` (#566) and
`2026-12-01-1206-branch-shape-holder-standing.md` (#567).
