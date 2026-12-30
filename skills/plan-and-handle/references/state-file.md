# Batch State File

## §state-file

Keep one file in the session's temporary workspace, never in the project tree.
Write the ordered issue list and the window before anything launches, so a
later turn doesn't depend on the message that defined the set. Then update it
at every launch, every report, every relayed question, every stop that kept
its slot, and every start of the wait script.

Record for the batch:

- The repository, ordered issue list, window, and the model, provider, and
  effort rules with their sources and selectors, including rules for additions.
- The issues left out, with their reasons, and for a tracker its number.
- Units added mid-run, with the owner's message that added them, before
  anything launches for them.
- The implementer route, the tool that starts implementers, the route's
  reason, and the planner tool. On route 2, the reason names what route 1
  lacked.
- The wake, and the wake test's result (passed, failed, or not run).
- On route 1, the thread-state command, if any, and the running wait script's
  task or process ID.
- When the opening message has a Machines line: the qualifying machines, and
  each left-out or dropped machine with its reason.
- Each machine's cap with its source (request, default, or guide), with or
  without a Machines line.
- When `place-work` found a guide: its order, share ceilings, caps, and
  cadence as it returned them, or that it gave exclusions only.
- Where a share applies, each machine's launch count and spent turns, and the
  batch's known and unknown launches, updated at each launch.
- Each pending start, with its machine and launch time, until it retires.
- When the request gives a review brake: its number, the landing record's
  mechanism and labels, and each count with its time and the oldest waiting
  PR with its creation time.
- When `sprint` keeps the batch open: that it does, the issues it has you
  watch, the PR or issue numbers that hold each queued unit under
  `§exclusive-with`, and whether it holds implementers now. Also record how it
  closed the batch (finished, or stopped with the reason).
- Which units the request marks already planned.
- When the request names a candidate: the candidate rules in the owner's words,
  and the batch's start time in UTC (`references/trials.md` §trial-request).
- For approved proposals, the proposal list in order, which proposals had
  issues, and each filed issue number as soon as it exists.

Record for each issue:

- The planner's thread or agent link, and its status line. For a blocked
  unit whose report's **Your call** has the blocked-unit hold bullet (SKILL.md
  §Queue Only Startable Plans), also its hold reason word for word.
- For a unit marked already planned, the mark, the plan's link, and the check's
  result.
- Before announcing the unit, its task, exit checks, classification, and
  each role's decision from `references/model-routing.md` §decisions, including
  constraints, effort, sources, and any skipped planner. Keep each change
  and its reason alongside the original.
- For each launch attempt by role, record the target and run ID when known,
  the provider, model, and effort actually sent or why omitted, then separately
  what the host showed for each field, where, and any gaps. Never fill in
  evidence from the decision or request.
- When the request names a candidate: the unit's resolved candidate and effort
  for each stage, or none, each trial id and verdict as you read it, and any
  hold on it with the question you asked.
- The branch from the planner's report, or the name built from the branch
  rule, and the branch check's result (passed, or the rule it breaks). Name
  its method: the project's branch-name command, or reading with the reason.
  After a fallback, both names and both results.
- The issue author's standing: writer, outside author, or read failed.
- The plan the kickoff names: its link, and the plan check's result (passed,
  or the part that failed).
- The open and occupancy check at launch (`SKILL.md`, Start Each Implementer):
  passed, or `occupied` (with evidence and holder standing), `issue closed`, or
  `occupancy not verified: <error>`.
- The contract check at launch (`references/request-sources.md`
  §contract-standing): passed, or the part that failed with its reason.
- The latest exclusive check at launch (`references/request-sources.md`
  §exclusive-with): passed, or held with the neighbor or the unreadable reason,
  its evidence, and any outside holder's standing.
- The implementer's thread or agent link, and its PR.
- Each stray run, whether it stopped with `wrong project` or the check after
  launch found it in another project: its link and checkout.
- On route 1, its thread ID, and whether the thread-state command covers it.
- The last stop you read that kept its slot: its token, or the run ID and the
  latest message or pending request.
- Its machine, when the opening message has a Machines line.
- For a launch that names a project, the project ID it launched with, beside
  that project's repository identity. Never record an ID alone.
- When the request gives a review brake: its launch time, the load reading
  used, if any, when its slot freed, and, on handoff, the handoff marker's
  `at` time. Read it with `gh pr view <n> --json body`. When it's missing or
  not a time, use the time you read `HANDED_OFF` or the handoff report.
