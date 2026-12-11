# Add a Default Cross-Provider Reviewer Pairing

The owner decided that pre-push review of risky work should have a built-in
reviewer choice when the user or project sets no reviewer order. When Gemini
Neon wrote the change, Claude Opus reviews; when Claude Opus or Fable wrote it,
Gemini Neon reviews. `docs/agent-workflow.md` §pre-push-review and its
agent-setup scaffold carry the pairing, so projects inherit it on their next
sync.

## Decisions

- **Revised "Kept the order out of the canonical text."** Owner decision.
  `2026-11-30-1110-cross-provider-review.md` left the order to each user or
  project, so with no order the agent picked any allowed provider. The owner
  now wants a predictable default. A user or project order still replaces it.
- **Kept the pairing a preference, not permission.** Owner decision. The
  2026-11-30 rule that silence isn't permission still holds. A project must
  still allow sending the change to the paired provider; when it doesn't, the
  agent falls through to any other allowed provider as before. Counting the
  pairing as permission would have sent every synced project's risky changes
  to Google or Anthropic unless it opted out.
- **Accepted that the pairing fires only with a separate grant.** A reviewer
  order already grants permission and replaces the pairing, so the pairing
  applies only where the user or project allows the paired provider without
  setting an order, such as "any provider may review." A project with neither
  keeps its old reviewer. To get the pairing, allow the provider without
  naming an order.
- **Named families, not versions.** The pairing follows council's preferred
  families and picks the highest version the route lists, so a model release
  doesn't need a convention change. When the route lists none of the family,
  the provider's strongest listed model reviews, as council falls back within
  a provider.
- **Covered only the authors the owner named.** A change written by another
  model, such as Sonnet or a Codex model, has no default and uses any other
  allowed provider, as before.

Revisit when another provider joins the owner's routine authoring, or when a
paired family stops being that provider's strongest reviewer.
