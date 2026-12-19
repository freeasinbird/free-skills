---
name: agent-setup
description: >-
  Make a project agent-ready: create or update AGENTS.md with managed canonical
  workflow sections under one of three profiles (Standard, Decision-log,
  High-assurance), scaffold the CLAUDE.md pointer, CONTRIBUTING.md, PR
  template, the docs/agent-workflow.md reference the managed sections point
  at, and (under the note-keeping profiles) the decision-note devlog, and
  audit standard files and repo settings. Use when the user asks to "set
  up this project for agents", "initialize AGENTS.md", "create AGENTS.md",
  "update AGENTS.md", "sync workflow sections", "check agent setup",
  "bootstrap devlog", "make this project agent-ready", asks to add a devlog
  or decision records to a repo, or discusses
  managing shared development conventions across projects. Also use when the
  user asks to reassess coordination, check the parallel-work setup, or
  simplify obsolete lanes. A standalone PR-template or CONTRIBUTING.md
  request is outside this skill, even when AGENTS.md is absent; those files
  remain outputs of explicit agent setup.
---

# Agent Setup

Make a project agent-ready. Set up AGENTS.md with the canonical workflow
sections, a CLAUDE.md pointer, a PR template, the `docs/agent-workflow.md`
reference those sections point at, and repo scaffolding. Under the note-keeping
profiles, also set up a decision-note devlog (see Profiles).

Ten canonical sections encode the owner's workflow conventions and are
managed across projects. Project-specific sections (build/test/run,
architecture invariants, conventions) are guided interactively during init and
left untouched during updates.

## Detecting Mode

Check scope before selecting a mode. A request only for a PR template or
CONTRIBUTING.md does not enter Init or Update, even if this skill was explicitly
loaded. End agent-setup and return to the requested task; leave existing
AGENTS.md unchanged. Do not direct scaffold execution, refer the task to this
skill's scaffolding reference, or carry setup policy into it.

For setup, devlog, managed-sync, or explicit reassessment requests, check the
request before the file state, then pick a mode from this table:

| Situation (check top to bottom)                            | Mode                             |
| ---------------------------------------------------------- | -------------------------------- |
| Request asks only to reassess coordination, not to set up  | Reassessment                     |
| Request asks for both setup and reassessment               | Combined (see below)             |
| No AGENTS.md in the project root                           | Init                             |
| AGENTS.md has exact `agents-md:managed:` markers           | Update                           |
| AGENTS.md has marker remnants but no exact managed markers | Stop and report (see below)      |
| AGENTS.md has no markers and no remnants                   | Adopt or leave unmanaged (below) |

An explicit owner request drives Reassessment, regardless of the AGENTS.md file
state: reassess whether the coordination model still fits, check the
parallel-work setup, or simplify obsolete lanes. Enter Reassessment only from
that request, never because a recorded reassessment trigger appears satisfied or
an ordinary init, adoption, or update discovers new evidence.

For a request that asks for both setup and reassessment, read
`references/modes.md` §combined and follow it before setup mutates anything.
When AGENTS.md carries marker remnants but no exact managed markers, read
`references/modes.md` §remnants: stop and report them; don't offer adoption.
When AGENTS.md exists without markers, ask whether to adopt management or
leave the file unmanaged. To adopt, read `references/modes.md` §adopt and
follow it.

## Profiles

Three setups differ only in whether the project keeps decision notes. Recommend
Standard unless the project has a demonstrated need for durable decision
records. A noninteractive run with no stated preference gets Standard. A user
who explicitly asks for a devlog gets Decision-log, or High-assurance when they
also name change classes that must always carry a note.

- **Standard.** PRs, commits, issues, and current documentation carry the
  record. No `devlog/` scaffold and no managed `devlog` block. That absence is
  the profile, not drift, an opt-out, or a gap: update mode neither offers to
  insert the block nor counts it as missing content, and the comparator's
  `missing: devlog` line is the expected output.
- **Decision-log.** Adds the managed `devlog` block and the `devlog/README.md`
  scaffold (selective decision notes).
