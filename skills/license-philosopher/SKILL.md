---
name: license-philosopher
description: >-
  Apply the Free as in Bird licensing philosophy to a repository: selecting
  and adding the appropriate copyleft license (CC BY-SA 4.0, LGPL-3.0, MPL-2.0,
  GPL-3.0, or AGPL-3.0) based on the type of work. Use this skill when the
  user asks to "add a license", "set up licensing", "apply the licensing
  philosophy", "add LICENSING-PHILOSOPHY.md", "choose a license for this
  project", or wants to license a project under a copyleft license matched
  to whether it's a knowledge artifact, library, application, or network
  service. Also use when the user mentions "Free as in Bird licensing" or
  asks about which copyleft license fits their project type.
---

# License Philosopher

Apply the Free as in Bird licensing philosophy to a repository. The
philosophy matches the license to the type of work: knowledge stays
free, and what you build with it is yours. This skill produces:

1. Full license text in new files, or the existing files kept unchanged. A
   replacement also removes or updates the old license's files and notices
   that the user approves.
2. A `LICENSING-PHILOSOPHY.md` explaining why this license was chosen
3. A license section in the README linking to both

Use this skill when a repository needs a license under this philosophy or the
user asks for one.

Follow six steps:

1. Check for an existing license.
2. Suggest a license and ask the user to choose.
3. Write new license files and reconcile superseded ones, or retain existing
   ones.
4. Add `LICENSING-PHILOSOPHY.md`.
5. Update the README.
6. Report what changed.

## License Selection Criteria

Analyze the repository to understand what type of work it is. The
license follows from the project type:

| Project type                 | License      | Fetch key      | Signals                                                                                                             |
| ---------------------------- | ------------ | -------------- | ------------------------------------------------------------------------------------------------------------------- |
| Knowledge artifacts          | CC BY-SA 4.0 | `cc-by-sa-4.0` | Mostly markdown, prompts, documentation, patterns, agent skills, templates, educational content                     |
| Libraries (dynamic-link)     | LGPL-3.0     | `lgpl-3.0`     | Imported as a dependency in a dynamic-link or import-based ecosystem (Python, JVM, C/C++); relinking is satisfiable |
| Libraries (static-link)      | MPL-2.0      | `mpl-2.0`      | Imported as a dependency where static linking or bundling is the norm (Rust, Go, bundled JavaScript, mobile SDKs)   |
| Local applications and tools | GPL-3.0      | `gpl-3.0`      | CLI entry point, desktop app, local tool; users download and run it on their machine                                |
| Network services             | AGPL-3.0     | `agpl-3.0`     | Server entry point, HTTP routes, WebSocket handlers, deployed and accessed over a network                           |

Fetch keys identify canonical texts, not exact project declarations. Both
`-only` and `-or-later` belong to the supported GNU v3 families. For example,
`GPL-3.0-only` is supported even though its fetch key is `gpl-3.0`.

For libraries, default to LGPL-3.0. Use MPL-2.0 where static linking or
bundling is the norm (Rust, Go, bundled JavaScript, mobile SDKs) and makes
relinking burdensome. Static linking can comply with LGPL; distributing
materials for relinking adds work. This preference concerns compliance
burden, not enforceability.

When classifying, look at:

- The repository's README and stated purpose
- File types and directory structure
- Package manifests (package.json, Cargo.toml, pyproject.toml, go.mod, etc.)
- Entry points (main files, bin scripts, server files)
- How users are expected to consume the project

## Steps

### 1. Check for Existing License

Look for existing license files: `LICENSE`, `LICENSE.md`, `LICENSE.txt`,
`COPYING`, or similar, including LGPL companion files. Read project license
notices, README declarations, and package metadata to identify the exact
expression, including GNU version policy. Canonical text alone doesn't choose
between `-only` and `-or-later`.

Record the expression, its supporting evidence, and each item's actual path
and role:

- Each license file and companion file for the project's own license. For
  LGPL, distinguish the GPL base text from the LGPL permissions. Leave
  vendored and third-party license files, such as `vendor/foo/LICENSE` or
  `THIRD_PARTY_LICENSES`, out of this record.
- Each project notice, such as `NOTICE`, with the expression it declares.
- Each package-metadata license field, such as `license` in `package.json` or
  `pyproject.toml`, or `license-file` in `Cargo.toml`, with the expression or
  file it declares.

Carry this record and the user's keep-or-replace choice through the remaining
steps.

### 2. Suggest a License

#### Recommendation

Analyze the repository and recommend a license. Include:

- What type of project you think this is, and why
- Which license that maps to
- A brief note on what the license means in practice for this project
- If an existing license was found, mention it and how your suggestion
  compares

#### Ask the User

