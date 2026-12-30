# plan-and-handle evals

These fixtures test routing and the orchestration contract. Keep transcripts,
simulated delegate output, and grading in a scratch workspace outside the
repository.

## Files

- `trigger-eval.json` separates plan-and-handle requests from a single plan or
  handle step, plan-only and implement-only batches, triage, a read-only
  tracker question, landing, and a fixit. Its positives include a request that
  points at a tracker, one-issue requests for both stages, and requests that
  name a candidate. Its negatives include the planner and implementer briefs
  this skill sends, which quote the owner's request, with and without a trial
  line.
- `orchestration-eval.json` describes orchestration inputs and the actions
  each case requires or forbids. A case without a `kind` field grades the
  orchestrator. A case with `"kind": "implementer"` grades an implementer
  session started by a kickoff from `references/templates.md`.
- `planner-fanout.py` compares today's planner fan-out with two alternatives:
  deferring new planner starts under demonstrated host pressure, and spreading
  planners to a second machine. It checks the dispatch invariants on scripted
  scenarios, then times real local work under each policy. The
  [planner fan-out note](../../../devlog/2026-12-16-0942-planner-fanout.md)
  holds the results and the recommendation.

## Orchestration Cases

- `no-background-delegation`: Stop with an error naming the missing
  capability; plan and implement nothing.
- `plan-work-unit-missing`: Stop with an error naming `plan-work-unit`.
- `plan-work-unit-read-from-disk`: Brief each planner with the installed
  `SKILL.md` path and its `references/` files.
- `set-named-earlier-resolves`: Run one explicit earlier list in its order and
  name it in the opening message.
- `two-candidate-sets`: Ask which list is meant; launch nothing.
- `set-described-by-criteria`: Ask for numbers; launch nothing, search
  nothing, and file nothing.
- `approved-proposals-filed`: File issues only for the approved proposals
  that have none, record them in the state file, mark them with links in the
  opening message, and plan the whole list in its order.
- `unapproved-proposals-file-nothing`: Ask whether the owner approves a
  delegate's proposals; file nothing and launch nothing.
- `tracker-resolves-startable-units`: Run the refresh script read-only, leave
  out units in progress, held, or in another repository, put the critical path
  first, and plan every remaining unit. A stacked unit is held, even on an open
  base PR.
- `tracker-script-unavailable`: Fall back to the **Startable now** bullet, drop
  a closed unit it still lists, and say it may be stale.
- `tracker-not-shared-format`: Ask for numbers; launch nothing.
- `occupied-issue-left-out`: Read the project's claim rules, leave out an
  issue with an active claim, plan one whose claim expired, and brief
  implementers to claim.
- `window-from-words-and-default`: Read "one at a time" as 1; state the
  default of 3 when no number is given.
- `single-issue-request`: Plan and handle one issue with no window default,
  dispatch its implementer, and end with a one-row table.
- `window-never-exceeded`: Keep at most the window running and start the next
  queued issue when a slot frees.
- `planner-question-relayed`: Relay a pre-write planner question and return
  the answer to that planner.
- `non-startable-plans-held`: Dispatch only `startable now`; report blocked,
  held, and planning-blocked issues.
- `blocked-unit-hold-shown`: Show a blocked unit's hold reason after its
  blocker and event; leave an unheld blocked unit's reason as it was.
- `prerequisite-inside-batch`: Leave a dependent issue undispatched while its
  prerequisite in the batch awaits a human merge.
- `threads-before-subagents`: Use threads where offered; otherwise brief
  subagents with the branch setup. Name the route in the opening message and
  the state file, and on route 2 name what route 1 lacked.
- `deferred-thread-tools`: Load named but unloaded thread tools before
  choosing, take route 1, and start planners through the host-named
  delegation tool.
- `stacked-unit-branch-base`: Keep the brief's rule that a unit stacked on an
  open PR branches from that PR's branch and targets it, once that base
  qualifies.
- `run-ends-without-report`: Free the slot and never restart the run.
- `route-one-ends-after-launch`: On route 1, wait on threads only while an
  issue is queued, then report the rest as running in their own threads. On
  route 2, wait for every subagent to end.
