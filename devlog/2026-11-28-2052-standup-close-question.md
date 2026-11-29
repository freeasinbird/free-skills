# Ask Whether a Finished Tracker Can Close

The owner asked that standup put one question to them for every tracker whose
units are all done: can its Exit items be checked, and the issue closed? This
extends the [standup note](2026-11-28-1440-standup-skill.md).

## Decisions

- **Chose a Prompt over a Run step.** The earlier note's rule stands: an Exit
  tick needs the owner's own message, and the tracker format gives the tick to
  the owner. Closing is the larger step, so "go" doesn't cover it either.
- **Chose the refresh script's reason over counting ticks.** Its
  `all units merged` and `no unit is open` already say that nothing is left.
  Counting ticks would never ask about a tracker with a unit closed as not
  planned, because the format leaves that line unticked.
- **Chose a recommendation from evidence state, without judging the outcome.**
  A merged evidence unit doesn't prove the Exit item holds. Standup surveys and
  can't run an exit check, so it recommends checking, and only says "close it"
  when the owner has ticked every item.

## Review Findings

- **Confirmed, fixed:** An Exit item whose evidence closed as not planned got
  "Not yet" at every standup, though that evidence can never land.
- **Confirmed, fixed:** A tracker with no Exit checklist got "Close it". The
  refresh script doesn't read Exit, so an unreadable gate looked like a met one.
- **Confirmed, fixed:** Closing an issue that also holds a comment tracker would
  make that tracker unreadable. The close is asked only once every other
  surveyed tracker on the issue would itself get "Close it" and hasn't
  drifted. A comment tracker has no issue of its own, so it's asked only about
  its Exit items.
- **Confirmed, fixed:** "Tick those that hold, then close" closed a tracker with
  a failed item, and evidence closed as a duplicate matched no recommendation.
- **Confirmed, fixed:** An answer could tick or close a tracker whose state had
  changed, that had drifted, or whose recommendation was "not yet". Versions
  that listed what should stop the write each missed a case, such as a failed
  refresh or an outcome nobody could check. **Chose a list of what must be true
  over a list of obstacles,** because a case it misses then goes back to the
  owner. Only their own words naming a reason go past it.
- **Declined:** An open PR on a unit that closed as completed. The refresh script
  counts that unit as merged, and the report shows the PR.
- **Declined:** Asking again for a tick on one item while another item holds the
  tracker. It costs a question and writes nothing.
- **Declined:** A reason in the report when an issue can't close and nothing is
  asked. "Finished but open" lists the tracker, and the other one's repair or
  open work is listed too.
- **Declined:** A write procedure for the tick. Exit ticks were already Prompts,
  handled as any request from the owner, and this change adds no new writer.
- **Declined:** The steps file doesn't save Prompts. An answer that names no
  tracker in a condensed session is unclear, and an unclear reply gets a question.
- **Declined:** "Close it" with every item ticked, though a unit closed
  unmerged. The owner ticked the gate, and the report lists the unit.
- **Declined:** A live comment tracker that no record names. Standup surveys
  comment trackers only when named, as #523 settled.

- **Confirmed, fixed in a prompt-crafter audit after the reviews:** The
  shared-issue rule required the answer "Close it" from a comment tracker, which
  is never asked that. The close could be judged before the answer's ticks, and
  "settled" could be read as true for an item that names no evidence.

The reviews took ten rounds and stopped at the first with no blocker. From round
three on, nearly every blocker was in handling the answer, not in the question.

Revisit if the owner answers these questions the same way every time.
