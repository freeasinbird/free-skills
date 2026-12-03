# Give Sprint's Updates Standup's Briefing Shape

`sprint` now sends each pass's update the way standup sends its report:
rendered Markdown, a bold verdict first, and a letter on each item that needs
the owner, with a question briefed with options and a recommendation. The
owner asked for this on 2026-12-03, after the three standup changes that day
([briefing](2026-12-03-0847-standup-briefing-report.md),
[checked "go"](2026-12-03-0913-standup-go-checked-recommendations.md), and
[Together actions](2026-12-03-1003-standup-together-actions.md)).

## Evidence

Sprint's opening report and agreement already came from standup, and each of
those changes carried its sprint edits. Only the update a pass sends kept its
own template, and it repeated what the briefing note found in standup: a text
fence, the point below the events, and questions with no recommendation.

## Decisions

- **Chose letters from the steps file's next free letter** over unlettered
  update lines. Sprint keeps its record in standup's steps file, so a letter in
  an update never collides with the report's, and a reply such as "F keep"
  names one item.
- **Chose that an update adds nothing that "go" runs** over letting a pass
  offer work that became possible mid-sprint, such as closing a tracker whose
  units all merged. Sprint's boundary keeps a unit that appears later waiting
  for the owner's word, and a pass reads only what its event needs, so it has
  no survey to back a checked recommendation. A new "standup" offers that work.
- **Chose the update as `plan-and-handle`'s question relay** over sending
  both. In a sprint, a relayed question would otherwise reach the owner twice,
  once unlettered. The relay's three-question limit still holds.
- **Kept Together out of updates.** Sprint's rule 4 keeps a Together action
  standup's, so a review or an approval prompt that appears mid-sprint is
  Yours, with what the owner does and what it unlocks.

Revisit if owners still ask which update item a reply meant, or ask a sprint
to run work that a pass found, such as a tracker close (see #551 for the
landing case).
