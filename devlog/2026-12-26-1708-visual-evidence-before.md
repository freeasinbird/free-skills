# Recover the Before Shot in a Detached Worktree

For #715, capture the problem before editing whenever possible. Once the
fix exists, build the PR's merge base in a fresh detached worktree. For a
standalone fix, use the pre-fix revision the task supplies. A missing shot
with a reason is more useful than a comparison against the wrong state.

## Safety Findings

- **Confirmed shared stash risk.** Both worktrees in a scratch version of
  visual-evidence case 1 saw the same stash. Another worker can change which
  entry is on top between a push and a pop.
- **Confirmed revision mismatch.** The release tip changed the list heading
  after the split. The first parent of the committed fix also differed from
  the merge base. Only the standalone case 3 explicitly identified that
  parent as the intended state.
- **Checked isolation.** Detached recovery preserved the original HEAD,
  reflog, index, files, and stash list with an applied patch and unrelated
  edits. A failed worktree creation left the existing target alone. Applying
  the same patch again failed, so the after shot uses the existing fix.
- **Confirmed ignored files can disappear.** Ordinary removal deleted
  ignored sample output. Keep screenshots and the recipe outside the
  temporary worktree so they survive cleanup.
- **Chose ordinary removal on every exit.** A failed capture still allowed
  clean removal. Git refused removal after a local edit. Report the retained
  path so the owner can inspect it. Forcing removal could lose that edit.
