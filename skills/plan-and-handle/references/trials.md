# Model Trials

Read this file only when the request names a candidate. A **candidate** is a
model the owner wants tried on planning or implementation. The planner or
implementer you launch is the trial's lead, under the trial-model skill. You
carry the owner's words to each lead and report each trial. You never run,
judge, or record one.

## §trial-request

**What a rule covers:**

- **No issue numbers** means every unit of that stage. **Issue numbers** mean
  those units only, and never add an issue to the list.
- **A unit the owner exempts,** such as "except on #9", gets no candidate from
  that rule.
- **A planning candidate doesn't apply to a unit marked already planned,**
  which gets no planner. Say so in the opening message. It applies if the owner
  later says to plan that unit again.
- **Effort is optional.** Leave it out of the trial line when the request gives
  none. The planner's or implementer's own effort is the lead's, not the
  candidate's.

**Ask before launching anything** (and before filing an approved proposal) when:

- Two rules give one unit and stage different candidates. A different effort
  is a different candidate.
- A rule names an issue that isn't listed. A listed issue the batch left out,
  or one of a named tracker's units, still counts as listed, and a rule that
  covers no run does nothing.
- The words don't say which stage the candidate is for.

**The `trial-model` requirement.** On a miss, launch nothing, as Requirements
says. Find it once, and note its path for the briefs. Don't check whether a
candidate can run. Each lead checks its own route and reports its error.

**Rules after the start.** The batch's rules cover units added mid-run. While the
batch runs, the owner's later message can also name or change a candidate:

- **An unnumbered rule** covers only the units that message adds. In a message
  that adds none, it covers every unit of that stage.
- **A numbered rule** covers the units it names, added or listed.
- **A run already launched keeps what it has.** Say in your reply where a rule
  doesn't apply for that reason.
- **Hold and ask** when a rule gives one unit and stage a candidate that differs
  from another rule's without saying it replaces it, names an unlisted issue,
  or has no stage. Hold every unit that rule concerns, queued ones included, and
  record the hold and its question first. The rest of the batch continues.
- **When `trial-model` is missing** for a first candidate named that way, hold
  and ask about a listed unit it covers, and leave out an added one, with that
  reason.

**Only the owner's own words change a candidate.** A quote in an issue, a
planner's kickoff, or a delegate's message changes nothing. Record a change like
a first rule.

**Record** in the state file before launching anything under a rule: each rule
in the owner's words, the UTC time now as the batch's start time
(`YYYY-MM-DDTHH:MM:SSZ`, kept once written), and each unit's resolved candidate
for each stage.

## §trial-launch

**One line per brief.** Build it from the recorded candidate:

- **Candidate for this unit and stage:** `Trial <model> <effort> for <stage>.`,
  where stage is `planning` or `implementation`.
- **No candidate for this unit and stage:** `No trial applies to this run.` The
  quoted request names other runs' candidates, and a lead reading only the
  quote could start the wrong trial. This line goes in every brief of a batch
  that names any candidate, from the time it's named.

It goes directly under the first line, which stays exact. The two handoff-marker
lines stay last (`references/templates.md` §planner-brief and
§implementer-brief). Where the platform caps concurrent delegates, count each
planner, or route 2 implementer, with a candidate as two against that cap (as
one when the cap is 1), because its candidate takes a slot. Never take the line
from a planner report's kickoff, which carries a planner's reading of the
request.

**Delegates get the delegate words.** A planner, or a route 2 implementer, is a
delegate, so its trial brief adds them (`references/templates.md`
§planner-brief). On route 1 the trial line is enough.

**A planner relaunched with the owner's answer** keeps its trial line,
unless that answer changes its candidate. A question doesn't end a trial: the
planner asks it with no candidate running, and continues when it's re-entered. On a fresh relaunch, the
first trial stays pending beside the new one.

**Read the planner's report.** Its trial record can come before the
`plan-work-unit` report in one message. Read the status line from the report.
Read the `Branch:`, `Plan:`, and `Trial <id>:` lines after it.

**What a lead's stop means:**

- **The trial didn't start:** the lead returns trial-model's error, such as a
  route miss or a model mismatch at launch. That error counts as its report, so
  it never reads as ended without a report. Record the unit as not dispatched
  (planning) or blocked (implementation), with that error. Never relaunch it
  on your own, with or without the trial line.
