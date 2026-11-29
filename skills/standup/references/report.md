# Report and Next Steps

## §report

The owner must receive the whole report. Where the host can show only a
summary of text written before a tool call, send it through a tool that shows
it in full, or as the turn's final message. On an up-front request, send it
before the first Run step. Where only the final message shows in full, end the
turn with the report even then, say that nothing has run, and ask for "go".

Use this shape, one line per tracker, and leave out a part that is empty:

```text
Standup: <owner/name>, <date>. <n> trackers, <n> ready, <n> waiting on you.

- #<T> <short title>: <done>/<total> done. Underway: #12 (PR #40), #13 (claim,
  2 h old). Ready: #15, #16. Waiting on you: #18 (owner-run). Drifted.
- #<T> <short title>: unreadable: <the script's reason>. None of its units start.

Unblocks the most: #15 (7 open units behind it), #16 (3).
Finished but open: #<T> (2 Exit items unticked), #<T> (all ticked).
Not verified: #17 (<source>: <error>).
Held: #31 (exclusive with #12, queued ahead of it).
Not surveyed: #<N> is labeled tracker but has no chart and Units section.
Sources: no thread list on this host; laptop unreachable. Unmapped worktrees: <branch>.

Next steps
...
```

With no tracker to survey, send the first line, say that no open issue is on
the shared tracker format, add any Not surveyed lines, and stop.

## §next-steps

List four groups, and leave out an empty one:

1. Fix staleness.
2. Start work.
3. Waiting on the owner.
4. Close out.

**Every step is marked Run or Prompt.** Number the Run steps across the whole
list, so the owner can name them. Give Prompts no number. Write each Prompt as
text the owner can paste as is, or as a question with a recommended answer.

**Fix staleness:**

- **Text drift: Run,** one step per tracker, through `tracker-write.sh`. Make
  it a Prompt where the project's rules don't let an agent write the tracker
  outside merge cleanup, or where you can't tell.
- **A unit held by an unreadable Dependencies line: Prompt** `Plan #N`, unless
  it's owner-run, fenced, or in another repository; show those with the reason.
- **A unit held by a `Blocker` line:** No step here. It goes under Waiting on
  the owner, with the script's reason.
- **A fence the owner lifted in a comment, or a fenced unit with an active
  claim: Prompt** for the planner edit, with the evidence linked.
- **An expired claim on a free unit:** No step. Show the unit as free, with the
  claim's age.

**Start work** is one Run step at most: one shared `plan-and-handle` batch over
the ready set. Write it as a complete request with every number in it, so
nothing is resolved again from a tracker's text:

- **The issue numbers** in queue order (§queue-order). Never name a tracker.
- **The window, the cap on each machine, and the review brake**
  (`references/run.md` §limit).
- **Planner models by kind,** when the owner gives a rule, such as contract
  units on another model. Write units of class `contract` out as their issue
  numbers, since a list of issues carries no tracker.
- **The implementer model,** when the owner names one.

Under it, state the planner count, the planner and implementer models, the
machines behind the window, and that the wake isn't tested yet. With no ready
unit, leave the step out and say why. While an earlier batch of this
session can still launch (`references/run.md` §limit), leave it out too: list
the ready units, name what that batch waits on, and say that the next standup
after it can start them. A second batch beside it would
exceed the limit. When threads from an ended batch are still running, say how
many, since the new window doesn't count them. Where
`plan-and-handle` is missing or its requirements fail, make it a Prompt and
name what's missing.

**Waiting on the owner:** Owner-run units, fences, Exit items to tick on a
tracker that isn't finished, and units an earlier batch recorded as blocked,
ended without a report, or held on a planner's advice. Give each the question
and a recommended answer. All are Prompts.

**Close out:** Give each finished tracker (`references/survey.md` §overall) one
Prompt with one question. Keep the tracker's own words out of the question:

- **With an unticked Exit item:**
  `Can the Exit items on tracker #<T> be checked, and the issue closed?`
- **With none unticked, or no Exit checklist:** `Can tracker #<T> be closed?`
- **Where the issue can't close,** leave the close out of the question and the
  recommendation. With an unticked item, ask
  `Can the Exit items on <link> be checked?`. With no Exit checklist, ask
  `What is the Exit gate of <link>?`. Otherwise, ask nothing.

