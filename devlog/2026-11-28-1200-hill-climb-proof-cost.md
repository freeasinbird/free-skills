# Hill-Climb When the Proof Costs More Than the Climb

Issue #518 came from a reflect pass, and the owner approved filing it. An
owner asked an agent to refine a plan until every council member gave it
8/10. The agent loaded hill-climb, said it would skip the sign-off and the
proof, and started scoring without waiting for an answer. One seat returned
6 in all eight rounds, across two models, while it named new must-fix items
each round. After 24 high-effort runs the target was still unmet.

hill-climb had no answer for a council proof, about 30 runs, that costs more
than the climb it guards. The agent filled that gap with its own default.

## Decisions

- **Chose two choices over a lighter scored mode.** The climber offers the
  proof followed by the climb, or a fixed number of council findings-mode
  review rounds with no score target. A shorter proof or a few unproved
  scoring rounds would keep a score target on a panel nobody has checked.
  The incident shows why that fails: a seat's score that doesn't track the
  artifact can't end a loop.
- **Chose a count in council runs over the climber's sense of size.** The
  rule applies when the proof needs more runs than the proposed budget would
  spend scoring candidates, or when the owner says the proof is too much.
  Judging a request "small" is what led the agent to skip the proof, so the
  trigger is a number the owner can see.
- **Chose to wait for the owner's pick over any default.** The climber starts
  no proving run, scoring round, or review round until the owner picks. The
  agent in the incident offered an opt-out and then started anyway.
- **Chose to leave council and `prepare-hill-climb` unchanged.** hill-climb
  becomes a second caller of council's Findings Contract and uses its
  existing inputs. `prepare-hill-climb` already waits for the owner's
  go-ahead on the proving cost.

Three smaller choices came from the prompt audit and were the agent's, not
the owner's. The issue left each one open.

- **Chose report-only council calls for each round.** Otherwise council's
  staging runs a fix check and a full-panel review inside one call. The
  agreed number of rounds then wouldn't bound the cost, and a round wouldn't
  review one fixed revision.
- **Chose to fix the last round's findings and report those fixes as
  unreviewed.** The alternative leaves every last-round finding open, which
  gives the owner less for the same runs.
- **Chose to recount when a proof record is refused.** A record in the climb
  directory counts as zero before sign-off, but the climb can only check
  some of its conditions afterwards. Without the recount, a refused record
  would lead straight into about 30 proving runs the owner never saw priced.

Revisit when a council proof gets much cheaper, such as a change to
council's runs per score, or when owners who pick review rounds keep asking
for a score afterwards.
