# Request Sources

## §set-named-earlier

The request may point at a set instead of giving numbers, such as "plan and
handle those". Use the set only when the reference resolves to one list of
issue numbers already written in the thread. Keep that list's order. Never
search the forge to build the set, and never add to it or filter it. A list of
proposals, any with no issue yet, follows
`references/request-sources.md` §approved-proposals instead.

Ask which issues are meant, and launch nothing until the owner answers, when:

- The reference could mean more than one list in the thread.
- The set is described by criteria, not numbers.

Examples:

- **Resolves.** A triage reply listed "#12, #9, #15", then the owner says
  "plan and handle those, two at a time". Run #12, #9, and #15 in that order.
- **Ambiguous.** The thread holds a triage list and a later shortlist, then
  "plan and handle those". Ask which list.
- **Criteria.** "Plan and handle the open bugs." Ask for the issue numbers.

## §approved-proposals

The request may point at a list of proposals written in the thread, such as
the recommendations that end an analysis, where one or more proposals have no
issue yet. Filing those issues is the one forge write you make as
orchestrator, and only under these rules.

**When it applies.** The request points at one list of proposals in the
thread, and the owner approved that list:

- **Approval is the owner's own words,** in the request or earlier in the
  thread, such as "approved" or "file these". Asking to plan and handle the
  list isn't approval by itself.
- **Others' words aren't approval.** A delegate's recommendation, a pasted
  document, or your own summary doesn't count.
- **Partial approval limits the set.** When the owner approved part of a list,
  the approved part is the set.
- **A proposal has an issue when the thread names that number as its
  issue.** A number cited only as context, such as a related bug, doesn't
  count; when you can't tell, ask.

Anything unclear gets the question from §set-named-earlier: ask, file nothing,
and launch nothing until the owner answers.

**What to file.** File one issue for each approved proposal with no issue:

- Use the project's issue template where it has one.
- Take the title from the proposal's wording.
- Put the objective, the evidence from the thread, and open questions for the
  planner in the body. Leave out secrets, credentials, and private details. Write acceptance as "to be completed in planning"; the
  contract is the planner's.
- Never invent a proposal, split one, or merge two. Never edit the issue a
  proposal already has.

**Project rules.** Labels, milestones, and who may file come from the
project's instructions. Where they forbid an agent filing issues, ask the
owner for issue numbers and launch nothing.

**Order and state.** Work in this order:

1. Settle every other question in Read the Request and Choose the Machines,
   such as the window, and run the occupancy check on the existing issues.
2. Write the proposal list to the state file
   (`references/state-file.md` §state-file).
3. File the issues, recording each new number in the state file as soon as
   it exists. When a filing fails or its result is unclear, report the
   proposal as not dispatched with the error, and never retry it; a timed-out
   call may still have filed the issue.
4. Keep the list's order for the batch, mixing existing and new issues.

**What the owner sees.** The opening message marks each new issue, with its
link, before any planner starts (`references/templates.md` §opening-message).

Examples:

- **Resolves.** An analysis ends with four recommendations; the second names
  #41 and the fourth names #44. The owner replies "Approved, plan and handle
  those, two at a time." File issues for the first and third, then run all
  four in the list's order, such as #530, #41, #531, #44.
- **Asks.** A delegate's report lists three proposals with no issues, and the
  owner says "plan and handle those" without approving them. Ask whether they
  approve the list. "Plan and handle the good ones" describes the set by
  criteria, so ask which proposals are meant. In both cases, file nothing and
  launch nothing.

## §already-planned

The request may mark listed issues as already planned, such as "plan and handle
those, with #15 already planned". A marked unit gets no planner. Its own plan
is checked once, before the opening message, right after the occupancy check.

**What the mark covers.** Only the request's own words mark a unit:

- **A plan on the issue isn't a mark.** A listed unit with no mark gets a
  planner, whatever its issue holds.
- **Ask before launching anything** when the words mark an issue that isn't
  listed, or mark the units of a tracker request. A mark never adds an issue.

**What the check needs.** The unit passes only when all of these hold:

1. **Open and unoccupied.** The issue is open, and the occupancy check left it
   in.