Present all five options and ask the user which they'd like to use. Frame your
analysis as a suggestion. The user may have context you don't, such as a
library that will soon become a standalone tool or a CLI that's really a
network service wrapper.

Accept their choice without pushback. Confirm before replacing an existing
license, and name each existing file the new bundle will overwrite.

A replacement is any switch away from a license in the step 1 record, whether
a file declares it or only a notice or metadata field does. On a replacement,
before fetching or writing anything, list the superseded items from the step
1 record. A superseded item is:

- A license or companion file of the replaced license at a path the new
  bundle doesn't write. It still counts when it holds text the new bundle
  reuses, such as GPL base text in `COPYING` when switching from LGPL to GPL,
  because `LICENSE` now carries that text. A file for another license the
  project keeps, such as CC BY-SA text in `docs/LICENSE` beside GPL code,
  isn't superseded.
- A project notice or package-metadata field that declares the old
  expression or names or matches a superseded file, such as
  `license-files = ["COPYING*"]`.

An existing file whose path differs from one the new bundle writes only in
letter case, such as `license`, isn't superseded. Rename it to the exact path
and overwrite it, as for an existing `LICENSE`.

Then ask about them:

- **Propose one action per item.** Remove a superseded file. Change a notice
  or metadata field so the replaced license's expression and files become the
  new exact expression and license files, in the field's own format: an
  expression field takes the expression, and a file field takes the new path.
  Keep any other license or attribution the declaration names.
- **Ask once.** Name each item's path and proposed action in the same
  question that confirms the replacement. If the new GNU version policy is
  still open, ask about it in that question too.
- **Don't infer approval.** A request that only says to replace the license
  doesn't approve removals or notice changes, and neither does confirming the
  replacement.
- **Read the answer per item.** A reply that accepts the listed actions
  approves them. Any item the user doesn't approve counts as declined.
- **Skip only what's approved.** Skip the question only for actions the
  user's own words already approve, such as "remove the superseded license
  files and update the notices."
- **Leave the keep route alone.** A kept license has no superseded items, so
  the keep route never reaches this list.

For a new GNU license, use an explicit user choice or stated project policy
for the version suffix. If evidence is missing or conflicting, ask which
version policy applies before writing an exact declaration. Apply the same
rule when a retained license's declaration is unclear; don't infer a suffix
from the canonical text's example notice.

#### Short-circuit

- **Unsupported license kept:** Stop if the existing license isn't one of the
  five and the user keeps it. Explain that the philosophy file would conflict
  with the actual license.
- **Supported license kept:** Skip all license fetching and rewriting. Preserve
  the exact expression, license files, companion files, and notices. If a
  retained LGPL bundle lacks the GPL base text, ask before adding it. Continue
  with the philosophy file and README section using the recorded paths.

### 3. Write New License Files

#### Fetch Order

For a new or confirmed replacement license, write each required text using the
route that matches your environment. Retained licenses skip this step.

Where `<fetch-key>` is one of `cc-by-sa-4.0`, `lgpl-3.0`, `mpl-2.0`,
`gpl-3.0`, or `agpl-3.0`, and `<skill-dir>` is this skill's directory as an
absolute path:

- **When you can run POSIX shell commands:** Write each `<target>` straight to
  disk with one command per file, without printing the license text or reading
  the written file back in full. The command tries the GitHub API first and
  falls back to the bundled copy:

  ```sh
  (
    [ ! -d "<target>" ] || exit 1
    tmp="$(mktemp "<target>.XXXXXX")" || exit 1
    trap 'rm -f "$tmp"' EXIT
    trap 'rm -f "$tmp"; exit 1' HUP INT TERM
    { gh api /licenses/<fetch-key> --jq .body >| "$tmp" &&
        grep -q '[^[:space:]]' "$tmp"; } ||
      { cp "<skill-dir>/references/licenses/<fetch-key>.txt" "$tmp" &&
          grep -q '[^[:space:]]' "$tmp"; } || exit 1
    chmod 644 "$tmp" && mv -f "$tmp" "<target>"
  )
  ```

  The command stages the text beside `<target>`, checks that it holds more
  than whitespace, and replaces `<target>` only then. A nonzero exit means
  `<target>` wasn't changed and no temporary file remains. If the command
  exits nonzero, stop and report the failure; don't paste the text by hand.

- **Without a POSIX shell:** Read `references/licenses/<fetch-key>.txt` from
  this skill's directory and write `<target>` with your file tools. Use this
  route when you have no shell or only a non-POSIX shell such as PowerShell,
  whose `>` redirection can re-encode the text.

For LGPL, write `gpl-3.0` to `LICENSE` and `lgpl-3.0` to `LICENSE.LESSER`,
applying the route above separately to each file. For the other licenses,
write the selected text to `LICENSE`.

