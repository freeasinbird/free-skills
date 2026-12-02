# Review Detection and Waiting

`watch-review.sh`, bundled beside `SKILL.md`, is the canonical executable
detector where a shell and host CLI are available. An API or repository
connector can implement the same detector contract when they can't. Read this
reference when checking for a declared absence before routing, waiting on
checks alone after one, capturing a baseline, detecting an unrecorded
reviewer, invoking the watcher, scheduling repeated wakes, or polling through
a connector because the script can't run.

The skill assumes an open PR, an automated reviewer that can be identified,
access to the host's reviews, comments, and reactions through either the
bundled script or an equivalent API or connector, and a permitted wait or
re-entry mechanism. An owner's `none` record needs only the PR and its checks
(§declared-no-reviewer). A host CLI and shell are preferred, not mandatory.
When neither the script nor API-based detection can observe the required host
data, name that missing capability and hand control back rather than
pretending to watch.

## Contents

- [Event-anchored baselines](#event-anchored-baselines)
- [Snapshot sources and paging](#snapshot-sources-and-paging)
- [Declared no reviewer](#declared-no-reviewer)
- [Merge conflict](#merge-conflict)
- [Reviewer identity and trigger](#reviewer-identity-and-trigger)
- [Signals and login forms](#signals-and-login-forms)
- [Watcher invocation](#watcher-invocation)
- [Host event watcher](#host-event-watcher)
- [Main-owned mechanisms](#main-owned-mechanisms)
- [Connector or API polling](#connector-or-api-polling)
- [Scheduled wake contract](#scheduled-wake-contract)
- [Cadence and cap](#cadence-and-cap)

## §event-anchored-baselines

The baseline is the timestamp each poll compares activity against. Anchor it to
the event that should produce the pass, not to watcher startup:

- An open- or push-triggered wait uses the host's PR open/ready or push event
  timestamp.
- A manual no-push recheck uses the request timestamp and snapshots the
  reviewer artifacts already present when the request is made.
- A commit's authored or committed time is not a push time.
- A local or host clock reading taken after `git push` returns is later than the
  event and can silently bank a review that arrived in the gap.

Prefer a host event. The repository event feed carries `PushEvent` with a
timestamp and pushed head:

```sh
gh api --paginate "repos/OWNER/REPO/events?per_page=100" --jq \
  '.[] | select(.type == "PushEvent") | {created_at, ref: .payload.ref, head: .payload.head}'
```

The feed can lag, retains a bounded history, and does not show a fork's push in
the base repository. A force-push also appears on the PR timeline:

```sh
gh api --paginate "repos/OWNER/REPO/issues/PR/timeline?per_page=100"
```

Select `head_ref_force_pushed` and its `created_at`. A plain push creates no
equivalent timeline event; `committed` entries can have a null top-level
timestamp.

When no host event resolves, bound the event with two readings from the host's
clock:

1. Take the first immediately before the push. This is the watcher baseline.
2. Take the second immediately after the push. Keep it only to disambiguate
   matching activity; never pass it as the baseline.

Attribute an item by where it falls:

- An item after the second reading certainly postdates the push.
- An item between readings is ambiguous, so refetch it and keep waiting while
  attribution stays unresolved.

Early baselines are recoverable because the expected-head filter rejects much
superseded activity; late baselines silently drop the awaited pass.

If the exchange begins after the push and no host event resolves, the pre-push
reading does not exist. Do not invent a late baseline or report the round quiet,
clean, or complete. Record that this round can't be disambiguated, continue only
on activity that can independently be tied to the expected head/round, and carry
the attribution gap into the final ledger.

Use the host's `Date` response header, not the local clock:

```sh
gh api -i rate_limit 2>/dev/null | \
  awk 'tolower($1)=="date:"{sub(/^[^ ]* /,""); print}'
```

Convert the RFC 7231 date to whole-second UTC for `--baseline`. Keep the
fallback caveats in mind: replies on existing threads retain an old anchor,
reactions carry no commit, and GitHub can re-anchor a comment's `commit_id` as
the PR advances.

Whatever the baseline source, confirm which round a signal covered. This round
attribution matters because GitHub stamps a review with the head current at
submission, not necessarily the head the reviewer analyzed. A review already
running during a push can therefore land afterward and appear to cover the new
head. Clean-pass reactions are harder because they carry no head at all. This
attribution check belongs to the exchange owner and is not repeated later.

At the same boundary, record the expected PR head plus base branch and base tip
from the host. Pass the expected head to the watcher; retain the base for the
final freshness guard.

## Snapshot Sources and Paging

Capture four independent sources:

1. Top-level reviews, including state and body.
2. Review comments/threads, including replies on existing threads.
3. PR-description reactions used as progress or clean-pass signals.
4. The reviewer's issue-comment review summary, matched on its `Completed`
   row.

An illustrative GraphQL snapshot is:

```sh
gh api graphql -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){pullRequest(number:$n){
  state isDraft closedAt mergedAt headRefName headRefOid baseRefName baseRefOid
  reviews(last:20){pageInfo{hasPreviousPage startCursor} nodes{author{login} submittedAt state body commit{oid}}}
  reviewThreads(first:50){pageInfo{hasNextPage endCursor} nodes{id isResolved comments(last:1){nodes{id author{login} createdAt body path line}}}}
  reactions(last:20){pageInfo{hasPreviousPage startCursor} nodes{content createdAt user{login}}}}}}' \
  -F o=OWNER -F r=REPO -F n=PR
```

Use time rather than enumerating and diffing IDs: a target-reviewer
`submittedAt`, comment `createdAt`, or status reaction `createdAt` after the
baseline is new. Read `comments(last:1)`, not the first comment, to detect a
reply on an existing thread.

Every single connection page is only a window. Page reviews, comments, and
reactions until the scan crosses the baseline. `watch-review.sh` does this
through REST. When hand-rolling, use the matching paged endpoints:

- `pulls/PR/reviews`
- `pulls/PR/comments`
- `issues/PR/reactions`
- `issues/PR/comments` for the review summary

Read the summary from `issues/PR/comments` with a `since` filter set one
minute before the baseline (the host filter is exclusive and compares
`updated_at`, which an edited comment changes), paging forward until a short
page. Match the reviewer's summary comment on its `Completed` row's own commit
and completion time, not the comment's creation time: the reviewer edits one
comment in place each round, so its creation time predates every round after
the first.

For terminal readiness, page the full `reviewThreads` connection to exhaustion
even when the visible page is resolved; an unresolved thread past the first page
remains blocking. Also compare both `baseRefName` and `baseRefOid` with the
recorded base; a same-tip retarget still invalidates integration evidence.

A terminal composite snapshot is valid only when all of these hold:

- The PR exists and its lifecycle state is open
- Every required query succeeded
- Every required scalar and collection is present with the expected shape
- Every required connection was exhausted

Treat any of these as incomplete evidence, not empty state:

- A missing required field
- A null where a field contract requires a value
- A malformed value
- A partial result
- An unpaged connection

Preserve documented nullability: `closedAt` and `mergedAt` are expected to be
null when `state` is `OPEN`.

Require two consecutive complete terminal composite scans with identical
canonical results. Compare across both scans:

- PR lifecycle, head, base, required checks, and pending push
- Every review, comment, and reply identity and timestamp
- The complete thread map, including every thread ID, `isResolved` state, and
  latest comment identity
- Page metadata

If any value differs, discard both mixed-time scans and restart until two
complete scans match. Individual page sequences or a partial boundary
fingerprint do not prove coherent state.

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
record a reviewer per §reviewer-identity-and-trigger as before. A landing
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

## §reviewer-identity-and-trigger

Establish identity in this order:

1. Use the project's recorded reviewer identity, API login forms, trigger, and
   progress/clean signals as a strong hint.
2. Otherwise scan recent PRs for a Bot/App account that submitted a review. CI
   bots that post checks are not reviewers.
3. If findings reviews never appear, scan PR-description reactions for a
   recurring bot signal shortly after PR events. That can identify a
   clean-pass-only reviewer.
4. A user assertion counts only if it names a reviewer/login that can be matched
   and identifies or establishes its trigger.

If more than one distinct review bot appears, ask which one to await. Past
activity reveals identity but not necessarily the trigger; establish whether it
runs on PR events, a command, or a CI job before polling. If the trigger cannot
be established, ask rather than burning the wait cap.

For an unrecorded reviewer scan recent PRs with `gh pr list --state all
--limit 20 --json number`, then page their reviews and reactions. An App bot's
reaction login usually supplies the REST form with `[bot]`; strip the suffix for
the GraphQL review form and record both. A machine-user reviewer keeps its plain
login.

Record a newly observed reviewer or status signal in the project's designated
conventions section as one procedure on the PR branch:

1. Pass the checkout gate: the host PR head equals the checkout HEAD, the
   worktree and index are clean, the PR branch is checked out, and the PR is
   open.
2. Edit the conventions record with the reviewer's name, login forms,
   trigger, and observed signals. Augment an existing record that lacks a
   newly observed signal. Never record that no reviewer exists; only the
   owner writes a `none` record (§declared-no-reviewer).
3. Commit the record as its own commit on the PR branch.
4. Push it under the pinned lease,
   `--force-with-lease=<branch>:<last-pushed-sha>`.
5. Re-watch from that push: take its event time as the new baseline per
   §event-anchored-baselines, pass the pushed SHA as `--head`, and pass
   `--request-comment` again for a command-triggered reviewer.

Request a command-triggered reviewer once per event, never per poll, and
anchor the baseline to the request. Where the watcher runs, pass the recorded
trigger text as `--request-comment` (§watcher-invocation). It posts the text
only when no identical comment is dated at or after the baseline, and then
re-anchors the baseline to the posted comment's host creation time. Without
the watcher, apply the same rule by hand per §connector-or-api-polling. An
acknowledgement or reaction on the trigger comment is not completion.

Treat a recorded reviewer as stale after two consecutive fully covered waits, on
events that should trigger it, produce no matching progress or completion
signal. Before another capped wait, rerun reviewer detection. Update the record
only when a replacement identity, trigger, or signal is actually observed.

## Signals and Login Forms

A round completes only on target-reviewer activity in the watched window:

- A submitted top-level review
- A new review thread
- A new comment on an existing review thread
- A configured clean-pass reaction on the PR description
- A reviewer summary comment whose `Completed` row names the expected head and
  a completion time after the baseline

An in-progress signal or acknowledgement means keep waiting; absence proves
nothing. Match reactions by `createdAt`, never bare presence, because a leftover
reaction from an earlier round can remain on the PR. The summary comment is
edited in place each round, so match its `Completed` row's own commit and
completion time, never the comment's creation time.

Read the latest review's state and body before declaring a pass clean. A
`CHANGES_REQUESTED`, or a `COMMENTED` review with a substantive summary, can
carry findings without an inline thread.

Author fields and login forms follow the API:

- GraphQL reviews and thread comments use `author.login`.
- GraphQL reactions use `user.login`.
- REST reviews, comments, and reactions all use `user.login`; those payloads
  have no `author` field.
- An App bot is commonly `name` for GraphQL review authorship and `name[bot]`
  for REST and reactions. A regular machine user stays plain.

`watch-review.sh` reads REST and normalizes either App-bot form. Use
`--rest-login` only for a machine-user reviewer or another form the automatic
normalization cannot derive.

## §watcher-invocation

Run the script by path from the PR checkout:

```sh
<skill-dir>/watch-review.sh --pr 46 --baseline 2026-07-02T05:07:30Z \
  --login chatgpt-codex-connector --head 9c346ab \
  --interval 75 --cap-minutes <run-cap>
```

Choose `--cap-minutes` using [Cadence and Cap](#cadence-and-cap). It bounds
the polling window; API reads and the final scan may finish later.

Pass `--repo owner/name` whenever the working directory is not the PR's
checkout, and whenever the project's forge record names the slug. That record
is an AGENTS.md entry naming the forge host and `owner/name` slug, written
because a remote on an SSH host alias can leave `gh` unable to infer them.
Take the slug from that record before any remote, never from a sibling
project. The watcher takes the slug alone and resolves it against the CLI's
default host, so set `GH_HOST` to the recorded host whenever that default
differs. Don't `cd` into a globally installed skill and rely on its repo
default.

Optional flags include `--rest-login`, `--clean-content`, `--progress-content`,
`--interval`, and `--cap-minutes`. `--reaction-login` is a deprecated alias for
`--rest-login`, retained for older callers. `--help` (or `-h`) prints the full
flag summary and exit codes to stdout and exits 0.

`--request-comment <text>` serves a command-triggered reviewer. When no PR
comment with exactly that body is dated at or after `--baseline`, the watcher
snapshots the existing reviewer review, comment, and reaction IDs, plus the
datetimes of any Completed rows already in the summary comment. It then
posts the request once and re-anchors the baseline to the host's creation time
of the posted comment. GitHub exposes whole-second timestamps, so the watch
includes that creation second but excludes artifacts that predate the request.
A new review, comment, reaction, or Completed row emitted in the request second
therefore remains visible without letting an earlier-round artifact finish the
new round.

The summary comment is edited in place, so its stale row is keyed by its own
datetime rather than by a comment ID it shares with the round's row. The report
carries these artifacts as an opaque `request_artifacts` token. Pass it back
with `--request-artifacts <token>` when re-arming the same inclusive request.

The watcher reports the token even when the post response is lost, so a retry
can resume a request that GitHub created or safely repost when none exists.

When one does, the request is pending: the watcher posts nothing and keeps
`--baseline`. Stderr names the baseline the watch ran from. Pass the flag on
the first watch and again after each push. Exit 75 means the request could
not be checked or posted and nothing was watched. An inclusive pending request
without its prior token also exits 75 rather than misattribute an artifact. A
retry is safe because a request that did post is found as pending.

| Exit | Report            | Meaning                                               |
| ---- | ----------------- | ----------------------------------------------------- |
| 0    | `REVIEW_ACTIVITY` | Review or review comment after the baseline           |
| 3    | `CLEAN_PASS`      | Clean-pass signal after the baseline, nothing else    |
| 2    | `CAP_EXPIRED`     | Cap reached; inspect coverage fields                  |
| 4    | `MERGE_CONFLICT`  | PR can't merge cleanly; hand back per §merge-conflict |
| 64   | usage on stderr   | Invalid invocation; fix it rather than retrying       |
| 69   | note on stderr    | `gh` missing; this environment cannot run the watch   |
| 75   | recovery or note  | Request handling failed before any watch              |

For `REQUEST_INCOMPLETE`, extract `request_artifacts` from stdout and pass it
back with `--request-artifacts` on the retry. An exit 75 without that report
has no artifact state to carry.

Every report carries `unresolved_threads`: the PR's review threads whose
`isResolved` is false. A `REVIEW_ACTIVITY` count is read after the review and
comment scans it reports, so it matches that activity; `CLEAN_PASS`,
`MERGE_CONFLICT`, and `CAP_EXPIRED` report the poll's first read. `null`
means no read succeeded after the reported activity, a failed recount
included. The watch reports activity after the baseline, but this count
includes threads open since before it. A round is not clean while the count
is above zero, whatever the exit code; disposition each open thread before calling it clean.

A failed query prints a notice on stderr followed by the first line of `gh`'s
own error, labelled by query; a positive exit still prints the notice for a
scan that failed part-way. Read stderr for the cause instead of guessing at
the token, scope, rate limit, or repository.

A `CLEAN_PASS` carries `clean_reactions` and `summary_completed`: the first
counts clean-pass reactions in the window, the second counts summary
`Completed` rows for the expected head. Either above zero ends the round.

For exit 2, `polls_ok:0` means no poll ever observed the PR. Otherwise the last
poll decides coverage because each poll rescans every source from the frozen
baseline: `last_poll_ok:true` proves the final window quiet; `last_poll_ok:false`
means the tail is unobserved. `in_progress_seen` is history across a multi-poll
run, but on a single final poll it means the reviewer was still active at the
deadline.

Every positive match still needs round attribution before it is accepted. If a
matched review/comment is stale, scan reactions separately because the script
exits on the positive item before reaching a clean-pass reaction. Branch on
every exit code, and report incomplete coverage as incomplete, not quiet. A
round ends only on the activity listed under Signals and Login Forms. A merge
conflict ends the wait, not the round, per §merge-conflict.

Keep one active watch per PR and reviewer. Start it promptly, before waiting
on required checks. After a new push, advance or replace its baseline instead
of leaving duplicate watchers alive. Checks stay a separate required wait; the
review detector does not prove them green.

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
   needs every completion signal under Signals and Login Forms that the
   project's reviewer uses: top-level reviews, new threads, thread replies,
   PR-description reactions, or edited-in-place summary comments. Reviewers
   that finish through reactions or edited summaries usually fail this clause.
3. **Deadline wake for review waits.** A review wait has a wake at the overall
   deadline from [Cadence and Cap](#cadence-and-cap), supplied by the watcher's
   own timeout or by the agent's scheduled wake or bounded wait. Silence expiry
   is a deadline the agent sets, not a host event. At that wake, take the final
   complete snapshot as in §connector-or-api-polling and Scheduled Wake
   Contract.
4. **Stop or cancel control.** The agent can stop or cancel the watcher before
   handback, or the host ends it on a terminal PR state.

When any clause fails, fall back instead of watching blindly: use
`gh pr checks --watch` and delayed reads on the `none` path, or the next tier
in §main-owned-mechanisms on a review wait.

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

## §main-owned-mechanisms

After emitting the required `Conductor skipped` line, a main-owned exchange
chooses the cheapest permitted mechanism that reliably re-enters the main
agent:

1. A qualifying host PR event watcher (§host-event-watcher). A watcher that
   misses a completion signal the active reviewer uses, or has no deadline wake
   for the final snapshot, falls through to item 2 (`watch-review.sh`).
2. A background no-model `watch-review.sh` process whose completion re-enters
   the agent, when a shell and host CLI are available.
3. A read-only watcher subagent on the smallest capable model, when
   background-process re-entry is absent.
4. A cancellable scheduled API or connector poll, or script invocation, that
   uses the same frozen baseline and expected head on every wake.
5. A bounded foreground detector when the main agent can stay active through
   the wait, using the script or equivalent API or connector snapshots.
6. Hand back the baseline when none can run. Name the missing capability
   rather than pretending to watch.

The watcher-only subagent is not the conductor. It must not edit, commit, push,
trigger a review, reply, or resolve threads. It reports compact IDs,
timestamps, states, paths and lines, the top-level review body, status
reactions, checks state, and the PR's merge state.

## §connector-or-api-polling

When the exchange owner has no shell or host CLI, reproduce the watcher contract
through the available API or repository connector. Use the exact baseline and
expected head for every poll, both frozen at the event boundary: never replace
them with the current time or latest head.

For a command-triggered reviewer, apply the watcher's request rule by hand
before the first poll and again after each push. List the PR's issue comments
created at or after the baseline. When none carries exactly the recorded trigger
text, snapshot the target reviewer's submitted review, review-comment, and
reaction IDs, and the floored datetimes of any `Completed` rows already in its
summary comment.

Post the request once and take the host's creation time of the
posted comment as the baseline. Include signals from that whole creation second
but exclude the snapshotted IDs and row datetimes. The summary comment is edited
in place, so a stale row is keyed by its datetime, not by a comment ID it shares
with the round's row. Retain the snapshot across re-armed wakes.

When a matching request exists, it is pending: post nothing and keep the
baseline. Never re-request per poll.

Each poll reads the four snapshot sources. Page the first three until the scan
crosses the baseline: top-level reviews, review comments including the latest
replies on existing threads, and configured PR-description reactions. Page the
issue comments forward from a `since` filter for the reviewer's review summary.
End the round when its `Completed` row names the expected head and a completion
time after the baseline, matching the row rather than the comment's creation
time. Normalize the review and reaction login forms, apply the
completion rules above, and confirm round attribution before accepting a match.
A progress reaction keeps the loop active; it is not completion.

Each poll also reads the PR's merge state. A conflicting state ends the loop
per §merge-conflict, unless the same poll found reviewer activity.

Keep the loop bounded to the same overall deadline and choose its cadence per
[Cadence and Cap](#cadence-and-cap). A scheduled wake must resume the same
conductor without releasing exchange ownership. The routing gate must
establish that blocking wait or scheduled-wake capability before the conductor
starts; instantaneous connector reads with scheduling only for the main agent
require a main-owned exchange.

At the cap, take one final complete snapshot and report the equivalent of script
coverage: polls or snapshots completed, whether the last one succeeded, whether
progress was seen, and whether the final window is covered. A failed final
snapshot is an incomplete tail, not a quiet round.

Map outcomes to the script semantics so later workflow steps do not depend on
the transport: review activity, clean pass, merge conflict, covered cap
expiry, or broken or incomplete observation. Connector-only access changes
how the exchange owner polls, not what counts as a completed round. Under
conductor ownership, grant 2 supplies the blocking wait or scheduled same-conductor wake. Under main
ownership, the mechanism ladder can use a scheduled connector or API poll even
when scheduling cannot target a subagent.

## Scheduled Wake Contract

A scheduled wake changes re-entry, not detection. Every wake executes the same
detector contract, through the script or equivalent API/connector snapshots,
with the exact frozen baseline and expected head. Never recompute either value.
Carry the request-artifact token, or the equivalent connector ID set, across
every wake for an inclusive pending request.

On each wake:

- Review activity or clean pass: confirm round attribution, cancel if current,
  otherwise scan reactions and re-arm when unresolved.
- Merge conflict: cancel and hand back per §merge-conflict.
- Covered cap expiry or quiet snapshot: re-arm unless the overall deadline has
  arrived. Two consecutive wakes with no successful complete snapshot make the
  watch broken rather than quiet.
- Invalid, unavailable, or incomplete detection: cancel and fix the call or
  transport instead of treating the round as quiet.

For the script these states are exits 0 or 3, exit 4, exit 2 with its
coverage fields, and exits 64, 69, or 75. Size each script cap just under the wake gap; a
connector wake normally takes one complete paged snapshot. At the overall deadline, run
one final `--cap-minutes 0` script poll or complete connector snapshot so the
tail is scanned, then stop and report quiet, pending, or incomplete. The
scheduler must be cancellable and must avoid overlapping runs.

## Cadence and Cap

Poll every 60–90 seconds when no model call is needed, through a script or
connector. If each poll wakes the model, use roughly 4–5 minutes within host
limits. Set one 20–30 minute deadline and keep it, the baseline, head, and
request token across runs. Choose `--cap-minutes` by host:

- **Codex:** Use the whole minutes remaining if the host keeps the process
  interruptible and its results retrievable. Shorten the cap to fit below any
  process limit, leaving room for startup and final API reads.
- **Claude Code and other hosts:** Keep the four-minute default, shortened
  to fit the host limit and remaining time. Claude's cache behavior motivated
  this default; it need not govern Codex waits.
- **Scheduled wakes:** Keep each run shorter than the wake gap. Each wake
  must resume the same exchange owner.

For agent waits, process polls, and execution-cell waits, use the longest
interruptible wait allowed by the tool, active host instructions, and deadline.
A host's short-wait rule applies even if the tool accepts more. Handle events
and wait again as needed, without messages that only report unchanged state.

Prefer resuming on completion where supported. Otherwise keep waiting in the
foreground; end the turn only if the host reliably resumes the same agent.
Longer processes and scheduled wakes can still cause empty model calls.
Removing mandatory timeout calls or commentary requires an app/runtime change.

When less than a minute remains, wait until the deadline within host limits,
then take the final snapshot with `--cap-minutes 0`. Report covered expiry,
pending review, or incomplete coverage. Timeout alone isn't completion.
