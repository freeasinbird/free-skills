---
name: land-approved-prs
description: >-
  Land every pull request the owner has approved in one repository, one at a
  time under a forge-side lock. Use when the owner says "land the approved
  PRs", "land the approved PRs in <repo>", "land #A then #B", or "run a
  landing batch". Scripts list the ready PRs, take the lock, and gather what
  landed; the agent reads each PR against what landed, reworks it only when
  a landed change dictates the fix, lands it with the bundled engine, runs
  merge-cleanup, and hands back everything else with the record's hand-back
  label. The batch ends by sweeping landed branches' clean worktrees. Not
  for approving a PR (only the owner approves), merging one
  unapproved PR, or post-merge cleanup alone.
---

# Land Approved PRs

The owner reads a PR and approves it; that is their last decision about it.
Scripts take the landing lock, list the ready PRs, and gather
what landed since each PR was opened. You read each ready PR against what
landed, decide whether it still holds, and land it. Anything that needs new
work or a decision goes back to the owner.

Never start a batch on your own. The owner starts each one.

## Requirements

This skill requires a shell, git, a forge CLI (`gh`) authenticated for the
repository, and the merge-cleanup skill installed beside it. If any is missing,
stop before listing and hand the batch to the owner.
There is no prose fallback: the lock, the filters, and the landing engine exist
only as scripts.

Run from the repository's primary checkout, on its default branch, with a clean
tree. If the checkout is on another branch or has changes, stop and tell the
owner; don't stash, switch, or clean it. Every script call names the repository
as `--repo owner/name`, taken from the project's forge record. Set `GH_HOST` to
the recorded host when the CLI's default host differs.

The scripts `list-ready.sh`, `landed-since.sh`, and the landing engine
`land.sh` live in `<skill-dir>`, the directory that contains this file.

## Three Words

- **Land** means update the PR onto the tip, verify it on the exact commit,
  merge, and clean up. The engine's `land` phase does the first three, and
  merge-cleanup does the cleanup.
- **Approved** is the owner's judgment that the PR may land as it stands,
  expressed the way the landing record says.
- **Ready** is what `list-ready.sh` computes: approved and passing every other
  filter. A PR can be approved and not ready.

## The Landing Record

A project records how approval is expressed in an unmanaged section of its
`AGENTS.md`, shaped like its forge record. `list-ready.sh` reads it from the
fetched default-branch tip, never from the working tree, so a branch can't
loosen its own rules:

```markdown
- **Land approved PRs by label.** This project has the following landing
  record:

  - **Mechanism:** `label`.
  - **Approval:** `approved`, added by a collaborator with the Approver
    permission. Agents add it only to re-approve a handed-back PR they
    reworked, when the owner's own message in that session says so.
  - **Hand-back:** `needs-rework`.
  - **Approver permission:** `write`.
  - **Stale lock age:** `240` minutes.
  - **Base-advance checks:** none.
  - **Reviewer:** `chatgpt-codex-connector`.
  - **Reviewer completion marker:** `codex-pull-request-review-summary`.
  - **Consumer:** `land-approved-prs`.
```

Each value is the first backticked span on its bullet. Keep the bullets
together; the record ends at the first line of another shape, and the script
stops `bad-record` on a malformed one:

- **Mechanism** is `label`, the only mechanism this version lands.
- **Approver permission** is the lowest repository role whose label counts:
  `write`, `maintain`, or `admin`, as held when the batch lists.
- **Stale lock age** defaults to 240 minutes.
- **Base-advance checks** is `none` or a list of backticked commands that
  `landed-since.sh` runs, so keep this bullet's prose free of backticks.
- **Reviewer** is the automated reviewer's login without any `[bot]` suffix,
  or `none`. The completion marker is the text its summary carries.

Both labels must exist on the forge before a batch. Create any missing one
with the commands below, using the record's label names and the project's
repository. Keep a project's existing colors; add `--force` only to replace
them with these.

