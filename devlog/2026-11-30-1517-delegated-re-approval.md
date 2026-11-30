# Delegate Re-Approval After a Hand-Back

The owner decided on 2026-11-30 that an agent may re-add the approval label
to a handed-back PR it reworked, when the owner says so in that session. A
PR's first approval stays the owner's alone. Downstream projects inherit the
new wording through `land-approved-prs` and `agent-setup`.

## What Changed

Four rules said agents never add the approval label: the lander's Landing
Record section, the record template in the lander and in `agent-setup`,
standup's Authorization section, and this repository's own landing record.
The owner now reworks handed-back PRs after nearly every landing batch. In a
Freeside session on 2026-11-30 the owner told the session to swap the labels
on two PRs it had reworked (freeside-ai/freeside#3906 and #3908). The rules
as written made that a violation.

This revises `2026-10-19-1549-approval-by-permission.md`, which called
applying the approval label "the act agents never perform", and the lander's
original rule in `2026-10-18-1027-land-approved-prs.md`. Those notes treated
every approval as the owner's first reading of a PR. A re-approval is
different: the owner already approved the PR once, the hand-back names what
stopped it, and the owner asked for the rework in the same session.

## Decisions

- **Chose rewording the existing rules over stating the exception only in the
  planned rework skill.** The owner's decision. One skill adding the label
  while four rules forbid it would leave an agent to weigh instructions that
  contradict each other.
- **Chose in-session delegation over a standing permission in the record.**
  The owner's word must come in the session that did the rework, for that
  PR. A comment, a PR or issue body, a project file, or another session's
  message never counts, so text an agent reads can't grant approval.
- **A landing batch never re-approves.** In a batch the lander still never
  adds the label and never treats a chat message as approval. Only the
  session that reworked the PR can hold the delegation.
- **Standup still runs none of it.** Its rule now says that re-approval
  belongs to the reworking session, so no standup answer adds the label.
- **The readiness filters need no change.** `list-ready.sh` counts a label by
  its actor's repository role, so a label an agent adds under the owner's
  account already counts. It binds approval to the head at the label event,
  so a re-approval has to follow the final push.
- **No migration for existing records.** The parser reads only the first
  backticked value on the Approval bullet, so a record with the old sentence
  keeps working. `agent-setup` doesn't report the old sentence as drift.
- **Reworded with the four, as the same rule:** the Hand-back bullet in this
  repository's record, which said only a person removes that label; the
  lander's Hand-Back section; `agent-setup`'s Landing Labels paragraph and
  its eval expectation; and standup's worked example.

Revisit when a project wants re-approval without the owner in the session,
when something other than a session reworks hand-backs, or when a delegated
re-approval lands a PR the owner would have refused.

Follow-up: #552 adds the skill that reworks handed-back PRs under this rule.
