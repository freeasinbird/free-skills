# Make Standup's Actions Launchable Whole or in Part

`standup` ends its report with one numbered list of actions, and the owner can
launch any part of it with one reply. `plan-and-handle` takes units that are
already planned, and units added while its batch runs. Issue #535 holds the
contract. It builds on the [standup note](2026-11-28-1440-standup-skill.md) and the
[close-question note](2026-11-28-2052-standup-close-question.md).

## Earlier Decisions Changed

The owner's request changes three decisions. Each rested on the assumption that
an action the report doesn't fix in full is safer asked for again.

- **"Prompts are never run"** (the standup note). "Go" named nothing exactly,
  so a planner edit or a tick needed a message of its own. Every action now
  shows its exact request and effect, so a word that names it is enough. "Go"
  still never answers a question, and some actions stay the owner's alone.
- **Recommending a close from evidence state, without judging the outcome** (the
  close-question note). Merged evidence made standup recommend closes whose
  items didn't hold. It now checks each outcome, read-only, before recommending.
- **Not saving Prompts in the steps file** (the close-question note, declined
  there). Numbers that carry across reports need every action saved.

## Decisions

- **Chose a closed list of what Launch may do,** over a rule such as "anything
  reversible". A list is checkable, and each new entry needs a decision.
- **Chose three kinds over two.** A question with a recommended answer is not the
  same as a step only the owner can take, and one label for both hid it.
- **Put already-planned units in `plan-and-handle`.** Handling them from standup
  as separate implementers would escape the window, cap, and brake. The check
  fails closed, because a stranger's plan would otherwise start an implementer
  that no planner vetted.
- **Chose joining a running batch over a second batch.** Two batches would each
  count against their own window. An ended batch isn't reopened, since its
  report is out and its unknown units may still be running.
- **Chose a new thread in the other repository's own project** over working there
  from this session. That project's instructions then govern. This session's only
  direct write there is one shown issue.
- **Chose to let a question hold only its own part.** Earlier, an unclear part
  stopped everything. The parts that name an action are clear on their own.
- **Chose `claude-fable-5-2` for contract planners,** the owner's default. It's
  written as issue numbers, because a list carries no tracker to read classes from.
- **Chose that a close that waits, waits whole,** ticks included. Splitting one
  answer into a tick now and a close later left two rules for one reply.

## Review Findings

A refute-first reviewer attacked every write and launch, and a prompt-crafter
critique read both skills. Both ran in fresh contexts.

- **Confirmed, fixed:** A close passed when the check of a ticked item failed
  with an error, since "no check shows otherwise" was then true.
- **Confirmed, fixed:** A unit's issue with no acceptance criteria could close,
  and its author, its tracker's refresh, and a tracker in its body weren't
  checked.
- **Confirmed, fixed:** A stranger's comment could show an outcome or an event.
  Only records by someone who can write here count.
- **Confirmed, fixed:** One recheck covered a long run of actions. A unit planned
  in between could be planned again. Each launch now has its own.
- **Confirmed, fixed:** A lost steps file let a second planner or thread start.
  Such actions then ask whether they already ran.
- **Confirmed, fixed:** A numbered answer to a planner's question ran an action. A
  deferred close could tick an item the owner never read. A quoted reply carried
  other actions' numbers into another repository. An up-front request could start
  a thread there. An added action wasn't saved. "No" counted as finishing what a
  dependent waits on.
- **Confirmed, fixed:** A planner's hold, which only its report states, was
  invisible to the already-planned check.
- **Confirmed, fixed:** A planner stopped on a question read as free, and a group
  name missed the actions carried forward from it.
- **Confirmed, fixed, in the pre-push review:** Answering "no" to a replan lifted
  a planner's hold. A request for another repository ignored existing plans, the
  shared limit, and ready-set rules, and several units there became several
  batches. A Start action took a running batch's numbers into a new batch. A held
  batch could resume beside a running one. "Plan #N" and "go" could replan a
  planned unit. A lost steps file could start a unit twice. "Go 1" could answer a
  numbered question. A unit only being planned held other units through
  `exclusive-with`.
- **Confirmed, fixed, in round two:** Asking for a replan lifted a hold before any
  new report. The start checks for a unit on no tracker differed between the reply
  and the recheck. A resumed ended batch both held and didn't hold new starts. A
  failed repair could never run again.
- **Confirmed, fixed, in round three:** A "go" meant for an issue just shown ran the
  actions left out of the last reply. "Start what's ready" restarted an old report
  after part of it had started. A required step could run twice.
- **Confirmed, fixed, in round four:** "Finished" freed a unit to start again. Adding
  a left-out marked unit again planned it. `Plan #N` in another repository skipped
  the replan guard. A dependent on a merge couldn't start while its batch ran. A
  continued held batch didn't hold a new one. Delegates were quoted the owner's
  words about other actions. An excluded unit could come back in a later up-front
  request.
- **Confirmed, fixed, in round five:** A unit the owner held until a merge stayed in
  its first action, so "go" started it early. An up-front request repaired a tracker
  the owner left out.
- **Confirmed, fixed, in round six:** "Plan and handle #15" after a report bypassed
  the agreement rules and replanned a planned unit. A rejected action could come
  back.
- **Confirmed, fixed, in round seven:** A condensed session lost rejections and the
  lost-file mode, because a new steps file copied only unfinished actions. A unit the
  owner held back in prose was covered by a later "go".
- **Confirmed, fixed, in round eight, with no blocker:** A tracker-worded reply to
  a report went around the agreement rules. A host that ends the turn with the
  report dropped the up-front request's limit. A rejected unit came back at the next
  report.
- **Dry run on a real project, read-only:** Nineteen settled Exit items on unfinished
  trackers could each have become a Decide action. Only one whose outcome holds
  does now; the rest go under Not yet.
- **Confirmed, fixed, in the blind eval run:** Without the already-planned section,
  standup offered a `Handle` line for a unit whose only plan was a stranger's.
- **Confirmed, deferred (#536):** A hold that only another session's planner report states
  isn't visible, because `plan-work-unit` doesn't write it in the plan. The fix
  belongs in `plan-work-unit`, outside this contract's scope. Standup shows the
  plan's link so the owner can check it.
- **Declined:** Finishing a Start action that dropped a unit. Its dependents wait on
  the owner, who can drop the unit too.

Revisit if the owner keeps overriding one kind of recommendation, if a Launch
action needs something the closed list doesn't allow, or if joining a running
batch makes the report's numbers confusing.
