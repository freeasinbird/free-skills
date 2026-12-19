# Batch GraphQL Reads in `tracker-refresh.sh`

Chose to prefetch units and open units' prerequisites into per-key cache files
with batched `issueOrPullRequest` GraphQL queries, then run the existing unit
loop unchanged, over rewriting the unit loop around batch responses. Keeping
batching as a cache-warming pre-pass preserves today's ordering, error labels,
retry behavior, and fallback semantics on every code path.

## Decisions

- **Caches then today's loop, over a batch-driven loop.** `prefetch_batches`
  populates per-key state, body, and close-event files under `$TMPD` before
  the existing loop runs. `issue_state` and `closed_state_read` read from
  those files when present and fall back to today's `gh_read` calls otherwise.
  Separating unit (`bbody`) and prerequisite (`bmeta`) cache prefixes prevents
  a bodyless prerequisite record from ever serving a unit read.
- **One attempt per batch, over retrying through `gh_read`.** When a single
  alias fails to resolve, `gh api graphql` exits 1 with a `gh: Could not
resolve...` message that `gh_err_permanent` does not match, which would
  sleep 3 seconds before failing. Trying each batch once and falling back to
  per-issue `gh_read` calls keeps failure latency low and avoids touching
  `gh_err_permanent` (which stays in step with `land-approved-prs`). A failed
  batch logs one stderr line without quoting `gh`'s stderr and never fails the
  run on its own.
- **Line-prefix framing with `--jq` validation and one BWK `awk` split, over
  per-key `jq` calls or JSON parsing in shell.** Inside `--jq`, each alias is
  validated for key shape (`^i[0-9]+$`), allowed `__typename`/`state` pairs,
  field types, and absence of control characters or backslashes in metadata
  fields before emitting `@tsv` `S` and `C` lines and `<alias><TAB>B<TAB>`
  body lines. A single `awk` pass then verifies requested aliases, contiguous
  `S`/`C`/`B` order, and exact field counts, writing into a chunk directory
  only after the whole answer parses and closing each file for BWK `awk`'s
  open-file limit.
- **Chunk size 50 and 9-digit number cap, over unbounded queries.** Each
  repository is queried in chunks of at most 50 unique numbers of 1 to 9
  digits without leading zeros, staying safely within GraphQL's 32-bit `Int`
  and avoiding oversized queries. Numbers outside that range skip the batch
  and fall back to per-issue reads.
- **Keep `test-merge-cleanup-write.sh` and `test-merge-cleanup-reconcile.sh`
  unedited.** Both suites' shims answer GraphQL with a single `issue` alias,
  which `--jq` discards, so both suites continue exercising the per-issue
  fallback path end to end with zero edits.

## Refute-First Pass

Because a batched GraphQL response crosses a returned-object trust boundary,
we ran an automated equivalence comparison (`refute-compare.py`, outside the
checkout) comparing `origin/main`'s `tracker-refresh.sh` against the new
script across 60 seeded generated trackers (seed 675, 180 total checks):

- **Coverage:** 1 to 55 units across up to 3 repositories (crossing the
  50-unit chunk boundary), CRLF and comment trackers, every close-event and
  permission outcome, >9-digit issue numbers, missing fixtures, unrecognized
  states, and hostile bodies imitating `S`/`C`/`B` records.
- **Variants compared:** Clean batched runs, forced failed-batch fallback
  runs, and corrupted/malformed batch JSON answers.
- **Result:** 0 mismatches in exit code, stdout bytes, and final stderr status
  line across all 180 checks, with 0 per-issue `issue view` or `-F number=`
  calls on clean runs and no leaked `gh` stderr on failed batches.
- **Base-suite compatibility:** Running `origin/main`'s unedited
  `test-merge-cleanup-refresh.sh` against the new script passed 1102 of 1104
  assertions, failing only on the two `api graphql` call-count checks that
  predate batched GraphQL reads.

One fresh-context reviewer (GPT 6.3 Astra, high effort) reviewed the fixed
change before push:

- **Confirmed and fixed:** `--jq` allowed missing fields inside a `ClosedEvent`
  (such as `repository: {}` on a merged `PullRequest` closer), treated an
  omitted `stateReason` on an `Issue` as JSON `null`, and ignored a non-null
  `stateReason` on a `PullRequest`, caching partial or contradictory records
  instead of falling back per issue. Tightened `--jq` to require
  `has("stateReason")` on `Issue` records, `actor` and `closer` keys,
  non-empty strings on non-null actors and closers, full
  `merged`/`repository.nameWithOwner` fields on `PullRequest` closers, and
  `stateReason == null` on `PullRequest` records, with regression cases.
- **Confirmed and fixed:** A global replacement broke the validation `gh` shim
  in `test-merge-cleanup-refresh.sh` with nested single quotes, leaving
  `calls.log` empty during validation tests. Replaced it with a quoted heredoc
  and added an assertion that a valid invocation logs a `gh` call.
- **Confirmed and fixed (non-blocking):** `evals/scored/lib/gh`'s `issue view`
  searched only `issue/<N>.json` while the new batched handler also resolved
  `pr/<N>.json`. Updated `issue view` to fall back to `pr/<N>.json` so batch
  and per-issue paths agree, matching real `gh`.
- **Declined:** A third-round claim asked `--jq` to whitelist `stateReason`
  enum values instead of accepting any non-control string. Today's per-issue
  classifier intentionally accepts any `stateReason` string on `OPEN` and
  non-`COMPLETED` `CLOSED` issues (such as GitHub's `DUPLICATE` or future enum
  values), and the contract keeps that classifier unchanged.

## Timing

- **Live multi-unit tracker (`freeasinbird/free-skills#680`, 10 units):**
  5.423 s (11 `gh` calls) before vs. 1.841 s (2 `gh` calls) after, with
  identical stdout, stderr, and exit code.
- **Offline refresh suite (`scripts/test-merge-cleanup-refresh.sh`):**
  101.728 s (1104 assertions) before vs. 141.240 s (1200 assertions, default
  bash) and 132.050 s (1200 assertions, macOS bash 3.2 and BWK `awk`) after;
  1213 assertions pass after adding the pre-push review regression cases.
  The offline increase comes from adding 109 new assertions (including 50- and
  51-unit bulk fixtures) and the test shim's multi-file `jq` assembly.

Revisit when GitHub changes `gh api graphql` partial-error behavior, when
trackers routinely hit GraphQL query-size limits at 50 bodies per chunk, or
when another skill needs shared batched issue reads.