- **High-assurance.** Decision-log plus a short project-specific list of change
  classes for which a note is mandatory. Gather that concrete list from the
  user when this profile is chosen. A noninteractive run that names
  High-assurance without supplying the list falls back to Decision-log and
  flags the gap.

Record the choice in an unmanaged section of the project's AGENTS.md, as a line
containing `Agent-setup profile:` and the profile name, with the High-assurance
mandatory-note list beside it. Update mode reads this line. It's the profile's
only record (no separate config or metadata file).

## Init Mode

1. Read the project to understand language, build system, test framework, and
   directory structure.
2. Read `references/canonical-sections.md` for the exact managed-section text.
3. Choose a profile with the user (see "Profiles"). Present the three
   explicitly and recommend Standard. Apply the Profiles defaults when the run
   is noninteractive or the user has already stated a preference.
4. Gather the project-specific sections from repository evidence first, and
   ask the owner only about facts that evidence leaves missing or in conflict,
   naming the disagreeing sources. The conventional order in
   `references/project-sections.md` §section-order interleaves these sections
   with the managed ones, so collect this content, or decide on placeholders,
   before writing.
   - **Follow the intake references.** Read
     `references/project-sections.md` §guidance for intake and verification,
     `references/project-sections.md` §work-contracts for coordination
     discovery, and `references/project-sections.md` §stages for optional
     work-unit stages, and follow them.
   - **Settle the records.** Settle the forge and landing records here too,
     so accepted records enter the single step-5 write. See "Forge Record"
     and "Landing Record" below. When the project uses tracker issues, also
     show and settle the post-merge obligations record from
     `references/project-sections.md` §post-merge-record for that write.
   - **Offer the claim record.** When the project runs concurrent dispatch
     and defines no claim rules, offer the claim record as
     `references/project-sections.md` §claim-record describes. An accepted
     record enters the same write.
   - **Offer the disposables file.** When a build tool in use creates
     ignored output, offer a `.worktree-disposables` file as
     `references/project-sections.md` §worktree-disposables describes. Write
     an accepted file with the step-6 scaffolding; its AGENTS.md pointer
     enters the step-5 write.
5. Settle `docs/agent-workflow.md`, then write AGENTS.md once and verify the
   write. Read `references/managed-blocks.md` §init-write and follow it.
6. Create the scaffolding files listed in `references/managed-blocks.md`
   §scaffold-files. For any that already exist, apply that section's drift
   rules; never overwrite silently. `docs/tracker-format.md` is conditional:
   create it when the intake in step 4 found that the project uses tracker
   issues.
