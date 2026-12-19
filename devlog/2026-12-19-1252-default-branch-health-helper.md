# Extract a Shared Default-Branch Health Helper

Standup and sprint both read default-branch health from GitHub, and sprint
walks up to three first parents when the tip is still running. Moving that
read and walk into `skills/standup/default-branch-health.sh` (#677) puts a
returned-object trust boundary in a shell script that callers consume as JSON.

## Decisions

- **Chose six `status` values over the four in the original draft** (agent
  decision, codified in #677's contract). The six values are `red`,
  `no-answer`, `running`, `passed`, `no-checks`, and `read-failed`. Standup
  needs `no-checks` distinct from `passed` so a repository without checks on
  its default branch (such as free-skills) reports no conclusive checks rather
  than passed. Carrying `read-failed` in `status` alongside exit 4 keeps the
  JSON line self-describing and lets callers reuse a resolved `branch` or
  `tip` while discarding partial check results.
- **Chose to rewrite `scripts/test-sprint-branch-read.sh` in place over
  adding a second test script** (agent decision, matching #677's non-goals).
  Keeping the existing script path preserves its CI matrix job without editing
  `.github/workflows/markdown.yml` or branch protection.
- **Chose strict allowlist validation on forge responses over passing raw
  fields through** (agent decision). The helper runs `gh api --jq` filters
  that reject non-object payloads, traversal branch segments, non-hex SHAs,
  unknown conclusions or status states, and empty HTTP bodies, failing closed
  with `read-failed` and exit 4.

## Refute-First Pass

Before committing, we checked the returned-object trust boundary against
adversarial forge payloads and compared one-commit classification with the
previous `survey.md` command block (`8d19ae8`):

- **Confirmed and fixed: branch-name path traversal.** `@uri` leaves `.`
  unencoded, so a forge returning `../tags/v1` as `default_branch` would
  escape `git/ref/heads/`. Rejected empty, `.`, and `..` segments in the repo
  filter while keeping per-segment encoding for names with slashes, quotes,
  and `#`.
- **Confirmed and fixed: array response on `git/ref/heads/<branch>`.** GitHub
  returns a JSON array when a ref prefix matches multiple refs instead of an
  exact branch. Required `type == "object"` and a hex `.object.sha` before
  recording `tip`.
- **Confirmed and fixed: malformed `.parents` entry, sentinel collision,
  embedded NUL bytes, and abbreviated SHAs.** Using `.parents[0].sha // ""`
  turns `[{}]` into an empty string, an unvalidated `.parents[0].sha` equal
  to `ROOT` collides with the root sentinel, an embedded `\u0000` truncates
  on Bash 3.2 `read`, and an abbreviated SHA defeats commit pinning.
  Validated tip and parent SHAs as full 40- or 64-character ASCII hex via
  `explode` inside the `jq` filters before raw output leaves `jq`, and
  replaced regex enum checks (whose `$` allows a trailing newline in
  Oniguruma) with exact string equality.
- **Confirmed and fixed: incomplete pages and missing `conclusion` keys.**
  An incomplete page such as `{"total_count":1,"check_runs":[]}` could read
  as `no-checks`, and an object missing its `conclusion` key evaluated
  `.conclusion == null` as `running`. Required `total_count` on every
  check-runs and check-suites page, verified seen counts against
  `total_count`, and required `has("conclusion")` before accepting `null`.
- **Confirmed and fixed: oversized `--walk-parents` skipped the walk.** An
  integer past Bash 3.2's signed 64-bit range failed `[ "$walked" -lt ... ]`
  and returned `running` with exit 0 without reading a parent. Rejected
  unrepresentable `--walk-parents` values at CLI validation with exit 64.
- **Confirmed and fixed: empty responses, unknown states, and space-split
  check names.** Added a per-page sentinel so empty HTTP bodies fail closed,
  pinned GitHub's conclusion and status enums so new failure states cannot
  fall through to `no-checks`, switched the `awk` join to tab-separated
  JSON-encoded names, and stripped `http2debug` from `GODEBUG`.
- **Disproved by check: one-commit classification drift.** Comparing the old
  `8d19ae8` block (fed to a scratch classifier built from the prose rules)
  against the helper over 292 generated one-commit fixtures produced zero
  mismatches.
- **Allowed by explicit decision: partly cancelled parent and read order.**
  Stopping the parent walk on a partly cancelled commit with a `success` run,
  and reading check runs before check suites, keep the owner decisions in
  [2026-12-12-0941-red-branch-holds-implementers.md](2026-12-12-0941-red-branch-holds-implementers.md).

## Revisit When

- GitHub adds a new check-run conclusion or commit-status state that this
  helper should classify instead of rejecting as `read-failed`.
- `standup-survey.sh` (#678) needs fields beyond the eight keys in the JSON
  object.
