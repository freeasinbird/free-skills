# Keep Starting Every Planner at Once

For #653, keep plan-and-handle's planner dispatch as it is: start one
planner per unplanned unit at once, within user and platform limits.
Neither deferring starts under host pressure nor spreading planners to a
second machine shortened planning or protected unrelated work in a
repeatable way. Planners barely load the host, so deferral had little to
relieve, and when it fired it cost seconds of planning.

## Method

`skills/plan-and-handle/evals/planner-fanout.py` drives one controller in
two modes. Its README section explains both. Rerun it with
`python3 skills/plan-and-handle/evals/planner-fanout.py`.

- **Invariant checks.** Twelve scripted scenarios pass and four injected
  faults each fail at least one. They cover free capacity, a delegate limit,
  missing readings, provider delay, pressure clearing, one eligible machine,
  a preplanned unit, a held report, and the implementer window.
- **Measured runs.** Eight configs ran three policies five times each, in
  shuffled order, on one 12-core host: 120 runs, none violating an
  invariant. Planners do real local work between simulated provider waits.
  A throughput probe measures harm to unrelated work.

## Results

Cells are medians over five runs, in seconds from batch start. Probe p95
is the unrelated job's 95th-percentile time over its idle baseline.

| Config                        | Burst: first plan | Burst: done | Defer minus burst | Spread minus burst | Burst probe p95 |
| ----------------------------- | ----------------- | ----------- | ----------------- | ------------------ | --------------- |
| Small (3), idle               | 1.84              | 2.04        | -0.02             | +0.02              | 0.93            |
| Small (3), contended          | 1.66              | 1.94        | +0.04             | +0.09              | 1.65            |
| Large (12), idle              | 1.64              | 2.17        | 0.00              | +0.12              | 0.95            |
| Large (12), contended         | 1.66              | 2.30        | -0.06             | +0.08              | 2.32            |
| Large, delegate limit 4       | 1.72              | 5.95        | +0.02             | +0.43              | 0.98            |
| Large, provider limit 4       | 3.86              | 5.13        | -0.05             | -0.02              | 0.94            |
| Large, local-heavy            | 0.66              | 0.88        | +0.02             | +0.22              | 1.43            |
| Local-heavy, delegate limit 4 | 0.75              | 2.13        | -0.03             | +0.33              | 1.18            |

- **Fan-out size barely matters.** Twelve planners reached a first plan as
  fast as three, and every planner started at once. Planners spend most of
  their time waiting on the provider, so a busy host slowed the batch by at
  most 0.13 seconds.
- **Planners caused too little pressure to defer.** Local-heavy planners
  are far heavier than live ones. Under a delegate limit, where deferral
  could react to the batch's own load, they kept the probe's batch median
  between 0.86 and 1.44, below the 1.5 threshold. Without a limit, it
  reached 1.52 in two runs, after every planner had started. The baseline
  skew described under Limits makes this margin less certain. Deferral fired
  in 1 of 40 runs, on a contended host's outside load. It delayed planning
  by 2.32 seconds and cut the probe's p95 from 4.91 to 4.05 in that run.
- **Deferral cost more under heavier outside load.** An earlier 105-run
  pass ran while other agents held the host's load near 25. Deferral fired
  in 7 of 35 runs there, delaying planning by 0.2 to 3.9 seconds in each. In
  6 of the 7, the probe's tail was worse than in the paired burst run.
- **Spreading added cost.** Placement overhead, 0.1 seconds per start, cost
  0.02 to 0.43 seconds in seven of eight configs. Its one gain, 0.02
  seconds, is within noise.
- **Limits dominate.** A delegate limit of 4 nearly tripled time to finish
  planning. A provider limit of 4 more than doubled time to first plan, with
  33 planner-seconds spent queued at the provider. The probe stayed at its
  idle level there, so provider throttling never read as host pressure.
- **Live planners are lighter still.** Four agent processes on the same
  host used 0.6 to 0.7% CPU over their lifetimes and 210 to 280 MB of
  memory each. The fixture's planners spend about 12% of their time on
  local work, so the fixture overstates planner load.

## Limits of the Evidence

- **Unlimited fan-out defers only at launch.** With no delegate limit,
  every planner starts in the first step, so deferral can react only to
  readings taken before the batch. Only the delegate-limited configs test a
  reaction to load the batch causes.
- **The host wasn't idle.** Other agents moved its 1-minute load from 28.5
  to 4.5 during the run. The probe's baseline was calibrated under that
  load, so idle readings fall below 1. In quieter stretches the 1.5
  threshold sat above 1.5 times a truly idle probe, and ratios from early
  and late runs aren't strictly comparable.
- **Time is compressed.** A planner here takes about 2 seconds, not
  minutes, so fixed costs such as placement weigh more than they would live.
- **Parts are simulated.** The provider, the second machine, and
  implementer launches are simulated, so a remote host's speed is assumed.
  The fixture doesn't measure memory, and the live reading leaves out tool
  subprocesses such as git and gh.
- **One host and scheduler.** macOS shielded a short, mostly sleeping probe
  from 24 busy processes, so the fixture uses a throughput probe instead.
  Another scheduler or a smaller host may behave differently.

## Rejected Options

- **Deferring under pressure.** Planners didn't create enough pressure to
  trigger it. When outside load triggered it, pausing planners delayed the
  batch without reliably helping other work. It also needs a threshold this
  evidence can't set well.
- **Spreading planners.** Planners add little local load, so another
  machine has little to relieve, and the planner route doesn't target other
  machines today. #652 covers implementer placement, where the load is.
- **A fixed planner cap.** The issue ruled it out, and the delegate-limit
  configs show any cap mainly delays the last plans.

Revisit when planners run builds or tests during planning, when a host
runs short of memory with a full fan-out, or when the planner route can
target other machines and a host shows measured contention from planners.
