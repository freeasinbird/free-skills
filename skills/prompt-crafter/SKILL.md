---
name: prompt-crafter
description: >-
  Write, edit, and review reusable agent prompts: system configuration
  payloads (CLAUDE.md / AGENTS.md style files, custom instructions) and
  pasteable chat instructions, for Claude, ChatGPT/Codex, and similar tools.
  Use when the user asks to author a new prompt payload, make a cross-cutting
  edit to shared prompt principles, review or audit existing prompts for
  adherence problems, align prompt variants across tools, or asks how well
  their agent config files actually work. Also use before handing off a new
  or substantially changed skill prompt (a SKILL.md or its reference files),
  and when the user mentions "prompt payload", "shared core", or "per-tool
  tail". Not for scaffolding AGENTS.md files or syncing managed workflow
  sections (the agent-setup skill's job), not for one-off conversational
  prompts, and not for API-level prompt engineering (tool schemas,
  application system prompts).
---

# Prompt Crafter

Own the craft of reusable prompt payloads: how to word, structure, split,
and verify instructions so the target model actually follows them. A payload
here is a prompt that ships and persists: a system configuration file
(CLAUDE.md, AGENTS.md, and equivalents), a pasteable chat-interface
instruction block (ChatGPT Custom Instructions, Claude personal
preferences), or a family of such variants kept aligned across tools. An
agent skill's prompt (its SKILL.md and reference files) is a payload too. The
skill covers three activities: authoring a new payload, making a
cross-cutting edit that spans several per-tool variants without breaking
their alignment, and reviewing or auditing existing payloads for the defect
classes that erode adherence.

The host project defines repo process (branches, PRs, decision logs);
authorized edits follow those conventions. API-level prompt engineering (tool
schemas, system-prompt design inside applications) is a different craft and
is out of scope.

## Core Model

Three ideas drive everything below; the references expand them.

- **Prompts influence agent behavior, but do not guarantee it.** The model
  weighs every sentence against everything else in context. Concise, clear,
  and unambiguous instructions work better than repetition or shouting.
- **Guarantees require enforcement.** Use a real gate, such as a hook or CI
  check, when compliance is mandatory.
- **Shared core plus per-tool tail.** When one principle set serves several
  tools, keep a byte-identical tool-agnostic core between explicit markers
  plus a per-tool tail. A core edit is one edit applied identically to every
  file, verified mechanically by extracting and diffing the core blocks.
  Chat variants are behaviorally aligned, not byte-identical; their
  alignment check is a behavioral diff, not a text diff.

The working knowledge lives in three references, loaded on demand:

- `references/defect-taxonomy.md`: The seven defect classes a review hunts,
  each with a live example and its fix pattern.
- `references/authoring-rules.md`: The writing rules, the per-tool tilt
  table with sources, and the shared-core pattern's consequences.
- `references/verification.md`: The mechanical check battery as
  copy-pasteable commands.

## Workflow: Review or Audit an Existing Prompt Set

Match the finish line to the requested operation. An audit or assessment alone
returns findings and draft wording. It does not edit payloads or mutate Git or
forge state, such as creating a branch, committing, pushing, or opening a PR.
Loading this skill or a host's default PR workflow does not authorize edits.

Taxonomy fixes describe draft wording during an audit. A cross-cutting finding
does not authorize switching to the editing workflow. An explicit editing
request authorizes scoped fixes without another general permission round;
the judgment and prior-decision boundaries below still apply.

1. **Load the prior decisions relevant to the payloads being reviewed.**
   Read the host project's authoring conventions, then any decision
   notes the current issue or PR links to or that name the payloads under
   review (search the project's decision log, where it keeps one, by
   affected path, topic, or decision name, not by chronology). Build an
   explicit prior-decision list, what was decided and why, and carry it
   into every later step, including any prompts you delegate.
2. **Read every payload in full**, plus the mechanical facts: character
   counts against any platform budget, greps for styles the payload bans in
   itself, and the core-parity diff for a shared-core family.
3. **Run the defect taxonomy** (`references/defect-taxonomy.md`) yourself,
   filing findings with severity, file, section, the concrete problem, and
   draft fix wording.
4. **Get an independent fresh-context critique, where your platform
   supports delegation.** If you can spawn a subagent (and session policy
   permits it), give it only the payloads, the authoring constraints, the
   prior-decision list, and the taxonomy as evaluation prompts; instruct
   it to critique adversarially and propose draft wording. Pass the requested
   operation and its editing limits too. Same-context
   self-review shares the blind spots that wrote the prompt; in practice
   this step has found the highest-severity defects. Where delegation is
   unavailable or needs permission you don't have, skip it and lean on an
   external reviewer (a bot or a human), or ask the user; never emit steps
   the running agent can't perform.
5. **Synthesize and filter on merits.** Not every finding ships: check each
   against the prior-decision list (see the recorded-decisions
   guardrail), the concision bar, and whether the fix's tokens
   earn their adherence. Fact-check any capability claim ("the agent can't
   do X", "this is a user-side control") against current vendor docs before
   acting on it.
6. **Surface the genuine judgment calls** to the user as options with a
   recommendation. Found in practice: delete inert rules versus keep them as
   notes-to-self versus move them to human-facing docs; which optional
   coverage additions earn inclusion. Do not silently make debatable
   changes. For authorized edits, complete independent clear fixes while
   unresolved choices await the user.
7. **Finish the requested operation.** For an audit, run the Completion
   Checklist below, then report severity, location, problem, and draft
   wording for every affected variant in scope. For authorized editing,
   apply the scoped fixes, run the same checklist, and ship per the host
   project's process.

   Audit checks use non-mutating modes only, including host formatters and
   linters from the verification reference. If a check has no such mode,
   report it as not run. Never use a write mode to complete an audit check.

## Workflow: Cross-Cutting Edit

1. State the principle once, tool-neutral: what, and why.
2. Decide its home. If it reads identically for every tool, it goes in the
   shared core, placed byte-identically in every file. If it genuinely
   diverges, it goes in each tail, worded per that tool's tilt
   (`references/authoring-rules.md`), never conflicting with the core.
3. If a chat variant exists, port the behavior within its budget using a
   compression donor (find the trim that funds the addition); afterwards run
   the qualifier-loss check from the taxonomy's cross-variant-drift class.
4. Run the Completion Checklist below.

## Workflow: Author A New Payload

1. Establish the target: which tool, which surface (synced config file
   versus pasted chat box), what character budget, and what sync mechanism.
   A payload ships verbatim: markers and comments included.
2. Write against the taxonomy inverted as a checklist: only
   agent-addressable rules; gates unambiguous and instanced; absolutes rare;
   one rule per bullet; rationale per the tool's tilt; no rule without a
   reader who can act on it.
3. If the payload joins an existing family, inherit the shared core
   verbatim and write only the tail.
4. Run the Completion Checklist below.

## Completion Checklist

Use this checklist internally within the scope of the request.

- **Read each payload in scope end to end** as its intended agent.
  Check for contradictions and instructions aimed at the wrong reader.
  A diff or lint result cannot replace this read.
- **Check every style rule** the payload sets for itself, including rules
  a text search cannot verify.
- **Follow each "see X" pointer.** Confirm the target answers what the
  pointer promises.
- **Check audit suggestions** against the whole payload, including its style
  and size limits, without editing the audited files.
- **Compare variants when present.** Check that shorter or tool-specific
  wording preserves conditions, exceptions, and safety limits.
- **Verify coverage.** Match each applicable check in
  `references/verification.md` to what you read or ran and its result.
  Complete any missing checks you can.
- **Report the evidence** as that reference requires, including what ran,
  what it showed, what you skipped, and why.

Reuse full reads and checks on unchanged versions. After an edit, reread
the changed payload in full and repeat the checks the edit affects.

## Guardrails

- **Respect recorded decisions.** A recorded owner decision is
  evidence, not a prohibition: never silently overturn one. If a
  finding conflicts with it, identify the prior decision, state which
  assumption or condition changed, and surface the proposed revision
  to the user instead of shipping it. Within an authorized editing scope,
  wording or formatting improvements that preserve the decision need no
  further permission.
- **Don't confuse repo config with payload.** The conventions governing
  work on the prompt repo are not part of any payload, and payload rules
  don't govern the repo.
- **Don't fix adherence with volume.** If a rule keeps being ignored, the
  answers are structure, placement, instancing, or a real gate; never
  repetition or shouting.
- **Don't delete on memory.** Any "the agent can't do X" or "the CLI no
  longer has Y" claim gets verified against current primary docs in the
  same session; CLI capabilities drift fast.
- **Don't grow capped prompts.** At-budget files change by swap only: every
  addition names the trim that funds it.
- **Don't ship a half-sweep.** Search every payload and variant in scope for
  a defect class found once. Audits report all instances with draft wording;
  authorized edits fix the class within the requested editing scope.
- **Read conventions from the host project, never embed them.** The
  prior-decision list, reviewer records, and shipping process differ
  per repo; this skill carries the craft, the host project carries its own
  decisions.
