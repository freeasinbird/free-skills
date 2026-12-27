A ready result doesn't permit a merge. Make every check below yourself, right
before you merge, against the live forge. Each one starts with the name the
landing engine uses when it refuses. A read that fails leaves the answer
unknown, and unknown means don't merge.

## The PR and Its Branches

- **`pr-not-open`:** The PR is still open.
- **`oid-mismatch`:** The PR's head is still the exact commit you judged. Pin
  the merge request to that commit too, so the forge refuses it if the head
  moves in between.
- **`name-collision`:** The head branch doesn't resolve to the same ref as the
  base branch or the default branch.
- **`native-stack`:** The PR isn't part of a native GitHub stack. GitHub
  refuses the ordinary merge for one that is.
- **`shared-head`:** No other open PR uses the same head branch. Deleting the
  branch after the merge would close that PR. When the repository is itself a
  fork, look in its parent and in the root of its network too.
- **`stacked-prs`:** No open PR is based on a head branch in another
  repository. When the head branch is in the same repository, only note the PRs
  based on it now. Once the merge is confirmed, move them to the base before
  anyone deletes the branch.

## The Base and CI

- **`not-on-tip`:** The head contains the current tip of the base branch.
- **`checks-failed`:** No check run or commit status on that exact head failed.
- **`checks-pending`:** Every check has finished, and two reads in a row found
  every check passing and the same number of them. A slow check may register
  late.
- **`checks-missing`:** At least one check reported. A commit nothing checked
  isn't green.
- **`landing-delegated`:** Confirm you own landing before reworking the PR
  and before each merge attempt, including retries. Before the final base
  check, read the blob named by refs/land/delegation in the base repository
  on the forge. A confirmed absent ref gives landing to the standalone skill.
  Stop on a malformed record.
- **`base-moved`:** The PR still targets the same base, and the base tip is
  still the one the checks ran against. Read it last.
- **`lease-failed`:** When you rebase the head, push it with a lease on the
  commit you pinned. If the lease fails, someone else pushed, so stop.

## The Merge

- **`queue-method`:** When the base has a merge queue, exactly one queue rule
  applies and it creates merge commits.
- **`queue-message`:** When a merge queue applies, the repository's settings
  give the merge commit the PR title and an empty body. A queue ignores the
  message you send.
- **`merge-refused`:** When the forge refuses the merge, stop. Don't retry with
  another method or with administrator rights.

Merge with a merge commit, never a squash or a rebase. An accepted request
isn't a merge: wait until the forge reports the PR merged before you delete
anything or start the next one.
