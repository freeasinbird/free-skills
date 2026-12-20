# The Pool

Everything here is read-only. Save each list's reads in a new folder of their
own in the session's temporary workspace, which is `<workspace>` below. A
recheck saves its reads in another new folder, so it never overwrites the ones
that the list was made from.

## §gather

1. **Run standup's discovery and occupancy mode once** into a fresh folder in
   `<workspace>`:

   ```sh
   <skill-dir>/../standup/standup-survey.sh --repo <host/owner/name> \
     --workspace <workspace> --mode fixit
   ```

   Pass `--tracker <N>` or `--comment-tracker <N:ID>` for any tracker named by
   the owner or a project record, and optional `--default-branch <name>` if
   already known. This mode saves `issues.json` (with `reactionGroups`) and
   `prs.json`, takes one UTC `survey_at` time, runs content-based tracker
   discovery and author-permission checks (`survey.md` §trackers), checks
   local worktrees, and skips tracker refreshes, `worktree-sweep.sh`, report
   PRs, and default-branch health. It does not require `merge-cleanup`. If
   `<skill-dir>/../standup/standup-survey.sh` is missing or not executable,
   stop as a missing list requirement (`SKILL.md`, Requirements).

2. **Collect the tracked units** from the summary's `trackers` section (which
   applies the content, author-permission, comment-tracker, and malformed
   `tracker`-label rules in `<skill-dir>/../standup/references/survey.md`
   §trackers without running any tracker refresh). Tracked units come from
   verified trackers, unreadable trackers, and malformed `tracker`-labeled
   issues; rejected `not_surveyed` imitations track nothing. For any named
   comment tracker (`--comment-tracker <N:ID>`), read that comment's body from
   `detail.json` below, or via
   `gh api --hostname <host> repos/<owner>/<name>/issues/comments/<ID> --jq .body`
   when its host issue isn't in `detail.json`. Count every local issue under
   its `## Units` heading as tracked, and subtract those issues from
   `outside_issue_numbers`. Name any remaining tracker whose units still
   couldn't be read (such as a malformed `tracker`-labeled issue or comment
   tracker with no `## Units` heading) in the list.

3. **Find what's occupied** with the `§occupancy` section there, up to its
   ready set, which a fixit doesn't use, starting from the helper's
   `occupancy_prs`, `worktrees`, and `permissions`. Check every open issue
   that no tracker lists, and every issue, tracked or not, that §exclusive
   pairs with one. Every unit of a batch running in this session is occupied,
   whatever its plan's state. A source that can't be read or came back capped
   for an issue leaves that issue out as unverified. Its holder-standing step
   runs too: take a claim's author from the comment query below and batch any
   uncached claim authors or `exclusive-with` staters through
   `standup-survey.sh --mode permissions --login <user>`.

4. **In a fix pass, read the pool labels** (§selector), and the repository's
   labels with
   `gh label list --repo <host/owner/name> --limit 1000 --json name`.

Batch the comment reads. This one query returns each open issue's comments, and
the links and reactions that ranking needs:

```sh
gh api graphql --hostname <host> --paginate -f query='
  query($endCursor: String) {
    repository(owner: "<owner>", name: "<name>") {
      issues(states: OPEN, first: 25, after: $endCursor) {
        pageInfo { hasNextPage endCursor }
        nodes {
          number
          reactions { totalCount }
          comments(first: 50) {
            pageInfo { hasNextPage }
            nodes { author { login } createdAt body url }
          }
          timelineItems(first: 50, itemTypes: [CROSS_REFERENCED_EVENT,
              CONNECTED_EVENT, MARKED_AS_DUPLICATE_EVENT]) {
            pageInfo { hasNextPage }
            nodes {
              __typename
              ... on CrossReferencedEvent { source { __typename
                ... on Issue {
                  number title state author { login }
                  repository { nameWithOwner } }
                ... on PullRequest {
                  number title state author { login }
                  repository { nameWithOwner } } } }
              ... on ConnectedEvent { subject { __typename
                ... on Issue {
                  number title state author { login }
                  repository { nameWithOwner } }
                ... on PullRequest {
                  number title state author { login }
                  repository { nameWithOwner } } } }
              ... on MarkedAsDuplicateEvent { duplicate { __typename
                ... on Issue {
                  number title state author { login }
                  repository { nameWithOwner } } } }
            }
          }
        }
      }
    }
  }' > <workspace>/detail.json
```

