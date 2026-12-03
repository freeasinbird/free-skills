#!/usr/bin/env bash
# check-branch-name.sh <name>
#
# Check one branch name against the Branches rule in AGENTS.md:
# <type>/<short-kebab-slug>, with a type from feat, fix, refactor, docs,
# or chore, a slug of two to four lowercase kebab-case words, and exactly
# one slash. The owner-segment form (such as bnw/feat/...) isn't accepted.
# The rule mirrors AGENTS.md's managed Branches block; when that block
# changes, change this script and its tests in the same PR.
#
# The name must first pass the generic safe shape that plan-and-handle's
# wait-for-handoff.sh accepts, since a planner's Branch: line is delegate
# text that later reaches commands.
#
# Exit codes: 0 the name passes; 1 it fails, with one line on stderr
# naming the rule it breaks; 64 usage error (no argument, or more than
# one).
set -u

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}

# Copied from skills/plan-and-handle/wait-for-handoff.sh rather than
# sourced, so scripts/ doesn't depend on a skill's internals. Keep the two
# copies in step. The subshell keeps LC_ALL=C (ASCII ranges, byte lengths)
# local.
branch_shape_error() ( # branch_shape_error <name>
  LC_ALL=C
  case "$1" in
    '') echo "it is empty" ;;
    *[!A-Za-z0-9._/-]*) echo "it may hold only ASCII letters, digits, . _ - and /" ;;
    [!A-Za-z0-9]*) echo "it must start with a letter or a digit" ;;
    *..*|*//*|*/.*) echo "it may not hold .., //, or /." ;;
    */|*.) echo "it may not end with / or ." ;;
    *.lock|*.lock/*) echo "no part of it may end with .lock" ;;
    HEAD) echo "git doesn't allow HEAD as a branch name" ;;
    *) [ "${#1}" -le 200 ] || echo "it is longer than 200 bytes" ;;
  esac
)

# Print the Branches rule a safe-shaped name breaks, or nothing.
branch_rule_error() ( # branch_rule_error <name>
  LC_ALL=C
  name=$1
  case "$name" in
    */*/*) echo "it must hold exactly one /"; exit ;;
    */*) ;;
    *) echo "it must hold exactly one /"; exit ;;
  esac
  type=${name%%/*} slug=${name#*/}
  case "$type" in
    feat|fix|refactor|docs|chore) ;;
    *) echo "its type must be one of feat, fix, refactor, docs, chore, not $type"; exit ;;
  esac
  case "$slug" in
    *[!a-z0-9-]* | -* | *- | *--*)
      echo "its slug must be two to four lowercase kebab-case words joined by single hyphens"
      exit ;;
  esac
  words=$(printf '%s\n' "$slug" | tr '-' '\n' | grep -c .)
  [ "$words" -ge 2 ] && [ "$words" -le 4 ] ||
    echo "its slug must be two to four lowercase kebab-case words, not $words"
)

[ $# -eq 1 ] || usage

error=$(branch_shape_error "$1")
[ -n "$error" ] || error=$(branch_rule_error "$1")
if [ -n "$error" ]; then
  # Replace unprintable bytes so a hostile name still prints as one line.
  shown=$(printf '%s' "$1" | LC_ALL=C tr -c '[:print:]' '?')
  echo "check-branch-name.sh: $shown: $error" >&2
  exit 1
fi
