# Behavior Export Contract

This is contract version 1. A behavior export lets another program reuse part
of a skill's judgment without running the skill. It holds trusted guidance,
small deterministic evaluators, the names of the facts and operations they
use, and test vectors.

Only two skills may have an export: `land-approved-prs` and `merge-cleanup`.
A skill's own files stay authoritative for anyone who runs the skill. An
export ships inside the skill's directory, so installing the skill installs
it. land-approved-prs needs its export: `list-ready.sh` runs the readiness
evaluator to decide which PRs are ready.

`scripts/check-behavior-export.sh` enforces the rules here that a check can
see. It's a contributor tool: someone who only uses a skill never runs it, and
it needs only Bash, `awk`, and `shasum` or `sha256sum`. A synthetic sample in
`scripts/fixtures/behavior-export/sample/` shows every part of the format.

## Layout

An export lives inside its skill's directory, so copying or linking the
directory carries all of it:

```text
skills/<skill>/
  SKILL.md
  export/
    manifest.tsv     # Lists everything else in export/
    guidance/        # Markdown for a reader to follow
    evaluators/      # One AWK program per evaluator
    vectors/         # Facts and the expected output
```

Only `export/manifest.tsv` has a fixed name. The manifest lists every other
file under `export/` by its exact path, and an unlisted file is an error.

## Pinning a Revision

A manifest can't name the commit that contains it. A consumer pins one full
commit ID and reads the manifest and every listed file at that commit. Before
using a file, it checks the file's digest against the manifest. It never mixes
files from two commits, and never follows a branch or tag in place of the
pinned commit.

## The Manifest

The manifest is printable ASCII with one record per line. Tabs separate the
fields, and no field is empty. There are no comments or blank lines. A record
kind that isn't in this table is an error.

| Kind            | Fields after the kind                                                           | How many    |
| --------------- | ------------------------------------------------------------------------------- | ----------- |
| `contract`      | `1`, the version of this contract                                               | One         |
| `skill`         | The skill's directory name                                                      | One         |
| `source`        | `freeasinbird/free-skills`                                                      | One         |
| `license`       | `CC-BY-SA-4.0`, the license in [LICENSE](../LICENSE)                            | One         |
| `compatibility` | The export's compatibility version                                              | One         |
| `fact`          | ID, meaning                                                                     | One or more |
| `operation`     | ID, meaning                                                                     | One or more |
| `guidance`      | ID, path, digest                                                                | One or more |
| `evaluator`     | ID, version, path, digest, required fact IDs joined by commas                   | One or more |
| `vector`        | ID, evaluator ID, exit status, facts path, digest, expected output path, digest | One or more |
| `view`          | ID, standalone file path, guidance ID                                           | Any number  |

- **Attribution:** The `source` and `license` records carry it. Anyone who
  shares the export or a changed copy keeps both and follows the license.
- **IDs:** An ID starts with a lowercase letter and holds only lowercase
  letters, digits, and hyphens. It's unique within its kind.
- **Versions:** A version is a whole number from 1 up, with at most nine
  digits.
- **Digests:** A digest is `sha256:` and 64 lowercase hex digits, taken over
  the file's exact bytes.
- **Paths:** A path is relative to the skill's directory. It holds only ASCII
  letters, digits, `.`, `_`, `-`, and `/`. It's never absolute, no segment is
  `.` or `..` or starts with `-`, and it never passes through a symlink.
- **Separate channels:** A file serves as guidance, an evaluator, facts, or
  expected output, never two of them. Vectors may share a file of the same
  sort.
- **Listed files:** Each one is a regular file that isn't executable, holds
  no control character except tab and line feed, and ends in a line feed
  unless it's empty.

## Guidance

Guidance is plain Markdown that a person or an agent reads. It tells the
reader how to judge, and never carries anything to run. A guidance file:

- **Holds no code block.** This bans fences, tabs, and any run of four spaces.
  Keep lists one level deep, and use prose in place of a padded table.
- **Holds no raw HTML, web or email address, or link definition.** This bans
  every `<`, `@`, `://`, and `www.`.
- **Links only to listed guidance.** A link is inline, with its whole target on
  one line. The target is relative to the file that holds it.

An operation ID in guidance or output is only a name. Listing an operation
grants no permission to perform it.

## Evaluators

An evaluator is one AWK program. It turns facts into a decision, and it can't
reach a file, the network, the environment, or another process. Run it
directly, with no shell, no other argument, and an otherwise empty
environment:

```sh
LC_ALL=C awk -f <program>
```

### Facts and Output

Facts arrive on standard input and the decision leaves on standard output.
Both use one `id<TAB>value` line per entry:

- **Values:** Inside a value, write a backslash as `\\`, a tab as `\t`, a line
  feed as `\n`, and a carriage return as `\r`. Any other backslash sequence is
  malformed.
- **Bounds:** Facts and output each hold at most 1,048,576 bytes and 1,000
  lines. The caller refuses larger facts, or facts with a raw control
  character, before it runs the program. It also stops reading output at the
  bound and discards the result.
