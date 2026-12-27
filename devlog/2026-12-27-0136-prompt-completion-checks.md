# Check the Finished Prompt Before Handoff

The owner asked for a private completion checklist after a prompt edit
passed lint and diff review without the required full read. A diff can
miss a conflict between new wording and an unchanged rule elsewhere.

Chose one checklist over separate reminders in each workflow so that a
new requirement reaches audits, edits, and new prompts together. Keep
the full read separate from mechanical checks. Reuse a read of the same
version to avoid repeating it during an audit. A later edit reopens
the checks it affects.

The [audit boundary](2026-09-04-2245-prompt-audit-routing.md) still
forbids edits during an audit. As in the
[original design](2026-07-01-1814-prompt-crafter-skill.md), the checks
work across providers.
