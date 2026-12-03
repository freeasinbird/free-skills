# Capture Chrome Relaunch on Endpoint Timeout

`skills/visual-evidence/capture.mjs` now stops and relaunches a Chrome that
doesn't report its DevTools endpoint in time, instead of failing the whole
run. The contract lives in issue #604. This note is mandatory under
`AGENTS.md` because each relaunch removes a temporary profile on a cleanup
path.

## Evidence

The failed CI step ran 27 seconds. The validation matrix takes about 5, so
the first live smoke capture failed about 20 seconds after it started. That
matches `WS_ENDPOINT_TIMEOUT_MS = 20000`, with about 60 seconds of the
90-second suite budget still left. Chrome launched once, outside the
per-viewport retry loop, so one slow or stuck start ended the run. The failed
attempt's log is gone, so the cause is inferred from step timestamps.

## Decisions

- **Chose relaunching in `capture.mjs` over retrying the live smoke in
  `test-capture.sh` or raising the 20-second cap.** Agents using the skill hit
  the same failure, and a test retry would hide a real capture failure. A
  longer cap spends more budget on a Chrome that may never answer.
- **Chose to tie the launch wait to `--attempt-timeout` and the launch count
  to `--retries` over new flags.** The command line is the skill's public
  interface. Each launch waits at most the smallest of 20 seconds,
  `--attempt-timeout`, and the remaining budget. Defaults (30 seconds, 2
  retries) leave the first launch's wait unchanged. A caller who sets a small
  `--attempt-timeout` now also shortens the launch wait; the reviewer flagged
  this, and it's allowed by this decision.
- **Chose not to relaunch after Chrome exits before it's ready.** That failure,
  such as a sandbox error, repeats on every launch, and its message already
  names the fix. Only the endpoint timeout is tagged retryable.
- **Chose one Chrome and one profile at a time.** The loop stops the timed-out
  Chrome and removes its profile before the next launch, through the same
  `stopChrome()` helper that exit cleanup uses.

## Refute-First Findings

A fresh-context reviewer tried to prove the change wrong, using fake-Chrome
shims and the real Chrome.

- **Confirmed and fixed: a signal during a relaunch could leak a Chrome and
  its profile.** With a Chrome that ignores SIGTERM, `fail()` waits up to 1.5
  seconds in `stopChrome()`. During that wait the launch timer could fire and
  start another Chrome that nothing cleaned up. `fail()` now sets a `stopping`
  flag, and the loop returns instead of relaunching once it's set. A rerun with
  SIGINT at 2.8, 4.0, 4.5, and 5.0 seconds left no profile and no process.
- **Confirmed and fixed: overlapping stops could skip SIGKILL.**
  `stopChrome()` checked `child.killed`, so a second call after the first sent
  SIGTERM skipped escalation, and the process could exit before the first
  call's SIGKILL. It now checks exit state. HEAD had the same gap in its final
  cleanup; the relaunch loop added a new window for it.
- **Confirmed and fixed: the `mute-chrome` test shim left orphan `sleep`
  processes.** It ran `sleep 60` without `exec`, so stopping the shell left
  `sleep` running. The shim now uses `exec`.
- **Disproved: removal of any path other than a `capture-mjs-` directory.** The
  only `rmSync` takes a profile from `launchChrome()`'s `mkdtempSync` or an
  empty string, which it skips.
- **Disproved: overrunning the budget plus the 2-second watchdog margin.** A
  relaunch needs over 1 second of budget left and each wait is clamped to the
  budget. Measured runs took 4.6 seconds on a 3-second budget and 10.6 on 10.
- **Disproved: early exit now relaunches.** A Chrome that exits at once still
  fails in under 0.1 seconds with the original message.
- **Open risk: the live relaunch test could flake on a slow runner.** It
  expects exactly one relaunch with `--attempt-timeout 5`. If a real cold
  start on CI exceeds 5 seconds, raise that value rather than loosening the
  assertion.

Revisit when CI shows Chrome hanging on every launch: the relaunch line in the
log will show it, and the fix then only turns one failure into a slower one.
