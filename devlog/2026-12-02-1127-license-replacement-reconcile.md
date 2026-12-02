# Reconcile Superseded License Files on Replacement

This extends the
[license preservation decision](2026-09-04-2030-license-preservation.md),
which set the keep route's rules. #250 covers the replace route. A confirmed
replacement used to write `LICENSE` and say nothing about the old license's
files and notices at other paths. A fresh-context run of the new
`replace-lgpl-with-gpl-ask` eval showed the gap: asked only to replace an
LGPL bundle with GPL, the agent deleted `COPYING.LESSER` and rewrote
`NOTICE` without asking, and kept `COPYING` instead of writing `LICENSE`.

Chose fixed output paths with approved removal over writing the new text into
an existing file in place. New text always goes to `LICENSE`, plus
`LICENSE.LESSER` for LGPL, so a replacement looks the same in every project
and step 5's README links stay predictable. A file such as `COPYING` that
holds text the new bundle reuses still counts as superseded, because
`LICENSE` now carries that text.

Chose to treat replacement confirmation as separate from removal approval.
Deleting a user's file or changing a declaration is a separate, destructive
act. The agent lists each superseded item with one proposed action in the
same question that confirms the replacement. It skips the question only when
the user's own words already approve those actions. A declined item stays
byte-identical, and the report names it as still declaring the old license.

Limited reconciliation to project-level declarations: license and companion
files, project notices, and package-metadata license fields. Per-file source
headers stay a manual step in the report, as new per-file notices already
are. Editing them would touch every source file and risk changing notices
that carry other copyright lines.

Two refute-first review rounds found these, each confirmed by tracing the
prompt and fixed:

- A metadata field that names a file, such as Cargo's `license-file`, would
  point at a removed file. Such a field now counts as superseded.
- Blanket approval could delete vendored or third-party license files. Step 1
  now leaves them out of the record, so they're never superseded.
- A license declared only in a notice or metadata field wasn't a
  replacement. A replacement now means any switch away from a recorded
  license.
- An open GNU version policy forced a second question. It now joins the
  replacement question.
- On a case-insensitive file system, an existing `license` file could count
  as superseded and be deleted after `LICENSE` overwrote it. A case-only
  variant is now renamed to the exact path and overwritten, which also works
  on a case-sensitive file system.
- A notice that names the old license in prose or by file kept the old
  declaration. A change now rewrites the declaration, not only the SPDX
  string, in the field's own format.
- Blanket approval could delete a second license the project keeps, such as
  CC BY-SA docs beside GPL code. Only the replaced license's files are now
  superseded.
- A packaging glob such as `license-files = ["COPYING*"]` would match
  nothing after removal. A field that matches a superseded file now counts.
- The confirmation stopped naming the `LICENSE` file it overwrites. It now
  names each overwritten file, and the report lists docs and headers that
  name a removed file.

A third round found no blockers. It led to two small fixes: a declaration
change keeps any other license or attribution it names, and an item the
user doesn't approve counts as declined. It also raised rarer cases that
were declined: git index handling for a case-only rename, a root `LICENSE`
that holds a second license, and a suffix-only switch such as `-only` to
`-or-later`. A blanket approval skipping the list is the contract's
authorized case, and the report lists every removal.

Two claims were declined by decision. The prompt need not say that an
explicit replace request confirms the replacement: the confirmation gate is
unchanged and the authorized eval passed. Classifiers, badges, and
`MANIFEST.in` entries stay outside the listed declarations, as the issue's
scope set; the revisit condition below covers them.

Revisit when the owner prefers in-place replacement, or when a project's
license declaration sits in a format step 1 doesn't name and a replacement
leaves the project declaring two licenses.
