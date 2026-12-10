# Runner Outages

## §runner-outage

When GitHub's hosted runners run short, a job can fail without ever running.
That is an infrastructure failure, not evidence against the PR. A short
shortage clears on a rerun; a pool that stays down won't, so the batch stops
instead of retrying into it.

### Spotting a No-Runner Failure

In `STOP checks-failed`, a cancelled job, or one whose entry has `log_error`,
also carries `runner_acquired` and up to five `annotations`. A job never got a
runner when `runner_acquired` is `false` and an annotation says
`The job was not acquired by Runner`. An aggregate gate job, such as a
`required` job that checks its upstream jobs' results, then fails beside it on
a runner of its own. Read the gate's log or its workflow to confirm it ran no
test or build of its own and failed only on that result.

### When to Pass `--infra-retry`

Rerun as `SKILL.md` "Acting on Each Stop" says, and add `--infra-retry` to
`rerun` only when every failure you can see is one of these:

- **A job that never got a runner,** as above.
- **An aggregate gate** that failed only because such a job didn't run.

```sh
<skill-dir>/land.sh rerun --pr <n> --repo <owner/name> --head <oid> --infra-retry 2><log>
```

On the first rerun the flag changes only the wait and the result. While
`rerun` waits for the head's runs, it cancels a wedged run rather than
waiting it out: one whose unfinished jobs have sat queued with no runner for
15 minutes or more, beside a job that never got one. The result names those
runs in `cancelled_runs`, even when it stops, and `OK rerun` reruns them like
any failed run. Name them in the PR's comment or the batch report.

On the second rerun the flag is required. The engine allows it only on the
forge's own proof that a job in the run never got a runner, and never allows
a third. Without that proof it stops `rerun-spent`, which hands back. Any
failure outside the two kinds above hands back as `SKILL.md` says.

### Checking the Result

`OK rerun` under the flag lists `acquired_failures`: each failed job in the
rerun runs that did get a runner, by `job_id` and `name`. Check that every one
is an aggregate gate. When one isn't, the rerun already went out, but a real
failure rode along with it: hand the PR back without running `land` again, and
name that job in the comment. Otherwise run `land` again on the same head.

### The Outage Rule

End the batch as `SKILL.md` "Ending Early" says, and don't hand the PR back,
when either of these happens:

- **A PR's third attempt still fails with no runner.** `land` stops
  `checks-failed` with a no-runner failure after the second rerun on that
  head. Don't run `rerun` again; if one already stopped `rerun-spent` at
  attempt 3, this rule still applies instead of a hand-back.
- **A second PR in a row reaches its second no-runner failure,** counting
  only PRs this batch ran `land` on. Don't pass `--infra-retry` for it.

The PR keeps its approval label and gets no hand-back label, so the next
batch lists it again. The batch report names the outage, each affected PR,
and the workflow runs that got no runner. It also says the owner can rerun
those runs by hand once runners recover, or start a new batch.

GitHub accepts `gh run rerun <id> --failed` on a run the engine cancelled, as
`land.sh`'s header records. If GitHub ever refuses it, the phase stops
`rerun-refused`, which hands back like any refused rerun.
