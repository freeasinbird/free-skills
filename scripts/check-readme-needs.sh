#!/usr/bin/env bash
# Compare the README skill tables' Needs column with the skills themselves.
#
#   row      Every directory under skills/ has exactly one four-cell table row
#            linking to it, and every such row has a directory.
#   unlisted A skill whose Markdown or helper scripts reach a sibling by a
#            ../<skill> path names that sibling in its Needs cell.
#   stale    A skill named in a Needs cell is mentioned in that skill's files.
#
# A sibling reached only through a placeholder or a bare name isn't seen, so
# a clean run doesn't prove the column complete. Each skill's evals/ directory
# is skipped.
#
# Usage: check-readme-needs.sh [root]
#   Defaults to this repository. Reads README.md and skills/ under root.
#
# Exit codes: 0 clean, 1 findings, 2 usage/environment error.
set -euo pipefail

if [ "$#" -gt 1 ]; then
  echo "usage: check-readme-needs.sh [root]" >&2
  exit 2
fi
case "${1:-}" in
  -*) echo "usage: check-readme-needs.sh [root]" >&2; exit 2 ;;
esac
cd "${1:-$(dirname "$0")/..}" || exit 2
if [ ! -f README.md ] || [ ! -d skills ]; then
  echo "check-readme-needs.sh: README.md and skills/ are required" >&2
  exit 2
fi

names=$(for dir in skills/*/; do basename "$dir"; done)
findings=0
finding() { echo "README.md: $1"; findings=$((findings + 1)); }
listed() { grep -qxF -- "$1" <<<"$2"; }
prose_and_scripts() {
  find "skills/$1" -path "skills/$1/evals" -prune -o \
    -type f \( -name '*.md' -o -name '*.sh' -o -name '*.py' -o -name '*.mjs' \) \
    -print0
}

rows=$(awk -F'|' '$2 ~ /^ *\[[a-z-]+\]\(skills\/[a-z-]+\/\) *$/ {
  name = $2; sub(/^.*\(skills\//, "", name); sub(/\/\).*$/, "", name)
  print name "|" NF "|" $4
}' README.md)

while IFS='|' read -r name _; do
  [ -z "$name" ] || listed "$name" "$names" ||
    finding "row: $name has a row but no skills/$name/"
done <<<"$rows"

while IFS= read -r name; do
  row=$(awk -F'|' -v name="$name" '$1 == name' <<<"$rows")
  if [ -z "$row" ] || [ "$(wc -l <<<"$row")" -ne 1 ]; then
    finding "row: $name needs exactly one table row"
    continue
  fi
  IFS='|' read -r _ parts cell <<<"$row"
  if [ "$parts" -ne 6 ] || [ -z "${cell// /}" ]; then
    finding "row: $name needs four cells, with Needs filled in"
    continue
  fi
  needs=$(tr -cs 'a-z-' '\n' <<<"$cell")
  text=$(prose_and_scripts "$name" | xargs -0 cat)
  reached=$(grep -oE '\.\./[a-z-]+' <<<"$text" | sed 's|^\.\./||' | sort -u || true)
  mentioned=$(tr -cs 'a-z-' '\n' <<<"$text" | sort -u)
  while IFS= read -r other; do
    [ "$other" != "$name" ] || continue
    if listed "$other" "$reached" && ! listed "$other" "$needs"; then
      finding "unlisted: $name reads ../$other/ but its Needs cell omits $other"
    fi
    if listed "$other" "$needs" && ! listed "$other" "$mentioned"; then
      finding "stale: $name's Needs cell names $other, which its files never mention"
    fi
  done <<<"$names"
done <<<"$names"

if [ "$findings" -gt 0 ]; then
  echo "readme needs: $findings finding(s)"
  exit 1
fi
echo "readme needs: $(wc -l <<<"$names" | tr -d ' ') skills match"
