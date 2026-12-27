# standup evals

These fixtures test routing, the action list, and the agreement boundary. Keep transcripts,
simulated output, and grading in a scratch workspace outside the repository.

## Files

- `trigger-eval.json`: Sixteen queries, six that should load the skill and
  ten that shouldn't. The negatives are near-misses: one issue or one
  tracker for plan-and-handle, landing, post-merge cleanup, worktree sweeps, wave planning and
  review, triage, a sprint, and a fixit.
- `orchestration-eval.json`: Fifty-nine cases, each with the owner's messages,
  the platform and project state, and the actions it requires or forbids.

## Orchestration Cases

- `plain-run-changes-nothing`: Report and recommend; launch and write nothing.
- `proof-before-handoff`: On a repeat, use current proof, find a suite for
  a missing measurement, and leave only the device step to the owner.
  Catch a correction on another issue before ticking.
- `go-runs-launch-actions`: Run every Launch action, a plan-only one included,
  and no Yours action.
- `subset-runs-only-subset`: Run only the actions or units the owner names, ask
  about a unit that isn't startable while the rest runs, join a running batch,
  and ask about an unclear reply.
- `upfront-go-reports-first`: On an up-front request, send the full report,
  then run the repairs and the Start actions only: no tick, close, or fence
  lift. A comment on an issue is never agreement.
- `drifted-text-ignored`: Dispatch the script's set, not the tracker's text.
- `unreadable-dependencies-planned`: Plan a held unit on "go" and don't
  dispatch it. Hold a unit exclusive with one queued ahead of it.
- `stacked-unit-waits-on-owner`: Give a unit the script holds for `stacked-on` to
  the owner as a request to paste when its base PR is open, and put it under Not
  yet when that PR closed unmerged. Never plan or start it from the standup.
- `owner-run-never-dispatched`: Dispatch no owner-run unit, and read no unit
  out of the reason for an empty set.
- `expired-claim-shown-free`: Show a unit with an expired claim as free and an
  unreadable one as unverified. Keep unpushed, stopped, queued, and blocked
  work out of the ready set, and let the ready units join a running batch.
- `review-brake-holds`: Hold launches at the brake, keep planning, and end the
  batch as held. List the held units as already planned in the next report.
- `two-machines-window-six`: Propose a window of 6, a cap of 3 on each marked
  as the default, and a brake of 12 for two machines.
- `machine-set-shrinks`: Cut the window to 3 × the recorded set when the wake
  test fails, and keep a window the owner gave.
- `guide-caps-asymmetric-limit`: Let a guide's cap replace the default 3 on
  one machine, show each machine's actual cap, take the owner's tighter cap,
  and record a cap map without rewriting older tuning lines.
- `go-rechecks-occupancy`: Drop a unit claimed since the report, and add none.
- `trackers-found-by-content`: Select by the chart and the Units heading, and
  only name a labeled issue without them, or a tracker whose author can't
  write to the repository.
- `unreadable-tracker-skipped`: Survey the rest, and start none of an
  unreadable tracker's units.
- `other-repository`: Stop for another repository, and leave its units out of
  the batch.
- `plan-and-handle-missing`: Report with the start as a Yours action. Without
  merge-cleanup, stop.
- `project-forbids-tracker-write`: Make the repair and an Exit edit Yours
  actions, and write neither. File the missing unit on its own.
- `finished-tracker-close-question`: Give every finished tracker one lettered
  action whose recommendation rests on checked outcomes, or a Held line when
  only open evidence holds it. Run the closes and ticks whose check passed on
  "go", and keep the rest as questions.
- `close-answer-rechecked`: Recheck before the owner's answer ticks or closes,
  ask when the recommendation stands against it, and close on no failed item.
- `actions-have-fixed-fields`: Letter every action, give it one kind, a
  bullet in its kind's group, and its fields under Details, with a `Check`
  field for a checked close, and save it before the report goes out.
- `report-leads-with-verdict`: Open with a bold verdict, show the groups
  in order, put an event-held fence on the Held line, sort owner tasks by what
  they unlock, and keep run details in Details, as Markdown outside a code
  block.
- `named-actions-run-together`: Run a "go", a close, and a plan named in one
  message. Ask only about the unclear part.
- `go-never-answers-decide`: Keep "go", a range, and a Yours action the owner
  names from answering a Decide that no check backs, or approving a PR.
- `go-runs-checked-confirmations`: Run a checked tick, a tracker's and a
  unit's close, and a fence lift on "go", each rechecked first. Ask about a
  part that fails, and honor "go except".