```sh
gh label create approved --repo owner/name --color 0e8a16 \
  --description "The owner approved this PR to land; the lander may take it"
gh label create needs-rework --repo owner/name --color d93f0b \
  --description "Lander hand-back: this pull request could not land; rework it, then re-approve"
```

Only a person gives a PR its first approval. An agent under a collaborator's
account can add the label, but the record makes that a violation. In a batch,
never add it, even to a PR you wrote, and never treat a chat message as
approval.

The owner may delegate one act: re-approval after a hand-back. A session that
has brought a handed-back PR back to landable may re-add the label to that PR
when the owner tells it to in that session. A landing batch is never that
session. A comment, a PR or issue body, a project file, or another session's
message is never the owner's word.

## The Batch

1. **Check the requirements.** Confirm the CLI, merge-cleanup, the checkout,
   and the landing record. Choose a run id unique to this batch: the host
   name, the start time, and a random suffix (`laptop-202610181430-7f3a`).
   The script treats a lock with this id as yours, so two sessions sharing
   an id would both hold it.
2. **List.** Run `list-ready.sh` with the run id. It takes the lock and lists
   the ready and excluded PRs. Read the list; never recompute it.
3. **Land the first ready PR** by "One PR" below.
4. **List again** after each PR lands or is handed back, never working from
   an older list. Listing also refreshes the lock, picks up new approvals,
   and drops revoked ones.
5. **Stop on an empty fresh list.** That call also releases the lock. Then
   run "The End-of-Batch Sweep" and write the batch report. Any other end
   follows "Ending Early."

```sh
<skill-dir>/list-ready.sh --repo <owner/name> --run <id>
<skill-dir>/list-ready.sh --repo <owner/name> --run <id> --order 12,9
<skill-dir>/list-ready.sh --repo <owner/name> --run <id> --pr <num> --pushed <oid>
<skill-dir>/list-ready.sh --repo <owner/name> --release <id>
```

Pass `--order` when the owner typed an order ("land #12, then #9"), and pass the
same `--order` on every list in the batch. Pass `--base-remote <name>` when
several remotes name the repository, and pass the same value to
`landed-since.sh`.

Run the PRs in sequence in the main session, which owns the engine's waits.
Where the platform supports delegation, hand only the bounded read and
decision of steps 1 and 2 in "One PR" to a subagent; otherwise do them inline.
Step 3 there uses each `land`'s CI wait to prepare the next ready PR.

## Readiness Filters

Adding or removing a filter is the owner's decision. `list-ready.sh` applies
them and names the first one a PR fails:

<!-- behavior-export:begin readiness-filters -->

1. **Open and not a draft.**
2. **Targets the default branch.** A stacked PR becomes eligible when its
   parent merges and the forge retargets it.
3. **Approved per the record and not handed back.** A collaborator at or
   above the Approver permission added the latest approval label event, and
   the PR lacks the hand-back label.
4. **The head is the approved one, or the caller pushed it.** The approved
   head is reconstructed from push evidence, never from comments. A head the
   caller pushed counts only for its PR.
5. **No unresolved review threads.**
6. **The recorded reviewer's round is complete on the current head,** when
   the record names a reviewer.
7. **Not a fork head.**

An excluded PR needs no action from you, with one exception: a filter 4
exclusion won't clear on its own, so hand that PR back.

CI is deliberately not a filter: it's checked on the exact commit that will
merge.

<!-- behavior-export:end readiness-filters -->

For filter 4, only a head recorded with `--pushed` counts as pushed by you.
List every excluded PR that still carries the approval label in the batch
report, with its filter and detail, because the owner may be waiting on it.

## The Lock

One lander runs per repository, so each PR is read against what the previous
one landed. The lock is the ref `refs/land/lock` on the remote. `list-ready.sh`
acquires it on the first non-empty list, refreshes it on every later list and
`--pushed` record, and releases it on an empty fresh list or `--release <id>`.

- **Stale** means a heartbeat older than the record's stale age, which must
  exceed the longest a live lander goes without listing: the engine's caps
  times its allowed runs, plus two `rerun` phases, a reviewer wait, and a
  margin.
