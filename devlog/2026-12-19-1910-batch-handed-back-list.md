# Batch Multi-PR Reads in `fix-handed-back-prs`

For #676, `list-handed-back.sh` now accepts repeatable `--pr <n>` flags so
multi-PR runs share setup instead of repeating it per PR, and `SKILL.md` trims
prose duplicated by the scripts' `--help` headers. This builds on
[2026-12-16-1438-handed-back-recheck.md](2026-12-16-1438-handed-back-recheck.md).

## Ordering, Deduplication, and Timestamp

Chose caller-preserved order with exact-duplicate skipping over sorting or
last-flag-wins. Keeping the order named within `handed_back` and `left_out`
lets callers map results back predictably. Validating each `--pr` value
immediately prevents a valid later flag from hiding an invalid earlier one,
and skipping exact repeats avoids redundant `gh pr view` calls without
changing semantics.

Chose recording `read_at` right before the first PR row is read over recording
it after. Named PRs are read sequentially, so their rows can reflect different
moments. Taking `read_at` at the start gives a lower bound on the observation
window across the whole batch.

## Whole-Call Failure and Recheck Recovery

Chose failing the whole `list-handed-back.sh` call (`LOOKUP_FAILED`, exit 4,
no `OK list` line) over embedding per-PR errors inside a successful JSON
result. Keeping `OK list` atomic preserves the existing schema and stops
callers from treating an incomplete list as complete.

In `SKILL.md`'s `Recheck`, chose retrying once per PR when a multi-PR call
returns `LOOKUP_FAILED` or no result line, while treating `STOP` as a
whole-call failure with no retry. One unreadable PR then marks only its own
row `final read failed` without losing the other PRs' final states, whereas a
`STOP` guard (such as a bad landing record or remote mismatch) applies to
every PR alike. All four comparisons, the `reapprove.sh` reversal exception,
the no-write rule, and the separate `Labels` and `Now` columns stay intact.

`List` keeps the whole-call stop on `LOOKUP_FAILED` without a per-PR retry:
before triage starts, failing closed surfaces a mistyped or unreadable named
PR immediately rather than silently proceeding on a partial set.

## Keep Swap's Pre-Swap Check Per PR

Chose keeping `Swap`'s `list-handed-back.sh --pr <n>` check single-PR, right
before each PR's `reapprove.sh`, over batching it across PRs. Earlier swaps
and waits take time during which another landing batch or person can replace a
later PR's hand-back. A batched read taken up front would be stale by the time
the later swap runs.

## Refute-First Findings

The script trusts fields returned by `gh pr view` across multiple PRs, so the
returned-object boundary was checked against adversarial inputs and compared
against the pre-change script:

- **Multi-row `gh pr view` reply truncated by `pr_row`: confirmed, fixed.**
  `handed-back-lib.sh`'s `pr_row` uses `read -r`, which reads only line 1.
  `read_named_pr` now scans every line of `gh pr view`'s output, rejects a
  second nonempty row with `LOOKUP_FAILED pr-read`, and emits no `OK list`.
- **Wrong-number or cross-PR reply on a later `--pr`: disproved by a check.**
  Each reply is checked against its requested number via `pr_row "$pr" "$ROW"`
  before classification; returning another PR's valid row on the second `--pr`
  exits 4 with `LOOKUP_FAILED pr-read` and no `OK list`.
- **Behavior drift on single-PR and unnamed calls: disproved by a check.**
  Differential runs of the old and new `list-handed-back.sh` across 12
  unnamed, single-PR, malformed-field, and invalid-argument cases matched in
  exit code, `OK list` output (ignoring `read_at`), and failure result lines.
  Validating named rows before printing human headers avoids stray
  `landing record:` lines before a `LOOKUP_FAILED pr-read` exit.
- **Repeated setup on multi-PR calls: disproved by a check.** Tracing
  `--pr 2 --pr 1 --pr 3 --pr 2` with wrapped `git` and `gh` confirmed one
  default-branch read, one `git fetch`, one landing-record read, one worktree
  scan, and three `gh pr view` calls (one per distinct PR).
- **Mid-classification failure leaking `OK list`: disproved by a check.**
  Failing the second PR's timeline read after the first PR qualified exited 4
  with `LOOKUP_FAILED timeline` and emitted no `OK list`.

Revisit when `reapprove.sh` enforces `--handed-back-at` directly (removing the
need for `Swap`'s separate pre-swap list call) or when multi-PR batches grow
large enough that sequential `gh pr view` calls become a bottleneck.
