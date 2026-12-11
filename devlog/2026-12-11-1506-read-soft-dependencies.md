# Read Soft and Additive-Overlap Dependencies

`tracker-refresh.sh` now accepts a project's `soft` and
`expected additive overlap` Dependencies entries as stated relations that gate
nothing, instead of holding the unit as unparseable. The owner asked for the
fix after straylight-ai/straylight#405 sat held on `soft: #400`, although
Straylight's AGENTS.md lists both relations in its Dependencies vocabulary and
the shared tracker format already draws soft dependencies as dotted arrows.

## Decisions

- **Chose an exact whole-line match over a prefix match.** The first version
  accepted any line that began with `soft` or `expected additive overlap` and
  named no `starts-after`. A refute-first review showed that it dropped
  prerequisites written another way, such as `starts after #11`,
  `blocked by #11`, or a mid-line `Blocker`, and that prose opening with
  "Soft" counted as an entry. Matching only the vocabulary's own shapes keeps
  the parser's fail-closed rule: anything else on such a line parses as
  before, and usually holds the unit.
- **Counted soft lines in a section only as list items.** A non-item line
  stays a note, as other prose does, because a bare paragraph can continue
  on indented lines the section parse doesn't join. A lead paragraph is
  matched whole, so a continuation breaks the match and holds the unit.
- **Kept the relations out of `parse_entry`.** Neither relation gates a
  start, so a combined line such as `starts-after #10, soft #11` still holds.
  Projects write each relation on its own line, and supporting the combined
  form would widen the shapes the gate must reason about for no current user.
- **Kept the overlap path loose, except for `#`.** The path is any token
  without blanks or `#`. A pre-push review showed that allowing `#` let
  `expected additive overlap on starts-after:#11 with #12` hide a
  prerequisite; with no reference in the path, no prerequisite fits there.
- **Left prose prerequisites beside an entry alone.** A section with one
  accepted entry and a prose line such as "This also waits for #11" is
  startable. A `merges-after` entry already behaves this way, so this change
  extends an existing gap to soft entries rather than opening one.

Revisit when another project's Dependencies vocabulary adds a relation, or
when a project writes a soft relation on the same line as a gating one.
