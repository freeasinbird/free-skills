# Add Together Actions to Standup

`standup` now has a fourth action kind, Together, for an owner-run step that
the session can prepare and drive. The owner's part can't be handed over:
hands, a device, a secret, or a production stop or start. The session does the
rest, and only when the owner names the action and agrees to its step list.
Issue #618 holds the contract. This builds on the
[briefing report note](2026-12-03-0847-standup-briefing-report.md) and the
[checked recommendations note](2026-12-03-0913-standup-go-checked-recommendations.md).

## Evidence

An audit on 2026-12-03 read nine standup sessions across three projects. In
four, the owner handed an owner-only item back to the session. Twice an agent
drove an owner-run check well when improvised, with the owner supplying only
the hands-on steps. 15 of 44 proposed actions were Yours, and they arrived as
bare tasks with no steps and no preparation.

## What Changed

The checked recommendations note "Kept the three kinds and the closed list".
The closed list of Launch acts still holds at nine. A fourth kind was added
because a Together action isn't a Launch act: no "go" runs it, and its writes
come from a step list the owner reads and agrees to, not from the closed list.
That note rejected a new kind for checked confirmations because "go" already
covered them. Here "go" must not cover the new kind, so a kind of its own is
what keeps it out.

## Decisions

The owner approved the direction on 2026-12-03, and planning answered six
questions the same day.

- **Chose this session over a new thread or a background run.** The agreement
  and each owner stop live here. A step on another machine goes through
  `place-work`, only as the exact command the list shows; where its guide
  would start a thread, that step is the owner's.
- **Chose writes named by the agreed list over growing the closed list.** A
  list states each write and its target before anything runs. It never holds
  an approval, a merge, a landing, an approval label, a claim, a body edit, a
  close, or another closed-list act such as a tick.
- **Chose one comment at most on the unit's issue.** Closing an owner-run unit
  stays the owner's act.
- **Chose owner entry for secrets over chat.** A secret never enters the
  transcript, the steps file, a comment, a command line, or a brief. A host
  tool that hands a secret to a command without showing it may be used.
- **Chose a step-by-step steps file,** so a part-done action resumes at its
  first unfinished step on the owner's word.
- **Left the tracker format alone.** Standup decides Together from its own
  reads, so a unit in class `owner` still never counts as startable.
- **Chose no `Waits on` for a Together action.** A task that still waits on
  another action isn't offered as Together yet, so an agreed list never starts
  by itself when a wait ends, as §order would start other actions.
- **Kept Yours the default.** A task is Together only when its check passes.
  "Can't tell" means Yours, and the survey reads nothing more to find a step.
- **Kept "never paste text into a command".** Steps may draw on a writer's
  text, but a command runs only a script or tool that the files at the tip or
  the project's instructions name, with arguments the session chose.

## Refute-First Findings

A fresh-context reviewer tried to make a Together action write before
agreement, write outside its list, run a stranger's command, or leak a secret.

- **Disproved:** Writes before agreement, a pre-agreeing naming message, and
  "go", a range, a group, "do what you recommend", an up-front request, or a
  sprint's "go" or wake running one. Also an approval or claim in a list, a
  stranger's command, a secret asked for in chat, and going past an owner
  stop.
- **Confirmed, fixed:** A secret the owner volunteered in chat would be copied
  into the steps file with their words. It's now left out, not repeated, and
  the owner is told to replace it.
- **Confirmed, fixed:** An unknown step reran on "carry on", since it was the
  first unfinished step. It now runs again only on words that name it.
- **Confirmed, fixed:** Naming a failed action again could yield a list that
  skips the failed step. A new list now repeats it.
- **Confirmed, fixed:** A list could tick an Exit item, edit a tracker, or lift
  a fence outside §close-checks. Closed-list acts are now barred from lists.
- **Confirmed, fixed:** `place-work` could start a thread for a step, against
  "this session". Such a step is now the owner's.
- **Confirmed, fixed:** A bare "yes" or "go" to a list clashed with the
  open-question rules, and a stranger's text could fill an offer's "My part".
  The list names what agrees to it, and the offer needs a trusted source.

Revisit when a Together action writes something the owner then undoes, or when
issue #619 gives the session owner-run work to start by itself.
