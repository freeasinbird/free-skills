# Stop babysit-pr on a conflicting PR

`babysit-pr` now hands a conflicting PR back instead of waiting out its cap
(#545). GitHub runs no `pull_request` workflow on a conflicting PR, so a wait
for checks or a review had nothing coming. The watcher reports
`MERGE_CONFLICT` with exit 4, and the `none` path reads the merge state
beside its head and check reads. The rule lives once, in
`references/detection.md` §merge-conflict.

## Decisions

- **Chose reviewer activity over a conflict in the same poll.** A conflict
  outranks `CLEAN_PASS` and `CAP_EXPIRED`, but not `REVIEW_ACTIVITY`. The
  rebase push that resolves a conflict moves the baseline, so findings the
  caller never read would fall before the next watch's window. Reporting the
  conflict first would lose them; reporting the activity first only delays
  the conflict by one round, since the next watch reports it.
- **Made the conflict wait for complete activity scans.** The plan let a
  conflict report from the count query alone, with a notice when a scan had
  failed. A pre-commit review showed that this loses the same findings: a
  failed comment scan hides a comment, and the caller hands back. The
  watcher now retries instead, as it does before a clean pass. At the cap,
  a conflict still outranks `CAP_EXPIRED`, flagged on stderr as partial.
- **Chose a prose merge-state read on the `none` path over a checks-only
  watcher mode.** The `none` path waits with `gh pr checks --watch` and
  delayed reads, never `watch-review.sh`. A `--checks-only` mode would give
  it a tested detector, but it would grow the watcher a second job and a
  second report set for one extra field. Adding `mergeable,mergeStateStatus`
  to the existing head read and delayed reads costs nothing new.
- **Read the merge state in the watcher's existing count query.** It adds no
  API call. A missing field, or any value that isn't an enum name, reads as
  `UNKNOWN`, so old fixtures and odd responses never count as a conflict and
  never reach the report's JSON raw.
- **Kept `UNKNOWN` and `BEHIND` out.** GitHub computes `mergeable` lazily, so
  `UNKNOWN` right after a push means "read again." Under this project's label
  landing, a behind branch is expected at handoff and carries no action.

Revisit when host PR event watchers (#546) can deliver merge-state changes
directly, or when a caller needs `BEHIND` reported.
