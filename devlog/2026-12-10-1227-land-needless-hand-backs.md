# The Lander Hands Back Only What Needs the Owner

One day's landing batches on another project made 14 hand-backs across 12
PRs, and 8 of them needed only re-approval. The rest were real: a design
conflict, CI broken by a runner image, and three rework calls. The owner asked
for the eight to stop.

| Stop                  | Hand-backs | Cause                                                                                                                         |
| --------------------- | ---------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `oid-mismatch`        | 6          | Each worktree held its branch from before a rebase pushed elsewhere; the session's permission check refused the lander's move |
| `merge-refused`       | 1          | GitHub answered `gh pr merge` with "Something went wrong"                                                                     |
| `LOOKUP_FAILED` (401) | 1          | A passing 401 ended the batch, which dropped the run's push record, so filter 4 then excluded the PR                          |

One PR bounced twice on the stale branch. The first stop came from `prepare`,
which `references/prepare-next.md` already says is never a reason to hand back.
The hand-back fixer then found the branch current in its own checkout, where the
named worktree didn't exist, and re-added the label. Ten minutes later the
lander's `check` stopped again on the same stale copy in that worktree. With
`check --head` moving the branch where the lander runs, neither bounce needs the
owner.

## Decisions

- **Chose moving the branch inside the engine over leaving the move to the
  agent.** The skill already told the agent to move a stale branch, and the
  host refused the command. `land.sh` is the command the batch is already
  allowed to run, and a script applies the same safety checks every time.
- **Chose a content proof over requiring a fast-forward.** A branch rebased
  elsewhere is never an ancestor of the new head, so a fast-forward rule
  would refuse exactly the case that happened. Instead, `git merge-tree
--write-tree` merges the local tip into the pinned head, and the move
  happens only when that merge is clean and leaves the pinned head's tree
  unchanged. A rebase that resolved a conflict, or a local merge that holds a
  resolution, then refuses, which is the safe side.
- **Moved only to `--head`, the pinned head, never to the forge head alone.**
  The forge head and the fetched branch must both equal it, so a third
  party's push still stops `oid-mismatch` with nothing moved. `check` without
  `--head` behaves as before.
- **Chose an allow-list of server errors for the merge retry over a list of
  refusals.** The merge is a write. A refusal misread as a blip could merge
  what a person should see first, while a blip misread as a refusal costs one
  hand-back. Before each retry the engine reads the PR's state, so a merge
  the error hid isn't merged again, and under `land` it rereads the base tip.
- **Chose ending the batch over handing back after three server errors.** A
  failing forge holds up every PR alike, as a runner outage does (see the
  2026-12-09 note), so the PR keeps its approval.
- **Chose one rerun after `gh auth status` passes for a 401 over retrying 401
  in the engine.** `gh_read` treats 401 as permanent, which is right for a
  revoked token. The agent can tell a token that recovered from one that
  didn't, at no cost to the engine's contract.
- **Kept the filter 4 hand-back for a head no record covers.** A lander that
  died after its push leaves a head nobody can vouch for, and only the owner
  can approve it again. Not ending the batch on a passing 401 removes the case
  seen here without weakening that rule.

## Refute-First Findings

A same-provider fresh-context subagent reviewed the first draft with a
refute-first brief. No reviewer from another provider was used.

- **Confirmed and fixed: `git cherry` could drop a local commit.** A patch-id
  ignores whitespace inside a line, so a local `say("hello world")` matched a
  pinned `say("helloworld")`, and check moved the branch past it. The content
  proof above replaced `git cherry`, and a test pins the case.
- **Confirmed and fixed: a retry refused because the first merge completed
  was handed back.** After an earlier server error, a refusal now rereads
  the PR's state, and MERGED goes to the poll.
- **Confirmed and fixed: the skill's hand-back rules contradicted each
  other.** The rules now hand back for the PR's own worktree and for
  commits nobody approved. Authentication and network merge errors end the
  batch, and the allow-list gained connection and DNS failures.
- **Confirmed, allowed by decision: a worktree paused mid-rebase of the head
  branch is detached, so the worktree scan misses it.** Moving the branch
  then makes that rebase's `--continue` fail on the ref lock, and no commit
  is lost. `land_rebase` already has the same gap, so one follow-up issue
  covers both.

## Revisit When

Revisit when a batch still hands back a PR that needs only re-approval, or
when GitHub's merge errors change wording so the allow-list misses a server
error.
