# Project Checks

These details apply only to free-skills. Read the section named by AGENTS.md
at the step where it applies.

## Readability

```sh
./scripts/check-readability.sh [file ...]
```

The report prints one row per Markdown file. It includes word count, median
and maximum sentence length, sentences over 40 words, and maximum paragraph
length.

All lengths use whitespace-separated word counts. The report exits 0 after
any successful run and doesn't enforce readability thresholds.

Gate prose changed since a branch or commit's merge base with:

```sh
./scripts/check-readability.sh --gate --base origin/main [file ...]
```

Touched sentences may have at most 40 words, and touched paragraphs may have
at most 120. Put `<!-- readability: allow -->` on its own line to start an
exempt region. End it with `<!-- readability: end -->`, or let it continue to
the end of the file. For an untracked file, run `git add -N <path>` before a
local gate check. Gate mode prints per-file word deltas without enforcing
them. It exits 1 for length violations and 2 for usage or environment errors.

## Python Helpers

Apply the runtime rule in [AGENTS.md](../AGENTS.md#conventions) to
bundled helpers. The Python used to run contributor checks and evaluations
doesn't establish a user's prerequisites. Use a maintained Python build
with 3.9 as the minimum API version.

### Launcher and Fallback

Pair each `name.py` outside a skill's top-level `evals/` with an executable
`name.sh` with LF endings in the same directory. Publish the shell command. Copy
`PYTHON_LAUNCHER` from [the checker](../scripts/check-skill-structure.sh).
Replace `MODULES` with the sorted, comma-and-space separated import names,
including `sys`. For example, `import concurrent.futures` contributes
the full name `concurrent.futures`.
The checker compares the complete launcher to keep the probe and execution
paths identical across helpers.

Use a trusted installation and PATH. The launcher looks up `python3`,
checks for selected Apple developer tools before using the macOS shim,
and probes the version and required imports before doing work. It runs
the probe and script with `-I -S` to exclude the checkout, user packages,
Python environment settings, and site initialization from import resolution.
Use one Python process for the batch after the probe.

In `SKILL.md`, name `python3`, the minimum version, and the fallback on
exit 69. Missing prerequisites leave stdout empty and send the user to
that fallback on stderr. Use an equivalent checked path or stop before
acting. Preserve distinct data errors and child exits. Never install a
runtime automatically or retry a failed write through another path.

### Static Checks

`./scripts/check-skill-structure.sh` parses and compiles helper source
without running it. Use direct module imports. Only compiler directives
may use `from __future__`. Avoid dynamic imports. The checker rejects
`__import__` and checks full module names against `PYTHON_MODULES`.
To use another standard library module, verify its isolated import on
both platforms at the version floor and current release, then add its
name in the same change. Test the APIs used, too.

Call one `argparse.ArgumentParser` with explicit keyword arguments and
the default option prefix. Call `add_argument` directly with literal
names and actions. Skip subparsers, disable abbreviations and automatic
help, and declare help explicitly if supported.

```python
import argparse

parser = argparse.ArgumentParser(allow_abbrev=False, add_help=False)
parser.add_argument("-h", "--help", action="help")
parser.add_argument("-r", "--repo")
args = parser.parse_args()
```

Document each long option and single-letter alias outside `evals/`.
The checker attributes these options to the launcher and checks fenced
examples against the declarations. Avoid generated options and custom
parsing. The checker looks for `python3` and `69` in visible `SKILL.md`
text. Review whether the fallback actually preserves the checks.

### Before Shipping

Run `bash -n` on the launcher. Run the same offline fixtures on macOS
with Bash 3.2 and BWK `awk` and Linux with Bash 5 and its default `awk`.
On both, verify the interpreter selected by the launcher with Python 3.9
and a current supported release. Exercise standalone filters where used
with `jq` 1.6 and current on both platforms.

- Check absent, old, and broken interpreters and missing modules. Verify
  exit 69 leaves no writes. Test import shadowing and operation without `jq`.
- Bound untrusted input, reject ambiguous records, validate fields and
  repository identity, and preserve byte contracts. Use argument vectors.
- Check malformed data, child failures, and out-of-order results. For a
  migration, compare artifacts, stdout, stderr, and exits on the same inputs
  before replacing the old helper.

## CI

Two workflows run on every pull request. `.github/workflows/commit-messages.yml`
publishes the `check` context for the exact feature-branch commit range against
the commit-message rules below. `.github/workflows/markdown.yml`
publishes `markdown-checks` for Markdown lint and formatting, the touched-prose
gate, prose-tic, list-capitalization, skill-structure, README Needs,
behavior-export, managed-sync, and review-convergence layer checks, plus one context for every
script test matrix. Its `markdown-required` context passes only when
`markdown-checks` and every matrix context pass.

A third workflow, `.github/workflows/macos-bash.yml`, runs only when a pull
request changes a `.sh` file anywhere in the tree or the workflow itself.
Its single job uses macOS Bash 3.2, system `awk`, and system `sed` for the
readability gate without file arguments and all `scripts/test-*.sh` suites
except `test-capture.sh`. That JavaScript suite can launch Chrome and stays
on Ubuntu. The scored runner uses a fake agent.

The macOS job runs up to three suites at once and times out after 25
minutes. It sits outside
`markdown-required` and branch protection. A failure still blocks
`land-approved-prs`, which checks all reported runs and waits up to 30
minutes by default.

Branch protection on `main` requires `check` and `markdown-required`, both
from GitHub Actions, and requires branches to be up to date before merging.
Adding a script test matrix therefore needs no protection change. Keep the
fan-in job's `if: always()`: a skipped required check counts as passing.

To update a branch with GitHub's **Update branch** button, choose **Update
with rebase**. Its default merges the base in, and `check` then fails on that
merge commit.

## Commit Messages

Pull-request CI runs
`bash scripts/check-commit-messages.sh <base-ref> <head-ref>`. Locally, run
`bash scripts/check-commit-messages.sh origin/main HEAD`.

The script resolves the merge base and checks every non-merge commit in
`merge-base..head`. Mainline commits before the merge base stay out of the
checked set. One run reports every offending commit and rule.

The range must hold no merge commit. A branch is refreshed only by rebasing
onto its base, so a merge of the base or any other branch into it fails.

Every checked commit must satisfy all of these mechanical rules:

- **Require a subject and body.** Line 2 must be blank. At least one non-blank
  body line must follow.
- **Constrain the subject.** Use at most 72 characters, no ending period, and
  no lowercase ASCII letter at the start. Acronym-, identifier-, and
  digit-led subjects are valid.
- **Forbid Conventional Commit prefixes, regardless of case.** The forbidden
  types are:

  - `build`, `chore`, `ci`, `docs`, `feat`, and `fix`.
  - `perf`, `refactor`, `revert`, `style`, and `test`.

  Scoped and breaking forms, such as `feat(api):` and `refactor!:`, are also
  forbidden.

- **Forbid temporary markers, regardless of case.** This covers `fixup!` and
  `squash!` prefixes and standalone `WIP` markers.
- **Forbid review-cleanup prefixes, regardless of case.** The forbidden
  prefixes are:

  - `Address review`, `Address PR review`, and `Address pull request review`.
  - `Apply review feedback`, with optional `PR` or `pull request` before
    `review`.
  - `PR feedback` and `Pull request feedback`.

  Fold that work into its owning commit instead.

- **Limit body lines to 72 characters.** A line without whitespace is exempt,
  so an unbreakable URL, object ID, or ref can remain intact.

## Conditional Tests

Run each suite when its stated trigger applies.

- Watcher validation matrix green when babysit-pr's `watch-review.sh`
  changed (`./scripts/test-watch-review.sh`)
- Review-routing matrix green when babysit-pr's routing text or fixtures
  changed (`./scripts/test-babysit-pr-routing.sh`)
- Prose-tics matrix green when the prose-tic check changed
  (`./scripts/test-check-prose-tics.sh`)
- List-capitalization matrix green when the check changed
  (`./scripts/test-check-list-capitalization.sh`)
- Readability matrix green when `check-readability.sh` changed
  (`./scripts/test-check-readability.sh`)
- Commit-message validation matrix green when the commit-message check changed
  (`./scripts/test-check-commit-messages.sh`)
- Branch-name matrix green when `check-branch-name.sh` changed
  (`./scripts/test-check-branch-name.sh`)
- Skill-structure matrix green when the structure check changed
  (`./scripts/test-check-skill-structure.sh`)
- README Needs matrix green when `check-readme-needs.sh` changed
  (`./scripts/test-check-readme-needs.sh`)
- Behavior-export matrix green when `check-behavior-export.sh`, its sample, or
  a skill's `export/` changed (`./scripts/test-check-behavior-export.sh`)
- Prompt-verification matrix green when the documented snippets or their
  regression script changed (`./scripts/test-prompt-verification.sh`)
- Capture validation matrix green when visual-evidence's `capture.mjs`
  changed (`./scripts/test-capture.sh`)
- Landing engine matrix green when land-approved-prs' `land.sh`,
  `export/guidance/pre-merge.md`, or merge-cleanup's `delegation-record.sh`
  changed (`./scripts/test-land.sh`)
- Readiness-list matrix green when land-approved-prs' `list-ready.sh`,
  `landing-record.sh`, anything under its `export/`, or merge-cleanup's
  `delegation-record.sh` changed
  (`./scripts/test-list-ready.sh`)
- Landed-since matrix green when land-approved-prs' `landed-since.sh` or
  `landing-record.sh` changed (`./scripts/test-landed-since.sh`)
- Handed-back-list matrix green when fix-handed-back-prs' `list-handed-back.sh`
  or `handed-back-lib.sh`, land-approved-prs' `landing-record.sh`, or
  merge-cleanup's `delegation-record.sh` changed
  (`./scripts/test-list-handed-back.sh`)
- Re-approval matrix green when fix-handed-back-prs' `reapprove.sh` or
  `handed-back-lib.sh`, land-approved-prs' `landing-record.sh`, or
  merge-cleanup's `delegation-record.sh` changed
  (`./scripts/test-reapprove.sh`)
- Link-skills matrix green when `link-skills.sh` changed
  (`./scripts/test-link-skills.sh`)
- Reconciliation validation matrix green when merge-cleanup's
  `reconciliation-ledger.sh` changed
  (`./scripts/test-merge-cleanup-reconciliation.sh`)
- Inventory validation matrix green when merge-cleanup's
  `worktree-inventory.sh` changed
  (`./scripts/test-merge-cleanup-inventory.sh`)
- Sweep validation matrix green when merge-cleanup's `worktree-sweep.sh` or
  `delegation-record.sh` changed (`./scripts/test-merge-cleanup-sweep.sh`)
- Landing validation matrix green when merge-cleanup's
  `base-landing-plan.sh` changed
  (`./scripts/test-merge-cleanup-landing.sh`)
- Tracker-listing matrix green when merge-cleanup's `listing-trackers.sh`
  changed (`./scripts/test-merge-cleanup-listing.sh`)
- Orchestration validation matrix green when merge-cleanup's
  `merge-cleanup.sh` or `delegation-record.sh` changed
  (`./scripts/test-merge-cleanup.sh`)
- Refresh validation matrix green when merge-cleanup's
  `tracker-refresh.sh`, or an evaluator or vector under its `export/`, changed
  (`./scripts/test-merge-cleanup-refresh.sh`)
- Write validation matrix green when merge-cleanup's `tracker-write.sh`,
  `tracker-refresh.sh`, or `export/evaluators/` changed
  (`./scripts/test-merge-cleanup-write.sh`)
- Reconcile validation matrix green when merge-cleanup's
  `tracker-reconcile.sh`, `tracker-write.sh`, `tracker-refresh.sh`,
  `export/evaluators/`, `reconciliation-ledger.sh`, `delegation-status.sh`, or
  `delegation-record.sh` changed
  (`./scripts/test-merge-cleanup-reconcile.sh`)
- Scored-eval runner matrix green when `run-scored-eval.sh` changed
  (`./scripts/test-run-scored-eval.sh`)
- Scored-grader matrix green when agent-setup's scored `grade` scripts or
  `lib/grade.sh` changed (`./scripts/test-agent-setup-graders.sh`)
- Handoff-wait matrix green when plan-and-handle's `wait-for-handoff.sh`, or
  the handoff signal's definition in its `SKILL.md`, changed
  (`./scripts/test-wait-for-handoff.sh`)
- PR-body rule test green when the "Keep the PR body current" bullet in
  `canonical-sections.md` changed (`./scripts/test-pr-body-current-rule.sh`)
- Default-branch read test green when standup's `default-branch-health.sh`
  changed (`./scripts/test-sprint-branch-read.sh`)
- Standup survey matrix green when standup's `standup-survey.sh` changed
  (`./scripts/test-standup-survey.sh`)
- Tracker close-rule test green when the template's close sentence or the
  owner-run definition in `tracker-format.md` changed
  (`./scripts/test-tracker-close-rule.sh`)
- Exit-edit matrix green when standup's `tracker-exit-edit.sh`, or
  merge-cleanup's `tracker-refresh.sh` or `export/evaluators/`, changed
  (`./scripts/test-tracker-exit-edit.sh`)
- Council rung 3 contract test green when the Rung 3 Contract in
  `skills/council/SKILL.md` changed
  (`./scripts/test-council-rung-3-contract.sh`)
- Place-work guide-lookup matrix green when place-work's `find-guide.sh`
  changed (`./scripts/test-place-work.sh`)