7. Audit standard project files: read `references/audit.md` §standard-files,
   then report which are present, which are missing, and suggest creating any
   that apply. Don't create them (content is project-specific); just flag.
   Also check for an automated-reviewer record (see "Automated Reviewer
   Record" below). The forge and landing records were settled in step 4, so
   confirm that the step-5 write carries the accepted records.
8. Check the settings in `references/audit.md` §repo-settings and
   `references/audit.md` §required-checks, and offer to align them. Report
   any that can't be checked or set (wrong permissions, non-GitHub forge).
   Check landing labels as `references/audit.md` §landing-record describes.
   When the project uses tracker issues, check the tracker label as
   `references/audit.md` §tracker-label describes. When a claim record names
   a label, check it as `references/audit.md` §claim-label describes.
9. Summarize what was created, what the user should fill in, which standard
   files are missing, and which repo settings need attention.

## Update Mode

1. Compare the managed blocks first when you can execute shell scripts:
   - **Run the comparator.** Read `references/managed-blocks.md` §comparator
     for the invocation, the working-directory rule, and how to read the
     output. Run this skill's `scripts/compare-managed-blocks.sh` first; it
     covers the mechanical parts of steps 3 and 6. A `marker error:` line
     stops Update Mode here, before step 2.
   - **Defer canonical reads.** Don't read `references/canonical-sections.md`
     at this step. A later step reads a key's section only when it shows or
     writes that key's canonical text.
   - **Fall back without a comparison.** Without shell access, or when the
     run gives no comparison (see `references/managed-blocks.md` §comparator),
     read `references/canonical-sections.md` for the current canonical text
     and follow the steps manually as written.
2. Read the project's AGENTS.md.
3. Validate the markers before touching anything. A `marker error:` line from
   step 1 is one of this step's malformations and has already stopped the run.
   Read `references/managed-blocks.md` §marker-validation and check every rule
   there. On any malformation, stop and report it; never refresh. Nothing
   below reads the file for meaning until its boundaries are trusted.
4. Discover the profile: look for the `Agent-setup profile:` line, then read
   `references/managed-blocks.md` §profile-discovery and follow it. Never
   switch a recorded profile without the user's explicit choice.
5. Protect the reviewer, forge, landing, post-merge obligations, and claim
   records, and the worktree disposables pointer, before refreshing. If any
   appears inside a managed block, resolve its location first (see "Automated Reviewer
   Record", "Forge Record", "Landing Record",
   `references/project-sections.md` §post-merge-record,
   `references/project-sections.md` §claim-record, and
   `references/project-sections.md` §worktree-disposables).
6. For each managed block, use the comparator's lines when step 1 produced a
   comparison (or the latest rerun after an early write). Skip an `ok:` key
   with no read and no change. For a `drift:` key, read only its
   `## Section: <key>` section in `references/canonical-sections.md`. Without
   a comparison, run the first two bullets manually. The third bullet, and the
   rule never to modify the nested `project:done-checks` block, apply on both
   paths:
   - Extract the content between markers.
   - Compare against the canonical version for that KEY. For `done`, exclude the
     nested `project:done-checks` block from both sides (matching its exact
     marker lines only, per step 3) and compare only the text around it; never
     modify the nested block.
   - If different (or `drift:`), show the diff and ask whether to update.
     Blocks that carry `docs/agent-workflow.md` `§slug` pointers depend on that
     file existing and matching, so settle it in the same decision (see step 9).
7. Leave all unmarked (project-specific) content untouched, except for
   owner-requested creation or modification of a forge record, a landing
   record, a post-merge obligations record, a claim record, a worktree
   disposables pointer (`references/project-sections.md`
   §worktree-disposables), a coordination model, or a work-unit stage
   record. Within any of those, create or change
   only the requested fields or stages; preserve every unrequested field or
   stage and all unrelated unmarked content verbatim. The only structural
   exception is an owner-approved legacy-stage migration described in
   `references/project-sections.md` §stages; it may relocate an unrequested
   stage's existing lines without altering them. See
   `references/project-sections.md` §work-contracts for the coordination
   record.
8. If a canonical section is missing entirely (a key the comparator printed as
   `missing:`), offer to insert it at its conventional position. Read that
   key's `## Section: <key>` section in `references/canonical-sections.md` only
   when you offer to insert it. A section carrying `docs/agent-workflow.md`
   `§slug` pointers settles that file in the same decision (see step 9). Under
   Standard, `devlog` is not such a gap (see Profiles). Skip it without reading
   its section.
9. Check scaffolding files: CLAUDE.md, CONTRIBUTING.md, PR template,
   docs/agent-workflow.md, devlog/README.md under a note-keeping profile, and
   docs/tracker-format.md when the project uses tracker issues.
   Offer to create any that are missing. For any that exist, compare against
   the templates in `references/scaffolding.md` and, on drift, show the diff
   and offer to refresh. Before offering, read
   `references/managed-blocks.md` §scaffold-files and apply its drift rules,
   including the `docs/agent-workflow.md` exception. These files carry no
   markers and may hold local customizations, so never overwrite silently;
   let the user decide per file.
   - **Cite the tracker format.** When offering docs/tracker-format.md, offer
     in the same decision the one-line citation in the project's tracker
     text, since step 7 otherwise leaves that unmanaged content alone.
   - **Offer the post-merge record.** When the project uses tracker issues
     and AGENTS.md has no post-merge obligations record, offer one, in the
     same decision as any docs/tracker-format.md offer. Write it only when
     its mechanics file exists or is accepted with it.
   - **Offer the claim record.** When the project runs concurrent dispatch
     and defines no claim rules, offer the claim record as
     `references/project-sections.md` §claim-record describes. Write nothing
     without acceptance.
   - **Offer the disposables file.** When the project has no
     `.worktree-disposables` file and a build tool in use creates ignored
     output, offer one as `references/project-sections.md`
     §worktree-disposables describes.
10. Audit standard project files (`references/audit.md` §standard-files) and
    flag any newly missing. Also check the automated-reviewer record, the
    forge record and its Consumers, the landing record, any post-merge
    obligations record, any claim record, any worktree disposables file,
    any coordination model, and any optional work-unit stage record. See
    "Automated Reviewer Record", "Forge Record", "Landing Record",
    `references/project-sections.md` §post-merge-record,
    `references/project-sections.md` §claim-record,
    `references/project-sections.md` §worktree-disposables,
    `references/project-sections.md` §work-contracts, and
    `references/project-sections.md` §stages.
11. Check the settings in `references/audit.md` §repo-settings and
    `references/audit.md` §required-checks, and offer to align any that have
    drifted. Check landing labels as `references/audit.md` §landing-record
    describes. When the project uses tracker issues, check the tracker label
    as `references/audit.md` §tracker-label describes. When a claim record
    names a label, check it as `references/audit.md` §claim-label describes.

## Coordination Reassessment

Run this mode only for the explicit owner request described under "Detecting
Mode". It analyzes the effective project-specific coordination model and may
propose a change, but it never edits the model as part of ordinary init,
adoption, or managed-section update. Read `references/modes.md` §reassessment
and follow its steps in order.

## Managed Section Markers

Each canonical section is wrapped in HTML comment markers. Keys: `devlog`,
`finish-line`, `context`, `communication`, `code-docs`, `tests`, `branches`,
`pull-requests`, `commits`, `done`. Before writing or wrapping a block, read
`references/managed-blocks.md` §markers for the marker format, the opt-out
rule, and the `communication` section's research basis.

## Automated Reviewer Record

The managed `pull-requests` section tells agents to record a noticed
automated reviewer so a review-watch can resolve who to wait on without
re-detecting. During init and update, check whether the project carries such
a record: read `references/managed-blocks.md` §reviewer-record-audit and
follow it. Treat this as **detect → report, never fabricate**. A managed-block
sync must not delete or rewrite the record silently. A record whose reviewer is
`none` is the owner's declared absence, which only the owner writes.

## Forge Record

A clone's remote can hide the forge host and `owner/name` slug that forge CLI
calls need, for example behind an SSH host alias. An agent that guesses the
owner sends every call to a repository that doesn't exist. During init and
update, validate any existing forge record against the base repository: the
base remote's, or the fork's parent when the clone's only remote is a fork,
where a record naming the fork itself also agrees. When AGENTS.md has none and
the forge is one `gh` serves, offer a new one in an unmanaged section, however
this clone spells its remote. On any other forge, report that no record is
offered.

Read `references/audit.md` §forge-record and follow it. Derive the record from
the remote, or from a fork-only clone's parent, show it, and offer to add,
correct, or remove it. The record holds the host and slug only, never the
clone's remote URL, name, or alias. Treat this as **detect → report → offer to
write**, never a silent mutation, and never let a managed-block sync delete or
move it.

## Landing Record

During init and update, offer a landing record when AGENTS.md has none and
the forge record or base remote names a host `gh` serves. The record needs
no owner input beyond acceptance: approval rests on repository permission,
and the template's `write` floor is a default the owner may raise. Read
`references/audit.md` §landing-record for the template, existing-record
validation, and label check. Show the exact text before writing it beside
the forge and reviewer records as unmanaged project content. Offer to create
a missing landing label, showing the exact command first; never apply one.
Report drift; don't silently rewrite or move an existing record during a
managed-block sync.
