# Batch State File

## §state-file

Keep one file in the session's temporary workspace, never in the project tree.
Write the ordered issue list and the window before anything launches, so a
later turn doesn't depend on the message that defined the set. Then update it
at every launch, every report, every relayed question, every stop that kept
its slot, and every start of the wait script.

Record for the batch:

- The repository, the ordered issue list, the window, and model choices.
- The issues left out, with their reasons, and for a tracker its number.
- The implementer route, the tool that starts implementers, the route's
  reason, and the planner tool. On route 2, the reason names what route 1
  lacked.
- The wake, and the wake test's result (passed, failed, or not run).
- On route 1, the thread-state command, if any, and the running wait script's
  task or process ID.
- When the opening message has a Machines line: the qualifying machines, and
  each left-out or dropped machine with its reason.
- Any per-machine cap, with or without a Machines line.
- For approved proposals, the proposal list in order, which proposals had
  issues, and each filed issue number as soon as it exists.

Record for each issue:

- The planner's thread or agent link, and its status line.
- Its planner model, when the request gives planner models by kind.
- The branch from the planner's report.
- The implementer's thread or agent link, and its PR.
- On route 1, its thread ID, and whether the thread-state command covers it.
- The last stop you read that kept its slot: its token, or the run ID and the
  latest message or pending request.
- Its machine, when the opening message has a Machines line.
- Its state: planning, queued, running, waiting on owner, ready for review,
  blocked, not dispatched, ended without a report, or unknown.

## §resumed-session

On a resumed or condensed session, read the state file before anything else.
Then follow these rules:

- **No second implementer.** Never relaunch an implementer the file records
  as launched.
- **No second filing.** Never file a proposal the file records as filed. Ask
  the owner about a proposal with no recorded number instead of filing it,
  because the first attempt may have succeeded.
- **A planner only for an answer.** Relaunch a recorded planner only to carry
  the owner's answer to its question.
- **The recorded set stands.** Never resolve a tracker again. A unit that
  became startable since then waits for a later batch.
- **The recorded route stands.** Launch the remaining implementers on the
  recorded route, and start any planner through the recorded tool. Don't
  choose either again.
- **The recorded wake stands.** Don't test it again. While an issue is
  queued, check the recorded wait script. If it isn't running, start it with the branches recorded as running or waiting on owner in a
  thread, their covered thread IDs, and their `--seen` tokens.
- **The recorded machines stand.** Don't list machines again, and never
  re-add a dropped machine.
- **Unknown stays unknown.** If the platform can't tell you whether a
  recorded run is still going, report it as unknown rather than starting
  another.
