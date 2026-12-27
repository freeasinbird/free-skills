# Behavior Export Contract

Issue #730 asks for a small export that lets another program reuse part of
land-approved-prs and merge-cleanup. The format is in
[docs/behavior-export.md](../docs/behavior-export.md). The first six choices
come from the issue and its plan; the agent made the rest while building the
check.

- **Tab-separated records over JSON.** Bash and `awk` read them directly, so
  the check adds no parser and no new runtime.
- **SHA-256 over git blob IDs.** A consumer that holds only the files can
  check them without Git.
- **A pinned commit over a manifest that names its revision.** A commit can't
  contain its own ID.
- **A text lint over an AWK parser.** A false rejection costs a reword. A
  missed construct could read a file or start a process.
- **A check with no generator.** It prints the expected digest and never
  rewrites a file, so an author sees each change.
- **Two skills only.** The check refuses an export anywhere else, so the
  format can't spread before two real uses prove it.
- **Every `>` is banned, not only one on a print line.** The plan's narrower
  rule missed a redirection, because a print statement can continue after a
  comma onto a line that has no `print`.
- **Banned words match anywhere, not only as whole names.** AWK reads
  `1system("x")` as a number followed by a call, so a whole-name match would
  miss it.
- **Refusal vectors may hold undeclared facts.** Otherwise no vector could
  prove that an evaluator refuses an unknown fact.

Three independent reviews of the draft reproduced its gaps before the first
push. Two changed the design:

- **A lint that can't finish stops the run.** A crashed lint first counted as
  clean, so the program that broke it still ran.
- **Guidance holds no run of four spaces.** Tracking list indentation missed
  indented code twice. The blunt rule costs nested lists and padded tables.

Two findings were allowed:

- **A program swapped between the lint and the replay would run unchecked.**
  Only a process that can already write the checkout could do that, and it
  could edit the check instead.
- **BWK `awk` runs a math built-in named without parentheses.** That does no
  input or output, and gawk and mawk refuse the program in replay.

The lint protects a consumer from a careless program and gives a reviewer a
short list of what to look for. It isn't a sandbox, and a consumer still pins
a commit it has reviewed.

Revisit when #731 or #732 needs a record kind the contract lacks, or when a
third skill needs an export.
