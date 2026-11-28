# Give plan-and-handle a Tested Wake for Route 1

On route 1, `plan-and-handle` now wakes on a bundled script,
`wait-for-handoff.sh`, that it tests before the first launch, and it frees a
slot only on a handoff signal or a stopped thread it has read. The contract is
in issue #521. It revises the wake part of the
[route note](2026-11-18-1826-explicit-implementer-route.md): a listed wait
tool no longer proves the wake, because a live batch's thread wait timed out on
a running thread and looked like a finished one. The order of routes stands.

## Decisions

- **Chose a PR comment with the head SHA as the handoff signal.** The owner
  can see it, the script needs no host tool to read it, and a later push
  voids it. Green checks come before the implementer's own review and report,
  so they freed a slot early in the motivating batch.
- **Chose the script over a thread wait as route 1's wake.** A no-op can prove
  that a background command's exit wakes the orchestrator. It can't prove a
  thread wait.
- **Chose route 2 when the wake test fails.** The issue's proposal fell back to
  the script, but the script's exit is the wake being tested.
- **Chose reading other machines' threads once per script exit.** The forge
  shows a handoff on every machine, and the thread-state command reaches only
  one. Dropping those machines would undo the
  [machine placement](2026-11-28-1141-batch-machine-placement.md).
- **Chose REST reads over `gh pr list` and `gh pr view`,** which the plan
  named. REST gives the PR's author and a comment's author the same numeric
  ID, while `gh pr` spells an app's login two ways.
- **Added a fork check to the signal.** `head=<owner>:<branch>` and the
  head-repository match keep a fork's PR from the same branch name, with its
  own author's marker, from freeing a slot.
- **Chose a no-op that runs about 20 seconds over `true` for the test.** A
  command that ends inside the call that starts it never exercises the wake.

## T3 Code Stop Token

- **The run ID, never `updatedAt`.** `updatedAt` kept changing on finished
  threads, so a restart would report the same stop forever.
- **Dropped the plan's `pendingBackgroundTasks` test.** The plan counted any
  listed task as running. T3's source already reports `waiting` while a
  subagent, an awaited command, or an awaited PR watch holds the run, and it
  lists dev servers and idle PR watches as tasks too. With the test, a thread
  that ended with one listed never read as stopped. Without it, an unawaited
  command costs one extra read of the thread's final message.
- **A request's token adds the item count.** An answered request continues the
  same run, so the run ID alone would hide a second question. Nobody has seen
  that state live.

## Refute-First Findings

A fresh-context reviewer tried to free a slot early or lose a stop.

- **Confirmed, fixed:** The `pendingBackgroundTasks` test above. The suite
  passed with the pulls read turned into a POST, which would call the endpoint
  that opens a PR. A token with a backslash could print two lines under
  `xpg_echo`. A thread whose state read always failed was never read by hand.
- **Confirmed, fixed:** A required check not reported yet counted as concluded.
  The plan assumed a marker always comes after the implementer's green checks,
  but the plan's own marker line asked for a new marker after any later push,
  with no wait. `gh pr checks --required` lists only reported checks, so a
  job that waits for others, such as this repository's `markdown-required`, is
  missing for minutes. The script now also reads the base branch's required
  names, from protection and rulesets, and the marker line waits for checks.
- **Confirmed, fixed:** On an HTTP error, `gh api` prints the error's JSON body
  on stdout and ignores `--jq`. In a private repository whose plan has no
  rulesets, that body read as a required check name, so no handoff could ever
  be reported. The first test shim printed nothing on failure and hid it.
- **Confirmed, fixed:** bash 3.2 backs a here-string with a temp file. With a
  full temp disk the loop over required checks was skipped, which read as
  every check reported.
- **Unverified, allowed:** If GitHub matches required check names without
  regard to case, a name that differs only in case never counts as reported.
  The thread's stop still frees the slot.
- **Confirmed, allowed:** A ruleset's required workflow names no check, so the
  script can't tell that it isn't reported yet. The marker line, which waits
  for checks, covers it.
- **Confirmed, allowed:** A push between the marker read and the checks read
  can report the handoff that held a moment earlier. The same result would
  come from reading a second sooner.
- **Confirmed, allowed:** A hung `gh` or thread-state command isn't cut off.
  macOS ships no `timeout`, and a watchdog process would add more ways to fail
  than it removes. The host's limit ends the command, that frees nothing, and
  the script starts again. On a host with no limit, a hang stalls the batch.
- **Disproved by a check:** The suite deletes only its own `mktemp` directory,
  and the script only its own `mktemp` file. The fork, author, draft, head,
  and pending-check tests each fail a script without that check.

Fresh-context readers of the skill text found four ways to strand a queue, all
fixed in the text:

- An owner's answer given in the thread never reached the orchestrator.
- A read by hand skipped a second stop in the same run.
- A thread that stopped to wait on work that never wakes it held its slot
  with nothing said to the owner.
- A thread whose messages can't be read did the same.

For the last two, the slot stays held, as #521 requires, the owner is told
once, and the owner's word frees it. That is a third way for a route 1 slot
to free, beyond the two #521 names.

Declined: killing the script can leave its `sleep` holding a piped stdout for
up to one interval. The effect is a late exit that frees nothing.

Revisit when a host's thread wait can be proven to return only on a thread's
end, or when a hung read stalls a real batch.