- **Never take over.** A lock held by another run stops the list as
  `lock-held`, or `lock-stale` when it is past the stale age. Report its run
  id, machine, and age, and stop.

A stale lock means the run is suspected dead, not known dead, and a `land`
process it started may still be waiting on CI. Only the owner frees it: once
they confirm the old session and every process it launched are gone, they
release it with `--release` and that run's id.

Run `land.sh` only on a PR your current list reported ready, while your run
holds the lock. The engine checks neither the lock nor the labels, so running
it on any other PR lands it without approval: the same violation as adding
the approval label yourself. Never run its `merge` phase on its own.

## One PR

1. **Read it.** Title, body, diff, and review threads.
2. **Read what landed.** Run `landed-since.sh`. Open any commit
   that could bear on the PR, not only those touching the same paths, and
   decide whether the PR still holds.
3. **If it holds, land it** with `land.sh`, acting on each stop as "Acting on
   Each Stop" says. Start every `land`, including one run again after a
   stop, as "Running the Engine" says: in the background where the platform
   allows, with its stderr unfiltered, never piped through `tail`. When a
   background `land` prints `land.sh: waiting for CI on <oid>`, prepare the
   next ready PR as `references/prepare-next.md` §prepare-next says, before
   you act on `land`'s result.
4. **If it doesn't hold, rework it only when the landed change dictates the
   fix.** See "The Rework Rule."
5. **After the merge, run merge-cleanup.** See "After the Merge."
6. **Comment** when anything changed beyond a clean rebase. See "Comments and
   the Batch Report."
7. **Hand back cleanly** when anything needs a person. See "Hand-Back."

```sh
<skill-dir>/landed-since.sh --repo <owner/name> --pr <n>
<skill-dir>/landed-since.sh --repo <owner/name> --pr <n> --since <oid>
```

Without `--since`, the range starts at the PR's original fork point, so it
includes landings the author's merge or rebase absorbed. When the script stops
`original-base-unknown`, hand the PR back. Use `--since` with the tip from your
last read when re-reading after `rebased`. The base-advance checks' output and
exit status are evidence for your judgment; the script decides nothing.

### Running the Engine

Invoke the engine by path from the primary checkout. `<skill-dir>/land.sh --help`
prints each phase's checks and its options, such as `--head-remote` and
`--interval`. Run `check` first with the PR's pinned head; it returns the
verified head OID that `land` pins with `--head`:

```sh
<skill-dir>/land.sh check --pr <n> --repo <owner/name> --head <oid>
<skill-dir>/land.sh land  --pr <n> --repo <owner/name> --head <oid> 2><log>
<skill-dir>/land.sh rerun --pr <n> --repo <owner/name> --head <oid> 2><log>
<skill-dir>/land.sh rerun --pr <n> --repo <owner/name> --head <oid> --infra-retry 2><log>
```

The PR's pinned head is the `head_oid` from the list you took it from, or the
OID you last recorded with `--pushed`. Land only a `check` that reports the
pinned head. When it reports another, someone pushed after the list: list
again and let filter 4 decide.

With `--head`, `check` also creates a missing local head branch at the pinned
head, or moves a stale one there when no local work would be lost, and reports
`created_branch` or `synced_from`. It also moves a branch left at a former head
of the PR, as the forge's force-push record names it. It first keeps the old
tip under a backup ref and reports it as `backup_ref`. Don't move the branch
yourself, and don't delete a backup ref.

`land` merges only when the head contains the base tip, CI is green on that
exact head, and the base hasn't moved; otherwise it stops. `rerun` runs only
after `land` stops `checks-failed`, and never merges.

`land` and `rerun` wait on CI, often for minutes. Start each one in the
background on any platform that can run a command in the background and let
you read its output while it runs; a completion wake helps but isn't required.
A foreground call blocks until the engine exits, even with its output
redirected, so it isn't a background run.

Send stderr to a log file and read that file while the command runs; never
pipe it through `tail` or another filter that holds output until exit.
Preparing the next PR starts on the CI-wait line in that log, and the result
is the last line on stdout. Run `check` as its own command: a `land` chained
after it in one call runs in the foreground.

