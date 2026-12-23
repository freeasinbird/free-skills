# Keep Trackers Current When They Arrive After Setup

Issue #699 carries the contract. On 2026-12-23, a private project's first
tracker, opened two days after agent-setup ran, still listed a merged unit as
startable after cleanup reported `RESULT complete`. The project had no
`Post-merge obligations` record, and nothing said so.

## Decisions

- **Chose to write the record in every setup over writing it when trackers
  exist.** Trackers often arrive after setup, and nothing adds the record
  then. Writing it early costs nothing: the template already calls zero open
  containing trackers a valid result. Update offers a missing record, a
  missing `docs/tracker-format.md`, or both as one decision.
- **Chose a report over silence when the record is absent.** This narrows
  `2026-08-15-1327-merge-cleanup-project-obligations.md`, which kept a stable
  absence silent. That note assumed a project without a record has nothing to
  reconcile, and the first tracker breaks the assumption. Its write rule
  stands: without a record, cleanup edits no tracker, and the lookup's result
  is never an obligation or a known containing tracker.
- **Rejected the report alone.** It would have been the smaller change, but
  every project's first tracker would still go stale once.
- **Chose cross-references over a label search.** GitHub records one on an
  issue when another issue's body lists it. agent-setup offered the `tracker`
  label only to projects that already used trackers, so a search would miss
  the case this change is about. This narrows
  `2026-11-18-1847-tracker-label.md`, which had skills read only trackers that
  a record or request names. Its label rule stands: no tooling selects a
  tracker by label.
- **Named a tracker even when the unit's box is ticked.** A tick doesn't show
  that **Startable now** was refreshed; #271 records that failure.
- **Printed issue numbers only.** Anyone who can open an issue can write a
  title or body, and gh's error text can carry a response. Such a person can
  still get their own issue named in the summary by listing the closed issue
  under `## Units`. That costs a misleading line and authorizes nothing.
- **Stopped counting `docs/tracker-format.md` as evidence of trackers.**
  Every setup now writes it, so its presence can't open the claim-record
  offer. Tracker issues that list work units still can.

Revisit when merge-cleanup gains a scripted lookup of containing trackers for
projects that have a record, since one script could then serve both.
