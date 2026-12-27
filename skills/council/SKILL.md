---
name: council
description: >-
  Convene three independent reviewers by default from Opus, Fable, Neon,
  and Astra, excluding the lead. Report how independent the panel was.
  In findings mode, review a fixed revision and keep only confirmed findings.
  In scoring mode, score blinded candidates against a rubric. Use when the
  user says "council", "council this", or "multi-model review", asks several
  models to review one change independently, or when another skill invokes
  council. Never run it on your own initiative or for an ordinary single
  review, a code-review command, or one named second opinion.
---

# Council

Council seats independent reviewers on models other than the lead's, so that
one model's blind spots don't decide a review. Budget one high-effort run
per member for each findings pass and two for scoring, before retries.

## When to Run

Run council only when one of these requests it:

- **The user.** They ask for council.
- **A calling skill.** Another skill invokes council.
- **A project instruction for a named class of work.** It sits in the
  project's agent instructions, such as `AGENTS.md` or a document it points
  to. For example, a pre-push review section that requests council on
  changes to a destructive path or a credential-leak surface. It is the
  owner's standing request, but only for the classes it names.

Never start council on your own initiative for work no request covers, even
risky work; suggest it instead. A standing request doesn't skip "State the
Cost First."

Risk-class work, which changes how the panel stages, means work that touches
a destructive path, a credential-leak surface, or a returned-object trust
boundary, changes a contract or public interface, or changes behavior without
tests. Use the project's own list instead when it defines one.

## Check the Platform

Before choosing a panel, find which models the host can reach. A model counts
as reachable through either of these:

- **A delegation tool that starts a fresh context.** For example, a host
  delegation tool with a provider or model option, or a plain subagent tool,
  which reaches the lead's own provider.
- **An installed CLI the session may run.** For example, `codex exec`,
  `claude -p`, or `gemini -p`. The CLI must be on the path, authenticated, and allowed by the
  session's permissions. A denied or prompting command that the user declines
  doesn't count; never route around it.

Reachable also means the account has usage left, which shows only at launch;
don't spend a run probing it beforehand. A member can fail for quota, a rate
limit, or exhausted usage on the account, at launch or partway. Unless a
retry under When a Member Fails clears it, that provider is unreachable for
the rest of this run. Any other failure, such as a model the route doesn't
offer or a timeout, costs that seat, not the provider.

The tools named here are examples, never requirements.

## Choose the Panel

**Default panel.** Unless the user or calling skill names members, choose
three reviewers from Opus, Fable, Neon, and Astra. Exclude the lead's
family. For a lead outside the pool, choose one model per provider as
shown below. Use the highest version each route lists. If you can't
confirm the lead's model, say so in the cost statement and ask before
launching.

| Your model | Default panel          |
| ---------- | ---------------------- |
| Opus       | Fable, Neon, and Astra |
| Fable      | Opus, Neon, and Astra  |
| Neon       | Opus, Fable, and Astra |
| Astra      | Opus, Fable, and Neon  |
| Any other  | Opus, Neon, and Astra  |

Opus and Fable are Claude models, Neon is a Gemini model, and Astra is a
Codex model. Naming any members replaces the whole default panel. Never
add a third member to a named pair.

**Leave an unavailable default seat empty.** A default seat is unavailable
when no route reaches its model, or a launch error says the model isn't
available. Say so before launching, or when the error arrives. Never fill the
seat with another model, your own model included, unless the user says to.
With two remaining members, continue as a two-member panel.
When one default seat remains, run it as a single review, not a council, and
name the fallback reviewer; in scoring mode, launch nothing, since a lone
member returns no scores. When no default seat remains, run no council.

**Named members.** When the user or calling skill names members, such as
providers or models, seat only the reachable ones. Say before launching which
named members aren't reachable and leave their seats empty. Never fill an
empty seat with a different model unless the user says to; when fewer than two
named members remain, ask whether to add one, or report that no council ran.

**Seats named only by provider.** A member named only by provider, such as
"Codex", gets that provider's preferred family, at the highest version the
route lists:

- **Claude:** Opus.
- **Codex:** Sol.
- **Gemini:** Neon.

