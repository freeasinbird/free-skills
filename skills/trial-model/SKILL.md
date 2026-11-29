---
name: trial-model
description: >-
  Trial a candidate model on one stage of real work: the trusted session (the
  lead) hands planning or implementation of one unit to another model (the
  candidate), reviews the result, sends findings back for up to three rounds,
  fixes or takes over what the candidate can't, and writes a trial-model/v1
  record to the transcript and a local ledger. Use when the user says
  "$trial-model <model> <effort> for <stage>", "trial <model> on this", or
  adds a trial sentence to a "Plan #N" or "Handle #N" kickoff, such as "trial
  Gemini 4 Neon high for implementation". Not for a council or multi-model
  review, one named second opinion on a change, a plain "use model X for this
  subagent" with no trial, a question comparing models, or a request worded
  "plan and handle" that names a candidate, which plan-and-handle runs. A
  `$trial-model` request, and a "Plan #N" or "Handle #N" kickoff or brief with
  its own trial sentence (for one stage or both), still use this skill.
---

# Trial Model

A trial lets one trusted model, the **lead**, hand one stage of real work to
another model, the **candidate**, and record how the candidate did. The lead
stays accountable for the stage: it checks everything the candidate returns,
gets defects fixed or fixes them, and makes every write except the
candidate's checkout edits: commits, issue and PR writes, and the record.
The product is trustworthy data about the candidate, not a report.

The scripts here live in `<skill-dir>`, the directory that contains this file.
The record shape is in `references/record.md` §record, and the brief
templates are in `references/briefs.md`.

## Invocation

- **One stage.** `$trial-model <model> <effort> for <stage>`, where stage is
  `planning` or `implementation`, or the same words as one sentence in a
  `Plan #N` or `Handle #N` kickoff. The session that would do the stage
  loads this skill and becomes the lead. Effort is optional; record
  `default` when it isn't set.
- **Both stages.** The owner asks for a trial of each. The planning lead adds
  the implementation trial sentence to its kickoff prompt, such as
  `Handle #N, implementation plan in comments. Trial <model> <effort> for implementation.`
  Implementation still needs its own assignment. In a plan-and-handle run, the
  orchestrator builds the implementation line from the owner's request, so a
  planning lead it started leaves the sentence out.
- **No issue.** A planning trial on a request with no issue returns its plan
  in chat, and the record's `unit` names a PR or a slug.
- **Gates unchanged.** Every project gate applies as usual. The owner's
  request alone decides which units get a candidate.

## Requirements and Routes

A trial needs a route that runs the requested model in a fresh context. A
route counts on the same terms as `skills/council/SKILL.md` §Check the
Platform:

- **`delegation-tool`:** a host delegation tool that takes a model option.
  A subagent tool limited to the lead's provider can trial another model of
  that provider only when it takes a model option. It can't trial another
  provider, and without a model option it can't trial anything.
- **`cli`:** an installed CLI for the candidate's provider that the session
  may run, such as `codex exec` or `gemini -p`: on the path, authenticated,
  and allowed by the session's permissions. A denied or declined command
  doesn't count; never route around it.

An implementation trial also needs the candidate to edit the lead's checkout.
On a miss, stop before launching anything, with an error like:

```text
trial-model: no route runs <model> here; <what is missing, such as "the
subagent tool has no model option" or "no gemini CLI on the path">. Nothing
was trialed or recorded.
```

Never do the stage as the lead and record it as the candidate's, and never
substitute another model.

## Model Check

- **At launch.** Where the host reports the executed model, compare it with
  the requested one. On a mismatch, cancel the run, write no record, and stop
  with an error naming both models.
- **Later.** If the host reports a different model partway, cancel the
  candidate and confirm it ended (see Deadlines and Takeover). Write the end
  record as `abandoned` with `model_verified` false, `executed_model` set,
  and `verdict` null. Leave
  any uncommitted candidate changes in place, and report the unit blocked
  so the owner can choose a rerun or a lead-only stage.
- **Reported late.** Only when the route is known to report the model after
  launch, set `model_verified` and `executed_model` to null in the start
  record and fill them in the end record.
- **Unreported.** Otherwise, where the host reports no model, set
  `model_verified` to false and `executed_model` to null in both records.

## Start the Trial

1. **Make the id.** Run `<skill-dir>/trial-records.sh id` just before launch.
   Without a shell, write one by hand in the same format: UTC time plus 8
   random lowercase hex characters, never `00000000`.
2. **Launch** the candidate with the round 1 brief for its stage.
3. **Write the start record** once the launch is confirmed and the model
   check passed or can't run. Save it to a scratch file outside the checkout
   and store it:

   ```sh
   <skill-dir>/trial-records.sh write <scratch>/<id>-start.json
   ```

4. **Show the start record only when the ledger can't be written:** a short
   message whose first line is `Trial <id>: started`, followed by the record
   in a fenced `json` block. Otherwise the ledger keeps the start, and the
   owner sees one line per trial.

The ledger is `$TRIAL_MODEL_DIR/records/<id>.json`, with `TRIAL_MODEL_DIR`
defaulting to `~/.trial-model`. Each machine keeps its own. `write` refuses
these:

- An invalid record, or a bad or example id.
- A start over a stored end, or a changed copy of a stored start or end.
- An end with no stored start, or one whose start fields differ from it.

Writing an identical copy again changes nothing. A refusal leaves the ledger
unchanged; fix the record and write it again.

**Without a shell or `jq`,** skip every ledger step. Show the start record
as step 4 says, write the end record message, and add `; ledger not written`
to its first line.

## Planning Stage

Run plan-work-unit as usual, with the split below. Without plan-work-unit,
follow the project's own planning procedure with the same split: the lead
does every check and write, and the candidate only drafts.

