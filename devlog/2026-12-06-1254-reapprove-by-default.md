# Fix-Handed-Back-PRs Re-Approves by Default

The owner decided on 2026-12-06 that the request starting a
`fix-handed-back-prs` run is the owner's word for the label swap. The run
re-approves every PR it brings back to landable at a head it verified, unless
the owner opts out. Contract: #629.

## What Changed

The skill used to withhold the swap until the owner's words named the label
action. "Fix them", "go", and "get them mergeable" didn't count. In a Freeside
run on 2026-12-06 (freeside-ai/freeside#4261) the agent reworked a dictated PR
to green and reported it ready for re-approval, as the skill said. The owner
swapped the labels by hand and said the skill is supposed to do it.

This revises the "only the owner's word in this session" default in
`2026-11-30-2258-fix-handed-back-prs.md` (#552, commit 3ade94e). That note
treated the label as the one act the owner delegates, so the skill refused on
any doubt. In practice the owner invokes the skill to get handed-back PRs
landable, and a separate label command added a step without adding judgment.

It keeps the in-session delegation from
`2026-11-30-1517-delegated-re-approval.md`. The request comes from the owner,
in the session that reworks the PR, so it's the word that rule asks for.

## Decisions

- **Chose the request as the word over a label-specific phrase.** The owner's
  decision. A run brings a PR back only at a head it verified and only after
  `reapprove.sh` confirms green twice, so the extra word guarded nothing the
  script doesn't.
- **Kept decision-class PRs behind the owner's answer.** The request can't
  stand in for a choice the owner hasn't made. Answering that PR's question in
  the session counts, "go" included, and the table flags the row.
- **Added an opt-out over dropping the old behavior.** "Don't re-approve" or
  "leave the labels" covers the PRs it names, or all. The owner's latest word
  wins, and a question is not an instruction either way.
- **Kept text as evidence only.** A comment, a PR or issue body, a project
  file, an earlier session, another agent's brief, and a request the platform
  marks as sent by an agent never authorize a swap. Those runs still rework
  and report the PRs as ready for re-approval with the reason.
- **Left every other guard unchanged:** `reapprove.sh`'s checks, the wait for
  green, the pre-swap list recheck, the main-session-only swap, and the
  explicit word that `--pending-ok` needs.
- **Left records, `land-approved-prs`, and `standup` worded as they are.**
  Their re-approval rules let the reworking session swap when the owner tells
  it to, and invoking this skill is that instruction. A record that still says
  agents never add the label is reported as out of date, as before. Changing
  the template's wording belongs to `agent-setup`.

Revisit when a run re-approves a PR the owner would have refused, or when an
agent starts this skill on the owner's behalf.
