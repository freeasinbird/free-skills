# Standalone Roles Can Be Delegated

The owner's issue #733 asked for landing and cleanup to honor opt-in
repository assignments, so a daemon can take a role while the standalone
skills keep the rest. The owner chose to change assignments without a PR.
This note keeps the reasons and what the refute-first pass found.

## Decisions

- **Chose a remote blob ref over a committed file.** Switching roles is an
  operational change. The owner can move `refs/land/delegation` with a lease
  without editing project policy or asking a stopped lander to merge its own
  replacement. A blob needs no commit and preserves the record bytes. Every
  writer to that namespace must be trusted because branch review rules may
  leave custom refs unprotected.
- **Require an explicit return.** A missing heartbeat cannot prove the old
  writer has stopped. Rollback raises the generation and keeps the ref.
  Only a confirmed absence defaults to both roles standalone.
- **Chose a ref per PR over a comment or a label for the transfer record.** A
  ref names one PR and one head, it can be deleted, and only an account with
  push access can write it. A comment outlives what it says, and a label says
  nothing about the head.
- **Only the delegate writes a transfer record.** A standalone session that
  could write one could release a slot to itself. The skills have no command
  for it, and their prompts say not to.
- **The generation ends old transfers.** Raising it on every role change makes
  each earlier transfer record stale without having to find and delete it.
- **The reader lives in merge-cleanup.** That skill reaches no sibling, and
  both other skills already sit beside it or now will. A missing reader fails
  the run: read as "no delegation," it would let an incomplete install write.
- **An old install can't be fenced by script.** Another holder's
  `refs/land/lock` stops an old lander. Nothing stops an old merge-cleanup, so
  the cutover procedure updates every install first and gives the check that
  proves it.
- **Use the base repository's forge for every ownership read.** A mirror
  can have the latest default branch and still omit custom refs. Resolve
  both assignments and transfers on the forge. A Git remote can supply the
  transfer commit only by its verified object ID.
- **Read the assignment before the final base check.** The branch and ref can
  change independently. Keep the base check close to the merge and require a
  drained handover for role changes.
- **A sweep the owner asks for stays allowed.** The issue names only
  `worktree-sweep.sh --remove-landed`. A hand-run `--remove` is the owner's own
  act on their machine.

## Refute-First Findings

A Codex model (gpt-6.3-astra, high effort) reviewed the five commits twice
before the first push. The second round confirmed no blocker.

- **Confirmed and fixed:** The transfer reader accepted a commit with a
  nonempty tree or a NUL byte in a value.
- **Confirmed and fixed:** The landing prompt let an agent push a hand-made
  rework without rereading who owns landing.
- **Confirmed and fixed:** A default branch switch could hide a new
  assignment. Reading the remote ref makes ownership independent of the base.
- **Confirmed and fixed:** `list-ready.sh --status` showed an empty backlog
  when the pending file couldn't be read.
- **Confirmed and fixed:** `list-ready.sh` read the record before its scan and
  took the lock after it, so a role delegated during the scan still gave this
  run the lock.
- **Confirmed and fixed:** The transfer reader took a line with no separator as
  its own value, so a bare `to` passed for a delegate named `to`.
- **Disproved by the issue:** The claim that `--remove` must refuse too. The
  reference's wording said more than the issue does, and now names the
  exception.
- **Declined as unreachable:** A tag named `origin/main` could stand in for the
  sweep's base. The sweep's merge proof already rests on that name, and nothing
  creates such a tag.
- **Declined as unreachable:** Taking search permission off
  `.git/land-approved-prs/` hides the pending file. The script makes that
  directory itself, in the user's own clone.

### Remote Ref Review

Claude Opus 5.6 reviewed the ref change in three rounds. The final review
found no blocker. The landing suite then exposed a second mock forge in
its cleanup handoff case. It now serves the same ref lookup as the first.

- **Confirmed and fixed.** An implicit sweep base could point to a fork
  without the upstream assignment. Require the caller to name the repository
  or its remote-tracking base. The landing batch already passes both.
- **Confirmed and fixed.** The forge matches prefixes. Select the exact ref
  so another PR's transfer cannot count for this one.
- **Confirmed and fixed.** The readiness test still expected a branch lookup
  during local completion. It now checks the ownership read directly.
- **Confirmed and fixed.** An up-to-date mirror without the assignment could
  allow a write. All readers now query the forge. Even an inferred upstream
  must answer the ownership check before a sweep can remove anything.
- **Checked.** Local Git replacements cannot substitute assignment bytes.
  The forge supplies those bytes and the transfer reader disables local
  replacements when inspecting a commit.

## Limits

- `land.sh` can't make its last read and the merge one step, and
  `reapprove.sh` can't make its last read and the label edit one step. The
  drain step closes both windows.
- `worktree-sweep.sh --remove-landed` trusts the caller to name the
  upstream forge. When a remote points to a fork, pass the upstream
  repository with `--repo`. The caller still fetches the base for merge
  and disposables checks.

Revisit if the host cannot publish or expose blob refs and transfer refs to
all readers.
