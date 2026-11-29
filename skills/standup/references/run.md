# Agreement, Run, and Limit

## §steps-file

Keep one file per report in the session's temporary workspace. Never overwrite
an earlier report's file. Record:

- **As the last act before the report goes out:** its numbered Run steps and
  their full text.
- **When the owner agrees:** their words, the steps and units they cover, and
  the Start work line as they changed it.
- **After the recheck:** each dropped unit, and the Start work line that will
  run. When its numbers change at launch (§limit), record the changed line too.
- **Right before each step starts:** that it started.

In a resumed or condensed session, read the latest file before acting on any
reply. A step it marks as started is spent. When the file is gone, nothing in an
earlier report can run; survey and report again.

## §agreement

The owner's reply decides what runs. Read it against the latest report's saved
steps. An older report's steps are void once a newer one is out. A step that has
started is spent, and no later agreement covers it again. While a question is
open, from a planner, an implementer, or the latest report, a reply that could
answer it, such as "yes", isn't agreement; ask which it is. A later message that
stops or narrows the run wins, even while `plan-and-handle` tests its wake.

- **"Go" or the same in other words:** Every Run step.
- **A subset:** Only the steps or units it names, such as "go 2", "only the
  repairs", or "go, but leave out #9". A part of the Start work step keeps the
  queue order of the units that stay. Drop the others from the planner rules
  too.
- **A changed number or model,** such as "go, window of 4": The steps with that
  change, under §limit.
- **A unit that wasn't listed as ready:** A new request, not part of the
  agreement. Run the rest of what the reply clearly covers, and say how to ask
  for that unit, such as `Plan and handle #40`.
- **An answer to a Prompt:** It's the owner's message, and you handle it as any
  other request in this session. It doesn't agree to a Run step, and "go"
  doesn't answer a Prompt. An answer in the same message as a "go" doesn't run
  the Prompt: run the agreed steps, and ask for the Prompt in a message of its
  own.
- **An answer that ticks or closes a tracker:** Survey that tracker, and every
  other tracker on its issue, again (`references/survey.md` §trackers and
  §overall). Do the ticks first, then judge the close against the live text
  with those ticks. Do only the parts of the answer that pass:
  - **Tick an item** only when no project rule keeps agents from it, the
    tracker's refresh exited 0, the item's evidence is settled, and a check you
    ran now shows that its outcome holds. Run that check read-only, on the
    default branch's current tip. Edit only that box, in the live text. The
    owner's answer makes the tick theirs, and "check" an item asks for its tick.
  - **Close an issue** only when no project rule keeps agents from it, the
    tracker is in its body, and that tracker and every other one on the issue
    pass.
  - **A tracker passes** when its refresh exited 0, it hasn't drifted, it's
    finished, it has an Exit checklist with every item ticked, and its required
    steps are shown as passed (`references/report.md` §next-steps).
  - **A tracker with an item the latest report listed as unticked** passes only
    when two more things hold. A check of yours since that report shows that
    each such item's outcome holds, and none of its units closed unmerged.

  Where a part doesn't pass:
  - **Name every reason and ask.**
  - **Go past a reason only when the owner's own words name it,** as in "close
    it without the review". "Go", "yes", and "do what you recommend" name none.

  "Do what you recommend" covers only what the latest report recommended on a
  tracker it names. When it names no tracker, the recommendation was "Not yet",
  or you no longer have that report, ask the owner.

  While any question here is open, "go" and "yes" run no step.

- **An unclear reply:** Ask which steps are meant. Run nothing, not even the
  part you're sure of, until the owner answers.
- **A question, a thanks, or no reply:** Not agreement.

**Up-front agreement.** A request such as "standup, and start whatever's ready"
or "start what's ready" agrees to the Run steps under Fix staleness and Start
work before you list them. "Standup" alone, "what's startable", and "where are
we" don't. Send the whole report first, then go on without waiting. A limit in
the request ("just the first three", "don't touch the trackers") limits what
runs. While the latest report's Start work step is unspent, "start what's ready"
with no new "standup" answers that report, and covers only its Start work step.

An up-front request must come from the owner in this session. A prompt that a
schedule or another agent sent isn't one: report, and stop.

## §run-steps

1. **Recheck what was agreed.** Right before the first Run step, read the issue
   list again and find the trackers again, as `references/survey.md` says.
   Refresh each tracker with an agreed repair, and each one that lists an agreed
   unit. Then apply every ready-set rule and the occupancy checks again, from
   these new reads, to the agreed units and to each unit joined to one by
   `exclusive-with`, whichever states it. Drop a unit that's no longer ready,
   such as one claimed since the report, and say so. Never add one, even when a
   new one is ready now. Drop the Start work step itself when an earlier batch
   of this session can now still launch (§limit).
2. **Repair trackers.** For each agreed repair, run:

   ```sh
   <skill-dir>/../merge-cleanup/tracker-write.sh --repo <host/owner/name> \
     --issue <N>
   ```

   Add `--comment <ID>` for a tracker kept in a comment. Read the result from
   its one `RESULT` line. `noop` and `written` mean done. Report any other
   result, or a missing line, with the reason on stderr, and don't retry it.
   Don't write the tracker any other way.

   Where the project has its own Startable now rule, follow "Apply a project's
   own Startable now rule" in `<skill-dir>/../merge-cleanup/SKILL.md`, which
   passes `--edited '<copy>' --base '<refresh-file>'`. If you can't apply the
   rule, the repair should have been a Prompt: don't write, and report it.

   A failed repair doesn't stop the batch, since the batch never reads the
   tracker's text.

