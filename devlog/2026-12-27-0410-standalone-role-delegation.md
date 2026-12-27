# Standalone Roles Can Be Delegated

The owner's issue #733 asked for landing and cleanup to honor opt-in
repository assignments, so a daemon can take a role while the standalone
skills keep the rest. Planning fixed the record shapes in the issue body. This
note keeps the reasons and what the refute-first pass found.

## Decisions

- **Chose a file, `.landing-delegation`, over bullets in `AGENTS.md`.** A
  daemon and four Bash scripts have to agree on every byte. The landing
  record's Markdown reader is long because prose can be read more than one
  way. A line format has one reading, and a missing file is a clear default.
  The landing record and its reader stay as they were.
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
- **`tracker-reconcile.sh` reads the record through the forge.** It uses no
  checkout, so a record read from a local ref could be stale.

- **`land.sh` rereads the record just before it reads the base's tip again,**
  not just before the merge call. The base-moved guard needs the smallest
  window, and a new record on the base moves that tip too.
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
- **Confirmed and fixed:** The last ownership read reused the default branch's
  name from the start of the run, so a renamed or switched default could hide a
  new record.
- **Confirmed and fixed:** `list-ready.sh --status` showed an empty backlog
  when the pending file couldn't be read.
- **Confirmed and fixed:** `list-ready.sh` read the record before its scan and
  took the lock after it, so a role delegated during the scan still gave this
  run the lock.
- **Confirmed and fixed:** The transfer reader took a line with no separator as
  its own value, so a bare `to` passed for a delegate named `to`.
- **Allowed by decision:** A remote passes when it serves the same owner and
  name on any host, since remotes here use SSH host aliases. The landing
  record already trusts that remote for the label names and the permission
  floor, so the delegation record adds no new trust.
- **Disproved by the issue:** The claim that `--remove` must refuse too. The
  reference's wording said more than the issue does, and now names the
  exception.
- **Declined as unreachable:** A tag named `origin/main` could stand in for the
  sweep's base. The sweep's merge proof already rests on that name, and nothing
  creates such a tag.
- **Declined as unreachable:** Taking search permission off
  `.git/land-approved-prs/` hides the pending file. The script makes that
  directory itself, in the user's own clone.

## Limits

- `land.sh` can't make its last read and the merge one step, and
  `reapprove.sh` can't make its last read and the label edit one step. The
  drain step closes both windows.
- `worktree-sweep.sh --remove-landed` never fetches. It reads the record at the
  base it was given, so its caller fetches first.

Revisit when a delegate can't push refs under `refs/land/transfer/`: the
transfer record then needs another carrier.