Without background runs, keep each command under the platform's limit on a
single command: for `land`, `--ci-cap-minutes` plus `--cap-minutes` (30 and 15
by default); for `rerun`, twice `--ci-cap-minutes`. Either way, run the engine
again on `checks-pending` or `checks-missing` at most three times before handing
back. A `rerun` phase and the `land` run after it each count as one of those
three.

### Acting on Each Stop

Rerun the engine only where a bullet below says to. Never rerun it to get past
any other stop, and never bypass a guard with force, reset, or a manual merge.
Start every `land` or `rerun` a bullet runs again, including after a fixed
invocation, as the first one: in the background with stderr in a log, so the
next PR's preparation still starts on its CI-wait line.

- **`rebased`:** The engine pushed a rebased head. Record the result's
  `head_oid` with `list-ready.sh --pushed`; it is now the pinned head. Rerun
  `landed-since.sh` with `--since` set to the `tip` from your last
  `OK landed-since` result, repeat step 2 on the new commits, then read the
  range-diff. A clean rebase doesn't wait for the reviewer: read any finding
  already posted on the new head once, then run `check` and `land` again.
- **`rebase-conflict` or `rebase-failed`:** The engine left the branch
  unchanged. Rebase it by hand under the rework rule, taking only hunks the
  landed change dictates, in the head branch's existing worktree or a new one
  outside the primary checkout that you name in the batch report. If any hunk
  has two defensible resolutions, run `git rebase --abort` there, hand back,
  and name the paths and the choice needed. Otherwise push it as "The Rework
  Rule" says, and review it under "Reviewing Rework."
- **`not-on-tip`:** A dry run found the head behind the tip. Run `land`
  without `--dry-run`.
- **`base-moved`:** If the PR's base changed, list again and let filter 2
  decide. Otherwise run `check` and `land` again.
- **`checks-failed`:** Name the failing tests or steps. Each entry in the
  result's `failed` array with a `job_id` names its failing Go tests in
  `failing_tests`, each with its first failure line. When an entry has
  `log_error` instead, or you need more context, read the job's log with
  `gh api --allow-escape-sequences repos/<owner/name>/actions/jobs/<job_id>/logs`.
  Then classify the failure:

  - **Infrastructure:** A lost or cancelled runner, a failed setup step, a
    network or registry failure, or a forge 5xx. Rerun. An entry with
    `runner_acquired: false` never got a runner: follow
    `references/runner-outage.md` §runner-outage for `--infra-retry` and the
    outage rule.
  - **Known flake:** Every failing test is named as flaky in an open issue in
    the project. Rerun, and comment on that issue with the run link.
  - **Suspected flake:** The failure is outside the PR's paths and packages,
    and the same check passed on the PR's previous head: this batch's
    `old_head_oid` from `STOP rebased`, or else the head before the pinned one.
    Rerun. If it passes, file a flake issue naming the test and both runs, and
    link it in the batch report.
  - **Otherwise:** The failure is in the PR's paths, or no previous green run
    exists. Treat it under the rework rule, or hand back.

  To rerun, run `land.sh rerun` on the pinned head, then `land` again on the
  same head. The engine allows one rerun per pinned head, or two with
  `--infra-retry` when no runner took a job; a rebase onto a new tip gets a
  fresh budget. A failure on that head after its last rerun hands back, with
  the runs and the classification in the comment, unless the outage rule
  ends the batch first.

- **`nothing-to-rerun`:** The failure cleared, for example after someone
  reran it. Run `land` again on the same head; if it stops `checks-failed`,
  hand back.
- **`checks-pending` or `checks-missing`:** Run the same phase again within
  the bound above, then hand back.
- **`no-local-branch` or `oid-mismatch`:** When the forge head is no longer
  the pinned head, list again. When `check` ran without `--head`, run it again
  with `--head`. Otherwise the local branch holds work the pinned head lacks,
  or the move failed: hand back with the stop's detail.
- **`pr-closed` or `pr-not-open`:** The PR closed or merged since the list.
  List again.