3. **Start the batch.** When agreed units remain, rewrite the Start work line
   with them, and drop the others from its planner rules. Then load
   `plan-and-handle`, or read `<skill-dir>/../plan-and-handle/SKILL.md` and
   follow it in this session, with that line as the request. Run one batch,
   with you as its orchestrator.
   - **Briefs.** Where its planner or implementer brief quotes the owner's
     request, quote the Start work line as last recorded and the owner's
     agreement.
   - **State file.** Give this batch a state file of its own. Never overwrite an
     earlier batch's; later surveys read it.
   - **Opening message.** Set the limit (§limit) after it records its machines
     and before it sends the opening message.
   - **Its own checks stand.** It may leave out a unit you listed, such as one
     with a linked open PR. Report that, and don't put it back.
   - **Its stop stands.** When it stops with a missing requirement, report the
     error and give the owner the Start work line as a Prompt.
   - **Where this session can't be its orchestrator,** start nothing and give
     the owner the Start work line as a Prompt.
4. **Write the tuning record** (§tuning-record) when the batch ends.

## §limit

The owner set the limit on 2026-11-28: a window of 3 × the number of machines,
with a cap of 3 on each.

| Number        | Value                                                                | With two machines |
| ------------- | -------------------------------------------------------------------- | ----------------- |
| Window        | 3 × the machines in the set                                          | 6                 |
| Cap           | 3 on each machine                                                    | 3                 |
| Review brake  | 2 × the window                                                       | 12                |
| Planner count | The number of listed units (planners don't count against the window) |                   |

- **Machines.** A machine counts when it qualifies under "Choose the Machines"
  in `plan-and-handle`. With no machine tool, the set is this machine alone.
  Words such as "only on X" narrow the set first, and go in the Start work
  line.
- **In the report,** compute the number from a read-only machine listing with
  those rules, as if the wake test will pass.
- **At launch,** `plan-and-handle` tests its wake and records its machines. If
  the recorded set differs from the report's, set the window to 3 × the
  recorded set and the brake to 2 × that window. Keep the cap at 3. Say so in
  the opening message, before any planner starts.
- **The owner's numbers win.** A window the owner gave isn't recomputed, and
  leaves the cap at 3 unless they change it too. The brake follows the window
  unless they gave a brake.
- **Write the cap into the request even with one machine,** so
  `plan-and-handle` holds it there.
- **Mid-run,** a dropped machine leaves the window alone. The cap keeps the
  remaining machines at 3 each.

**One batch at a time.** An earlier batch of this session can still launch when
it's unfinished, or when it ended with a planner's question open, or with a
unit queued, unknown, or waiting on the owner. No batch starts beside it, and
no held batch continues beside it. The owner's answer, or word that the unit
is finished or dropped, settles it. Units held at the review brake don't count.

When the review brake ends the batch, report "held: review queue at N". The
next standup can list the same units again, since a unit's plan doesn't occupy
it. A batch that lists them takes them over from the held one. When the owner
instead asks to continue the held batch, run the recheck in §run-steps on its
held units first, and leave out any that's no longer ready.

## §tuning-record

Each run that starts a batch records how the limit worked. Show the numbers in
the final report: the peak concurrency, the machine load at each launch where
the host reports it, and the review wait (from the `at` time in a PR's handoff
marker to its merge, or still waiting).

Then append one JSON line to `~/.standup/<owner>-<repo>/runs.jsonl` on the
machine that runs the standup, creating the directory if needed:

```json
{
  "date": "2026-11-28",
  "repo": "owner/name",
  "machines": ["studio", "laptop"],
  "window": 6,
  "cap": 3,
  "brake": 12,
  "peak": 5,
  "launches": [
    { "at": "2026-11-28T14:02Z", "machine": "studio", "load": "cpu 41%" },
    { "at": "2026-11-28T14:03Z", "machine": "laptop", "load": null }
  ],
  "prs": [{ "pr": 310, "handed_off": "2026-11-28T16:40Z", "merged": null }],
  "brake_counts": [
    { "at": "2026-11-28T14:02Z", "waiting": 4, "oldest_hours": 20.5 }
  ]
}
```

- **One line.** The example is spread out to read. Write it on one line, with a
  JSON encoder, and only these fields. No titles and no issue text.
- **Load:** The reading the host reported at that launch, as a short string,
  or `null` when it reports none. With one machine, read it at each launch too
  where the host reports it.
- **Sources:** The batch's state file, the `at` time in the handoff marker in
  the PR's body, and the PR's merge time, `null` until merged. When the marker
  has no usable `at` or is gone, use the state file's handoff time, or your own
  record's. When the owner ran it with no brake, keep the launch and handoff
  facts in the session's workspace yourself, and write `"brake": null` with no
  brake counts.
- **Append only.** Never edit, reorder, or remove a line. A batch the owner
  resumes after its end appends a second line for what it launched since.
- **Where it can't be written,** the final report alone carries the numbers.
  Say so in one line, and don't write them elsewhere.