Verify every written file before reporting the license bundle complete, both
files for LGPL. On the shell route, read only the opening lines of each target
(for example with `head -n 3`) and confirm they name the expected license. For
LGPL, `LICENSE` must open with "GNU GENERAL PUBLIC LICENSE" and
`LICENSE.LESSER` with "GNU LESSER GENERAL PUBLIC LICENSE".

#### License Files and Notices

| License      | Files written                                                              | Manual notice                                                                                                                           |
| ------------ | -------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| CC BY-SA 4.0 | `LICENSE`                                                                  | None                                                                                                                                    |
| LGPL-3.0     | `LICENSE` with GPL-3.0 text and `LICENSE.LESSER` with LGPL-3.0 permissions | Point the user to the copyright/program notice recommended at the end of the license text                                               |
| MPL-2.0      | One `LICENSE`                                                              | Point the user to the Exhibit A per-file notice: "This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0…" |
| GPL-3.0      | `LICENSE`                                                                  | Point the user to the copyright/program notice recommended at the end of the license text                                               |
| AGPL-3.0     | `LICENSE`                                                                  | Point the user to the copyright/program notice recommended at the end of the license text                                               |

- Keep fetched or bundled license text verbatim. Don't edit canonical text
  to express the project's version policy.
- For GPL-3.0, LGPL-3.0, and AGPL-3.0, point the user to the recommended
  copyright/program notice for source files. When the project declares an
  `-only` suffix, tell the user to drop that notice's "or (at your option) any
  later version" clause so the source headers match the declaration.
- LGPL-3.0 adds permissions to GPL-3.0, so a project needs both texts.
- MPL-2.0 is self-contained file-level copyleft, so it needs no companion
  file.
- The MPL-2.0 notice is a manual step for covered source files. Don't add it
  to `LICENSE`.

#### Reconcile Superseded Files

On a replacement, write new text to `LICENSE`, plus `LICENSE.LESSER` for
LGPL, even when an existing file such as `COPYING` already holds the same
text. Overwriting an existing `LICENSE` needs only the replacement
confirmation. Then act on the superseded items from step 2:

- **Approved removal:** Delete the file.
- **Approved declaration change:** Replace only the replaced license's
  expression and files with the new ones, in the field's own format. Leave
  the rest of the file unchanged.
- **Declined item:** Leave it byte-identical. The report names it as still
  declaring the old license.
- **Per-file source headers:** Don't edit them. The report tells the user to
  update any header that names the old license or a removed file, listing
  those you saw, along with other docs you saw that name a removed file.

### 4. Add LICENSING-PHILOSOPHY.md

Read `references/LICENSING-PHILOSOPHY.md` from this skill's directory and
write it verbatim to `LICENSING-PHILOSOPHY.md` in the project root; don't
modify it.

### 5. Update the README

#### Placement

- **README.md exists:** Add the license section there.
- **Only README exists:** Add the license section there when no .md variant
  exists.
- **No README exists:** Tell the user and suggest they create one. Don't create
  a README just for the license section.
- **A license section exists:** Replace the content under a heading containing
  "License" or "Licensing".
- **No license section exists:** Add one near the end. Put it before a final
  footer or "acknowledgments" section when one exists. Otherwise, put it at
  the end.

Use this format:

```markdown
## License

This work is licensed under [LICENSE_NAME](./LICENSE_PATH).

See [LICENSING-PHILOSOPHY.md](./LICENSING-PHILOSOPHY.md) for why we chose
this license.
```

Use the selected exact expression for `LICENSE_NAME` and the actual file
path for `LICENSE_PATH`. For retained licenses, preserve existing notices
when updating the section; don't replace their version policy with a default.
For example, retained `GPL-3.0-only` in `LICENSE.md` becomes
`[GPL-3.0-only](./LICENSE.md)`.

For LGPL, link the exact expression to the LGPL permissions and add a link
to the GPL base text. A new bundle with an explicit `LGPL-3.0-or-later`
choice uses:

```markdown
This work is licensed under
[LGPL-3.0-or-later](./LICENSE.LESSER) ([GPL base text](./LICENSE)).
```

A retained `LGPL-3.0-only` bundle in `COPYING` and `COPYING.LESSER` instead
links `[LGPL-3.0-only](./COPYING.LESSER)` and `[GPL base text](./COPYING)`.
Check that every license link resolves to the correct file.

### 6. Report

Summarize what was done:

- The classification and reasoning
- The exact license expression and files created, modified, or retained
- On a replacement, the files removed, the declarations changed, and each
  declined item that still declares the old license
- Any remaining manual steps (e.g., adding per-file copyright notices, or
  updating headers and docs that name the old license or a removed file)

## Evaluation

See `evals/README.md` for fixture setup, fresh-context runs, and grading.
