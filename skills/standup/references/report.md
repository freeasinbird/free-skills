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
Finished but open: #<T> (2 Exit items unticked).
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

**Waiting on the owner:** Owner-run units, fences, Exit items to tick, and units
an earlier batch recorded as blocked, ended without a report, or held on a
planner's advice, each with the question and a recommended answer. All are
Prompts.

**Close out:** Trackers with every unit merged, each with the exit run, the
wave review, or the Exit items to tick. All are Prompts.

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
- Prompt: Review wave 3 (tracker #90, all 9 units merged)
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
