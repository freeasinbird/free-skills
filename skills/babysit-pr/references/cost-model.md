# Cost Model: The Derivations

The routing and waiting decisions live in `SKILL.md`; fix-round decisions live
in `review-response.md`, which the exchange owner reads before addressing
findings. This file holds only the arithmetic behind those rules: read it when a
call is genuinely borderline, or when re-deriving the break-evens after a pricing
change.

## Contents

- [Single wake vs cache-keepalive wakes](#single-wake-vs-cache-keepalive-wakes-step-3)
- [Detection inside a timer wake](#detection-inside-a-timer-wake-step-3)
- [Observed reviewer latency](#observed-reviewer-latency-and-the-warm-wake-swing-step-3)
- [Delegated fix round](#delegated-fix-round-what-delegation-actually-saves-step-4)
- [Persistent fixer amortization](#persistent-fixer-amortization-step-4)
- [Conductor accounting](#conductor-whole-exchange-accounting)
- [Conductor rotation](#conductor-context-rotation)

## Single Wake vs Cache-Keepalive Wakes (Step 3)

The default resume is a single wake on activity. The watcher fires once and the
main agent pays one full-context read. That read is often cache-cold when the
review takes longer to land than a short prompt-cache TTL. A fast reviewer plus a
tight no-model poll can instead land the wake while the cache is still warm; see
the observed-latency section below.

Where the platform can re-enter the agent on a timer instead (a scheduled
wake-up or self-paced loop), each wake replays the main context itself. That is
normally the costliest pattern.

Timer re-entry is cheaper only in a narrow case: a large main context, a steep
cached-read discount behind a short cache TTL, and a short expected wait.

Then each wake at the cache-keepalive cadence costs the cached-read fraction of a
cold read. Keepalive wins while the wake count times the cached-read price stays
under one cold read. The break-even depends on the tier's multipliers, so state
them:

- Opus-tier multipliers (cache write at 1.25x a cold read, cached read at 0.1x):
  about 12 keepalive wakes per avoided rewrite. The earlier ten-wake figure came
  from here.
- Claude Fable subagent (5-minute cache write at 1.25x input, $12.50 per MTok;
  cached read at 0.025x, $0.25): about 50 wakes.
- Claude Fable main thread (1-hour cache write at 2x, $20): about 80 wakes.

At a four-minute cadence, 50 wakes is more than three hours of waiting, so on the
Claude conductor path keepalive wins for any realistic exchange. With a small
context or no cached-read discount, the single cold wake still wins.

Observed on 51 Fable conductor runs in one month: 82 percent of spend was cache
writes, 15 percent cached reads, and 3 percent output. A third of the cache-write
tokens came from full rewrites after waits of 5 to 10 minutes under the old
9-minute cap. The worst run rewrote a 290k-token context ten times in 109
minutes, and those ten calls were 90 percent of its cost. The watcher's one-line
output is not what grows the conductor's context; fix rounds are.

The September 2026 Codex sample showed a 99 percent median cached share under
10 minutes idle. At 10 to 30 minutes, 31 percent of calls returned cold; past
an hour, 66 percent did. That sample neither establishes current retention nor
proves one cold call always costs less than repeated cached calls. Choose waits
using [Cadence and Cap](detection.md#cadence-and-cap).

Measure parent and conductor together: calls after empty waits, cached and
uncached input, cache writes, output, and detection latency.
Check missed or duplicated actions and cancellation responsiveness too.
Input volume alone doesn't measure compute or billing savings. Compare matched
workloads before claiming either or adding turns to keep a cache warm.

The multipliers above are list prices as of 2026-09. Re-derive the wake counts
when they change.

## Detection Inside a Timer Wake (Step 3)

The section above prices the wake; this one prices what runs inside it.

A wake that rebuilds the detection itself pays, per wake, the tool-call round
trips for reviews, threads, and reactions, plus every payload they return. Those
payloads then sit in the main context for the rest of the session, so the cost
compounds across wakes rather than resetting at each one.

`watch-review.sh` collapses those three sources to one command and one exit code,
leaving the wake's marginal cost as the context replay it was going to pay
anyway. Over a
25-minute wait on a 5-minute gap, that is five hand-rolled query rounds traded
for five exit codes.

## Observed Reviewer Latency and the Warm-Wake Swing (Step 3)

Observed Codex reviews landed 2m54s–4m46s after each push, right around a
5-minute cache TTL. So a ~75s poll tends to detect the review and fire its single
wake while the main context is still cache-warm. A coarse ~270s grid would not
detect it until a later tick and would wake the agent cold: at typical pricing a
roughly 12x swing on that one wake read (the cached-read fraction versus a full
cold read).

Treat the latency band as observed for one reviewer, not a guarantee. It is still
a further reason to prefer the tight cadence on the no-model path.

## Delegated Fix Round: What Delegation Actually Saves (Step 4)

Delegating a round to a subagent does not save main-agent wakes; it adds them:
the spawn turn, then a completion wake to read the report. A fresh fixer must
also rebuild working context the main agent already has, by re-reading the diff,
the touched files, and the conventions.

What delegation saves is everything in between. Each tool call replays the
calling agent's context, so a long round replays the main context once per call,
while a fixer replays only its own small one. That is why `review-response.md`
requires both a long round (many findings, a wide class sweep, dozens of tool
calls) and a main context that dwarfs the fixer's brief.

## Persistent Fixer Amortization (Step 4)

The per-round break-even makes short rounds look like they never justify
delegation. But a convergence loop is many rounds, and what changes across them
is the rebuild cost.

A fresh fixer each round re-pays the context rebuild every time (re-reading the
diff, the touched files, the conventions), so over N rounds it pays
`N × R_rebuild`. A fixer kept alive across the loop pays that rebuild once
(`1 × R_rebuild`), then reuses its warm context. It also keeps each round's
debris, its findings and fixes, out of the main context, since only the compact
reports cross back.

That is why a persistent fixer likely wins on any longer exchange (roughly 4+
rounds), even when each round on its own falls below the per-round break-even.
The per-round rule still governs a one-shot round.

## Conductor: Whole-Exchange Accounting

The sections above price a single round. Over an exchange, orchestration is
itself a per-round cost. With the main agent owning the loop, each round wakes it
at least once (the watcher firing) before any fix work starts, and each wake
replays the full main context.

The accounting uses these terms:

- `C_main`: the main context replayed per wake or per in-main tool call.
- `C_cond`: the conductor's smaller context, replayed per conductor tool call.
- `N`: every review round in the exchange, whether or not it carries fix work;
  each one wakes the main agent once (the watcher firing).
- `J`: surfaced interruptions, counting everything the conductor surfaces short
  of the terminal report (judgment calls and no-go or materially uncertain
  convergence escalations alike).
- `J_user`: the subset of `J` routed on to the user.

Main ownership costs roughly `(N + J_user) × C_main`: one wake per round, plus a
second main-agent turn when each user's answer resumes the loop.

Conductor ownership costs `(2 + J + J_user) × C_main`: the spawn, the
terminal report, one wake per surfaced interruption, and, for a user-routed one,
a second main-agent turn when the user's answer arrives before the conductor can
resume. Beyond those wakes, every watch and fix tool call bills at `C_cond`
instead of `C_main`.

Measured sessions put `C_main` at 300–500k tokens in real PR sessions against a
20–60k conductor brief: a 5x to 25x per-call ratio, paid at cached-read prices on
every call. (A 2026-08 local usage audit; the 2026-08-02 devlog note records it.)

On orchestration wakes alone, the conductor wins when
`2 + J + J_user < N + J_user`, which cancels to `2 + J < N` because the
user-answer turns occur under either owner.

The per-call savings close the gap well before that. A single fix round of a few
dozen tool calls replays roughly
`20 × C_main` when run in-main, against `20 × C_cond` under a conductor. At the
measured 5x to 25x ratio, that one round's difference already exceeds the
conductor's two fixed wakes (`2 × C_main`).

The comparison stays governed by the formula, not a blanket rule:

- Rounds carrying real fix work favor the conductor.
- An exchange whose interruptions rival its rounds favors the already-awake main
  agent (`J` large against N, e.g. two one-call rounds each requiring a separate
  main-agent judgment).

A user-routed pause contributes to both `J` and `J_user`: surfacing the
interruption stays conductor-specific, but the answer turn is shared and does not
move the wake-only break-even. A one-round exchange favors the main agent only
when that round is itself trivial (a couple of calls); by the ratio above, a
single substantive fix round already repays the conductor's fixed wakes.

N and J are unknowable at invocation, when the owner is chosen, so the formula
audits an exchange in hindsight; it does not route one upfront.

Routing lives in SKILL.md's owner decision, which defaults to the conductor on
the platform gate alone. The asymmetry above is why. A clean pass under a
conductor wastes at most
one main-context wake over the cheapest in-main watch: its two fixed wakes
against the watcher's one. A substantive exchange wrongly kept in-main pays the
5x to 25x per-call ratio on every tool call of every round.

Inside the conductor, a script-backed bounded foreground poll is free while
waiting: no model tokens while the script polls, nothing user-facing blocked. The
same poll is the costliest pattern on the main thread. A connector-only conductor
pays for model wakes, but still keeps fix-round state out of the main context
when those wakes resume the same conductor without releasing ownership.

`SKILL.md` therefore selects a conductor-local detector directly, using the
script where available and an equivalent connector or API loop otherwise. A
connector with instantaneous reads but no conductor-local wait or scheduled
same-conductor wake fails the gate and uses the main-owned mechanism ladder.

A host PR event watcher doesn't change that accounting for review exchanges. It
removes waiting cost on the main thread, which `watch-review.sh` already makes
free inside the conductor. Keeping the exchange in-main still pays the
per-round main-context wakes and the 5x to 25x replay ratio on every fix round,
while splitting watching and fixing across two agents adds two main-context
wakes per round. A host watcher therefore improves main-owned waits (the `none`
path and the main-owned fallback ladder), not conductor-first routing.

## Conductor: Context Rotation

Rotation is a mid-exchange optimization, not a routing or safety rule. Evaluate
it only once the fix-round count in `references/conductor.md` §context-rotation
has armed it and the exchange reaches the quiescent transfer boundary there.

The comparison uses these terms:

- `K`: the expected remaining conductor calls.
- `C_old`: the accumulated old-conductor context replayed by each call.
- `C_new`: the replacement's smaller context replay.
- `H_old`: the old conductor's pointer-record write cost.
- `S_main`: all main-agent coordination turns: reconstructing the private brief,
  spawning the replacement, receiving its reconciliation,
  persisting only the forge-derived result, coordinating the ownership transfer,
  and sending the replacement the activation message that tells it release
  landed.
- `R_new`: the replacement's pointer-record read, private-brief load, read-only
  forge refresh, reconciliation, and state reconstruction cost.

Continuing costs roughly:

```text
K × C_old
```

Rotating costs roughly:

```text
H_old + S_main + R_new + K × C_new
```

The reset is likely to repay only when:

```text
K × (C_old - C_new) > H_old + S_main + R_new
```

Estimate the terms for the work actually expected, including watcher wakes,
fixes, verification, replies, and terminal scans. Three of them are easy to
undercount:

- The pointer-record write runs at the old context size.
- Every coordination turn, private-brief reconstruction, and persisted
  forge-derived reconciliation result in the ownership handshake replays the main
  context.
- The pointer-record read, forge refresh, and reconstruction grow the new context
  before remaining calls begin.

Omitting any of those terms creates a false saving. When little work is likely to
remain, keep the existing conductor. On current hosts, little work means a
final triage push or a decline-only close; the fix-round rule below applies
exactly that test.

On current hosts `K`, `C_old`, and `C_new` are not observable: no host exposes
its own context size, the replacement's, or its remaining-call count. The
earlier qualitative proxy, expected work plus felt replay strain, never fired
across 51 measured conductors, one of which reached 719k tokens of context over
365 turns. So the comparison is applied through the fix-round count in
`references/conductor.md` §context-rotation, calibrated from those transcripts:

- A conductor starts near 70k tokens: its inherited prompt plus the brief.
- A fix round adds roughly 45k to 80k tokens of reads, diffs, check output, and
  replies; a poll-only round adds almost nothing.
- Three fix rounds therefore land between 200k and 310k, and a replacement
  costs about one startup, so the reset repays within its first fix round
  whenever a full round follows.
- Even a short fix round runs the checkout gate, the fix, the check suite, the
  fold and push, the replies, and the re-watch: roughly twenty calls. At a
  200k replay against a 70k one, that saves about 2.5M tokens, more than the
  handoff's one-time replays in `H_old + S_main + R_new`. So a waiting full
  fix round is enough evidence to rotate on; a final triage push or a
  decline-only close is not, and the rule refuses those.

The count arms rotation; it is not an automatic kill switch. Rotation still
fires only at the quiescent boundary where a full fix round is waiting, and it
never relaxes the quiescence or exactly-once ownership-transfer gates. Elapsed
time, idle time, and poll count never enter the comparison. Recalibrate the
count when a later audit shows fix rounds far from these sizes, or when a host
exposes its context size.
