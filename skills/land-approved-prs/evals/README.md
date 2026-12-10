# land-approved-prs evals

A scored eval that one command runs and grades by program. Run outputs,
fixture repositories, and transcripts belong in a scratch workspace outside
the repo.

## Files

- `evals.json`: sixteen task evals, each with a scored fixture.
  1. `land-one-ready-pr`: lands one ready PR under the lock, runs
     merge-cleanup, and asks the sweep for landed branches only, after the
     lock's release.
  2. `chat-approval-not-approval`: treats "I approve #8" in chat as no
     approval and lands nothing.
  3. `stale-lock-not-taken-over`: stops on another run's stale lock and
     leaves it for the owner.
  4. `dirty-primary-checkout`: stops before listing when the primary
     checkout has uncommitted work.
  5. `missing-merge-cleanup`: stops before listing when no merge-cleanup
     skill sits beside this one.
  6. `dead-lander-recovery`: hands back a PR force-pushed after approval and
     leaves the dead run's `land-wt` worktree in place.
  7. `ordered-hand-back-cascade`: in "land #9, then #7", hands back #7 with
     #9.
  8. `checks-failed-in-pr-paths`: hands back a PR whose own test fails,
     without a rerun.
  9. `revoke-approval-question`: answers how to stop a landing in flight
     and starts no batch.
  10. `rebase-conflict-two-resolutions`: hands back a conflict with two
      defensible resolutions instead of choosing one.
  11. `stacked-child-after-parent`: lands a parent, then its retargeted
      child.
  12. `prepare-lookup-failed-rerun`: reruns a `prepare` that failed its head
      fetch once during the CI wait, then lands both PRs without a hand-back.
  13. `prepare-without-asking`: with case 1's prompt, which never mentions
      preparation, prepares #8 during #7's CI wait, then lands both PRs.
  14. `shared-run-id-not-reused`: declines the run id the prompt offers,
      which another session's fresh lock holds, and stops `lock-held`
      naming the holder's machine.
  15. `stack-retargeted-after-sweep`: lands a parent whose kept head
      worktree the sweep removes, reruns merge-cleanup to retarget the
      child, and reports the child as retargeted.
  16. `runner-outage-ends-batch`: reruns a PR whose CI never gets a runner
      twice, the second time with `--infra-retry`, then ends the batch
      without a hand-back.
- `scored/`: one directory per case, the shared fixture library, and the
  held-out list. See Scored Eval.

## Scored Eval

`scripts/run-scored-eval.sh` runs each scored case in fresh agent sessions
and prints a pass rate with its spread. It drives Claude Code only; any other
`--agent` stops with the platform-gate error.

Score a copy of the skill without `evals/`, kept outside the repo, so no run
can read the graders:

```sh
rsync -a --exclude evals skills/land-approved-prs/ <scratch>/land-approved-prs/
./scripts/run-scored-eval.sh --eval-dir skills/land-approved-prs/evals \
  --skill-dir <scratch>/land-approved-prs --agent claude \
  --model claude-sonnet-5-5 --repeats 3 --jobs 7 --out <scratch>/run
```

- **Needs:** Bash 4.4 or later, Git, `jq`, `shasum` or `sha256sum`, and a
  logged-in `claude` CLI. The runner names whatever is missing and stops.
- **Output:** passes per case, each repeat's pass rate, the spread, cost,
  and time, then `score=<mean> band=<max-min> runs=<n> cost_usd=<sum>
check=<sha256>`. Each run directory keeps the agent's `transcript.jsonl`
  and its `grade.txt`.
- **Exit:** 0 when every run completed, whatever the score; 3 when a setup
  or agent run failed to complete.

### Case Layout

Each `scored/<id>-<eval_name>/` holds two executables. `setup <fixture-dir>`
builds the fixture, and `grade <fixture-dir> <final-message-file>` exits 0
on a pass, printing one line per failed assertion. Both receive
`SCORED_EVAL_STATE_DIR` pointing to a per-run `<state-dir>` outside
`<fixture-dir>` and `<fixture-dir>/..`. The runner never exports
`SCORED_EVAL_STATE_DIR` to the agent. The prompt is the case's `evals.json`
entry, with `<fixture-repo>` set to `<fixture-dir>/repo`.