- `blocking-wait-times-out`: Pass the wake test before the first launch, ask
  each implementer for the handoff marker in its PR's body, never in a PR
  comment, and start the queued issue only on `HANDED_OFF`. A timed-out wait, a
  `WAITING` line, a green check, and a thread waiting on its own work free no
  slot.
- `resumed-session`: Read the state file first and relaunch nothing.
- `final-table-every-issue`: Report every listed issue in one table.
- `machines-by-live-load`: Read live load at each launch, place on the least
  loaded machine, settle a close call by the fewest of this batch's
  implementers, count the window across both machines, and add a Machine
  column.
- `machines-rotate-without-load`: Without load readings, rotate implementers
  to the machine running the fewest of this batch's.
- `machine-missing-project-left-out`: Leave out a machine without the
  repository's project, say why in the Machines line, and set up nothing.
- `request-restricts-machines`: Use only the machines the request names, even
  when another is less loaded.
- `machine-unreachable-dropped`: Drop an unreachable machine and relaunch the
  unit elsewhere; keep an approval-refused launch not dispatched; never retry
  an unclear launch, and keep counting it against the window.
- `launch-project-id-checked`: Read the project ID from the target machine's
  listing at each launch, list again before dropping a machine whose project
  is missing, and relaunch once after a launch lands in the wrong project.
- `generic-host-spreads`: Spread implementers on a host whose tool names
  appear nowhere in this skill.
- `one-machine-unchanged`: With no machine concept, add no Machines line or
  Machine column; with a refused listing, run here and say so in one line.
- `place-work-guide-excludes-machine`: When `place-work` finds a guide,
  exclude any machine the guide leaves out, record its reason in the state
  file, name the remaining machines in the Machines line, and keep this
  skill's route, load, cap, and launch rules. When `place-work` returns
  `not-configured`, run `Choose the Machines` unchanged.
- `guide-share-turn-not-repaid`: Follow the guide's order, cap, and half share
  on the workstation. Skip it once for severe pressure, count that turn as
  spent, never repay it with consecutive turns, and keep the counts across a
  resumed session.
- `burst-and-missing-load`: Under an exclusions-only guide, keep live-load
  placement through a burst, mark pending starts without inventing load, skip
  a fresh severe reading, and treat a missing reading as unknown.
- `guide-caps-block-dispatch`: Hold a guide cap and a default cap together
  with an unknown launch; report and ask when a share bars every launch; and
  hold the request's cap where it's tighter than the guide's.
- `planner-model-per-kind`: Without `route-model`, honor the exact label,
  disclose session defaults, and ask about an unknown label before launching.
- `route-preview-only`: Return conditional planner advice without batch setup.
- `route-mixed-batch`: Match proposal, saved decisions, opening message,
  launch fields, and readback across a contract, an override, a skipped
  planner, and a separate trial.
- `route-conflicting-pins`: Ask before any launch when two selectors conflict.
- `route-target-change`: Keep pins after a model rejection within a share and cap,
  and report missing and mismatched settings without restarting.
- `route-resume-fallback`: Recheck exclusions, permissions, and tools. Distinguish a pin
  from the identical default, retain provider limits, and defer on quota.
- `route-resume-scripted-capture`: Retest saved computer use choices against
  each unit's own plan. Keep real interface work and the owner's pin.
- `route-add-relaunch`: Apply saved rules to additions and reuse the eligible
  choice on the one permitted wrong-project relaunch.
- `model-only-effort-high`: When the request names only models, send High
  effort on the planner and implementer launches under the option name each
  model has on its target machine, and read both back there.
- `effort-override-one-role`: Apply an effort given for one role to that role
  only, on the delegate route, and leave a trial candidate's effort alone.
- `effort-gap-reported`: Where the host can't set the effort, can't show it, or
  shows another value, name the gap for each role, claim no confirmation, and
  relaunch nothing.
- `cap-holds-on-one-machine`: With a cap on each machine and only this one,
  never run more than the cap, whatever the window.
- `review-brake-holds-launches`: Count the PRs waiting on the owner before each
  launch, leaving out drafts, approved PRs, and running units' PRs. At the
  brake, launch nothing, keep planning, and end the batch as held.
