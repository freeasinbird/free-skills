# Merge PR Title Read Into land.sh Post-CI Reread

Chose to read the PR title inside `phase_land`'s post-CI `gh pr view` reread
as a raw first output followed by the tab-separated state line, over keeping
a separate `--json title` call in `phase_merge` or adding `title` to the
`@tsv` row. This removes one forge round-trip per landing while keeping the
merge commit subject byte-identical and preserving every landing guard.

## Decisions

- **Kept `title` out of `@tsv`.** `@tsv` escapes backslashes as `\\` and tabs
  as `\t`, which would alter titles before `gh pr merge --subject`. Printing
  `.title` as a separate jq output leaves backslashes, quotes, tabs, spaces,
  and non-ASCII bytes untouched.
- **Printed `.title` before the `@tsv` line.** Command substitution strips
  trailing newlines from the full output. With `.title` first, an empty or
  `null` title leaves a leading empty line before the non-empty `@tsv` line,
  so splitting on the last newline yields an empty title that trips the
  existing empty-title guard. Printing `.title` last would let an empty
  title disappear under command substitution, risking a split that feeds the
  state line into `--subject`.
- **Rejected single-line reread output before parsing.** Because the filter
  always emits two outputs, an output with no newline indicates a malformed
  read and fails closed with `LOOKUP_FAILED pr-view` before any merge guard
  or `--subject` use.
- **Stripped trailing newlines from the extracted title.** Standalone
  `$(gh_read ... --jq .title)` strips trailing newlines via command
  substitution. Stripping trailing newlines with a `case` loop preserves that
  exact behavior so newline-only titles and `null` followed by a newline
  still fail the empty-or-`null` check instead of slipping through.
- **Branched `phase_merge` on argument count (`$#`), not non-empty `$1`.**
  `land` always passes the reread title, even when empty, so an empty title
  fails closed as `LOOKUP_FAILED title` without triggering a second read.
  Standalone `merge` passes no argument and keeps its own `--json title`
  read.
- **Accepted one result-code change on read failure in `land`.** When the
  post-CI reread fails, `land` reports `LOOKUP_FAILED pr-view` rather than
  `LOOKUP_FAILED title`, since both fields now come from the same read.
  Standalone `merge` still reports `LOOKUP_FAILED title` on a title read
  failure.

## Refute-First Pass

- **Disproved title or decision drift (old vs. new equivalence):** compared
  `origin/main:skills/land-approved-prs/land.sh` against the updated script
  over 301 titles (41 targeted edge cases plus 260 seeded random combinations
  spanning backslashes, quotes, tabs, leading and trailing spaces, embedded
  and trailing newlines, CRLF, leading hyphens, shell test operators like
  `-n` and `!`, fake state lines, non-ASCII UTF-8, `null`, and empty) in both
  `jq -r` mode and `gh` 2.108.0 gojq null-prints-empty mode. All 602 `land`
  pairs and 42 standalone `merge` pairs matched on exit code, result line,
  and exact `--subject` bytes, with zero extra `--json title` reads in
  `land`.
- **Confirmed real `gh` 2.108.0 `--jq` formatting:** ran the filter shape
  through `gh` 2.108.0 directly across normal, `null`, empty, backslash,
  quote, tab, embedded/trailing newline, newline-only, and `null\n` inputs.
  `null` and empty both emit a leading empty line before the `@tsv` row, and
  raw strings stay unescaped.
- **Disproved malformed-output subject leak:** fed five single-line or empty
  reread payloads containing no newline into `land`; all five exited 4 with
  `LOOKUP_FAILED pr-view` and made no `gh pr merge` call.
- **Disproved guard-order drift:** verified that retarget (`base-moved`),
  closed PR (`pr-not-open`), and head mismatch (`oid-mismatch`) still fire
  ahead of `LOOKUP_FAILED title` when a post-CI reread also returns a `null`
  title.

Revisit when GitHub's `gh --jq` changes how it formats `null` outputs or when
`phase_land` adds another free-form text field to its post-CI reread.
