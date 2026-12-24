# Recognize Former PR Heads in Worktree Sweep

Landing batches typically rebase an approved PR onto the latest default branch
before merging. The original linked worktree stays at the pre-rebase commit,
which is neither an ancestor of `origin/main` nor equal to the merged head.
Issue #701 extended `skills/merge-cleanup/worktree-sweep.sh` to recognize those
worktrees through forge proof without weakening any destructive-deletion guard.

## Decisions

- **Chose exact forge-listed head or force-push commits over patch matching.**
  A non-ancestor branch qualifies only when a merged, same-repository PR with
  matching `headRefName` lists that exact 40-character lowercase hex tip as
  `headRefOid` or a `HeadRefForcePushedEvent` `beforeCommit` or `afterCommit`.
  Patch matching (`git cherry` or `git patch-id`) ignores whitespace and can
  match unmerged edits, and ancestor heuristics can match commits never
  reviewed.
- **Required local base ancestry for `mergeCommit.oid` in sweep modes.** A
  matched PR counts as landed only when its `mergeCommit.oid` is a local commit
  (`git cat-file -t` equals `commit`) and an ancestor of the pinned
  `$BASE_OID`. Unfetched merge commits fail closed to `unmerged` rather than
  aborting the sweep with `LOOKUP_FAILED`.
- **Added explicit `--repo` across all modes and narrow remote inference in
  sweep modes.** Explicit `--repo <host/owner/name>` requires `gh` (exit 69)
  and turns any failed or malformed forge read into `LOOKUP_FAILED` (exit 4)
  before any removal runs. Omitted in sweep modes, `worktree-sweep.sh` infers a
  single credential-free HTTPS, SSH, or SCP URL with a dotted host, skipping
  local paths, dotless SSH aliases, multi-URL or credential-bearing remotes,
  and missing `gh` silently. `--remove-head` never infers a remote so existing
  callers keep their `moved` refusal unless `--repo` is passed.
- **Validated every returned field and OID across all pages before matching.**
  The PR query aliases the nested timeline page info as
  `more: pageInfo { hasNextPage }` so `--paginate` pages only `pullRequests`,
  then paginates `timelineItems` whenever `more.hasNextPage` is true. A
  malformed payload from a successful `gh` call exits 4 in every mode, while a
  failed `gh` call under an inferred remote leaves that branch `unmerged` so
  ancestor-merged siblings still process cleanly.
- **Keyed the pass-1-to-pass-2 cache on exact `(branch, tip)`.** Pass 2
  rechecks each candidate before removal. Keying on both branch and tip avoids
  repeat forge calls when the branch did not move, while any concurrent commit
  misses the cache and re-evaluates.

## Refute-First Findings

One fresh-context reviewer (Gemini Neon at high effort, the author's provider,
since no user or project instruction permits sending the change to another
provider) audited the destructive removal path, remote URL parser, and GraphQL
trust boundary. The offline matrix in `scripts/test-merge-cleanup-sweep.sh`
served as the second check.

- **Hostname validation missed interior `-.` and trailing `-` labels.**
  Confirmed by trace. The `*-.` arm copied from `listing-trackers.sh` matched
  only strings ending in `-.`, letting `bad-.host` and `bad.host-` pass. Fixed
  to `*-.* | *-` in both `--repo` validation and remote inference, with
  regression cases added.
- **Non-object HTTP 200 JSON bypassed `LOOKUP_FAILED` under inferred remotes.**
  Confirmed by trace and `jq`. Indexing `.errors` before checking
  `type != "object"` caused `gh --jq` to exit non-zero on payloads such as
  `[]`, making inferred mode treat a malformed payload as an unavailable forge
  check instead of exiting 4. Fixed by checking `type != "object"` first in
  both filters, with a regression case added.
- **A literal `"-"` OID could mimic a null commit field.** Confirmed by trace
  during implementation. Both `jq` filters now reject `"-"` as a non-null OID
  or `mergedAt` value, emitting `BAD` to trigger `LOOKUP_FAILED`.
- **Credential leak or SSH-alias misrouting in remote inference.** Disproved by
  trace and tests. HTTPS rejects any `@` in authority, SSH rejects empty or
  colon-bearing userinfo, SCP rejects `/` before `:`, dotless hosts skip
  silently, raw URLs are never printed, and `GH_DEBUG` and `GODEBUG`
  `http2debug` are stripped before calling `gh`.
- **Pass-2 recheck bypassed by forge cache.** Disproved by trace and tests. A
  concurrent commit made between pass 1 and pass 2 changes `tip`, misses the
  `(branch, tip)` cache, and keeps the worktree as `unmerged`.
- **Unfetched merge commit aborting an offline or partial fetch.** Disproved by
  tests. `git cat-file -t` confirms the merge commit exists locally before
  `git merge-base --is-ancestor`, keeping the branch `unmerged` with exit 0.

## Revisit When

- GitHub stops exposing `beforeCommit` or `afterCommit` on
  `HeadRefForcePushedEvent`, or another forge needs former-head sweeps.
- Hosted repositories adopt SHA-256 object IDs and the 40-character hex OID
  validator needs widening.
