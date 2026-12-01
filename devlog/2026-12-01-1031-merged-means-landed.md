# Merged Means Landed or a Writer's Close

A prerequisite counts as merged only when its pull request merged, or its issue
was closed as completed by a pull request merged in the issue's repository or
by an account that can write to that repository. `tracker-refresh.sh`,
sprint's recheck, standup's survey, and `plan-and-handle`'s blocker check now
all read it this way. Contract: #565.

## Decisions

- **Chose the close event over the issue's state reason.** Before this, any
  close as completed counted as merged. An issue's own author can close it
  that way with nothing landed, and a sprint would then start the units that
  wait on it. The forge's last close event names both the `closer` (a merged
  pull request, when one closed it) and the `actor`, so the test reads who
  closed the issue, not who opened it.
- **Chose `admin` or `write` on the issue's own repository** as a writer, read
  from the permission endpoint's legacy `.permission` field. Standup and
  `plan-and-handle` already gate on that field, and it maps `maintain` to
  `write`. A cross-repository unit is checked against its own repository, not
  the tracker's.
- **Chose to trust a merged closer only from the issue's own repository.** A
  pull request merged elsewhere can close an issue here, and whoever merged it
  needs no standing here. Such a close counts only when its actor can write
  here.
- **Chose to fail closed on an unreadable closer.** A bot, a deleted account,
  or a missing close event counts as closed unmerged, so the units behind it
  wait on the owner, as for a close as not planned. Rejected: trusting the
  state reason when the closer is unknown, which reopens the gap.
- **Kept a failed read as a lookup failure** (exit 4), with the script's usual
  retry. A read that failed says nothing about the close, so reading it as
  unmerged would hide a forge problem behind an ordinary wait.
- **Read the close event only for a close as completed.** Other states already
  decide alone, so a close as not planned or an open issue costs no extra
  read. Each issue's close and each closer's permission is read once per run.
- **Chose to read a push-access refusal as no writer,** not as a failed read.
  GitHub shows a collaborator's permission only to an account with push
  access, and answers anyone else with a 403. That 403 is an answer: the
  closer can't be shown to write here, so the close counts as unmerged, as
  the contract's "a close whose closer can't be read" says. Rejected: exit 4,
  which would stop every refresh of a tracker with a cross-repository unit
  the runner can't push to. Every other 403 stays a lookup failure.

## Evidence

- On 2026-12-01 the close-event query on this repository's #557 returned a
  `User` actor and a merged `PullRequest` closer.
- The permission endpoint answers `read` for a non-collaborator on a public
  repository and 404 for a login that doesn't exist. A 404 stays a lookup
  failure.
- Without push access, the same endpoint on cli/cli answered 403 "Must have
  push access to view collaborator permission."
- The endpoint answers `read` for `ghost`, the account GitHub shows for a
  deleted user, so a deleted closer counts as unmerged whether the close
  event shows a null actor or `ghost`.

## Review Findings (Refute-First)

Two fresh-context reviewers tried to prove the change wrong before commit.

- **Confirmed and fixed:** the push-access 403 above stopped the whole
  refresh. Enterprise Managed Users logins, which carry an underscore, were
  never sent for a permission read. An issue read first as a prerequisite and
  then as a unit had its close read twice. A pull request merged in another
  repository counted as a merge here.
- **Allowed by decision:** the permission is read as it stands now, not as it
  stood at the close. A closer who later loses write turns a ticked unit into
  one left ticked but not merged, and its dependents wait. A token that can't
  read permissions at all, such as a GitHub App's, gets another 403 and a
  lookup failure. Both fail closed.

Revisit when the forge reports a user closer the permission endpoint can't
answer, when a refresh must run under a token that can't read permissions, or
when a project wants automation closes, such as a project board's, to count as
merges.
