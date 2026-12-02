# Plugin Marketplaces for Claude Code and Codex

Issue #17 packages this repository as a plugin marketplace for Claude Code and
Codex, so users can install every skill and update with the client's own
command. The issue body holds the contract and the owner's layout decisions;
this note keeps them, and what the installs showed, next to the code.

## Decisions

- **Chose one plugin for the whole repository over one plugin per skill.**
  Skills call each other (plan-and-handle runs plan-work-unit,
  land-approved-prs runs merge-cleanup), and some read sibling files by
  relative path, such as `../merge-cleanup/tracker-refresh.sh`. A root-level
  plugin keeps the `skills/` tree intact. Per-skill plugins would split those
  paths across install directories.
- **Named the plugin `free-skills` and the marketplace `freeasinbird`.** The
  install ID is `free-skills@freeasinbird`, and skills load as
  `free-skills:<name>` in both clients. Neither name is on Claude Code's
  reserved marketplace list.
- **Chose `.codex-plugin/plugin.json` plus `.agents/plugins/marketplace.json`
  over the portable root `plugin.json`.** OpenAI's build guide now calls the
  root file the primary entry point and keeps `.codex-plugin/plugin.json` as a
  supported fallback. The issue named the fallback layout, and Codex 0.172
  installs it cleanly.
- **Chose no `version` field over a pinned release.** The project has no
  release process, so installs follow commits on `main`. OpenAI's submission
  page lists `version` as required in `.codex-plugin/plugin.json`, but the
  Codex CLI installs the plugin without one, and
  `codex plugin marketplace upgrade` still pulled a new skill commit into an
  installed copy.
- **Chose discovery over skill lists.** No manifest names a skill. Claude Code
  scans `skills/` because the marketplace entry has no `skills` field, which
  would replace that scan. Codex reads the `skills: "./skills/"` path.
- **Chose the Codex `url` source over a `./` local path.** OpenAI's guide
  gives the `url` form for a plugin at the repository root. Both forms
  installed every skill. The `url` form fetches upstream's default branch,
  so a fork or a marketplace added with `--ref` still installs the plugin
  from this repository's `main`.

## Revisit When

- Codex drops `.codex-plugin/plugin.json` or starts requiring `version`.
- The skills stop reading sibling skills' files, which would make per-skill
  plugins practical.
