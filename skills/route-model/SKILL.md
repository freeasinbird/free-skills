---
name: route-model
description: >-
  Recommend a model and effort for a specific assignment or reviewer seat.
  Use when a person or calling skill asks "Which model should plan this?",
  "Pick a model for this task", or "Which model should review this change?"
  Skip ordinary requests to plan, implement, delegate, or run a review.
---

# Route Model

Return advice only. Leave direct planning requests in their current session.
Don't switch models, launch work, probe quota, choose a machine, change
settings, or seek account access. The caller owns execution and keeps all
its prerequisites, including permission to delegate.

## Identify the Assignment

- **Separate roles and seats.** For each, collect the task, exit checks,
  caller rules, and any explicit model, provider, or effort assignments.
  Report incompatible explicit instructions for the same assignment and
  ask for clarification before any launch. A specific exception to a
  general default is compatible. Two different pins for one seat conflict.
- **Read the work.** Operating an app's interface to verify a result
  requires computer use even for a planner or reviewer. That means
  this role itself clicks, types, or navigates step by step, by hand or
  through a CLI. Starting services, running tests, calling an API, or running
  a ready-made script that opens the app and saves screenshots doesn't count,
  even if the role then looks at the pictures. Neither does a check that
  another session will run. A UI path alone says nothing about design. Check
  which visual and engineering decisions remain open.
- **Check the host.** Use its actual inventory for the intended context,
  including available IDs, providers, tools, model controls, and effort
  options. A fixed route offers only its actual model. If inventory is
  unknown, label advice conditional and name what needs verification.
- **Separate launch prerequisites.** A host without delegation can still
  recommend its session model for a task it can perform. Report the
  caller's background step as blocked even when that model qualifies.

## Choose Within Bounds

Read `references/preferences.md` §preferences for defaults, exceptions,
reviewer and panel rules, and examples.

1. **Filter first.** Require host and project permission, the caller's
   model constraints, and every task tool on the same route. A listed model,
   installed tool, or bundled preference grants no permission. Keep all
   exclusions in force, including on fallback.
2. **Honor assignments.** Keep a named model pinned. If it can't qualify,
   report the unmet condition and leave it unresolved. Restrict a
   provider-only assignment to that provider. Apply reviewer independence
   and Council seat rules across task categories.
3. **Rank preferences.** Use the user's explicit choices, then project,
   optional personal, and bundled preferences in that order. Read only
   preferences already available. Within each source, try the most specific
   applicable rule first. For equally preferred eligible options, take the
   first listed and explain the tie-break without asking.
4. **Resolve gaps.** For missing tools, unavailable models, or exclusions,
   try the next eligible preference within those bounds. When preferences
   run out, use the eligible session model, then another eligible model
   in host order. If none qualify, name the missing requirement. Never use
   this general fallback to fill a fixed seat or bypass a pin.
5. **Check known exhaustion on every choice.** If the otherwise chosen
   account has exhausted its quota, defer that assignment unless the user
   directs otherwise. Don't treat exhaustion as a capability gap, a vacant
   seat, or permission to switch.

## Report One Decision per Assignment or Seat

- **Choice.** Give the role, task, provider, and exact model ID, or why
  there is no selection. Name the winning rule and source, the decisive
  requirement or tie-break, and any fallback, conflict, or deferral. When
  computer use decides, name the interface action this role must perform
  itself. If you can't name one, use the ordinary row.
- **Effort.** State the requested effort for that assignment, defaulting to
  High where supported. Identify unsupported requests or unknown options.
- **Host evidence.** Say separately which model and effort the host can
  set and which it actually confirms. Label missing confirmation explicitly.
  A recommendation or a selectable option never proves what ran. Say when
  the current session can't switch.