- **The lead runs** Check Preconditions and Restrictions, Check Occupancy,
  and Inspect and Record the Revision itself, then launches the candidate.
- **The candidate drafts** the contract and the plan comment as text, reading
  the repository at the recorded revision. Brief it with
  `references/briefs.md` §planning-brief. It writes no file and touches no
  forge.
- **The lead keeps** every issue and plan-comment write, and sends the
  plan-work-unit handoff report after the record message.
- **The record's `planner` and `plan_deviations`** are left out; they apply
  to implementation only.

## Implementation Stage

Follow the project's implementation checklist, with this split:

- **The lead keeps** the claim, the branch and checkout, every commit, the
  project's pre-push review by a trusted model, the PR, and the handoff.
- **The candidate edits** the lead's checkout and leaves the diff
  uncommitted. Brief it with `references/briefs.md` §implementation-brief.
  It returns the checks it ran with exact commands and results, the files it
  touched, any plan deviations, and its open questions.
- **Set `planner`** to the model that wrote the plan when the plan names it,
  else null.

## Rounds and Review Bar

A round is one candidate run plus the lead's review of it. Round 1 carries
the brief; rounds 2 and 3 carry findings, briefed with
`references/briefs.md` §findings-round. There are at most three rounds.

**Review for omissions, not only what the candidate cites.** Trace each
acceptance criterion yourself.

- **For a plan,** read the code behind every claim it cites, and look for
  callers, tests, and docs it left out. Confirm the checkout fingerprint is
  unchanged; a candidate write is `scope: violation`.
- **For a diff,** check `HEAD`, untracked files, and changed or weakened
  tests every round. Rerun the checks yourself, and compare each with what
  the candidate claimed; a difference is a `claim_mismatches` item.

**Rules for findings:**

- **Send every finding back.** Each ends as fixed, declined with a reason, or
  deferred to an issue the lead files.
- **Two failures.** A finding has failed twice when the round that produced
  it and the candidate's next attempt both got it wrong. Fix it yourself
  before the next round (`fixed-by-lead`, `attempts` 2) and don't resend it.
  This uses no extra round. Name the files you changed in the next round's
  brief.
- **After round 3,** fix every finding still open yourself.
- **Pre-push review findings** go back to the candidate while rounds remain;
  otherwise fix them yourself.
- **Attribute causes honestly.** A defect you introduced is caused by `lead`.
  A defect the plan or your brief told the candidate to make is caused by
  `plan` or `brief`.

**Outcome:** `accepted` when the candidate fixed every defect you didn't
decline or defer; `lead-finished` when you fixed any defect or took over;
`abandoned` when the stage stopped without an accepted result.

## Deadlines and Takeover

- **Deadlines.** An implementation round stalls when the checkout hasn't
  changed for 30 minutes, and times out after 2 hours. A planning round has
  no checkout signal, so it times out after 45 minutes.
- **Waiting.** Use the platform's completion notice or a bounded wait of at
  most 30 minutes. Never sleep-poll.
- **Progress.** On each wake, fingerprint the checkout, such as
  `git status --porcelain` plus a hash of `git diff`. The round has stalled
  when the fingerprint has stayed the same for 30 minutes or more.
- **No wait mechanism.** A platform with neither a notice nor a bounded wait
  can't run a trial; stop as on a route miss.
- **Stall or timeout.** Cancel the candidate, then confirm it ended before you
  edit anything, so the checkout never has two writers. Confirmation is the
  host reporting the run ended, or the CLI process gone. Record the stall.
- **After the stall.** If a round remains and the unit has had no resend,
  resend once as the next round, briefed with `references/briefs.md`
  §findings-round and listing the unfinished work as findings. Otherwise take
  over and finish the stage yourself; the outcome is `lead-finished`.
- **Can't confirm the end.** Don't edit. Write the end record as
  `abandoned`, and report the unit blocked on a candidate that may still be
  running.

An early stop, where the candidate ends its turn with work undone, is a stall
of kind `early-stop`, not a defect.

## Record Message and Ledger

When the stage stops, send the record in its own message, before the
handoff report:

````markdown
Trial <id>: <verdict>

```json
<the end record>
```
````

- **First line.** This is the line the owner reads. Use one of these forms:
  - `Trial <id>: again`
  - `Trial <id>: no`
  - `Trial <id>: conditional (<conditions>)`
  - `Trial <id>: abandoned (<why>)`
- **Store the end record first** with `trial-records.sh write`, and fix any
  refusal before sending the message, so the transcript never quotes a
  record the ledger rejected.
- **Keep it out of the final message.** Send the record message as the text
  before a later tool call, such as the handoff's last status read, so the
  handoff report stays a separate final message. Where no tool call remains
  or the platform can't separate messages, put the record message first in
  the final message, above the unchanged handoff report.
- **Record facts and first-hand judgments.** Write `null` for anything the
  trial gave no evidence for. Add no grades, no formatted evaluation section,
  and no record to a PR or issue. `strengths` and `weaknesses` are short
  observed habits, such as "overclaims what its tests prove."
- **The handoff report doesn't change.** Neither plan-work-unit's handoff nor
  the project's PR handoff gains a trial section.

To audit records later, read the ledger together with saved transcripts:

```sh
<skill-dir>/trial-records.sh check --scan <transcript-dir>
<skill-dir>/trial-records.sh list --scan <transcript-dir>
```

`check` reports malformed records, conflicting copies of one id and event,
unmatched starts, ends with no start, and ends whose start fields differ.
It exits 0 when clean, 1 on any problem, and 2 on a usage error. `list`
prints each distinct valid record as one JSON line. An unmatched start may be
a trial still running or one that was interrupted.
