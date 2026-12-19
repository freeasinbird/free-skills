# Let Agents Tick Exit Items That Truly Hold

The owner asked that agents tick tracker Exit items that are truly met, and
bring only judgment calls or items they can't confirm to a human. Standup
reports kept saying "the tracker says the owner ticks Exit items" and turned
verified items into owner questions.

## Decisions

- **Chose to drop the owner from the close sentence over keeping it as
  advice.** The tracker format's template said a tracker closes when "the
  owner ticks these". Standup passes a tick only when no project rule keeps
  agents from it, and agents read that sentence as such a rule. The template
  now says an agent ticks an item it has verified, and the owner decides any
  that needs judgment. This revises the owner decision recorded in the
  [close-question note](2026-11-28-2052-standup-close-question.md) and
  [stale-exit note](2026-11-19-2245-climb-delivery-and-stale-exit.md): the
  tick is no longer reserved to the owner.
- **Chose to name the older wording over repairing live trackers.** Open
  trackers in downstream projects still carry the old sentence. The format
  and standup's tick check both say that sentence doesn't keep agents from a
  tick, on a tracker or in a project's scaffolded copy of the format, so
  nothing downstream needs an edit before agent-setup's next sync. Rejected:
  a sweep that rewrites old trackers, which would touch closed-out history
  and many repositories.
- **Chose "needs judgment" as a recorded outcome over a new action class.**
  Standup's survey now records an outcome that rests on taste, quality,
  sufficiency, or the agent's low confidence as can't be checked here, with
  the reason. Close Out gives it its own row, and its tick waits on owner
  words that name the item, since a bare "yes" names no reason.
- **Chose separate Launch ticks on a finished tracker over one close
  question.** Review found that a finished tracker got one close question, so
  a verified item still waited on the owner whenever another item didn't
  pass. Each passing item now gets its own Launch tick, and the close waits on
  it. A tracker with a unit closed unmerged keeps one question, since the
  owner then decides the gate as a whole.
- **Kept standup's agreement step.** A tick is still a forge write that runs
  on the owner's "go", like every other standup write. The change makes a
  verified tick a Launch action instead of an owner question; it doesn't let
  the survey write.

Revisit when merge-cleanup or another skill should tick Exit items without a
standup, such as right after the evidence unit merges.