- Its state: planning, queued, running, waiting on owner, ready for review,
  blocked, held at the brake, held at a sprint's stop, held for
  `exclusive-with`, not dispatched, ended without a report, or unknown. Record a
  unit as held (at the brake, at a sprint's stop, or for `exclusive-with`) only
  when the batch ends; until then it's queued.

## §resumed-session

On a resumed or condensed session, read the state file before anything else.
Then follow these rules:

- **No second implementer.** Never relaunch an implementer the file records
  as launched. The one exception is a unit whose only launch stopped with
  `wrong project`, or was found in another project at launch: give it the one
  relaunch that `SKILL.md`, Read a Stopped Implementer, allows. Once that
  relaunch is recorded, the unit gets no other.
- **No second filing.** Never file a proposal the file records as filed. Ask
  the owner about a proposal with no recorded number instead of filing it,
  because the first attempt may have succeeded.
- **A planner only for an answer.** Relaunch a recorded planner only to carry
  the owner's answer to its question. A unit marked already planned never
  gets one, whatever its check found, unless the owner says to plan it again.
  A relaunched planner keeps its trial line, unless the answer changes its
  candidate.
- **The recorded set stands,** units added mid-run included. Never resolve a
  tracker again. A unit that became startable since then waits for a later
  batch, unless the owner adds it to this one.
- **The recorded route stands.** Launch the remaining implementers on the
  recorded route, and start any planner through the recorded tool. Don't
  choose either again.
- **The recorded wake stands.** Don't test it again. While an unheld issue is
  queued, check the recorded wait script. If it isn't running, start it with the
  branches recorded as running or waiting on owner in a thread, their covered
  thread IDs, and their `--seen` tokens. Don't start or restart the script only
  for units held by `§exclusive-with`, unless `sprint` keeps the batch open.
- **The recorded watch stands.** For a batch kept open, check the wait script
  even with an empty queue. Start it with the issues `sprint` names and the
  numbers that hold queued units beside those branches, never with the branches
  alone, as `SKILL.md` says in A Batch Kept Open. Rebuild the holding numbers
  from a fresh `§exclusive-with` run. Use the recorded ones only when a read in
  that run failed. When the numbers differ from the ones a running script has,
  start it again.
- **The recorded decisions stand.** Reuse each role's choice, constraints,
  and effort unless the owner revises them. Keep units with unanswered
  routing questions waiting on owner. Check each permitted start under
  `references/model-routing.md` §launch, including its retest of a computer
  use choice. Don't rerank other unchanged work or infer a pin from a model
  ID. A gap stays unless the host ties evidence to that launch's own run. A
  thread's current setting can change. Never relaunch over a gap.
- **For older files** without per-role decisions, recover the model and
  effort from recorded settings or the original announcement. Ask if a
  missing choice or constraint matters. Never substitute today's defaults.
- **The recorded candidates stand.** Resolve the rules again only for units
  added since, a unit the owner says to plan again, and one that a later rule or
  change of the owner's covers. Never launch a unit held for a candidate
  question until the owner answers. A file with no candidate rules means no
  candidate.
- **The recorded machines stand.** Don't list machines again, and never
  re-add a dropped machine. The recorded guide policy, caps, launch counts,
  spent turns, and pending starts stand too; don't read the guide again.
  Retire a recorded pending start only as `SKILL.md`, Place Each Launch, says.
- **The recorded brake stands.** Read the count again before the next launch;
  never reuse a recorded one. A unit held at the brake resumes only as
  `references/review-brake.md` §review-brake says.
- **Run `§exclusive-with` fresh for queued units.** Before deciding whether an
  unheld unit is queued, and before any launch, run
  `references/request-sources.md` §exclusive-with again for each unit recorded
  as queued. Never reuse a recorded pass or hold. A unit recorded as held for
  `exclusive-with` belongs to an ended batch; never launch it (`SKILL.md`, End
  the Batch).
- **A batch kept open needs its sprint.** It stays open only while
  `sprint`'s own record shows that sprint running. Where that record is gone
  or shows a stop, treat the batch as stopped, and start nothing.
- **Unknown stays unknown.** If the platform can't tell you whether a
  recorded run is still going, report it as unknown rather than starting
  another.
