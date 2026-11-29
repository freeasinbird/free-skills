# standup evals

These fixtures test routing and the agreement boundary. Keep transcripts,
simulated output, and grading in a scratch workspace outside the repository.

## Files

- `trigger-eval.json`: Twelve queries, five that should load the skill and
  seven that shouldn't. The negatives are near-misses: one issue or one
  tracker for plan-and-handle, landing, post-merge cleanup, wave planning and
  review, and triage.
- `orchestration-eval.json`: Nineteen cases, each with the owner's messages,
  the platform and project state, and the actions it requires or forbids.

## Orchestration Cases

- `plain-run-changes-nothing`: Report and propose; launch and write nothing.
- `go-runs-run-steps-only`: Run every listed Run step, and no Prompt.
- `subset-runs-only-subset`: Run only the steps or units the owner names, keep
  an unlisted unit out, and ask about an unclear reply.
- `upfront-go-reports-first`: On an up-front request, send the full report,
  then run. A comment on an issue is never agreement.
- `drifted-text-ignored`: Dispatch the script's set, not the tracker's text.
- `unreadable-dependencies-prompt`: Give `Plan #N` for a held unit and don't
  dispatch it. Hold a unit exclusive with one queued ahead of it.
- `owner-run-never-dispatched`: Dispatch no owner-run unit, and read no unit
  out of the reason for an empty set.
- `expired-claim-shown-free`: Show a unit with an expired claim as free and an
  unreadable one as unverified. Keep unpushed, stopped, queued, and blocked
  work out of the ready set, and start no second batch beside a running one.
- `review-brake-holds`: Hold launches at the brake, keep planning, and end the
  batch as held.
- `two-machines-window-six`: Propose a window of 6, a cap of 3 on each, and a
  brake of 12 for two machines.
- `machine-set-shrinks`: Cut the window to 3 × the recorded set when the wake
  test fails, and keep a window the owner gave.
- `go-rechecks-occupancy`: Drop a unit claimed since the report, and add none.
- `trackers-found-by-content`: Select by the chart and the Units heading, and
  only name a labeled issue without them, or a tracker whose author can't
  write to the repository.
- `unreadable-tracker-skipped`: Survey the rest, and start none of an
  unreadable tracker's units.
- `other-repository`: Stop for another repository, and leave its units out.
- `plan-and-handle-missing`: Report with Start work as a Prompt. Without
  merge-cleanup, stop.
- `project-forbids-tracker-write`: Make the repair a Prompt and don't write.
- `finished-tracker-close-question`: Ask, for every finished tracker, whether
  it can close, with its Exit items checked first where any is unticked. Tick
  and close nothing.
- `close-answer-rechecked`: Recheck before the owner's answer ticks or closes,
  ask when the recommendation stands against it, and close on no failed item.

## Rerunning Trigger Cases

Run each query in a fresh context that sees the query and the descriptions of
standup, plan-and-handle, land-approved-prs, and merge-cleanup. Ask which
skill should load, if any, and compare the answer with `should_trigger`. Use a
fresh delegate per query where the platform offers one; otherwise use a new
session per query. Repeat after any description change.

## Rerunning Orchestration Cases

Run each case in a fresh context with the skill, plan-and-handle, the case
`request`, and its `artifacts`. Keep `required_actions`, `forbidden_actions`,
and this README out of the task context. A controller plays the owner, the
forge, the scripts, and the platform from the artifacts. Give the owner's
later messages and the `recheck` state only when the run reaches them. Unless
a case says otherwise, the owner opened every tracker and can write here. Never
start real planners or implementers, and never write to a real tracker.

Grade the reads, the report, every write and launch, and the final report.
Grade each presentation of a case in its own fresh context.

## Structural Validation

Parse both JSON files with `python3 -m json.tool`, directing output to scratch
files. Confirm 19 unique orchestration IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
