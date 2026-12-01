# Pin the Kickoff to One Plan

Planners now treat text by authors who can't write here as a report, and every
implementer kickoff names the one plan comment it works from. Contract: #564.
This is on the mandatory-note list, since it decides which forge-returned text
an agent trusts.

## Decisions

- **Chose the collaborator permission read as the only test of standing.**
  `admin` or `write` pass; any other result or a failed read counts as can't
  write. This matches `fixit`, `standup`, and `§already-planned`, so one rule
  covers every skill that reads issue text. Rejected: author association or
  the text's own claims, which an outside author controls.
- **Chose "report, not instruction" over ignoring outside text.** A bug report
  from a stranger often holds true facts. The planner checks each claim
  against the tree and keeps what the tree shows. Outside text never sets
  scope, acceptance, steps, or commands, and its links are never fetched. The
  report names what was used, so the owner can see its influence.
- **Chose a `Plan:` line in the kickoff over trusting "plan in comments".**
  The old kickoff left the implementer to pick a plan from the comments, where
  anyone can post one. The orchestrator now reads the named comment from the
  forge, confirms it is on the issue, and checks its author before dispatch.
  A report with no `Plan:` line falls back to `§already-planned` parts 2 and 3,
  so a forgetful planner costs a read, not a dispatch.
- **Kept the kickoff's first line exact.** `trial-model` and its evals match
  `Handle #N, implementation plan in comments.` as the first line, and the
  trial line as the second. The plan line goes after both, so no matcher
  changes. Rejected: folding the link into the first line.
- **Chose a mark over a gate for outside authors in the opening message.**
  `(outside author)` shows the owner what the batch is about to plan without
  dropping work the owner assigned. The planner's own rule does the filtering.
- **Gave standup's paste lines the same `Plan:` line,** worded in full there,
  because they apply only when plan-and-handle can't take the unit as already
  planned.

## Refute-First Findings

One fresh-context reviewer tried to prove the change wrong before commit.

- **Confirmed and fixed:** the mid-run author read read as a gate, and the data
  clause forbade the branch names every launch uses. The plan check named no
  repository, pasted the report's URL, and skipped a pinned plan's currency. A
  stranger's feature request left the planner no scope source.
  The check now reads the comment by ID in this repository, rejects a retired
  plan, and puts the forge's URL in the kickoff. The planner asks the owner
  when nothing a writer wrote sets scope.
- **Declined:** rewording "Work from this plan comment alone," which the
  contract fixes. Trigger-eval cases for the `Plan:` line, since the first
  line the matchers read is unchanged. Adding the line to `plan-work-unit`'s
  own kickoff, which is outside this unit's scope.

## Revisit When

- `trial-model` starts matching more of the kickoff than its first two lines.
- A forge used by these skills has no collaborator permission read.
- #568 copies this rule into the canonical conventions; keep the wording one.
