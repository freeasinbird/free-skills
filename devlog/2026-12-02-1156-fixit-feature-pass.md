# Add a Feature Pass to Fixit Beside the Default Fix Pass

`fixit` now runs one of two passes. A fix pass, the default, keeps the old pool:
bugs, chores, upkeep, and measured optimizations. A feature pass ranks feature
work, on its own value and urgency anchors, and holds any feature whose plan
settles a user-facing choice the issue left open. The two passes never share a
list. This builds on the [fixit note](2026-11-30-2244-fixit-skill.md), whose
pool left features out.

## Why

The owner ran "a fixit but intended for un-trackered enhancements" by hand on
2026-12-02. The agent flipped the pool and dropped the two fixed sentences, and
everything else carried over. The run showed three gaps:

- **The scales measure harm.** All five features scored urgency 1 and value 2
  or 3, for scores from 1.2 to 2.0. The skill's own example bug scores 9.0.
- **Open design choices didn't stop implementation.** Three of four planners
  reported a choice for the owner to confirm. `plan-work-unit` records such a
  choice as a vetoable default under "Your call" and keeps the unit startable,
  so `plan-and-handle` queued all four.
- **A feature that needs design ranked anyway,** at a size of 8.

## Owner Decisions

- **One skill, two passes.** The owner asked for a council (Claude Fable 5.2,
  Gemini 4 Neon, and Codex GPT-6.2 Astra) on the shape. All three rejected a
  sibling skill and a combined list.
- **A general request runs a fix pass.** "Find some untracked work to knock
  out" runs the fix pass, and its Feature line counts the features it left out
  and says how to rank them. The council split here: one member proposed this,
  one two tables with prefixed ranks, and one an interleaved batch. Two tables
  would make a bare rank in a reply mean two things, and the agreement rules
  took six review rounds to harden. An interleaved batch picks a bug-to-feature
  split the owner never chose.
- **A feature with an open choice is held,** not asked about mid-planning. The
  owner gets the choice with the whole plan, and other units keep running.

## Decisions

- **Chose to keep the name `fixit`** over a new name. The owner's own request
  used it, and it passed the 40-query test against plain "fix it" requests.
- **Chose separate feature anchors** over one scale for both passes. A missing
  feature harms no one, so the fix scale puts every feature near the bottom.
  The formula, the size scale, and the evidence rules are shared.
- **Chose a fixed request sentence for the hold,** over a change to
  `plan-and-handle` or `plan-work-unit`. It follows the fix pass's precedent:
  the owner reads the sentence before agreeing, and the planner writes it into
  the plan, so an implementer sees it.
- **Chose to report a planner's hold as `waiting on you`** in both passes, over
  `blocked`. A hold waits on the owner's answer, not on other work.
- **Chose not to filter a feature pass on `Fixit pool labels:`.** That line
  names fix kinds in every project that has one. No feature label line was
  added, since sorting by kind already works without labels.
- **Added `Needs design` as a reason to leave a feature out,** so a feature
  with no checkable outcome, or several units' worth, points at planning
  instead of ranking at size 8.

## Review Findings

A prompt-crafter audit and a Codex review read the change before the push.
Fixed here:

- **The `No pool label` reason applied in a feature pass,** so a project with
  a label list lost every unlabeled feature. In a fix pass it also came before
  `Feature`, so the feature count missed them. It now applies to a fix pass
  only, after the Feature and Fix work reasons.
- **"Where there is one" in the feature sentence** could mean a choice or a
  recommendation. It now says to hold when the plan lists any such choice.
- **A request for fixes and features alike** had no pass. It runs a fix pass,
  as a general request does.
- **Smaller ones:** the feature value 1 rested on a missing signal, the hold's
  report bullet asked a fix pass for choices, and a blocked issue's report
  dropped its planner's hold.

A second Codex round found three more, fixed here too:

- **An earlier plan's default could pass as settled,** so the feature sentence
  now counts only the owner's word as settling a choice.
- **A planner could stop and ask** instead of holding, since its brief asks
  when a decision blocks the contract. The sentence now says to plan on the
  recommendation and hold, which is what the owner chose.
- **A failed label read stopped a feature pass,** which never uses the labels.
  That read is now a fix pass's only.

A third Codex round found three more, two from earlier fixes:

- **Restarting a held feature could drop the hold.** The report suggested a
  plain `Plan and handle #N`, which carries no feature sentence. It now says
  to answer every choice first, or to run a new feature pass.
- **The selector still put unlabeled features under "No pool label,"** which
  contradicted the reordered reasons. Features now go under Feature.
- **The feature value 1 still rested on a missing signal.** It's now cosmetic
  only, so a feature that names no task gets a guess and ranks last.

A fourth round found no new blocker, and review ended there. A reply naming a
feature left out as needing design now points at `Plan #N`. Declined:

- **An earlier planner's default written into the issue body** could still
  read as settled. The sentence already counts only the owner's word, and
  telling who wrote a line of the contract is `plan-work-unit`'s job.
- **A choice the owner states in the opening request** doesn't reach the
  planner. That fails closed: the planner holds a choice already made.

Also declined, in two rounds: a feature that the owner adds mid-run and marks already planned skips
the hold. The mark is the owner's own word, and a bug added that way skips the
reproduction sentence the same way.

## Revisit When

- Most features in a feature pass end held. The pass would then be "plan, then
  confirm", which may call for a plan-only feature pass.
- The owner often asks for both passes at once. Two tables may then be worth
  their agreement rules.
- Feature scores still bunch together on the new anchors.
- "Bug pass" or "find untracked work" loads the wrong skill in real use.
