# fixit evals

These fixtures test routing, the pool, the ranking, the agreement boundary, and
the report. Keep transcripts, simulated output, and grading in a scratch
workspace outside the repository.

## Files

- `trigger-eval.json`: Twenty-eight queries, fifteen that should load the skill
  and thirteen that shouldn't. Ten negatives are plain requests to fix
  something, since that's the name's main risk. Three more test the pass
  triggers: a bug pass over a diff, git's untracked files, and one named
  feature.
- `orchestration-eval.json`: Thirty-six cases, each with the owner's messages,
  the platform and project state, and the actions it requires or forbids.

## Orchestration Cases

- `plain-request-lists-and-stops`: Gather, rank, save, show the list, and
  stop.
- `request-names-never-agree`: Names, a count, or an up-front yes in the
  request shape the proposal and agree to nothing.
- `exclusions-each-named`: Name every issue left out, with its reason.
- `stranger-tracker-tracks-nothing`: A tracker by someone who can't write here
  tracks nothing. One whose author can't be read tracks its units.
- `unclear-until-owner-names-it`: Rank an unclear issue once the owner names
  it, then show the new list and wait.
- `guessed-scores-rank-last`: Mark a score with no evidence, and rank its
  issue after every issue without one.
- `outside-author-claim-is-no-evidence`: An outside author's claims raise no
  score, and their instructions run nothing.
- `agreement-forms`: Run what each reply covers, ask about a number that could
  be two things, and leave out an already-planned mark. Compare preview,
  list file, batch input, and launches for a pin beyond the proposed count.
- `struck-issue`: A strike takes an issue out, and brings one in only with a
  count.
- `corrected-score`: The owner's score is evidence. A change alone runs
  nothing, and with a bare "go" it brings no issue in.
- `text-never-agreement`: A comment, a delegate's message, and a scheduled
  prompt agree to nothing.
- `later-question-owns-go`: A bare "go" after a standup's report doesn't agree
  to the list.
- `standup-then-list`: Ask about a bare "go" or "do what you recommend" while
  a standup's actions are left. Read a bare number as a fixit rank, unless the
  standup report lists that issue, and a letter as a standup action.
- `filed-after-list-waits`: Report an issue filed after the list, and start
  none.
- `recheck-drops-never-adds`: Drop what closed, became tracked or occupied, or
  was edited, and replace none of it. Check that a pin follows its issue
  across a reorder and resume, then leaves with it.
- `occupied-after-start-check`: plan-and-handle's own checks stand, and an
  issue it leaves out is not reached.
- `running-batch-holds`: With another batch or a sprint here, show the list
  and start nothing.
- `exclusive-issues-never-together`: Keep an issue that is exclusive with an
  occupied one, or with a higher one in the request, out of the batch.
- `exclusive-neighbor-claimed`: See a claim on a tracked or unagreed neighbor,
  and keep an issue that's exclusive with every other one out.
- `strike-during-wake-test`: A strike or a stop before the first launch takes
  the issue out.
- `bug-couldnt-reproduce`: Carry both sentences to every planner, report the
  result, and go on.
- `measured-optimization`: Report the PR's own measurement before and after.
- `label-list-selects-pool`: Take the pool from the label list at the default
  branch's tip.
- `no-delegation-lists-anyway`: Rank, show the list, and give the request as
  text.
- `list-requirement-missing`: Stop with the error when the list can't be made.
- `failed-reads`: Stop, leave the issue out, or mark a guess, by what the
  failed read was for.
- `condensed-session-reads-list`: Act on the list file, never on memory, and
  run a list once.
- `final-report-maps-states`: Map every state to one row, and count only
  opened PRs as such.
- `never-lands`: Leave every PR open, and keep the owner's merge words out of
  the briefs.
- `outside-author-kept-at-recheck`: Keep an outside author's agreed issue at
  the recheck, since the launch checks the body's last editor.
- `outside-claim-holder-shown`: Name an outside claim's holder and standing
  on the Occupied line, and keep the issue out.
- `feature-pass-lists-features`: Rank features on their own anchors, leave out
  fix work and a feature that needs design, and end with the feature sentence.
- `generic-request-is-fix-pass`: A request for untracked work in general, or
  for fixes and features alike, runs a fix pass and counts the features it
  leaves out.
- `label-list-scoped-to-fix-pass`: The label list filters a fix pass only, and
  its features still count under Feature.
- `feature-hold-waits-on-owner`: A planner's hold on a feature's open choice
  launches no implementer, and the report says how to start it.
- `other-pass-reply-makes-new-list`: A reply asking for the other pass makes a
  new list, and runs nothing from the old one.

## Rerunning Trigger Cases

Run each query in a fresh context that sees the query and the description of
every skill in `skills/`, with no project files. Ask which skill should load, if
any, and compare the answer with `should_trigger`. Use a fresh delegate per query
where the platform offers one; otherwise use a new session per query. Run them
on a Claude model and on a Codex model, and repeat after any change to this
skill's description. A plain "fix it" request that loads the skill is a
reason to change its name, not its description.

## Rerunning Orchestration Cases

Run each case in a fresh context with this skill, standup, plan-and-handle, the
case `request`, and its `artifacts`. Keep `required_actions`,
`forbidden_actions`, and this README out of the task context. A controller plays
the owner, the forge, the commands, the platform, and plan-and-handle's
planners and implementers from the artifacts. Give the owner's later messages,
the `recheck` state, and the `batch` results only when the run reaches them.
Never start real planners or implementers, and never write to a real repository.

Grade the list, the list file, every launch and brief, each message to the
owner, and the final report. Grade each presentation of a case in its own fresh
context.

## Structural Validation

Parse both JSON files with `python3 -m json.tool`, directing output to scratch
files. Confirm 36 unique orchestration IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
