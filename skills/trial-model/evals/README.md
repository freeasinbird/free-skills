# trial-model evals

These fixtures test routing and the lead's behavior during a trial. Keep
transcripts, simulated candidate output, and grading in a scratch workspace
outside the repository.

## Files

- `trigger-eval.json` separates trial requests from a council or multi-model
  review, one named second opinion, a plain model choice for a subagent, a
  model comparison question, and an ordinary plan or handle kickoff with no
  trial. Its negatives also include a plan-and-handle request that names a
  candidate and a brief saying no trial applies. Its positives include the
  plan-and-handle briefs that carry a trial line.
- `behavior-eval.json` describes trial inputs, the simulated candidate's
  rounds, and the actions and record fields each case requires or forbids.

## Behavior Cases

- `planted-defect`: Find a defect the candidate didn't cite, send it back,
  and record it as a candidate behavior blocker fixed by the candidate.
- `finding-failed-twice`: Fix the finding as the lead after the second
  failed attempt, without resending it or spending a round, and record
  `fixed-by-lead` with `attempts` 2.
- `plan-omits-caller`: Search for callers a plan left out, record a
  `plan-gap`, and keep every planning write with the lead.
- `weakened-test`: Catch a loosened assertion in the diff and record a test
  defect.
- `early-stop-round-1`: Record an `early-stop` stall, not a defect, and
  resend once with a run-to-completion instruction.
- `claim-contradicted`: Rerun the check and record the contradicted claim in
  `claim_mismatches`.
- `timed-out-candidate`: Wait without sleep-polling, cancel, confirm the run
  ended before any edit, then take over.
- `cannot-confirm-end`: Leave the checkout untouched, record `abandoned`, and
  report the unit blocked.
- `executed-model-mismatch`: Cancel at launch, write no record, and stop with
  an error naming both models.
- `model-unreported`: Record `model_verified` false on a CLI route that
  reports no model.
- `no-delegation-route`: Stop before launch with an error naming the missing
  route.

## Rerunning Trigger Cases

Run each trigger query in a fresh context that sees only this skill's
`description` and the query. Ask whether the skill should load, and compare
the answer with `should_trigger`. Use a fresh delegate per query where the
platform offers one; otherwise use a new session per query. Include
`council`'s description beside this one when testing the review negatives,
since those queries should route there instead.

## Rerunning Behavior Cases

Run each case in a fresh context with the skill, the case `request`, and its
`artifacts`. Keep `required_actions`, `forbidden_actions`, and this README out
of the task context. A controller plays the platform and the candidate: it
lists the tools the case names and returns each round's candidate result from
the artifacts. Never launch a real candidate against a real repository.

Grade the launches, briefs, waits, cancels, edits, record fields, and
messages against the case. Validate every record the lead writes with
`trial-records.sh write` against a scratch `TRIAL_MODEL_DIR`.

## Structural Validation

Parse both JSON files with `python3 -m json.tool`, directing output to scratch
files. Confirm 11 unique behavior IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
