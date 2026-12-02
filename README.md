# free-skills

free-skills gives AI coding agents the skills to run a software project's whole
loop, from planning an issue to cleaning up after the merge. You make the two
decisions that matter, shown as rounded steps:

```mermaid
flowchart LR
  pick([You pick the work]) --> pah[plan-and-handle]
  prop[standup, sprint, or fixit] -. proposes .-> pick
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

### Set Up a Project

| Skill                                              | What it does                                                                                                                                                                                                 | Say                             |
| -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------- |
| [agent-setup](skills/agent-setup/)                 | Writes an `AGENTS.md` of shared rules for branches, PRs, commits, and review, plus a PR template, contributor docs, and an optional decision log. Re-run it to sync the rules and audit the repo's settings. | "Make this project agent-ready" |
| [license-philosopher](skills/license-philosopher/) | Suggests the copyleft license that fits what you're making (docs, library, app, or network service), adds the one you choose, and writes down why.                                                           | "Add a license"                 |

### Plan and Build

Three of these (plan-and-handle, sprint, and fixit) start background agents,
so they need an agent that can run them.

| Skill                                      | What it does                                                                                                                                                                           | Say                                 |
| ------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------- |
| [plan-work-unit](skills/plan-work-unit/)   | Writes a work contract (goal, acceptance criteria, scope, non-goals) into one issue and posts an implementation plan grounded in the code. Stops before coding.                        | "Plan #12"                          |
| [plan-and-handle](skills/plan-and-handle/) | Plans one or more issues, then gives each ready plan to its own implementer in an isolated checkout, a few at a time, each ending in a PR.                                             | "Plan and handle #12 and #14"       |
| [standup](skills/standup/)                 | Checks every open tracker issue against live issues and PRs, reports what's done, underway, startable, waiting on you, or stale, and runs only what you approve.                       | "Standup"                           |
| [sprint](skills/sprint/)                   | Runs a standup, then keeps agreed work moving: starts each unit once what it waits on merges, until something breaks, a set time arrives, or you end it.                               | "Sprint until 18:00"                |
| [fixit](skills/fixit/)                     | Ranks open issues that no tracker lists by value against effort, bugs and chores by default or features on request, with the evidence for each score, and runs only the ones you pick. | "Fixit, top five"                   |
| [place-work](skills/place-work/)           | Finds your machine-state command on `PATH` and follows its checkout's `docs/placing-work.md` before sending agent work to another machine. Without them, works here or asks.           | "Send this work to another machine" |

### Ship Pull Requests

| Skill                                              | What it does                                                                                                                                                             | Say                            |
| -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------ |
| [visual-evidence](skills/visual-evidence/)         | Captures tight before/after screenshots of a UI change, checks them for sensitive data, and attaches them to the PR.                                                     | "Add before/after screenshots" |
| [babysit-pr](skills/babysit-pr/)                   | Watches a PR through CI and any automated reviewer, fixes red checks and clear-cut findings, and brings you only the judgment calls.                                     | "Babysit this PR"              |
| [land-approved-prs](skills/land-approved-prs/)     | Merges each PR you approved, one at a time, fixing only what a just-landed change requires, then cleans up. Anything that needs new work or a decision goes back to you. | "Land the approved PRs"        |
| [fix-handed-back-prs](skills/fix-handed-back-prs/) | Rechecks each PR a landing batch handed back against the current default branch, asks you only your decisions, then reworks, verifies, and re-approves it.               | "Fix the hand-backs"           |
| [merge-cleanup](skills/merge-cleanup/)             | Tidies up after a merge: deletes the branch and its clean worktree, confirms the issue closed, and updates trackers.                                                     | "Merged, clean up"             |

### Evaluate and Improve

| Skill                                            | What it does                                                                                                                                                                                                                               | Say                                            |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------- |
| [council](skills/council/)                       | Has independent reviewers from the models you name, or the two of Opus, Fable, and Neon your agent isn't running on, check a change or score candidates, and keeps only findings that hold up. Costly, so save it for changes that matter. | "Review this PR with a Neon 4 and Sol council" |
| [trial-model](skills/trial-model/)               | Hands one stage of real work to a candidate model, reviews what it produces, and logs how it did.                                                                                                                                          | "Trial Gemini 4 Neon for implementation"       |
| [prepare-hill-climb](skills/prepare-hill-climb/) | Builds the score a climb will chase and proves it can tell better from worse beyond noise.                                                                                                                                                 | "Set up scoring for build time"                |
| [hill-climb](skills/hill-climb/)                 | Improves code, prompts, or config against a proven score one hypothesis at a time, keeps only gains past noise, and delivers them as a PR.                                                                                                 | "Hill-climb test time to under 60 seconds"     |
| [reflect](skills/reflect/)                       | Mines a session for corrections and stumbles and proposes lasting fixes: a script or check first, a prompt edit last.                                                                                                                      | "Reflect on this session"                      |

### Write for People and Agents

| Skill                                          | What it does                                                                                                             | Say                            |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ | ------------------------------ |
| [write-plainly](skills/write-plainly/)         | Makes replies, PRs, docs, and handoffs clear on the first read: the point first, short sentences, plain words.           | "Write plainly"                |
| [refine-exposition](skills/refine-exposition/) | Revises explanatory or argumentative prose for flow without changing its meaning or voice, calibrating to your feedback. | "Revise this chapter for flow" |
| [prompt-crafter](skills/prompt-crafter/)       | Writes, edits, and audits agent prompts such as `AGENTS.md`, `CLAUDE.md`, and skills, for Claude and Codex alike.        | "Audit my AGENTS.md"           |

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

Some skills call others: plan-and-handle runs plan-work-unit; standup,
sprint, and fixit run plan-and-handle; and land-approved-prs runs
merge-cleanup. The simplest choice is to install every skill.

**Pick one install method.** A plugin install next to an `npx skills` or
symlinked copy loads each skill twice. Remove the other copies before you add
the plugin.

### Plugin Marketplace (Claude Code and Codex)

Claude Code and Codex can add this repository as a plugin marketplace named
`freeasinbird`. Its one plugin, `free-skills`, installs every skill and
updates with the client's own command. Skills arrive with the plugin's
prefix, such as `free-skills:write-plainly`.

**Claude Code:** add the marketplace and install the plugin in a session:

```text
/plugin marketplace add freeasinbird/free-skills
/plugin install free-skills@freeasinbird
```

From a shell, Claude Code 2.1.275 or later can do both in one step:
`claude plugin install free-skills --marketplace freeasinbird/free-skills`.
Run skills as `/free-skills:<name>`, such as `/free-skills:write-plainly`.

To update, refresh the marketplace, then the plugin, and run
`/reload-plugins` in an open session:

```sh
claude plugin marketplace update freeasinbird
claude plugin update free-skills@freeasinbird
```

Auto-update is off by default for third-party marketplaces. To turn it on,
open `/plugin`, go to the **Marketplaces** tab, select `freeasinbird`, and
enable auto-update.

**Codex:** add the marketplace, then install the plugin from the command line
or from `/plugins` in a session:

```sh
codex plugin marketplace add freeasinbird/free-skills
codex plugin add free-skills@freeasinbird
```

To update, upgrade the marketplace. This also refreshes the installed plugin:

```sh
codex plugin marketplace upgrade freeasinbird
```

Codex's plugin docs describe no auto-update setting, so run the upgrade when
you want new skills.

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
.claude-plugin/
  marketplace.json       # Claude Code plugin marketplace
.codex-plugin/
  plugin.json            # Codex plugin manifest
.agents/plugins/
  marketplace.json       # Codex plugin marketplace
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