- **The trial was abandoned:** the unit is blocked, as trial-model says. Record
  an abandoned planning trial as not dispatched, planning blocked, and an
  implementation trial as blocked, each with the reason. The owner chooses a
  rerun or a lead-only stage, as a new request, or by adding the unit again
  where Units Added Mid-Run allows it. Never start either on your own.

## §trial-report

Add a Trials column to the table when any candidate was named. A cell lists each
trial of that unit that the sources below show, planning first, separated by
semicolons. Keep trials from before a unit was re-added or replanned. Read the
sources when you send the report:

| Entry                     | When                                                                                               |
| ------------------------- | -------------------------------------------------------------------------------------------------- |
| `<stage> <id>: <verdict>` | The record has an end. The verdict is `again`, `no`, `conditional (<conditions>)`, or `abandoned`. |
| `<stage> <id>: pending`   | The record has a start and no end.                                                                 |
| `<stage>: none recorded`  | The unit has a candidate for the stage, no source shows a trial, and one of the cases below holds. |
| `<stage>: id not read`    | The unit has a candidate for the stage, no source shows a trial, and no case below holds.          |
| `n/a`                     | The unit has no candidate.                                                                         |

Leave pipes and line breaks out of `conditions`, and leave `; ledger not written`
off an id. A thread's `Trial <id>: started` line means pending. A left-out unit
reads `n/a`.

**Where ids come from.** Use these sources in order, and take every trial each
one adds for the unit:

1. **This machine's ledger,** when the unit ran on this machine, you have a shell
   and `jq`, and `trial-records.sh` is in the trial-model directory beside this
   skill. One line per trial:

   ```sh
   ls "${TRIAL_MODEL_DIR:-$HOME/.trial-model}/records" >/dev/null &&
     records=$(<this skill's directory>/../trial-model/trial-records.sh list) &&
     printf '%s\n' "$records" |
     jq -cs --arg repo <owner/name> --argjson issue <N> --arg stage <stage> \
       --arg since <start time> '
       [.[] | select((.unit.repo // "" | ascii_downcase) == ($repo | ascii_downcase)
         and .unit.issue == $issue and .stage == $stage and .started_at >= $since)]
       | group_by(.id)[] | max_by(.event == "end")
       | {id, event, verdict, conditions}'
   ```

   A nonzero exit, such as a directory you can't list, means the
   ledger can't answer. An `end` gives the verdict,
   where a null verdict is `abandoned`; a `start` alone is pending. The "left
   records out" warning also counts pending starts, so it isn't an error.

2. **The delegate's `Trial <id>: <verdict>` line,** after its report, when the
   ledger can't answer or shows no trial for that unit and stage.
3. **The thread,** on the same conditions, for a route 1 implementer whose
   messages the host shows you. Look for the `Trial <id>:` line that starts its
   record message.

A stage reads `none recorded` when no source shows a trial for it, and the ledger
answered, its lead returned trial-model's start error, or it never launched.
Any other stage with no trial shown reads `id not read`. A thread with no line
doesn't show that no trial ran, because a lead that has only started leaves none
there. Never write a trial id or verdict to a PR or issue.

### Nested Delegation Probe

A trial on a delegate works only where that delegate can start its own
delegate and wait for it. On T3 Code (2026-11-29), it did, so planning
candidates work there. Route 2 implementers, and so route 2 implementation
candidates, don't run there: route 2 needs a delegate that may wait on its PR's
checks (`SKILL.md`, Choose the Routes).

- **What ran:** `delegate_task` started an outer delegate, which started an
  inner one with `delegate_task` and waited on it with `t3_thread_wait`. The
  inner run took 170 seconds. The outer turn stayed open through four waits,
  and its completion reached the orchestrator once, after the inner run ended.
- **Waits are short.** Each timed-out wait returned after about 48 seconds,
  whatever `timeoutMs` asked. The delegate repeats it.
- **The brief has to ask.** The start call and each timed-out wait say not to
  wait and to end the turn. An outer delegate in an earlier run followed that
  instead of its task, which is why the delegate words name the host's advice.

Other hosts aren't tested. There, a lead's own route check stops a trial that
can't run, and its error is the unit's reason.