It prints one JSON document per page. Where an issue's links have a next page,
give their count as `50+`, and score from the ones you read. Where its comments
have a next page, read the rest of that issue's comments by its number. Drop a
linked issue or PR from another repository. Filter the saved file on the
machine, and bring only the needed fields into context.

A read that fails is handled by what it was for:

- **The issue list, the open PRs, or a fix pass's pool labels:** Show no list. Report the
  error and stop.
- **A tracker author's permission:** The tracker is unreadable, so its units
  count as tracked.
- **An issue author's permission:** It counts as can't write.
- **Anything else read for one issue:** Leave that issue out as unverified, with the
  error.

## §pass

A fixit runs one pass, and the request's words choose it:

- **A feature pass** when the request asks for features or enhancements, such
  as "feature pass", "fixit for enhancements", or "rank the untracked features".
  It ranks feature work.
- **A fix pass** for every other request, such as "fixit", "bug pass", or "find
  some untracked work to knock out". It ranks bugs, chores, upkeep, and measured
  optimizations. A request that asks for fixes and features alike runs a fix
  pass, and its list says that "feature pass" ranks the features.

Record the pass in the list file (`references/run.md` §list-file). It holds for
that list, its recheck, and its batch. A reply that asks for the other pass is a
new fixit: make and show a new list, and run nothing from the old one.

## §selector

A project can name its fix pass's pool with one line in its `AGENTS.md`, such
as:

```text
Fixit pool labels: bug, chore, "good first issue"
```

Read the file from the default branch's tip, never from the checkout:

```sh
gh api --hostname <host> \
  "repos/<owner>/<name>/contents/AGENTS.md?ref=<default-branch>" \
  -H "Accept: application/vnd.github.raw+json" > <workspace>/AGENTS.md
```

A 404 means the file isn't there, which is no list. Any other failure is a
failed read. The line must be real text, outside any code fence, quote, or HTML
comment.

- **With a label list,** a fix pass's pool starts from the open issues that
  carry at least one of those labels, matched exactly. Sort the others by
  kind too: a feature goes under Feature, and the rest go on one line, as
  having no pool label. The other reasons in §left-out still apply. A
  feature pass doesn't filter on the list, since its labels name fix kinds.
- **A listed label that the repository doesn't have,** or a line with no label
  on it, gets one line in the list. A line with no label is no list.
- **Sort each remaining issue into one kind below,** with a label list or
  without, and show the kind as your guess.

Judge the kind by what the change would do, not by the verb in the title:

| Kind         | What it is                                                       |
| ------------ | ---------------------------------------------------------------- |
| Bug          | Something does other than what its docs, tests, or contract says |
| Chore        | Docs, tests, tooling, or cleanup that adds no new behavior       |
| Upkeep       | Work that prevents a known failure, such as a pinned dependency  |
| Optimization | The same behavior at less time, money, or effort                 |
| Feature      | Something new, or a behavior changed by choice                   |
| Unclear      | The text fits none, or fits feature work and another kind alike  |

Behavior means what the project's users get. A check, a test, or a script that
only its maintainers run adds none, so it's a chore.

A label is one piece of evidence for the kind. When a label and the text point
at different kinds, and one of them is feature work, the issue is unclear.

**The owner's word on a kind replaces yours,** in the request or in a reply:

