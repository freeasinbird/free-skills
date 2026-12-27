# Issue and Other-Repository Actions

Read this before you show, run, or act on a reply about an action that files an
issue, plans one unit, or works in another repository.

## §file-issue

A file action's report block shows the whole title and the whole body, in your
own words, with no secrets or private details. The owner's word on that action is
the approval, for that text only.

1. **Look for a duplicate first,** open and closed, when it runs. When one exists,
   drop the action with its link. For a stranded item, only an open issue that
   covers the gap or merged work that closes it is a duplicate. Closed work
   that left the gap isn't. If the search finds an issue for it closed as not
   planned, file only on an answer to a question that named that issue.
   Otherwise ask the owner.
2. **Follow the project's filing rules,** for its template, labels, and milestone,
   and for who may file. Where they forbid it, the action is Yours. When the rules
   or step 1's search can't be read, don't file: it's waiting on the owner.
3. **File it once,** with the start mark written right before. Write the body to
   a file and pass it with `--body-file`; pass the title as one quoted argument.
   Never put either in a shell command as text to be expanded.
4. **Record the number at once.** A failed or unclear result follows the failure
   rule in "Order and state" of
   `<skill-dir>/../plan-and-handle/references/request-sources.md` (its
   approved-proposals section): report it with the error, and never retry it.

**A filing for a stranded Exit item also connects the issue** when the report
showed both writes. Follow `references/exit-and-close.md` §exit-edit, which
previews the edit before step 3 and writes it once the number is verified:

- **When step 1 finds a duplicate,** make no edit, since its lines differ from the
  ones the owner agreed to. For an open issue, offer to link it, under the next
  free letter.
- **When the filing works and the edit doesn't,** report the issue as filed but
  not connected. Offer the link the same way, and never file it again. That
  offer replaces the first action, which is then finished.
- **An unclear number** leaves the edit waiting on the owner.
- **Where the edit is Yours,** fill the verified number into its paste text, or
  the open duplicate's number with that issue's own title and edges.

Filing or connecting an issue never starts work on it.

The rest of "What to file" there holds too: invent no proposal, and leave
acceptance to planning.

## §plan-one

The request is `Plan #N`. It starts one background planner and no implementer.

- **Check first:** the issue is open and unoccupied, since a new plan overwrites
  its holder's, and it isn't owner-run or fenced. A unit held only on a planner's
  advice is unoccupied for this. A unit with a current plan by a
  writer is planned again only on the answer to a question that says it has one, or
  on words such as "replan #44". "Go" and "plan #44" aren't enough: ask.
- **Check the saved planner decision** from `references/report.md`
  §model-choices before marking a start. Apply `plan-and-handle`'s
  `references/model-routing.md` launch section on the planner tool's
  default machine. Record and announce any automatic change and why
  before dispatch. Keep provider restrictions. If eligibility fails,
  a pin is unavailable, or quota defers it, record and report not
  dispatched with the reason. Start no dependent.
- **Brief it** with `plan-and-handle`'s planner brief
  (`<skill-dir>/../plan-and-handle/references/templates.md`, its planner-brief
  section), quoting the owner's words that cover it, through the planner tool it
  would choose.
- **Follow Set and Check Each Launch** in that skill. Record settings sent
  or omitted separately from host confirmation in the steps file. Report
  gaps or mismatches. Never retry an unclear start.
- **It takes no window slot.** Relay its questions as `plan-and-handle` does, and
  return the owner's answer to it.
- **It's done** when its report's status line reads `#N planned` in any form.
  Record the whole line. A hold or a blocker in it still fails the start checks of
  an action that waits on it, which then waits on the owner, with the reason. A
  planner that reports planning blocked, or ends without a report, leaves the
  action waiting on the owner, with the reason. Don't start another.

If a planning requirement is missing, give Yours with the reason
and `Plan #N` to paste. Beside it, name the owner's provider, model,
and effort requirements for the session they choose. Direct planning
uses that session's settings.

## §other-repository

The survey stays on the session's one project. An action elsewhere comes from
what the survey read, such as a ready unit's number, or from the owner.

- **Planning and handling there** run in a new top-level thread in that
  repository's own project. The action is Launch only where a listed tool can
  start a thread in a project the host already has for that repository. Its first
  message is the action's exact request, such as `Plan and handle #7`, then the
  owner's words that cover this action, quoted. Leave out the parts about other
  actions, whose letters mean something else there. Send nothing else.
- **Include contract flags in that request** for issues marked in a
  surveyed diagram, such as "Treat #7 as contract work for routing."
  Match both repository and number. Send no tracker text, local batch
  settings, or inferred pins.
- **That thread governs itself.** Its instructions, checks, and limits hold. You
  don't clone, set up a project, plan, or implement there, and its units don't
  count in your batch or your window.
- **One action and one request** cover all the units of one repository, such as
  `Plan and handle #7 and #8, with #8 already planned`. Read each unit's plan state
  there, as `references/survey.md` §planned says. Leave out a unit whose state is
  unclear or whose comments can't be read, and name it under Not yet.
- **It isn't a Start action,** so an up-front request doesn't cover it.
- **A unit with a current plan there** is planned again only as §plan-one says.
- **Check first,** for each unit, on what the survey reads and on that repository:
  - The issue is open, no open PR there closes it, and no thread the host lists
    there is on it.
  - It passes every other ready-set rule (`references/survey.md` §occupancy),
    except the one that leaves out other repositories. That includes `left`,
    `stacked-on`, and `exclusive-with` against every unit that's occupied or agreed
    in the same reply.
  - When a read fails, don't start it.
- **Start it once.** A launch that fails, or whose result is unclear, is never
  retried. Where the host or the thread refuses the request, the action becomes
  Yours.
- **Filing one issue** there is your only direct write. Read that repository's
  instructions at its default branch's tip first, then follow §file-issue with
  `--repo <host/owner/name>`.
- **Otherwise the action is Yours,** with text to paste.
