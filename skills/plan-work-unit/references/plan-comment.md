# Plan Comment

## §plan-comment

Use this shape when the project requires no plan-comment format of its own. A
project format wins; keep the required plan content inside it. This file fixes
the shape, not the content. Post One Current Plan in `SKILL.md` lists what each
part must contain, and it governs; the placeholders below prompt for those
elements rather than replace them.

Write the prose under each heading per Write the Contract and Plan Plainly in
`SKILL.md` (or §plain-writing-fallback below when write-plainly is
unavailable). Keep the headings and their order so a later task can find each
part. Replace the angle-bracket text.

```markdown
Plan for #<N>. The contract lives in <the authoritative record, such as "the
issue body">. This plan is an implementation aid; it does not change the
contract.

Grounded in <commit or platform revision> on <the declared planning base, or
the default branch when none is declared>.

## Startability

**Hold:** <reason, only when the report says "startable but I'd hold">

<Startable now (held or not), or blocked on #<M> until <event>. Name the
satisfied dependencies and the evidence that settled them. Name any
serialization or ordering rule in one sentence.>

## Change steps

1. <Edit `path/to/file`: what changes and why. Name the interface or contract
   this step changes.>
2. <Next edit.>

## Verification

- <Targeted check that shows the behavior works.>
- <Every standard check the project applies to this change: lint, format,
  build, and test commands, plus any generated-file or integration gate.>

## Risks and invalidation

- <Likely failure mode, and what it would break.>
- <Assumption, and what happens if it's wrong.>
- <Replan if `path/to/file` or <interface> changes after the grounding
  revision.>

## Finish line

<The project's implementation handoff endpoint, such as "an open, green,
review-ready PR." This planning operation does not start it.>
```

The `**Hold:**` line tells a later session not to start the unit. These rules
cover it in a project's own format too:

- **Exactly when you hold.** The plan has the line when the report's Status is
  `startable but I'd hold`, with the report's reason in the same words.
  Otherwise, leave the whole line out, as when the Status is `startable now`
  or `blocked on #M`.
- **First under Startability,** on one line of its own. A project format puts
  it first in its equivalent part, or right after the plan's opening when it
  has none.
- **Set when you post.** Never edit the line of a posted plan. Report the
  Handoff in `SKILL.md` covers a hold that changes after that.
- **A replacement plan starts clean.** Drop the old plan's line unless the new
  report holds too.
- **Quoting isn't holding.** A line inside a code block or a quote doesn't hold
  the plan, so never put a real one there, even when the format quotes that
  part. When a plan has to discuss the line, quote it in another part,
  never under Startability.

Write it so a fresh task can start from the comment alone. Keep confirmed
facts and assumptions in separate sentences. Leave alternatives and deferred
work out unless they block the unit.

The example below shows one filled step. It says what changes, where, and
what stays the same. It doesn't restate the issue in project-management
language.

```markdown
1. Edit `src/parser.ts`: replace the tokenizer behind `parse()`. The exported
   signature and output format stay the same.
```

## §outside-hold

Hold a unit when someone who can't write here opened its issue and its plan
changes what runs code or holds credentials. An implementer pushes its branch
to this repository, so CI runs the change before a person reviews it.

- **When to hold.** Hold when both are true:

  - The issue's author, the account that opened it, can't write here. Use the
    permission read in `references/outside-text.md` §outside-text: any result
    other than `admin` or `write`, or a failed read, means can't write.
  - Any change step edits, creates, deletes, or moves a sensitive path.

- **Never for a writer.** An issue opened by someone who can write here gets no
  such hold, whatever paths its plan touches. Comments never start this hold.
- **Five sensitive kinds.** Name each kind the steps touch by its bold name,
  in this order:

  1. **CI workflows:** CI pipeline definitions, such as files under
     `.github/workflows/`, and any script a workflow runs by its path,
     directly or through a manifest's named script.
  2. **Hooks:** git or agent hooks and their config.
  3. **Build or install scripts:** including a package's lifecycle scripts.
  4. **Dependencies:** dependency manifests, lockfiles, and vendored code.
  5. **Credential handling:** code or config that reads, stores, or sends
     credentials.

- **The reason's fixed form.** Write
  `opened by <login>, who can't write here, and the plan changes <kinds>`. Write
  each kind's name in lowercase except "CI", and join them as a list, such as
  "CI workflows and dependencies". The Status and the `**Hold:**` line use it
  word for word. When you'd also hold for another reason, put this form first
  and join the other after a semicolon.
- **A blocked unit keeps the hold for later.** Its Status stays
  `blocked on #M until <event>`, and its plan has no `**Hold:**` line, as the
  rules above require. Under Startability, right after the blocked sentence,
  add `Once unblocked, hold for the owner: <reason>.` The report's kickoff
  clause names both conditions, such as "after #M merges and you say to start
  #N". Once the blocker clears, that plan is invalid even though its reason
  still holds, because a held startable plan needs the `**Hold:**` line, so a
  later planning run replaces it.
- **Lifting works as for any hold.** The owner's words that name the unit lift
  it. This section adds no other way.

## §plain-writing-fallback

When write-plainly is unavailable, follow these rules instead:

- Lead with the point. Put the decision, blocker, or change first, and the
  reason after it.
- Keep a coherent thought connected, including its needed cause, contrast,
  or qualification. Split sentences when that helps the reader.
- Use ordinary words and active verbs: "edit," "run," "fix," not
  "remediate," "surface," or "make a determination."
- Cut agent jargon and process language. Say what changes, where, and what
  stays the same. Don't restate the issue in project-management terms.
- Name the exact path, command, or interface when the reader has to go there.
  Keep those identifiers exact.
- Keep every requirement, caveat, number, step, and relationship, including
  scope and whose actions or beliefs are described. Explain consequences
  from supplied context; don't invent facts or certainty.
- Cut empty repetition; keep parallel wording and stable terms when they
  help the reader follow the plan.
- Write for a fresh task. Restore the context a later reader needs; a chat
  reply can lean on the conversation, a plan comment can't.
