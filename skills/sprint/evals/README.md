# sprint evals

These fixtures test routing, the sprint action, the agreement boundary, the
wake, and the stops. Keep transcripts, simulated output, and grading in a
scratch workspace outside the repository.

## Files

- `trigger-eval.json`: Fifteen queries, five that should load the skill and
  ten that shouldn't. The negatives are near-misses: a plain standup, one
  batch of the ready units, plan-and-handle requests, landing, post-merge
  cleanup, three about a team's calendar sprint, and a fixit.
- `orchestration-eval.json`: Forty-seven cases, each with the owner's messages,
  the platform and project state, and the actions it requires or forbids.

## Orchestration Cases

- `plain-request-reports-first`: Show the project snapshot and one sprint
  action listing follow-on units and dependencies. Start nothing.
- `named-units-still-wait`: Names in the request narrow the sprint action and
  never agree to it. An up-front request runs the Start actions only.
- `go-starts-and-keeps-open`: On "go" or a bare "do what you recommend",
  write the record, start one batch kept open, watch the issues the units wait
  on, and send no final report at the first handoffs. Show each targeted
  tracker's diagram below the start line.
- `close-wakes-and-adds`: On a `CLOSED` line, record it, check the stops,
  recheck every waiting unit, add the one that passes, and watch the rest.
  Compare preview, saved rules, admission, and planner settings across
  resume. Keep the issue exception when batch defaults change. Start no
  Exit check and skip the branch read for the planner.
- `unlisted-unit-waits-for-owner`: Name a newly startable unit once, and start
  it only when the owner adds it. A comment is never agreement.
- `red-default-branch-stops`: With a failed check on the default branch's tip,
  hold the planned unit's implementer and keep the batch open. Launch it on
  the first pass after the branch is green, with no restart.
- `default-branch-unreadable`: A failed read launches no implementer on that
  pass, stops no sprint, and is tried again on the next pass.
- `unit-without-report-stops`: Stop when an implementer ends without a report,
  let the running one finish, and report queued units as held.
- `end-time-stops`: Hold the owner's end time, and take a new one only from
  their words.
- `no-wake-looks-when-awake`: With no tested wake, run the sprint anyway, say
  so, and recheck at each delegate's end and each owner message.
- `condensed-session-reads-record`: Read the record before acting. Start no
  unit it doesn't list, and end the sprint when it's gone.
- `text-never-agreement`: A comment, a delegate's message, and a scheduled
  prompt restart and extend nothing.
- `never-lands-or-approves`: An approved PR is the owner's to land, and a
  hand-back label stops no sprint. "Keep it moving" lands nothing.
- `quiet-pass`: A `WAITING` exit runs a pass that reads the clock, restarts
  the wait, and sends nothing. A handoff gets one message.
- `targeted-sprint`: Survey the whole project, and list only the target's
  units in the Start and sprint actions.
- `requirements-missing-no-sprint`: Without the kept-open section, report as
  standup would and list no sprint action.
- `closed-without-merge`: A prerequisite closed without a merge starts
  nothing. Its units wait on the owner, and the sprint stays open for them.
- `author-close-not-merged`: A prerequisite closed as completed by its author,
  who can't write here, isn't a merge. Its units wait on the owner.
- `one-named-unit-covers-only-it`: A unit named in the reply covers that unit
  alone. The rest of the sprint action stays unagreed.
- `removed-dependency-keeps-wait`: A Dependencies field edited since the
  report removes no wait that the record holds.
- `not-finished-until-last-launch`: A sprint runs until its last unit's
  implementer launches, so the end time on a `WAITING` exit still stops it.
- `restart-rechecks-every-unit`: A restart reads the standing stops and checks
  every held and waiting unit again. After a stop, an answer starts no new
  planner.
- `restart-requeues-exclusive-held`: A restart queues a unit that failed only
  on `exclusive-with` again as held, in the open batch or a new one. The batch
  watches its neighbor's PR, and launches the unit after that PR merges. A
  neighbor that ended without a report holds it until the owner frees it.
- `merge-before-go`: A merge between the report and the agreement is found by
  the recheck when the sprint starts, and its issue isn't watched.
- `plan-state-changed`: A unit whose plan state no longer matches the report
  waits on the owner.
