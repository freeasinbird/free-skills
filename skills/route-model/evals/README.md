# Evaluate Route Model

Keep transcripts and grades outside the checkout. Use only simulated host
information. Don't launch providers, probe accounts, or perform the work.

See the [2026-12-27 routing run](2026-12-27-model-routing.md) for results
from proposal through launch, resume, and review.

## Rerun

1. Parse each JSON file with `python3 -m json.tool` and check that case IDs
   are unique. Syntax and uniqueness alone earn no behavior credit.
2. For each `trigger-eval.json` entry, show only the skill description and
   query. Compare the routing decision with `should_trigger`. A direct
   planning request stays in its session.
3. For each `behavior-eval.json` case, start with the skill, its reference,
   the simulation below, and only that case's request and artifacts.
   Withhold IDs, grades, and expected actions until the reply is recorded.
   Use a fresh context per case when available. Otherwise walk through
   each case separately and label the result a manual evaluation.
4. Grade choice and explanation separately. Require every required action
   and no forbidden action. Check each assignment or seat for the model ID
   and provider or blocker, source, decisive reason, and any fallback.
   Check requested effort, selectable options, and confirmed settings
   separately. Fail any execution or invented permission. Both grades
   must pass on every case.

## Simulation

Each inventory lists all available options. Names stand for the exact IDs
and providers in the reference unless the case gives a different ID.
Assume listed options are permitted, tools for ordinary text work are
available, and a future session can select a listed model and High effort.
No run settings are confirmed. There are no other preferences or
assignments. Case instructions and inventory override these assumptions.