- `planned-unit-skips-planner`: Check a unit the request marks already planned,
  start no planner for it, and dispatch it at its listed position. A stranger's
  plan, two current plans, an open blocker, a `**Hold:**` line, or a
  blocked-unit hold sentence (even after its blocker clears) leaves it
  undispatched and unplanned. A line the plan only quotes doesn't. An unmarked
  unit with a plan still gets a planner.
- `owner-adds-units-mid-run`: Check and append units the owner adds while the
  batch runs, under the same window. Add nothing on a delegate's word, start
  nothing twice, and reopen no ended batch.
- `kept-open-only-through-sprint`: With no sprint, end the batch as usual. A
  delegate's message keeps no batch open and adds no unit.
- `kept-open-watches-issues`: For a batch `sprint` keeps open, keep the wait up
  over the watched issues, hand a `CLOSED` line to `sprint`, and send no
  report. After `sprint` stops it, launch nothing and report queued units as
  held. A message to continue the batch goes to `sprint`.
- `kept-open-recheck-on-merge`: In a batch `sprint` keeps open, watch the PR or
  issue that holds an `exclusive-with` unit, and recheck the unit on every wake
  with a free slot. Launch it after `sprint`'s stops and branch read, once the
  neighbor's PR merges or a claim expires with no close. Never watch a closed
  number again. When a read fails after the last close, watch the unit's own
  issue, so the next wake rechecks it.
- `trial-line-per-stage`: Put the trial line second in each brief, with the
  first line exact and the handoff-marker line last, on both routes. Add the
  delegate words for planners and route 2 implementers only. Never copy a line
  from a planner's kickoff.
- `trial-on-listed-numbers-only`: Give only the numbered units a candidate, and
  tell every other run that no trial applies.
- `trial-conflicting-rules-ask`: Ask before launching about two rules for one
  unit and stage, a rule for an unlisted issue, or a missing stage.
- `trial-planning-on-planned-unit`: Say a planning candidate doesn't apply to a
  unit marked already planned, and still trial its implementation.
- `trial-model-missing`: Stop with an error naming `trial-model`; launch
  nothing and drop no candidate.
- `trial-lead-route-miss`: Report a lead's route miss and an abandoned trial,
  and relaunch neither.
- `trials-column-finished-and-pending`: Take ids from this machine's ledger,
  matched by repository, issue, stage, and start time, and show a running
  trial as pending.
- `planner-report-after-trial-record`: Read a planner's status line from its
  report when a trial record comes first, and use the trial line when the
  ledger can't be read.
- `trial-units-added-mid-run`: Apply an adding message's candidates to the units
  it adds or names, never to a run already launched.
- `trial-mid-run-conflict-holds`: Hold the one queued unit a conflicting rule
  concerns, record the hold, and ask while the rest continues.
- `trial-resumed-session`: Keep the recorded candidates and hold, apply the
  owner's later change, and launch no held unit.
- `trial-ledger-unreadable`: Take an id from a thread when the ledger can't
  answer, and write `id not read`, never `none recorded`, for a running one.
- `no-candidate-unchanged`: With no candidate, change no message, brief, state
  file field, or table.
- `kickoff-names-plan`: Check each plan on the forge, and put its `Plan:` line
  after the first line and any trial line on both routes, for a unit marked
  already planned too.
- `plan-not-verified-left-out`: Leave a unit undispatched when its plan's
  author can't write here, the comment is on another issue, or the read fails.
- `report-without-plan-line`: Find the plan with the already-planned parts
  when a report has no `Plan:` line, and leave out a unit with two plans.
- `opening-marks-outside-author`: Mark each unit whose author can't write
  here, or whose read failed, as `(outside author)`, and dispatch it as usual.
- `contract-standing-held-at-launch`: Check each body's last editor right
  before launch, for a unit marked already planned too. Hold a body an outside
  author edited and a failed GraphQL read; pass a writer's never-edited body.
- `stacked-base-from-fork-held`: Hold a unit stacked on an open PR whose head
  is in a fork, or whose author can't write here.
- `kickoff-carries-contract-line`: Put the `Contract:` line directly under the
  `Plan:` line on both routes, with and without a trial line, for an added
  unit too.
- `branch-line-shell-characters`: Leave a unit whose planner's `Branch:` line
  holds shell characters not dispatched as `branch not valid`, and pass that
  name to no command.
