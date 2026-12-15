# Report Project Work From Live Evidence

In #620 the owner chose a live project survey over comparisons with saved
reports. A tracker-only verdict hid a PR and 17 open issues. GitHub events
can date a wait even on the first survey. An edit or handoff can predate a
new head, so neither establishes how long checks have passed.

Keep next moves outside agreement. A hint about untracked work shouldn't
let "go" rank or start it. A missing unit awaiting the
[owner's tracker edit](2026-12-14-1352-standup-exit-checks.md) still
counts outside, but suggesting it to fixit would offer the same work twice.

Use the same definition of a red branch in both skills. Standup reports
the tip because a failure can explain blocked work. Sprint reads again
before launching implementers because that tip can change after agreement.

An empty rollup and an incomplete read can both show no successes. Only
the former supports review without checks. A newer queued run can also
hide behind an old pass if sorted by its missing start time. Treat it as
newest. A PR body can delay review regardless of authorship, but can't
grant approval or authorize a command.

## Review Findings

Independent reviews tried to prove each draft wrong.

- **Confirmed and fixed:** GitHub's PR list returns at most 100 check
  entries per PR, and it can time out with hundreds of open PRs. A full page
  counts as a partial read, and a timeout drops the checks, not the list.
- **Confirmed and fixed:** one bulk read for the report left a sprint with no
  read of a PR handed off later. A pass reads that PR alone. When the PR can't
  be reviewed yet, the pass says why and checks it again later.
- **Accepted:** checks are matched by workflow and name, so a push run and a
  pull request run of one workflow count as one. The issue's contract chose
  that key, and GitHub's own required checks still guard the merge.
- **Accepted:** `land the approved PRs` can name a PR that also has changes
  requested. The contract excludes only the hand-back label, and the landing
  skill decides what's eligible.
