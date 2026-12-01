# Check a Branch's Shape and Show a Holder's Standing

A branch name can come from issue text, through a planner's `Branch:` line or
an issue title, and then reaches `git` and `wait-for-handoff.sh`. Holds on a
unit (an open PR, a claim, an `exclusive-with` entry) bind whoever wrote them.
This change checks the name's shape before any command uses it, and names a
holder's standing when that account can't write here. Contract: #567. It is
on the mandatory-note list, since it decides how issue text reaches a command
and which forge facts a report shows.

## Decisions

- **Chose a generic safe shape in the script and the project rule in the
  orchestrator.** The script can't read a project's branch rule, so it
  enforces one shape every project can live with: 1 to 200 bytes of ASCII
  letters, digits, `.`, `_`, `-`, and `/`; a letter or digit first; no `..`,
  `//`, or `/.`; no trailing `/` or `.`; no part ending in `.lock`; and not
  `HEAD`. `plan-and-handle` checks both the project rule and the shape before
  it runs `git`, a launch, or the wait script. Rejected: a script that only
  rejected known shell characters, which leaves every other surprise to the
  callers.
- **Kept the shape a subset of `git check-ref-format --branch`.** Every
  passing name is a legal branch, so the check never refuses a name for a
  reason git wouldn't share, beyond the narrower character set. `HEAD` was
  added to the contract's five rules because git rejects it as a branch name
  and the other rules let it through. A fuzz run over 3000 random names found
  no accepted name that git refused.
- **Accepted that a project rule with other characters loses units.** A rule
  that allows `+` or `#` now leaves such units not dispatched as
  `branch not valid`, naming the rule. The owner can rename the branch.
- **Kept the `=` split for `--thread` and `--seen`.** A name in the shape
  holds no `=`, so splitting `<branch>=<value>` at the first `=` stays exact.
- **Chose standing that informs and never clears a hold.** Holds stay as they
  were. A row whose holder can't write here adds the login, its permission,
  and "can't write here", and names the owner's act that clears it: closing the PR,
  deleting the claim comment, or editing the Dependencies field. Rejected:
  letting an outside holder's standing free the unit, which would let an agent
  start work over someone's open PR or remove another account's claim.
- **Defined standing once.** `request-sources.md` §holder-standing holds the
  rule; `standup`, `fixit`, and `sprint` point to it. It reuses
  §contract-standing's body read for an `exclusive-with` stater and
  §already-planned's permission read, once per login per run. A failed read
  counts as can't write, which is safe because standing never clears a hold.

## Revisit When

- A project needs branch names outside the safe shape.
- The forge offers a cheaper way to read many accounts' permissions at once.