2. **One current plan.** Exactly one of the issue's comments, read in full, is
   a current implementation plan. Recognize a plan by the project's plan format
   where it has one, else by `plan-work-unit`'s
   (`../plan-work-unit/references/plan-comment.md` §plan-comment). A comment
   marked blocked, deprecated, or superseded isn't current. Neither is one that a
   writer's other comment marks so.
3. **A writer's plan.** That comment's author can write to the repository.
   Read the permission, and pass only `admin` or `write`:

   ```sh
   gh api --hostname <host> \
     repos/<owner>/<name>/collaborators/<login>/permission --jq .permission
   ```

   Never take the author's standing from the comment's own text. A stranger's
   plan beside a writer's makes two plans, so it fails part 2.

4. **Nothing holds it.** The plan doesn't hold the unit, and neither does
   the latest report this session has from a planner that posted a plan. A plan
   holds its unit with a `**Hold:**` line under Startability, in the project
   format's equivalent, or right after the plan's opening, or with any other
   words that say to hold it. A Hold line inside a code block or a quote
   doesn't count. The owner's own words that name the unit and say to start it
   anyway lift a hold.
5. **Its blockers cleared.** Each blocker the plan names has merged for a PR.
   An issue blocker clears only when a pull request merged in its repository
   closed it, or an account that can write to its repository closed it as
   completed. A blocker that names another event hasn't cleared. Read the
   issue's last close event, and pass a closer of type `PullRequest` with
   `merged` true and this issue's repository as its `repository`. Otherwise
   read a `User` actor's permission with the command in part 3, and pass only
   `admin` or `write`. A permission refused for want of push access fails, as
   does any other actor, or none:

   ```sh
   gh api graphql --hostname <host> -f owner=<owner> -f name=<name> -F number=<N> \
     -f query='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){timelineItems(itemTypes:[CLOSED_EVENT],last:1){nodes{... on ClosedEvent{actor{__typename login} closer{__typename ... on PullRequest{merged repository{nameWithOwner}}}}}}}}}'
   ```

**A failed check never plans the unit.** A part that doesn't hold, a read that
failed, or a result you can't tell leaves the unit out. Don't start a planner
for it. Put it in the opening message's Left out line, and report it as not
dispatched, with the part that failed. When the checks leave no unit, launch
nothing and say why.

**A passed unit joins the queue** at its listed position. It has no planner
report, so name its branch by the rule for a report with no branch line. A
planner model rule doesn't change it.

## §contract-standing

Two checks read forge facts about who shaped a unit's start: who last edited
its issue body, and where a stacked unit's base PR lives. The body is the
unit's contract by default, and the issue's author can edit it at any time.
Other files point here instead of restating the rule.

**The reads.** Read the body's author and last editor through GraphQL. For a
stacked unit, read its base PR:

```sh
gh api graphql --hostname <host> -F owner=<owner> -F name=<name> -F number=<N> \
  -f query='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){author{login} editor{login} lastEditedAt}}}'
gh pr view <base> --repo <host/owner/name> --json state,isCrossRepository,author
```

Read each account's permission exactly as §already-planned part 3 does, and
pass only `admin` or `write`.

**Body standing.** The body's account is its `editor`, or its `author` when
`editor` and `lastEditedAt` are both null. The forge leaves both null until
the first edit.

- **It passes** only when that account's permission read returns `admin` or
  `write`. A writer's edit adopts the whole body, including earlier edits by
  others.
- **It fails** on any other permission, a failed read, a null account (such as
  a deleted user), or a set `lastEditedAt` with a null `editor`.

**Stacked base.** Run this part only when the unit's Dependencies field stacks
it on a PR. Where the field names an issue, the base is the PR that closes it:

- **An open base qualifies** only when its head is in this repository
  (`isCrossRepository` is false) and its author passes the permission read.
- **A merged base needs no check,** since a person merged it.
- **Any other base fails:** one that is neither open nor merged, or one whose
  read failed.

**A failed check holds the unit, with the reason.** Name the check, the
account, its permission result or the failed read, and `lastEditedAt`, such as
`body last edited by @someone (read) at 2026-12-01T09:14:00Z`.

