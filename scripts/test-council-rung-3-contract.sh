#!/usr/bin/env bash

set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
skill="$repo_root/skills/council/SKILL.md"

# Council's Rung 3 Contract must keep a lone completed member's unconfirmed
# claims and follow-ups, not only its confirmed findings (issue #423).
# Findings Mode says an unconfirmed claim isn't dropped, so a rung 3 report
# that kept confirmed findings alone silently lost the rest.
#
# Extract the section from its heading up to the next heading; a renamed or
# duplicated heading fails loudly on the count check instead of passing.
section=$(awk '
  /^### Rung 3 Contract$/ { in_section = 1; count++; print; next }
  in_section && /^#/ { in_section = 0 }
  in_section { print }
  END { if (count != 1) exit 3 }
' "$skill") || {
  printf 'expected exactly one "### Rung 3 Contract" heading in %s\n' \
    "$skill" >&2
  exit 1
}

section_flat=$(tr -s '[:space:]' ' ' <<< "$section")

for required in \
  "In findings mode, it keeps a lone completed member's review, labeled a single review, not a council." \
  "It reports that review's confirmed findings, unconfirmed claims, and follow-ups in separate lists, as the Findings Contract does."; do
  if ! grep -Fq "$required" <<< "$section_flat"; then
    printf 'Rung 3 Contract is missing: %s\n' "$required" >&2
    exit 1
  fi
done

printf 'Council rung 3 contract test passed\n'
