# Check Branch Names With a Project-Named Script

free-skills now has `scripts/check-branch-name.sh`, which checks one branch
name against the Branches rule in `AGENTS.md`. `plan-and-handle` tells
planners and the orchestrator to run "the project's branch-name command"
instead of judging the name by eye. This note is mandatory: the planner's
`Branch:` line is delegate output that now reaches a command, and the new
`plan-and-handle` text is a cross-project prompt decision (#589).

## Decisions

- **Named the command by role, not path.** `plan-and-handle` runs in
  projects with other branch rules, so it names whatever command the
  project's instructions name for checking one branch name. It falls back to
  reading when there is none, no shell, or an exit other than 0 or 1.
  free-skills names its script in the Build, Test, Run section of
  `AGENTS.md`. Rejected: bundling a free-skills rule in the skill, which would
  reject valid names in other projects.
- **Kept the safe shape first, by reading, for both callers.** The
  orchestrator and the planner run the command only on a name that already
  passed the safe shape's characters, as one argument. The safe shape holds
  no quote, space, or shell character, so issue text can't escape the
  quotes. A name outside the safe shape still reaches no command. The script
  also checks the safe shape first, so it fails closed on a raw name.
- **Narrowed "run nothing with" the planner's slipped name.** The
  2026-12-01 fallback ran nothing with a planner's name that broke only the
  project's rule. The branch-name command is now the one exception, since
  that name already passed the safe shape.
- **Copied the safe shape instead of sourcing it.** `scripts/` shouldn't
  depend on a skill's internals. The two copies of `branch_shape_error` must
  change together; two copies don't yet justify a shared helper.
- **Left owner segments unsupported.** The rule says exactly one slash, so
  `bnw/feat/...` fails, as the issue's non-goals state. The Branches block
  allows an owner segment when several people or agents work in parallel, so
  a planner that uses one gets the rule-built fallback.
- **Assumed lowercase ASCII kebab-case words.** A slug word is letters and
  digits only, lowercase.

## Evidence

In the 2026-12-01 fixit batch, #454's planner wrote `test/land-eval-coverage`
and then `chore/land-eval-run-id-retarget`, breaking the type rule and then
the word count. Both now fail the script with the rule they break.

## Refute-First Findings

A fresh-context reviewer tried to prove the change wrong before commit, and
a prompt-crafter audit read the `plan-and-handle` text.

- **Confirmed and fixed:** the planner brief ran the command without a
  safe-shape step, so a title with a quote, such as "Don't break it", could
  end the single quotes early. The brief now checks the characters by
  reading first. Also fixed: the brief had no exit when the command failed
  to run; "branch check" named both the whole check and the command; the
  command's contract (one name as its only argument) was unstated; single
  quotes assumed a POSIX shell; and the `branch-line-shell-characters` eval
  named no command, so its new forbidden action couldn't fire.
- **Disproved:** the copied `branch_shape_error` matches
  `wait-for-handoff.sh` line for line. A safe-shaped name can't break out of
  single quotes or be read as an option (`-x` and `--help` fail the shape).
  macOS bash 3.2 passes the matrix; CI runs it on Linux.
- **Allowed by decision:** the script accepts ticket numbers and dates in a
  slug, which the Branches rule asks agents to omit. That part of the rule
  isn't mechanically checkable without false failures.

## Revisit When

- The managed Branches block changes. The script and its tests must change
  in the same PR, since the script hard-codes the rule.
- `wait-for-handoff.sh` changes its safe shape, or a third copy appears.
- Downstream projects want the script, which would mean shipping it through
  `agent-setup` scaffolding.

Related note: `2026-12-01-2250-planner-branch-fallback.md`, whose fallback
for a planner's slip stays in place.
