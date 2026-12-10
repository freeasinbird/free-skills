# Runner Outages Get a Second Rerun on Forge Proof

During a 25-PR batch on another project, GitHub's hosted macOS pool ran short
all day. `land.sh rerun` allowed one rerun per pinned head, so a clean PR
whose job twice got no runner was handed back. A run with one dead job also
waited 20 minutes for a sibling job still queued without a runner before it
could be rerun. #636 changes the engine and the skill; the owner wrote the
contract.

## Decisions

- **Chose two reruns, the second only on forge proof, over a larger plain
  budget.** A job the forge reports with no runner name, no steps, and
  GitHub's "not acquired by Runner" annotation never ran the PR's code, so a
  repeat says nothing about the PR. Any other repeat still is evidence
  against a flake. The budget stays in the forge's `run_attempt`, so no
  caller memory can widen it, and attempt 3 always stops `rerun-spent`.
- **Left gate classification to the agent.** An aggregate gate job, such as
  `required`, runs on a runner and fails whenever an upstream job is
  cancelled, so the engine can't require every failure to lack a runner.
  `OK rerun` reports `acquired_failures` instead, and the skill hands back
  when one isn't a gate. `gh run rerun --failed` reruns every failed job in
  the run, so a real failure beside a no-runner job gets the second rerun
  too; that report is the control.
- **Chose one flag, `--infra-retry`, for both the extra rerun and the
  wedged-run cancel,** over a separate `--cancel-wedged`. Both answer the
  same diagnosis, and the agent decides it once.
- **Made a refused cancel no stop.** The cancel only saves time. When it
  fails, the wait goes on and ends `checks-pending` at the cap, as without
  the flag.
- **Chose ending the batch over waiting with the lock held,** when a PR's
  third attempt still gets no runner or a second PR in a row reaches its
  second no-runner failure. A pool that stays down holds up every PR alike,
  so the PR keeps its approval and the next batch picks it up.
- **Kept the stale lock age at 240 minutes.** With default caps, three
  `land` runs and two `rerun` phases on one PR can outlast it. A stale lock
  is only reported, never taken over, so the cost is an owner question, not
  a lost lock.

## Refute-First Findings

The change trusts fields the forge returns and adds a run cancel, so a
fresh-context reviewer tried to prove the diff wrong before commit.

- **Confirmed, fixed: a cancel vanished from a later stop.** A wedged run at
  attempt 3 was cancelled, then `STOP rerun-spent` said nothing of it. Every
  result after a cancel now carries `cancelled_runs`, with a test.
- **Confirmed, fixed: job reads ran on every poll.** During an outage each
  10-second poll read every busy run's jobs. The wedge check now runs at most
  once a minute.
- **Confirmed, fixed: a failed job read lost its error** when the annotations
  read after it succeeded. The job read's error is now kept.
- **Allowed by decision: fail-fast siblings show as acquired failures.** A
  matrix job cancelled by fail-fast after a no-runner sibling had a runner,
  so it lands in `acquired_failures` and the PR is handed back. That fails
  closed, as the contract asks.
- **Allowed by decision: the annotation can be forged.** A workflow token
  with `checks: write` can write a "not acquired by Runner" annotation. The
  PR's own workflow could buy at most one extra rerun of itself, and the
  runner-name and steps tests still have to hold.
- **Allowed by decision: local clock skew** moves the 15-minute wedge test by
  the skew. A cancel only ends a wait early; the run is rerun, not dropped.

## Assumptions

The proof assumes a job no runner took reports a null or empty runner name,
no steps, and the annotation text the batch saw. None of that was read from
GitHub's API for a real no-runner job. If the shape differs, the proof never
matches and the engine stops `rerun-spent`, the safe side. The 15-minute
wedge test reads the forge's `created_at` against the local clock.

Revisit when GitHub changes the annotation text, or when a project's batch
hands back PRs as `rerun-spent` on runs that plainly got no runner.
