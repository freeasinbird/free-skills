# Hold a Stacked Unit in tracker-refresh.sh

`tracker-refresh.sh` now holds every open unit whose Dependencies field stacks
it on something, and names it under `left` as `stacked-on line in Dependencies`.
The contract is in issue #525, where the owner's options are recorded.

## What It Replaces

The [2026-10-14 refresh note](2026-10-14-1502-tracker-refresh-command.md)
decided that `stacked-on` doesn't gate a start. That assumed nothing else read
the startable set. Now a drift check, `standup`, and `plan-and-handle` start
work from it, and Freeside's own start rule holds a stacked unit whose base PR
closed unmerged. `merges-after` and `exclusive-with` still don't gate a start.

It also replaces the part of the
[tracker batch note](2026-11-18-1111-batch-from-tracker.md) where the batch
itself dropped units stacked on a dead base. The script now leaves those units
out first. The batch and `standup` keep their own check behind it, because a
note can word a stack in a way the script doesn't read.

## Decisions

- **Chose holding the unit over applying the base-PR rule.** The rule needs the
  base PR's state, its head branch, and the unit's own child PR. The child-PR
  part is Freeside's rule, not the shared format's. Holding is safe in every
  state, and its cost is small: of Freeside's 2,161 issues on 2026-11-29, no
  open one changes its answer.
- **Chose it over a header note that projects check stacked units by hand.** A
  caller that misses the note would still list and start the unit.
- **Chose a text check beside the parser over gating the parsed keys.**
  `stacked-on PR #12: feat/x`, the shape Freeside allows, never parsed as a
  reference, and `none, stacked-on PR #12` read as no dependency. Entries hold
  on anything but `none`. Notes hold only on a PR, a reference, or a token with
  a slash, because real fields say "No `merges-after`, `stacked-on`, or
  `exclusive-with`".
- **Chose to let the hold's own cases over-hold.** `(no stacked-on)` inside an
  entry line holds, and the `left` list names the unit. A missed stacked unit
  is the failure that matters.
- **Chose a line's own words over the line above it.** A hard wrap can put
  `stacked-on` at the start of a line. Whether that line is an entry is decided
  from what follows the relation, because a rule on how the line above ended
  missed real entries. A lead's paragraph is split at entries, list items, and
  closing punctuation, since the parser joins it.
- **A project's own rule still goes through `--edited`**
  ([write command note](2026-11-05-1057-tracker-write-command.md)). An agent
  that checked the base PR can add the unit back on the two startable lines.
- **The owner starts a held stacked unit by number.** `Plan and handle #N` still
  runs one whose base PR is open or merged, because a listed request doesn't go
  through the script. `standup` gives the owner that request to paste.

## Evidence

A run of the old and new parsers over all 2,161 issue bodies changed the answer
for seven, all closed and all stacked. No issue that held stopped holding.

Seven pre-push review rounds found shapes the text check read wrong: missed stacks
in leads and wrapped lines, and false holds on bare mentions. Rounds 3 to 5
mostly cited lines an earlier round had added. Round 4's fix replaced the rule on
the line above instead of widening it, and round 5's excludes each bare mention
on a line instead of only the first. It was then checked two ways:

- **Shapes:** 1,716 generated fields (case, spacing, indentation, markup, order,
  and nesting), with none wrong. The script before this change misses 972.
- **Wraps:** 22 sentences wrapped at every space in seven layouts, 819 fields.
  One sentence is wrong in three of them, kept below.

Round 6 found that limiting the prompts' own base-PR check to units the script
didn't read, as the plan asked, dropped protection that a prose stack has today.
Both prompts keep the check.

The reviews also showed that standup's pasted request would replan a planned
unit, and that the hold hides a fence, an owner-run class, and an unmerged
`starts-after`. The prompts that let someone start the unit anyway now name
those checks. These shapes stay as they are:

- **Declined: a list of words that may precede the target.** A note that says
  "stacked-on the open PR #12" or "stacked-on issue #12" isn't held, because the contract says "followed
  by" and any list of words leaves more out. An entry holds on every word.
- **Kept: an entry's own trailing note is part of the entry.** A merged
  `starts-after` followed by "No stacked-on." on the same line holds, by the
  contract's entry rule.
- **Kept, over-holds:** an entry with nothing after `stacked-on`, a list of
  relations ending in `: none`, and a token such as `parent/child` in a note.
  None can be told from a real target without guessing, and `left` names each.
- **Kept, a miss:** "merges-after #10 and stacked-on topic" wrapped before "and"
  isn't held. Its second line begins with no relation and names no PR, reference,
  or slashed branch, so the contract doesn't hold it.
- **Kept, an over-hold:** a wrapped line that begins with `stacked-on` is an
  entry by the contract, so `Reverse: #12 is` wrapped before `stacked-on PR #13`
  holds #13. So does "No merges-after or" wrapped before "stacked-on dependency".
- **Kept, a miss:** a branch whose name begins with `none`, such as
  `stacked-on none/x`. No such branch is known.
- **Kept, hidden lines:** `stacked-on PR #12` inside an HTML comment in the
  section holds, as the parser already reads hidden lines there.

Revisit when stacked units become common enough that the base PR's reads are
worth their cost.
