# Place Work Skill and Command-Lookup Trust Boundary

The `place-work` skill lets an agent in any repository resolve the user's
machine-state command on `PATH` to its checkout's `docs/placing-work.md` guide
and follow it before sending work to another machine. The contract lives in
issue #562. This note is mandatory under `AGENTS.md` because `find-guide.sh`
returns a file path whose contents the agent will follow as instructions.

## Decisions

- **Chose `PLACE_WORK_CMD` plus `${XDG_CONFIG_HOME:-$HOME/.config}/place-work/command`
  over repository or host-specific config.** Each person uses a different
  machine-state command, so hardcoding one name in a public skill is impossible.
  An environment variable (`PLACE_WORK_CMD`) fits shell sessions, while the XDG
  config file provides a fallback for desktop or non-login hosts that drop
  shell-profile exports. Reading the command name from repository files would
  let an untrusted checkout inject its own guide.
- **Chose strict bare-name validation and an absolute `PATH` requirement to
  enforce the command-lookup trust boundary.** `find-guide.sh` accepts one bare
  command name matching `^[A-Za-z0-9_][A-Za-z0-9._-]*$`, resolves it with
  `type -P`, and rejects non-absolute matches (blocking `.` and `::` `PATH`
  entries). Per the XDG Base Directory spec, it ignores a relative
  `XDG_CONFIG_HOME` and requires an absolute `HOME`, a regular file directly
  under `bin/`, and a readable regular file at `<checkout>/docs/placing-work.md`.

  Accepted residual risk: a checked-in environment file the user has trusted
  (such as direnv `.envrc`, a mise `[env]` section, or an agent host's project
  `env` setting) can set `PLACE_WORK_CMD`, `XDG_CONFIG_HOME`, or `PATH`. That
  includes shadowing helpers such as `dirname` or `readlink`. Reaching that
  vector requires the user to trust the repository's environment file, and an
  attacker who controls `PATH` or the environment already controls every
  command the agent runs.

- **Chose a bundled `find-guide.sh` using plain `readlink` (no `-f`) plus
  `cd -P` and `pwd -P` over inline `readlink -f`, `realpath`, or `python3`.**
  Plain `readlink` (without `-f`), `cd -P`, and `pwd -P` are provided by both
  BSD/macOS and GNU, while inline shell snippets in prompts drift across runs.
  A small Bash helper capped at 40 symlink hops behaves identically on macOS
  and Linux, pairs with a deterministic regression matrix, and keeps `SKILL.md`
  short while documenting the same lookup steps for direct-file use.
- **Chose integrating `place-work` into `plan-and-handle`'s `Choose the
Machines` for exclusions only, keeping it optional.** User requests for batch
  runs must still route to `plan-and-handle`, not standalone `place-work`.
  Loading `place-work` inside `Choose the Machines` when available lets batches
  honor guide exclusions and reasons while `plan-and-handle` keeps owning
  routes, live-load placement, caps, launches, and its unchanged fallback when
  `place-work` is absent or finds no guide.

Revisit when agent hosts share a standard, authenticated per-user configuration
store for machine placement that removes the need for a `PATH`-based symlink
lookup.

## Refute-First Pass

Ad-hoc probes in a scratch directory and one fresh-context reviewer tried to
make `find-guide.sh` return a guide the user didn't configure.

- **Confirmed and fixed:** a relative `XDG_CONFIG_HOME` resolved the config
  file against the current directory, usually a repository, so a repo file
  could supply the command name. The script now ignores a relative
  `XDG_CONFIG_HOME` and requires an absolute `HOME`. Matrix cases cover both.
- **Disproved by a check:** a command found through `.`, an empty entry, or a
  relative directory on `PATH` fails `not-found`. Names with `/`, a leading
  `.` or `-`, whitespace, CRLF, non-ASCII letters, or a second config entry
  fail `invalid-command`. A shell builtin name isn't found without a file on
  `PATH`. Dangling links, loops past 40 hops, and targets outside `bin/` or
  nested under it fail closed.
- **Allowed by decision:** a guide that is itself a symlink out of the
  checkout is followed, since the checkout's owner controls it. A trusted
  repository environment file that sets `PLACE_WORK_CMD`, `XDG_CONFIG_HOME`,
  or `PATH` stays the residual risk named under Decisions. The helpers
  `dirname`, `basename`, `readlink`, and `pwd` also resolve through `PATH`;
  whoever controls `PATH` already controls every command, so the script keeps
  the same helpers as `scripts/link-skills.sh`.
