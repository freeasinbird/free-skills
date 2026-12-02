# Keep Conductor-First Routing with Host PR Event Watchers

Some hosts now ship a PR event watcher (such as T3 Code's `watch_pull_request`)
that wakes a thread on PR events without polling. Issue #546 settled how
`babysit-pr` uses one alongside its conductor-first default and checks-only
`none` path.

## Decisions

### Keep Conductor-First Routing for Review Exchanges

Chose conductor-first routing over replacing the conductor with a main-owned
host watcher, and over splitting watch and fix across two agents. The
conductor's main saving is keeping fix-round tool calls out of a large main
context: a 5x to 25x per-call replay ratio
(`skills/babysit-pr/references/cost-model.md`,
`devlog/2026-08-02-1130-review-conductor.md`).

Inside the conductor, `watch-review.sh` already costs zero model tokens while
waiting. Whether a review will be clean or multi-round is also unknowable
up front (`devlog/2026-08-02-1855-conductor-upfront-routing.md`). Automated
reviewers can finish through PR-description reactions or edited-in-place
summary comments that typical host watchers don't report, and quiet rounds
still need a deadline wake and final snapshot.

Keeping fixes in-main brings back the replay ratio on every fix round.
Splitting watch and fix adds two main-context wakes per round and splits
baseline and checkout ownership, the model
`devlog/2026-08-02-1130-review-conductor.md` already rejected. A host watcher
therefore joins `§main-owned-mechanisms` as its first tier instead of skipping
the conductor.

### Gate Host Watchers by Behavior

Chose a four-clause behavioral gate (`## §host-event-watcher`) over gating on a
host or tool name. Architecture Invariant 2 keeps skills platform-agnostic, and
hosts differ in which events they deliver and which agents may watch.

All four clauses must hold: owning-agent re-entry without polling, event
coverage for every signal the active wait needs, a deadline wake plus final
complete snapshot for review waits, and stop or cancel control. The re-entry
clause excludes headless runs and delegated children the host forbids from
watching. Every wake is a trigger, never proof, so the agent reads live state
before acting or reporting ready.

### Default to a Qualifying Host Watcher on the `none` Path

Chose a qualifying host watcher as the default wait on the `none` path over
keeping `gh pr checks --watch` first. That path is already main-owned
(`devlog/2026-10-21-1315-no-reviewer-checks-wait.md`) and needs only check,
conflict (`devlog/2026-11-30-1059-babysit-merge-conflict.md`), and merge or
close events, so polling spends work where the host already wakes the agent.

Confirming the head and merge state before arming, reading every check (not
only required ones) on each wake, and keeping the delayed two-read confirmation
prevent passing early on a conflict or before a late fan-in job registers. A
failed gate, pending non-required checks, or no registered checks fall back to
`gh pr checks --watch` and the delayed reads.

## Revisit Conditions

Revisit when a host lets a delegated conductor watch a PR directly, or reports
PR-description reaction and edited-summary signals with a built-in deadline.
