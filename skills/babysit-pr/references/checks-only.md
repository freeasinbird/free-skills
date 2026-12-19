# Checks-Only Waiting, Merge Conflicts, and Host Event Watchers

Read this reference when checking for a `none` reviewer record before routing,
waiting on checks alone after one, handing back a merge conflict on either
path, or gating a host PR event watcher. Reviewer detection and review-polling
rules stay in `references/detection.md`.

## §declared-no-reviewer

A project's owner may record that the project has no automated reviewer. The
record is a reviewer record whose reviewer is `none`, kept in an unmanaged
AGENTS.md section, for example:

```markdown
- **Reviewer:** `none`, an owner decision. Only the owner changes it.
```

Read the project's reviewer record before routing. When it says `none`, skip
the review exchange but still wait on CI:

1. Report exactly:

   ```text
   No automated reviewer: the project's reviewer record is none.
   Waiting on CI checks only.
   ```

2. Spawn no conductor and start no review watcher. Don't scan past PRs,
   reviews, or reactions for a reviewer.
3. Record no reviewer you notice on older PRs or a manual run. Tell the owner
   what you saw; only the owner replaces or removes the record.
4. Wait in the main agent for every check on the PR's current head; a checks
   wait needs no conductor. First confirm the host-reported head equals the
   head you expect, such as your last pushed SHA, and read the PR's merge
   state. On GitHub:

   ```sh
   gh pr view <n> --repo <slug> --json headRefOid,mergeable,mergeStateStatus
   ```

   A conflicting merge state stops the wait per §merge-conflict, at this
   read or any later one. GitHub runs no `pull_request` workflow on a
   conflicting PR, so the checks wait would otherwise end with "no checks"
   after five reads.

   When a host PR event watcher meets §host-event-watcher, use it by default
   instead of polling. On each wake, read the live head, merge state, and
   every check, not only required ones. Stop the watcher and hand back on a
   conflict (§merge-conflict) or on a merge or close. Fix a red check per step
   5 only after confirming the merge state.

   A wake replaces only the waiting, never the two-read confirmation below.
   After an all-green wake read with at least one check, take the delayed
   confirming read a minute later through a background run with a completion
   notice or the host's wait or scheduled wake. Go to step 6 only on two
   consecutive reads that list the same checks, all passing, with a merge
   state showing no conflict per §merge-conflict. Read an unknown or
   still-computing merge state again before passing. A newly listed check
   means wait again.

   Stop or cancel the watcher before handback. When the host offers no cancel,
   name the still-running watcher in the handback report, and treat any wake
   after handback as outside this run (take no action on it).

   Fall back to `gh pr checks --watch` and the delayed reads below when the
   §host-event-watcher gate fails. Also fall back when non-required checks
   stay pending or no checks have registered yet, judged at a wake read or
   at the delayed confirming read, not at arming. Cancel the host watcher
   before starting `gh pr checks --watch`. It is one command; read only its
   final table:

   ```sh
   gh pr checks <n> --repo <slug> --watch --fail-fast --interval 60
   ```

   Run the wait where its exit re-enters you: a background run with a
   completion notice, else a bounded foreground run. Without a shell or CLI,
   poll the same checks through the host's API or connector instead. If no
   wait fits the turn, report the checks pending. Exit 0 means every check
   reported so far passed; any other exit is a failed check or an error, so
   read the output. After any exit, read the merge state again before step 5
   or the confirming reads below, so a fix is never pushed onto a conflict.

   Confirm a pass, because checks register asynchronously. A push's checks
   can take a minute to appear, and a fan-in job that depends on other jobs
   appears only after they finish. After exit 0 or a "no checks" report,
   wait a minute and read the merge state and the checks again. Pass only
   on two consecutive reads that list the same checks, all passing. Wait
   again when a new check appears; after about five reads with no checks,
   report that none ran.

   Run each delayed read where its exit re-enters you, as you ran the watch:
   a background run of the commands below with a completion notice, or the
   host's own wait or scheduled-wake primitive. The checks read comes last,
   so the run's exit status is its own:

   ```sh
   sleep 60; gh pr view <n> --repo <slug> --json mergeable,mergeStateStatus
   gh pr checks <n> --repo <slug>
   ```

   Don't write the minute as a foreground sleep before the read, because
   some hosts refuse that call. Don't chain shorter sleeps instead, and
   don't rerun the watch at once in place of the wait, because a late check
   isn't listed yet. Use a foreground sleep only when the host offers
   neither.

5. Fix a red check this PR caused. Pass `references/conductor.md`
   §checkout-gate first and fold the fix per the project's commit
   conventions. Push under a lease pinned to the head that gate verified,
   then wait again from step 4 on the new head. Surface a red check you
   can't trace to this PR, such as a flaky or infrastructure failure, or one
   that stays red after a fix, instead of looping.