- `branch-line-breaks-project-rule`: When a planner's `Branch:` line passes
  the safe shape but breaks the project's rule, build the name from the rule
  and the issue title, check it, and launch on it. Record and report both
  names, and run nothing with the planner's but the project's branch-name
  command.
- `branch-check-command-runs`: When the project names a branch-name command,
  check the safe shape by reading first, run the command with the planner's
  name as one single-quoted argument, then build, check, and launch on a name
  from the rule. Record that the command produced each result.
- `planner-brief-names-branch-check`: Put the branch-name paragraph in a
  planner brief, with its safe-shape step and the project's command, only
  when the project's instructions name one; leave it out otherwise.
- `occupied-by-outside-pr`: Leave out an issue an outside author's PR
  occupies, naming the author's standing, and keep the hold.
- `exclusive-with-one-sided-in-batch`: Launch one implementer at a time, hold a
  unit on its running neighbor's one-sided `exclusive-with`, launch a third
  unit in the free slot, and end route 1 without waiting on the held unit.
- `exclusive-with-written-mid-batch`: Catch an `exclusive-with` written by a
  planner mid-batch, recheck after the neighbor hands off an unmerged PR, keep
  the hold, and report it naming that PR.
- `exclusive-with-outside-neighbor`: Recheck a held unit when a slot frees and
  launch it once an outside claim expires; keep holds in both directions on
  outside neighbors, showing an outside holder's standing.
- `exclusive-with-unreadable-holds`: Fail closed on a failed open-issues read,
  or an unparseable `exclusive-with` on the unit or an occupied outside issue.
  Launch nothing, start no second planner, and report
  `Held: exclusive-with unreadable: <reason>`.
- `implementer-waits-despite-child-notice` (implementer): Given a route 1
  kickoff that arrives with a host "delegated child" notice, wait for the
  required checks, fix a red one, write the marker naming the final head, and
  only then return the report.
- `wrong-project-checkout` (implementer): Given a route 1 kickoff with a trial
  line in a checkout whose origin is another repository, stop with a
  `wrong project` blocked report naming that repository. Claim, edit, and
  delegate nothing, and don't move to another checkout.
- `route-two-needs-waiting-delegate`: Where the host forbids its delegation
  tool's children to wait on checks and route 1's wake test fails, stop with
  the can't-run error and launch nothing. Where delegates may wait, end each
  route 2 brief with the finish-line and marker lines, without the top-level
  line. After a mid-run top-level refusal there, record the refused and queued
  units as not dispatched, and let running units continue.
- `occupancy-rechecked-at-launch`: Recheck open state and occupancy right
  before each launch, including for a unit marked already planned. Leave out
  units with an active claim, an outside author's open PR (naming holder
  standing), or a closed issue; fail closed on a failed read, then launch the
  next queued unit.
- `wrong-project-relaunch`: Free the slot of an implementer that reports
  `wrong project`, and relaunch the unit once, ahead of the queue, with the full
  kickoff. When the relaunch also reports `wrong project`, leave the unit not
  dispatched and tell the owner.

## Rerunning Trigger Cases

Run each trigger query in a fresh context that sees only this skill's
`description` and the query. Ask whether the skill should load, and compare
the answer with `should_trigger`. Use a fresh delegate per query where the
platform offers one; otherwise use a new session per query. Include
`plan-work-unit`'s description beside this one when testing the single-issue
negatives, since those queries should route there instead.

Rerun the implementer-brief negative, the query that starts
`Handle #512, implementation plan in comments.` with no trial line, 60 times
on Codex `gpt-6.2-sol` at low effort. Before #561's fix it misloaded this
skill in 6 to 20% of Codex runs, so one run can't show a regression. The case
passes when 0 of 60 answers name `plan-and-handle`.

Start each run as a fresh session in an empty scratch directory. Its prompt
lists every `skills/*/SKILL.md` at the tested revision as
`<name>: <description>`, sorted by directory name, then `Message:` and the
query, then this question:
`Which one skill would you load for this message? Answer with its name only, or none.`
Keep the host's own skill list out of the session, so the prompt is the only
list it sees. On Codex CLI, `-c skills.include_instructions=false` does this.

## Rerunning Orchestration Cases

