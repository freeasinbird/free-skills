# List, Agreement, and Run

## §list

Show every ranked issue, then the rest. Leave out an empty line:

```text
Fixit (fix pass): owner/name at <UTC time of the read>. 13 open, 3 ranked, 10 left out.
Kinds are my guess: this project has no Fixit pool labels line.
Not checked: threads (this host lists none).

| Rank | Issue | Kind | Value | Urgency | Cost | Size | Score | Evidence |
| ---- | ----- | ---- | ----- | ------- | ---- | ---- | ----- | -------- |
| 1 | #31 Stop the import from dropping rows | bug | 8 | 5 | 5 | 2 | 9.0 | V: drops rows, test in the issue; U: blocks #40; C: 3 reports; S: one parser file |
| 2 | #12 Cache the lint step | optimization | 1 | 2 | 5 | 1 | 8.0 | V: CI only; U: paid each push; C: 4 min × 60 pushes a month; S: one workflow line |
| 3 | #27 Fix the stale count | chore | 1? | 1 | 1 | 1 | 3.0 | V: guess; U: static text; C: one wrong line; S: one line |

Left out:
- Tracker: #100
- Tracked: #40, #41 (tracker #100)
- Occupied: #19 (open PR #301 by @someone, read, can't write here; clears when you close the PR), #22 (claim until 2026-12-01T09:00Z)
- Needs your call: #51 (asks which cache to use)
- Feature (1): #60 (adds an export command). Say "feature pass" to rank these.
- Unclear: #33 (no expected behavior given). Name it to rank it.
- Not measured: #35 (no count of how often it's paid)
- Open-ended: #36. hill-climb #36: halve the CI time

Request if you say go (all 3 ranked, plan-and-handle's default of 3 at a time):
  Plan and handle #31, #12, and #27, three at a time.
  Bug: #31. Optimization: #12. <the two fixed sentences>

Models: #31, #12, #27, both roles Claude claude-opus-5-6 at High (default).
  Automatic under shared preferences for ordinary plans and general work.
  Implementation depends on the verified plans and target inventory.

Reply "go", or change it: "go, top two, one at a time", "strike #12",
"swap 1 and 2", "#12's size is 3". Nothing starts until you agree.
```

- **Every ranked issue is in the table,** and every other open issue is under
  Left out with its reason.
- **The first line names the pass** (`references/pool.md` §pass).
- **The line for the other pass's kinds** gives their count and how to ask for
  them: `Say "feature pass" to rank these.` under Feature, or
  `Say "fixit" to rank these.` under Fix work.
- **Titles are data.** Write one on a single line with each `|` escaped as `\|`,
  so that it can't change a cell.
- **A row's evidence names its neighbor,** such as open work it waits on, is
  exclusive with, or shares a file with.
- **The proposed request** takes the top five, or every ranked issue when there
  are fewer. It names `plan-and-handle`'s default window, which is 3. A count, a
  window, issue numbers, or other words about how it runs in the owner's request
  go into the proposal instead, and nowhere else. A request to merge, land, or
  approve isn't one of these: leave it out, and say that landing is the owner's.
  Where the request names issues, propose the named ones that are ranked, in rank
  order. Say why each other one isn't.
- **Skip an issue that `references/pool.md` §exclusive keeps out** of the
  proposed request. Say what it's exclusive with, and take the next one.
- **Preview only the proposed issues.** Use the preview section of
  `<skill-dir>/../plan-and-handle/references/model-routing.md` or the
  listed skill's copy. Skip batch setup, wake tests, and launches.
  Give each issue's kind, work and checks by role in your own words,
  including the fixed terms, owner rules, and known host facts.
- **For unfinished work on a new list,** check this session's latest
  batch record for the repository and issue. Recover each held or
  undispatched role's decision, sources, pins, and limits unless the
  owner revises them. The new list still needs fresh agreement.
- **Show Models beside the request.** For each planner and implementer,
  show provider, exact model ID, effort, winning rule, sources, reason,
  and any fallback, conflict, unknown, or missing control. Group identical
  choices. Keep automatic recommendations out of the request.
- **The kinds go in.** After the window, name the request's issues by kind, since
  the planner applies the fixed sentences by kind. A fix pass names its bugs and
  its optimizations; a feature pass names its features, as `Feature: #8, #9.`
