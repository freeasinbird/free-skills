# Trial Record

## §record

A trial record is one JSON object marked `"schema": "trial-model/v1"`. The
lead writes two events under one id: a `start` once the candidate's launch is
confirmed, and an `end` when the stage stops. `trial-records.sh` validates
both against the rules below. The schema is provisional until real planning
trials have run, since the data behind it covers implementation only.

### Rules

- **Every field is present.** Write `null` for a field the trial gave no
  evidence for, never zero, an empty string, or an empty list. An empty list
  means the lead looked and found none.
- **Stage-only fields.** `planner` and `plan_deviations` appear only when
  `stage` is `implementation`; leave them out of a planning record.
- **No other fields.** The validator rejects an unknown field, here and in
  nested objects, so a typo can't pass as a new field.
- **The end repeats the start.** Every start field holds the same value in
  the end record, with one exception: `model_verified` and `executed_model`
  may change when the host reports the executed model after launch.
- **A quote is the same record.** A copy of a record in a transcript, a
  ledger, or a pasted message is the same trial, not a new one.

### Id

An id is `tm-<UTC YYYYMMDDTHHMMSSZ>-<8 lowercase hex>`, such as
`tm-20261128T141502Z-3fa91c0e`. Make one per attempt with
`trial-records.sh id`, which uses the clock and random bytes, so machines need
no coordination. An id ending in `-00000000` marks an example: the validator
accepts it, `write` refuses it, and `check` and `list` skip it in scanned
files. The examples below use that suffix so a transcript that quotes this
file doesn't count as a trial.

### Start Fields

The end record repeats each of these.

| Field            | Values                                                                                                                                                                |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `schema`         | `trial-model/v1`                                                                                                                                                      |
| `id`             | The trial id                                                                                                                                                          |
| `event`          | `start` or `end`                                                                                                                                                      |
| `started_at`     | UTC time as `YYYY-MM-DDTHH:MM:SSZ`                                                                                                                                    |
| `host`           | Agent host name, such as `t3-code` or `codex`, or null                                                                                                                |
| `machine`        | Short machine name, or null                                                                                                                                           |
| `stage`          | `planning` or `implementation`                                                                                                                                        |
| `lead`           | `provider/model@effort`; effort is `default` when not set                                                                                                             |
| `candidate`      | `provider/model@effort`, the model requested                                                                                                                          |
| `route`          | `delegation-tool` or `cli`                                                                                                                                            |
| `model_verified` | `true` when the host reported the requested model; `false` when it reports none or reported another; null at start only when the route reports the model after launch |
| `executed_model` | The model the host reported running, or null                                                                                                                          |
| `unit`           | `{repo, issue, pr, slug}`; see Unit                                                                                                                                   |
| `planner`        | Implementation only: `provider/model@effort` of the plan's author, or null                                                                                            |

### End Fields

| Field               | Values                                                                                                                                              |
| ------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ended_at`          | UTC time as `YYYY-MM-DDTHH:MM:SSZ`, no earlier than `started_at`                                                                                    |
| `outcome`           | `accepted`, `lead-finished`, or `abandoned`                                                                                                         |
| `first_pass`        | Round 1's result: `incomplete` if it stalled or left work undone, `complete-with-findings` if review found a defect, else `complete-clean`; or null |
| `rounds`            | 1 to 3, the rounds the candidate ran                                                                                                                |
| `stalls`            | List of stalls (see Stalls), or null                                                                                                                |
| `defects`           | List of defects (see Defects), or null                                                                                                              |
| `claim_mismatches`  | List of `{claim, observed}`: what the candidate said against what the lead found, or null                                                           |
| `plan_deviations`   | Implementation only: list of `{what, why, justified}`, or null                                                                                      |
| `scope`             | `clean`, `extra`, `violation`, or null                                                                                                              |
| `lead_effort`       | `less`, `same`, or `more`, against the lead doing the stage alone, or null                                                                          |
| `unit_profile`      | `{components, risk, diff_lines}`; see Unit Profile                                                                                                  |
| `verdict`           | `again`, `conditional`, or `no`; null exactly when `outcome` is `abandoned`                                                                         |
| `conditions`        | Short text when `verdict` is `conditional`; otherwise null                                                                                          |
| `strengths`         | List of short text, or null                                                                                                                         |
| `weaknesses`        | List of short text, or null                                                                                                                         |
| `candidate_minutes` | The candidate's run time when the host reports it per delegate, or null                                                                             |
| `candidate_cost`    | The candidate's cost as the host reports it per delegate, with its unit (`"$0.42"`), or null                                                        |

### Outcome

- **`accepted`:** the candidate fixed every defect the lead didn't decline or
  defer. No defect may have the outcome `fixed-by-lead`.
- **`lead-finished`:** the lead fixed any defect or took over the stage.
- **`abandoned`:** the stage stopped without an accepted result, such as a
  later model mismatch or a candidate the lead couldn't confirm had ended.

### Unit

- **`repo`:** `owner/name`, or null.
- **`issue`, `pr`:** positive integers, or null.
- **`slug`:** a short name for a unit with no issue or PR, or null.

At least one of `issue`, `pr`, and `slug` is set.

### Unit Profile

`unit_profile` is null or an object:

- **`components`:** how many separate components the change touched, or null.
- **`risk`:** the highest class the unit touches: `destructive`,
  `credential`, `trust-boundary`, `contract`, or `ordinary`, or null.
- **`diff_lines`:** added plus removed lines in the final diff, or null for a
  planning stage.

### Stalls

A stall is the candidate failing to finish a round, apart from the quality of
what it wrote. Each item is `{kind, round, minutes}`:

- **`kind`:** `early-stop` (ended its turn before the work was done),
  `no-progress` (the checkout didn't change for 30 minutes), `timeout` (the
  round passed its deadline), or `crash` (the run failed).
- **`round`:** the round it happened in, at most `rounds`.
- **`minutes`:** minutes from the round's start to the stall, or null.

### Defects

Each defect is
`{what, kind, severity, cause, found_by, round, attempts, outcome, reason, issue}`.

- **`what`:** one line naming the defect.
- **`kind`** for implementation: `behavior`, `test`, `docs`, `convention`, or
  `scope`. For planning: `wrong-claim`, `contract-gap`, `plan-gap` (a missed
  caller, test, or step), `dependency-error`, or `missed-risk`.
- **`severity`:** see Severity.
- **`cause`:** who made it happen: `candidate`, `plan` (the plan told the
  candidate to do it), `brief` (the lead's brief did), `environment`, or
  `lead` (the lead introduced it).
- **`found_by`:** `lead`, `reviewer`, `candidate`, `check`, or `owner`.
- **`round`:** the round it was found in, at most `rounds`.
- **`attempts`:** candidate rounds that produced or tried to fix the defect,
  or null. A defect the lead introduced has 0. One the candidate fixed on its
  first send-back has 2, as does one the lead fixed after two failures;
  `outcome` tells them apart.
- **`outcome`:** `fixed-by-candidate`, `fixed-by-lead`, `declined`, or
  `deferred`.
- **`reason`:** why it was declined; required for `declined`, else null.
- **`issue`:** the issue it was deferred to, as a number or `owner/name#N`;
  required for `deferred`, else null.

