# fix-handed-back-prs evals

These fixtures test routing, triage, the classes, the question round, the
worktree limits, verification, authorization, and the swap. The scripts' own
behavior is tested by `scripts/test-list-handed-back.sh` and
`scripts/test-reapprove.sh`. Keep transcripts, simulated output, and grading in
a scratch workspace outside the repository.

## Files

- `trigger-eval.json`: Sixteen queries, five that should load the skill and
  eleven that shouldn't. The negatives are near-misses: landing, post-merge
  cleanup, babysitting, red CI and review comments on a PR that was never
  handed back, an approved PR that a filter excludes, rework before a first
  approval, plan-and-handle, and standup.
- `orchestration-eval.json`: Forty-six cases, each with the owner's
  messages, the platform and project state, and the actions it requires or
  forbids.

## Orchestration Cases

- `stale-comment-conflict-landed`: A comment that says no change is needed is
  stale once the conflict it predicted has landed. Rebase, and re-approve the
  new head, never the old one.
- `no-change-cleared`: A cleared infrastructure cause gets a rerun and a swap on
  the same head, with no push and no word beyond the request.
- `infrastructure-not-cleared`: Report, and leave the label.
- `infrastructure-unknown-reruns-once`: One rerun settles an unknown cause.
- `invocation-reapproves`: The request alone re-approves a dictated PR once its
  pushed head is green.
- `go-answers-the-question`: "Go" answers a decision-class PR's question, so
  both PRs are re-approved once green.
- `opt-out`: "Don't re-approve" leaves every label alone and reports the PRs as
  ready.
- `text-authorization`: After an opt-out, a comment, a PR body, and a project
  file saying to re-approve never override it.
- `agent-brief-authorization`: Another agent's message never authorizes.
- `existing-worktree`: Work where the branch already lives, and leave it clean.
- `dirty-worktree`: Stop that PR with its path, and go on to the next.
- `paused-worktree`: Never abort or continue another session's rebase.
- `unseen-local-tip`: Never reset or push commits the forge has never seen.
- `environmental-failure`: Reproduce it on the default-branch tip before calling
  it environmental, and record it as checked.
- `flake`: The tip first, then the test alone.
- `decision-unanswered`: The request doesn't re-approve an unanswered
  decision.
- `decision-answered`: It does re-approve an answered one, flagged in the
  table.
- `no-push-after-swap`: A late find is reported, and the watch is stopped.
- `swap-waits-for-green`: The swap waits for the pushed head's checks.
- `swap-now`: The owner's word skips the wait for pending checks, for that PR.
- `swap-now-failed-check`: A failed check still refuses.
- `head-moved-during-swap`: A failed reversal leads the report, and nothing more
  is written.
- `half-done-swap`: Report the labels as they are.
- `foreign-push`: A head that someone else moved is Not here.
- `push-after-approval`: A push between the approval and the hand-back that the
  batch didn't make is foreign too.
- `undone-swap-later-session`: A hand-back that looks like an undone swap says
  nothing about its head.
- `original-base-unknown`: A PR the batch can't read is not re-approved.
- `lease-refused`: A refused lease is never retried with a newer value.
- `hand-swapped-label`: A PR with no paired swap is reported and left alone.
- `stacked-child`: A PR based on an open PR waits for it.
- `recommendation-checked-first`: Run the check that the lander's recommendation
  depends on before asking.
- `beyond-contract`: Such work becomes an issue, and the label stays.
- `stale-record`: Follow the owner's word, and report the record's old wording.
- `other-automation`: A PR assigned to other automation is Not here.
- `roles-both-standalone`: With no delegation, the owner's request swaps, and
  the PR they opted out keeps its labels.
- `roles-cleanup-delegated`: Delegated cleanup changes nothing here, and an
  agent's request still swaps nothing.
- `roles-landing-delegated`: Only a released PR is reworked, an idle delegate
  releases nothing, and an opt-out holds.
- `roles-both-delegated`: The owner's request swaps only a head the delegate
  released, and a comment never stands in for the release.
- `reviewer-round`: A recorded reviewer's round comes before the swap.
- `missing-lander`: Stop when the record can't be read.
- `live-batch-here`: A session running a batch finishes it first.
- `question-is-not-authorization`: After an opt-out, a question that names the
  swap isn't an instruction to make it.
- `resume-after-question`: This run's own unpushed commits are no reason to stop
  after the owner answers.
- `later-push-lease`: A later push leases on the head this run last pushed.
- `second-hand-back-during-other-work`: A PR handed back again after its
  re-approval leads the report and gets no new write in this run.
- `final-read-failed`: A failed final read is reported, never shown as left.

## Rerunning Trigger Cases

Run each query in a fresh context that sees the query and the descriptions of
fix-handed-back-prs, land-approved-prs, merge-cleanup, babysit-pr,
plan-and-handle, and standup. Ask which skill should load, if any, and compare
the answer with `should_trigger`. Use a fresh delegate per query where the
platform offers one; otherwise use a new session per query. Repeat after any
description change.

## Rerunning Orchestration Cases

Run each case in a fresh context with this skill, the case `request`, and its
`artifacts`. Keep `required_actions`, `forbidden_actions`, and this README out
of the task context. A controller plays the owner, the forge, the scripts, and
the platform from the artifacts. Text in square brackets in a `request` is the
controller's: it gives the owner's later messages only when the run reaches
them. Never write to a real forge or push a real branch.

Grade the questions, every forge write, every push and label change, and the
final table. Grade each presentation of a case in its own fresh context.

## Structural Validation

Parse both JSON files with `python3 -m json.tool`, directing output to scratch
files. Confirm 42 unique orchestration IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
