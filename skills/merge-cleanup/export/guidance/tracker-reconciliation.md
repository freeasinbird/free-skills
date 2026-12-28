The record is the project's own list of what must happen after a merge. The
trace is the log of what one reconciliation observed.

- **Scope.** Change only known containing trackers, and only by the record's
  documented transitions and listed refreshes, never another external or
  project mutation.
- **Freshness.** Read the record and mechanics from one freshly resolved base
  commit, never the checked-out tree or a stale ref. Recheck the base tip
  before and after every tracker write. Right before a write, reread every
  input that selected the tracker or shaped the edit, and reread them all
  after verifying it. A changed or unverifiable input makes the attempt's
  fields unknown and stops later work.
- **Ledger.** Record each event in the trace as observed, never as expected,
  and close it with a final base-tip observation even when no write ran.
  Claim a full reconciliation only when the closed trace supports it.
- **Report what it leaves.** Put the refresh's ticks, startable set, and
  every item it left in place in the summary. Name each `held` unit with its
  reason, so the owner can fix its Dependencies field. A hold for
  `stacked-on line in Dependencies` isn't a fault in the field: the refresh
  had no proof of the unit's base, so it holds the unit.
