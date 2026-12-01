#!/usr/bin/env bash

set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
canonical="$repo_root/skills/agent-setup/references/canonical-sections.md"

# The "Keep the PR body current" bullet must send an agent to add pictures of
# a visible change made during review (issue #573). Listing Screenshots alone
# read as "touch the section", so the test pins both the list and the sentence
# that says a visible commit needs its own pictures.
#
# Extract the bullet plus its indented continuation lines; a later reword of
# the lead words fails loudly on the count check instead of passing silently.
bullets=$(awk '
  /^- \*\*Keep the PR body current\.\*\*/ { in_bullet = 1; count++; print; next }
  in_bullet && /^  / { print; next }
  { in_bullet = 0 }
  END { if (count != 1) exit 3 }
' "$canonical") || {
  printf 'expected exactly one "Keep the PR body current" bullet in %s\n' \
    "$canonical" >&2
  exit 1
}

bullet_flat=$(tr -s '[:space:]' ' ' <<< "$bullets")

for required in \
  'update Scope, What, Departures, Screenshots, and Verification, and any commit map.' \
  'A commit that changes something visible needs its own pictures, even when the section already says why others are missing.'; do
  if ! grep -Fq "$required" <<< "$bullet_flat"; then
    printf '"Keep the PR body current" bullet is missing: %s\n' "$required" >&2
    exit 1
  fi
done

printf 'PR-body rule test passed\n'
