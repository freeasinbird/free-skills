# Shared Readiness Evaluator

Issue #731 publishes land-approved-prs' readiness judgment as a
[behavior export](../docs/behavior-export.md). `list-ready.sh` now runs the
exported AWK program for every filter decision, so an outside caller and the
skill can't drift apart. Planning made the first four choices, and the
implementing agent made the rest.

- **Staged facts over reading everything first.** The evaluator names the one
  fact it needs next. Reading all evidence up front would add forge reads for
  PRs an early filter excludes, and would turn some exclusions into read
  failures.
- **Views over pointers.** The filter list, the rework rule, and the hand-back
  rule stay in `SKILL.md`, where the scored eval measured them. The export
  check fails when a copy goes stale.
- **Native-stack stays an engine guard.** The `pre-merge` guidance publishes it
  as a requirement. Making it a readiness filter is the owner's decision.
- **Landing ownership stays with the caller.** The assignment can change
  after a readiness decision. The caller checks it again before each merge
  attempt, as the standalone engine does.
- **Parity builds forge fixtures from the vectors.** That needs no test hook
  and no path override in `list-ready.sh`.
- **The list fails when the evaluator does.** A missing program, a nonzero
  exit, or output outside the rules is `LOOKUP_FAILED evaluator`, never ready
  and never excluded. `list-ready.sh` also checks that the filter, reason, and
  operation belong together, and that the evidence behind them was read.
- **The missing-program check runs after push-log mode.** Recording a push
  needs no evaluator, and losing that record would make filter 4 hand back the
  run's own work.

Two results differ from the old Bash on purpose:

- **Equal times sort by the whole row in byte order.** The old `sort` broke
  ties by the caller's locale.
- **A malformed PR number or head fails the whole list.** Before, a PR that a
  listing filter excluded first was never checked. The forge doesn't return
  such values.

The old filters and the evaluator agreed on every decision, filter, detail,
and approval time over 3,600 generated cases.

Two pre-push review rounds shaped the result. The first confirmed six
defects: three gaps in how `list-ready.sh` checks the evaluator, and three
guidance sentences that didn't match the scripts. The second confirmed three
smaller ones, now fixed, and raised two that stay as they are:

- **Impossible dates pass.** A time such as month 99 has the right shape, so
  the evaluator accepts it, as the old filters did. The forge doesn't send one.
- **A label with a backslash never matches in `list-ready.sh`.** The script's
  forge read escapes the backslash first, as it did before this change. The
  list then finds nothing ready. A direct caller that follows the contract
  isn't affected.

Another project inherits the fact, reason, and operation names. Changing one
follows the change policy in the contract.

Revisit when the owner adds or removes a readiness filter, or when a supervised
caller needs a fact the export lacks.
