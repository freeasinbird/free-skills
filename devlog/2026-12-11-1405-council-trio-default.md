# Council Defaults to Opus, Fable, and Neon

Council's default panel is now the two of Opus, Fable, and Neon that the lead
isn't running on. Codex joins only when named. The owner decided this in chat
on 2026-12-11. It replaces the "one member per reachable provider" default
from `2026-11-18-1850-council.md` and narrows the default-model fallback from
`2026-12-02-1124-council-default-models.md`.

## Decisions

- **Chose the Opus, Fable, and Neon trio over one member per provider.** The
  owner asked for it directly. The lead's own model never sits, so each lead
  gets the other two. No reason was given for dropping Codex from the
  default, so none is recorded here.
- **Chose an empty seat over any substitute.** When a default seat can't run,
  because no route reaches it, its family isn't offered, or it fails, the
  seat stays empty. The owner picked this over seating Codex as a fallback
  and over filling the seat from the trio with the lead's own model in a
  fresh context. One remaining member runs as a single review; in scoring
  mode it doesn't run, since a lone member returns no scores.
- **Kept the rung honest for a Neon lead.** Opus and Fable are both Claude
  models, so that panel reports rung 2. Both members still differ from the
  lead, but the rung measures how independent the members are of each other.
- **Seated Opus and Neon for a lead outside the trio.** This is the agent's
  choice, not an owner decision. It keeps two providers on the panel.
- **Kept the preferred families for seats named only by provider.** "Codex"
  still means Sol, "Claude" Opus, and "Gemini" Neon, with the same-provider
  fallback from the 2026-12-02 note. Only the default seats lost the fallback.
- **Dropped re-seating a failed default seat.** Before this, a failed default
  seat could be replaced to keep the rung. That conflicts with the empty-seat
  decision, so the rung drops instead. This reverses the re-seat rule in
  `2026-11-18-2209-council-failed-seats.md`.

Revisit when the owner wants Codex back in the default panel, when a trio
family is renamed or retired, or when single reviews from an empty seat turn
out to be common enough that a fallback would pay.
