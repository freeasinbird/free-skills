# Recheck Handed-Back PRs Through the Existing List

For #656, fix-handed-back-prs rereads every PR it changed before its final
table, because a landing batch can hand a PR back again while the run works
on another. Two decisions shape the recheck.

## Reuse list-handed-back.sh, Not a New Script

Chose `list-handed-back.sh --pr <n>` over a dedicated recheck script. The
list is already read-only and tested, and Swap already uses it to spot a
newer hand-back. Its `left_out` entries now carry the PR's `state`,
`head_oid`, and `labels`, and the result carries `read_at`. One call then
answers every question the recheck asks: a new hand-back, a new head, a
merge, a closure, or another label change. A second script would have
duplicated the PR read, the landing-record read, and their guards.

Label names come from the forge, so they now reach the script's JSON. They
pass through `json_escape`, the same `labels_json` that `reapprove.sh` used;
that helper moved into `handed-back-lib.sh` so both scripts escape label
names one way. A test pins a label holding a quote.

## Keep Labels as the Run's Action and Add Now

Chose a separate `Now` column over rewriting `Labels` to the current state.
`Labels` still says what this run did (`re-approved`, `ready for
re-approval`, or `hand-back kept`), and `Now` says what the final read
found, with its time. Folding both into one cell would hide either the
run's own write or the forge's later change, and the incident behind #656
was exactly a table that showed the write as the current state. A failed
final read says so and is never shown as `as left`.

The recheck writes nothing. A new hand-back is a new decision, so it gets a
recommendation for a new run, not a swap in this one.

## Refute-First Findings

- **Moved `labels_json` changes nothing: disproved by a check.** A
  3,000-case generated comparison of the old and new helper found identical
  output, always valid JSON.
- **A still-handed-back PR had no labels to compare: confirmed, fixed.** A
  fresh-context review found that only `left_out` entries carried `labels`,
  so the Recheck couldn't flag a label change on a PR left under
  `handed_back`. Those entries now carry `labels` too.
- **A backslash in a label name comes out doubled: confirmed, allowed.**
  jq's `@tsv` in the shared `PR_ROW` escapes it, and `json_escape` escapes
  it again. `reapprove.sh` already reported labels this way, and both
  scripts agree, so the Recheck compares like with like. Fixing it changes
  `reapprove.sh` output and `has_label`, which #656 rules out; it's tracked
  as #660.

Revisit when the owner wants merged PRs surfaced above the table; only the
Report order would change.