An issue can't close for a tracker kept in a comment, which has no issue of its
own. Nor can it while it holds another tracker, unless each other one is
finished, hasn't drifted, and fits only the last row below.

Under the question, list each unticked Exit item with its evidence's state,
then each unit that closed unmerged (`references/survey.md` §overall). Then
recommend one answer, the first that fits:

| What the survey found                                                     | Recommend                                                                         |
| ------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| An unticked item with evidence that closed unmerged                       | Not yet: the owner decides whether the gate holds without it, or rewords the item |
| An unticked item with evidence that's open, can't be read, or isn't named | Not yet: `<item>` lacks `<what>`                                                  |
| A required step with no record that it passed                             | Not yet: `<step>` runs first                                                      |
| No Exit checklist                                                         | Not yet: the owner says what the gate was, since the tracker names none           |
| Unticked items, and a unit that closed unmerged                           | Not yet: the owner decides whether the gate holds without that unit               |
| Unticked items, all with settled evidence                                 | Check each item's outcome, tick those that hold, and close only if all do         |
| Every item ticked                                                         | Close it                                                                          |

- **Required steps.** Where the project's instructions require a step before a
  tracker closes, such as an exit run or a wave review, give it as a Prompt of
  its own, even when the question is skipped. Leave it out only when a record
  by someone who can write here shows it passed.
- **Settled isn't met.** Settled evidence means the work landed, not that the
  outcome holds. Never call an item met in the report.
- **Drift.** When the tracker has also drifted, add that its repair comes
  first, since a closed tracker is never edited.
- **Never run.** "Go" never ticks an Exit item or closes a tracker.
- **One place.** Ask about a finished tracker's Exit items only here, not under
  Waiting on the owner. The first line's "waiting on you" counts each question,
  but not the required steps.

Worked example, on two machines:

```text
Next steps ("go" runs 1 and 2; or name steps or units)

Fix staleness
1. Run: repair tracker #100's text (tracker-write.sh).
- Prompt, #44's Dependencies line can't be read: Plan #44

Start work
2. Run: Plan and handle #12, #9, #15, #31, window of 6, at most 3 on each,
   review brake at 12, planners on <model> for #9.
   4 planners: <model> for #9 (contract), the session model for the rest.
   Implementers on the session model. Machines: studio and laptop, read just
   now; the wake isn't tested yet, so the machines and window may change.

Waiting on the owner
- Prompt: Tick "Sync works offline" on tracker #100? Its evidence, #8, merged
  yesterday. Recommended: run its check, then tick it.

Close out
- Prompt: Can the Exit items on tracker #90 be checked, and the issue closed?
  All 9 units merged. Unticked: "Conflicts resolve without data loss" (#86,
  merged), "Old clients still sync" (#88, merged).
  Recommended: not yet, the wave review runs first.
- Prompt, the step before that close: Review wave 3
```

## §queue-order

Sort the ready set once, when you write the report:

1. **Critical path first.** Put units whose nodes a thick arrow (`==>`) joins
   first, then the rest.
2. **Inside each of those two groups,** sort each tracker's units by unblock
   count, highest first. Break a tie by the tracker's Units order.
3. **Take trackers in turn,** lowest issue number first, one unit each, until
   the group is empty.
4. **A unit on two trackers runs once,** at its first position. Skip a unit
   already queued, and take that tracker's next one in the same turn. Skip a
   unit that's exclusive with one already queued in the same way.

**Unblock count:** the open units reachable from a unit along solid and thick
arrows, across all trackers, each counted once and not counting the unit
itself. Dotted arrows don't count.

Example, with each ready unit's unblock count in parentheses:

- **Tracker #100:** #1 (critical, 5), #2 (critical, 3), #3 (4), #4 (1), #5 (0).
- **Tracker #200:** #9 (critical, 2), #8 (1).

```text
Critical:  #1 (from #100), #9 (from #200), #2 (from #100)
The rest:  #3 (from #100), #8 (from #200), #4, #5 (from #100)
Queue:     #1, #9, #2, #3, #8, #4, #5
```

The small tracker gets the second slot even though #2 unblocks more than #9.