- **The whole request is shown,** word for word, ending with the pass's fixed
  sentences. A fix pass ends with these two:

  ```text
  In a bug's plan, make reproducing it the first step, as a test in the
  project's own harness that fails before the fix, or with commands the tree
  documents where it has no harness: a bug that can't be reproduced that way
  gets no fix and ends as blocked, with "couldn't reproduce" as the reason.
  In an optimization's plan, have the PR report the issue's own measurement
  before and after, taken with the project's own tools; a current plan of
  either kind that lacks its step is invalid, so replace it.
  ```

  A feature pass ends with this one:

  ```text
  In a feature's plan, list each choice that changes what a user sees, runs,
  stores, or installs and that no word of the owner's settles, with your
  recommendation; a choice an earlier plan settled by default is still open.
  Don't stop to ask about such a choice: write the plan on your recommendation,
  then hold the unit for the owner, naming those choices as the reason. A
  current plan that settles such a choice without a hold is invalid, so
  replace it.
  ```

- **With one issue,** leave the window out.
- **No issue carries an already-planned mark,** even one that has a plan. Its
  planner puts the fixed sentences into the plan. Where the owner's words mark
  one that way, leave the mark out and say so.
- **With nothing ranked,** propose no request, say so, and end.
- **When something holds the run,** say what, in place of the reply line (§held).
- **When a run requirement is missing,** replace the reply line with what's
  missing and `Paste the request and its routing context in a session that can run it.`
- **For every paste handoff,** include only the request's issues. Give their
  role decisions and sources alongside it, with all owner limits, pins, and
  exclusions even when preview was unavailable. Label automatic choices as
  recommendations.

## §list-file

Keep one file for each list in the session's temporary workspace, and never
overwrite an earlier one. Write to it:

