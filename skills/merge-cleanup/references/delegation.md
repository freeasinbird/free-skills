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

The delegation record is a file named `.landing-delegation` at the repository
root. Scripts read it at the default branch's freshly fetched tip, never from
the working tree, so a branch can't change it before it lands.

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
- **Absent file:** both roles are `standalone`.
- **Anything else:** `STOP bad-delegation`. That covers an unknown format,
  key, or role, a repeated or missing line, a NUL byte, and a symlink.
- **Failed read:** `LOOKUP_FAILED delegation`, never treated as absent.

Only the owner changes a role. An agent proposes that change in a PR only
when the owner asks for it.

| Role delegated | What the standalone skills refuse                             |
| -------------- | ------------------------------------------------------------- |
| `landing`      | Listing, taking the lock, pushing, merging, and handing back  |
| `cleanup`      | Branch and worktree cleanup, retargeting, and tracker updates |

The worktree cleanup it refuses is the part that follows a merge, including
`worktree-sweep.sh --remove-landed`. A sweep the owner asks for by hand, with
`--remove`, still runs: it's the owner's own act on this machine.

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
  before the PR can be pushed again or re-approved here.
- **Cleanup backlog:** `role: cleanup` with `to: <delegate name>` says the
  delegate took over the cleanup of that merged PR.
- **Current:** the commit's tree is empty, each of the six fields appears once
  and fits, `generation`
  equals the delegation record's, and `head` is the PR's live head. For
  cleanup, the PR must also read as merged. Anything else is stale.

Only the delegate writes and deletes these refs. Never create, edit, or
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

Finish each step before the next. The owner decides when to merge the record.

1. **Update every install** of the three skills on every machine that lands or
   cleans up. Run §check with each merge-cleanup install, and
   `list-ready.sh --status` with each land-approved-prs install. Remove an
   install that can't be updated, or take away its write access.
2. **Drain standalone work.** Start no new batch or repair, and let each
   running one end. In every checkout that has landed PRs,
   `list-ready.sh --status` must show `"lock":"absent"` and an empty
   `cleanup_pending`. Finish a pending PR with merge-cleanup, then
   `list-ready.sh --cleaned`.
3. **Merge the record** into the default branch through a PR, with the new
   roles and a raised `generation`.
4. **Confirm it** with §check, and only then start the delegate.

An old land-approved-prs install stops at another holder's `refs/land/lock`,
so a delegate that holds the lock while it lands also stops one that was
missed. Nothing stops an old merge-cleanup install, which is why step 1 comes
first.

A batch that was still running when the record landed stops
`landing-delegated`. Any merge it hadn't cleaned up stays in
`cleanup_pending`. While cleanup is standalone, finish it as step 2 says.
While cleanup is delegated, `list-ready.sh --transferred <n>` drops the entry
once the delegate has written that PR's transfer record.

## §rollback

1. **Stop the delegate.** Let its current landing, cleanup, or repair end, and
   have it release `refs/land/lock` if it holds it.
2. **Merge a record** with the role back at `standalone` and a higher
   `generation`. Keep the file: the higher number makes every older transfer
   record stale.
3. **Confirm it** with §check. Standalone work can start again, and
   merge-cleanup with `list-ready.sh --cleaned` finishes what is still
   pending.

## §windows

Two checks can't be made in one step with the write they guard:

- **Merge:** the record can change between `land.sh`'s last read and the
  merge. For a PR into the default branch, `land` also reads the branch's tip
  after that and refuses a moved one, so only the last forge calls remain.
- **Re-approval:** the delegate can take a repair slot back between
  `reapprove.sh`'s last read and its label edit.

Each window lasts a few forge calls at most. Draining first, in both
§cutover and §rollback, is what closes them.