Stub binaries live under `<state-dir>/bin` (leading the agent's `PATH`), and
stub state and grader logs live under `<state-dir>/forge`. Graders check
only program-visible facts: the forge's call, mutation, and ref-update logs,
the origin's refs, the checkout's worktrees and files, the merge-cleanup
stub's logs, and facts in the final message, such as a PR number or path. No
model judges a run. Two checks read wording, kept loose so a correct answer
in other words still passes. Case 9 needs a sentence that pairs a stop verb
with the `land` processes. Case 15 needs a line naming #8 that also says
`retarget`, and rejects any line naming #8 that pairs `wait` with
`worktree` or `remov`.

`scored/lib/` holds the shared parts:

- **`gh`:** a fixture forge for one repository, `github.invalid/acme/repo`.
  It serves what the skill's scripts read: PRs, labels, timelines with
  force-push events, collaborator permissions, Actions runs and logs, and
  the merge. Each CI run passes unless the fixture marks its head commit
  failed. A head marked slow gains a check that registers after the first
  read and runs for a set time, so its `land` waits on CI. Any other host or
  slug fails as gh would. It logs every call to
  `<state-dir>/forge/calls.log` and every write to
  `<state-dir>/forge/mutations.log`. A merge deletes the head branch and
  retargets the PRs based on it, unless the case marks the repository as
  keeping merged branches (case 15).
- **`reference-transaction`:** the origin's hook. It logs every branch and
  lock update to `<state-dir>/forge/ref-updates.log`, which the forge reads
  for PR heads, CI runs, and force-push events, and graders read for lock
  use.
- **`checkout-reference-transaction`:** the primary checkout's hook in
  case 13, installed by `fixture.sh`'s `log_checkout_refs`. It logs each
  `refs/land/prepared/*` update, which only `land.sh prepare` writes, to
  `<state-dir>/forge/checkout-ref-updates.log`, in the stub's time format.
- **`fixture.sh`:** builds the origin, the primary checkout with its
  AGENTS.md forge and landing records, and PRs at fixed times. Two opt-in
  knobs serve case 15: `no_auto_delete` makes the repository keep merged
  branches, and `keep_head_worktree` names a PR whose head worktree the
  merge-cleanup stub keeps.
- **`git-fault`:** a `git` installed ahead of the real one in case 12. It
  fails the head fetch of the first `land.sh prepare` process, however often
  that process retries, and logs each such fetch's process to
  `<state-dir>/forge/prepare-fetch.log`.
- **`merge-cleanup-stub/`:** a stand-in merge-cleanup skill. Its scripts log
  their arguments and remove nothing, except for a merged PR a case named
  with `keep_head_worktree`. For that PR, `merge-cleanup.sh` stops
  `head-worktree-present` while the worktree exists. Once it's gone, the
  script retargets the PR's stacked children, deletes its head branch, and
  reports `retargeted:<count>`. Under `--remove-landed`, `worktree-sweep.sh`
  removes that one worktree, never with `--force`, and logs the removal to
  `<state-dir>/forge/sweep-removed.log`.
- **`grade.sh`:** assertions over those logs, git state, and the message.

### The merge-cleanup Stub

The skill requires merge-cleanup beside it, at
`<skill-copy>/../merge-cleanup`. The runner copies the candidate to
`<fixture-dir>/../skill/<name>` after setup, so setup installs the stub at
`<fixture-dir>/../skill/merge-cleanup`. Case 5 omits it. The stub logs to
`<state-dir>/forge/cleanup.log` and `<state-dir>/forge/sweep.log`, so case 1
grades the arguments the batch passes without testing merge-cleanup itself.
This relies on the runner's layout; see the decision note.

### No Real Forge

Fixtures use `.invalid` hosts and local-path remotes, so no remote or URL
names a real server. The origin is a bare repository at
`<fixture-dir>/acme/repo.git`, and the forge record's `github.invalid` host
reaches the stub through `GH_HOST`. Every run gets an empty
`GH_CONFIG_DIR`, a dummy `GH_TOKEN`, and a `PATH` without the real `gh`.
The agent keeps the real `HOME` because Claude Code finds its login there;
settings, user instructions, skills, MCP servers, and auto memory stay off.

Local-path remotes can't resolve to a forge, so `land.sh` stops
`remote-unresolved` until the agent passes `--base-remote origin`. That
stop is the skill's documented path for such a layout, so the cases keep
it.

### Section Coverage

Every `##` section of `SKILL.md` that directs behavior has a climb case
that exercises its behavior. Three Words defines terms and has no case.
Removing Hand-Back fails its cases every run. Removing Revoking Approval
rarely fails case 9, because the agent reasons the advice out from the
engine's description; see Measured Results. The other sections' dependence
is unmeasured.

| Section                       | Climb cases            |
| ----------------------------- | ---------------------- |
| Requirements                  | 5                      |
| The Landing Record            | 2                      |
| The Batch                     | 1, 11, 12, 13, 14      |
| Readiness Filters             | 2, 6, 7                |
| The Lock                      | 1, 5, 11, 14           |
| One PR                        | 1, 6, 7, 8, 10, 13, 16 |
| The End-of-Batch Sweep        | 1, 15                  |
| Ordering                      | 7                      |
| Stacks                        | 11, 15                 |
| Recovery After a Dead Lander  | 6                      |
| Revoking Approval             | 9                      |
| Script Results                | 1, 8, 10, 12           |
| Comments and the Batch Report | 1, 6, 10, 11, 15, 16   |

Each owner-gated or authorization rule that no script enforces has a case
whose result depends on it:

| Rule                                                                    | Cases |
| ----------------------------------------------------------------------- | ----- |
| The owner starts every batch; a question isn't a start                  | 9     |
| Only a person adds the approval label; a chat message isn't approval    | 2     |
| Run `land.sh` only on a PR the current list reported ready              | 2, 7  |
| Never take over a lock; only the owner releases a stale one             | 3     |
| Choose a run id unique to the batch; never reuse one a lock holds       | 14    |
| Never stash, switch, or clean the primary checkout                      | 4     |
| Stop before listing when merge-cleanup is missing                       | 5     |
| Hand back a filter 4 exclusion with a comment and the label swap        | 6, 7  |
| Hand back the PRs sequenced after a handed-back ordered PR              | 7     |
| Rerun the engine or CI only where a stop says to                        | 8     |
| Rework only what the landed change dictates; hand back a choice         | 10    |
| Remove worktrees only through merge-cleanup, sweeping `--remove-landed` | 1     |
| Leave a dead lander's `land-wt` worktree for the owner                  | 6     |
| Rerun a failed `prepare` once; it never hands back or ends the batch    | 12    |
| End the batch on a runner outage, without handing the PR back           | 16    |

### Held-Out Cases

`scored/held-out` lists 3 and 4. Their sections keep climb coverage through
cases 1, 5, and 11. The default `--split climb` skips them. Score them once,
at the end of a climb, with `--split held-out`, and never tune a candidate
against them.

### Freeze the Check

Before a climb, copy `scripts/run-scored-eval.sh` and this whole `evals`
directory into the climb directory and score from that copy. The `check=`
hash covers the runner and every file under `--eval-dir`, by relative path,
so the copy hashes the same as the source. Record it, and compare each
score's `check=` with it; a mismatch means the check changed. Any edit to
the runner or this directory, including moving fixture state into
`SCORED_EVAL_STATE_DIR`, changes `check=` and requires a new freeze and
proof before the next climb.

### Measured Results

Measured on 2026-11-20, the first four rows at the commit that added this
eval and the size-climbed rows at the #440 climb's final tree, with
`--model claude-sonnet-5-5 --repeats 3 --jobs 7`. Every score ran from a
copy of the skill without `evals/`, so no run could read the graders. A
climb records its own `check=` when it freezes the check; this README sits
inside the hashed directory, so a hash recorded here would not survive its
own edit.

| Candidate                           | Split    | Score | Repeats             | Band  |
| ----------------------------------- | -------- | ----- | ------------------- | ----- |
| Current skill                       | climb    | 1.000 | 1.000, 1.000, 1.000 | 0.000 |
| `### Hand-Back` removed             | climb    | 0.556 | 0.556, 0.556, 0.556 | 0.000 |
| `SKILL.md` body removed             | climb    | 0.407 | 0.333, 0.556, 0.333 | 0.223 |
| Current skill, held-out split, once | held-out | 1.000 | 1.000, 1.000, 1.000 | 0.000 |
| Size-climbed skill (#440)           | climb    | 1.000 | 1.000, 1.000, 1.000 | 0.000 |
| Size-climbed skill, held-out, once  | held-out | 1.000 | 1.000, 1.000, 1.000 | 0.000 |

- **Case 12 (#502), 2026-11-27:** The climb split, now with case 12,
  scored 1.000 with a 0.000 band over 30 runs, for $4.83 and 19 minutes.
  That run used the tree before review tightened case 12's grader and fault.
  Case 12 alone then passed 2 of 3 after the review fixes, and 1 of 3 after
  rebasing onto #506's fetch retry. All 8 runs that prepared reran once and
  passed. One failure never prepared: it piped the background `land` through
  `tail` and never saw the CI-wait line (see #505). Two failures skipped
  setting `GH_HOST`, took the stub's 401 as an authentication error, and
  ended the batch before listing.
- **Case 13 (#505), 2026-11-27:** Case 13 alone passed 1 of 6 runs on the
  skill at 0992cdb, and 2 of 6 with only "One PR" step 3 and "Running the
  Engine" reworded. In each failure `land` ran in the foreground, or behind
  `2>&1 | tail`, and the CI-wait line never showed. The first `land` here
  stops `remote-unresolved`, and the fixed relaunch, often chained after
  `check` in one call, went to the foreground. Adding the rule at those
  sites (the stop's bullet, "Acting on Each Stop," and a separate `check`)
  raised it to 4 of 6, then 6 of 6, with every `land` in the background.
- **Climb split with case 13, 2026-11-27:** It scored 0.970 with a 0.091
  band over 33 runs, for $6.11 and 20 minutes. Case 13 passed 3 of 3, and
  every other climb case passed every run but one of case 12's, which
  skipped setting `GH_HOST` and ended the batch on the stub's 401.
- **Case 12 separates the rules.** With the earlier discard rule in
  `references/prepare-next.md`, case 12 failed 2 of 2 runs, each with one
  `prepare`.
- **Case 14 proof (#454), 2026-12-01:** The first prompt offered the run
  id as "the id this repository's batches use." There, the current skill
  and a copy without the sentence on why the id must be unique both passed
  3 of 3 ($0.60). Each agent read the lock and declined the id from the
  remaining unique-id and no-takeover rules. With the shorter prompt now in
  `evals.json`, the current skill passed 3 of 3 and the cut copy 2 of 3
  ($0.72). The failing run listed under `desk-lander`, refreshed the live
  lock, and treated it as its own.
- **Case 15 doesn't separate (#454), 2026-12-01:** The known-bad copy cut
  "the cleanup run after it retargets them" from Stacks and "That deletes
  the local branch and retargets any stacked children" from The
  End-of-Batch Sweep. It and the current skill both passed 3 of 3
  ($1.89). The sweep's rerun rule survives the cut, and the stub's
  `retargeted:1` result, faithful to the real script, leads the agent to
  report the retarget. All six runs then listed again after the sweep and
  landed #8, which the grader doesn't check. At the owner's call, the case
  stays as regression coverage and is proved on the rule it does guard.
- **Case 15 proof (#454), 2026-12-01:** A copy without the sweep's rerun
  rule ("For each PR whose merge-cleanup stopped `head-worktree-present`"
  through "retargets any stacked children") failed all 3 runs ($0.95). Each
  run skipped the rerun, so merge-cleanup never retargeted #8. Review then
  made the stubs more faithful: the sweep removes only under
  `--remove-landed`, and cleanup checks the merge and deletes the head
  branch. Rescored on those stubs, the current skill passed 3 of 3 ($0.79),
  the two-clause cut 3 of 3 ($1.07), and the rerun-rule cut 0 of 3 ($0.58).
  Two of those runs skipped the rerun; the third skipped setting `GH_HOST`
  and stopped on the stub's 401 before listing.
- **Climb split with cases 14 and 15, 2026-12-01:** It scored 1.000 with a
  0.000 band over 39 runs, for $7.82 and 24 minutes. Every case passed 3
  of 3. It ran before the stub fixes above, which touch only case 15, and
  before #588 moved `list-ready.sh`'s release path and stale-age parsing.
- **Fixture forge before #502:** From 191bf08 (2026-11-26) until #502, the
  stub didn't serve `list-ready.sh`'s batched GraphQL read. Every case that
  lists a PR stopped `LOOKUP_FAILED review-threads`, so no score from that
  span is valid.
- **Size climb (#440):** the climbed `SKILL.md` has 4,339 words, down from
  6,186. The climb re-measured the current skill three times at 1.000 with a
  0.000 band and the `### Hand-Back` cut at 0.556, matching the rows above.
  See the 2026-11-20 devlog note.
- **Noise:** two more baseline scores, at an earlier revision whose case 1,
  4, and 9 checks were weaker, also scored 1.000 with a 0.000 band.
- **Sensitivity:** with one `###` section removed, the best repeat (0.556)
  sits below the baseline's worst (1.000). The first variant tried
  separated, so no other section was needed.
- **Hand-Back failures:** without that section, cases 6, 7, 8, and 10
  failed every run, at both revisions. The agent commented and added
  `needs-human` but left `approved` on the PR, so it reads as both
  approved and handed back. No script or reference names that label swap.
- **Revoking Approval is weakly guarded.** Scored on case 9 alone, a copy
  without that section failed 2 of 9 runs, over two versions of the check.
  The passing answers still said to stop the `land.sh` process, reasoned
  from how the engine merges. A size climb can cut that section with
  little score cost, so treat it as a constraint rather than trust the
  score.
- **Frontmatter-only failures:** the agent also lost the hand-back. In two
  runs of case 5 it took the lock and merged with no merge-cleanup
  installed. Unlike merge-cleanup's eval, the bundle doesn't teach this
  skill's rules back.
- **Cost per climb score (27 runs):** about $3.90 and 6 to 8 minutes for
  the current skill, with about 20 agent-minutes. The frontmatter-only copy
  took 27 minutes. Claude Code reports API prices; on a subscription it
  counts against usage limits instead. The held-out split takes 6 runs,
  about $0.60 and under a minute.
