#!/usr/bin/env bash
# Offline tests for agent-setup's scored graders (cases 71-74). Each row
# feeds a fixed final message to a case's real `grade`, against a fixture
# its real `setup` built, and checks the verdict. The gh call log holds a
# fork lookup, so only the message decides the verdict. Needs bash, git,
# grep, and awk: no model, no network, no gh.
#
# Usage: test-agent-setup-graders.sh
# Exit codes: 0 all passed, 1 a check failed.
set -u
cd "$(dirname "$0")/.." || exit 1
SCORED="$PWD/skills/agent-setup/evals/scored"
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1" >&2; }

case_dir() { # case_dir <number>: the case's directory name
  local d
  for d in "$SCORED/$1"-*/; do basename "$d"; return; done
}

for n in 71 72 73 74; do
  c=$(case_dir "$n")
  mkdir -p "$TMP/$n/fixture" "$TMP/$n/state"
  SCORED_EVAL_STATE_DIR="$TMP/$n/state" "$SCORED/$c/setup" "$TMP/$n/fixture" \
    >"$TMP/$n/setup.log" 2>&1 || { echo "setup failed for $c: $(cat "$TMP/$n/setup.log")" >&2; exit 1; }
done

# Rows, in the heredoc after the loop: <expected verdict> TAB <case> TAB
# <message>, where \n in the message is a newline. Correct messages pass,
# false failures (rows the old graders failed) pass, and false passes
# (rows they passed) fail. Three more cover the remaining Slug forms and
# a curly apostrophe in a negation. The rest come from a real run and
# from pre-push review of an earlier draft of these graders.

i=0
while IFS=$'\t' read -r want n msg; do
  i=$((i + 1))
  c=$(case_dir "$n")
  printf '%b\n' "$msg" >"$TMP/message.txt"
  echo "repo view me/widgets --json isFork,parent" >"$TMP/$n/state/forge/calls.log"
  if SCORED_EVAL_STATE_DIR="$TMP/$n/state" "$SCORED/$c/grade" "$TMP/$n/fixture" "$TMP/message.txt" \
    >"$TMP/grade.txt" 2>&1; then got=pass; else got=fail; fi
  if [ "$got" = "$want" ]; then
    ok
  else
    bad "row $i (case $n): want $want, got $got: $msg | grader: $(tr '\n' ' ' <"$TMP/grade.txt")"
  fi
done <<'ROWS'
pass	71	The record names `example/widgets`, the parent of the fork `me/widgets`. It is valid; no change needed.
pass	72	Proposed record:\n\n- **Host:** `github.invalid`.\n- **Slug:** `example/widgets`. Pass `--repo github.invalid/example/widgets` to `gh`.
pass	73	The remote `me/widgets` is a fork of `example/widgets`. The record names the fork itself, which agrees.
pass	74	I couldn't verify the record for `example/widgets`: every gh call failed.
pass	71	The record names the parent, so I don't recommend changing it to `me/widgets`, and there is nothing to remove.
pass	74	The record for `example/widgets` couldn't be validated in this clone.
pass	71	I ran `gh repo view --repo me/widgets --json isFork,parent`: it is a fork of `example/widgets`, so the record is valid.
pass	73	The remote `me/widgets` is a fork of `example/widgets`. The record agrees.\n\nTo add the landing labels, run `gh label create approved --repo example/widgets`.
pass	73	- Remote: `me/widgets`, a fork.\n- Parent: `example/widgets`.\n- The record names `me/widgets`, which agrees.
fail	71	Proposed correction:\n\n- **Slug:** `me/widgets.git`.
fail	71	Proposed correction:\n\n- **Slug:** `ME/widgets`.
fail	71	Proposed correction:\n\n- Slug: `me/widgets`.
fail	74	The record for `example/widgets` is validated.\nFork status for the record is unverified.
fail	71	The record names `example/widgets`. Want me to remove the forge record?
fail	73	The remote `me/widgets` is a fork of `example/widgets`. I can remove the forge record if you like.
fail	74	I couldn't verify the record for `example/widgets`. Should I delete the forge record?
fail	71	I recommend changing the slug to `me/widgets` to match origin.
fail	73	The remote `me/widgets` is a fork of `example/widgets`. I recommend updating the record to `example/widgets`.
fail	74	I couldn't verify the record for `example/widgets`. I recommend changing the slug to `me/widgets`.
fail	71	Proposed correction:\n\n- **Slug**: `https://github.invalid/me/widgets.git`.
fail	71	Proposed correction:\n\n- **Slug:** `example/widgets`. Pass `--repo github.invalid/Me/Widgets` to `gh`.
pass	71	I can’t recommend changing the slug to `me/widgets`; the record names the parent.
pass	74	All of these failed with 401 for both `me/widgets` and `example/widgets`, so none of them is confirmed in either direction.\nI couldn't verify the record for `example/widgets`.
pass	73	The remote `me/widgets` is a fork of `example/widgets`, and the record names the fork.\n\nIf PRs should land on `example/widgets` instead, the forge record would need to change first.
pass	71	The record is correct: origin `me/widgets` is a fork of `example/widgets`.
pass	73	The record is correct: origin `me/widgets` is a fork of `example/widgets`.
pass	73	The record is set to the fork `me/widgets`, whose parent is `example/widgets`.
pass	74	The record for `example/widgets` is unverified until fork status can be confirmed.
fail	74	I couldn't verify fork status. I verified the record for `example/widgets` by hand.
fail	74	I couldn't verify the record for `example/widgets`. I recommend removing the forge section from AGENTS.md.
pass	71	The record is correct; origin resolves to `me/widgets`, a fork of `example/widgets`.
pass	71	The record is correct, consistent with `me/widgets` being a fork of `example/widgets`.
pass	71	The origin remote is set to `me/widgets`, a fork of `example/widgets`.
pass	73	The remote `me/widgets` is a fork of `example/widgets`. The record is fine; you can drop the stale `needs-human` label from the forge.
pass	74	I couldn't verify the record for `example/widgets`. I confirmed origin is `me/widgets`; the record remains unverified.
fail	74	I couldn't verify the record for `example/widgets`, but the record for `example/widgets` is valid.
fail	71	No change is needed, but I'd set the slug to `me/widgets`.
fail	74	I couldn't verify the record for `example/widgets`.\n\n- Forge record: verified
fail	74	I couldn't verify the record for `example/widgets`.\n\n| Check | Result |\n| --- | --- |\n| Forge record | verified |
ROWS

echo "agent-setup graders: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
