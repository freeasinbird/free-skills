The readiness evaluator applies the seven filters to one PR and names the
first one it fails. Its result is advice. It trusts every fact it gets, it
grants no permission, and it replaces none of the checks a caller makes before
it merges.

## Running the Program

Run it as `LC_ALL=C awk -f` followed by the program's path, directly and with
no shell. Give it no other argument and an environment that holds nothing else
but the search path. Send the facts on standard input.

- **Bounds:** Facts and output each hold at most 1,048,576 bytes and 1,000
  lines. Refuse larger facts, or facts with a raw control character, before
  the run. Stop reading output at the bound and discard it. Set a time limit;
  the skill allows ten seconds of processor time.
- **Success:** Exit status 0 with a decision on the first line.
- **Refused facts:** Exit status 3 with the decision `invalid-facts` alone. A
  fact is malformed, unknown, repeated, missing, or the wrong shape.
- **Anything else:** The program failed, and you have no decision. Never treat
  that as ready or excluded.

## Facts From the Listing and the Record

Send every fact on every run, one per line. Escape values as the export
contract says. A list holds one row per line and one field per tab, and an
empty value is an empty list. Times are UTC, such as 2026-10-02T00:00:00Z, and
commits are 40 lowercase hex digits.

- **`draft`:** Whether the PR is a draft, `true` or `false`.
- **`base-branch`:** The branch the PR targets.
- **`default-branch`:** The repository's default branch.
- **`cross-repository`:** Whether the head branch is in another repository,
  `true` or `false`.
- **`labels`:** The PR's current labels, one per row.
- **`head`:** The PR's current head commit.
- **`created-at`:** When the PR was created.
- **`approval-label`** and **`hand-back-label`:** The landing record's two
  label names.
- **`approver-permission`:** The record's lowest approving role: `write`,
  `maintain`, or `admin`.
- **`reviewer`:** The record's reviewer, or `none`.

## Evidence Read Separately

Fill each of these from its own read. Send `unread` for a timeline, CI-run,
thread, or review fact you haven't read, and never send an empty list in its
place. An empty list says you looked and found nothing.

- **`timeline`:** The PR's label and force-push events, in the forge's order.
  Each row holds the event, its time, the label, the actor, and the commit.
  The event is `labeled`, `unlabeled`, or `head_ref_force_pushed`. Write a
  hyphen for a field the event lacks.
- **`roles`:** Logins and their roles on the repository, each login once. A
  login you leave out is a role you haven't read. Give `none` to an account
  that isn't a collaborator. For a custom role, give the standard role it
  builds on.
- **`ci-runs`:** The creation time and head commit of each CI run for a pull
  request from this head branch. Leave out runs whose head is in another
  repository.
- **`own-pushes`:** The commits you pushed to this PR yourself during the
  current landing run, from that run's own record. Leave out an earlier run's
  pushes. Never fill it from the forge or from a claim.
- **`open-threads`:** How many review threads are unresolved, counted over
  every page.
- **`completed-reviews`:** The commits the recorded reviewer finished a round
  on, each as 7 to 40 hex digits. Read only comments that the reviewer's own bot
  account posted and that contain the landing record's reviewer completion
  marker. In those, take the first commit in backticks on each line that says
  **Completed** in bold.

Collect the listing, the threads, and the roles again for each decision. You
may reuse a timeline only while the PR and its events haven't changed.

## Reading the Result

- **`decision`:** `ready`, `excluded`, `undetermined`, or `invalid-facts`.
- **`filter`:** The number of the filter that excluded the PR.
- **`reason`:** A stable code, listed below.
- **`detail`:** A sentence for a person. Its wording may change, so match the
  reason instead.
- **`approved-at`:** When the approval label was last added, on a ready PR.
- **`approver`:** The login that last added it, once the timeline is known.
- **`needs`:** The one fact to read next. Read it, then run the program again
  with every fact. If it asks for the same fact twice, stop and treat the run
  as failed.
- **`operation`:** `land` for a ready PR, or `hand-back` when filter 4 excluded
  it. An operation is only a name. The third name, `rework`, never appears in
  the output, because a person or an agent decides it by reading the rework
  guidance.

An excluded PR has one of these reasons:

- **`draft`:** Filter 1.
- **`not-default-base`:** Filter 2.
- **`no-approval-label`:** Filter 3. The label is absent or was removed.
- **`handed-back`:** Filter 3. The PR carries the hand-back label.
- **`no-approval-event`:** Filter 3. The timeline doesn't show who added the
  label.
- **`approver-below-permission`:** Filter 3. Whoever last added the label may
  not approve.
- **`foreign-force-push`:** Filter 4. Someone else force-pushed after the
  approval.
- **`approved-head-unknown`:** Filter 4. No CI run or force-push at or before
  the approval shows which commit was approved.
- **`head-not-approved`:** Filter 4. The head is neither the approved commit
  nor one you pushed.
- **`unresolved-threads`:** Filter 5.
- **`review-incomplete`:** Filter 6.
- **`fork-head`:** Filter 7.

An undetermined PR always has the reason `missing-evidence`.
