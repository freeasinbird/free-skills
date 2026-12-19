#!/usr/bin/env bash
# Offline regression suite for skills/standup/default-branch-health.sh against
# a stub gh (no network).
set -euo pipefail
cd "$(dirname "$0")/.."
helper=$PWD/skills/standup/default-branch-health.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0

mkdir "$work/bin"
cat >"$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
filter=.
for ((i = 1; i < $#; i++)); do
  if [ "${!i}" = --jq ]; then
    next=$((i + 1))
    filter=${!next}
  fi
done
path=${!#}
if [ -n "${CALL_LOG:-}" ]; then
  printf '%s\n' "$path" >>"$CALL_LOG"
fi
file=""
case "$path" in
  repos/o/r)
    file="$FIXTURE/repo.json" ;;
  repos/o/r/git/ref/heads/*)
    ref=${path#repos/o/r/git/ref/heads/}
    expected_ref=$(cat "$FIXTURE/expected-ref" 2>/dev/null || printf 'main')
    if [ "$ref" != "$expected_ref" ]; then
      echo "stub gh: unexpected ref $ref (expected $expected_ref)" >&2
      exit 1
    fi
    file="$FIXTURE/ref.json" ;;
  repos/o/r/commits/*/check-runs\?per_page=100)
    sha=${path#repos/o/r/commits/}
    sha=${sha%/check-runs?per_page=100}
    file="$FIXTURE/commits/$sha/check-runs.json" ;;
  repos/o/r/commits/*/check-suites\?per_page=100)
    sha=${path#repos/o/r/commits/}
    sha=${sha%/check-suites?per_page=100}
    file="$FIXTURE/commits/$sha/check-suites.json" ;;
  repos/o/r/commits/*/status)
    sha=${path#repos/o/r/commits/}
    sha=${sha%/status}
    file="$FIXTURE/commits/$sha/status.json" ;;
  repos/o/r/commits/*)
    sha=${path#repos/o/r/commits/}
    file="$FIXTURE/commits/$sha/commit.json" ;;
  *)
    echo "stub gh: unexpected path $path" >&2
    exit 1 ;;
esac
[ -f "$file" ] || { echo "stub gh: missing $file" >&2; exit 1; }
jq -r "$filter" "$file"
STUB
chmod +x "$work/bin/gh"

sha1='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
sha2='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
sha3='cccccccccccccccccccccccccccccccccccccccc'
sha4='dddddddddddddddddddddddddddddddddddddddd'
sha5='eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'
sha256='0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'

cancelled_runs='{"check_suite":{"id":1},"name":"gate","conclusion":"failure"},
  {"check_suite":{"id":1},"name":"test","conclusion":"cancelled"},
  {"check_suite":{"id":1},"name":"lint","conclusion":"success"}'
tricky_failed_run='{"check_suite":{"id":2},"name":"build \"ci\" \\ main","conclusion":"failure"}'
running_run='{"check_suite":{"id":3},"name":"ci","conclusion":null}'
success_run='{"check_suite":{"id":4},"name":"ci","conclusion":"success"}'
all_cancelled_runs='{"check_suite":{"id":5},"name":"a","conclusion":"cancelled"},
  {"check_suite":{"id":5},"name":"b","conclusion":"skipped"}'
red_parent_run='{"check_suite":{"id":6},"name":"unit tests","conclusion":"timed_out"}'

init_fixture() {
  local dir="$work/$1"
  mkdir -p "$dir/commits"
  printf '{"default_branch":%s}\n' "${3:-\"main\"}" >"$dir/repo.json"
  printf '{"object":{"sha":"%s"}}\n' "$2" >"$dir/ref.json"
  if [ -n "${4:-}" ]; then
    printf '%s' "$4" >"$dir/expected-ref"
  fi
}

add_commit() {
  local cdir="$work/$1/commits/$2"
  mkdir -p "$cdir"
  printf '[%s]\n' "$3" | jq '{total_count: length, check_runs: .}' >"$cdir/check-runs.json"
  if [ "$4" != "OMIT" ]; then
    printf '[%s]\n' "$4" | jq '{total_count: length, check_suites: .}' >"$cdir/check-suites.json"
  fi
  printf '%s\n' "$5" >"$cdir/status.json"
  if [ "${6:-OMIT}" != "OMIT" ]; then
    printf '%s\n' "$6" >"$cdir/commit.json"
  fi
}

run_helper() {
  local fix="$1"
  shift
  call_log="$work/$fix/calls.log"
  : >"$call_log"
  status=0
  output=$(FIXTURE="$work/$fix" CALL_LOG="$call_log" PATH="$work/bin:$PATH" \
    "$helper" --repo forge.example/o/r "$@" 2>"$work/$fix/stderr.log") || status=$?
  stderr=$(cat "$work/$fix/stderr.log")
}

check_schema() {
  local lines
  lines=$(printf '%s\n' "$output" | wc -l | tr -d ' ')
  [ "$lines" -eq 1 ] || return 1
  printf '%s\n' "$output" | jq -e '
    (type == "object") and
    ((keys | sort) == ["branch","failed_checks","failed_commit","failed_read","read","repo","status","tip"])
  ' >/dev/null 2>&1
}

jq_eq() {
  local got
  got=$(printf '%s\n' "$output" | jq -c "$1" 2>/dev/null) || return 1
  [ "$got" = "$2" ]
}

verdict() {
  if [ "$2" -eq 0 ]; then
    echo "ok: $1"
  else
    echo "FAIL: $1 (exit $status)"
    printf '%s\n' "$output" | sed 's/^/  stdout: /'
    if [ -n "${stderr:-}" ]; then
      printf '%s\n' "$stderr" | sed 's/^/  stderr: /'
    fi
    fails=$((fails + 1))
  fi
}

init_fixture cancelled-suite "$sha1"
add_commit cancelled-suite "$sha1" "$cancelled_runs" '{"id":1,"conclusion":"cancelled"}' \
  '{"state":"pending","total_count":0}'
run_helper cancelled-suite
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"passed"' &&
   jq_eq '.branch' '"main"' &&
   jq_eq '.tip' "\"$sha1\"" &&
   jq_eq '.read' "[\"$sha1\"]" &&
   jq_eq '.failed_commit' 'null' &&
   jq_eq '.failed_checks' '[]' &&
   jq_eq '.failed_read' 'null'; then
  holds=0
fi
verdict 'a failed gate job in a cancelled suite reads as passed' "$holds"

init_fixture completed-suite "$sha1"
add_commit completed-suite "$sha1" "$cancelled_runs,$tricky_failed_run" \
  '{"id":1,"conclusion":"cancelled"},{"id":2,"conclusion":"failure"}' \
  '{"state":"pending","total_count":0}' \
  "{\"parents\":[{\"sha\":\"$sha2\"}]}"
run_helper completed-suite --walk-parents 3
runs_line=$(grep -n "/commits/$sha1/check-runs" "$call_log" | head -n 1 | cut -d: -f1 || echo 0)
suites_line=$(grep -n "/commits/$sha1/check-suites" "$call_log" | head -n 1 | cut -d: -f1 || echo 0)
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"red"' &&
   jq_eq '.read' "[\"$sha1\"]" &&
   jq_eq '.failed_commit' "\"$sha1\"" &&
   jq_eq '.failed_checks' '["build \"ci\" \\ main"]' &&
   jq_eq '.failed_read' 'null' &&
   [ "$runs_line" -gt 0 ] && [ "$suites_line" -gt "$runs_line" ] &&
   ! grep -q "/commits/$sha1\$" "$call_log"; then
  holds=0
fi
verdict 'a failure in a completed suite reads as red with exact name, runs before suites, and no parent walk' "$holds"

init_fixture suites-unread "$sha1"
add_commit suites-unread "$sha1" "$cancelled_runs" OMIT \
  '{"state":"pending","total_count":0}'
run_helper suites-unread
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.branch' '"main"' &&
   jq_eq '.tip' "\"$sha1\"" &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_commit' 'null' &&
   jq_eq '.failed_checks' '[]' &&
   jq_eq '.failed_read' '"check-suites"'; then
  holds=0
fi
verdict 'a failed suite read fails closed with exit 4 and no check result' "$holds"

init_fixture running-over-red-parent "$sha1"
add_commit running-over-red-parent "$sha1" "$success_run" '{"id":4,"conclusion":"success"}' \
  '{"state":"pending","total_count":1}' "{\"parents\":[{\"sha\":\"$sha2\"}]}"
add_commit running-over-red-parent "$sha2" "$red_parent_run" '{"id":6,"conclusion":"failure"}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha3\"}]}"
run_helper running-over-red-parent --walk-parents 3
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"no-answer"' &&
   jq_eq '.read' "[\"$sha1\",\"$sha2\"]" &&
   jq_eq '.failed_commit' "\"$sha2\"" &&
   jq_eq '.failed_checks' '["unit tests"]' &&
   jq_eq '.failed_read' 'null'; then
  holds=0
fi
verdict 'running tip (pending status over success run) over red parent prints no-answer' "$holds"

init_fixture partly-cancelled-parent "$sha1"
add_commit partly-cancelled-parent "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha2\"}]}"
add_commit partly-cancelled-parent "$sha2" "$cancelled_runs" '{"id":1,"conclusion":"cancelled"}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha3\"}]}"
add_commit partly-cancelled-parent "$sha3" "$red_parent_run" '{"id":6,"conclusion":"failure"}' \
  '{"state":"pending","total_count":0}' '{"parents":[]}'
run_helper partly-cancelled-parent --walk-parents 3
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"running"' &&
   jq_eq '.read' "[\"$sha1\",\"$sha2\"]" &&
   jq_eq '.failed_commit' 'null' &&
   jq_eq '.failed_checks' '[]' &&
   ! grep -q "$sha3" "$call_log"; then
  holds=0
fi
verdict 'running tip over partly cancelled parent prints running and skips red grandparent' "$holds"

init_fixture all-cancelled-parent "$sha1"
add_commit all-cancelled-parent "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha2\"}]}"
add_commit all-cancelled-parent "$sha2" "$all_cancelled_runs" '{"id":5,"conclusion":"cancelled"}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha3\"}]}"
add_commit all-cancelled-parent "$sha3" "$red_parent_run" '{"id":6,"conclusion":"failure"}' \
  '{"state":"pending","total_count":0}' '{"parents":[]}'
run_helper all-cancelled-parent --walk-parents 3
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"no-answer"' &&
   jq_eq '.read' "[\"$sha1\",\"$sha2\",\"$sha3\"]" &&
   jq_eq '.failed_commit' "\"$sha3\"" &&
   jq_eq '.failed_checks' '["unit tests"]'; then
  holds=0
fi
verdict 'running tip over all-cancelled parent over red grandparent prints no-answer' "$holds"

init_fixture cancelled-skipped-only "$sha1"
add_commit cancelled-skipped-only "$sha1" "$all_cancelled_runs" '{"id":5,"conclusion":"cancelled"}' \
  '{"state":"pending","total_count":0}'
run_helper cancelled-skipped-only
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"no-checks"' &&
   jq_eq '.read' "[\"$sha1\"]" &&
   jq_eq '.failed_commit' 'null' &&
   jq_eq '.failed_checks' '[]'; then
  holds=0
fi
verdict 'tip with only cancelled/skipped checks and count-0 pending status prints no-checks' "$holds"

init_fixture three-parent-limit "$sha1"
add_commit three-parent-limit "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha2\"}]}"
add_commit three-parent-limit "$sha2" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha3\"}]}"
add_commit three-parent-limit "$sha3" "$all_cancelled_runs" '{"id":5,"conclusion":"cancelled"}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha4\"}]}"
add_commit three-parent-limit "$sha4" "" "" \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha5\"}]}"
add_commit three-parent-limit "$sha5" "$red_parent_run" '{"id":6,"conclusion":"failure"}' \
  '{"state":"pending","total_count":0}' '{"parents":[]}'
run_helper three-parent-limit --walk-parents 3
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"running"' &&
   jq_eq '.read' "[\"$sha1\",\"$sha2\",\"$sha3\",\"$sha4\"]" &&
   jq_eq '.failed_commit' 'null' &&
   ! grep -q "$sha5" "$call_log"; then
  holds=0
fi
verdict 'three no-answer parents stop before red fourth' "$holds"

init_fixture no-walk-default "$sha1"
add_commit no-walk-default "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"$sha2\"}]}"
add_commit no-walk-default "$sha2" "$red_parent_run" '{"id":6,"conclusion":"failure"}' \
  '{"state":"pending","total_count":0}' '{"parents":[]}'
run_helper no-walk-default
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"running"' &&
   jq_eq '.read' "[\"$sha1\"]" &&
   jq_eq '.failed_commit' 'null' &&
   ! grep -q "/commits/$sha1\$" "$call_log" &&
   ! grep -q "$sha2" "$call_log"; then
  holds=0
fi
verdict 'running tip without --walk-parents prints running and reads no parent' "$holds"

init_fixture combined-status-failure "$sha1"
add_commit combined-status-failure "$sha1" "$success_run" '{"id":4,"conclusion":"success"}' \
  '{"state":"failure","total_count":2}'
run_helper combined-status-failure
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"red"' &&
   jq_eq '.read' "[\"$sha1\"]" &&
   jq_eq '.failed_commit' "\"$sha1\"" &&
   jq_eq '.failed_checks' '["combined status: failure"]'; then
  holds=0
fi
verdict 'combined status failure with count above 0 prints red' "$holds"

init_fixture failed-parent-read "$sha1"
add_commit failed-parent-read "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' OMIT
run_helper failed-parent-read --walk-parents 3
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.branch' '"main"' &&
   jq_eq '.tip' "\"$sha1\"" &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_commit' 'null' &&
   jq_eq '.failed_checks' '[]' &&
   jq_eq '.failed_read' '"parent"'; then
  holds=0
fi
verdict 'failed parent read exits 4 with read-failed and no check result' "$holds"

init_fixture root-commit "$sha1"
add_commit root-commit "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' '{"parents":[]}'
run_helper root-commit --walk-parents 3
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"running"' &&
   jq_eq '.read' "[\"$sha1\"]" &&
   jq_eq '.failed_commit' 'null' &&
   jq_eq '.failed_checks' '[]'; then
  holds=0
fi
verdict 'running root commit with empty parents prints running' "$holds"

init_fixture encoded-branch "$sha256" '"release/1.0\"a#b"' 'release/1.0%22a%23b'
add_commit encoded-branch "$sha256" "$success_run" '{"id":4,"conclusion":"success"}' \
  '{"state":"pending","total_count":0}'
run_helper encoded-branch
holds=1
if [ "$status" -eq 0 ] && check_schema &&
   jq_eq '.status' '"passed"' &&
   jq_eq '.branch' '"release/1.0\"a#b"' &&
   jq_eq '.tip' "\"$sha256\"" &&
   grep -qx 'repos/o/r/git/ref/heads/release/1.0%22a%23b' "$call_log"; then
  holds=0
fi
verdict 'default branch with slash, quote, and hash is encoded per segment and supports SHA-256' "$holds"

init_fixture bad-tip 'not-hex'
run_helper bad-tip
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.branch' '"main"' &&
   jq_eq '.tip' 'null' &&
   jq_eq '.failed_read' '"tip"'; then
  holds=0
fi
verdict 'non-hex tip SHA fails closed with exit 4' "$holds"

init_fixture abbrev-tip '8d19ae8'
run_helper abbrev-tip
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.tip' 'null' &&
   jq_eq '.failed_read' '"tip"'; then
  holds=0
fi
verdict 'abbreviated tip SHA fails closed with exit 4' "$holds"

init_fixture abbrev-parent "$sha1"
add_commit abbrev-parent "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' '{"parents":[{"sha":"8d19ae8"}]}'
run_helper abbrev-parent --walk-parents 3
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_read' '"parent"'; then
  holds=0
fi
verdict 'abbreviated parent SHA fails closed with exit 4' "$holds"

init_fixture bad-parent-entry "$sha1"
add_commit bad-parent-entry "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' '{"parents":[{}]}'
run_helper bad-parent-entry --walk-parents 3
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_read' '"parent"'; then
  holds=0
fi
verdict 'parent array entry missing sha fails closed instead of ending walk' "$holds"

init_fixture root-sentinel-parent "$sha1"
add_commit root-sentinel-parent "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' '{"parents":[{"sha":"ROOT"}]}'
run_helper root-sentinel-parent --walk-parents 3
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_read' '"parent"'; then
  holds=0
fi
verdict 'parent sha equal to ROOT sentinel fails closed instead of clearing hold' "$holds"

init_fixture nul-tip "${sha1}\\u0000def"
run_helper nul-tip
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.tip' 'null' &&
   jq_eq '.failed_read' '"tip"'; then
  holds=0
fi
verdict 'tip sha with embedded NUL fails closed' "$holds"

init_fixture nul-parent "$sha1"
add_commit nul-parent "$sha1" "$running_run" '{"id":3,"conclusion":null}' \
  '{"state":"pending","total_count":0}' "{\"parents\":[{\"sha\":\"${sha2}\\u0000evil\"}]}"
add_commit nul-parent "$sha2" "$success_run" '{"id":4,"conclusion":"success"}' \
  '{"state":"pending","total_count":0}' '{"parents":[]}'
run_helper nul-parent --walk-parents 3
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_read' '"parent"'; then
  holds=0
fi
verdict 'parent sha with embedded NUL fails closed' "$holds"

init_fixture incomplete-runs "$sha1"
add_commit incomplete-runs "$sha1" "" "" '{"state":"pending","total_count":0}'
printf '{"total_count":1,"check_runs":[]}\n' >"$work/incomplete-runs/commits/$sha1/check-runs.json"
run_helper incomplete-runs
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_read' '"check-runs"'; then
  holds=0
fi
verdict 'incomplete check-runs page fails closed with exit 4' "$holds"

init_fixture incomplete-suites "$sha1"
add_commit incomplete-suites "$sha1" "$cancelled_runs" '{"id":1,"conclusion":"cancelled"}' \
  '{"state":"pending","total_count":0}'
printf '{"total_count":2,"check_suites":[{"id":1,"conclusion":"cancelled"}]}\n' \
  >"$work/incomplete-suites/commits/$sha1/check-suites.json"
run_helper incomplete-suites
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_read' '"check-suites"'; then
  holds=0
fi
verdict 'incomplete check-suites page fails closed with exit 4' "$holds"

init_fixture missing-conclusion "$sha1"
add_commit missing-conclusion "$sha1" '{"check_suite":{"id":3},"name":"ci"}' \
  '{"id":3,"conclusion":null}' '{"state":"pending","total_count":0}' '{"parents":[]}'
run_helper missing-conclusion --walk-parents 3
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.read' '[]' &&
   jq_eq '.failed_read' '"check-runs"'; then
  holds=0
fi
verdict 'check run missing conclusion key fails closed instead of reading as running' "$holds"

init_fixture bad-branch "$sha1" '"../tags/v1"'
run_helper bad-branch
holds=1
if [ "$status" -eq 4 ] && check_schema &&
   jq_eq '.status' '"read-failed"' &&
   jq_eq '.branch' 'null' &&
   jq_eq '.tip' 'null' &&
   jq_eq '.failed_read' '"repo"'; then
  holds=0
fi
verdict 'default branch with path-traversal segment fails closed' "$holds"

mkdir -p "$work/cli-help" "$work/cli-octal" "$work/cli-overflow"
call_log="$work/cli-help/calls.log"
: >"$call_log"
status=0
output=$(CALL_LOG="$call_log" PATH="$work/bin:$PATH" "$helper" --help 2>"$work/cli-help/stderr.log") || status=$?
stderr=$(cat "$work/cli-help/stderr.log")
holds=1
if [ "$status" -eq 0 ] && printf '%s\n' "$output" | grep -q -- '--walk-parents' && [ ! -s "$call_log" ]; then
  holds=0
fi
verdict '--help exits 0 and does not call gh' "$holds"

call_log="$work/cli-octal/calls.log"
: >"$call_log"
status=0
output=$(CALL_LOG="$call_log" PATH="$work/bin:$PATH" "$helper" --repo forge.example/o/r --walk-parents 08 2>"$work/cli-octal/stderr.log") || status=$?
stderr=$(cat "$work/cli-octal/stderr.log")
holds=1
if [ "$status" -eq 64 ] && [ -z "$output" ] && [ -n "$stderr" ] && [ ! -s "$call_log" ]; then
  holds=0
fi
verdict '--walk-parents 08 exits 64 and does not call gh' "$holds"

call_log="$work/cli-overflow/calls.log"
: >"$call_log"
status=0
output=$(CALL_LOG="$call_log" PATH="$work/bin:$PATH" "$helper" --repo forge.example/o/r --walk-parents 999999999999999999999999 2>"$work/cli-overflow/stderr.log") || status=$?
stderr=$(cat "$work/cli-overflow/stderr.log")
holds=1
if [ "$status" -eq 64 ] && [ -z "$output" ] && [ -n "$stderr" ] && [ ! -s "$call_log" ]; then
  holds=0
fi
verdict 'oversized --walk-parents exits 64 and does not call gh' "$holds"

mkdir -p "$work/no-gh-bin" "$work/no-gh"
ln -s "$(command -v awk)" "$work/no-gh-bin/awk"
status=0
output=$(PATH="$work/no-gh-bin" /bin/bash "$helper" --repo forge.example/o/r 2>"$work/no-gh/stderr.log") || status=$?
stderr=$(cat "$work/no-gh/stderr.log")
holds=1
if [ "$status" -eq 69 ] && [ -z "$output" ] && [ -n "$stderr" ]; then
  holds=0
fi
verdict 'missing gh exits 69' "$holds"

[ "$fails" -eq 0 ]
