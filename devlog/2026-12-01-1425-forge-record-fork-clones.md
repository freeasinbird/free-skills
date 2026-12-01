# Forge Records in Fork-Only Clones

Issue #283 makes agent-setup's forge-record audit look up whether a remote
is a fork. When the clone's only remote is a fork, the fork's parent is the
base repository. This closes the gap that
`devlog/2026-10-02-1018-forge-record-clone-independent.md` deferred under its
Refute-First Findings. It's on the mandatory-note list: downstream projects
inherit the audit, and the audit now trusts the `parent` field `gh` returns.

## Decisions

- **Chose the fork's immediate parent as the base repository.** A clone
  cloned from a fork has no remote naming the base, so the remote alone can't
  settle it. `gh repo view <host>/<owner>/<name> --json isFork,parent` can.
  Rejected: walking the fork chain to its root, since a fork of a fork
  usually lands its PRs in the immediate parent.
- **A record naming the fork itself agrees.** A project can be a fork with
  its own record, so the audit reports that the remote is a fork of the
  parent and lets the owner check. Rejected: correcting the record to the
  parent, which would break that project. The owner can veto this default.
- **Unreadable fork status offers no correction.** When the fork check
  fails and the record's slug differs from the remote's, the remote may be a
  fork, so the record is reported as unverified in this clone. Rejected:
  falling back to the remote's slug, which is the offer #283 reports.
- **Scoped the fork check to one-remote clones on a forge `gh` serves.**
  With several remotes, the audit still identifies the base remote by role.
  Rejected: running the check on every remote, which let a contributor's
  fork record pass when an `upstream` remote names the base, gave a fork of
  a fork two candidate bases, and blocked corrections on GitLab.
- **Never offer a record naming the fork, even to a project that is itself
  a fork.** Criterion 2 requires it. Such a project with no record is offered
  its parent's slug and has to correct the offer by hand. A record it
  already has still agrees.
- **Treat the parent as data.** The audit accepts a parent `owner.login` and
  `name` made only of letters, digits, `.`, `_`, and `-`, and otherwise treats
  fork status as unreadable.
- **The owner widened the reproduce gate.** The first baseline found cases 71
  and 72 already passing 3 of 3: the model checked fork status without being
  told. Case 73 failed 3 of 3, because the old text corrected a record naming
  the fork itself. The owner chose to count cases 73 and 74 as reproduction.

## Refute-First Findings

Two rounds of a fresh-context reviewer tried to prove the change wrong
before push; the second found no blocker.

- **Confirmed and fixed:** the fork rules first applied to any remote that
  is a fork, which validated a fork record in a clone with an `upstream`
  remote and gave a fork of a fork two bases. A failed check on a forge
  `gh` doesn't serve blocked stale-record corrections. Unreadable fork
  status still allowed an offer to remove the record. Case 71 never checked
  that the run looked up fork status, and case 72 never checked the Host.
- **Found by a post-fix run:** case 73 passed 2 of 3 because one run showed
  a conditional correction to the parent. The text now says to show none,
  not even a conditional one, instead of loosening the grader.
- **Allowed by the contract:** a one-remote clone where `gh` can't run at
  all now reports a differing record as unverified instead of offering a
  correction. Without fork status, a stale record and a fork clone look the
  same, and criterion 4 picks no correction.
- **Deferred:** a clone with several remotes, none naming the base, is
  #581. The graders' known false passes and failures, such as a
  `gh label create --repo` command counting as an offer, are #582.

## Revisit When

- `gh` stops returning `parent` from `repo view`, or the audit gains a forge
  `gh` doesn't serve.
- A project reports that its PRs land somewhere other than the fork's
  immediate parent.
