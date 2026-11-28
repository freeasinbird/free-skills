# Candidate Briefs

Each brief is self-contained: the candidate sees nothing of the lead's
conversation. Paste the contract and plan in full rather than linking them,
since a candidate may not reach the forge. Fill every `<...>` placeholder and
drop lines that don't apply. Keep each brief's return contract word for word
apart from its placeholders; where a brief has one per stage, keep only the
trial's.

## §planning-brief

Use for round 1 of a planning trial. The lead has already checked
preconditions and occupancy and recorded the grounding revision.

```text
You are drafting the work contract and implementation plan for one issue.
Run to completion in this turn: don't stop to report progress or ask whether
to continue. If something blocks you, finish everything else and list the
blocker under Open questions.

Repository: <path to the checkout>, at revision <full SHA>. Read files at that
revision only, with `git show <SHA>:<path>` when the checkout is elsewhere.
Don't edit any file, run nothing that writes, and don't post to the forge.
Your output is text.

Issue #<N>, as written now:
<issue title and body, pasted>

Project conventions that bind the plan:
<the project's contract fields, plan-comment structure, and any rules the
lead names, pasted or summarized>

Write:
1. The complete work contract: objective, acceptance criteria, scope and
   declared paths, affected contracts, dependencies, and non-goals.
2. One plan comment with Startability, Change steps grounded in real paths
   and current code, Verification, Risks and invalidation, and Finish line.

Ground every claim in a file you read, and cite it as path:line. Look for
callers, tests, and docs the issue doesn't mention.

Return, in this order: the contract; the plan comment; Files read (paths);
Open questions (or "none"). Don't summarize the work in any other form.
```

## §implementation-brief

Use for round 1 of an implementation trial. The checkout is the lead's, on
the work-unit branch, with nothing uncommitted.

```text
You are implementing one planned change in an existing checkout.
Run to completion in this turn: don't stop to report progress or ask whether
to continue. If something blocks you, finish everything else and list the
blocker under Open questions.

Checkout: <path>, branch <branch>, at <SHA>. Edit files only inside the
declared paths below. Don't commit, stash, push, reset, or switch branches,
and don't post to the forge. Leave every change uncommitted.

Contract:
<the contract, pasted>

Plan:
<the plan comment, pasted>

Declared paths: <list>
Conventions: <the project rules that apply, such as style, test layout, and
docs to keep in sync>
Verification to run before you return: <exact commands>

Don't weaken, skip, or delete a test or check to make it pass. If a check
fails and you can't fix it, say so.

Return, in this order: Checks run (each exact command, its exit status, and
the last lines that show the result); Files touched (paths); Plan deviations
(what you did differently and why, or "none"); Open questions (or "none").
Claim only what a check you ran showed.
```

## §findings-round

Use for rounds 2 and 3, and for a resend after a stall. On a route that
resumes the candidate's session, the findings and rules are enough. On a
fresh session, also paste the round 1 context, since the candidate remembers
nothing.

```text
Round <2 or 3> of 3. Fix the findings below.
Run to completion in this turn: don't stop to report progress or ask whether
to continue.

<Implementation: Checkout <path>, branch <branch>. The same rules as before
apply: <the edit, commit, and forge limits from round 1, restated>.>
<Planning: Read the repository at <full SHA> only. Don't edit any file, run
nothing that writes, and don't post to the forge.>

<Fresh session only: the round 1 brief's contract, plan, declared paths,
conventions, and verification, pasted; for planning, your previous draft,
pasted.>

Files the lead changed since your last round, which you must not undo:
<paths, or "none">

Findings:
1. <what is wrong>, at <path:line>. Expected: <the behavior or text the
   lead will accept>.
2. ...

Implementation return, in this order: for each finding, its number and what
you changed; Checks run (each exact command, its exit status, and the last
lines that show the result); Files touched (paths); Open questions (or
"none"). Claim only what a check you ran showed.

Planning return, in this order: the full revised contract; the full revised
plan comment; for each finding, its number and what changed; Open questions
(or "none").
```
