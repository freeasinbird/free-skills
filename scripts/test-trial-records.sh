#!/usr/bin/env bash
# Regression matrix for trial-model's trial-records.sh. Offline and
# deterministic: every case runs against a scratch ledger, with HOME and
# TRIAL_MODEL_DIR pointed inside a scratch directory, so no real ledger is
# read or written.
#
# The cases pin the example records in references/record.md (extracted and
# validated, so the doc and the validator can't drift), write's refusals
# (each leaving the ledger byte-identical), the validator's cross-field
# rules, and check and list over a ledger plus Markdown and JSONL sources.
#
# Set TRIAL_RECORDS_SCRIPT to test a different copy of the script.
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="${TRIAL_RECORDS_SCRIPT:-$ROOT/skills/trial-model/trial-records.sh}"
DOC="$ROOT/skills/trial-model/references/record.md"
[ -f "$SCRIPT" ] || { echo "not found: $SCRIPT" >&2; exit 1; }
[ -f "$DOC" ] || { echo "not found: $DOC" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "jq not found" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cd "$TMP" || exit 1
export HOME="$TMP/home"
export TRIAL_MODEL_DIR="$TMP/ledger"
mkdir -p "$HOME"

pass=0; fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*" >&2; }

# run <args...>: sets OUT, ERR, and RC.
run() {
  bash "$SCRIPT" "$@" > "$TMP/out" 2> "$TMP/err"
  RC=$?
  OUT=$(cat "$TMP/out"); ERR=$(cat "$TMP/err")
}

expect_rc() { # name want
  if [ "$RC" -eq "$2" ]; then ok; else bad "$1: exit $RC, want $2 (out: $OUT) (err: $ERR)"; fi
}
expect_out() { # name pattern
  if printf '%s\n' "$OUT" | grep -Eq -- "$2"; then ok; else bad "$1: stdout lacks /$2/: $OUT"; fi
}
expect_err() { # name pattern
  if printf '%s\n' "$ERR" | grep -Eq -- "$2"; then ok; else bad "$1: stderr lacks /$2/: $ERR"; fi
}
expect_no_out() { # name pattern
  if printf '%s\n' "$OUT" | grep -Eq -- "$2"; then bad "$1: stdout has /$2/: $OUT"; else ok; fi
}

# A fingerprint of everything under the ledger directory, names and bytes.
snapshot() {
  if [ -d "$TRIAL_MODEL_DIR" ]; then
    (cd "$TRIAL_MODEL_DIR" && find . -print | LC_ALL=C sort && find . -type f -print | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done)
  else
    echo absent
  fi
}

# refused <name> <file> <stderr-pattern>: write must fail with exit 1 and
# leave the ledger exactly as it was.
refused() {
  local before after
  before=$(snapshot)
  run write "$2"
  after=$(snapshot)
  expect_rc "$1" 1
  expect_err "$1" "$3"
  if [ "$before" = "$after" ]; then ok; else bad "$1: ledger changed after a refused write"; fi
}

# --- the documented examples ------------------------------------------------

awk -v dir="$TMP" '
  /^```json$/ { n++; open = 1; next }
  /^```$/ { open = 0; next }
  open { print > (dir "/doc" n ".json") }
' "$DOC"
[ -f "$TMP/doc1.json" ] && [ -f "$TMP/doc2.json" ] && [ ! -f "$TMP/doc3.json" ] \
  && ok || bad "record.md should hold exactly two fenced json examples"
[ "$(jq -r .event "$TMP/doc1.json")" = start ] && ok || bad "first example should be the start"
[ "$(jq -r .event "$TMP/doc2.json")" = end ] && ok || bad "second example should be the end"

ID=tm-20261128T141502Z-3fa91c0e
START="$TMP/start.json"; END="$TMP/end.json"
jq --arg id "$ID" '.id = $id' "$TMP/doc1.json" > "$START"
jq --arg id "$ID" '.id = $id' "$TMP/doc2.json" > "$END"

# Examples carry the reserved id, so write refuses them as they stand.
refused "example id" "$TMP/doc1.json" "example id"

# The examples themselves are valid: their copies under a real id write.
run write "$START"; expect_rc "example start writes" 0; expect_out "example start writes" "^ok write $ID start$"
run write "$END"; expect_rc "example end writes" 0; expect_out "example end writes" "^ok write $ID end$"
run check; expect_rc "examples check clean" 0; expect_out "examples check clean" "^ok 1 records$"

# A scan of record.md itself finds only examples, which don't count.
run check --scan "$DOC"; expect_rc "doc scan skips examples" 0; expect_out "doc scan skips examples" "^ok 1 records$"

# --- id ----------------------------------------------------------------------

run id; expect_rc "id" 0
printf '%s' "$OUT" | grep -Eq '^tm-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}$' && ok || bad "id format: $OUT"
first="$OUT"; run id
[ "$OUT" != "$first" ] && ok || bad "two ids should differ"
run id extra; expect_rc "id with an argument" 2

# id needs only date, od, and tr, so a lead without jq can still make one.
mkdir -p "$TMP/nojq"
for tool in date od tr; do ln -s "$(command -v "$tool")" "$TMP/nojq/$tool"; done
BASH_BIN=$(command -v bash)
nojq_id=$(PATH="$TMP/nojq" "$BASH_BIN" "$SCRIPT" id 2>&1)
printf '%s' "$nojq_id" | grep -Eq '^tm-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}$' && ok || bad "id without jq: $nojq_id"
PATH="$TMP/nojq" "$BASH_BIN" "$SCRIPT" check > /dev/null 2>&1
[ $? -eq 2 ] && ok || bad "check without jq should exit 2"

# --- write refusals ----------------------------------------------------------

# edit <src> <jq-filter> <dest>
edit() { jq "$2" "$1" > "$3"; }

edit "$START" 'del(.host)' "$TMP/missing.json"
refused "missing field" "$TMP/missing.json" "host: missing"

edit "$START" '.id = "../../escape"' "$TMP/badid.json"
refused "bad id" "$TMP/badid.json" "id: must be"
[ ! -e "$TMP/escape" ] && [ ! -e "$TMP/escape.json" ] && ok || bad "bad id escaped the ledger"

edit "$START" '.id = "TM-20261128T141502Z-3FA91C0E"' "$TMP/upper.json"
refused "uppercase id" "$TMP/upper.json" "id: must be"

# jq's ^ and $ also match at newlines; a value must match as a whole.
edit "$START" ".id = \"$ID\\n\"" "$TMP/nlid.json"
refused "id with a trailing newline" "$TMP/nlid.json" "id: must be"
edit "$START" ".id = \"x\\n$ID\"" "$TMP/nlid2.json"
refused "id after a newline" "$TMP/nlid2.json" "id: must be"
edit "$START" '.started_at += "\n"' "$TMP/nlts.json"
refused "time with a trailing newline" "$TMP/nlts.json" "started_at: must be"

refused "start over end" "$START" "already has an end record"

edit "$END" '.lead = "openai/gpt-6@high"' "$TMP/changed.json"
refused "different end over end" "$TMP/changed.json" "different end record"

printf 'not json\n' > "$TMP/notjson.json"
refused "not JSON" "$TMP/notjson.json" "not one JSON value"

printf '{}\n{}\n' > "$TMP/two.json"
refused "two values" "$TMP/two.json" "more than one JSON value"

ID2=tm-20261128T150000Z-0badc0de
edit "$START" ".id = \"$ID2\"" "$TMP/s2.json"
edit "$END" ".id = \"$ID2\"" "$TMP/e2.json"
refused "end with no start" "$TMP/e2.json" "no stored start"
run write "$TMP/s2.json"; expect_rc "second start" 0
run write "$TMP/s2.json"; expect_rc "identical start again" 0
edit "$TMP/s2.json" '.machine = "other"' "$TMP/s2b.json"
refused "different start over start" "$TMP/s2b.json" "different start record"
edit "$TMP/e2.json" '.candidate = "openai/gpt-6@high"' "$TMP/e2c.json"
refused "changed start fields" "$TMP/e2c.json" "start fields differ.*candidate"
edit "$TMP/e2.json" '.started_at = "2026-11-28T14:15:03Z"' "$TMP/e2t.json"
refused "changed started_at" "$TMP/e2t.json" "start fields differ.*started_at"

# A later model report may change model_verified and executed_model.
edit "$TMP/e2.json" '.model_verified = false | .executed_model = "gemini-3" | .outcome = "abandoned" | .verdict = null | .conditions = null' "$TMP/e2m.json"
run write "$TMP/e2m.json"; expect_rc "late model report" 0

# --- validator rules ---------------------------------------------------------

ID3=tm-20261128T160000Z-00c0ffee
edit "$START" ".id = \"$ID3\"" "$TMP/s3.json"
edit "$END" ".id = \"$ID3\"" "$TMP/e3.json"
run write "$TMP/s3.json"; expect_rc "third start" 0

rule() { # name filter pattern
  edit "$TMP/e3.json" "$2" "$TMP/rule.json"
  refused "$1" "$TMP/rule.json" "$3"
}
rule "unknown field" '.grade = 4' "grade: unknown field"
rule "unknown nested field" '.defects[0].note = "x"' 'defects\[0\]\.note: unknown field'
rule "missing nested field" 'del(.unit.slug)' "unit.slug: missing"
rule "bad severity" '.defects[0].severity = "blocking"' 'defects\[0\]\.severity: must be'
rule "planning kind on implementation" '.defects[0].kind = "plan-gap"' 'defects\[0\]\.kind: must be an implementation kind'
rule "defect round past rounds" '.defects[0].round = 3' 'defects\[0\]\.round: must be a round'
rule "stall round past rounds" '.stalls[0].round = 3' 'stalls\[0\]\.round: must be a round'
rule "declined without reason" '.defects[0].outcome = "declined"' "reason: required when declined"
rule "deferred without issue" '.defects[0].outcome = "deferred"' "issue: required when deferred"
rule "verdict on abandoned" '.outcome = "abandoned"' "verdict: must be null when abandoned"
rule "missing verdict" '.verdict = null' "verdict: must be"
rule "conditional without conditions" '.conditions = null' "conditions: required"
rule "conditions without conditional" '.verdict = "again"' "conditions: only for a conditional"
rule "accepted with a lead fix" '.outcome = "accepted"' "accepted, but a defect was fixed-by-lead"
rule "rounds out of range" '.rounds = 4' "rounds: must be"
rule "zero rounds" '.rounds = 0' "rounds: must be"
rule "bad model" '.lead = "claude-opus"' "lead: must be provider/model@effort"
rule "fractional time" '.ended_at = "2026-11-28T15:40:10.5Z"' "ended_at: must be UTC"
rule "end before start" '.ended_at = "2026-11-28T14:00:00Z"' "ended_at: earlier"
rule "empty unit" '.unit = {repo: null, issue: null, pr: null, slug: null}' "set at least one"
rule "zero for not observed" '.candidate_minutes = -1' "candidate_minutes: must be"
rule "empty strength" '.strengths = [""]' "strengths: must be"
rule "diff lines on planning" '.stage = "planning" | del(.planner, .plan_deviations) | .defects = []' "diff_lines: must be null for planning"
rule "planner on planning" '.stage = "planning" | .defects = [] | .plan_deviations = null' "planner: unknown field"

# Nulls, empty lists, and a planning record are all valid.
edit "$TMP/e3.json" '.stalls = [] | .defects = null | .claim_mismatches = null | .plan_deviations = null | .scope = null | .lead_effort = null | .unit_profile = null | .first_pass = null | .strengths = null | .weaknesses = [] | .outcome = "accepted"' "$TMP/e3n.json"
run write "$TMP/e3n.json"; expect_rc "nulls and empty lists" 0

ID4=tm-20261128T170000Z-0000beef
jq --arg id "$ID4" '.id = $id | .stage = "planning" | del(.planner) | .unit = {repo: null, issue: null, pr: null, slug: "seed-design"}' "$START" > "$TMP/s4.json"
jq --arg id "$ID4" '.id = $id | .stage = "planning" | del(.planner, .plan_deviations)
  | .unit = {repo: null, issue: null, pr: null, slug: "seed-design"}
  | .defects = [.defects[0] | .kind = "plan-gap"] | .outcome = "accepted" | .verdict = "again" | .conditions = null
  | .unit_profile.diff_lines = null' "$END" > "$TMP/e4.json"
run write "$TMP/s4.json"; expect_rc "planning start" 0
run write "$TMP/e4.json"; expect_rc "planning end" 0
edit "$TMP/e4.json" '.defects[0].kind = "behavior"' "$TMP/e4k.json"
refused "implementation kind on planning" "$TMP/e4k.json" "must be a planning kind"

run check; expect_rc "ledger clean" 0; expect_out "ledger clean" "^ok 4 records$"
# Each write renames its temporary file into place, leaving none behind.
[ "$(ls -A "$TRIAL_MODEL_DIR/records" | LC_ALL=C sort | tr '\n' ' ')" = "$ID.json $ID2.json $ID3.json $ID4.json " ] \
  && ok || bad "ledger should hold only the four record files: $(ls -A "$TRIAL_MODEL_DIR/records")"

# --- check and list over sources --------------------------------------------

# fence <file>: a record as a fenced json block.
fence() { printf '```json\n%s\n```\n' "$(cat "$1")"; }

# An identical quote of a ledger record, in Markdown and in a JSONL
# transcript, counts once. The transcript also holds the start copy the
# ledger no longer keeps, a non-JSON line, and a fence quoted in an
# unrelated string.
{ echo "Trial $ID: conditional"; echo; fence "$END"; } > "$TMP/quote.md"
jq -nc --rawfile a "$TMP/quote.md" --arg b "$(fence "$START")" \
  '{type: "assistant", message: {content: [{type: "text", text: $a}, {type: "text", text: $b}]}}' > "$TMP/t.jsonl"
echo 'not a json line' >> "$TMP/t.jsonl"
jq -nc --arg c "$(fence "$TMP/doc1.json")" '{type: "tool_result", content: $c}' >> "$TMP/t.jsonl"

run check --scan "$TMP/quote.md" --scan "$TMP/t.jsonl"
expect_rc "identical quotes" 0; expect_out "identical quotes" "^ok 5 records$"
run list --scan "$TMP/quote.md" --scan "$TMP/t.jsonl"
expect_rc "list identical quotes" 0
[ "$(printf '%s\n' "$OUT" | jq -r 'select(.id == "'"$ID"'") | .event' | tr '\n' ' ')" = "start end " ] \
  && ok || bad "list should print $ID start then end once each: $OUT"
[ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" = 5 ] && ok || bad "list should print 5 lines: $OUT"
[ -z "$ERR" ] && ok || bad "clean list should be quiet on stderr: $ERR"

# A directory scan finds the same files.
mkdir -p "$TMP/dir/sub"; cp "$TMP/quote.md" "$TMP/dir/"; cp "$TMP/t.jsonl" "$TMP/dir/sub/"
run check --scan "$TMP/dir"; expect_rc "directory scan" 0; expect_out "directory scan" "^ok 5 records$"

# Problems, one per source.
jq '.verdict = "no" | .conditions = null' "$END" > "$TMP/conflict.json"
fence "$TMP/conflict.json" > "$TMP/conflict.md"

ID5=tm-20261128T180000Z-5ca1ab1e
jq --arg id "$ID5" '.id = $id' "$START" > "$TMP/s5.json"
jq -nc --arg t "$(fence "$TMP/s5.json")" '{message: {content: [{type: "text", text: $t}]}}' > "$TMP/unmatched.jsonl"

ID6=tm-20261128T190000Z-0e0e0e0e
jq --arg id "$ID6" '.id = $id' "$END" > "$TMP/e6.json"
fence "$TMP/e6.json" > "$TMP/orphan.md"

printf '```json\n{"schema": "trial-model/v1", "id": \n```\n' > "$TMP/broken.md"
jq 'del(.route)' "$TMP/e6.json" > "$TMP/invalid.json"; fence "$TMP/invalid.json" > "$TMP/invalid.md"

ID7=tm-20261128T200000Z-0d0d0d0d
jq --arg id "$ID7" '.id = $id' "$START" > "$TMP/s7.json"
jq --arg id "$ID7" '.id = $id | .lead = "openai/gpt-6@high"' "$END" > "$TMP/e7.json"
{ fence "$TMP/s7.json"; echo; fence "$TMP/e7.json"; } > "$TMP/mismatch.md"

probe() { # name scan-file pattern
  run check --scan "$2"
  expect_rc "$1" 1; expect_out "$1" "$3"; expect_out "$1" "^problems 1$"
}
probe "conflicting copy" "$TMP/conflict.md" "^conflict $ID end: 2 different copies"
probe "unmatched start" "$TMP/unmatched.jsonl" "^unmatched-start $ID5$"
probe "orphan end" "$TMP/orphan.md" "^orphan-end $ID6$"
probe "unparsable record" "$TMP/broken.md" "^malformed .*broken.md: fenced record is not valid JSON"
probe "invalid record" "$TMP/invalid.md" "^malformed .*invalid.md: $ID6: route: missing"
printf '```json\n[%s]\n```\n' "$(cat "$TMP/e6.json")" > "$TMP/array.md"
probe "fenced list of records" "$TMP/array.md" "^malformed .*array.md: fenced record is not a JSON object"
probe "start fields differ" "$TMP/mismatch.md" "^start-mismatch $ID7: lead$"

run check --scan "$TMP/conflict.md" --scan "$TMP/orphan.md" --scan "$TMP/unmatched.jsonl"
expect_rc "several problems" 1; expect_out "several problems" "^problems 3$"

# Fence spellings with a space or capitals still count.
{ printf '``` JSON\n%s\n```\n' "$(cat "$TMP/e6.json")"; } > "$TMP/variant.md"
probe "fence spelling" "$TMP/variant.md" "^orphan-end $ID6$"

# A path that begins with "-" is a path, not an option to find or jq.
mkdir -p -- "$TMP/-delete"; cp "$TMP/orphan.md" "$TMP/-delete/"
run check --scan -delete
expect_rc "dash path" 1; expect_out "dash path" "^orphan-end $ID6$"
[ -f "$TMP/-delete/orphan.md" ] && [ -f "$TMP/quote.md" ] && ok || bad "dash path scan deleted files"

# An unreadable directory fails the scan rather than shrinking it.
if [ "$(id -u)" -ne 0 ]; then
  mkdir -p "$TMP/locked/inner"; cp "$TMP/orphan.md" "$TMP/locked/inner/"; chmod 000 "$TMP/locked/inner"
  run check --scan "$TMP/locked"; expect_rc "unreadable subdirectory" 2
  chmod 755 "$TMP/locked/inner"
fi

# list leaves out the conflicted key, keeps the rest, and says so.
run list --scan "$TMP/conflict.md"
expect_rc "list with a conflict" 0
expect_no_out "list with a conflict" "\"id\":\"$ID\",\"event\":\"end\""
expect_out "list with a conflict" "\"id\":\"$ID2\""
expect_err "list with a conflict" "1 problems left records out"

# A malformed ledger file is reported, not skipped.
printf '{"schema": ' > "$TRIAL_MODEL_DIR/records/tm-20261128T210000Z-0f0f0f0f.json"
run check; expect_rc "malformed ledger file" 1; expect_out "malformed ledger file" "^malformed .*0f0f0f0f.json: not valid JSON"
rm "$TRIAL_MODEL_DIR/records/tm-20261128T210000Z-0f0f0f0f.json"
cp "$START" "$TRIAL_MODEL_DIR/records/tm-20261128T220000Z-0a0a0a0a.json"
run check; expect_rc "misnamed ledger file" 1; expect_out "misnamed ledger file" "file name does not match id"
rm "$TRIAL_MODEL_DIR/records/tm-20261128T220000Z-0a0a0a0a.json"
run check; expect_rc "clean again" 0

# --- usage -------------------------------------------------------------------

run; expect_rc "no command" 2
run bogus; expect_rc "unknown command" 2
run check --bogus; expect_rc "unknown check flag" 2
run list --scan; expect_rc "scan without a path" 2
run check --scan "$TMP/nowhere"; expect_rc "missing scan path" 2
run write; expect_rc "write without a file" 2
run write "$TMP/nowhere.json"; expect_rc "write a missing file" 2

# --- default location ----------------------------------------------------------

(
  unset TRIAL_MODEL_DIR
  ID8=tm-20261128T230000Z-0b0b0b0b
  jq --arg id "$ID8" '.id = $id' "$START" > "$TMP/s8.json"
  bash "$SCRIPT" write "$TMP/s8.json" >/dev/null 2>&1
  [ -f "$HOME/.trial-model/records/$ID8.json" ]
) && ok || bad "without TRIAL_MODEL_DIR the ledger should be ~/.trial-model"

echo "trial-records: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
