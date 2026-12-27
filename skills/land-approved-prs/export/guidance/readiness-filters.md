1. **Open and not a draft.**
2. **Targets the default branch.** A stacked PR becomes eligible when its
   parent merges and the forge retargets it.
3. **Approved per the record and not handed back.** A collaborator at or
   above the Approver permission added the latest approval label event, and
   the PR lacks the hand-back label.
4. **The head is the approved one, or the caller pushed it.** The approved
   head is reconstructed from push evidence, never from comments. A head the
   caller pushed counts only for its PR.
5. **No unresolved review threads.**
6. **The recorded reviewer's round is complete on the current head,** when
   the record names a reviewer.
7. **Not a fork head.**

An excluded PR needs no action from you, with one exception: a filter 4
exclusion won't clear on its own, so hand that PR back.

CI is deliberately not a filter: it's checked on the exact commit that will
merge.
