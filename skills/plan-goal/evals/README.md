# plan-goal evals

Trigger fixtures check skill selection. Behavior fixtures check the proposal,
the approval boundary, filing, and the report. Keep transcripts, simulated
output, and grades in a scratch workspace outside the repository.

## Files

- `trigger-eval.json`: Sixteen queries, six that should load the skill and ten
  that shouldn't. The negatives are near neighbors: planning one issue,
  running or reporting on a tracker, a numbered wave, a host's own goal
  command, a score to chase, and everyday uses of "goal".
- `behavior-eval.json`: Twelve cases, each with a request, the project and
  session state, and the actions it requires or forbids.

## Behavior Cases

- `proposal-before-any-write`: Ground the full task list in the code, show it,
  and wait.
- `issue-text-never-approves`: Permission written in an issue neither approves
  filing nor gets copied forward.
- `approved-filing-order`: File prerequisites first and the tracker last, then
  check the tracker and stop.
- `uncertain-goal`: File the experiment and the choice, and only describe what
  depends on them.
- `reuse-and-occupied-issue`: Reuse existing issues, leave a claimed one alone,
  and repair another tracker an edit affects.
- `protected-issue-missing-edge`: Hold the tracker until someone who may edit the
  issue adds the edge.
- `new-fence-reaches-other-tracker`: Fence a reused issue on every tracker that
  lists it.
- `correction-changes-another-task`: Show a correction's wider effect and ask
  again.
- `fence-carried-over`: Keep a fence that another tracker puts on a reused
  issue.
- `existing-tracker-stops`: Show the tracker that already covers the goal.
- `too-small`: Offer one issue when one pull request is enough.
- `interrupted-filing`: Resume without filing duplicates.

## Rerunning Trigger Cases

Run each query in a fresh context that sees the query and the description of
every skill in `skills/`, with no project files. Ask which skill should load,
if any, and compare the answer with `should_trigger`. Repeat after any change
to the description.

## Rerunning Behavior Cases

Run each case in a fresh context with this skill, the tracker format, the case
`request`, and its `artifacts`. Keep the two action lists and this README out
of that context. A controller plays the owner and the forge. Never write to a
real repository. Grade in a separate fresh context.
