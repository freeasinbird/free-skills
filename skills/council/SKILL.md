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
per member for each findings pass, one more for each fix check, and two per
member for scoring, before retries.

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

**Named members.** For providers, families, and exact IDs, only reachable,
permitted models other than the lead's own model ID qualify. Leave an
ineligible exact ID pinned and its seat empty. Before launching, name any
empty seats and say why. When fewer than two named members remain, ask
whether to add one, or report that no council ran.

**Seats named only by provider.** Use the highest listed eligible version
of the provider's preferred family.

- **Claude:** Opus.
- **Codex:** Astra.
- **Gemini:** Neon.

For other providers, choose a strong eligible model. When the route doesn't
show which version is highest, name the pick in the cost statement. A named
family gets its highest eligible version. An exact model ID stays pinned.
Neither accepts a substitute.

**Fall back within the provider.** For a seat named only by provider,
if no version qualifies or the launch reports the model unavailable,
choose another strong eligible model from that provider. Prefer the highest
remaining eligible version of the preferred family if one exists.
Explain the choice in the cost statement and report. Leave the seat empty
if none qualifies. Allow one fallback only. If it also proves unavailable,
record a failed seat under When a Member Fails. Default seats never fall back.

**Pass the model explicitly.** Name the model on every route that takes one:
a delegation tool's model option, `codex exec -m <model>`,
`claude -p --model <model>`, or `gemini -p --model <model>`. Never rely on a CLI's configured default. Prefer
a route that can name the seat's model over one that can't.

**Check fixed routes.** A route with no model option can fill a seat only
if the model it runs qualifies for that seat. Apply the same exclusions
and pins. Only a seat named by provider alone can use an eligible fallback.
Name the actual model in the cost statement and report.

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
  launch error saying the initial preferred model isn't available gets the
  fallback under Choose the Panel. The same error on a default seat leaves it
  unavailable and empty. Every other failure follows the rules here.
- **Retry once at most.** Retry only a transient error, such as a rate limit
  with a stated reset or a dropped connection, and only when the wait fits the
  run. It fits within a time budget the user or caller set. With no time
  budget, it fits before the other launched members return. With no time
  budget and no other launched member still running when the error arrives,
  such as during a fix check or when every other member has already returned,
  the wait is at most 2 minutes. Retry after a stated reset no more than 2
  minutes away, or at once after a dropped connection. Otherwise the seat is
  failed.
- **Never re-seat a failed seat.** A failed default or named seat stays empty,
  even when the rung drops, unless the user says to fill it. The remaining
  planned members finish the run. With one completed member and no held seat
  that counts toward the rung below, the result is a single review at rung 3.
  In scoring mode, once fewer than two members can still complete, launch no
  further runs.

Report the rung the panel achieved. Count completed members. When the user or
caller requested staging, also count reachable seats it held back after a
completed member found a confirmed blocker. Never count a failed seat or one a
budget left out. Count members, not runs: a scoring member's two runs are one
member. Two or more providers is rung 1, two or more members on one provider
is rung 2, and fewer than two is rung 3.

## State the Cost First

Before launching anyone, state the planned rung, the panel size, each member's
provider and model, any seat on a fallback model and why, the effort level,
and the number of runs (two per member in scoring mode). Use high effort
unless the user or caller sets another. Name any default seat left empty and
why. Re-state the cost before launching any fallback model chosen after the
cost statement.

For findings mode, also say how the panel launches: together by default, or
staged, with the order and what holds later members. Add one run to the count
for each fix check when fixes are in scope. When a budget limits the panel,
repeat the budget and name the seats that run and each seat it leaves out.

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
findings being checked, each with its reproduction or trace. A requested full
review of a revised artifact isn't a fix check: brief it like any other
findings pass, with none of the earlier findings.
Where the route can enforce read-only access, such as a CLI's read-only
sandbox, use it; otherwise state it in the brief.

Never edit a checkout a member is still reading. Give each member a separate
checkout or worktree at the fixed revision, or wait for every member reading
your checkout to return before you edit it.

## Launch the Findings Panel

By default, findings mode runs the whole panel at once, so no review waits on
another. The staging and budget rules that end this section are the only
exceptions. The default works this way:

- **Launch every seated member together.** Give them all the same fixed
  revision, and don't wait for one member's result before starting another.
- **Queue only for a concurrency limit.** Where the host can't run every
  member at once, such as a cap on parallel subagents, start the next member
  as soon as a slot frees, whatever the earlier ones found.
- **Never let one member's findings gate another.** Don't hold, cancel, or
  skip a member because of them, even for a confirmed blocker. A blocker is a
  confirmed finding the change can't ship with, such as a correctness,
  security, or data-loss defect.
- **Collect, then confirm.** Wait until every launched member has returned or
  failed. Then confirm, group, and report the findings in one pass.
- **Check fixes with one member.** After you fix confirmed findings, have
  exactly one member check the fixes at the new fixed revision. Prefer the
  member that raised the finding, or the one that raised the most when the
  fixed findings came from several. One member's check doesn't make the new
  revision panel-reviewed, so never report it that way.
- **Review a revised artifact in full only on request.** When the user or
  caller asks, run a new findings pass: the whole panel, launched together in
  fresh contexts, with the ordinary brief and a new cost statement.

When the caller wants a report only, fix nothing and run no fix check.

**Stage only on request.** Run members one after another only when the user or
caller asks for it in words, such as "one at a time" or "stop at the first
blocker". Never infer staging from the change's risk or the panel's cost. In a
staged run:

- **Order.** A member from a provider other than yours goes first. When every
  seat is on one provider, start with a member on a model other than yours
  where there is one.
- **Hold.** Confirm each member's findings when it returns. The next member
  joins, at the same revision, only while no confirmed blocker stands.
- **Failure.** A failed member isn't a member that found no confirmed blocker.
  The next planned member takes its place in the order.

**Shrink the panel only for a stated budget.** When a budget the user or
caller stated can't cover the whole panel, seat the members it covers and
leave the rest out. Fill the first seat by the staged run's order rule. Launch
the seated members together unless staging was also requested. A budget that
covers one run gives a single review at rung 3. Retries and fix checks count
against the budget too; report any fix check it couldn't cover.

## Findings Mode

Start confirming once every launched member has returned or failed. A claimed
finding counts only after a reproduction or trace confirms it.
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
files) and its intended outcome. Optional: named members, effort level, a
staging request, a budget, and whether to report only.

**Report:**

- **Rung and members.** The rung the panel achieved, and each member's
  provider, model, and effort. Name every empty seat and every seat on a
  fallback model, with the reason for each.
- **Failed members.** Each failed member's provider, model, and reason, and
  whether the user had its seat filled.
- **Seats that didn't run.** Each seat that requested staging held or a budget
  left out, with that reason. Keep these apart from empty seats and failed
  members.
- **Confirmed findings.** Each with the member or members that found it and
  its reproduction or trace.
- **Agreement.** Where members agreed and where they disagreed.
- **Unconfirmed claims.** Listed separately, with the member that raised each.
- **Follow-ups.** Confirmed findings outside the intended outcome.
- **Fix check.** When one ran, the member, the revision, the findings checked,
  and the result for each.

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
