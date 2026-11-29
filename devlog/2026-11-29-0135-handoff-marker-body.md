# Move plan-and-handle's Handoff Marker into the PR Body

`plan-and-handle`'s handoff marker is now a hidden HTML comment in the PR's
body, in a `v2` form that names the head and the time of the first handoff.
The contract is in issue #533. The owner decided that a unit's PR gets no
comment for the orchestrator's sake.

## What It Replaces

From the [handoff wake note](2026-11-28-1325-tested-handoff-wake.md), #521:

- **The PR comment as the handoff signal.** It told a person reading the PR
  nothing, and each later push asked for another one. The rest of its reasoning
  stands: a green PR isn't a handed-off unit, and a push voids the marker.
- **The author check, and with it the reason to read REST for author IDs.**
  REST stays, because one read gives the head, the head's repository, and the
  body. The marker can't be matched against a head from another read.

## Who Can Write the Signal

The PR's author and any account with write access to the repository can edit
the body. No author is checked. That's enough, because the marker protects
only a concurrency slot: a forged one starts one more implementer early or
records a wrong "ready for review". It approves and merges nothing, and
landing still needs the `approved` label. The marker must name the current
head, and the head must be in this repository, so a fork's PR never counts.

The author need not have write access. On a public repository, an account
with read access can open a PR from a branch that already exists there, and
its body could carry a marker for that branch's head. `v1` allowed this too,
since the author could comment on their own PR. The issue accepts the PR's
author without naming that case, and the harm is the same slot, so the code adds no guard and the text claims no protection from other
accounts.

## Decisions

- **Chose the PR's body over a commit status.** `land.sh` counts statuses as
  CI, so a success status on a head with no other CI would read as passed.
- **Chose it over a ref holding the head SHA.** A ref has no author or time,
  and something has to delete it.
- **Chose it over the thread's final message alone.** Only the forge covers
  implementers on other machines.
- **Chose a time in the marker over GraphQL `lastEditedAt`.** Any later body
  edit moves that.
- **Chose to keep `at` across pushes.** Standup's review wait starts at the
  first handoff, as before.
- **Chose to accept any `at` text without `<` or `>`,** wider than the plan's
  `[0-9TZ:-]+`. The time only feeds the tuning record, so a fraction or an
  offset in it shouldn't cost a handoff.
- **Chose to ignore `v1` markers.** A batch running during the upgrade falls
  back to `STOPPED`, or the owner's word.

## Refute-First Findings

A fresh-context reviewer tried to free a slot early, lose a handoff, or find a
test that passes with the behavior broken.

- **Confirmed, fixed:** The plan's definition ended "no other account's PR or
  text frees a slot". The read-only author above makes that false. Two public
  PRs, flutter/flutter#128795 and #128597, have the repository's own `stable`
  branch as head and an author with no association. The definition now says
  who can write the marker and what a forged one does.
- **Confirmed, fixed:** A script that swallowed a failed comments read passed
  the suite, and so did one that took any text after the SHA as the time.
  Any read the test doesn't serve now fails a case, and other text has one.
- **Confirmed, fixed:** The state file's fallback covered a missing `at`, but
  not one that isn't a time.
- **Declined:** A time filled in with its angle brackets kept doesn't match.
  The thread's stop frees the slot.
- **Disproved by a check:** Dropping the head match, the closed-comment form,
  the `v2` check, the null-body guard, or the draft or fork check each fails a
  case. In `gh`'s own jq, a head that isn't hex either doesn't match or
  fails the read.
- **Disproved by a check:** The marker reaches no commit message here. Merge
  messages are title-only, squash is off, and `land.sh` passes an empty body.

Revisit when the marker guards more than a concurrency slot, or when bodies
that lose it stall real batches.