- **An unclear issue** joins the pool when the owner names it as a fixit issue.
  Where they name it without a kind, take the pass's kind: in a fix pass, the
  likeliest one other than a feature; in a feature pass, a feature. When it
  could be an optimization, the measurement rule holds for it.
- **An issue whose kind the pass leaves out** joins only when the owner says it's
  a kind the pass ranks: one of the fix kinds in a fix pass, or a feature in a
  feature pass.
- **Either one** still meets every other reason in §left-out.

## §left-out

Leave an issue out for the first of these that holds, and name every issue with
its reason:

| Reason           | It holds when                                                         |
| ---------------- | --------------------------------------------------------------------- |
| Tracker          | It's a tracker, or carries a `tracker` label                          |
| Tracked by #T    | Tracker #T lists it as a unit                                         |
| Occupied         | §gather step 3 found a holder; name it and its standing               |
| Unverified       | A read for it failed; give the error                                  |
| Feature          | A fix pass, and it's feature work                                     |
| Fix work         | A feature pass, and it's a bug, chore, upkeep, or optimization        |
| No pool label    | A fix pass, the project has a label list, and it carries none of them |
| Needs your call  | It needs the owner's decision (below)                                 |
| Needs design     | A feature with no outcome a test could check, or several units' worth |
| Unclear          | Its kind can't be told; say what's missing                            |
| Open-ended       | It's an optimization toward a target; point at hill-climb             |
| Not measured     | It's an optimization with no full measurement; say what's missing     |
| Looks done       | What it asks for is at the default branch's tip; name what shows it   |
| Kept from agents | A project rule keeps agents from it; name the rule                    |

An Occupied row's standing follows the holder-standing section of
`<skill-dir>/../plan-and-handle/references/request-sources.md`.

- **An issue needs the owner's decision** when any of these holds:
  - Its title or text asks someone to decide or choose, the answer changes what
    gets built, and the issue doesn't give one. A choice it leaves to the
    implementer isn't one of these.
  - Its acceptance depends on an open question.
  - The project marks it that way.
  - A writer's comment asks the owner something that no later writer's comment
    answers.
- **A measurement is full** when the issue carries all three: the current cost,
  how it was measured, and how often it's paid. "Slow" and "expensive" are none
  of them. Take it from the issue's body, or from a comment whose author can
  write here. Never measure it yourself to fill a gap.
- **An open-ended optimization** names a target or asks for "as fast as
  possible", with no fixed change. Point at it as
  `hill-climb #N: <what it would push>`. It's left out even when it's measured.
- **A feature needs design** when its text gives no behavior that a test or a
  reader could check once it's built, or when it would take several units, such
  as a new skill with parts that land apart. Say what's missing, and point at
  `Plan #N`, or at a tracker for several units. It's left out, not ranked with
  a size of 8.

An issue that waits on other work stays in the pool, and its row says so. Its
planner decides whether it can start. One that's exclusive with other work stays
too, under §exclusive.

## §exclusive

A fixit starts no two issues together when they say that they're exclusive.
`fixit` checks before the batch so its ranking and proposed request skip
conflicts and no planning is wasted. `plan-and-handle` checks again before each
launch, covering relations that planning writes during the batch.

Read `exclusive-with` from the Dependencies field of every open issue, tracked
or not. Read it as the ready set does in survey.md's `§occupancy`:

- It binds both issues, whichever one states it and whoever opened it.
- Prose covers every issue that it could mean.
- An `exclusive-with` that can't be read covers every issue. An issue with no
  Dependencies field, or with no `exclusive-with` in it, states nothing.

An issue that's exclusive with another stays ranked, and its row names the other.
The row also names the standing of each issue that states the `exclusive-with`,
per the holder-standing section that §left-out names.
Neither of these goes into the proposed request or a batch:

- An issue exclusive with one that's occupied, or whose occupancy can't be read.
- The lower-ranked of two ranked issues that are exclusive with each other, when
  the higher one is in.