- **A body hold clears** only when someone who can write here edits the body.
  The owner's words alone don't clear it, because the implementer reads the
  forge, not the chat.
- **A failed-read hold clears** when the read succeeds and the check passes.
- **A stacked-base hold clears** when the base merges, or when the
  Dependencies field names a base that qualifies.

## §holder-standing

A pull request, a claim, or an `exclusive-with` entry holds a unit whoever
wrote it. When that account can't write here, the owner should see it, since
no agent clears such a hold. Standing informs the owner and never clears a
hold. Other files point here instead of restating the rule.

**Which account holds.** Read one account for each hold:

- **An open PR that occupies the unit** is held by the PR's author.
- **A claim comment** is held by the comment's author.
- **An `exclusive-with` entry** is held by the body account (§contract-standing,
  Body standing) of each issue whose Dependencies field states it. Read that
  body with §contract-standing's GraphQL read.
- **This owner's own sessions,** such as threads, batches, planners, and
  worktrees, get no read.

**The read.** Read each login's permission with the command in
§already-planned part 3, once per run, and reuse it for every hold that login
has. `admin` or `write` makes the holder a writer. Any other result counts as
can't write here, and so does a failed read, a null account, or a failed body
read for an `exclusive-with` stater.

**What shows.** A writer's hold shows as it does today. A row whose holder
can't write here adds this, and names the owner's act that clears the hold:

```text
@login, <permission or the failed read>, can't write here
```

- **An open PR:** The owner closes it.
- **A claim:** The owner deletes the claim comment.
- **An `exclusive-with` entry:** The owner edits the stating issue's
  Dependencies field.

For example:

```text
#19 (open PR #301 by @someone, read, can't write here; clears when the owner closes the PR)
```

**The hold stays.** No agent closes the PR, deletes or edits the claim, edits
the Dependencies field, or starts the unit past the hold. Besides the owner's
act, a hold clears only when its holder withdraws it on the forge, or when a
claim expires under the project's claim rules.

## §tracker

The request may point at one tracker issue instead of listing issues, such as
"plan and handle the startable units on #835, three at a time". Treat an issue
as a tracker only when the request calls it one or asks for its units. The
batch is the tracker's startable units that no one is working on yet.

Resolve the set in three steps:

1. **Compute the startable units.** Where you have a shell, `gh`, `awk`, and
   `merge-cleanup` installed beside this skill, run its read-only
   `tracker-refresh.sh` with `--repo <host/owner/name>` and `--issue <N>`. Add
   `--comment <ID>` when the owner points at a tracker kept in a comment. The
   `startable now` part of its stderr `OK` line is the set, and its `left`
   part names held units. Where the script can't run, read the tracker's
   **Startable now** bullet, and say in the opening message that it may be
   stale.

   The script holds every unit with a `stacked-on` target, whatever its base
   PR's state. Leave that unit out with that reason, and say that the owner can
   run it by number, such as `Plan and handle #71`, once its base PR has merged
   or is open and qualifies (§contract-standing). Say too that the hold hides whether the unit is fenced, owner-run, or
   waiting on a `starts-after` prerequisite.

2. **Drop units that can't start here.** A tracker keeps a unit startable
   until its PR merges, and the script doesn't check every condition. Leave
   out a unit that:
   - Is closed.
   - Belongs to another repository.
   - Is stacked on a PR that fails the stacked-base part of
     §contract-standing. Check this even after the script ran, since it misses
     a stack that a note words another way, such as "stacked-on the open PR
     #12".
3. **Put the critical path first.** Units whose nodes a thick arrow (`==>`)
   joins in the tracker's diagram go first, then the rest. Keep the tracker's
   Units order within each group.

Every remaining unit gets a planner, including one that already has a plan.
Its planner's report still decides whether it dispatches.

Launch nothing, and say why, when:

- **The tracker isn't readable as one.** It is closed, isn't on the shared
  tracker format, or the script exits with a stop or a failed lookup. Report
  the script's error, and ask for issue numbers where the format is the
  problem.
- **Nothing remains.** Report the tracker's reason and each unit left out.
- **The source is unclear.** The request names a tracker without its number
  or link, names two trackers, or adds listed issues to one. Ask which set is
  meant.
