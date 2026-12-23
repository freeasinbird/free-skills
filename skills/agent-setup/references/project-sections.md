# Project-Specific Sections

Use this reference while gathering the project-specific AGENTS.md content
during init or adoption, and in update mode when checking an existing
coordination, work-unit stage, post-merge obligations, or claim record, or a
worktree disposables file.

## §section-order

```text
1. Header/Intro                          (project-specific)
2. Decision Notes                        (managed: devlog;
                                          note-keeping profiles only)
3. Default Agent Finish Line             (managed: finish-line)
4. Context Discipline                    (managed: context)
5. Writing for Humans                    (managed: communication)
6. Code Comments and Docs                (managed: code-docs)
7. Tests                                 (managed: tests)
8. Build, Test, Run                      (project-specific)
9. [Other project-specific sections]     (project-specific)
10. Branches                             (managed: branches)
11. Pull Requests + Handing Off the PR   (managed: pull-requests)
12. Commits                              (managed: commits)
13. Definition of Done for an Increment  (managed: done)
```

## §guidance

During init or approved adoption, inspect project evidence before asking for
facts. Use supported facts in the proposed guidance without asking the owner
to repeat them. Ask the owner about missing facts and conflicting sources
before writing; name the sources when asking about a conflict. Profile and
policy choices still belong to the owner. Ordinary updates
preserve existing project-specific guidance.

If the project is too early for these decisions (fresh repo, no code yet),
write the canonical sections and scaffolding, leave placeholders for
project-specific sections (a TODO comment noting what to fill in), and move on.
The user can re-run in update mode once the project has shape.

