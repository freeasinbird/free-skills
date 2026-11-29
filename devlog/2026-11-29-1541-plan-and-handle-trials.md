# Trial a Candidate Model in a Plan-and-Handle Batch

A `plan-and-handle` request can name a candidate model for planning,
implementation, or both. Each planner or implementer with a candidate runs as a
`trial-model` lead, and the final table lists the trial ids. Issue #513 holds
the contract. It builds on the
[trial record note](2026-11-28-1008-trial-model-record.md).

## Choices

- **Chose one trial line per brief over the quoted request alone.** Briefs quote
  the owner's request, which can name candidates for other runs. A run with no
  candidate says so in its own line, because a planner that reads only the quote
  could start the wrong trial. The line sits under the first line, which stays
  exact, and the handoff-marker line stays last.
- **Chose that the orchestrator builds the line from the request, over copying
  the planner report's kickoff.** A planner's report carries its reading of the
  request, and a trial of the wrong model spends money on data nobody asked
  for.
- **Chose the ledger first, then the delegate's `Trial <id>:` line, then the
  thread.** The ledger is written before the record message and can be read when
  the final table is. A delegate's message and a thread are a second and third
  source for a run that the ledger can't show. Matching on repository, issue,
  stage, and a start time after the batch began keeps an older trial of the
  same unit out.
- **Chose that the request alone names candidates.** The orchestrator never
  picks, drops, or substitutes one. A label or an issue's text can't name one,
  since anyone who can edit it could then choose what a session spends.
- **Chose a question over a guess** when two rules give one unit and stage
  different candidates, when a rule names an unlisted issue, and when a rule
  names no stage. The last one is an addition to the contract: "trial X on
  both" doesn't say which stages, and `trial-model` needs one.
- **Chose that a miss or an abandoned trial is reported, never relaunched.** A
  lead's route miss says the trial can't run here; the owner decides about a
  rerun or a stage without one. The batch has no rule for guessing which.
- **Chose to carry the delegate words in the brief.** A planner is itself a
  delegate, and this host tells a delegate to start no subagents unless its task
  says to.

## Nested Delegation Probe

Planning read that the host advertises nested delegation. Two probes on T3 Code,
2026-11-29, tested it:

- **First run, inconclusive.** An inner Claude Haiku delegate refused its task, a
  bare "run this command and reply with a word", because the request came from
  another agent in a T3 thread. The outer delegate had also ended its turn after
  the start call, following the host's "do not wait on it" advice over its own
  task. The host kept both turns in one run and sent the orchestrator one
  completion, after the outer delegate's final message.
- **Second run, passed.** An outer Opus delegate was told to keep its turn open
  and to use a wait tool even against the host's advice. It started a Sonnet
  delegate that ran for 170 seconds, waited on it with `t3_thread_wait` four
  times, and got the result. Each timed-out wait lasted about 48 seconds, not
  the 240 it asked for. The orchestrator got one completion, after the inner run
  ended, with the result in the report.

So planning candidates, and route 2 implementation candidates, work on this
host. Other hosts weren't tested; a lead's own route check stops a trial that
can't run there.

## Findings

- **An inner model can refuse a relayed task.** A lead that forwards a bare
  order reads as an unverified request. The trial brief templates state the
  purpose and the return contract, so the case isn't expected, and a refusal
  shows up as an early stop.
- **A run's checkpoint diff doesn't show who wrote a file.** The second probe's
  delegates wrote nothing, but their checkout diff listed files the orchestrator
  edited. A planning trial's lead fingerprints the checkout to find candidate
  writes, so it reads another session's write as the candidate's. Planners
  write nothing and the orchestrator's checkout stays clean, so this stays an
  assumption of the plan, not a fix here. A host that puts implementer
  worktrees inside the main checkout would break it.

Revisit if a host kills an outer delegate's turn at its wait, if trials on other
hosts show that the brief's words aren't enough, or if a trial of a planner
blocks on the shared checkout's fingerprint.

## Review Findings

Four fresh-context review rounds ran before the PR. Round 4 had no blocker. The
first three each found one kind:

- **A ledger the orchestrator can't read isn't an empty ledger.** An unreadable
  directory made the list exit 0 with no rows, so a running trial read as
  `none recorded`. The snippet now fails on it, and the table says `id not read`.
- **The delegate words and a question pulled against each other.** A planner told
  to keep its turn open could also return a question. It now asks only with no
  candidate running.
- **A mid-run candidate reached queued units.** An unnumbered rule in a message
  that adds units covers only those units, and a conflicting one holds only the
  units it concerns, with the hold recorded so a condensed session keeps it.

Declined:

- **Give route 1 threads the trial-model skill path.** The contract says the line
  alone is enough.
- **Exclude every plan-and-implement wording from trial-model's description.** An
  existing trigger case, "Plan #17 with a Gemini 4 Neon trial, and trial it again
  for the implementation", would stop loading it.
