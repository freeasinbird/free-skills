# Check Who Last Shaped a Unit's Start

Before each implementer launch, `plan-and-handle` now checks who last edited
the issue body and where a stacked unit's base PR lives. The implementer runs
the body check again before it claims and before it hands off. Contract: #566.
This is on the mandatory-note list, since it decides which forge-returned facts
an agent trusts.

## Decisions

- **Chose the last editor over the author alone.** The body is the contract,
  and its author can edit it at any time. GraphQL's `editor` and
  `lastEditedAt` name who shaped the current text. `editor` is null until the
  first edit, so a never-edited body falls back to its author. A set
  `lastEditedAt` with a null `editor` fails, since the forge can't name who
  wrote that text. Rejected: the author alone, which passes a writer's issue
  that a stranger later rewrote.
- **Accepted that a writer's edit adopts the whole body.** The last editor
  launders earlier edits: a writer who edits after a stranger makes the body
  pass. Tracking every revision's author would need the edit history, which
  the skills don't read elsewhere.
- **Chose to check at launch, not before planning.** Planning rewrites the
  contract, and the planner treats outside text as a report (#564). Checking
  unplanned units would hold every outside author's bug before a writer could
  shape it, against #564 and #569. So standup checks only Planned units, and
  fixit's recheck keeps its title-and-body match and adds no editor test.
- **Chose a writer's edit, not the owner's words, to clear a body hold.** The
  implementer reads the forge, not the chat, so an owner's "start it anyway"
  can't reach its check. Sprint asks the owner to request the recheck, since a
  body edit wakes nothing.
- **Skipped the stacked-base test for merged bases.** A person merged it. An
  open base qualifies only when its head is in this repository and its author
  can write here, because the implementer branches from that head.
- **Stated the rule twice on purpose.** `§contract-standing` holds the rule,
  and the kickoff's `Contract:` line restates the body check in full, because
  a route 1 thread gets only its kickoff and may not reach the skill's
  references. A later edit to one must change the other.
- **Kept #556's occupancy reread out.** It sits at the same launch point, but
  #556 decides it.
- **Accepted that bot editors hold a unit.** A bot account fails the
  permission read, so a bot's body edit holds the unit until a writer edits
  it.

## Refute-First Findings

One fresh-context reviewer tried to prove the change wrong before commit. It
found no blocker: every launch route passes through the launch check, and
every failed read fails closed.

- **Confirmed and fixed:** the `Contract:` line left out the null-account
  cases, so an implementer could fall back to the author. A failed read
  cleared only on a body edit, which asked the owner to fix a server error.
  The handoff recheck missed a replaced marker. A stack that names an issue
  wasn't resolved to its PR. Standup's start checks for an untracked unit
  skipped the body check. One §tracker sentence still let an open base pass
  unchecked. Standup had no rule for a missing `§contract-standing`; it now
  fails closed.
- **Disproved by a check:** `editor` is the newest editor, not the first
  (matched against `userContentEdits` on public repositories). A title-only
  rename leaves `editor` and `lastEditedAt` null. A missing issue makes the
  GraphQL read exit 1, so it can't pass silently. No route skips the launch
  check: added units, a sprint's kept-open batch, and fixit units all pass
  through Start Each Implementer.
- **Allowed by decision:** bots that edit issue bodies hold every such unit.
  Older eval cases that omit editor facts stay as they are; the grader fills
  unstated forge facts by the suite's existing convention.

## Revisit When

- Bot body edits, or a forge change that makes title edits set `editor`, make
  false holds common.
- The forge's GraphQL API drops or renames `editor` or `lastEditedAt`.
- #556 merges with a different launch-time read; keep the two side by side.
- #568 copies this rule into the canonical conventions; keep the wording one.
