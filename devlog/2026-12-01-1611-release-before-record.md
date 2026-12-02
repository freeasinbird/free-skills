# Release the Landing Lock Before Reading the Record

`list-ready.sh --release` now runs right after remote resolution, before the
forge read and the landing-record parse. A batch whose record broke mid-run
can free its own lock. Contract: #452. The #436 note
(`2026-11-20-2258-landing-record-reader.md`) deferred this move here. A note
is mandatory because release deletes the lock ref and the push-log files.

## Decisions

- **Chose moving release over tolerating a bad record in release.** Release
  needs only the remote and the lock ref. Moving it makes the record and the
  forge irrelevant to it, so no record stop can block it. Rejected: parsing
  the record and ignoring its stops in release mode, which keeps a forge read
  and a fetch that release never uses.
- **Chose `"stale_minutes":null` over a default age.** Release reads no
  record, so it can't know the project's stale age. Reporting the 240-minute
  default could contradict a project that records another value. The stale
  check is skipped when the age is unset, so release never reports
  `lock-stale`; it reports `lock-held` for any foreign lock.
- **Kept the repository-name check on the remote.** Release no longer
  confirms `$REPO` through the forge. It still refuses a remote whose fetch
  or push URLs don't name `$REPO`, and the lock lives on that remote, so the
  forge read added nothing for release.
- **Kept the `gh` presence check (exit 69) for release.** The contract lists
  dropping it as a non-goal, though release no longer calls `gh`.

## Refute-First Findings

One fresh-context reviewer (Claude Opus 5.5, the author's provider) tried to
show the reorder deletes a foreign lock, deletes outside the push-log
directory, or changes `--run` or `--pushed`. No instruction allowed sending
the change to another provider.

- **Disproved by a check:** a foreign lock can't be released. The ownership
  check is unchanged, and an old-versus-new run of the full matrix differed
  only on the new bad-record cases and the revised validation case.
- **Disproved by a trace:** deletes stay inside `PUSHLOG_DIR`. The run-id
  shape check is unchanged, and `PUSHLOG_DIR` is set before release runs.
- **Disproved by a check:** `--run` and `--pushed` keep their order. The
  record parse still sets the stale age before any lock code runs, and the
  existing matrix passes unchanged.
- **Confirmed, fixed:** the race where another run takes the lock between
  release's read and its delete had no test. A server `pre-receive` hook now
  moves the lock as the delete arrives. The case fails without the stale-age
  guard, which would otherwise print an empty integer test error.
- **Allowed by an explicit decision:** release now also proceeds past
  `unsupported-mechanism` and a failed repo read. The ownership check and the
  lease still guard the delete.

## Revisit

Revisit if release ever needs a record value, such as a per-project lock ref
name; it would then have to read the record again and tolerate its stops.
