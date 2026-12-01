# Fall Back to a Rule-Built Branch for a Planner's Slip

`plan-and-handle` now builds a branch from the project's rule and the issue
title when a planner's `Branch:` line passes the safe shape but breaks the
project's branch rule. Before, any failing name left a valid plan
undispatched. This is an owner decision, and it is on the
mandatory-note list, since the planner's line is delegate output that reaches
`git` commands.

## Decisions

- **Fell back only inside the safe shape.** A planner's line that breaks the
  safe shape may carry text from the issue, so it still leaves the unit out,
  and `branch-line-shell-characters` still forbids building another name for
  it. A line that breaks only the project's rule, such as too many words, can
  still echo issue text, but nothing runs with it: the planner's name stays in
  the state file, and only the built name reaches `git`. Rejected: falling
  back for every failing line, which would hide a planner that echoed shell
  characters.
- **Checked the built name too.** It passes through the same rule and safe
  shape, and a built name that fails leaves the unit out as before. The issue
  title is untrusted, so the orchestrator slugs it rather than copying it.
- **Kept the mechanical check separate.** A script that checks branch names
  for planners and the orchestrator is #589. This change covers the
  orchestrator's response to a failing name until it lands.

## Evidence

In the 2026-12-01 fixit batch, #454's planner wrote a branch with a type the
rule doesn't allow, then corrected it to a five-word slug. The branch check
left #454 not dispatched, though its plan passed every other check.

## Refute-First Findings

One fresh-context reviewer tried to prove the change wrong before commit. It
found no blocker.

- **Confirmed and fixed:** the command ban didn't name the planner's slipped
  name; "record both names" had no destination; the name-building list
  in Queue Only Startable Plans missed the fallback; and this note claimed a
  safe-shaped line carries no issue text.
- **Disproved:** the fallback doesn't conflict with
  `branch-line-shell-characters`, since that case's line fails the safe
  shape. A safe-shaped name can't break out of a quoted `git` argument.
- **Deferred:** nothing checks that branch names are unique across a batch.
  This predates the change, and a built name makes a clash no likelier than
  a planner's.

## Revisit When

- #589 lands, and planners check their own names before reporting; the
  fallback may then never fire.
- A planner's slip turns out to signal a bad plan, not only a bad name.

Related note: `2026-12-01-1206-branch-shape-holder-standing.md` (#567), which
set the safe shape and still governs a name outside it.
