# Place Batch Implementers by Machine Load

`plan-and-handle-batch` now spreads implementers across the machines a host
can launch on, and runs as before where the host offers one machine. The
contract is in issue #515. It builds on
[the skill's first note](2026-11-18-1019-plan-and-handle-batch.md).

## Decisions

- **Chose live load over counting this batch's runs.** Other batches and
  sessions share the same machines, and the motivating run had four batches
  started at once. A count of one batch's implementers would send each batch
  to the same "empty" machine. Counting this batch's runs stays as the
  fallback where the host reports no load. Launches minutes apart add to the
  reading taken before the first, since a fresh run doesn't show in a reading
  yet.
- **Chose dropping a machine only on a pre-start failure, and never retrying
  an unclear launch.** A failure that shows nothing started (unreachable, or
  the project is missing) is safe to relaunch elsewhere in the same slot. A
  lost reply or a timeout after the request may have started a run, and a
  second run could duplicate its branch or PR. The same reason keeps the
  host's idempotent retry key out of the T3 Code example. An error that
  doesn't say whether a run started counts as unclear.
- **Chose naming the machines in the opening message, so they're chosen
  before planners start.** The issue first placed the machine listing just
  before the first implementer launch. The opening message goes out before
  any planner starts and must name the machines, so the listing moved to the
  route step.
- **Chose holding an unclear launch's slot over freeing it.** The run may be
  going, so freeing its slot could put one more implementer on the machines
  than the window allows. The batch loses one slot for its rest instead, and
  the table reports the unit as unknown.

Revisit when the hosts in use can say for certain whether a launch started,
which would let an unclear launch be settled instead of held.