A provider not on the list gets one strong model of the lead's choice. When
the route doesn't show which version is highest, name the pick in the cost
statement. Naming a model replaces the preferred family, and a named model
never falls back.

**Fall back within the provider.** When a seat named only by provider can't
get its preferred family, seat another strong model from the same provider
and say why. It can't get the family when the route's list lacks it, or a
launch error says the model isn't available. This is a choice of model, not
a failed member. If the fallback model also fails, its seat is a failed seat under When a Member
Fails. Default seats never fall back.

**Pass the model explicitly.** Name the model on every route that takes one:
a delegation tool's model option, `codex exec -m <model>`,
`claude -p --model <model>`, or `gemini -p --model <model>`. Never rely on a CLI's configured default. Prefer
a route that can name the seat's model over one that can't. A route with no
model option, such as a plain subagent tool, seats the model it runs; name
that model in the cost statement and the report. When that model isn't the
seat's model, a default seat is unavailable on that route, and a seat named
only by provider is on a fallback.

**Rungs.** The members that complete set the rung, which says how independent
the panel was:

| Rung | Panel                                                       |
| ---- | ----------------------------------------------------------- |
| 1    | Two or more members across two or more providers            |
| 2    | Two or more members on one provider, such as Opus and Fable |
| 3    | Fewer than two members: no council                          |

Give two members on the same model different focuses, such as correctness and
security. At rung 3, including a single review, say so and name the
project's bot or human reviewer as the fallback; when no member can run, run
no council, and in scoring mode, return no scores. Don't
play a member in your own context, since your context holds the reasoning
members must not see.

## When a Member Fails

A missing review must never read as a clean one. Handle a member that fails
at launch or partway this way:

- **Failed means failed.** A member refused at launch, or one that errors,
  times out, or returns no parseable report, is a failed seat. Record its
  provider, model, and error, and never count it as "no findings." In scoring
  mode, a member whose either run fails is failed.
- **Fall back an unavailable model only for a seat named by provider.** A
  launch error saying that seat's preferred model isn't available gets the
  fallback under Choose the Panel. The same error on a default seat leaves it
  unavailable and empty. Every other failure follows the rules here.
- **Retry once at most.** Retry only a transient error, such as a rate limit
  with a stated reset or a dropped connection, and only when the wait fits the
  run. It fits within a time budget the user or caller set. With no budget,
  it fits before the other launched members return. With no budget and no
  other launched member still running when the error arrives, such as the
  first member in findings staging, the wait is at most 2 minutes. Retry
  after a stated reset no more than 2 minutes away, or at once after a
  dropped connection. Otherwise the seat is failed.
- **Never re-seat a failed seat.** A failed default or named seat stays empty,
  even when the rung drops, unless the user says to fill it. The remaining
  planned members finish the run. With one completed member, the result is a
  single review at rung 3. In scoring mode, once fewer than two members can
  still complete, launch no further runs.

Report the rung the panel achieved. Count completed members, plus reachable
seats that staging held back after a completed member found a confirmed
blocker; never count a failed seat. Count members, not runs: a scoring
member's two runs are one member. Two or more providers is rung 1, two or more
members on one provider is rung 2, and fewer than two is rung 3.

## State the Cost First

Before launching anyone, state the planned rung, the panel size, each member's
provider and model, any seat on a fallback model and why, the effort level,
and the number of runs (two per member in scoring mode). Use high effort
unless the user or caller sets another. For findings mode, also state the
staging below, since later members may not run. Name any default seat left
empty and why. Re-state the cost before launching any fallback model chosen
after the cost statement.

## Brief Members

Each member starts read-only in a fresh context and receives only these:

- **The artifact at a fixed revision.** A commit SHA, a diff saved to a file,
  or a set of files at a named revision.
- **Its intended outcome, in findings mode only.** What the change should
  achieve, taken from the caller, the issue, or the PR. Scoring mode withholds
  it, since it describes the target.
- **The mode's instructions.** For findings mode, ask the member to find
  reasons the artifact is wrong and to give a reproduction or trace for each
  claim. For scoring mode, use the scoring brief below.

