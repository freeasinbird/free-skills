# Native GitHub Stacks Stop Before the Rebase

Chose to have `land.sh` stop `native-stack` for a PR in a native GitHub stack,
before any rebase, push, or CI wait, over finding out at the merge. GitHub
refuses the ordinary merge for a stack's PRs, so the earlier behavior spent a
rebase and a CI run on a PR that could not land. Issue #704 carries the
contract.

This replaces one part of `2026-10-18-1825-stacked-prs-report.md`: the
native-stack passage in its first decision, including the
`gh stack rebase --upstack` remedy. Its second "Revisit When" condition has
been met. A forge API exposes membership, and on 2026-12-24 a native-stack
parent, bennelsonweiss/fleet#210, stopped `merge-refused`. Everything else in
that note stands.

## Decisions

- **The remedy is leaving the stack, not rebasing it.** The old note assumed
  that the refusal came from non-linear history. GitHub's message says a stack
  member must be merged through the asynchronous merge API. The fleet PR
  landed about a minute after it left its stack, with no rebase.
- **Stop, don't merge through the asynchronous API.** GitHub documents that a
  stack merge rebases the next PR. That would probably change the next PR's
  approved head, which `list-ready.sh` filter 4 then excludes.
- **The lander never dissolves a stack.** The stack is the owner's structure.
  GitHub's guide to managing stacks says that each removed PR keeps its base
  branch, and that merged and queued PRs stay in the stack. The hand-back
  still asks the owner to check each PR's base, because nobody has unstacked a
  PR here and compared its base before and after.
- **An engine guard, not a readiness filter.** A filter in `list-ready.sh`
  would change which approved PRs count as ready, and that is the owner's
  decision.
- **Dependent PRs stay; native registration needs the owner's request.** The
  canonical stacking rule keeps base-branch stacks, which the lander handles.
  It names no tool, because any tool may register a stack by default.

## Refute-First Findings

The guard trusts one field that the forge returns, so the pass tried to make a
stack member read as "not in a stack" and an ordinary PR read as a member.

- **Disproved: an error body or another record reads as unstacked.** The
  filter prints `none` only for an object whose `number` is this PR's and
  whose `stack` is missing or null. `{}` and a failed read are both
  `LOOKUP_FAILED native-stack`, pinned in `scripts/test-land.sh`.
- **Disproved: `gh`'s own notices corrupt the answer.** gh 2.108.0 prints a
  hint after a single-PR read, but on stderr. Standard output held only the
  filter's word.
- **Allowed: no live stack member was read.** None was available. The field's
  shape comes from GitHub's REST docs. A different shape under `stack` is
  `LOOKUP_FAILED`. If GitHub stopped sending the field, the merge would stop
  `merge-refused`, as it did before.
- **Allowed: a PR can join a stack between the last check and the merge.**
  GitHub then refuses the merge, so nothing lands wrongly.

## Revisit When

- GitHub lets the ordinary merge API land a stack's PRs.
- The asynchronous merge keeps the next PR's head, which would keep its
  approval valid.
