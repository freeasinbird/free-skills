# Review Brake

## §review-brake

A review brake stops new implementers while too many PRs wait on the owner.
It's optional: use it only when the request gives a number, such as "review
brake at 12" or "pause at 12 PRs waiting on me". With no number there is no
brake, and nothing in this file applies.

Settle these before launching anything:

- **The number.** A brake that isn't a positive whole number, or two brake
  numbers, gets a question.
- **The read.** The brake needs a shell with a `gh` that can read this
  repository's PRs. Without one, say so and ask whether to run with no brake.
- **The labels.** Read the project's landing record, where it has one, once,
  at the default branch's tip. Take the mechanism and the approval and
  hand-back labels from it, and write them to the state file.
- **The opening message.** Add one line:

  ```text
  Review brake: 12 PRs waiting on you (no new implementer at 12 or more).
  ```

### The Count

Count right before every implementer launch, one count per launch. While the
brake holds a queued unit, count again at each wake. Count with one read,
saved to the session's temporary workspace:

```sh
gh pr list --repo <host/owner/name> --state open --limit 1000 \
  --json number,isDraft,headRefName,isCrossRepository,labels,reviewDecision,createdAt \
  > <workspace>/brake.json
```

Leave these PRs out, and count every other one:

- **Drafts.**
- **This batch's running units.** A PR whose head branch, in this repository
  and not in a fork, belongs to a unit that still holds a slot.
- **Approved PRs.** What counts depends on the landing record:
  - **Label mechanism:** The PR carries the approval label and not the
    hand-back label. One that carries both counts as waiting.
  - **Review mechanism:** Its `reviewDecision` is `APPROVED`.
  - **No record, or another mechanism:** Its `reviewDecision` is `APPROVED`. A label alone, or a
    chat message, approves nothing here.

Units added mid-run come under the same brake and the same count.

Treat a read that returns 1000 PRs as at the brake. Record the count, its
time, and the oldest waiting PR with its creation time.

### At the Brake

- **Hold at the number or more.** Launch no implementer. Planning goes on, and
  queued units stay queued in order.
- **Below the number, launch one,** then count again before the next.
- **A failed read launches nothing.** Read again at the next wake. When
  nothing you wait on is still working, read once more right away instead; if
  that read fails too, end the batch with the error as the reason.
- **Never stop a running unit** because of the brake.
- **No poll for the brake.** The wakes you already have are enough: the wait
  script's exits, `WAITING` included, and each delegate's end. Never add a
  timer, a sleep loop, or a background command for it.
- **The owner can change it.** A new number, or "no brake", applies to later
  launches. Record it.

### Ending at the Brake

When nothing you wait on is still working and the brake still holds, end the
batch. Until then, a unit held by the brake counts as queued behind every
running implementer, so a free slot doesn't end the batch. Report each queued
unit as `Held: review queue at N`, where N is the last count. After a second
failed read, report `Held: review queue unreadable: <error>`.

After that, a held unit launches only when an owner message asks to continue
the batch. Run the occupancy check on the held units again, leave out any now
occupied, count, then launch or hold. Three things follow:

- **Other messages launch nothing.** A thanks, a question, or a request for a
  status or a new batch isn't a request to continue.
- **An answer resumes its own unit only.** Relay an answer to a stopped unit's
  question as usual, and leave the held units held.
- **A newer batch takes a unit over.** Once a newer batch in this session lists
  a held unit, never launch that unit from this batch.
