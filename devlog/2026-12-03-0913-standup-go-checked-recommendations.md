# Let "Go" Run Standup's Checked Recommendations

`standup`'s "go" now runs a tick, a close, or a fence lift when the survey's
check of it passed, and every question that stays is briefed with its options
and a recommendation. Issue #617 holds the contract. This replaces one rule of
the [launchable-actions note](2026-11-29-1215-launchable-standup-actions.md),
"'Go' still never answers a question", which rested on the
[standup note](2026-11-28-1440-standup-skill.md)'s reason: letting "go" cover
an Exit tick would make the agreement mean whatever the report listed.

## Evidence

An audit on 2026-12-03 read nine standup sessions across three projects, from
2026-11-28 to 2026-12-03.

- **"Go" covered 4 of 44 proposed actions** in seven reports: 4 Launch, 25
  Decide, and 15 Yours. Three reports said that "go" ran nothing.
- **Verified confirmations waited as questions.** An Exit tick that the survey
  had already rechecked at the tip needed its own answer, and the owner
  accepted each one they answered.
- **The owner asked for this,** as "Go with recommendations" and "Do the
  recommended not dones", and approved the rule on 2026-12-03.
- **Questions arrived without a recommendation.** In four sessions the owner
  asked for one, then took it.
- **Confidence alone wasn't enough.** One early report made four confident
  recommendations that were wrong.

## What Changed

The standup note's reason still holds for a recommendation the report can't
back: "go" shouldn't mean whatever the report listed. It no longer holds for a
confirmation whose check passed, because the report now names that check, the
owner reads it before "go", and `references/run.md` §close-checks runs it again
before each write. "Go" still never answers a Decide.

## Decisions

- **Kept the three kinds and the closed list,** and grew the list from six to
  nine: tick an Exit item, close a tracker's or a unit's issue, and lift a
  fence. Chose this over "anything recommended and reversible", which the
  launchable-actions note rejected because a list is checkable. Each new entry
  is Launch only when its named check passed. A new kind for checked
  confirmations was rejected too: "go" already means every Launch action.
- **Chose one narrow fence case over judging any stated condition.** A lift
  rides with "go" only when the fence's own line names an event on a numbered
  issue or PR here, and the forge's own state shows it happened. A condition
  that only a comment or record shows, a fence the owner lifted in a comment,
  and a fenced unit with an active claim stay questions, since no forge state
  backs them.
- **Kept a close with an item that can't be checked here as a question,**
  recommended "close it". No check passed for that item. The same holds for a
  tracker with a unit that closed unmerged.
- **Kept the up-front request narrow.** "Start what's ready" still covers only
  the repairs and the Start actions, because the owner hasn't read the checks
  yet.
- **Chose that a bare "do what you recommend" covers "go" plus each
  recommended answer,** over keeping it to named actions. The owner used those
  words for exactly that. A recommended "not yet" runs nothing, and while a
  question is open the reply is asked about, as a bare "go" is.
- **Chose a read-only `brief <letter>` over a longer survey.** A recommendation
  that needs more reading than the survey makes is offered as a brief, which
  runs only when the owner names it and writes nothing.
- **Kept every run-time check.** §close-checks is the only guard at run time,
  and the text it reads can be anyone's, so its conditions didn't loosen; only
  who can trigger them widened.

## Refute-First Findings

A fresh-context reviewer tried to make "go" write on a stranger's text, and an
up-front request write at all.

- **Disproved:** A stranger's text can't make "go" tick or close. Evidence
  counts only when it's a merged PR or a writer's close, and outcomes come from
  merged files or writers' comments. An up-front request ticks, closes, and
  lifts nothing.
- **Confirmed, fixed:** A Launch close passed its recheck when an item became
  "can't be checked here". It now fails for a close agreed as Launch.
- **Confirmed, fixed:** A fence line with a second condition, or a line in a
  stranger's unit body, could pass the lift check. The line must now be on a
  surveyed tracker, with the event as its whole condition.
- **Confirmed, fixed:** A delegate reading for a brief wasn't told to run no
  command from issue text. Its brief now carries both read-only rules.
- **Allowed:** A "start what's ready" reply after the report covers only its
  Start actions, as the up-front rules already say.

Revisit when a "go" writes a tick, a close, or a lift that the owner then
undoes.