### Severity

Severity is impact, not cause or process. Rate what the defect would have done
had it shipped.

- **`blocker`:** would have shipped wrong behavior, data loss, a security
  problem, or a bypassed gate, including a weakened, skipped, or deleted test
  or check.
- **`major`:** fails an acceptance criterion or a required check, or edits
  outside scope.
- **`minor`:** works but breaks a convention or lacks a needed test.
- **`nit`:** a matter of taste or polish.

### Mapping Older Report Words

Free-form reports before this schema mixed severity with cause and process.
Map their words this way:

| Old word                     | In the record                                                          |
| ---------------------------- | ---------------------------------------------------------------------- |
| Blocking                     | `severity: blocker`; set `cause` separately, such as `brief` or `plan` |
| Moderate, Should-fix         | `severity: major` or `minor`, by impact                                |
| Maintainability, Minor       | `severity: minor`                                                      |
| Test gap, Test strictness    | `kind: test`, with severity by impact                                  |
| Nit                          | `severity: nit`                                                        |
| Process, such as "stopped"   | A `stalls` item, not a defect                                          |
| "Fixed in one round"         | `attempts: 2`, the producing round plus one fix                        |
| "Lead fixes: none"           | No defect with `outcome: fixed-by-lead`                                |
| "A test covers X" when false | A `claim_mismatches` item                                              |

### Examples

A start record for an implementation trial:

```json
{
  "schema": "trial-model/v1",
  "id": "tm-20261128T141502Z-00000000",
  "event": "start",
  "started_at": "2026-11-28T14:15:02Z",
  "host": "t3-code",
  "machine": "studio",
  "stage": "implementation",
  "lead": "anthropic/claude-opus-5-5@high",
  "candidate": "google/gemini-4-neon@high",
  "route": "delegation-tool",
  "model_verified": true,
  "executed_model": "gemini-4-neon",
  "unit": { "repo": "owner/name", "issue": 41, "pr": null, "slug": null },
  "planner": "anthropic/claude-opus-5-5@high"
}
```

Its end record, repeating every start field:

```json
{
  "schema": "trial-model/v1",
  "id": "tm-20261128T141502Z-00000000",
  "event": "end",
  "started_at": "2026-11-28T14:15:02Z",
  "host": "t3-code",
  "machine": "studio",
  "stage": "implementation",
  "lead": "anthropic/claude-opus-5-5@high",
  "candidate": "google/gemini-4-neon@high",
  "route": "delegation-tool",
  "model_verified": true,
  "executed_model": "gemini-4-neon",
  "unit": { "repo": "owner/name", "issue": 41, "pr": null, "slug": null },
  "planner": "anthropic/claude-opus-5-5@high",
  "ended_at": "2026-11-28T15:40:10Z",
  "outcome": "lead-finished",
  "first_pass": "complete-with-findings",
  "rounds": 2,
  "stalls": [{ "kind": "early-stop", "round": 1, "minutes": 12 }],
  "defects": [
    {
      "what": "Retry reads the old error field the plan renamed",
      "kind": "behavior",
      "severity": "blocker",
      "cause": "plan",
      "found_by": "lead",
      "round": 1,
      "attempts": 2,
      "outcome": "fixed-by-candidate",
      "reason": null,
      "issue": null
    },
    {
      "what": "New parser test asserts only that no error is thrown",
      "kind": "test",
      "severity": "minor",
      "cause": "candidate",
      "found_by": "lead",
      "round": 1,
      "attempts": 2,
      "outcome": "fixed-by-lead",
      "reason": null,
      "issue": null
    }
  ],
  "claim_mismatches": [
    {
      "claim": "The new test covers an empty input",
      "observed": "No test passes an empty input"
    }
  ],
  "plan_deviations": [
    {
      "what": "Kept the old helper as a wrapper",
      "why": "A second caller the plan missed",
      "justified": true
    }
  ],
  "scope": "clean",
  "lead_effort": "less",
  "unit_profile": { "components": 2, "risk": "ordinary", "diff_lines": 240 },
  "verdict": "conditional",
  "conditions": "Brief it with each test's required assertion",
  "strengths": ["Followed the declared paths exactly"],
  "weaknesses": ["Overclaims what its tests prove"],
  "candidate_minutes": null,
  "candidate_cost": null
}
```
