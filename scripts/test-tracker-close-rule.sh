#!/usr/bin/env bash

set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
format="$repo_root/skills/agent-setup/references/tracker-format.md"

# The template's close sentence must let a tracker close once its owner-run
# units are resolved, merged or not (issue #272). An owner can settle an
# owner-run unit by closing it as not planned, which never counts as merged,
# so "every unit above is merged" could block the tracker forever.
#
# Extract the close paragraph from the line that starts it to the next blank
# line; a later reword of the lead words fails loudly on the count check
# instead of passing silently.
close_paragraph=$(awk '
  /^<Tracker name> closes when/ { in_para = 1; count++ }
  in_para && /^$/ { in_para = 0 }
  in_para { print }
  END { if (count != 1) exit 3 }
' "$format") || {
  printf 'expected exactly one "<Tracker name> closes when" paragraph in %s\n' \
    "$format" >&2
  exit 1
}

close_flat=$(tr -s '[:space:]' ' ' <<< "$close_paragraph")
required='closes when every owner-run unit above is resolved, every other unit is merged, and each item below is ticked. An agent ticks an item it has verified; the owner decides any that needs judgment:'
if ! grep -Fq "$required" <<< "$close_flat"; then
  printf 'close sentence is missing: %s\n' "$required" >&2
  exit 1
fi

format_flat=$(tr -s '[:space:]' ' ' < "$format")
stale='closes when every unit above is merged'
if grep -Fq "$stale" <<< "$format_flat"; then
  printf 'tracker format still contains the old close wording: %s\n' "$stale" >&2
  exit 1
fi

# The close sentence relies on "resolved", so the units section must define
# it. The definition avoids the "### Owner-run" subhead, which a project
# without lanes doesn't have.
units_section=$(awk '
  /^## units$/ { in_section = 1; print; next }
  in_section && /^## / { exit }
  in_section { print }
' "$format")
units_flat=$(tr -s '[:space:]' ' ' <<< "$units_section")
required='An owner-run unit is resolved when its issue is closed, whether as completed or as not planned'
if ! grep -Fq "$required" <<< "$units_flat"; then
  printf 'units section is missing: %s\n' "$required" >&2
  exit 1
fi

printf 'Tracker close-rule test passed\n'
