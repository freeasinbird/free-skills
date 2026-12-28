# Launch the Council Findings Panel in Parallel

Issue #741 reverses one decision in `2026-11-18-1850-council.md`: "Chose the
other provider's member first over launching the panel at once." That note
saved runs by holding later members when the first one found a confirmed
blocker. The owner then asked for a three-member review that waited on one
member running alone, even though all three reviews were warranted. The
issue puts a prompt, complete set of independent findings ahead of the saved
runs.

## Decisions

- **The owner chose a parallel launch over staging by default.** Every
  findings pass now costs a full panel, even when the first member to return
  finds a blocker. Staging remains for a caller who asks for it in words. A
  host that limits concurrent members queues them; that isn't staging.
- **Planning chose to tell a fix check from a full review by who asked.** A fix
  check is the lead's own follow-up in one run, by one member whose brief lists
  the findings. A full review of a revised artifact needs a request and starts
  a new pass with no earlier findings. Council no longer reseats the panel for
  the hand-off version unasked.
- **Planning chose to state a limiting budget twice.** The cost statement and
  the report both name each seat left out, so a smaller panel never reads as
  the full one. The seats that a budget covers launch together, since a budget
  limits how many members run, not their order. Retries and fix checks count
  against it too.
- **Planning removed the risk-class input.** It only decided whether the full
  panel sat despite a blocker. The panel now sits by default, and an explicit
  staging request should win over an inferred risk class.

The 2-minute retry cap in `2026-11-18-2251-council-lone-retry.md` still holds.
Its usual case is now a fix check or the last member still running, not the
first staged member.

Revisit when full panels cost more than their extra findings are worth, or when
callers routinely ask for staging.
