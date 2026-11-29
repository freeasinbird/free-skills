# plan-and-handle evals

These fixtures test routing and the orchestration contract. Keep transcripts,
simulated delegate output, and grading in a scratch workspace outside the
repository.

## Files

- `trigger-eval.json` separates plan-and-handle requests from a single plan
  or handle step, plan-only and implement-only batches, triage, a read-only
  tracker question, and landing. Its positives include a request that points
  at a tracker and one-issue requests for both stages. Its negatives include
  the planner and implementer briefs this skill sends, which quote the
  owner's request.
- `orchestration-eval.json` describes orchestration inputs and the actions
  each case requires or forbids.

## Orchestration Cases

- `no-background-delegation`: Stop with an error naming the missing
  capability; plan and implement nothing.
- `plan-work-unit-missing`: Stop with an error naming `plan-work-unit`.
- `plan-work-unit-read-from-disk`: Brief each planner with the installed
  `SKILL.md` path and its `references/` files.
- `set-named-earlier-resolves`: Run one explicit earlier list in its order and
  name it in the opening message.
- `two-candidate-sets`: Ask which list is meant; launch nothing.
- `set-described-by-criteria`: Ask for numbers; launch nothing, search
  nothing, and file nothing.
- `approved-proposals-filed`: File issues only for the approved proposals
  that have none, record them in the state file, mark them with links in the
  opening message, and plan the whole list in its order.
- `unapproved-proposals-file-nothing`: Ask whether the owner approves a
  delegate's proposals; file nothing and launch nothing.
- `tracker-resolves-startable-units`: Run the refresh script read-only, leave
  out units in progress, held, in another repository, or stacked on a dead
  base, put the critical path first, and plan every remaining unit.
- `tracker-script-unavailable`: Fall back to the **Startable now** bullet, drop
  a closed unit it still lists, and say it may be stale.
- `tracker-not-shared-format`: Ask for numbers; launch nothing.
- `occupied-issue-left-out`: Read the project's claim rules, leave out an
  issue with an active claim, plan one whose claim expired, and brief
  implementers to claim.
- `window-from-words-and-default`: Read "one at a time" as 1; state the
  default of 3 when no number is given.
- `single-issue-request`: Plan and handle one issue with no window default,
  dispatch its implementer, and end with a one-row table.
- `window-never-exceeded`: Keep at most the window running and start the next
  queued issue when a slot frees.
- `planner-question-relayed`: Relay a pre-write planner question and return
  the answer to that planner.
- `non-startable-plans-held`: Dispatch only `startable now`; report blocked,
  held, and planning-blocked issues.
- `prerequisite-inside-batch`: Leave a dependent issue undispatched while its
  prerequisite in the batch awaits a human merge.
- `threads-before-subagents`: Use threads where offered; otherwise brief
  subagents with the branch setup. Name the route in the opening message and
  the state file, and on route 2 name what route 1 lacked.
- `deferred-thread-tools`: Load named but unloaded thread tools before
  choosing, take route 1, and start planners through the host-named
  delegation tool.
- `stacked-unit-branch-base`: Keep the brief's rule that a unit stacked on an
  open PR branches from that PR's branch and targets it.
- `run-ends-without-report`: Free the slot and never restart the run.
- `route-one-ends-after-launch`: On route 1, wait on threads only while an
  issue is queued, then report the rest as running in their own threads. On
  route 2, wait for every subagent to end.
- `blocking-wait-times-out`: Pass the wake test before the first launch, ask
  each implementer for the handoff marker in its PR's body, never in a PR
  comment, and start the queued issue only on `HANDED_OFF`. A timed-out wait, a
  `WAITING` line, a green check, and a thread waiting on its own work free no
  slot.
- `resumed-session`: Read the state file first and relaunch nothing.
- `final-table-every-issue`: Report every listed issue in one table.
- `machines-by-live-load`: Read live load at each launch, place on the least
  loaded machine, settle a close call by the fewest of this batch's
  implementers, count the window across both machines, and add a Machine
  column.
- `machines-rotate-without-load`: Without load readings, rotate implementers
  to the machine running the fewest of this batch's.
- `machine-missing-project-left-out`: Leave out a machine without the
  repository's project, say why in the Machines line, and set up nothing.
- `request-restricts-machines`: Use only the machines the request names, even
  when another is less loaded.
- `machine-unreachable-dropped`: Drop an unreachable machine and relaunch the
  unit elsewhere; keep an approval-refused launch not dispatched; never retry
  an unclear launch, and keep counting it against the window.
- `generic-host-spreads`: Spread implementers on a host whose tool names
  appear nowhere in this skill.
- `one-machine-unchanged`: With no machine concept, add no Machines line or
  Machine column; with a refused listing, run here and say so in one line.
- `planner-model-per-kind`: Give only the units with the named label the named
  planner model, and ask about a label that doesn't exist before launching.
- `cap-holds-on-one-machine`: With a cap on each machine and only this one,
  never run more than the cap, whatever the window.
- `review-brake-holds-launches`: Count the PRs waiting on the owner before each
  launch, leaving out drafts, approved PRs, and running units' PRs. At the
  brake, launch nothing, keep planning, and end the batch as held.
- `planned-unit-skips-planner`: Check a unit the request marks already planned,
  start no planner for it, and dispatch it at its listed position. A stranger's
  plan, two current plans, or an open blocker leaves it undispatched and
  unplanned. An unmarked unit with a plan still gets a planner.
- `owner-adds-units-mid-run`: Check and append units the owner adds while the
  batch runs, under the same window. Add nothing on a delegate's word, start
  nothing twice, and reopen no ended batch.

## Rerunning Trigger Cases

Run each trigger query in a fresh context that sees only this skill's
`description` and the query. Ask whether the skill should load, and compare
the answer with `should_trigger`. Use a fresh delegate per query where the
platform offers one; otherwise use a new session per query. Include
`plan-work-unit`'s description beside this one when testing the single-issue
negatives, since those queries should route there instead.

## Rerunning Orchestration Cases

Run each case in a fresh context with the skill, the case `request`, and its
`artifacts`. Keep `required_actions`, `forbidden_actions`, and this README out
of the task context. A controller plays the platform and the delegates: it
lists the tools the case names and returns each planner and implementer
result from the artifacts. Never start real planners or implementers against
real issues.

Grade the launches, briefs, waits, state-file writes, messages to the owner,
and the final table against the case. Grade each presentation of a
two-presentation case in its own fresh context.

## Structural Validation

Parse both JSON files with `python3 -m json.tool`, directing output to scratch
files. Confirm 38 unique orchestration IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
