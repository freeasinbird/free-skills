# Plan a Goal Into a Tracker

The owner asked for a way to plan work larger than one pull request, and
approved this scope on 2026-12-23 after three outside models reviewed a wider
proposal. No skill turned an outcome into a tracker: plan-work-unit plans one
issue, and sprint, standup, and merge-cleanup need a tracker that exists.

## Decisions

- **Chose the shared tracker format as it stands over a new shape.** A goal is
  the tracker's opening sentence, its "done when" checks are the Exit, and its
  tasks are the Units. The other skills already read and repair that shape.
- **Chose "goal" over milestone, wave, and initiative.** It's the plainest word
  for an outcome. Some agent hosts have a goal command that keeps one session
  working until a condition holds, so the skill is `plan-goal`, never `goal`,
  and its description names the difference.
- **Left out any text about what agents may do without the owner.** The
  reviewers agreed on this. sprint ignores permission written in an issue, so
  the text would either do nothing or become a second way to authorize work.
- **Chose the full expected task list over filing only the first tasks.** The
  owner wants to see the whole plan and its graph. When later tasks depend on
  an open question, the skill files the experiment and the choice as tasks, and
  only describes the rest. The proof task waits on the choice, so it never
  looks ready early.
- **Chose dependency-order filing over a batch script.** Freeside's
  `file-unit-batch.py` files stubs, then fills in the numbers. Filing
  prerequisites first gives every Dependencies field a real number without a
  script to maintain. The skill still uses a project's own batch tool.
- **Chose never to edit an issue last written by someone without write access.**
  plan-and-handle holds such an issue, and a writer's edit clears the hold and
  adopts all the text. Adding a Dependencies field would have done that
  unnoticed.
- **Chose to hold the new tracker when an issue it can't edit lacks a needed
  dependency.** Tracker tools read readiness from that field alone, so the task
  could start early. The issues are still filed, because the missing edge may
  need a new issue's number. Fencing it on the new tracker was the other option, but any other
  tracker that lists the issue would still offer it.
- **Left out replanning, sorting a backlog into goals, and any roadmap.** An
  owner can ask for issue and tracker edits today. Two of the three reviewers
  asked to cut replanning from the first version.

Revisit after three to five real goals. Add replanning if hand edits keep
leaving trackers wrong, and add a script if filing leaves wrong numbers or
duplicates.
