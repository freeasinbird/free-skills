# Reshape the Standup Report as a Briefing

`standup` now opens with a bold verdict, letters its actions, groups them by
what the owner must do, and keeps each action's fields and the run's details
under Details. Issue #616 holds the contract. The agreement rules don't
change. This meets a revisit condition of the
[launchable-actions note](2026-11-29-1215-launchable-standup-actions.md):
joining a running batch, among other things, made the report's numbers
confusing.

## Evidence

An audit on 2026-12-03 read nine standup sessions across three projects. The
owner approved the direction in that session.

- **Numbers collided with issue numbers.** An owner asked which "2" a reply
  meant, since action 2 and issue #2 were both in the report. One session's
  numbers reached 28.
- **Half the questions asked nothing.** Of 25 Decide actions in seven reports,
  13 recommended "no" or "not yet".
- **The point sat below the run details.** One report spent about 45 lines to
  say that three boxes could be ticked and one decision was open.
- **The format drifted,** in three shapes over three days, since the template
  sat in a text fence and never said to render Markdown.

## Decisions

- **Chose letters over numbers.** A letter can't be read as an issue. After Z
  come AA, AB, and on, and a letter is never reused. A letter such as "A" or
  "I" can also read as a word; the existing rule that asks about an unclear
  part of a reply covers that.
- **Chose groups that follow the kinds** (Runs on "go", Needs your answer,
  Needs your hands) over the old Fix staleness, Start work, Waiting on the
  owner, and Close out groups. The old groups followed the skill's rules, not
  the owner's next move. The old sections still decide each finding's kind and
  its order inside its group, so "go" covers the same actions as before.
- **Chose a Held line over a question** for a hold with nothing to decide: a
  fence waiting on an event, open Exit evidence, and an exclusive unit. A
  question whose answer can only be "not yet" costs the owner a reply. The
  owner can still name a Held item, which joins as any other closed-list
  request does.
- **Kept every agreed field, in Details,** over cutting fields to shorten the
  report. Agreement covers what the owner read, so a Request or Answers line
  can't go. The summary bullet is written from its Details entry, so it never
  promises more.
- **Chose that a bare number names a fixit rank** after a standup report,
  since no standup action has a number now. When that report also lists the
  issue with that number, fixit asks, since standup would read it as the
  issue. A pre-push review found that collision. A bare "go" or "yes" is still
  asked about.

Revisit if owners still reply to the wrong action, or if Details grows back to
the length the summary was meant to replace.