Leave out your reasoning, your earlier findings, and other members' output.
The one exception is a fix check, whose brief also lists the confirmed
findings being checked, each with its reproduction or trace.
Where the route can enforce read-only access, such as a CLI's read-only
sandbox, use it; otherwise state it in the brief.

Never edit a checkout a member is still reading. Give each member a separate
checkout or worktree at the fixed revision, or wait for every member reading
your checkout to return before you edit it.

## Stage the Findings Panel

Findings mode seats the panel in stages to spend runs only where they add
independence:

1. **Other provider first.** A member from a provider other than yours
   reviews first. When every seat is on one provider, a member on a model
   other than yours goes first where there is one.
2. **Expand only when it pays.** Further members join only when the first
   finds no confirmed blocker, or when the work is risk-class. A blocker is
   a confirmed finding the change can't ship with, such as a correctness,
   security, or data-loss defect.
3. **Check fixes narrowly.** After you fix confirmed findings, one member
   checks the fixes, preferably the one that found them, at the new fixed
   revision.
4. **Full panel for the final version.** The whole panel reviews again only
   the version you intend to hand off.

A failed member isn't a member that found no confirmed blocker. The next
planned member takes its place in the stage.

When the caller wants a report only, with no fixes, stop after steps 1 and 2.

## Findings Mode

A claimed finding counts only after a reproduction or trace confirms it.
Confirm it yourself: run the failing case, or trace the call path with
`file:line` references. A claim you can't confirm stays in the unconfirmed
list; it isn't dropped and isn't counted.

Group claims that name the same defect. Record which members raised each one,
and where members disagree, such as one calling a path reachable and another
not, record both positions and what your confirmation showed.

Keep the scope from growing. A confirmed finding outside the artifact's
intended outcome becomes a follow-up, not new work in this change.

## Scoring Mode

Scoring mode seats the full panel, since disagreement
between members, visible in each member's scores, is part of the result. Brief each member with these rules:

- **Rubric and references in view.** Give the rubric and the reference
  examples that anchor its scale.
- **Target hidden.** Leave out the target the candidates aim at, such as a
  mock-up or the caller's goal statement. Seeing it inflates scores.
- **Candidates blinded.** Shuffle the candidates and strip every label that
  hints at origin or order, such as file names, iteration numbers, or authors.
  Keep a private key that maps each blinded candidate back.
- **Two scores each.** Each member scores every candidate twice, in two fresh
  contexts with a different shuffle each time.

Report both scores and their spread for each candidate and member. Scores
never gate a review on their own: never turn them into a pass or fail. The
caller decides what a score means.

## Caller Contract

Other skills call council through these inputs and report fields. Changing
them means updating every caller. Callers treat a council with failed seats
as the rung it achieved.

### Findings Contract

**Inputs:** the artifact at a fixed revision (a diff, commit, or set of
files) and its intended outcome. Optional: named members, effort level,
whether the work is risk-class, and whether to report only.

**Report:**

- **Rung and members.** The rung the panel achieved, and each member's
  provider, model, and effort. Name every empty seat and every seat on a
  fallback model, with the reason for each.
- **Failed members.** Each failed member's provider, model, and reason, and
  whether the user had its seat filled.
- **Confirmed findings.** Each with the member or members that found it and
  its reproduction or trace.
- **Agreement.** Where members agreed and where they disagreed.
- **Unconfirmed claims.** Listed separately, with the member that raised each.
- **Follow-ups.** Confirmed findings outside the intended outcome.

### Scoring Contract

**Inputs:** a rubric, reference examples, and one or more candidates. The
caller may also pass the target, which council keeps from members, and named
members or an effort level.

**Report:**

- **Rung, members, and failed members.** As in findings mode.
- **Scores.** For each candidate and completed member, both scores and their
  spread.

The scoring report never includes a pass or fail.

### Rung 3 Contract

At rung 3 either mode reports the rung, the reason no council ran, and the
fallback reviewer, with no council findings or scores. A run that fell to rung
3 because members failed also lists them. Name each empty default seat
and explain why it was empty. In findings mode, it keeps a lone
completed member's review, labeled a single review, not a council. It reports
that review's confirmed findings, unconfirmed claims, and follow-ups in
separate lists, as the Findings Contract does.
