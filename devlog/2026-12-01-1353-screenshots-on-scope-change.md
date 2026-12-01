# Ask for Pictures When Review Adds a Visible Change

The canonical "Keep the PR body current" rule now lists Screenshots among the
sections a scope change updates. It also says a commit that changes something
visible needs its own pictures. Contract: #573. This is on the
mandatory-note list, since it changes a canonical managed convention that
downstream projects copy.

## Decisions

- **Chose a listed section plus a sentence over the list alone.** In the case
  #573 reports, an agent added a visible change to an open PR and updated the
  listed sections. It left a Screenshots line that only explained why an
  earlier change couldn't be captured. Adding Screenshots to the list alone
  reads as "touch the section", which that agent would have satisfied. The
  sentence names the action: new pictures for the new visible commit, even
  when the section already explains missing ones. Rejected: the list alone.
- **Took the owner's wording from the issue.** One project already carried
  it outside its managed blocks, so adopting it upstream removes that drift
  on the project's next sync.
- **Left the list's earlier omission as unintended.** The section list in
  `2026-10-21-2254-pr-body-contract.md` didn't weigh Screenshots and reject
  it, so this change revises no earlier decision.
- **Pinned both phrases with a test.**
  `scripts/test-pr-body-current-rule.sh` fails if the canonical bullet loses
  either phrase. A reword of the bullet's lead words fails it too, so the
  rule can't drop out silently.

Revisit when `docs/agent-workflow.md` §pr-body takes over the update rule,
since the canonical bullet would then only point there.
