# Sprint Asks Owner Questions Through the Prompt

`sprint` now asks each owner question through the platform's question prompt,
after the update that records it. Where no prompt works, the update asks it
again every 3 hours, and one warning goes out 1 hour before the end time. The
owner decided the channel on 2026-12-05 in #627.

## Evidence

A sprint on a downstream tracker on 2026-12-04 hit two planner questions, one
about 11 hours and one about 3 hours before its end time. Both went out only
as text in an update. The sprint then woke about every 28 minutes with no
change until the end time stopped it. The owner answered both after the stop,
so two units that one-word answers would have freed did no work overnight.

## Decisions

- **Chose the ask-the-user prompt over a push notification** (owner
  decision). The app shows the prompt as a question waiting on the owner,
  while a notification is easy to miss and carries no answer. The skill names
  the capability, not a tool, per the platform-agnostic invariant.
- **Accepted that an open prompt pauses the sprint** over keeping passes
  running beside it. The session waits on the prompt, so a merge that lands
  meanwhile starts its unit only after the owner answers. Nothing launches
  unchecked: the pass after the prompt checks the stops first, and running
  delegates go on.
- **Chose a 3-hour repeat and a 1-hour warning, on existing wakes,** over a
  new timer. The wait script exits about every 28 minutes, so a pass lands
  inside the warning window without a timer, sleep loop, or scheduled task.
- **Let the owner move the end time mid-sprint** in their own words. Before,
  only a restart took a new end time, so a warning had no useful answer short
  of letting the sprint stop.
- **Kept the update as the full record** over replacing it with the prompt. A
  condensed or resumed session, and a host where the prompt fails, still have
  every question with its letter.

Revisit if the pause costs real work, such as merges that sit while a prompt
waits, or if a host's prompt returns at once instead of holding the turn.
