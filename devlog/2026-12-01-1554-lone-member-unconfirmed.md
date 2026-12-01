# Keep a Lone Council Member's Unconfirmed Claims at Rung 3

Issue #423. Council's Rung 3 Contract kept a lone completed member's
confirmed findings and said nothing of its unconfirmed claims or follow-ups.
Findings Mode says an unconfirmed claim isn't dropped and isn't counted, so a
rung 3 findings report lost exactly what that rule protects. The contract
now keeps the lone member's review and reports all three lists, as the
Findings Contract does.

## Decisions

- **Chose to report all three lists over keeping confirmed findings only.**
  Findings Mode already sorts every claim into confirmed, unconfirmed, or
  follow-up, and callers already have rules for each list at rungs 1 and 2.
  Dropping two of them at rung 3 made the reported result depend on how many
  members finished, not on what was found. The "single review, not a
  council" label already marks the reduced independence, so the lists need
  no extra caveat.
- **Chose to change only council's contract over editing callers.** No
  caller acts on rung 3 lists differently from rung 1 or 2 lists. Hill-climb's
  review rounds fix the round's confirmed findings and already receive the
  other two lists.
- **Pinned the two sentences with a regression test.** A later reword that
  drops the lists or the "single review" label fails
  `scripts/test-council-rung-3-contract.sh`, which CI runs.

The issue's original trace ran through pre-push review. That path no longer
exists: `2026-11-19-0528-pre-push-without-council.md` dropped council from
pre-push review by default. The defect still reached any findings-mode
caller, such as a user's "council this" or hill-climb's review rounds.

Related: `2026-11-18-2250-lone-member-findings.md`, whose revisit condition
("when council's Rung 3 Contract changes what it reports for a lone member")
this change meets. Its pre-push rule was already removed, so nothing there
needs revising.

Revisit when council's Findings Contract changes its lists.
