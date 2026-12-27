# Cleanup Behavior Export

Issue #732 moves merge-cleanup's tracker refresh into three AWK evaluators
that another program can run, and shares one guidance file with `SKILL.md`.
The issue and its plan set the interface. The agent made the choices marked
below while porting.

- **One set of evaluators over a copy for consumers.** `tracker-refresh.sh`
  runs the exported files itself, so a consumer and the standalone tool can't
  compute different refreshes. The cost is that a copy of the script alone no
  longer runs.
- **Three evaluators over one with a mode.** A caller must read each unit
  between listing the units and refreshing the tracker. Separate programs
  give each step its own required facts.
- **The caller decides "merged."** That rule needs a close event and
  sometimes a permission read, which an evaluator can't make.
- **The stack hold stays the default.** The standalone script passes `hold`
  and no evidence. A caller lifts the hold only with `proven-base` and a row
  for that unit, and nothing else about the unit is waived.
- **The C locale for everyone.** The contract runs evaluators that way, so
  the script does too. Results no longer depend on the caller's locale.
- **Refused input holds a unit but stops a tracker (issue).** A control
  character in one unit's body can't be allowed to block every other unit. In
  the tracker's own text it can hide what a write would keep.

Choices the agent made:

- **Unreadable structure is reported before missing evidence.** A caller
  can't fix a malformed tracker by reading more issues.
- **A unit with more than 998 records is held.** Its output would otherwise
  pass the contract's 1,000-line bound and stop the whole run.
- **A quoted heading is still cut at its first tab.** The old shell loop did
  that by accident of field splitting. Keeping it leaves every status line
  the same.
- **A new stack hold names its cause.** `stacked-on base closed without
merging` and `stacked-on base merged but its retarget is pending` need
  different fixes from the owner.
- **Proof of a base lifts only a plain stack entry.** The parser never reads
  a `Blocker` that continues a `stacked-on` entry, because the stack hold
  always covered it. Lifting that hold would have made the unit startable.
  Recording the blocker instead would have changed the standalone script's
  hold reason, which the issue fixes. An entry that says more than its base
  stays held under `proven-base`.

The lint forced a rewrite of nearly every regular expression, so passing
tests weren't enough evidence. The old and new programs were also compared on
thousands of generated Dependencies fields and trackers, under four AWK
versions. They matched, except where the old program reported one of several
ambiguous nodes in an order AWK leaves undefined. The new one follows Units
order.

Chart scanning is quadratic in newer BWK `awk`, as it was before. A chart that
fills GitHub's 65,536-character limit took about five seconds there, inside
the check's ten.

An independent review before the push found that lost blocker and two more
defects. A state read for a prerequisite outlived a newer read of the same
unit, and an old BWK `awk` dropped the text after a NUL in a batched read. A
second pass found prerequisites that lifting could still lose, on the lines
beside a stack entry, and a failed fact write that could cut the tracker
short. A third found one in a parenthetical, and a failed copy of a unit's
body that prefetching could cache. A fourth found one in a subheading and one
in a link, and a scan for control characters that passed when `tr` failed. A
fifth found one in the field's own title and one beside the unit's own number.
A sixth found one behind a space inside backticks. A seventh found "starts
after" split across two lines, and a cache name that a failed `tr` could
empty.

All are fixed. Listing the places a prerequisite can hide kept missing some,
so the program now works the other way. It strips the entries it reads from
the start of each line. If the rest of any line mentions a blocker,
`starts-after`, or an issue number, the hold stays. This also holds some
harmless notes, such as one that names a neighbor issue. That costs a caller a
manual look, while a lost prerequisite would start work too early.

The strip and the parser must see the same text. Any entry the strip removes
then starts a line the parser also reads as an entry, so a `starts-after` in
it is recorded or the unit is held. Cleaning the text a second time broke
that once. Neither a sweep of 23,004 mixed fields nor 72,000 random ones found
a prerequisite that lifts.

Two findings were declined. The script doesn't check the shape of text its
own evaluators print, since they ship with it. An evaluator that fails while
bodies are prefetched runs again in the main loop, whose result decides.

Revisit the stack rule when a project's own rule needs more than a base and a
retarget result.

Follow-ups: #737, #739