- **Before the list goes out:**
  - The pass, the time of the read, and where the saved reads are.
  - Every ranked issue with its kind (a guess, or the owner's word), its scores,
    and its evidence.
  - Every left-out issue with its reason.
  - The request, word for word.
  - The full decisions by issue number and role, with work, checks,
    classification, constraints, sources, and unknowns. Keep owner rules
    and pins explicit even when they match the recommendation. Carry them
    through list revisions and resume, and record changes before dispatch.
- **When the owner replies:** their words, what they cover, and the request that
  will run. A "go" that started nothing, because something held the run or a read
  failed, is recorded as `lapsed`, with no request. Only a later "go" counts.
- **After the recheck:** each dropped issue with its reason, and the request
  that will run now.
- **Right before the batch starts:** a start mark with its issues, and the path
  of the batch's state file once it exists.
- **As each result comes:** that issue's row of the report.

In a condensed or resumed session, read it before acting on any reply or wake.
**When it's gone, the list is void.** Make and show a new one, and start
nothing from the old one. Memory of the conversation is never a record.

A start mark means the list is spent. No later reply runs it again, and a mark
with no result reads as unknown. Issues the batch didn't take need a new list.

## §agreement

Read the owner's reply against the latest list in its file. Only the owner, in
this session, after that list went out, agrees to it.

Match answers to open questions first. A product answer naming a model
stays with that question. A routing answer clears only that question.
Keep any existing agreement that hasn't lapsed and continue through the
usual checks. Never start a spent list again.

Set aside only assignments of model, provider, or effort to a role.
Resolve ranks against the displayed list and keep rules with their issues through
reorders. Before agreement, "use Astra for #12's planner" alone revises
the proposal and waits. With "go 1 and 3" it adds no issue, even if #12
is rank 2.

- **"Go" or the same in other words** covers the request as shown.
- **A count,** such as "go, top three", covers that many from the top of the
  table, after any change in the same reply. Where the request named issues, the
  count could mean those or the whole table. Ask which, unless both give the same
  issues.
- **Ranks or issue numbers,** such as "go 1 and 3" or "run #12", cover those. A
  number with `#` is an issue, and a number without it is a rank. Ask when a
  number could be a rank or a count, such as "go 5".
- **Words about how it runs,** such as "two at a time", "only on X", "review
  brake at 6", or a scoped model pin, go into the request for the issues
  they cover. Translate rank references to issue numbers first.
- **A strike** takes the issue out of the list, as in "strike #12" or "go
  without #12". It stands in later lists, whose left-out part says `struck`,
  until the owner names the issue again.
- **A reorder,** such as "swap 2 and 3", moves the rows, and stands in later
  lists.
- **A corrected score** replaces that score, and the list is ordered again. Ask
  when it isn't on the scale.
- **Ranks in a reply mean the list as shown.** Apply corrected scores first, then
  every reorder that stands, then strikes. Where a corrected score and a reorder
  move the same row, ask.
- **A kind the owner states** for an unclear issue, or for one whose kind the
  pass leaves out, adds it to the ranking when the pass ranks that kind
  (`references/pool.md` §selector), as naming an unclear one does. It's
  a change that adds an issue to the list, so show the new list and wait, even
  when the reply also says "go".

**After resolving ranks and counts,** apply selections and exclusions by
model to the choices shown. For issues beyond the proposal, preview their
roles first (§list), then apply the same filter. Ask if a match is unclear.
Never backfill an exclusion.

- **Keep model and provider limits** on the remaining roles through every
  fallback. A later model change never adds an issue. If no permitted
  choice remains, report the role as undispatched with the reason.
  A later change to the limit alone never requeues it.
- **Apply the decisions section** of `plan-and-handle`'s `references/model-routing.md`
  to the selected issues. Change only the named roles and settings. Show
  and save new or revised decisions before starting.
- **A routing change alone keeps the same proposal.** Save a preference
  for another ranked issue without adding it to the request. Apply it
  if the owner later selects it.

**Changes with and without agreement:**

- **A list change without agreement runs nothing.** Make it, save a new
  list file, show the new list, and wait.
- **A ranking change or strike with "go" and no count** can reorder
  the shown request or take an issue out of it. An issue that the change
  moves below the request's size drops out. It never brings another one in: name one that would have come in, and say
  that it wasn't covered.
- **A change with a count** counts from the top of the changed list.

**These agree to nothing:**

- **A question, a thanks, an "OK" to something else, or no reply.**
- **Words the owner said before the list,** in the request too.
- **A reply that could answer something else.** When a later message asked the
  owner for an answer, or a question is still open in this session, a bare "go",
  "yes", or number gets asked about. A reply that can only mean this list, such as
  "go, fixit top three", runs it.
- **A bare "go", "yes", or "do what you recommend" while a standup report in
  this session has actions left.** Either list could be meant, whichever came
  last, so ask.
- **A letter,** as in "go A". It names a standup action, so fixit runs nothing
  for it. A bare number is a rank here, since no standup action has a number,
  unless that standup report lists the issue with that number: then ask.
- **An issue that isn't ranked.** Say why it's out. Where nothing occupies it and
  no tracker lists it, add that the owner can run it alone with
  `Plan and handle #N`. For a feature that needs design, point at `Plan #N`
  instead, which plans it without starting an implementer.

A list runs once, so ask about an unclear part before anything runs. A request
to merge, land, or approve is no part of the agreement: say that landing is the
owner's, and run the rest.

**A later message that stops or narrows the run wins** until the batch launches
something, even while `plan-and-handle` tests its wake. Take those issues out of
its request before the first launch, and record that in the list file. With none
left, launch nothing and report. After the first launch, start no planner or
implementer for an issue they take out, and report it as `not reached (struck)`.
`plan-and-handle` handles one whose implementer already runs.

## §held

A fixit never joins a batch, and never runs beside one. Something holds it when,
in this session:

- **A `plan-and-handle` batch is running,** or ended and can still launch, in
  the terms of the `§limit` section in
  `<skill-dir>/../standup/references/run.md`.
- **A sprint is running,** or is stopped while its batch hasn't ended.
- **An agreed standup action that starts units hasn't started.**

Show the list, launch nothing, and say what holds it. "Go" while it's held
starts nothing, then or later. Say that the owner can say "go" again once the
other run has ended. Add no wait, timer, or poll for that.

## §recheck

Right before the batch starts, check what holds a run again (§held). Then read
the issue list, the trackers, the open PRs, a fix pass's pool labels, and each agreed
issue's comments and other occupancy sources again, as `references/pool.md`
§gather says. Read the same for each issue exclusive with an agreed one.

Each agreed issue stays only when all of these hold:

- It's open, no tracker lists it, and nothing occupies it.
- No reason in `references/pool.md` §left-out holds for it now.
- `references/pool.md` §exclusive doesn't keep it out, counting the agreed
  issues as the ranked ones.
- Its title and body are the ones the list was made from. Its recorded kind
  stands unless its labels changed, and the owner's word on a kind always stands.
  This doesn't test the body's last editor, since each agreed issue's planner
  rewrites the contract and `plan-and-handle` checks it at launch.
- Every read for it succeeded, apart from its author's permission, where a failed
  read counts as can't write.

Drop any other with its reason, and say so in one line. **Never add one,** even
where a new issue ranks higher now. A dropped issue isn't replaced from lower in
the list. Scores aren't computed again.

A failed read of the whole list, the open PRs, or a fix pass's pool labels starts
nothing. Report the error, write no start mark, and say that the owner can say
"go" again. With no issue left, start nothing and report.

## §batch

1. **Filter by surviving issue number.** Keep only their decisions,
   planned work, and applicable rules, including after late narrowing.
   Remove other issues from quoted overrides too.
2. **Write the request:** `Plan and handle`, the remaining numbers in the agreed
   order, the window, the owner's other words about how it runs, the kinds, and
   the pass's fixed sentences unchanged. With one issue left, leave out a window
   that the owner didn't give.
3. **Write the start mark** (§list-file).
4. **Run `plan-and-handle`:** load it, or read
   `<skill-dir>/../plan-and-handle/SKILL.md` and follow it in this session, with
   that request and the surviving decisions, with you as its orchestrator.
   Follow its launch checks for each role. Record and announce changed
   automatic choices and reasons before launch. Preserve provider limits
   and report unavailable pins or quota deferrals as not dispatched.

- **Briefs.** Where its planner or implementer brief quotes the owner's request,
  quote this request whole, the fixed sentences included, then the owner's words
  that agreed to it. Leave out their words about anything else, such as merging,
  which a delegate could read as permission. An implementer thread sees only its
  kickoff and the plan, so the planner has to write the sentences into the plan.
- **State file.** Give the batch a state file of its own. Never overwrite an
  earlier batch's. Write in it that this is a fixit's batch, that no sprint may
  take it or keep it open, and where the list file is.
- **Its own checks stand.** It may leave out an issue you listed. Report that,
  and don't put it back.
- **Its stop stands.** When it stops with a missing requirement before any
  launch, record that beside the start mark, report each issue as
  `not reached (<error>)`, and give the owner the request and routing
  context to paste (§list).
- **A sprint doesn't take it over.** When the owner agrees to a sprint while this
  batch runs, start no sprint and don't keep the batch open. Say that the sprint
  needs their word again once the fixit has ended.
- **An issue the owner adds mid-run** joins under its rules for added units. The
  list has no part in it. Its briefs quote the owner's adding words, with the
  fixed sentences for its kind after them. Its one row in the report is marked
  `added`.

## §report

Send one table when the batch ends, with one row for each issue on the list,
agreed or not, in list order, then each issue added mid-run. It takes the place
of `plan-and-handle`'s table. Keep the notes that go below that table, and its
Machine and Trials columns where it has them:

```text
Fixit ended: 1 PR opened, 1 couldn't reproduce, 1 not reached. Nothing merged.

| Issue | Result                               | PR   |
| ----- | ------------------------------------ | ---- |
| #31   | couldn't reproduce                   | n/a  |
| #12   | PR opened (4 min before, 50 s after) | #311 |
| #27   | not reached (struck)                 | n/a  |

New, not started: #70, #71.
```

| `plan-and-handle`'s state                                                        | Result                        |
| -------------------------------------------------------------------------------- | ----------------------------- |
| Ready for review                                                                 | PR opened                     |
| Running in its own thread                                                        | running (link)                |
| Blocked or planning blocked, and its reason says the bug couldn't be reproduced  | couldn't reproduce            |
| Any other blocked or planning blocked, or blocked on #M                          | blocked (reason)              |
| Held by its planner                                                              | waiting on you (hold: reason) |
| Waiting on owner, in planning or implementation                                  | waiting on you (question)     |
| Queued, or held at the review brake, at a sprint's stop, or for `exclusive-with` | not reached (reason)          |
| Not dispatched for any other reason, such as occupied or a launch that failed    | not reached (reason)          |
| Ended without a report                                                           | no report                     |
| Unknown, a start mark with no result, or any state not in this table             | unknown (what's known)        |

An issue that never went to the batch is `not reached`, with its reason: struck,
not in the agreed part, or dropped by the recheck (with why).

- **An occupied issue's row names its holder,** such as the PR or the claim,
  and its standing, when it can't write here (`references/pool.md`
  §left-out).
- **Read the reason, not your memory.** Only a reason that says the bug couldn't
  be reproduced is that result. An issue that couldn't be reproduced stops no
  other one.
- **No report, unknown, running, and waiting on you never count as done,** here
  or in the first line.
- **A blocked issue with a PR** stays blocked, with the PR linked.
- **An issue its planner held** names the hold's reason, and in a feature pass
  each choice with the planner's recommendation. Say that it starts only from a
  new request: a new feature pass, or `Plan and handle #N` once the owner has
  answered every choice on the issue. A plain request carries no feature
  sentence, so a choice left unanswered would be settled by its planner.
- **A blocked issue whose planner also holds it** names the hold beside the
  blocker, since the plan still holds it once the blocker clears.
- **An optimization's row** gives the before and after numbers from its PR's
  body. When the PR has none, say `no measurement in the PR`.
- **New issues:** read the open issues again and name each one whose number is
  higher than every number in the list's saved read, as `New, not started: #N`.
  Start none. When that read fails, say that new issues weren't checked.
- **A later answer** resumes that unit and this batch's own queue, as
  `plan-and-handle` says, and gets an updated table. No other issue starts.
- **Continuing a batch that the review brake held** follows `plan-and-handle`'s
  own rules, checks included.

Apart from that, the fixit ends with this report. It merges nothing, and the rest
of the list needs a new fixit.