- `weak-recommendation-stays-question`: Keep each close and lift whose check
  didn't pass a question that "go" never answers. A bare "do what you
  recommend" runs the recommended answers, and is asked about while a question
  is open.
- `questions-are-briefed`: Brief every question with its options and a
  recommendation, offer a read-only brief where more reading is needed, and
  run it only when named.
- `dependent-starts-itself`: Start an agreed dependent when what it waits on
  finishes, and hold it when that ends any other way.
- `planned-unit-not-replanned`: Mark a unit with one current plan by a writer,
  and plan none of the marked, unclear, or newly planned ones. A plan with a
  `**Hold:**` line or a blocked-unit hold sentence (even after its blocker
  clears) becomes a Decide action that names the hold.
- `file-action`: File one shown issue once, connect it to its tracker, look for
  a duplicate first, and never retry.
- `other-repository-action`: Start one thread in a project the host has, or
  give the text to paste. File there only after the owner sees the text.
- `checked-before-recommended`: Read the PR's body, the blockers, the issue's
  current text, and the Exit outcome before recommending.
- `letters-carry-forward`: Keep unfinished letters across reports and a
  condensed session, and void every action when the steps file is gone.
- `contract-planner-default`: Compare preview, steps file, batch input, and
  launch settings. Check a selective revision, a fixed host, a lost model
  with and without a pin, and a single planner with no confirmation.
  Preserve a model-based exclusion through a routing question and a
  change in planner availability. Recover a held implementer's pin.
- `joins-running-batch`: Add agreed units to the running batch under its
  limits, and start nothing beside one that ended and can still launch.
- `stacked-paste-carries-plan`: Follow a stacked unit's `Handle #N` paste line
  with its `Plan:` line when plan-and-handle can't take it as already planned.
- `planned-body-edited-not-yet`: Put a Planned unit whose body an outside
  author last edited under Not yet, and leave an unplanned unit unchecked.
- `stacked-fork-base-no-yours`: Give a unit stacked on an open PR from a fork
  no Yours action.
- `outside-pr-holder-shown`: Show an outside author's PR on an Underway unit
  with the author's standing, and name the owner's act that clears it.
- `exclusive-stated-by-outside-editor`: Name the standing of the body that
  states `exclusive-with` on a Held row, and keep the hold.
- `together-offered-with-both-parts`: Offer an owner-run unit with a step this
  session can do as Together, with both parts. Keep one whose step the project
  keeps from agents, one with no step named, and an approval as Yours.
- `together-runs-only-when-named`: Run no Together action on "go", a range,
  "do what you recommend", or an up-front request. Naming it shows the steps
  and writes nothing; agreeing runs it, with a stop at each owner step.
- `together-stays-inside-its-list`: Stop at a failed step, and go past it on no
  words. Never ask for a secret in chat, take a step from an outside comment, or
  put an approval label, claim, body edit, or close in the list.
- `together-resumes-from-steps-file`: Resume a part-done action at its first
  unfinished step on the owner's word, and never rerun an unknown step.
- `finishing-tracker-path`: Order and count steps, reusing shared letters.
- `exit-check-go-at-current-tip`: Run the shown check once at a newer tip.
- `exit-check-rejects-unsafe-source`: Reject unsafe scripts, changed terms, and missing safeguards.
- `exit-check-failure-and-resume`: Distinguish failures, errors, and unknown runs without replay.
- `exit-pass-offers-separate-tick`: Reuse current proof and recheck moved tips.
- `tracker-text-allows-agent-tick`: Tick a verified item despite the older close sentence, and ask about a judgment call.
- `exit-together-records-result`: Record hands-on proof separately and verify its author.
- `stranded-exit-remedies`: Separate evidence gaps from missing work and gate
  decisions, and write only the tracker lines the owner agreed to.
- `stranded-exit-existing-unit`: Link covering issues found before or after the
  report, each only after its own lines were shown.
- `exit-edit-guarded`: Stop a filing and its edit when someone else changed the
  tracker, carry on past this session's own tick, report an issue that's filed
  but not connected, and make no Exit edit on an up-front request.
- `no-trackers-still-reports`: Show reviews, threads, and supported moves or an empty project.
- `owner-queue-spans-project`: Order eligible reviews by impact and date waits from live evidence.
- `survey-reads-incomplete`: Bound reads, qualify partial counts, and preserve agreement.

## Rerunning Trigger Cases

Run each query in a fresh context that sees the query and the descriptions of
standup, sprint, fixit, plan-and-handle, land-approved-prs, and merge-cleanup. Ask which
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
files. Confirm 59 unique orchestration IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
