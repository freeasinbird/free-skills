# Recheck Queued Unit Occupancy at Launch

Before each implementer launch, `plan-and-handle` now rereads the unit's open
state and forge occupancy alongside `§contract-standing`. Contract: #556
(agent-proposed default decision, subject to owner veto). Historical context:
`devlog/2026-11-30-1422-sprint-skill.md` deferred this gap from #554 to
`plan-and-handle`, and `devlog/2026-12-01-1652-contract-standing.md` left it to
issue #556. This is on the mandatory-note list, since it governs which
forge-returned occupancy facts an agent trusts at launch.

## Decisions

- **Chose a per-launch open and occupancy reread over keeping only the
  batch-start check.** A queued unit can wait for hours behind planning, window
  slots, a review brake, or an overnight question. Without a reread,
  `plan-and-handle` can start an implementer on a claimed, PR-occupied, or
  closed issue, risking a duplicate PR where a repo has no claim rules. The
  cost is bounded: one forge read per launch for open state, claims, and linked
  PRs, plus listing open PRs on non-default bases. A found holder's permission is
  read once per login and reused across the run.
- **Chose to check open state in the same read.** If another PR fixed and
  closed a queued issue, no open PR or claim remains. Checking open state adds
  no extra call and prevents launching an implementer on a closed issue
  (`issue closed`).
- **Chose one check in Start Each Implementer over per-path special cases.**
  Placing the reread beside `§contract-standing` covers batch-planned units,
  already-planned units, mid-run additions, sprint-joined units, and post-brake
  launches uniformly. `references/review-brake.md` keeps its upfront
  continuation check before counting, while each actual launch still passes
  through Start Each Implementer.
- **Chose to fail closed on a failed occupancy read over treating it as
  unoccupied.** Treating a transient forge error as unoccupied would defeat the
  guard and risk duplicate PRs. A failed read leaves the unit not dispatched as
  `occupancy not verified: <error>`, records the result in the state file, and
  reuses the slot for the next queued unit.
- **Chose to put the non-default-base PR rule in Occupied Issues rather than
  hardcoding one GraphQL field at launch.** Some forges, GitHub among them,
  don't link an open PR to the issue it closes when the PR's base isn't the
  default branch. Listing open PRs on other bases and matching close keywords
  for this repository's issue in Occupied Issues keeps the rule
  platform-agnostic and applies it at both batch start and launch.
- **Chose to leave tracker fences out of `plan-and-handle`'s launch check.**
  Fences live on tracker issues, not on the unit issue, and a unit can sit on
  several trackers or none. Rechecking fences needs a multi-tracker refresh,
  which belongs to `standup` and `sprint`. Rejected: running tracker refreshes
  before each launch.
- **Chose to check forge occupancy only, not host-local threads or worktrees.**
  Host-local occupancy sources belong to `standup`'s survey, not
  `plan-and-handle`'s per-launch gate.

## Refute-First Findings

A fresh-context reviewer tried to prove the change wrong, and a prompt audit
read the changed text. Outcomes:

- **Confirmed and fixed: the non-default-base PR step couldn't be followed.**
  It told the agent to read a PR's body without saying to list those PRs, and
  it matched close keywords from any repository. The rule now lives in
  Occupied Issues, lists open PRs on other bases, and matches only this
  repository's issues.
- **Confirmed and fixed: a failed holder-permission read looked like a failed
  occupancy read.** The fail-closed reason now covers only the issue's open
  state, claims, and PRs; §holder-standing keeps its own rule.
- **Confirmed and fixed: check order was unstated.** The occupancy check runs
  first, and a unit it leaves out skips the contract checks with one reason.
- **Disproved by trace: some launch path skips the check.** Batch-planned,
  already-planned, mid-run, sprint re-queued, post-brake, and resumed-session
  units all launch through Start Each Implementer.
- **Disproved by trace: the batch's own planner occupies its unit.** Both
  reviewers asked for sprint's own-batch exemption. `plan-work-unit` never
  posts, edits, or releases a claim, so a planner leaves no hold, and a plan
  comment isn't one under Occupied Issues. Sprint's exemption covers
  standup's host-local listing and plan state, which this forge-only check
  doesn't read. No exemption was added.

## Revisit When

- Issue #560 merges a launch-time `exclusive-with` check; keep it, this check,
  and `§contract-standing` side by side or combined in one launch-time read.
- Forge API rate limits make per-launch occupancy reads costly in large batches.
