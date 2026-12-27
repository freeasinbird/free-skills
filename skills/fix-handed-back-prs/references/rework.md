# Reworking One PR

Read the section for each step before you do it. Each section covers one PR.

## §worktree

Work where the branch already lives. First run the list again with `--pr`, since
time has passed since triage, and read that PR's entry. When its `head_oid`
isn't the one you triaged, triage it again before you touch anything. When it's
now under `left_out`, report it and stop. When its `repair_slot` is `missing` or
`stale`, the PR is Not here: report it and stop.

Stop this PR, and report the path and the reason, when:

- **`worktree.dirty` is `true`.** Someone's uncommitted work is there. Never
  stash, commit, or discard it.
- **`worktree.locked` is `true`, or `worktree.paused` isn't `null`.** Another
  session holds it, or left an operation unfinished.
- **`worktree.missing` is `true`.** Git lists a directory that isn't there, so
  you can't see what it held. Don't prune or recreate it.
- **`local_tip_seen` is `false`.** The local branch holds commits that the forge
  has never seen.
- **A running session uses the worktree,** as far as the platform's own list of
  sessions or threads can show. A finished session's worktree is free.

The commits this run made are no reason to stop. When the tip is the one you
recorded as the PR paused, use that worktree as it is, and skip the rest of this
section.

Otherwise choose the place:

- **A clean worktree:** Use it. When its tip isn't `head_oid`, fetch `head_oid`
  and move the branch, with a checkout that refuses to overwrite ignored files:

  ```sh
  git checkout --no-overwrite-ignore -B <head-branch> <head_oid>
  ```

  A refusal stops this PR: report the paths it names.

- **A local branch with no worktree:** Add a worktree for it outside the primary
  checkout, then move it the same way. Never check the branch out in the
  primary checkout.
- **No local branch:** Fetch the head branch, and add a worktree with a new
  local branch of the same name at `head_oid`.

Name each worktree you create in the report. Before you go on, confirm that
`git rev-parse --show-toplevel` prints the worktree's path and that
`git rev-parse HEAD` prints `head_oid`.

## §rebase

1. **Fetch the default branch.** When its tip moved since triage, read what
   landed in between first, since it can change the class.
2. **Check that no ignored file is in the way,** because a rebase overwrites one
   silently, even for a path that only a commit in the middle touches. Run this
   in Bash, so that Git itself checks out each commit and refuses to overwrite:

   ```sh
   (set -e
    commits=$(git rev-list --reverse <tip>..HEAD)
    for c in <tip> $commits; do
      git checkout -q --no-overwrite-ignore --detach "$c"
    done)
   ```

   Then return with `git checkout --no-overwrite-ignore <head-branch>`, even
   after a refusal. When either command fails, stop this PR and report what Git printed.

3. **Rebase onto that tip:** `git rebase --no-update-refs <tip>`. Git before
   2.38 lacks that flag and moves no other branch. Never merge the base into the
   branch. Keep a note of the old head for the range-diff.
4. **Resolve conflicts from both sides' intent.** Read the landed change that
   conflicts. A conflict with more than one defensible resolution is a decision:
   run `git rebase --abort`, and ask.
5. **Fold each fix into the commit that owns it.** Add no "address hand-back"
   commit. Every commit keeps one concern and stays green.
6. **Update the decision note** when the project's rules call for one, and fold
   that in too.
7. **Review what the rules call for.** When the project requires a refute-first
   or pre-push review for this kind of change, run it before the push. Where
   the platform supports delegation and the session permits it, a fresh-context
   reviewer gets the diff and the intended outcome, and nothing else. Otherwise
   use the project's fallback, such as an external or human reviewer. When the
   required review can't happen, the PR isn't ready: report that. A fix made
   after the review gets one too.

A PR that stops here, for a question or a review, keeps its local commits. First
finish or abort the rebase, and leave no uncommitted change. Record the worktree's path and tip in the session's workspace and the report, so
this run can go on from them.

## §verify

1. **Run the touched packages' checks,** then the project's full check, on the
   exact commit you'll push.
2. **For a failure outside the PR's paths,** find out whose it is before you
   call it the PR's. Run the same check on the default-branch tip, in a scratch
   worktree you add at that commit. The same failure there is environmental. No
   failure there means it may be the PR's: run that test alone on the PR's
   commit. A test that then passes is a flake. One that still fails is the PR's.
   Remove your scratch worktree afterwards.
3. **For a failure inside the PR's paths,** fix it, or report the PR as not
   ready. An environmental label needs the default-branch run to show it.
4. **Run the project's merge-result audit** when it has one.
5. **After a rebase that conflicted, read the range-diff:**
   `git range-diff <tip-before>..<old-head> <tip>..HEAD`, where `<tip-before>` is
   the merge base that the old head had. Each difference should be one you meant.

Never skip, delete, or loosen a check to get a green run.

## §push

Run the list again with `--pr`. When the PR is under `left_out`, or its
`handed_back_at` isn't the one you triaged, stop this PR and report it: the
owner may have re-approved it, and a push would void that approval.

Push only when that entry's `repair_slot` is `null` or `released` and its
`head_oid` is the head you're about to lease on. While landing is delegated, the
release covers one head, so your push ends it, and a later push needs the
delegate to release the new head first. When the slot isn't released, stop this
PR and report it, with the commits kept locally.

Push the verified commit with a lease on the head that triage read. For a later
push in this run, use the head this run last pushed:

```sh
git push --force-with-lease=<head-branch>:<expected-head> <remote> HEAD:refs/heads/<head-branch>
```

A `stale info` refusal means the head isn't the one you expect, so someone else
pushed. Stop this PR as Not here, and never retry with a newer value. After any
other failure, read the forge's head before you act.

## §record

1. **Update the PR body from the live body.** Read it, change the sections the
   rework made untrue, and keep everything else, including any hidden marker
   line. Keep the project's template and rules.
2. **Record the checks** in its Verification section: what ran and what it
   showed. Record an environmental failure or a flake as checked, with the
   default-branch commit and result, not as a PR failure.
3. **Add one short comment** that says what the hand-back said, what is true
   now, and what changed. For a no-change PR, say that nothing did, and why
   nothing had to. Sign it as the project requires of agents.
4. **After a later push,** update the body and edit that comment. Add no second
   one.
5. **Resolve nothing silently.** When the rework answers a review thread, reply
   there with the final commit.

Only a PR that this run pushed, or a no-change PR, gets a comment or a body
edit.