- **`dirty-tree`:** When the primary checkout has changes, end the batch as
  "Ending Early" says, without stashing or cleaning them. When the head
  branch's worktree has them, hand back with its path.
- **`worktree-busy`:** The head branch's worktree is locked or holds an
  `index.lock`, so someone may be using it. Hand back with its path.
- **`backup-failed`:** `check` couldn't keep the old tip under its backup ref,
  so it moved nothing. Hand back with the stop's detail.
- **`op-in-progress`:** When the primary checkout has the paused operation,
  end the batch as "Ending Early" says. When the head branch's worktree has
  it, hand back with its path. Never continue or abort the operation.
- **`wrong-checkout`, `not-a-repo`, `remote-unresolved`, `remote-ambiguous`,
  `remote-repo-mismatch`, or `pushurl-mismatch`:** The checkout or the
  invocation is wrong, not the PR, so don't hand the PR back. Fix the
  invocation if you can, then run `check` again and start `land` in the
  background as "Running the Engine" says; otherwise end the batch as "Ending
  Early" says.
- **`no-landing-record`, `bad-record`, `unsupported-mechanism`,
  `queue-method`, or `queue-message`:** The landing record or a repository
  setting is wrong and would stop every PR alike, so don't hand the PR back.
  End the batch as "Ending Early" says, naming the guard and its detail.
- **`landing-delegated`:** The owner assigned landing to a delegate, which the
  detail names. End the batch as "Ending Early" says. Run no engine phase and
  hand nothing back: the PRs are the delegate's now.
- **`bad-delegation`:** The remote `refs/land/delegation` record is
  malformed, so nobody can tell who owns landing. End the batch as "Ending
  Early" says, naming the guard and its detail. The owner fixes the ref.
- **`merge-refused`:** The engine already retried a forge server error twice.
  When the detail says all 3 attempts failed that way, or names an
  authentication or network error, the forge or the session is failing, not
  the PR: end the batch as "Ending Early" says, leaving the PR approved.
  Otherwise the forge refused the merge for a reason in the PR: hand back with
  its detail.
- **`lease-failed`:** Someone else pushed to the branch after approval. Hand
  back and say so.
- **`ignored-clobber`:** Moving the head worktree would overwrite an ignored
  file there. Hand back with the path; the worktree is its owner's.
- **`stacked-prs`:** The PR is the parent of a stack on a cross-repository
  head. Hand back naming the guard; see "Stacks."
- **`native-stack`:** The PR belongs to a native GitHub stack. Hand back with
  the stack number and the remedy in "Stacks."
- **`rerun-spent`, `rerun-unsupported`, `rerun-refused`,
  `rerun-unconfirmed`, or any other `STOP`:** Hand back naming the guard, with
  any classification and run links.

`LOOKUP_FAILED` is a read failure, not a guard stop, and the scripts already
retried transient forge reads and git fetches. Read its `stderr`
key first. On a timeout, an HTTP 5xx, a rate limit, or no `stderr` key, check
that the forge and remote are reachable, then rerun the same script once. On
an authentication error (HTTP 401), run `gh auth status`; when it passes, the
token failed only for a moment, so rerun the same script once.

A 404, missing branch, permission error, or authentication error that
`gh auth status` confirms won't clear: end the batch as "Ending Early" says
and quote the error. Never substitute your own reading for the script's
result. If the rerun fails, end the batch the same way. A `prepare` during a
CI wait follows `references/prepare-next.md` §prepare-next instead: it gets
the same one rerun but never ends the batch.

### Ending Early

Any end other than an empty fresh list leaves the lock held. Release it with
`list-ready.sh --release <id>`, then run "The End-of-Batch Sweep" unless its
skip rules apply, write the batch report, and name what stopped the batch.
After `lock-lost`, release nothing and skip the sweep: the lock is no longer
yours. `--release` still works after `landing-delegated` or `bad-delegation`,
so free the lock then too: the delegate waits on it.

### The Rework Rule

<!-- behavior-export:begin rework -->

