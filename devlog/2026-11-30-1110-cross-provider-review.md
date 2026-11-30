# Prefer Another Provider for Pre-Push Review of Risky Work

The owner decided (#548) that pre-push review of risky work should prefer a
reviewer from a model provider other than the author's, where the platform can
reach one and the user's or project's instructions allow sending it the change.
`docs/agent-workflow.md` §pre-push-review and its agent-setup scaffold carry
the rule, so every project set up with agent-setup inherits it on its next
sync.

## Decisions

- **Chose one reviewer from another provider over keeping a same-provider
  reviewer.** Owner decision. The section already called a same-model delegate
  only partly independent but never said what to prefer. Some hosts also tell
  agents never to switch provider unasked, so the procedure has to say which
  reviewer comes next.
- **Chose one reviewer over a panel or a second reviewer.** A round still runs
  one completed review. The preference only changes who that reviewer is.
- **Chose stated permission over treating a reachable provider as
  permission.** The change goes to another company, so silence isn't consent.
  A reviewer order that names a provider or one of its models allows that
  provider, and a prohibition from either the user or the project wins. The
  rule itself grants nothing.
- **Kept the order out of the canonical text.** The user or project supplies
  it, so projects aren't tied to one provider, model, or effort level, which
  change more often than this procedure does.
- **Chose to fall back rather than stop the push.** An unavailable reviewer
  gives way to the next, then to the author's provider, then to the existing
  fallback. A project that wants to stop instead adds its own rule.

## Evidence and Limits

One project already ran such a rule. Its cross-provider reviews found real
defects before push, including a behavior change. Nobody compared them with
same-provider reviews of the same changes, so the size of the benefit is
unknown.

## Relation to the Council Decision

This doesn't reverse `2026-11-19-0528-pre-push-without-council.md`, which
dropped council from pre-push because a panel costs one high-effort run per
member every round. This adds no reviewer. That note's "Revisit when"
condition hasn't been met and isn't the reason for this change.

Revisit when someone compares cross-provider and same-provider reviews of the
same risky changes, or when agents send changes to a provider nobody allowed.
