# Council Default Models

Council now seats a preferred model family per provider when no one names a
model: Opus for Claude, Sol for Codex, and Neon for Gemini. The contract lives
in issue #410. This note records owner decisions that would otherwise exist
only in chat.

## Decisions

- **Chose the newest Sol for Codex seats and the newest Opus for Claude seats
  over the lead's choice or the CLI's configured default.** The owner decided
  this in chat on 2026-11-18. The owner's reason wasn't recorded in the issue
  or available to the implementing session, so it isn't recorded here either.
  Before this change, "one strong model per reachable provider" left the pick
  to the lead, and a `codex exec` route without `-m` fell back to the user's
  configured default, then `gpt-6-astra`.
- **Added Neon for Gemini seats.** The owner asked for this in chat on
  2026-12-02, while the Opus and Sol change was in review; no reason was
  given. Before it, a Gemini seat got the lead's pick.
- **Chose family names over pinned version IDs.** Version numbers change
  often, so the skill names a family and seats the highest version the route
  lists. Eval fixtures still use concrete IDs as test data.
- **Chose to pass the model explicitly on every route that takes one.**
  Relying on a CLI's configured default makes the seat depend on local
  settings the cost statement can't see.
- **Chose a same-provider fallback for an unavailable default model, even
  when the rung would hold.** Council's failure rules from #409 re-seat a
  failed member only when the rung would drop, so a three-provider panel whose
  Sol launch failed would just lose its Codex seat. An unavailable default
  model is a choice of model, not a failed member, so council seats another
  model from the same provider and says why. Only "not offered" qualifies:
  the route's list lacks the family, or a launch error says the model isn't
  available. Every other failure stays under When a Member Fails.
- **Kept named models out of the fallback.** A named model that isn't offered
  leaves its seat empty, as the Named members rule already required. A seat
  named only by provider counts as a default seat and does fall back. Callers
  that pin a panel, such as hill-climb, pass named models, so their panels
  don't drift.

Revisit when a provider renames or retires the Opus, Sol, or Neon family, or
when the owner changes the preferred families.
