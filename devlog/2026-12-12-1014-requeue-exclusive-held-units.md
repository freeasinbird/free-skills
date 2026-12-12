# Requeue Exclusive-Held Units at a Sprint's Restart

When the owner restarts a stopped sprint, a held unit that fails only on
`exclusive-with` is now queued again as held. Before this, only units that
passed every check came back. The unit was left unwatched until the owner
named it. Contract: #643, the follow-up from
`2026-12-12-0940-recheck-exclusive-held-units.md`. It's on the mandatory-note
list, since it changes batch dispatch policy.

## Decisions

- **Chose `plan-and-handle`'s queue over `sprint`'s waiting units.** The
  earlier note gives the reason: otherwise two skills would track one unit.
  `sprint` sorts the held units and says which kind each one is. The kept-open
  rules then hold, watch, and recheck it.
- **Let an exclusive-held unit start the new batch alone.** When the stopped
  batch has already sent its report, only a batch watches what holds such a
  unit. Rejected: waiting for a unit that passes. When none does, nothing
  watches the neighbor. In a baseline eval run, the sprint then ended as
  finished while the unit was still held.
- **Ran a fresh check before the first wait after a restart.** The kept-open
  recheck runs only while a launch is possible. A unit stopped behind a full
  window may therefore have no result to watch from. A number recorded before
  the stop may also have closed since.
- **Ran standup's `exclusive-with` rule again before such a unit launches.**
  The two checks differ. Standup keeps a neighbor occupied when an ended batch
  recorded it as blocked or ended without a report, or when its worktree isn't
  merged. `§exclusive-with` reads only live evidence and its own batch. A unit
  sorted by the first and released by the second could start beside unpushed
  work. The pre-push review found this. Rejected: widening `§exclusive-with`,
  which #643 leaves alone. Both records mark such a unit, because a condensed
  session would otherwise launch it on the batch's check alone.
- **Kept the exception to one check.** A unit that also fails another check,
  such as one that another run has claimed, stays out as before.

## Revisit When

- `sprint` changes which held units come back at a restart.
- `plan-and-handle` stops watching what holds an exclusive-held unit.
