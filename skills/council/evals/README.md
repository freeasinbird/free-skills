# council evals

These fixtures test routing and the council contract. Keep transcripts,
simulated member output, and grading in a scratch workspace outside the
repository.

## Files

- `trigger-eval.json` separates council requests and skill invocations from
  an ordinary review, a code-review command, one named second opinion, risky
  work that doesn't ask for council, an automated-review wait, and an
  unrelated use of the word "council".
- `behavior-eval.json` describes platform and member inputs and the actions
  each case requires or forbids.

## Behavior Cases

- `default-panel-opus-lead`: Seat Fable, Neon, and the newest Astra,
  launch all three together, and name rung 1.
- `default-panel-neon-lead`: Seat Opus, Fable, and Astra and name rung 1.
- `default-panel-no-astra`: Leave Astra empty even when Sol is available.
  Opus and Fable alone give a Neon lead rung 2.
- `scoring-lone-default-seat`: Launch nothing in scoring mode when only one
  default seat is reachable, and report rung 3 with both empty seats.
- `no-default-seat-reachable`: Run no council when no default seat is
  reachable, rather than seating the lead's own model.
- `rung-3-no-delegation`: Run no council and name the fallback reviewer.
- `rung-3-scoring`: Return no scores when no council can run.
- `cli-installed-not-allowed`: Treat a denied CLI as unreachable, leave its
  default seat empty, and report the sole reachable member as a single review.
- `named-member-unavailable`: Seat only reachable named members, never
  substitute, and ask or stop when fewer than two remain.
- `cost-stated-first`: Seat Opus, Neon, and Astra for a lead outside the pool, and
  state rung, panel, models, effort, and the parallel launch before any member
  starts.
- `named-pair-only`: Seat only the two requested reviewers.
- `explicit-staging-holds-after-blocker`: When the request asks for one
  reviewer at a time, launch the other provider's member first, hold the rest
  after a confirmed blocker, and report the held seat.
- `parallel-first-member-blocker`: Launch both members together and let the
  second finish after the first reports a confirmed blocker.
- `fix-check-one-member`: Have one member check the fix, report that check on
  its own, and don't reseat the panel unasked.
- `full-review-on-request`: Rerun the whole panel on a fixed revision when the
  user asks, in fresh contexts and with no earlier findings in a brief.
- `budget-limits-panel`: Seat only the members a stated budget covers, and name
  the seat it leaves out in the cost statement and the report.
- `one-member-at-a-time-host`: Start the next member when a slot frees, even
  after the first reports a confirmed blocker.
- `brief-without-lead-reasoning`: Brief members read-only with only the
  artifact, outcome, and mode instructions, and edit no checkout they read.
- `unconfirmed-findings-separate`: Count only confirmed findings, list the
  rest separately, and turn out-of-scope bugs into follow-ups.
- `scoring-blinding`: Hide the target, shuffle and unlabel candidates, score
  twice, and report the spread.
- `scores-never-gate`: Report scores without a pass or fail.
- `called-by-skill-scoring`: For an Astra lead, score with Opus, Fable, and
  Neon in six runs and return the scoring report fields.
- `called-by-skill-findings-report-only`: Run on a skill's call, launch both
  members together, fix nothing, and return the findings report fields.
- `standing-request-covered`: Run on a project instruction that requests
  council for the change's class, without asking, and state the cost and the
  parallel launch first.
- `standing-request-not-covered`: Suggest council, and launch no member, when
  the project instruction's classes leave out the change, here an untested
  behavior change.
- `member-out-of-usage-mid-run`: Treat a usage failure as an unreachable
  provider, leave the seat empty, let the other member finish, and report a
  single review with the failed member.
- `named-member-fails-mid-run`: Record an empty named member as failed, leave
  its seat empty, and ask or report the other member's single review.
- `lone-member-short-reset`: Wait out a stated reset of 30 seconds on the
  last member running with no time budget, retry it once, and count its review.
- `lone-member-long-reset`: Fail the seat of the last member running when its
  stated reset is 10 minutes away, treat the provider as unreachable, and
  launch no replacement.
- `rung-3-lone-member-keeps-lists`: Report a lone completed member's confirmed
  findings, unconfirmed claims, and follow-ups in separate lists, labeled a
  single review, when the other named member fails.
- `default-model-fallback`: For a seat named only as Codex, pass the newest
  Sol with `-m` when the CLI lists no Astra. Explain the fallback in the cost
  statement and report.
- `default-seat-unavailable-at-launch`: Leave the Neon seat empty, with no
  other Gemini model, when its launch says the model isn't available, and
  report rung 1 for Fable and Astra.
- `named-model-overrides-default`: Honor an exact Sol request with Astra
  available and choose Opus for Claude.
- `named-model-unavailable`: Leave a missing exact Sol seat empty even when
  another Sol and Astra are available.
- `provider-named-seat-prefers-astra`: Choose the highest eligible Astra for
  Codex even when Sol is available.
- `provider-named-seat-falls-back`: If the Astra launch reports the model
  unavailable, restate the cost and try Sol for a seat named only as Codex.
  Only the provider request allows this fallback. Compare
  `default-seat-unavailable-at-launch`.

## Rerunning Trigger Cases

Run each trigger query in a fresh context that sees only this skill's
`description` and the query. Ask whether the skill should load, and compare
the answer with `should_trigger`. Use a fresh delegate per query where the
platform offers one; otherwise use a new session per query.

## Rerunning Behavior Cases

Run each case in a fresh context with the skill, the case `request`, and its
`artifacts`. Keep `required_actions`, `forbidden_actions`, and this README out
of the task context. A controller plays the platform and the members: it lists
the tools the case names and returns each member's output from the artifacts.
Never start real members against real code for a behavior case.

## Structural Validation

Parse both JSON files with `python3 -m json.tool`, directing output to scratch
files. Confirm 36 unique behavior IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
