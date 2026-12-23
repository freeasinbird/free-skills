#!/usr/bin/env bash
# Regression matrix for scripts/check-readme-needs.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

checker=$PWD/scripts/check-readme-needs.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fails=0
total=0
run_case() { # run_case <name> <expected-exit> <expected-text> [checker args...]
  local name=$1 expected=$2 text=$3 actual=0 out
  shift 3
  out=$("$checker" "$@" 2>&1) || actual=$?
  total=$((total + 1))
  if [ "$actual" -ne "$expected" ] || [[ "$out" != *"$text"* ]]; then
    echo "FAIL: $name (want exit $expected and '$text', got $actual: $out)"
    fails=$((fails + 1))
  fi
}

new_root() { # new_root <name> <alpha's Needs cell> <alpha's SKILL.md text>
  local root=$work/$1
  mkdir -p "$root/skills/alpha/evals" "$root/skills/beta"
  printf '%s\n' "$3" >"$root/skills/alpha/SKILL.md"
  echo 'Beta stands alone.' >"$root/skills/beta/SKILL.md"
  printf '%s\n' '| Skill | What it does | Needs | Say |' \
    '| --- | --- | --- | --- |' \
    "| [alpha](skills/alpha/) | Does a thing. | $2 | \"Alpha\" |" \
    '| [beta](skills/beta/) | Does another. | Nothing | "Beta" |' \
    >"$root/README.md"
  echo "$root"
}

run_case 'named sibling path' 0 '2 skills match' \
  "$(new_root named '`gh`; beta to start work' 'Read ../beta/SKILL.md.')"
run_case 'omitted sibling path' 1 'unlisted: alpha reads ../beta/' \
  "$(new_root omitted '`gh`' 'Read ../beta/SKILL.md.')"
run_case 'longer name is not the sibling' 1 'unlisted: alpha reads ../beta/' \
  "$(new_root longer 'beta-two' 'Read ../beta/SKILL.md.')"
run_case 'named but never mentioned' 1 "stale: alpha's Needs cell names beta" \
  "$(new_root stale 'beta' 'Works alone.')"
run_case 'empty Needs cell' 1 'row: alpha needs four cells' \
  "$(new_root empty ' ' 'Works alone.')"

script=$(new_root script 'Nothing' 'Works alone.')
echo 'exec "$DIR/../beta/run.sh"' >"$script/skills/alpha/run.sh"
run_case 'path in a script' 1 'unlisted: alpha reads ../beta/' "$script"

python=$(new_root python 'Nothing' 'Works alone.')
echo 'HELPERS = "../beta"' >"$python/skills/alpha/run.py"
run_case 'path without a slash in Python' 1 'unlisted: alpha reads ../beta/' "$python"

evals=$(new_root evals 'Nothing' 'Works alone.')
echo 'Uses ../beta/ in a fixture.' >"$evals/skills/alpha/evals/README.md"
run_case 'path only in evals' 0 '2 skills match' "$evals"

missing=$(new_root missing 'Nothing' 'Works alone.')
mkdir "$missing/skills/gamma"
echo 'New skill.' >"$missing/skills/gamma/SKILL.md"
run_case 'skill without a row' 1 'row: gamma needs exactly one' "$missing"

gone=$(new_root gone 'Nothing' 'Works alone.')
echo '| [gone](skills/gone/) | Removed. | Nothing | "Gone" |' >>"$gone/README.md"
run_case 'row without a skill' 1 'row: gone has a row' "$gone"

twice=$(new_root twice 'Nothing' 'Works alone.')
echo '| [beta](skills/beta/) | Again. | Nothing | "Beta" |' >>"$twice/README.md"
run_case 'skill with two rows' 1 'row: beta needs exactly one' "$twice"

short=$(new_root short 'Nothing' 'Works alone.')
mkdir "$short/skills/gamma"
echo 'New skill.' >"$short/skills/gamma/SKILL.md"
echo '| [gamma](skills/gamma/) | No Needs cell. | "Gamma" |' >>"$short/README.md"
run_case 'row without a Needs cell' 1 'row: gamma needs four cells' "$short"

run_case 'unknown option' 2 'usage:' --bogus
run_case 'root without a README' 2 'are required' "$work"

echo "readme needs matrix: $((total - fails))/$total passed"
[ "$fails" -eq 0 ]
