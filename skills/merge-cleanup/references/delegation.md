# Delegated Landing and Cleanup

A repository's owner can assign landing, cleanup, or both to a delegate, such
as a daemon. The standalone skills then refuse that role's work and keep the
rest. With no delegation record, nothing changes.

This contract covers merge-cleanup, land-approved-prs, and
fix-handed-back-prs. They only read these records; they never write one.

## Contents

- [Record](#record)
- [Transfer](#transfer)
- [Check](#check)
- [Cutover](#cutover)
- [Rollback](#rollback)
- [Windows](#windows)

## §record

The base repository's `refs/land/delegation` points directly to a Git blob
containing the assignment. Readers query the base repository on the forge
each time and read the exact blob it names. A mirror can have a current
default branch and still lack the ref. No branch, commit, or working tree
changes.
For example, this record gives Freeside landing and leaves cleanup local.

```text
format 1
generation 3
landing delegated freeside
cleanup standalone
```

- **Lines:** exactly one each of `format`, `generation`, `landing`, and
  `cleanup`, in any order. Blank lines and lines starting with `#` are
  allowed. No line has a leading or trailing space or a carriage return.
- **Roles:** `standalone`, or `delegated <name>`. A name uses lowercase
  letters, digits, and hyphens.
- **Generation:** a positive whole number of at most 15 digits, with no
  leading zero. The owner raises it with every change to either role.
- **Confirmed absent ref:** both roles default to `standalone`.
- **Anything else:** `STOP bad-delegation`. That covers an unknown format,
  key, or role, a repeated or missing line, a NUL byte, and a ref pointing at
  anything except a blob.
- **Failed read:** `LOOKUP_FAILED delegation`, never treated as absent.

The owner or the service they authorize publishes the assignment. The skills
only read it. Stopping or losing contact with the service leaves the assignment
in force. Pause, drain, and explicitly return the role before working locally.

A custom ref has different permissions from a protected branch. Use delegation
only where you trust everyone who can replace or delete the ref. The record
tells standalone tools when to stand down. It grants no authority to a service
and cannot exclude a second installation on its own.

| Role delegated | What the standalone skills refuse                             |
| -------------- | ------------------------------------------------------------- |
| `landing`      | Listing, taking the lock, pushing, merging, and handing back  |
| `cleanup`      | Branch and worktree cleanup, retargeting, and tracker updates |

The worktree cleanup it refuses is the part that follows a merge, including
`worktree-sweep.sh --remove-landed`. Pass the base repository with `--repo`
or name a remote-tracking branch whose URL identifies the upstream forge
with `--base`. An implicit
`origin` could be a fork that lacks the upstream assignment. A sweep the owner
asks for by hand with `--remove` still runs.

A delegated landing also holds each handed-back PR's repair until the
delegate releases it, as §transfer describes.

## §transfer

A transfer record is a ref on the repository's remote,
`refs/land/transfer/<role>/<pr>`. It points at a commit with an empty tree
and this message:

```text
land transfer

format: 1
role: landing
pr: 412
head: <40-hex head>
generation: 3
to: standalone
```

- **Repair slot:** `role: landing` with `to: standalone` says the delegate
  released its repair slot for that PR at that head. The delegate deletes the
  ref when it takes the PR back, so a record that is present means "released
  now." A repair push changes the head, so the delegate releases the new head
  before the PR can be pushed again or re-approved here. While the fixer
  holds the PR, the delegate keeps its own repairs paused. It verifies the
  successor before renewing the release. If it cannot verify the change, both
  sides hold for the owner.
- **Cleanup backlog:** `role: cleanup` with `to: <delegate name>` says the
  delegate took over the cleanup of that merged PR.
- **Current:** the commit's tree is empty, each of the six fields appears once
  and fits, `generation`
  equals the delegation record's, and `head` is the PR's live head. For
  cleanup, the PR must also read as merged. Anything else is stale.

Readers resolve the transfer ref on the same forge and fetch that exact
commit by object ID from the remote. Only the delegate writes and deletes
these refs. Never create, edit, or
delete one to get past a stop.

## §check

This command shows the owner who has each role, from the forge, without a
checkout:

```sh
<skill-dir>/delegation-status.sh --repo <host/owner/name>
```

It prints one line for people, then `OK delegation` with `delegation_format`,
`generation`, `landing`, and `cleanup`.

The minimum version is `"delegation_format":1`. An install predates delegation
when it lacks this script, or when its `list-ready.sh` rejects `--status`. It
ignores the record.

## §cutover

Finish each step before the next. The owner decides when to switch roles.
The generation covers both roles. Even a change to cleanup alone invalidates
outstanding repair releases. Drain any existing delegate too, then recheck and
renew any transfers still needed under the new generation before resuming.

1. **Update every install** of the three skills on every machine that lands or
   cleans up. Run §check with each merge-cleanup install, and
   `list-ready.sh --status` with each land-approved-prs install. Remove an
   install that can't be updated, or take away its write access.
2. **Drain standalone work.** Start no new batch or repair, and let each
   running one end. In every checkout that has landed PRs,
   `list-ready.sh --status` must show `"lock":"absent"` and an empty
   `cleanup_pending`. Finish a pending PR with merge-cleanup, then
   `list-ready.sh --cleaned`.
3. **Publish the assignment.** Read the current object ID from the base
   remote with `git ls-remote --refs --exit-code <remote> refs/land/delegation`.
   Use only the exact ref name. Exit 2 with no output means absent. On any
   other failure, stop.
   Inspect the assignment at that ID and raise the generation when either
   role changes. Use 1 for the first assignment.
4. **Confirm both reads.** Repeat the Git lookup and verify the published
   object ID. Check the assignment on the forge with §check and
   `list-ready.sh --status`. If any read fails or disagrees, keep both
   writers stopped.

For step 3, the owner can publish with Git from a clone. Set `remote` to the
base remote, `expected` to the inspected object ID (empty only on first use),
and `generation` to the new number. This example assigns landing alone.
The lease refuses a concurrent change. If it fails, inspect ownership again.

```sh
ref=refs/land/delegation
oid=$(printf 'format 1\ngeneration %s\nlanding delegated freeside\ncleanup standalone\n' \
  "$generation" | git hash-object -w --stdin) &&
  git push --force-with-lease="${ref}:${expected}" "$remote" "${oid}:${ref}"
```

An old land-approved-prs install stops at another holder's `refs/land/lock`,
so a delegate that holds the lock while it lands also stops one that was
missed. Nothing stops an old merge-cleanup install, which is why step 1 comes
first.

A batch still running when landing passes to the delegate stops with
`landing-delegated`. Any merge it hadn't cleaned up stays in
`cleanup_pending`. While cleanup is standalone, finish it as step 2 says.
While cleanup is delegated, `list-ready.sh --transferred <n>` drops the entry
once the delegate has written that PR's transfer record.

## §rollback

1. **Stop the delegate.** Let its current landing, cleanup, or repair end, and
   have it release `refs/land/lock` if it holds it.
2. **Update the same ref** with the role back at `standalone` and a higher
   `generation`, using the lease in §cutover. Preserve the other role.
   Never delete the ref. The new generation invalidates old transfers even
   when both roles are standalone.
3. **Confirm both reads** as in §cutover. Standalone work can start again, and
   merge-cleanup with `list-ready.sh --cleaned` finishes what is still
   pending.

## §windows

Two checks can't be made in one step with the write they guard:

- **Merge:** the record can change between `land.sh`'s last read and the
  merge. The final base check cannot detect a role change because the ref
  moves independently of the branch.
- **Re-approval:** the delegate can take a repair slot back between
  `reapprove.sh`'s last read and its label edit.

Each window lasts a few forge calls at most. Draining first, in both
§cutover and §rollback, is what closes them.
