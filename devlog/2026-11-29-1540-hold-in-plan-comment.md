# Write a Planner's Hold as a Line in the Plan Comment

A planner's hold now sits in the plan comment as a `**Hold:** <reason>` line,
first under Startability. Three skills share that format: `plan-work-unit`
writes it, and `plan-and-handle` and `standup` read it. Issue #536 holds the
contract. This closes the finding the
[launchable-actions note](2026-11-29-1215-launchable-standup-actions.md)
deferred: a hold that only another session's report stated was invisible. Two
such holds remain: a late one on a claimed issue, and a late one whose blocked
mark can't be posted. The planner's blocked report names both to the owner.

## Decisions

- **Chose a line in the plan** over a label or a separate comment. The
  already-planned check reads the plan anyway, and a replan replaces the plan
  with its hold. A label or comment would be a second record to retire.
- **Chose to keep counting prose holds.** Plans posted before this one have no
  line, and reading their silence about it as "no hold" would start units their
  planners advised against.
- **Chose that a quoted line doesn't hold.** Plans about this format, such as
  #536's own, quote the line and would otherwise block themselves. Only the
  line is exempt; other hold wording in a plan still counts.
- **Chose to match the report word for word.** The line and the report are two
  copies of one fact, read by different sessions. A mismatch could start a held
  unit in one and not in the other, so the planner rereads the line before
  reporting.
- **Chose never to edit a hold into a posted plan.** The first version did, as
  #536 then said. The owner raised that a claim, as its own comment, used to be
  separate from plan edits. The claim still is, but that edit came after the
  occupancy check, so it could change a plan that someone had claimed. It could
  also overwrite a concurrent change to the comment. The owner agreed to a
  separate comment that marks the plan blocked, after an occupancy recheck. On
  an occupied issue the planner writes nothing and tells the owner. #536's
  settled point changed to match.
- **Chose to keep a hold that ended after posting.** Dropping it would need the
  same edit. The report says Held, and its kickoff says the reason has ended.
- **Chose to post the replacement as a new comment after such a mark.** A
  replacement edited into the marked comment would inherit the mark, and the
  already-planned check would refuse it.

## Review Findings

Four pre-push rounds and a prompt-crafter critique ran in fresh contexts on the
first version. The reviewer was asked whether a held plan can pass the
already-planned check. From the third round on, the findings were about rules
that earlier rounds had added, which was the sign to simplify. The last version
does that, and it drops most of what rounds one to four added.

- **Confirmed, fixed, blocking (both, round one):** A hold that arose after
  posting, and couldn't be edited in, left a current plan with no hold. A
  blocked mark in its own comment is now the only route.
- **Confirmed, fixed, in round one:** The match check ran before blocked reports
  too, so an occupied issue's plan could lose its holder's line. The reread
  didn't check the line's place, and the readers didn't name one of the writer's
  places. "A plan that is startable now has none" could be read to cover a held
  plan. The evals missed some forms.
- **Confirmed, in rounds two to four, now removed at the source:** Rounds two
  to four found ways for the edit to lose a line that someone else wrote, or to
  leave a misplaced line uncorrected. They also found that the edit rule didn't
  say what to do when the issue had become occupied. No edit is left, and one
  rule covers every mismatch. The rule to keep a line that this run didn't write
  is gone too, since it let a report state a hold the planner doesn't advise.
- **Confirmed, fixed, blocking, in round five (on the last version):** The
  blocked Status line of an occupied issue named only the claim. A batch records
  only that line, so even the same session lost the hold. The line now names it.
- **Confirmed, fixed, blocking, in round five:** A current plan with an earlier
  run's line got two answers when the hold had ended: report Held, or block it.
  Such a plan is now invalid and gets replanned.
- **Accepted, from round five:** A late hold found on a claimed issue stays
  invisible to another session once the claim ends without a PR. Writing nothing
  to a claimed issue is the owner's decision, and the planner's report tells the
  owner.
- **Round six found no way to start a held plan when the writes succeed.**
- **Confirmed, fixed, in round six:** An earlier plan's ended hold in prose, or
  its changed reason, didn't make that plan invalid. A replan kept it, and
  readers went on refusing it.
- **Declined, in round six:** After a late hold on a claimed issue, a claim and
  a hold that both end in one session leave the first planner's report holding
  the unit, because a replan that keeps the plan posts none. It fails safe, the
  owner's words lift it, and the rule for when a report expires predates this.
- **Declined:** A planner without write access can't edit the contract either,
  so the precondition check stops it first.
- **Declined:** A failed contract check ends in a blocked report. Its missing
  Hold line doesn't make the plan current in a finished handoff, and the report
  names the plan's location as unsafe.
- **Declined:** A unit both blocked and worth holding carries no line, so its
  hold is gone when the blocker clears, and "Held" seems to conflict with that.
  #536 settles that a blocked plan has none. [#542](https://github.com/freeasinbird/free-skills/issues/542) tracks it.
- **Declined:** A real hold inside a blockquote or a GitHub alert doesn't count.
  #536 settles that quoting isn't holding, and the planner never puts one there.
- **Declined:** A session can start the unit between the plan's post and the
  late mark. No lock exists to close that gap, and a claim makes the planner
  stop.
- **Declined:** After the owner lifts a hold, the implementer still sees the
  line. How the owner lifts a hold is outside the issue, and it stops safely.

Revisit if plans keep failing the match check, if late holds often land on
claimed issues, or if a second reader needs a hold from a place it can't read
the plan.
