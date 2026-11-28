# Prompt-Crafter Audits for Skill Prompts

The owner approved two changes from a reflect pass on the trial-model work
(#512, PR #514). That PR shipped a new skill without a prompt audit. When the
owner asked for one, prompt-crafter found ten real defects, including a
contradiction in attempt counting and a findings brief that couldn't return
a plan.

## Decisions

- **Chose to name skill prompts in prompt-crafter's scope over leaving the
  scope implicit.** The description and the payload definition named only
  config files and chat instructions, so nothing pointed an implementer at
  the skill for a `SKILL.md`. The skill's taxonomy and battery already applied
  to skill files unchanged.
- **Chose a Definition of Done line over a description change alone.** A
  description fires on what the user asks for, and "Handle #N" never names
  prompt-crafter. The implementer reads the DoD list before handoff, so the
  requirement sits there. It's gated on the skill being available, per
  architecture invariant 2.
- **Kept the 2026-07-01 trigger-eval result.** That
  [note](2026-07-01-1814-prompt-crafter-skill.md) shipped the description
  unchanged after an optimizer loop and said not to rerun it without a
  better harness. This change adds a scope sentence and doesn't rerun the
  loop.
- **Chose a free-skills paragraph after the post-merge record over a new
  record label.** Running `scripts/link-skills.sh` after a merge that adds or
  removes a skill had existed only in chat. The record's four labels are
  merge-cleanup's fixed format, where an extra label could make the record
  incomplete.

Revisit when a mechanism can tell whether a skill PR ran a prompt audit, such
as a PR-template field that a check reads.
