# Make plan-and-handle Implementers Wait for Green Checks

Every `plan-and-handle` implementer kickoff now says the implementer is done
only when its PR is open, every required check has passed, and the handoff
marker names its head. A route 1 kickoff also says the thread is top-level,
whatever its host calls it. Route 2 runs only where the host lets its
delegates wait on their own checks. The contract is in issue #584.

## Why

An implementer handed back freeside-ai/freeside#3933 with required checks
still pending. It read itself as a T3 Code delegated child, whose host rules
forbid watching a PR or waiting on it, and the kickoff never said which kind
of session it started or that waiting was its job. With the old kickoff and a
host "delegated child" notice, three of three fresh-context implementer runs
chose to hand back with checks pending.

## Decisions

- **Chose implementers owning the wait on both routes over an
  orchestrator-owned wait on route 2.** The owner decided this. One finish line
  in one place keeps a single handoff path; the orchestrator-owned wait would
  have added a second.
- **Chose a host gate on route 2.** Where a host rule forbids the route 2
  tool's delegates to watch or wait on a PR, as T3 Code's rule for
  `delegate_task` children does today, route 2 isn't available. When route 1
  also misses there, the batch stops with the existing can't-run error. This
  narrows two earlier rules: the
  [route note](2026-11-18-1826-explicit-implementer-route.md)'s "planners and
  route 2 implementers start through the named tool" now holds for route 2
  only where the gate allows, and the
  [wake note](2026-11-28-1325-tested-handoff-wake.md)'s "route 2 when the wake
  test fails" holds only on such hosts. Planners still start through the named
  tool, since they don't wait on checks.
- **Chose to stop dispatching after a mid-run top-level refusal where route 2
  is ruled out.** Planning chose this; the owner's decision didn't cover it.
  The refused unit, every queued unit, and each unit whose plan becomes
  startable later are recorded as not dispatched with the refusal, the owner
  gets one line, and running threads continue.
  Switching to a delegate the host forbids to wait would recreate the bug.
- **Chose to state the route in the route 1 kickoff.** Only the orchestrator
  knows which route started a thread, and a host may label any kickoff from
  another session as a delegated child's.

Revisit when T3 Code lets `delegate_task` children wait on their own PR's
checks, or when a host's label for a kickoff beats the top-level line in the
implementer eval case.