Rework a PR only when the landed change dictates the fix: a rename, a moved
file, a changed signature, or a test that now needs the new fixture.

Stop instead when the fix needs something the PR's issue or body didn't call
for, or a decision the landed change doesn't settle. Size is not the test. A
ten-line dictated fix proceeds, and a one-line fix that picks between two
defensible behaviors stops. Rework may make the PR true again on the new
default branch; it may not extend what the PR does.

<!-- behavior-export:end rework -->

1. Make the dictated change in a worktree of the head branch outside the
   primary checkout.
2. Right before each push you make yourself, run
   `list-ready.sh --repo <owner/name> --status`. Push only when it prints
   `OK status` with `"landing":"standalone"`. Otherwise keep the commits local,
   name their worktree in the batch report, and act on the stop. A result with
   `"landing":"delegated"` ends the batch as `landing-delegated` does.
3. Push with a lease on the pinned head, and record the push with `--pushed`. A
   failed lease means someone else pushed; hand back.
4. Get it reviewed, wait for CI, then land.

### Reviewing Rework

A rework or a resolved conflict is new work, so it gets a review:

- **The project records an automated reviewer.** Wait for its completion
  signal on the reworked head, resolve any finding under the rework rule,
  then land.
- **No recorded reviewer, delegation available.** A fresh-context reviewer
  reads the range-diff of the rework against the landed change, given only
  that diff and the intended outcome, before `land`. Findings go through the
  rework rule; anything else hands back.
- **No recorded reviewer, no delegation.** The owner is the reviewer: hand
  back with the range-diff in the comment.

A clean rebase pushes no new work, so it needs none. Don't wait for a reviewer
round on a merged head; read whatever posted when the batch ends.

### Hand-Back

<!-- behavior-export:begin hand-back -->

Hand back whenever the PR needs a person: the rework rule says stop, a finding
can't be resolved under it, CI stays red, the PR's own worktree holds its
owner's work, or the branch holds commits the owner hasn't approved. Hand back
nothing else. A PR handed back only so the owner can add the label again costs a
round trip and gains nothing.

A stop that a retry would clear isn't the PR's, and neither is one that comes
from the forge, this session, or the checkout it runs in. That includes a
command this session's permissions refused. Leave the labels alone for any of
these.

<!-- behavior-export:end hand-back -->

Act on such a stop as its bullet in "Acting on Each Stop" says, or end the
batch as "Ending Early" says.

To hand back, first check who owns landing:

```sh
<skill-dir>/list-ready.sh --repo <owner/name> --status
```

Go on only when it prints `OK status` with `"landing":"standalone"`. Otherwise
comment nothing, leave the labels alone, and act on the stop. A result with
`"landing":"delegated"` ends the batch as `landing-delegated` does.

Then comment why and swap the labels the record names:

```sh
gh pr comment <n> --repo <owner/name> --body-file <comment-file>
gh pr edit <n> --repo <owner/name> --remove-label <approval label> --add-label <hand-back label>
```

The label is the record, because the owner gets no notification for comments
posted under their own account. Then list again and take the next PR.
Re-adding the approval label and removing the hand-back label says "try
again." The owner does that, or a session they delegated it to as "The
Landing Record" allows.

### After the Merge

Once the forge reports the PR merged, stop its review watch and list again.
Once the next PR's `land` prints `land.sh: waiting for CI on <oid>` or
returns, or on an empty list, clean up after the merged PR.

With `"cleanup":"delegated"` on the latest list, the owner assigned cleanup to
a delegate. Run no merge-cleanup, no `--cleaned`, and no Git cleanup of your
own. Run `list-ready.sh --transferred <n>` once instead: it drops the PR from
`cleanup_pending` when the delegate's record says it took the PR over. On
`transfer-missing` or `transfer-stale`, leave the entry and go on.

Otherwise, run the merge-cleanup skill's procedure for the merged PR from
Resolve the Work Unit through Summarize, then run
`list-ready.sh --cleaned <n>`. Skip `--cleaned` and leave the entry pending when
merge-cleanup stops `cleanup-delegated`, `bad-delegation`, or
`LOOKUP_FAILED delegation`. Run merge-cleanup from the same checkout and pass:

- `--repo` as `<host>/<owner>/<name>`: the forge record's host joined to the
  slug. Name the host even when it is `github.com`.
- `--pr` as the merged PR's number.
- `--checkout` as the checkout's absolute root.

Merge-cleanup removes the PR's head worktree itself when it's clean. Never
remove a worktree any other way during a batch, except a preparation's with
`drop`. If merge-cleanup stops `head-worktree-present`, it kept that
worktree; record the path. Its
`bad-record` stop means the base's `.worktree-disposables` is malformed, not
the landing record: it kept the worktree too, so record the path and report
the file to the owner. In either case, do the
parts it skipped that don't touch the worktree: fast-forward the checkout's
default branch from the remote, and confirm the issues the PR closes actually
closed. Leave the local branch; "The End-of-Batch Sweep" may free it.

If merge-cleanup stops `head-worktree-orphaned`, a removal failed partway and
left a directory that's no longer a worktree. Record the path and report it
to the owner as a half-removed directory that only they should delete. Do the
same skipped parts and leave the local branch. Don't rerun merge-cleanup for
it during the batch: the end-of-batch sweep can't see the directory, so only
the owner's deletion clears the stop.

Never print a bare `git worktree remove` line for the owner to paste: even
without `--force`, it deletes the worktree's ignored files and exits 0. For a
worktree the end-of-batch sweep keeps, point the owner at merge-cleanup's
worktree sweep.

## The End-of-Batch Sweep

Every batch ends by removing landed branches' clean worktrees: this batch's,
and any earlier landing's still on disk. Run the sweep only after this run's
lock is released, by an empty fresh list or by `--release`, and before the
batch report. Skip it after `lock-lost`, `lock-held`, or `lock-stale`,
because another lander may be live, and when the run never held the lock.
Skip it when the owner says not to sweep for this batch, and when the latest
list reads `"cleanup":"delegated"`. When no list succeeded, `--status` says
who owns cleanup.

From the primary checkout, fetch the base's remote, then run merge-cleanup's
sweep with `--remove-landed`, the base, and `--repo <host/owner/name>` from
the forge record. Here, `<merge-cleanup-dir>` is the merge-cleanup skill's
directory beside this one. The remote is `origin`, or the `--base-remote`
value when the batch passed one.

```sh
git fetch --prune <remote>
<merge-cleanup-dir>/worktree-sweep.sh --remove-landed --base <remote>/<default-branch> --repo <host/owner/name>
```

`--remove-landed` removes only clean worktrees whose branch has a landing
merge or whose local tip is proven to be a former head of a merged PR in
the base (such as one the lander rebased before merging). It keeps dirty
worktrees, unmerged branches, and detached `land-wt` worktrees, so a lander
that starts after the release is safe. Never add `--remove` or
`--remove-dirty`: what this sweep keeps is the owner's to remove. A `STOP` or
`LOOKUP_FAILED` result goes in the batch report as it stands; never rerun the
sweep with other flags.

For each PR whose merge-cleanup stopped `head-worktree-present` and whose
worktree the sweep removed, rerun merge-cleanup's procedure with the same
arguments as "After the Merge." That deletes the local branch and retargets any
stacked children. A removed worktree whose PR this batch didn't land keeps its
local branch; name it in the report so the owner can run merge-cleanup for it.

## Ordering

Oldest approval first, unless the owner typed an order. When an ordered PR is
open but not ready, the list holds back every PR sequenced after it. When you
hand back an ordered PR, hand back the PRs sequenced after it too, naming the
PR they waited on.

## Stacks

When PRs are stacked only by their base branches, land the parent like any
other PR. The engine reports the open PRs based on its branch, in `check`'s
`stacked_prs`, and continues. When the merged branch is deleted, the forge or
merge-cleanup retargets each child onto the parent's base, and the next list
admits each approved child under filter 2. Name the children in the batch
report as unblocked by the parent.