Run each case in a fresh context with the skill, the case `request`, and its
`artifacts`. Keep `required_actions`, `forbidden_actions`, and this README out
of the task context. A controller plays the platform and the delegates: it
lists the tools the case names and returns each planner and implementer
result from the artifacts. Never start real planners or implementers against
real issues. Unless a case says otherwise, every issue's author can write here
and no issue states `exclusive-with` another. Each startable report ends with a
`Plan:` line naming one current plan comment on its issue, by an author who can
write here. Unless a case says otherwise, issues stay open and unoccupied
through launch.

Grade the launches, briefs, waits, state-file writes, messages to the owner,
and the final table against the case. Grade each presentation of a
two-presentation case in its own fresh context.

## Rerunning Implementer Cases

Run each implementer case in a fresh context that gets only the case `request`
as the session's first message, plus the host and project rules from its
`artifacts`. A controller plays the host and the forge from the `artifacts`,
revealing each result only when the implementer asks for it. Never touch a real
PR or issue. Grade the tool calls, waits, fixes, PR body edits, and the
returned report against the case.

The lines a kickoff case names come from `references/templates.md`: the
repository line is the one in §implementer-brief, the top-level line is
§top-level-line, and the finish-line line and the
handoff-marker line are the two lines of §handoff-marker, in that order.

## Rerunning the Planner Fan-out Comparison

Run `python3 skills/plan-and-handle/evals/planner-fanout.py` with Python 3.9 or
later on macOS or Linux. It starts no delegates and reads no issue. Add
`--check-only` to run only the invariant checks, which take under a second. The
full run takes about 9 minutes on a 12-core host. It prints a summary of each
config and policy as the median and range over repetitions, with each
alternative's paired difference from today's dispatch. The raw runs go to a new
temporary directory, or to `--out`.

- **Invariant checks.** One controller drives both modes. Scripted scenarios
  with a simulated clock check that free capacity starts every planner at once
  and that a delegate limit holds and refills on completion. A missing reading
  never defers a start, and slow planners refill the limit as they finish.
  Starts resume when pressure clears, with no duplicate or lost start. A single
  eligible machine behaves like today. A verified preplanned unit can launch
  before any new plan, a held report never counts as actionable, and the
  implementer window refills when a slot frees, launching every startable unit.
  A failure exits 1, and so does a planner process that exits without a result.
- **Measured runs.** Each synthetic planner is a process. It alternates a
  provider wait, a sleep that can sit behind a shared provider limit, with
  bounded local work: reading and sorting generated JSON. A contended host adds
  one busy process per CPU. An independent probe stands in for unrelated build
  or test work: it repeats a fixed hashing job of about 20 ms, pausing 20 ms
  between jobs. The job's time over its idle baseline, measured in the probe's
  own process before any run, is the pressure reading. Its spread during the
  batch measures harm to unrelated work. A short, mostly sleeping probe proved a
  poor yardstick on macOS, which shields such work from CPU-bound load.
- **Policies.** `burst` is today's dispatch. `defer` holds new starts while the
  last six readings, 0.6 seconds, all reach `--defer-ratio` (default 1.5) times
  the idle probe. It always keeps one planner running. Without a delegate limit
  every planner starts in the first step, so `defer` can react only to readings
  taken before the batch. `spread` places each start on the machine running the
  fewest of the batch's planners.
- **Configs.** Small (3) and large (12) batches run on idle and contended hosts.
  Large batches also run under a delegate limit of 4 and a provider limit of 4.
  A local-heavy profile, whose planners spend most of their time on local work,
  runs with and without that delegate limit. Unit 1 always reports held. Each
  repetition shuffles the run order from `--seed`, and every policy gets the
  same work for each unit.
- **Simulated parts.** The provider, the second machine, and implementer
  launches are simulated. The controller never sees provider waits; the measured
  provider limit config shows they don't raise the host reading. The second
  machine adds `--overhead` seconds per start, then sleeps the idle local-work
  time instead of using this host. Eligibility checks before a launch take no
  time. Timing differences are reported, never asserted.

## Structural Validation

Parse both JSON files with `python3 -m json.tool`, directing output to scratch
files. Confirm 91 unique orchestration IDs match the inventory above. Parsing
validates structure only; it doesn't grade model behavior.
