# Trial-Model Record

The `trial-model` skill (#512) writes a `trial-model/v1` record for each
trial: a `start` event at launch and an `end` event under the same id. Each
record goes in its own transcript message and in a per-machine ledger at
`$TRIAL_MODEL_DIR/records/<id>.json`. The record holds facts and the lead's
first-hand judgments only. The shape is defined in
`skills/trial-model/references/record.md` and enforced by `trial-records.sh`.
It's provisional until real planning trials have run.

## Fit Test

Before settling the fields, planning read five of the 2026-11-26 free-form
`## Neon Performance` reports from freeside-ai/freeside: issues 536, 3246,
3183, 3566, and 3515 (PRs 3733, 3730, 3729, 3748, and 3751). All five fit the
seed's core fields: rounds, defects with severity, who fixed what, scope, and
a verdict with a condition. Six things didn't fit, and the schema changed for
each:

- **Severity was mixed with cause and process.** Words like "Blocking, but
  caused by the scope I gave it" led to impact-only severities and a
  separate `cause` (`candidate`, `plan`, `brief`, `environment`, `lead`).
- **An early stop was filed as a defect.** Stalls are a typed list
  (`early-stop`, `no-progress`, `timeout`, `crash`), not defects.
- **Every report counted attempts per finding.** Defects gain `attempts`,
  which the two-failure rule needs anyway.
- **Every report named a weak habit.** The record gains `weaknesses` beside
  `strengths`.
- **Mismatched claims went beyond check results.** One report caught a claim
  that a test covered a case it didn't, so the check-mismatch field widened
  to `claim_mismatches`.
- **"Lead fixes" was always "none" and duplicated the defects.** It folded
  into the defect outcome `fixed-by-lead`.

## Choices

- **Put the record in its own message, not the handoff report.** The owner
  ruled that handoff shapes don't change, and a separate message keeps the
  record easy to extract. Its first line, `Trial <id>: <verdict>`, is the one
  line the owner reads. The cost: a host that shows only a turn's final
  message may collapse it. The skill's fallback puts it first in the final
  message, above the unchanged report.
- **Require every field, with null for "not observed".** An absent field and
  an empty list would otherwise both mean "none," and a collector couldn't
  tell "looked, found none" from "didn't look." Unknown fields are rejected,
  so a typo can't pass as a new field.
- **Let only `model_verified` and `executed_model` change between start and
  end.** The contract says the end repeats every start field and also that a
  model reported later is recorded at end. Exempting these two fields
  resolves the conflict and keeps every other start field fixed.
- **Reserve ids ending in `-00000000` for examples.** A lead that reads
  `record.md` leaves its examples in the transcript. A matching example start
  and end would count as one complete fake trial. `write` refuses that
  suffix, `check` and `list` skip it in scanned files, and `id` never makes
  it.
- **Count a ledger end as having its start.** The ledger file is rewritten at
  end, and `write` refuses an end with no stored start. So `check` reports
  an orphan end only for an end found outside the ledger with no start
  anywhere.
- **Count the round that produced a defect as an attempt.** The contract's
  two-failure rule fixes a finding "between rounds" with `attempts` 2, using
  no extra round. Counting only fix attempts would put the second failure at
  the end of round 3 at the earliest, so the rule could never fire between
  rounds. `attempts` therefore counts candidate rounds that produced or tried
  to fix a defect, and a defect fixed on its first send-back has 2. A
  prompt-crafter audit found the conflict between the skill, the briefs, and
  the evals.
- **Show the start record only when the ledger can't be written.** The owner
  sees one line per trial. The ledger already keeps an unmatched start, so a
  visible start message would add a second line for no gain.
- **Refuse a changed copy of a stored start or end.** One id is one attempt.
  A different copy is a conflict to fix by hand or with a new id, not a
  silent rewrite. Writing an identical copy again succeeds.

## Refute-First Result for `write`

One fresh-context reviewer tried to prove `write` and the ledger wrong. It
ran the scripts against a scratch `HOME` and `TRIAL_MODEL_DIR`.

- **Disproved by a check:** no input made `write` create, overwrite, or
  delete a file outside `records/`, overwrite a stored end, or change the
  ledger after a refusal. Ids like `../x`, symlinks at the destination, a
  directory at the destination, and invalid stored files were all handled.
  The test asserts a byte-identical ledger after every refusal.
- **Confirmed and fixed:** jq's `^` and `$` also match at newlines, so an id
  with a trailing newline passed. It was stored under the stripped name and
  left the ledger stuck. Every validator pattern now anchors with `\A` and
  `\z`.
- **Confirmed and fixed:** a scan path beginning with `-` reached `find` and
  `jq` as an option; on GNU find, `--scan -delete` could have deleted files.
  Such paths are now made explicitly relative.
- **Confirmed and fixed:** `check` silently skipped a fenced non-object, such
  as a list of records. It also skipped a directory `find` couldn't fully
  read. The first is now reported as malformed, and the second exits 2.
- **Allowed by decision:** the start-over-end refusal isn't atomic with the
  rename, so a delayed start write could land over an end written in
  between. One lead writes one trial's events in order, so the race needs
  two writers per id, which the skill never has. No lock was added.
- **Allowed by decision:** the timestamp check accepts impossible dates, and
  the id's time isn't compared with `started_at`, since `id` runs just before
  launch. Neither changes what a collector can trust.

Revisit when real planning trials have run, or when a sync to a shared
repository makes two writers per ledger possible.
