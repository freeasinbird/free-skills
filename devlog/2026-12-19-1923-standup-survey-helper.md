# Script Standup's Mechanical Survey

Standup, sprint, and fixit all gather open issues, tracker candidates,
collaborator permissions, open PRs, and local worktree state before making
readiness or ranking decisions. Bundling those reads into
`skills/standup/standup-survey.sh` (#678) introduces a returned-object trust
boundary across untrusted GitHub issue and PR bodies, `gh` JSON responses,
and sibling helper stdout and stderr.

## Decisions

- **Chose `gh --jq` stream splitting plus an in-script BWK `awk` JSON parser
  over requiring `jq` or `python3` at runtime** (agent decision). Each `gh`
  list call emits `tojson` on line 1 (saved verbatim to `issues.json`,
  `prs.json`, or `report-prs.json`) followed by ASCII Unit Separator
  (`\x1f`) metadata records and `B\t`-prefixed body lines. A strict
  recursive-descent JSON parser in BWK `awk` parses
  `default-branch-health.json` and `worktree-sweep.out` without adding a new
  runtime dependency beyond bash 3.2, BWK `awk`, `gh`, and `git`.
- **Chose four explicit modes (`full`, `recheck`, `fixit`, `permissions`)
  over separate scripts or flags that mix snapshots** (agent decision).
  `full` gathers the complete standup and initial sprint snapshot; `recheck`
  skips `report-prs.json`, `worktree-sweep.sh`, and
  `default-branch-health.sh`; `fixit` includes `reactionGroups` and skips
  `merge-cleanup` helpers entirely so fixit keeps its lighter install
  requirements; and `permissions` lets the agent run a second batched lookup
  for claim authors or `exclusive-with` staters discovered after reading
  comments.
- **Chose strict separation between occupancy PR reads and report PR reads
  over reusing one list** (agent decision, matching #678's contract).
  `prs.json` stays a single limit-1000 read whose capped state remains
  incomplete even when `report-prs.json` succeeds at a higher limit,
  preventing a report read from masking incomplete occupancy evidence.
- **Chose fixed wave concurrency (`wait "$pid"`) over `wait -n` or polling**
  (agent decision). Bash 3.2 lacks `wait -n`, and polling adds sleeps; fixed
  waves up to `--max-jobs` run `tracker-refresh.sh` concurrently, preserve
  every worker's exit code regardless of completion order, and require no
  sleeps.
- **Chose to keep all judgment in prose** (agent decision, matching #678).
  The helper reports raw facts, completeness flags, and artifact paths
  without bodies in stdout, leaving readiness filtering, `exclusive-with`
  and `stacked-on` resolution, plan checks, threads, and authorization in
  `skills/standup/references/survey.md` and its callers.

## Refute-First Pass

Before committing, we audited the returned-object trust boundary and
untrusted-input parsers against adversarial inputs and added offline
regression cases in `scripts/test-standup-survey.sh`:

- **Confirmed and fixed: `IFS=$'\t' read` field collapse.** Bash treats
  tabs as IFS whitespace and collapses adjacent empty fields, shifting
  subsequent columns when an optional field (such as `failed_commit`) is
  empty. Switched internal records to non-whitespace ASCII Unit Separator
  (`\x1f`) and validated or stripped control characters (`< 32`) via
  portable `jq` `explode` checks.
- **Confirmed and fixed: flat dotted JSON key collision.** Flattening
  nested JSON keys with `.` let an untrusted object with `"merge": {}` and a
  top-level `"merge.oid": "<40-hex>"` forge a landed worktree candidate.
  Percent-encoded `%`, `.`, and `[` inside object keys before forming path
  keys so top-level keys cannot collide with nested objects or array indices.
- **Confirmed and fixed: mid-line HTML comments and hex-color false
  matches.** A mid-line `<!--` hid following lines in GFM without being
  recognized when checking only column-zero `<!--`, and matching `#[1-9][0-9]*`
  without a trailing word-boundary check matched hex tokens such as `#12abc`
  in PR close-keyword scans and `## Units` extraction. Added inline-code-aware
  comment tracking, inline `<!-- ... -->` stripping, 4-space code-block
  skipping, and trailing `[A-Za-z0-9_]` rejection.
- **Confirmed and fixed: exit-0 `tracker-refresh.sh` with empty stdout.**
  Accepting an exit-0 `OK` stderr line without verifying readable `## Units`
  in `<N>.md` could admit a truncated refresh into `verified`. Isolated
  empty or unitless refresh stdout as `unreadable` and preserved recoverable
  units from `issues.json`.
- **Confirmed and fixed: `--default-branch ../bad` prefix traversal and
  helper branch-segment validation.** Added `../*` to the CLI branch
  rejection pattern and rejected empty, `.`, and `..` path segments in
  `default-branch-health.json`'s `branch` field.
- **Confirmed and fixed: `gojq` regex incompatibility on `\u0000`.** Go's
  RE2 engine in `gh --jq` rejects `\u` inside `test(...)`. Replaced regex
  control-character checks with `explode | any(. < 32)` and `explode | map`
  sanitization so filters behave identically in `gh` (`gojq`) and `jq`.
- **Confirmed and fixed: PR close-keyword false negatives and 400-digit
  numeric overflow.** Skipping 4-space lines dropped nested-list closes, an
  unpaired backtick or unclosed mid-line `<!--` hid trailing closes, and
  converting 400-digit issue tokens with `+ 0` emitted invalid JSON (`inf`).
  Kept nested-list lines and unpaired backtick or comment tails in PR close
  scans (failing safe toward occupancy), bounded parsed issue numbers to 15
  digits as strings, and required `repository` objects on
  `closingIssuesReferences`.
- **Confirmed and fixed: Enterprise Managed User logins, `flowchart-elk`,
  unreadable comment-tracker recovery, and older Git worktree listing.**
  Allowed `_` in collaborator logins (matching `tracker-refresh.sh`),
  accepted `flowchart-*` diagram headers and paragraph-scoped mid-line
  comments in tracker detection, added raw-body `## Units` recovery on
  failed comment or off-list trackers, fixed misaligned `fixit`
  `foreign_units` columns, and added a fallback when Git rejects
  `worktree list --porcelain -z` (exit 129).
- **Confirmed and fixed: visible unit before mid-line comment, `GH-N` and
  formatted PR closes, renamed-repository slugs, and quadratic comment
  rescans.** A unit line such as `- [ ] #12 <!-- note` dropped `#12` before
  entering comment state, PR close scans missed `Closes GH-13`, `**Closes:**`,
  and Markdown issue links, renamed repositories mismatched literal `--repo`
  slugs on `closingIssuesReferences`, and rescanning for `-->` on each
  unclosed `<!--` grew quadratically. Extracted the visible prefix before
  mid-line `<!--`, derived each PR's canonical `owner/name` from its `url`,
  added `GH-N`, emphasis, and Markdown-link close parsing, excluded
  comment-tracker host issues from outside counts, handled nested parentheses
  in lane names, and replaced comment lookahead with linear backward passes.
- **Confirmed and fixed: bracketed markdown links, numeric branch names,
  `\b`/`\f` JSON escaping, and large-input linearity.** `unwrap_md_links`
  paired `[` in checkboxes (`- [ ] Closes [#16](...)`) with a later `](`,
  swallowing keywords; awk compared numeric branch names (`2.1` vs `2.10`)
  numerically; `j_esc` omitted `\b` and `\f`; and 65 KB repeated `closes` PR
  lines or 1 MB `WORKTREE dirty` records scaled quadratically in BWK awk. Restricted
  Markdown link unwrapping to `\[[^\[\]]+\]\([^()\n]+\)`, forced string
  comparison on branch names, added `\b`/`\f` escaping and underscore-emphasis
  plus single-line comment close handling, aligned trailing-hyphen login
  acceptance with `tracker-refresh.sh`, and added fixed-window buffering to
  the JSON parser and close scanner.
- **Disproved by check: raw-body leakage and command substitution from issue
  or PR text.** Tested titles and bodies carrying `$(touch ...)` and
  backtick payloads plus body sentinel strings; no command ran, no body
  sentinel appeared in stdout JSON, and every raw artifact stayed inside the
  mode-`0700` run directory.
- **Allowed by explicit decision: unverified `## Units` recovery on
  unreadable issue trackers.** When `tracker-refresh.sh` fails on an issue
  tracker, recovering local `#N` references from `issues.json`'s `## Units`
  section (or setting `units_known: false` when absent) matches `survey.md`
  §trackers and §overall so unreadable-tracker overlap still blocks starts.

## Revisit When

- `tracker-refresh.sh`, `worktree-sweep.sh`, or `default-branch-health.sh`
  changes its output schema, status line format, or exit codes.
- `skills/standup/references/survey.md` adds a new mechanical forge read
  that should join `standup-survey.sh` or changes its PR field list.
