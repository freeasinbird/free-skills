# free-skills

free-skills gives AI coding agents the skills to run a software project's whole
loop, from planning an issue to cleaning up after the merge. You make the two
decisions that matter, shown as rounded steps:

```mermaid
flowchart LR
  pick([You pick the work]) --> pah[plan-and-handle]
  prop[standup, sprint, or fixit] -. proposes .-> pick
  goal[plan-goal] -. files tasks .-> pick
  pah -. plans with .-> pwu[plan-work-unit]
  pah -- opens a PR --> bab[babysit-pr]
  bab --> ok([You approve the merge])
  ok --> land[land-approved-prs]
  land -. cleans up with .-> mc[merge-cleanup]
  land -- hands back --> fix[fix-handed-back-prs]
  fix --> ok
```

Other skills cover multi-model review, measured improvement, and clear writing.
Each is a plain Markdown prompt that works in
[Claude Code](https://docs.anthropic.com/en/docs/claude-code),
[Codex](https://openai.com/index/introducing-codex/), and other agents that
load skills. Pick and install skills with one command:

```sh
npx skills add freeasinbird/free-skills
```

## Where to Start

- **In any repository:** ask your agent to "Write this plainly" on your next
  PR description, or say "Reflect on this session" after a rough one.
  Neither needs any setup.
- **To run the full loop:** ask your agent to "Make this project
  agent-ready" with [agent-setup](skills/agent-setup/). The planning,
  shipping, and landing skills read the rules and records it writes to your
  `AGENTS.md`.

## Skills

<!-- Grouped by job. Within a group, order skills by when you'd use them. -->

Start a skill by name, such as `/standup` in Claude Code or `$standup` in
Codex, or ask for it in your own words, like the phrases in the last column.
The Needs column lists what to have first; see [What You Need](#what-you-need).

### Set Up a Project

| Skill                                              | What it does                                                                                                                                                                                                 | Needs                                  | Say                             |
| -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------- | ------------------------------- |
| [agent-setup](skills/agent-setup/)                 | Writes an `AGENTS.md` of shared rules for branches, PRs, commits, and review, plus a PR template, contributor docs, and an optional decision log. Re-run it to sync the rules and audit the repo's settings. | Git; `gh` to audit the repo's settings | "Make this project agent-ready" |
| [license-philosopher](skills/license-philosopher/) | Suggests the copyleft license that fits what you're making (docs, library, app, or network service), adds the one you choose, and writes down why.                                                           | Nothing                                | "Add a license"                 |

### Plan and Build

Four of these (plan-and-handle, standup, sprint, and fixit) can start background
agents, so starting work with them needs an agent that can run them.

| Skill                                      | What it does                                                                                                                                                                                                                      | Needs                                                                                                                                                              | Say                                      |
| ------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------- |
| [plan-goal](skills/plan-goal/)             | Turns an outcome that takes several PRs into a proposal with "done when" checks, the full task list, and what depends on what, all checked against the code. Files the issues and a tracker once you approve, and starts nothing. | `gh`; agent-setup for the tracker format when the project has none; merge-cleanup to check the filed tracker                                                       | "Plan a goal: uploads survive a restart" |
| [plan-work-unit](skills/plan-work-unit/)   | Writes a work contract (goal, acceptance criteria, scope, non-goals) into one issue and posts an implementation plan grounded in the code. Stops before coding.                                                                   | `gh`; merge-cleanup for some dependency checks                                                                                                                     | "Plan #12"                               |
| [plan-and-handle](skills/plan-and-handle/) | Plans one or more issues, then gives each ready plan to its own implementer in an isolated checkout, a few at a time, each ending in a PR.                                                                                        | `gh`, background agents, and plan-work-unit; merge-cleanup for current tracker requests; trial-model to try a named model; place-work to follow your machine guide | "Plan and handle #12 and #14"            |
| [standup](skills/standup/)                 | Shows ready work, PRs to review, owner waits, and next moves, even without trackers. Runs only the actions you agree to.                                                                                                          | `gh` and merge-cleanup; plan-and-handle and plan-work-unit to start work; place-work for steps on other machines                                                   | "Standup"                                |
| [sprint](skills/sprint/)                   | Runs a standup, then keeps agreed work moving: starts each unit once what it waits on merges, until something breaks, a set time arrives, or you end it.                                                                          | standup, plan-and-handle, and what they need                                                                                                                       | "Sprint until 18:00"                     |
| [fixit](skills/fixit/)                     | Ranks open issues that no tracker lists by value against effort, bugs and chores by default or features on request, with the evidence for each score, and runs only the ones you pick.                                            | `gh` and standup; plan-and-handle and what it needs to run the list                                                                                                | "Fixit, top five"                        |
| [route-model](skills/route-model/)         | Recommends a model and effort for a task or review seat. Explains which preferences and available tools led to the choice without launching work.                                                                                 | Nothing                                                                                                                                                            | "Pick a model for this task"             |
| [place-work](skills/place-work/)           | Finds your machine-state command on `PATH` and follows its checkout's `docs/placing-work.md` before sending agent work to another machine. Without them, works here or asks.                                                      | Your machine-state command and its guide                                                                                                                           | "Send this work to another machine"      |

### Ship Pull Requests

| Skill                                              | What it does                                                                                                                                                             | Needs                                                                        | Say                            |
| -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------- | ------------------------------ |
| [visual-evidence](skills/visual-evidence/)         | Captures tight before/after screenshots of a UI change, checks them for sensitive data, and attaches them to the PR.                                                     | Chrome and Node 22+ for its capture script; `gh` 2.99+ or gh-imgup to upload | "Add before/after screenshots" |
| [babysit-pr](skills/babysit-pr/)                   | Watches a PR through CI and any automated reviewer, fixes red checks and clear-cut findings, and brings you only the judgment calls.                                     | `gh`                                                                         | "Babysit this PR"              |
| [land-approved-prs](skills/land-approved-prs/)     | Merges each PR you approved, one at a time, fixing only what a just-landed change requires, then cleans up. Anything that needs new work or a decision goes back to you. | `gh`, merge-cleanup, and a landing record in `AGENTS.md`                     | "Land the approved PRs"        |
| [fix-handed-back-prs](skills/fix-handed-back-prs/) | Rechecks each PR a landing batch handed back against the current default branch, asks you only your decisions, then reworks, verifies, and re-approves it.               | `gh`, land-approved-prs, and the same landing record                         | "Fix the hand-backs"           |
| [merge-cleanup](skills/merge-cleanup/)             | Tidies up after a merge: deletes the branch and its clean worktree, confirms the issue closed, and updates trackers.                                                     | `gh`                                                                         | "Merged, clean up"             |

### Evaluate and Improve

| Skill                                            | What it does                                                                                                                                                                                                                               | Needs                                                                                                      | Say                                            |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| [council](skills/council/)                       | Has independent reviewers from the models you name, or the two of Opus, Fable, and Neon your agent isn't running on, check a change or score candidates, and keeps only findings that hold up. Costly, so save it for changes that matter. | A way to run other models: a delegation tool or their CLIs                                                 | "Review this PR with a Neon 4 and Sol council" |
| [trial-model](skills/trial-model/)               | Hands one stage of real work to a candidate model, reviews what it produces, and logs how it did.                                                                                                                                          | A way to run the candidate: a delegation tool or its CLI; `gh` for issue and PR work; `jq` to keep the log | "Trial Gemini 4 Neon for implementation"       |
| [prepare-hill-climb](skills/prepare-hill-climb/) | Builds the score a climb will chase and proves it can tell better from worse beyond noise.                                                                                                                                                 | hill-climb; council to score by judgment                                                                   | "Set up scoring for build time"                |
| [hill-climb](skills/hill-climb/)                 | Improves code, prompts, or config against a proven score one hypothesis at a time, keeps only gains past noise, and delivers them as a PR.                                                                                                 | Git, and `gh` to open the PR; council to score by judgment; prepare-hill-climb to build the score first    | "Hill-climb test time to under 60 seconds"     |
| [reflect](skills/reflect/)                       | Mines a session for corrections and stumbles and proposes lasting fixes: a script or check first, a prompt edit last.                                                                                                                      | Nothing                                                                                                    | "Reflect on this session"                      |

### Write for People and Agents

| Skill                                          | What it does                                                                                                             | Needs   | Say                            |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ | ------- | ------------------------------ |
| [write-plainly](skills/write-plainly/)         | Makes replies, PRs, docs, and handoffs clear on the first read: the point first, short sentences, plain words.           | Nothing | "Write plainly"                |
| [refine-exposition](skills/refine-exposition/) | Revises explanatory or argumentative prose for flow without changing its meaning or voice, calibrating to your feedback. | Nothing | "Revise this chapter for flow" |
| [prompt-crafter](skills/prompt-crafter/)       | Writes, edits, and audits agent prompts such as `AGENTS.md`, `CLAUDE.md`, and skills, for Claude and Codex alike.        | Nothing | "Audit my AGENTS.md"           |

## Installation

### Quick Install

The [`skills` CLI](https://github.com/vercel-labs/skills) installs straight
from this repo (no clone) on macOS, Linux, and Windows:

```sh
npx skills add freeasinbird/free-skills                              # pick from the list
npx skills add freeasinbird/free-skills --skill license-philosopher  # a named skill
npx skills add freeasinbird/free-skills --skill '*'                  # every skill
```

It symlinks into your agent's skills directory; `npx skills update` keeps them
current, and `npx skills add --help` lists scope flags (`-g`, `-a`, `--copy`).

Some skills need others installed beside them. The Needs column names them, but
the simplest choice is to install every skill.

### What You Need

- **Git and `gh`:** Skills that change code or clean up branches need Git. The
  ones that list `gh` reach GitHub through the
  [GitHub CLI](https://cli.github.com). Sign in with `gh auth login`, using an
  account that can write to the repository.
- **Background agents:** plan-and-handle needs an agent that can start others
  in the background and learn when they finish. sprint needs it too, and so do
  standup and fixit when they start work.
- **A landing record:** A short section in the project's `AGENTS.md` that says
  how you approve a PR to land. agent-setup offers to write it.
- **Bash on macOS or Linux:** Most helper scripts are Bash. Installing works on
  Windows, but the scripts aren't tested there. Skills whose Needs entry starts
  with "Nothing" don't depend on a helper script.

### Where Agents Look

Install a skill by putting its `SKILL.md` directory where your agent looks for
skills:

- **Claude Code**: `~/.claude/skills/<name>/`
- **Codex**: `~/.agents/skills/<name>/`
- **Antigravity**: `~/.gemini/config/skills/<name>/`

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