- **Decision:** The first output line is `decision` and its value. No other
  line uses that ID.
- **Operations:** An `operation` line names one declared operation. The
  skill's guidance explains any other output line, such as a reason.
- **Success:** The program exits 0.
- **Invalid facts:** A malformed, unknown, duplicate, or missing fact makes the
  program print only `decision<TAB>invalid-facts` and exit 3.

Any other exit status, or output that breaks these rules, is a failure with no
decision. A caller collects facts itself and vouches for them; the program
can't tell whether a fact is true. In a standalone skill, only the skill's own
Bash and `gh` code collects them.

### Language Profile

A program is printable ASCII, plus tabs and line feeds. It uses POSIX AWK that
behaves the same in BWK `awk`, gawk, and mawk.

- **Built-in functions:** Use only `length`, `substr`, `index`, `split`,
  `sub`, `gsub`, `match`, `sprintf`, `int`, `tolower`, and `toupper`. A
  program may also call functions it defines, with `function` starting the
  line.
- **Banned text:** The check rejects `system`, `getline`, `close(`, `fflush`,
  `ENVIRON`, `ARGV`, `ARGC`, `SYMTAB`, `FUNCTAB`, `PROCINFO`, `rand`, and `@`.
- **Banned operators:** The check rejects `>`, a `|` outside `||`, and a
  backslash that ends a line, even with spaces after it. Write `b < a` for "a
  is greater than b."
- **Numbers before calls:** Put a space or operator between them. AWK reads
  `1e3f(x)` as a number and a call.

The check reads the whole text, strings and comments included. It therefore
rejects some harmless programs, such as one with `operand` in a comment or a
word before a parenthesis in a string. Reword those. In a string, write
`\076` for `>` and `\174` for `|`.

The check doesn't prove a program portable. It sees a built-in only when a
parenthesis follows the name, though BWK `awk` also runs one without. Avoid regular expression
intervals, such as `{2}`, and an empty separator in `split`. Vectors must
replay the same under every interpreter the suite finds.

## Vectors

A vector pairs a facts file with the exact output and exit status they must
produce. Every evaluator has at least one vector that exits 0 and one that
exits 3. A vector that exits 0 supplies exactly the facts its evaluator
requires. A vector that exits 3 may hold any mistake, including an undeclared
fact. The check compares output byte for byte.

## Views

A view repeats a guidance file inside a standalone file, such as `SKILL.md`,
so both readers get the same words. The guidance file is the source. The
standalone file marks the region with two lines, and one blank line separates
each marker from the text:

```markdown
<!-- behavior-export:begin <view-id> -->

The guidance file's exact text.

<!-- behavior-export:end <view-id> -->
```

The standalone file holds no control character except tab and line feed. A
view has no digest, because the check compares its text with a file that has
one. Avoid links in guidance that has a view: the same relative target
resolves differently from the standalone file.

## Changing an Export

A consumer accepts an export once, as an integration, for one contract version,
one compatibility version, and one set of facts, operations, and evaluators.
A new pinned commit needs no new integration while all of those stay the same.

| Change                                                     | Version to raise                   | New integration |
| ---------------------------------------------------------- | ---------------------------------- | --------------- |
| Guidance wording or judgment within the same capabilities  | None                               | No              |
| A new vector for an unchanged evaluator                    | None                               | No              |
| Any byte of an evaluator                                   | The evaluator's                    | Yes             |
| A fact or operation added, removed, or given a new meaning | Compatibility                      | Yes             |
| What a gate means, or which effects a decision may lead to | Compatibility                      | Yes             |
| An existing vector's expected result                       | Compatibility, and the evaluator's | Yes             |
| The format in this document                                | Contract                           | Yes             |

Guidance can't grant an effect or change a gate. If new wording would do
either, treat it as that change. The check doesn't compare revisions, so
review enforces the versions. A consumer finds a changed evaluator by its
digest, whatever its version says.

## Checks That Always Run

An evaluator's result is advice. It replaces none of the guards below, which
run whether a skill works alone or shares an export with a supervised
consumer.

In [skills/land-approved-prs/SKILL.md](../skills/land-approved-prs/SKILL.md):

- **Readiness Filters:** `list-ready.sh` decides which PRs are ready from
  evidence it reads itself.
- **The Lock:** One lander runs per repository, and only the owner frees a
  stale lock.
- **Acting on Each Stop:** No result bypasses an engine guard with force, a
  reset, or a manual merge.
- **The Rework Rule:** Rework happens only when the landed change dictates it,
  and pushes with a lease on the pinned head.

In [skills/merge-cleanup/SKILL.md](../skills/merge-cleanup/SKILL.md):

- **Run the Guarded Cleanup:** The script pins the merged PR's facts, keeps a
  dirty worktree, and deletes the remote head only under a lease.
- **Reconcile Project Obligations:** Only known containing trackers change,
  after a fresh read of every input. The
  [tick rule](../skills/agent-setup/references/tracker-format.md) for Exit
  bullets still applies.

A supervised consumer that performs an operation itself needs its own
equivalent of each guard. An export doesn't supply one.
