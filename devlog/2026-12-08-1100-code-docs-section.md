# Code Comments and Docs Become a Canonical Section

The owner decided on 2026-12-08 that keeping documentation to the bare
minimum should be the default in every agent-setup project, not only for the
owner's local agents. agent-setup now ships a ninth managed block,
`code-docs`, headed "Code Comments and Docs".

## What Changed

The rule already lived in the owner's personal system prompts (free-prompts,
Code Style): write no code comments or docstrings, and put what a comment
would say where something enforces or keeps it. Agents in downstream projects
that don't run under those prompts never saw it, and agent-setup carried no
guidance on comments or docs at all.

## Decisions

- **Chose a new managed block over folding the rule into an existing one.**
  None of the eight blocks fits: `communication` covers human-facing writing
  such as PRs and handoffs, and `context` covers working-context cost. A
  separate key also lets a project opt out of this rule alone by removing its
  markers, which matters for projects whose published API docs come from
  docstrings.
- **Kept the project-conventions exception.** A library that generates
  reference docs from docstrings, or a project whose house style requires
  headers, keeps that practice. The block defers to it rather than forcing a
  sweep.
- **Left existing comments alone.** The block governs new and changed code.
  Deleting comments across a downstream codebase would be a large, unrequested
  change. A comment on code an agent changes is still deleted or moved, as
  the owner's own rule says, so heavily commented scripts here and downstream
  will lose comments gradually as their code changes.
- **Kept docstrings that code or tools read.** A fresh-context review found
  that the change-its-code bullet would otherwise delete doctests and help
  text a CLI reads from a docstring, which changes behavior. The exceptions
  now name them and survive code changes.
- **Scoped the lead to code docs.** "Keep docs to..." could read as limiting
  READMEs and user docs, which the finish line requires when a change needs
  them.
- **Shared the principle with free-prompts, not the text.** This follows the
  split set for Writing for Humans in `2026-07-27-1856-writing-for-humans.md`.
  The canonical wording addresses a project's agents; the personal prompt
  addresses the owner's. There is no sync relationship.
- **Placed it after Writing for Humans.** It sits with the other
  cross-cutting guidance, before the project's Build, Test, Run section.
- **Trimmed the block to fit the 20,000-byte budget instead of raising it.**
  The first draft, close to the free-prompts wording, put the managed blocks
  195 bytes over the budget that `check-managed-sync.sh` enforces. The
  shipped block merges the external-fact and how-parts-fit destinations and
  drops the "package" alternative to "module doc". After review fixes the
  blocks total 19,987 bytes. The sync matrix needs at least 6 bytes of
  headroom, so the next canonical addition will need a trim elsewhere or an
  owner decision to raise the budget.

Revisit when downstream agents misapply the rule, such as deleting comments
the project relies on or refusing docstrings a published API needs.
