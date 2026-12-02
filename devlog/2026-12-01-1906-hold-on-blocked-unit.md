# Keep a Hold on a Blocked Unit

A planner can now hold a unit that is also blocked on another unit, for any
hold reason. The hold stays in the plan's Startability section as
`Once unblocked, hold for the owner: <reason>.` with no `**Hold:**` line, and
both `plan-and-handle` and `standup` still treat the unit as held after its
blocker clears. Contract: #542.

## Decisions

- **Chose to generalize #569's Startability sentence over allowing a
  `**Hold:**` line on blocked plans or adding a fourth Status form.** Issue
  #536 settled that blocked plans carry no `**Hold:**` line and that
  `plan-work-unit` keeps three Status forms. Extending #569's
  `Once unblocked, hold for the owner: <reason>.` sentence to every hold keeps
  both decisions intact and needs no new reader branch in `plan-and-handle`,
  `standup`, `sprint`, or `fixit`. Rejected: reversing #536 to permit
  `**Hold:**` on blocked plans, or adding a fourth Status form, which would
  change every reader of Status lines.
- **Kept and generalized #569's invalidation rule to every held blocked plan.**
  #569 already made a blocked outside-author plan invalid once its blocker
  clears. Extending that rule to every hold ensures a replan writes the
  `**Hold:**` line a held startable plan needs, instead of keeping a blocked
  plan whose handoff reread would fail.
- **Chose to verify both hold forms on handoff reread and report a blocked hold
  under Your call.** A blocked report's Status names only the blocker, so
  putting the hold reason under `Your call` gives the owner the reason and
  gives the reread a word-for-word comparator without adding a fourth Status
  form. Startable rereads also reject any stray
  `Once unblocked, hold for the owner: <reason>.` sentence, so a replan can't
  leak an old blocked-unit hold onto a startable plan. Both use the existing
  no-edit rule and mismatch-blocks-plan path.
- **Chose to keep the quoting exemption on `**Hold:**` lines only.** Matching
  [the Hold-line note](2026-11-29-1540-hold-in-plan-comment.md), only a quoted
  `**Hold:**` line is exempt from holding. A plan that discusses
  `Once unblocked, hold for the owner: <reason>.` fails safe by staying held
  rather than weakening prose-hold detection.

## Pre-Push Review

A fresh-context review found no blocking defect. It found two gaps that are
now closed: the reread had no reason to compare the hold sentence against,
and it didn't reject a stray hold sentence on a startable plan. It also found
an ambiguous replacement-plan rule, now fixed. Three findings were declined:

- **A quoted hold sentence still counts as a hold.** That fails safe, as the
  decision above records.
- **Placement in a format without Startability is clear enough.** The
  sentence follows the blocked sentence wherever the format puts it, and
  readers don't check placement.
- **sprint has no eval for this case.** Its files are out of scope, and
  plan-and-handle's check still holds the unit before launch.

## Revisit When

- `plan-and-handle` §already-planned or `standup` §planned stops treating prose
  holds as active, or adds a separate lift rule for blocked-unit holds.
- Plans discussing the `Once unblocked, hold for the owner: <reason>.` sentence
  frequently trigger false holds on already-planned checks, warranting a
  quoting exemption for that sentence.

Related notes: `2026-11-29-1540-hold-in-plan-comment.md` (#536) and
`2026-12-01-1755-outside-author-hold.md` (#569).
