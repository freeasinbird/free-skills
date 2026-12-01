# Hold Outside Authors' Units on Sensitive Paths

The planner now holds a unit when someone who can't write here opened its
issue and its plan changes a sensitive path. A bug's plan now reproduces it
with a test from the tree, and no plan carries material only the issue
supplies. Contract: #569. This is on the mandatory-note list, since it decides
which forge-returned text an agent trusts.

## Decisions

- **Chose the opener over the body's last editor.** The hold tests who opened
  the issue. #566 already checks the body's last editor at launch, and a
  planner that completes the contract leaves a writer as that editor. The
  opener is the one fact planning doesn't change. Rejected: the last editor,
  which would rarely hold a planned unit.
- **Chose five named kinds over a path list.** CI workflows, hooks, build or
  install scripts, dependencies, and credential handling cover what runs on
  CI or a contributor's machine, and they hold across languages and forges.
  A list of paths would miss each project's own layout.
- **Counted scripts that CI runs by path as CI workflows,** directly or
  through a manifest's named script, such as `npm run check-links`. An
  outside bug in a check script that CI runs will now be held. A narrower list
  would let an outside report change what CI runs before anyone reviews it.
  Rejected: workflow files alone. Not counted: source that CI only tests,
  which would hold nearly every outside bug.
- **Chose a Startability sentence over a Hold line for a blocked unit.** The
  Hold-line rules give a blocked plan no `**Hold:**` line. `plan-and-handle`
  and `standup` already count other words that hold a plan, so
  `Once unblocked, hold for the owner: <reason>.` keeps the hold for later
  without a new lift rule.
- **Applied the no-issue-supplied-material rule to every author.** A writer's
  issue can quote a stranger's command too, and an implementer would run it
  unreviewed. The hold itself stays for outside openers only.
- **Gave outside comments no hold.** `§outside-text` already keeps their steps
  and commands out of the plan (#564), so they can't reach a change step.
- **Kept fixit's two fixed sentences as two.** `§batch` names them as a pair
  and `§report` matches "couldn't reproduce", so only their wording changed.

## Refute-First Findings

One fresh-context reviewer tried to prove the change wrong before commit. It
found no blocker.

- **Confirmed and fixed:** fixit's bug sentence dropped the no-harness
  fallback, so a project without a test harness ended every bug as "couldn't
  reproduce". A blocked unit's plan stayed current after its blocker merged,
  since its hold reason still matched, and the handoff reread then found no
  `**Hold:**` line; the plan is now invalid once the blocker clears. A script
  that CI reaches through `npm run` escaped the CI kind. The blocked eval case
  took the dependency bump from the stranger's body; a writer's comment now
  chooses it. Two hold reasons had no joining rule.
- **Checked and consistent:** `plan-and-handle` §already-planned part 4 and
  `standup`'s survey count the Startability sentence as a hold, and `sprint`
  leaves the unit out because no merge clears it.

## Revisit When

- `plan-and-handle` §already-planned or `standup`'s survey stops counting
  other words as a hold; a blocked outside unit would then launch unheld.
- False holds on outside bugs in CI-run scripts become common enough to
  narrow the CI kind.
- #568 copies the outside-text rule into the conventions; keep the wording
  one.

Related notes: `2026-12-01-1018-pin-plan-outside-text.md` (#564) and
`2026-12-01-1652-contract-standing.md` (#566).