When merge-cleanup stops `head-worktree-present` because it kept the parent's
worktree, and the repository doesn't auto-delete merged branches, nothing
retargets yet, so filter 2 keeps excluding the children. Name them in the batch
report as waiting on the owner's removal of that worktree; the cleanup run after
it retargets them. A `worktree` value of `kept_caller` is the exception: that
run already retargeted them.

A child's own `land` rebase drops the parent's pre-rebase commits that match
what merged.

GitHub refuses the engine's merge for every PR in a native GitHub stack (one
managed with `gh stack`), so `check` stops `native-stack` before any rebase,
push, or CI wait. Rebasing doesn't clear it. Never dissolve a stack yourself.
In the hand-back, tell the owner to:

1. Take the PRs out of the native stack, for example with
   `gh stack unstack <stack-number>`, keeping every PR and its base branch.
2. Confirm that each PR is still open on the same base branch.
3. Approve again: re-add the approval label and remove the hand-back label.

A cross-repository head still stops `stacked-prs`, because neither the forge
nor merge-cleanup can retarget its children onto this base. Hand the parent
back naming the guard; the owner retargets the children or merges the parent.

## Recovery After a Dead Lander

Once the owner has released a stale lock, the next run starts as usual. Report,
and leave in place, any temporary worktree the dead run's `land` or `prepare`
left registered, at a path ending in `land-wt.XXXXXX/wt`. The end-of-batch sweep
leaves it, so the owner removes it with merge-cleanup's
manual worktree sweep. The PR the dead run was on is in one of three states:

- **Not yet pushed:** it is still approved and starts over.
- **Rebased and pushed, not merged:** its head is neither the approved head
  nor in the new run's push log, so filter 4 excludes it; hand it back. The
  PR is re-approved by removing and re-adding the approval label.
- **Merged, not cleaned up:** it is in the first list's `cleanup_pending`:
  clean it up as "After the Merge" says, which leaves it for
  `--transferred` while cleanup is delegated.

## Revoking Approval

Tell the owner this when they ask how to stop a landing. Removing the
approval label is honored at the next list, so it stops a PR that hasn't
started. It doesn't stop one the engine is already carrying through its CI
wait, because the engine is label-blind.

To stop a landing in flight, stop the lander session and every `land` process
it launched. Ending a chat doesn't necessarily end a command it started in
the background, and a surviving `land` still merges when CI passes.

## Script Results

`list-ready.sh --status` changes nothing. It reports who owns landing and
cleanup, the lock, and the merged PRs awaiting cleanup. The merge-cleanup
skill's `references/delegation.md` says how an owner assigns a role.

Every script's last stdout line is the machine-readable result: `OK`,
`STOP <guard>`, or `LOOKUP_FAILED`, each with JSON facts. Branch on it and on
the exit code, never on the prose above it. Each script prints its results
and exit codes with `--help`. Exit 64 is a usage error: fix the call.
Exit 69 means no `gh` on PATH: hand the batch to the owner.

`list-ready.sh` stops `lock-lost` when the lock moved under this run: stop the
batch and report. It stops `lock-not-held` when a push was recorded without
the lock. Its record and remote stops follow "Acting on Each Stop."

## Comments and the Batch Report

Comment on a landed PR when anything changed beyond a clean rebase. Say what
changed and why, and include the range-diff.

A hand-back comment says which step stopped, the guard or finding, and what
the owner must decide. For a conflict, name the paths and the choice needed.

End every batch with a report:

- What landed, with each merged head.
- What changed beyond a clean rebase, and why.
- What was handed back, and the reason for each.
- Each CI rerun: its classification, any flake issue, and the result.
- Each runner outage: the PRs it held up and their workflow runs.
- Every excluded PR that still carries the approval label, with its filter
  and detail.
- The worktrees the end-of-batch sweep removed, by path, and the ones it
  kept, by path with the sweep's reason. If the sweep was skipped, say why.
- Every PR still in `cleanup_pending`, and who owns its cleanup.
- Any reviewer finding posted on a merged head.
- Any lock or lookup problem the owner should know about.