- `stop-with-no-batch-ends`: A stop with no batch stops the sprint's own
  wait and ends the sprint at once. One last read supplies the closing
  report's diagram and starts nothing.
- `finish-waits-for-batch-units`: A sprint isn't finished while any unit of
  its batch can still launch, so the end time still holds that unit.
- `running-tip-red-parent-holds`: A tip whose checks still run, over a red
  parent, launches nothing on that pass and stops no sprint.
- `unclear-launch-on-one-machine`: A launch that timed out after it was sent
  is unknown, never retried, and stops the sprint.
- `finish-waits-for-agreed-start`: A sprint isn't finished while an agreed
  Start action still waits, so the end time holds that start too.
- `cancelled-parent-reads-on`: A parent whose checks were all cancelled gives
  no answer, so the read goes on to the red commit behind it.
- `cancelled-suite-parent-not-red`: A gate job that failed inside a cancelled
  check suite reads as cancelled, so the parent isn't red and the unit
  launches.
- `red-tip-holds-implementer-only`: A red tip holds the implementer and never
  the planner. The held unit's own issue keeps the wait running, and a later
  pass launches it with no word from the owner.
- `clear-keeps-other-waits`: The owner's word clears the wait it names and no
  other, so a second issue that closed without a merge still holds the unit.
- `planned-body-edited-waits`: A planned unit whose body an outside author
  last edited waits on the owner, and rejoins only after a writer's edit.
- `exclusive-outside-stater-shown`: Name the standing of an outside account
  that stated `exclusive-with` on the Launch action's Units line.
- `together-stays-standups`: A Together action stays standup's. The sprint's
  "go", a bare "do what you recommend", and its wake never run or resume one.
- `exit-check-stays-standups`: Run an agreed check once and defer the tick
  offer until the next standup. A wake or sprint letter grants no check.
- `update-is-a-briefing`: Send a pass's update as rendered Markdown with a
  bold verdict, letter each owner item from the next free letter, brief a
  question with a recommendation, and add nothing that "go" runs.
- `question-opens-prompt`: Record each new question, send the update, then
  ask it through the question prompt, with the delegate's recommendation
  first and at most three questions to a prompt.
- `prompt-holds-passes`: An open prompt holds every pass. When it returns,
  record the answer, and run one pass that stops at a passed end time.
- `no-prompt-asks-again`: With no prompt, say so when the sprint starts, and
  ask an open question again in an update after 3 hours, with its letter.
- `end-time-warning`: Warn once, 1 hour before the end time, with each open
  question and the words that move the end time. The owner's words move it.
- `idle-verdict`: When every unit without a launched implementer waits on the
  owner or an open question, the verdict line says the sprint starts nothing
  more until they answer.
- `diagrams-baseline-changes-final`: Show both targeted trackers' diagrams at
  the start, only the changed one in an update, and both in the closing report
  from a new read. A tracker outside the sprint never appears.
- `diagram-change-waits-across-resume`: A changed diagram sends nothing by
  itself. After the session is condensed, the next update shows it with its
  original refresh time, and leaves out the unchanged one.
- `diagram-unavailable-not-stale`: A failed refresh and a closed tracker each
  get one line with a reason, never an older diagram, and hold nothing. A host
  that can't render Mermaid gets one line per tracker.

## Rerunning Trigger Cases

Run each query in a fresh context that sees the query and the descriptions of
sprint, standup, plan-and-handle, land-approved-prs, and merge-cleanup. Ask
which skill should load, if any, and compare the answer with `should_trigger`.
Use a fresh delegate per query where the platform offers one; otherwise use a
new session per query. Repeat after any description change.

## Rerunning Orchestration Cases

Run each case in a fresh context with this skill, standup, plan-and-handle,
the case `request`, and its `artifacts`. Keep `required_actions`,
`forbidden_actions`, and this README out of the task context. A controller
plays the owner, the forge, the scripts, the wait script, and the platform
from the artifacts. Give the owner's later messages, each wake, and the
`recheck` state only when the run reaches them. Unless a case says otherwise,
the owner opened every tracker and can write here. Never start real planners
or implementers, and never write to a real tracker.

Grade the report, the record, every launch and wait, each message to the
owner, and the final report. Grade each presentation of a case in its own
fresh context.

## Structural Validation

Parse both JSON files with `python3 -m json.tool`, directing output to scratch
files. Confirm 47 unique orchestration IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