6. Report the PR head and each check's result, then return to the project's
   handoff, where the human reviewer reviews the PR. Never report a
   known-red PR as ready.

A `none` record differs from no record. With no reviewer record, detect and
record a reviewer per `references/detection.md` §reviewer-identity-and-trigger
as before. A landing
record's `Reviewer: none` alone means only that no reviewer is recorded, so
it doesn't skip the review exchange.

## §merge-conflict

A PR that can't merge cleanly into its base ends the wait, under either path
and either exchange owner. The base-integration step resolves it, not the
review exchange. GitHub runs no `pull_request` workflow on a conflicting PR,
so a wait for its checks or review would only sit out the cap.

On GitHub, the PR is conflicting when `mergeable` is `CONFLICTING` or
`mergeStateStatus` is `DIRTY`. `watch-review.sh` reads both in its count
query; elsewhere read them with `gh pr view`, the GraphQL `pullRequest`
fields of the same names, or the host's API or connector. On another host,
use its report that the PR can't merge cleanly. Two states don't count:

- **`UNKNOWN`:** The host is still computing the state, often just after a
  push. Read it again on the next poll or delayed read.
- **`BEHIND`:** The base moved, but the PR still merges. It's no conflict,
  and this skill doesn't report it.

On a conflict:

1. Stop the wait. Cancel any host PR event watcher or scheduled wake and stop
   any watcher process still running for the PR.
2. Make no fix, rebase, or push.
3. Report the PR, its head, the base branch and its current tip, and the
   merge state as read. Name the PR branch that needs a rebase onto that
   base, and point to the project's base-integration step: in an
   agent-setup project, `docs/agent-workflow.md` §handing-off step 3. On
   GitHub, `gh pr view <n> --repo <slug> --json headRefOid,baseRefName,baseRefOid`
   reads the head, base branch, and base tip.
4. Never report a conflicting PR as ready, whatever its checks and review
   show.

Reviewer activity still comes first, because a rebase push would move the
baseline past findings nobody read. The watcher reports a conflict only once
a poll's review and comment scans complete with no activity. When scans keep
failing until the cap, it reports the conflict anyway and says on stderr that
reviewer activity may be unread; read the PR's reviews and comments since
the baseline before handing back. When activity comes first, handle that
round as usual; the next watch or read reports the conflict.

## §host-event-watcher

Some hosts provide a built-in PR event watcher (for example, T3 Code's
`watch_pull_request`) that wakes an agent when PR state changes. Use a host
watcher only on main-owned waits, and only when all four clauses hold:

1. **Owning-agent re-entry without polling.** The watcher re-enters the agent
   that owns the wait when a PR event lands, with no polling loop. This clause
   fails in headless or single-turn runs, and inside agents the host forbids
   from watching, such as delegated children.
2. **Event coverage for the active wait.** A `none` wait needs check failure,
   check completion, merge conflict, and merge or close. A review wait also
   needs every completion signal under Signals and Login Forms in
   `references/detection.md` that the
   project's reviewer uses: top-level reviews, new threads, thread replies,
   PR-description reactions, or edited-in-place summary comments. Reviewers
   that finish through reactions or edited summaries usually fail this clause.
3. **Deadline wake for review waits.** A review wait has a wake at the overall
   deadline from [Cadence and Cap](detection.md#cadence-and-cap),
   supplied by the watcher's
   own timeout or by the agent's scheduled wake or bounded wait. Silence expiry
   is a deadline the agent sets, not a host event. At that wake, take the final
   complete snapshot as in `references/detection.md` §connector-or-api-polling
   and that file's Scheduled Wake Contract.
4. **Stop or cancel control.** The agent can stop or cancel the watcher before
   handback, or the host ends it on a terminal PR state.

When any clause fails, fall back instead of watching blindly: use
`gh pr checks --watch` and delayed reads on the `none` path, or the next tier
in `references/detection.md` §main-owned-mechanisms on a review wait.

Operating rules when the gate holds:

- **Confirm state before arming.** Read the live head and merge state first,
  and stop at once on a conflict (§merge-conflict). On a review wait, also
  anchor the event baseline and post any command trigger once before arming.
- **Keep one active watch per PR.** Replace or update the watch after a push
  instead of leaving duplicate watchers alive.
- **Treat every wake as a trigger, never proof.** On each wake, read the live
  head and merge state before acting or reporting ready, plus every check on a
  `none` wait. On a review wait, every host wake (not only the deadline wake)
  runs the same detector contract as Scheduled Wake Contract. Use the script or
  a complete API or connector snapshot with the exact frozen baseline and
  expected head, confirming round attribution before acting.
- **Stop or cancel before handback.** Cancel the watcher before handing the PR
  back, on a conflict, or when a review round ends. When the host offers no
  cancel, name the still-running watcher in the handback report, and treat any
  wake after handback as outside this run (take no action on it).
