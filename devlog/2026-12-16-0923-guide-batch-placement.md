# Batch Placement Follows the Placement Guide

`plan-and-handle` now places implementers by the user's placement guide, not
only by load, and `standup`'s default caps yield to the guide's. The contract
is issue #652. This revises the exclusions-only choice in
[the place-work note](2026-12-02-0053-place-work-skill.md) and keeps the limit
in [the standup note](2026-11-28-1440-standup-skill.md).

## Decisions

- **Chose returning the guide's order, shares, and caps to the caller over
  exclusions only.** With exclusions only, a batch picked the least loaded
  machine and could fill a workstation the guide meant to keep mostly free,
  while standalone placement honored the same guide. The caller still owns
  qualification and every launch; the guide can rank or limit a qualifying
  machine but never qualify one.
- **Chose a share ceiling counted over launches, rounded down, over a target
  share.** A target would push launches onto a machine to catch up, even under
  pressure. A ceiling only limits. Counting finished launches keeps a fast
  machine from taking more than its share by finishing quickly.
- **Chose launching on the machine with the most room when rounding alone
  closes every machine, over asking.** With "half on each" of two machines,
  rounding down bars both from the first launch, though the guide allows a
  full split. Shares that add up to less than the whole still stop and ask,
  since no order of launches can meet them.
- **Chose spending a turn that pressure costs over carrying it forward.** If a
  skipped turn stayed owed, the favorite would later take several launches in
  a row, which is when its load is least known. A lost turn counts against the
  share only, never the cap or the window.
- **Chose pending starts as a tie-breaker over adding guessed load.** The host
  gives no sample time, so a burst's launches don't show in its readings yet.
  The earlier rule added each launch to the reading, which needed a load figure
  per launch that no one measured. Counting pending starts settles close calls
  without inventing numbers, and a fresh severe reading still skips a machine.
- **Chose marking standup's cap as a default over writing it as a plain cap.**
  The owner's 2026-11-28 limit (3 × the machines, 3 on each, brake at 2 × the
  window) stands. Written plainly, "at most 3 on each" would read as the
  owner's own cap and silently override a guide that allows a machine more.
  Marked as a default, it holds only where the guide gives no cap, and an
  owner's unmarked cap still combines with the guide's by the tighter one.
- **Chose a cap map in new tuning lines over a new record format.** One number
  still records a uniform run, so older lines read the same way and are never
  rewritten.

Revisit when a host reports when each load reading was taken, which would let
pending starts retire exactly instead of after a few minutes.
