# Plan and Handle One Issue

`plan-and-handle-batch` is now `plan-and-handle`, and it takes one issue as
well as a batch (issue #516). Before this, no skill claimed a one-issue "plan
and handle #N" request. A session that got one routed to `plan-work-unit`,
planned, and left the kickoff for the owner to send, though the owner had
assigned both stages.

## Decisions

- **Renamed the skill to `plan-and-handle` (owner decision, 2026-11-28).**
  The old name `plan-and-handle-batch` implied the skill needs several
  issues. The rename is its own mechanical commit, listed in
  `.git-blame-ignore-revs`. Older notes keep the old name as history, so a
  search for either name finds this note and its predecessors.
- **Chose widening this skill over a new one-issue skill.** The batch
  procedure already works for one issue: the planner brief, implementer
  brief, state file, and report table needed no change. Only the window
  default and the opening message's Window line assumed several issues. A
  separate skill would duplicate the delegation gate, routes, and relays.
- **Described the trigger as "plan and implement (handle) ... in any
  wording".** A fresh-context routing pass sent "Plan #77, then implement it
  once the plan is ready" to neither skill when the description said
  "planning and handling", since "handle" is project jargon. Adding that
  phrase as a description example was rejected because it would copy the
  eval's own wording.
- **Kept "batch" as the name of one run,** including a run of one issue.
  Renaming it in the body, templates, and state file would churn text that
  reads correctly and the orchestration eval's request strings.
- **Excluded "plan and handle #N" from `plan-work-unit`'s description.** That
  skill was the closest match for a one-issue request, which is how the
  session stopped at the plan. The exclusion names `plan-and-handle` and says
  outright that its planner brief, which opens with `Plan #N` and quotes the
  owner's request, still uses `plan-work-unit`. Naming the brief is safer
  than leaving a planner to infer it from the request it quotes.
- **Narrowed the Kickoff sentence instead of removing it.** "This prompt is
  for the user to send" was read as binding any session, including one that
  held the owner's assignment for both stages. It now says the planning
  session never sends the kickoff, and the user or a session holding both
  assignments (such as a `plan-and-handle` orchestrator) sends it to a fresh
  implementation task. The kickoff text and status-line forms stay as the
  2026-11-18 notes pinned them.

Revisit when a one-issue run needs behavior a batch doesn't, such as skipping
the state file or the report table.
