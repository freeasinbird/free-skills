# free-skills

free-skills provides open, platform-agnostic prompt skills for AI coding
agents.

Each self-contained skill teaches an agent a task, such as reviewing code or
setting up a project. A skill lives under `skills/` and uses `SKILL.md` as its
entry point. [Claude Code](https://docs.anthropic.com/en/docs/claude-code),
[Codex](https://openai.com/index/introducing-codex/), and other compatible
agents can load and run these prompts.

## Quick Install

The [`skills` CLI](https://github.com/vercel-labs/skills) installs straight
from this repo (no clone) on macOS, Linux, and Windows:

```sh
npx skills add freeasinbird/free-skills                              # pick from the list
npx skills add freeasinbird/free-skills --skill license-philosopher  # a named skill
npx skills add freeasinbird/free-skills --skill '*'                  # every skill
```

It symlinks into your agent's skills directory; `npx skills update` keeps them
current, and `npx skills add --help` lists scope flags (`-g`, `-a`, `--copy`).
For manual setup or linking every skill from a clone, see
[Installation](#installation).

## Skills

<!-- Listed alphabetically by skill name. Insert new skills in order. -->

| Skill                                              | Description                                                                                                                                                                                                                                      |
| -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [agent-setup](skills/agent-setup/)                 | Set up a project for agent-driven development: generates AGENTS.md with managed workflow sections, PR template, and repo scaffolding, with optional decision records (devlog) per profile                                                        |
| [babysit-pr](skills/babysit-pr/)                   | Babysit an open PR through CI and any automated reviewer, using a conductor where supported: fix red checks and clear-cut findings, surface judgment calls, and converge on a severity bar that rises with the rounds                            |
| [council](skills/council/)                         | Convene a panel of independent reviewers from as many model providers as the host reaches: state the cost first, stage members, count only confirmed findings, and score blinded candidates without a verdict                                    |
| [fix-handed-back-prs](skills/fix-handed-back-prs/) | Take a landing batch's handed-back PRs back to landable: recheck each against the current default branch, rework what it dictates, and ask the owner's decisions. Verify each one, and re-approve only on the owner's word in the session        |
| [fixit](skills/fixit/)                             | Rank a project's untracked bugs, chores, and measured optimizations by value against effort, show the owner the list with its evidence, then run only the issues the owner agrees to as one plan-and-handle batch                                |
| [hill-climb](skills/hill-climb/)                   | Improve an artifact toward a target score in measured attempts: agree a goal file with the owner, prove and freeze the check, keep only gains past noise with guards green, log every attempt, and deliver a PR                                  |
| [land-approved-prs](skills/land-approved-prs/)     | Land every PR the owner approved, one at a time under a forge-side lock: read each against what landed, rework only what a landed change dictates, merge, clean up, and hand back the rest. Then sweep landed branches' clean worktrees          |
| [license-philosopher](skills/license-philosopher/) | Apply the Free as in Bird licensing philosophy: suggests and adds the appropriate copyleft license (CC BY-SA 4.0, LGPL-3.0, MPL-2.0, GPL-3.0, or AGPL-3.0) based on the project type                                                             |
| [merge-cleanup](skills/merge-cleanup/)             | Clean up merged GitHub or compatible GitHub Enterprise PRs and reconcile project obligations, and sweep merged branches' worktrees; requires a shell with Bash, Git, required utilities, and authenticated GitHub CLI                            |
| [plan-and-handle](skills/plan-and-handle/)         | Plan one issue or a batch, listed or from a tracker, with one planner per unplanned unit, then hand each startable plan to an implementer in an isolated checkout, at most N at once, and report one status table                                |
| [plan-work-unit](skills/plan-work-unit/)           | Turn an assigned issue into a workable unit: complete the authoritative work-contract record and one code-grounded implementation plan, then stop before claiming or implementing it                                                             |
| [prepare-hill-climb](skills/prepare-hill-climb/)   | Prepare a climb's check before hill-climb runs: choose the metric and target, build a program, reference, or council check, prove and freeze it, map its blind spots, and leave a draft goal file and proof record                               |
| [prompt-crafter](skills/prompt-crafter/)           | Write, edit, and review reusable agent prompt payloads (CLAUDE.md / AGENTS.md content, skill prompts, chat instructions) for Claude and ChatGPT/Codex: taxonomy-driven audits, cross-tool alignment, and a mechanical verification battery       |
| [refine-exposition](skills/refine-exposition/)     | Revise explanatory prose for natural reading while preserving meaning: calibrate from author feedback, work section by section, and make a targeted second pass                                                                                  |
| [reflect](skills/reflect/)                         | Turn a session's corrections and stumbles into durable fixes: keep only lasting lessons, route each to a script or check first, a skill trigger second, and prose last, and change nothing before approval                                       |
| [sprint](skills/sprint/)                           | Keep agreed work moving after a standup: list the units that would follow, then start each one when what it waits on has merged, until a stop, an end time, or the owner ends it                                                                 |
| [standup](skills/standup/)                         | Hold one project's standup over its open trackers: survey them read-only against live claims and PRs, report what's done, underway, startable, and drifted, then run only the numbered actions the owner agrees to                               |
| [trial-model](skills/trial-model/)                 | Trial a candidate model on one stage of real work: the lead reviews its plan or diff over up to three rounds, fixes what the candidate can't, and records the result in the transcript and a local ledger                                        |
| [visual-evidence](skills/visual-evidence/)         | Capture tight, deterministic before/after screenshots of a UI change for PR reviewers, or take ones that already exist, then review and upload them with `gh --attach`, falling back to an installed gh-imgup                                    |
| [write-plainly](skills/write-plainly/)             | Write prose a busy reader understands on the first pass: lead with the point, short concrete sentences, ordinary words and contractions, direct about disagreement and uncertainty; for replies, PRs, issues, plans, reviews, handoffs, and docs |

## Installation

Install a skill by putting its `SKILL.md` directory where your agent looks for
skills:

- **Claude Code**: `~/.claude/skills/<name>/`
- **Codex**: `~/.agents/skills/<name>/`
- **Antigravity**: `~/.gemini/config/skills/<name>/`

The [quick install](#quick-install) above is the easiest path; use the methods
below for manual setup or a git-tracked local clone.

### Manual Install

Copy or symlink the skill directory into your agent's skills location. A
symlink from a clone will track upstream changes. You can instead point your
agent at `SKILL.md` and ask it to follow the file.

This example links one skill into Claude Code from a clone. Create the skills
directory first because a fresh setup may not have one:

```sh
mkdir -p ~/.claude/skills
ln -s "$PWD/skills/license-philosopher" ~/.claude/skills/license-philosopher
```

### Convenience: Link Every Skill From a Clone (macOS / Linux)

Use `link-skills.sh` if you don't want Node or prefer symlinks from a local
clone. The helper links every skill into Claude Code, Codex, and
Antigravity. It uses `~/.claude/skills`, `~/.agents/skills`, and
`~/.gemini/config/skills`, so one `git pull` refreshes all three:

```sh
git clone https://github.com/freeasinbird/free-skills.git
cd free-skills
scripts/link-skills.sh --dry-run   # preview the changes
scripts/link-skills.sh             # create the symlinks
```

Re-run it after a `git pull` that adds or removes skills. Pass `--adopt` to
replace an earlier copied install with a tracking symlink; see
`scripts/link-skills.sh --help` for all options.

## Repository Layout

```text
skills/
  <skill-name>/
    SKILL.md             # Skill prompt (required entry point)
    references/          # Supporting material (optional)
    ...
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

This work is licensed under [CC BY-SA 4.0](./LICENSE).

See [LICENSING-PHILOSOPHY.md](./LICENSING-PHILOSOPHY.md) for why we chose this license.

---

A [Free as in Bird](https://freeasinbird.com) project.