Keep the project-specific payload lean: AGENTS.md is loaded whole into every
agent session, so its sections should hold rules that apply to most sessions.
Reference material (a format spec, API detail, a long gotcha catalog) belongs in
`docs/` behind a one-line pointer that names when to read it ("before editing
the parser, read `docs/format-spec.md`"), not inlined.

### Header/Intro

Write a one-paragraph intro: project name, pointer to the spec document
(usually README.md), and a sentence on what AGENTS.md covers. Also write
the canonical file rule into AGENTS.md (intro or CI subsection):
"CLAUDE.md is a pointer that imports AGENTS.md; edit AGENTS.md, never
the pointer."

### Build, Test, Run

- Detect language and build system from project files. If no code
  exists yet, leave this section as a placeholder and skip to
  scaffolding.
- Inspect manifests, local scripts or build targets, runtime pins, CI
  definitions, and project docs for build, test, run, lint, and format
  commands. Also gather targets, entry points, runtime versions, CI paths,
  and enforced constraints (e.g., "no force unwraps", "strict mode").
- Verify that command definitions and referenced paths exist and that the
  sources agree. Use file inspection and known non-mutating queries; a version
  or target-listing command qualifies only when its behavior is known to be
  non-mutating. Don't run full builds or tests merely to gather these facts.
- Distinguish facts verified from source from commands successfully executed.
  Report execution gaps without treating source-verified command definitions
  as missing facts.
- **Lint and format are required, not optional.** The workflow conventions
  depend on them: definition of done expects a successful build, passing
  tests, and clean lint and formatting; commits assume CI catches unformatted
  code. Use the tools found above. If none are established, help the user
  choose and configure one appropriate for the language (e.g., `swift-format`
  for Swift, `prettier` + `eslint` for JS/TS, `black` + `ruff` for Python,
  `rustfmt` + `clippy` for Rust). The goal is a single command that can lint
  and a single command that can format, both runnable in CI.

### Architecture Invariants (Optional)

- Ask: "What rules protect this codebase's structural integrity?"
- Each invariant states what it prevents and how it's enforced.
- Number them for stable cross-references.

### Conventions & Gotchas (Optional)

- Ask: "What non-obvious patterns or footguns should a new contributor know?"
- Framework traps, naming conventions, testing patterns, runtime quirks.

### Definition of Done: Project Checks

The managed `done` section includes a tool-agnostic expectation that the
build succeeds, tests pass, and lint and formatting are clean, followed by
a placeholder for project-specific verification steps. During init, fill the
`<!-- agents-md:project:done-checks -->` block with the project's actual
verification commands (build command, test command, lint/format command,
visual check method, schema round-trip if applicable).

## §work-contracts

Use these defaults: direct user-assigned work needs no issue; concurrent,
backlog, or cross-session work uses a tracker issue; agents do not self-select;
and neither an issue nor a claim authorizes work.

During init or adoption:

- Ask where persistent work contracts live on the project's forge.
- Ask whether those contracts include tracker issues that list work units.
  Use the answer for three things only: citing `docs/tracker-format.md` in
  the project's tracker text, finding the project's own **Startable now**
  rule or merge-order field, and the gate in
  `references/project-sections.md` §claim-record.
- Gather the post-merge obligations record
  (`references/project-sections.md` §post-merge-record) whatever that answer
  is, so the accepted record enters the step-5 write. Init step 6 scaffolds
  the `docs/tracker-format.md` it names.
- Ask whether the project separates planning, implementation, review, or
  integration into distinct stages with handoffs. Default to the single
  implementation workflow; record stages only when those handoffs are
  demonstrated or explicitly requested.
- Gather the available coordination evidence: plans, existing code,
  architecture documents, work-unit and PR history, and owner expectations.
  Treat a plan as evidence, never authority. Use
  `references/coordination-discovery.md` §evidence to grade the sources and
  `references/coordination-discovery.md` §shapes to choose the smallest model
  the evidence supports.
- With neither a credible plan nor a demonstrated coordination need, keep the
  landing baseline. Treat a speculative, uncorroborated plan the same way.
  Omit the coordination record unless the owner explicitly requests the
  fixed-field record from `references/coordination-discovery.md` §record; when
  requested, record the landing baseline. No record means the landing baseline,
  not missing content. Do not invent a lane, ownership map, graph, claim mechanism,
  or placeholder. The one exception is the claim record from
  `references/project-sections.md` §claim-record, written only after the owner
  accepts its offer.
- Look for a landing check here, before the AGENTS.md write. Read whether the
  base branch's required checks must pass on a branch updated to the tip
  (`references/audit.md` §required-checks), and ask the owner about a merge
  queue or land command. When required checks exist without that rule, offer
  to enable it now, so the write reflects the answer. Treat a setting you
  cannot read, or a question nobody answers, as absent, and say so.
- When the project has no landing check, report the gap as a setup finding.
  Write no coordination record and set no width because of the gap
  (`references/coordination-discovery.md` §shapes); merges repeat the
  base-moved recheck by hand until the check exists, one merge at a time,
  while development and PR starts stay parallel. Evidence for a richer model
  still gets its record under the next bullet.
- When evidence supports a richer model, write the fixed-field record from
  `references/coordination-discovery.md` §record in unmanaged content near the
  `Agent-setup profile:` line. For typed relations, stable named streams, or an
  integration spine, keep the long mechanics in project documentation and
  point to it from the record.
- Keep the shared contract separate from component ownership. When needed,
  distinguish start order, merge order, intentional stacking, and mutual
  exclusion, and cap recommended concurrency at realistic review and
  integration capacity.
- If concurrency is expected and the project already defines a forge-visible
  claim mechanism, keep it and record how abandoned or stale claims are
  released or superseded. Otherwise, when the project runs concurrent
  dispatch, offer the claim record from
  `references/project-sections.md` §claim-record explicitly; never write one
  unasked. A claim advertises occupancy only.
- Use `references/coordination-discovery.md` §freeside only to calibrate the
  evidence required for named streams and an integration spine. Never copy its
  lane names or project vocabulary as defaults.
- Ask whether an explicit project-specific policy permits agent
  self-selection. Without one, self-selection stays disabled.

In update mode, detect and report whether an existing coordination record has
all four fields. Preserve it as unmanaged content unless the owner explicitly
requests a field change. When the settings check finds no landing check,
report the gap and offer the check, but offer no record or width because of
the gap. When an existing record's only basis is a missing landing check,
such as a width-one fallback from an earlier setup, report it as obsolete and
offer to remove it. Remove it only when the owner accepts. Do not reassess an
established model while syncing canonical sections; topology reassessment is
a separate owner-assigned work unit under "Coordination Reassessment".

## §post-merge-record

Every project gets a post-merge obligations record in AGENTS.md, together with
the `docs/tracker-format.md` it names, whether or not it uses tracker issues
yet. The merge-cleanup skill refreshes a tracker after a merge only when the
record exists. A project's first tracker often arrives after setup, and
nothing adds the record then, so that tracker would go stale at its first
merge. Writing the record early is safe: until a tracker exists, zero
containing trackers is a valid result.

Use this template. The heading and the four bold labels are merge-cleanup's
fixed record format, so copy them exactly. A misspelled, missing, or repeated
label makes the record incomplete, and cleanup then stops tracker
reconciliation.

```markdown
### Post-merge obligations

- **Containing trackers:** every open tracker issue that lists the merged
  unit's verified closing issue under `## Units`. A closed tracker is never
  edited. Zero open containing trackers is a valid zero-work result. A unit
  with no closing issue has no containing tracker.
- **Refresh:** apply `docs/tracker-format.md` §refresh in each containing
  tracker, as one edit.
- **Detailed mechanics:** `docs/tracker-format.md`.
- **Report:** name newly unblocked units without claiming or starting them.
```

Keep a project's own rule. When the project already defines its own
**Startable now** rule or a merge-order field, name that rule's document in
**Refresh** beside the format's §refresh step, and point **Detailed
mechanics** at that document. The template defaults never override such a
rule. Take the document's path and the rule from the project; copy no other
project's names.

Write the record as unmanaged content beside the forge and landing records,
never inside a managed block, where a later managed-block sync would delete
it. Show the exact record text before writing it; the single step-5 write
includes the accepted record. A noninteractive run writes the defaults,
adjusted for any project rule found above, and names them in the summary.

In update mode:

- **Offer a missing record.** When AGENTS.md has no record, step 9 offers it,
  whether or not the project uses tracker issues yet, in the same decision as
  any offer of `docs/tracker-format.md` or its tracker-text citation. Write
  nothing without acceptance.
- **Keep the mechanics readable.** Write a record whose **Detailed
  mechanics** names `docs/tracker-format.md` only when that file exists or
  the owner accepts it in the same decision. A record naming a missing file
  makes cleanup report every merge incomplete, which is worse than no
  record.
- **Audit an existing record.** Report a repeated record, a missing or
  repeated field, or a **Detailed mechanics** value that isn't a
  repository-relative path to an existing file. Report it; never rewrite it.
  Step 7 lets the owner request a change.
- **Protect its location.** Step 5 resolves a record found inside a managed
  block before any refresh, as it does the forge and landing records.

## §claim-record

A project that runs concurrent dispatch can start one issue twice. Until a PR
links the issue, nothing on the forge shows that someone is already working
on it. A claim record closes that gap: a `## Claiming` section in AGENTS.md
that tells every agent how to mark an issue as taken and how to read the
mark.

Offer the record only when both gate conditions hold:

- **Concurrent dispatch.** One of these signals holds: the owner or the
  project's documentation says issues are dispatched in batches or that
  several workers pick from one backlog, or the project uses tracker issues
  that list work units. Without one, ask nothing and offer nothing. An owner
  statement or project text that work runs one unit at a time closes the
  gate, whatever signal holds. Never test for an installed skill.
- **No existing mechanism.** When the project already defines claim rules,
  preserve them and offer no template. Look in AGENTS.md, the coordination
  document it points to, and the project's other documentation, such as
  the README. The stale-claim question in
  `references/project-sections.md` §work-contracts still applies to them.

A serial project is offered nothing. No record means no claim rules, not
missing content: an open PR that links an issue is then the only sign that
it's taken.

Use this template. Agents read the section as prose, so the heading, the
bold lead words, and the comment marker are default wording, not a parser
contract. Say so when showing it, and let the owner reword it.

````markdown
## Claiming

A claim shows that a run is already working on an issue before its PR exists.
It only shows occupancy. Work still starts only from an explicit owner
assignment, and agents don't choose work for themselves.

- **Check occupancy first.** An issue is occupied when it carries the
  `in-progress` label and any of its claim comments hasn't expired, or when
  an open PR links it. The label with no unexpired claim comment isn't a claim.
  If another run occupies the issue, stop and report it.
- **Claim before you edit.** The agent that implements an assigned issue adds
  the `in-progress` label and posts one claim comment. A planner and a batch
  orchestrator never post, edit, or release a claim. A direct request with no
  issue has nothing to claim.
- **Use this comment shape.** Start with the marker so a reader can find the
  comment. Name the run or thread that holds the claim, and its branch. Give
  the expiry in UTC, <N> hours after posting:

  ```markdown
  <!-- work-claim:v1 -->

  **Claim:** <run or thread name>, branch `<branch>`
  **Expires:** <YYYY-MM-DDTHH:MMZ>
  ```

- **Reread after you post.** If another run's unexpired claim comment comes
  before yours on the issue, delete your comment, leave the label, stop, and
  report the other claim. If an open PR now links the issue, release your
  claim, stop, and report the PR.
- **Release the claim.** Remove the label and delete your claim comment when
  your PR opens. The open PR then marks the issue as taken, so link the issue
  from the PR. Release the same way when you stop without a PR. A comment
  left behind would still win the next run's reread until it expires. Keep
  the claim while you wait on an owner question.
- **Replace a stale claim.** A claim past its expiry no longer counts. The
  next assigned agent posts its own claim comment and leaves the label in
  place. A holder that needs longer edits the expiry in its own comment
  before that time passes. A holder rereads the issue before it resumes
  after a wait, extends, or releases. If its claim was replaced, it stops,
  leaves the label, and reports the newer claim. If its claim expired with no
  newer claim, it deletes its old comment and claims again with a new comment
  and the reread above before it resumes.
- **Why <N> hours.** <The owner's reason for this length.> The owner can
  delete a dead claim's comment at any time.
````

Settle these choices with the owner before showing the final text:

- **Expiry length.** The owner sets it. Suggest 24 hours: an implementer can
  wait overnight for the owner's answer, and a dead claim blocks the issue
  for a day at most. Whatever the length, it must cover a realistic run, and
  the record states why it was chosen.
- **Marker.** Keep the label when one owner's agents share a forge account,
  because an assignee can't tell those runs apart. Use the Assignees field
  in place of the label when several people work under their own accounts.
  The claim comment then also names the claimant's account, and the issue is
  occupied only while that account is assigned. Release, or losing to an
  older claim, removes that one assignment. Keep the claim comment and its
  expiry either way.
- **Label name.** Ask the owner whether the repository already uses an
  `in-progress` label for something else, such as a board status. If it
  does, agree on a dedicated claim label and use it in the record.
- **Open comments.** Tell the owner that on a public repository anyone can
  post the marker comment and block an issue until it expires. The blocked
  agent reports the claim, and the owner deletes the comment. Accepting the
  template accepts that risk.

The template covers implementation claims only. It reserves nothing while an
issue is being planned, so add no planning rule unless the owner asks for
one.

Write the record as unmanaged content, never inside a managed block, where a
later managed-block sync would delete it:

- **Default place.** Give the record its own section in AGENTS.md. Just
  before the managed Branches block is the conventional spot, since that
  block points agents at the project's claim.
- **Project mechanics document.** When the project keeps its coordination
  mechanics in a project document, as shapes 3 through 5 in
  `references/coordination-discovery.md` §shapes do, write the section
  there. AGENTS.md then carries only its pointer to that document.

Show the exact record text before writing it. The single step-5 write
includes an accepted record that belongs in AGENTS.md. A noninteractive run
writes nothing. When the gate holds, it names the skipped offer in its summary, because the expiry
length and the acceptance are both the owner's.

When the accepted record names a label, check that the label exists as
`references/audit.md` §claim-label describes.

In update mode:

- **Report the record.** Say whether the project defines claim rules, where
  they live, and how they treat a stale claim. Preserve existing rules
  verbatim, whatever their wording; step 7 lets the owner request a change.
- **Offer a missing record.** When the gate holds, step 9 offers the
  template. Every setup writes `docs/tracker-format.md` and the post-merge
  obligations record, so neither is evidence of tracker issues or of
  concurrent dispatch. Tracker issues that list work units still count, and
  the gate's serial rule still applies. Write nothing without acceptance.

## §worktree-disposables

The merge-cleanup sweep, and a landing batch's `--remove-landed`, remove a
merged branch's worktree only when removal deletes nothing anyone may want.
An ignored `.DS_Store` never holds a worktree; every other ignored file
does. On a project with a build, ignored build output can hold every
worktree. A committed `.worktree-disposables` file at the repository root
names the ignored paths that removal may delete.

Offer the file only when a build tool in use creates ignored output. There
is no default entry: with no such output, offer nothing. Suggest entries from
evidence, and show each with its source:

- **Ignored build output only.** Suggest a directory that `.gitignore`
  ignores and a build tool in use creates, such as SwiftPM's `.build/`,
  Xcode's `DerivedData/`, Python's `__pycache__/`, or Cargo's `target/`. Name the tool's evidence, such as `Package.swift` or
  `Cargo.toml`, and the `.gitignore` line.
- **Nothing people edit.** Never suggest a path where people keep notes,
  secrets, scratch, or local settings, such as `.env`, `.vscode/`, `notes/`,
  or `tmp/`. A tool's directory can mix both: SwiftPM's `.swiftpm/` holds
  package configuration such as mirrors, so never suggest it. Warn the owner that removal deletes everything under an entry.
- **Ignored paths only.** An entry counts only where the part it names is
  itself ignored, so declaring `notes/` doesn't cover `notes/private/`
  while only the latter is ignored. A directory whose own `.gitignore` holds
  only a `*` and comments, such as `.hypothesis/` or a uv `.venv/`, counts
  as ignored unless it's a repository. An untracked path is never disposable.

Use this form, one literal entry per line:

```text
# SwiftPM build output
.build/
```

Blank lines and lines that start with `#` are skipped. A name with no
interior `/`, such as `__pycache__/`, matches at any depth. A path with one,
such as `app/.build/`, is anchored at the worktree root. A trailing `/` means
directories only. Save the file with LF line endings. The sweep stops with
`STOP bad-record` rather than guess: it refuses globs, a leading `/` or `!`,
`.` and `..` components, any `.git` component, surrounding whitespace, a
carriage return, a NUL byte, and a file that isn't a regular file. Its
`--help` (`skills/merge-cleanup/worktree-sweep.sh` in the merge-cleanup
skill) gives the full grammar.

Show the exact file before writing it. With the accepted file, add this
one-line pointer as an unmanaged bullet beside the forge and landing records,
never inside a managed block, so a reader of AGENTS.md finds the file:

```markdown
- **Worktree disposables:** see `.worktree-disposables`.
```

In update mode:

- **Offer a missing file.** When the project has no `.worktree-disposables`
  and a build tool in use creates ignored output, step 9 offers one with the
  suggestions above. Write nothing without acceptance.
- **Audit an existing file.** Report an entry the sweep's grammar refuses,
  or a missing pointer. A dry run of the sweep reports a bad file as
  `STOP bad-record`. Report it; never rewrite the file. Step 7 lets the owner
  request a change.
- **Protect the pointer.** Step 5 moves a pointer found inside a managed
  block before any refresh, as it does the forge and landing records.

## §stages

When a project adopts distinct stages, record them in an unmanaged,
project-specific AGENTS.md section near the `Agent-setup profile:` line. That
section is one work-unit stage record and may contain several stage definitions
with the fields below; the individual stage entries are not separate records.
No stage record means the default single implementation workflow, not missing
content. Planning is optional; never create a planning stage merely because the
project uses tracker issues.

For new or revised policy:

- Give every stage definition one immediate child heading under the
  stage-record section. The unique child-heading text is the stage name, and
  its entry ends at the next immediate child heading or the stage-record
  section's end.
- Put shared record guidance before the first child heading so it cannot be
  mistaken for a stage.
- Under each stage heading, use each exact bold field-label bullet below once
  with a non-empty value. A value is non-empty only when its rendered inline or
  continuation text before the next exact field-label bullet or heading contains
  substantive policy. HTML comments do not count, and placeholder-only text such
  as `TODO` or `TBD` is empty.

Preserve a legacy single-stage record when each of the six fields appears
directly in a stage-specific section exactly once with a non-empty value. That
section heading is the sole stage's name, and all descendant headings are
content within that stage only when their subtrees contain no exact stage-field
bullet. If a descendant subtree does contain one, stop on an ambiguous mix of
direct legacy fields and a possible child entry.

A generic container heading,
such as `Stages`, `Work unit stages`, or `Work-unit stages`, does not supply a
name. Accept its six complete direct fields as one unnamed legacy stage only
when it has no descendant headings, and report the missing name as uncertainty.
Do not require an unrelated migration before update or reassessment.

Under a generic container, direct field bullets mixed with child headings have
ambiguous boundaries and need owner repair, as does a skipped-level heading
without an immediate child entry. A missing, empty, repeated, or duplicate-name
entry also needs repair. Deeper headings inside an immediate-child entry belong
to that entry. Never combine fields across entries to make one look complete.

For each adopted stage, record:

- **Activation:** the explicit assignment or event that begins the stage.
- **Allowed mutations:** the state the stage may change.
- **Required input:** the durable state that must exist before work begins.
- **Durable output:** the artifact that carries the result beyond the current
  chat or session.
- **Finish line:** the condition that completes the stage.
- **Transition:** how the finished output is handed to the next stage.

Use a tracker issue for a sequential handoff between agents or sessions, even
when it occurs within one short session. Keep its input and output in the issue
and its comments, never only in transient chat context. A completed plan,
issue, claim, or satisfied dependency does not authorize the next stage;
explicit assignment still does unless the project records a narrower
activation rule.

Adopt stages incrementally. A later update may add review or integration to an
existing planning and implementation record without changing the stages the
owner did not ask to revise. In update mode, detect and report whether an
existing record is either one complete legacy direct-field entry or gives every
uniquely named child-heading entry each of the six fields exactly once with a
non-empty value. Preserve it as unmanaged project content except for
owner-requested edits.

Adding a sibling stage to a legacy direct-field record requires a structural
migration:

- Propose an exact diff, ask the owner to name the existing stage when its
  container heading is generic, and obtain approval before creating that child
  heading and moving the existing six field bullets and their continuation lines
  beneath it verbatim.
- Classify every other direct line in the proposal as either shared pre-entry
  guidance or existing-stage content, preserve its text and relative order
  verbatim in that scope, and ask the owner to confirm each classification. Then
  add only the requested sibling.
- Without that approval, leave the record unchanged. Leave an absent record
  alone unless the owner explicitly requests stage adoption; then create only
  the requested stage definitions. Never fabricate a stage record or move it
  inside a managed block.
