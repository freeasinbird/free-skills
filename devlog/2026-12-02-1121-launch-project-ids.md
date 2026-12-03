# Read Launch Project IDs From the Target Machine

plan-and-handle now takes each launch's project ID from the target machine's
own listing at launch, checks where the run landed, and lists again before a
missing project drops a machine. The contract is in issue #594. This narrows
the drop rule in
[the machine-placement note](2026-11-28-1141-batch-machine-placement.md).

## Decisions

- **Chose reading the project ID at each launch over keeping the IDs from
  Choose the Machines.** T3 Code project IDs are per machine and can change
  during a batch. In the 2026-12-02 batch, IDs copied out of start-of-batch
  listings were paired with the wrong machines: one implementer launched into
  a sibling repository's project (#593), and another launch failed with
  "project not found". The start listing now decides only whether a machine
  qualifies. Each ID is recorded beside its repository identity, never alone.
- **Chose that a missing-project error no longer drops a machine by
  itself.** The 2026-11-28 note treated "the project is missing" as a machine
  fault, safe to drop for the batch. A stale or mispaired ID produces the same
  error on a healthy machine. Now the orchestrator lists that machine's
  projects again, launches with a matching ID in the same slot, and drops the
  machine only when nothing matches or that launch fails the same way. Before
  the change, three fresh eval runs of that error each dropped a healthy
  machine without listing again.
- **Chose never dropping this machine.** The old drop rule covered only
  another machine. When this machine's recheck finds nothing, the unit is
  recorded as not dispatched with each error, and the owner hears about it.
- **Chose reusing #593's single `wrong project` relaunch for a mismatch found
  after launch,** over a separate retry budget. Both cases are the same
  event seen at different times. A later `wrong project` report from the
  stray run changes nothing, so a unit never gets two relaunches.
- **Chose applying the project rules with one machine or several.** The #546
  launch went wrong on the orchestrator's own machine, so the rules can't
  live only under multi-machine placement. A host with no project listing
  names no project ID, and its launches run as before.
- **Chose comparing repository identity, not exact project ID, after
  launch.** A run in another project of this same repository is not stray;
  relaunching it would duplicate its branch or PR.

## Revisit When

- T3 Code gives projects one ID across machines, or `t3_thread_list` on a
  linked machine stops returning `projectId`.
