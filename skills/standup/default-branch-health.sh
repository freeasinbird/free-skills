#!/usr/bin/env bash
# default-branch-health.sh: read one repository's default branch health from
# GitHub and print one JSON object. Read-only by construction: every run
# resolves the default branch and its tip afresh using GET reads only, and
# never retries or caches a read.
#
# Usage:
#   default-branch-health.sh --repo host/owner/name [--walk-parents N]
#   default-branch-health.sh --help
#
# Options:
#   --repo host/owner/name  Repository to read (required).
#   --walk-parents N        Walk up to N first parents when the tip's checks
#                           still run with no failure (0 or a whole number
#                           without leading zeros; default 0).
#   --help, -h              Print this help and exit 0 without calling gh.
#
# Commit classification (first match wins):
#   - Failed: a check run concluded failure, timed_out, or startup_failure
#     whose check suite did not conclude cancelled; or a combined status of
#     failure or error with total_count above 0. A failure inside a cancelled
#     check suite reads as cancelled. Check runs are read before check suites.
#   - Running: a check run has no conclusion, or the combined status is
#     pending with total_count above 0.
#   - Passed: a check run concluded success, or the combined status is success
#     with total_count above 0.
#   - No checks: none of the above. Cancelled or skipped checks, and a
#     combined status with total_count 0, never count as failure, running, or
#     pass.
#
# Parent walk:
#   Only a tip whose checks still run with no failure is walked, along first
#   parents, at most N commits back. The walk stops at the first parent with
#   a failure, or with a pass and nothing running. A parent whose checks still
#   run with no failure, were all cancelled or skipped, or do not exist is
#   read past. A root commit ends the walk.
#
# Output:
#   One JSON line on stdout with all eight keys:
#     repo           The --repo value.
#     branch         The default branch name, or null if unresolved.
#     tip            The tip commit SHA, or null if unresolved.
#     status         One of: red, no-answer, running, passed, no-checks,
#                    read-failed.
#     read           Array of commit SHAs whose checks were read, tip first.
#     failed_commit  SHA of the failing commit, or null.
#     failed_checks  Array of failing check names on failed_commit (plus
#                    "combined status: <state>" when combined status failed).
#     failed_read    Name of the read that failed, or null.
#
#   On read-failed, read and failed_checks are empty and failed_commit is
#   null; branch and tip stay when they were already resolved.
#
# Exit codes:
#   0   red, no-answer, running, passed, or no-checks
#   4   read-failed (a forge read failed or returned an untrusted value)
#   64  usage error on stderr
#   69  gh or awk missing, or temporary directory creation failed
#
# Runs under bash 3.2 (macOS /bin/bash) with BWK awk and gh.
set -u

REPO_SPEC=""
WALK_PARENTS="0"

print_help() {
  local first=1 line
  while IFS= read -r line; do
    if [ "$first" -eq 1 ]; then
      first=0
      continue
    fi
    [ "$line" = "set -u" ] && break
    printf '%s\n' "$line"
  done <"$0"
}

usage() {
  print_help >&2
  exit 64
}

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; print_help; exit 0 ;;
esac

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --repo|--walk-parents) ;;
    *) echo "default-branch-health.sh: unknown option: $opt" >&2; usage ;;
  esac
  [ $# -ge 2 ] || { echo "default-branch-health.sh: $opt requires a value" >&2; usage; }
  val="$2"; shift 2
  [ -n "$val" ] || { echo "default-branch-health.sh: $opt requires a non-empty value" >&2; usage; }
  case "$opt" in
    --repo) REPO_SPEC="$val" ;;
    --walk-parents) WALK_PARENTS="$val" ;;
  esac
done

[ -n "$REPO_SPEC" ] || usage
case "$REPO_SPEC" in
  */*/*/*|*[!A-Za-z0-9._/-]*)
    echo "default-branch-health.sh: --repo must be host/owner/name" >&2; usage ;;
  ?*/?*/?*) ;;
  *) echo "default-branch-health.sh: --repo must be host/owner/name" >&2; usage ;;
esac
FORGE_HOST="${REPO_SPEC%%/*}"
REPO="${REPO_SPEC#*/}"
OWNER="${REPO%%/*}"
NAME="${REPO#*/}"
case "$FORGE_HOST" in
  ''|*[!A-Za-z0-9.-]*|.*|-*|*..*|*.-*|*-.|*.)
    echo "default-branch-health.sh: --repo has an invalid host" >&2; usage ;;
esac
case "$OWNER" in
  ''|.|..) echo "default-branch-health.sh: --repo has an invalid owner" >&2; usage ;;
esac
case "$NAME" in
  ''|.|..) echo "default-branch-health.sh: --repo has an invalid repository name" >&2; usage ;;
esac

case "$WALK_PARENTS" in
  0) ;;
  ''|0*|*[!0-9]*)
    echo "default-branch-health.sh: --walk-parents must be 0 or a positive integer without leading zeros" >&2
    usage ;;
esac
if ! [ "$WALK_PARENTS" -ge 0 ] 2>/dev/null; then
  echo "default-branch-health.sh: --walk-parents is out of range" >&2
  usage
fi

for tool in gh awk; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "default-branch-health.sh: $tool not found on PATH" >&2
    exit 69
  }
done

TMPD=$(mktemp -d) || { echo "default-branch-health.sh: mktemp failed" >&2; exit 69; }
trap 'rm -rf "$TMPD"' EXIT

GH_GODEBUG=$(printf '%s' "${GODEBUG:-}" | awk -F ',' '
  {
    out = ""
    for (i = 1; i <= NF; i++) {
      if ($i ~ /http2debug/) continue
      if (out != "") out = out ","
      out = out $i
    }
    printf "%s", out
  }
')

BRANCH_JSON="null"
BRANCH_URI=""
TIP_SHA=""
TIP_JSON="null"
READ_SHAS=""

emit_json() {
  printf '{"repo":"%s","branch":%s,"tip":%s,"status":"%s","read":[%s],"failed_commit":%s,"failed_checks":%s,"failed_read":%s}\n' \
    "$REPO_SPEC" "$BRANCH_JSON" "$TIP_JSON" "$1" "$2" "$3" "$4" "$5"
}

fail_read() {
  emit_json "read-failed" "" "null" "[]" "\"$1\""
  exit 4
}

is_hex_sha() {
  case "${#1}" in
    40|64) ;;
    *) return 1 ;;
  esac
  case "$1" in
    ''|*[!0-9a-fA-F]*) return 1 ;;
    *) return 0 ;;
  esac
}

run_gh() {
  local out_file="$1"
  shift
  GODEBUG="$GH_GODEBUG" gh api --hostname "$FORGE_HOST" "$@" >"$out_file" 2>/dev/null
}

read_single_line() {
  local file="$1" count=0 line=""
  SINGLE_LINE=""
  while IFS= read -r line || [ -n "$line" ]; do
    count=$((count + 1))
    if [ "$count" -eq 1 ]; then
      SINGLE_LINE="$line"
    else
      return 1
    fi
  done <"$file"
  [ "$count" -eq 1 ]
}

JQ_REPO='if (type == "object") and (.default_branch | type == "string") and (.default_branch | length > 0) and (.default_branch | contains("\u0000") | not) and (.default_branch | split("/") | all(length > 0 and . != "." and . != "..")) then (.default_branch | tojson), (.default_branch | split("/") | map(@uri) | join("/")) else error("bad default_branch") end'
JQ_TIP='if (type == "object") and (.object | type == "object") and (.object.sha | type == "string") and ((.object.sha | length) == 40 or (.object.sha | length) == 64) and (.object.sha | explode | all((. >= 48 and . <= 57) or (. >= 65 and . <= 70) or (. >= 97 and . <= 102))) then .object.sha else error("bad tip") end'
JQ_RUNS='if (type == "object") and (.check_runs | type == "array") and (.total_count | type == "number") and ((.total_count | tostring) | (length > 0) and (explode | all(. >= 48 and . <= 57))) then "PAGE\t\(.total_count)\t\(.check_runs | length)", (.check_runs[] | if (type == "object") and (.check_suite | type == "object") and (.check_suite.id | type == "number") and ((.check_suite.id | tostring) | (length > 0) and (explode | all(. >= 48 and . <= 57))) and (.name | type == "string") and (.name | length > 0) and has("conclusion") and (.conclusion == null or .conclusion == "success" or .conclusion == "failure" or .conclusion == "neutral" or .conclusion == "cancelled" or .conclusion == "skipped" or .conclusion == "timed_out" or .conclusion == "action_required" or .conclusion == "stale" or .conclusion == "startup_failure") then "\(.check_suite.id)\t\(.conclusion // "running")\t\(.name | tojson)" else error("bad check_run") end) else error("bad check_runs") end'
JQ_SUITES='if (type == "object") and (.check_suites | type == "array") and (.total_count | type == "number") and ((.total_count | tostring) | (length > 0) and (explode | all(. >= 48 and . <= 57))) then "PAGE\t\(.total_count)\t\(.check_suites | length)", (.check_suites[] | if (type == "object") and (.id | type == "number") and ((.id | tostring) | (length > 0) and (explode | all(. >= 48 and . <= 57))) and has("conclusion") and (.conclusion == null or .conclusion == "success" or .conclusion == "failure" or .conclusion == "neutral" or .conclusion == "cancelled" or .conclusion == "skipped" or .conclusion == "timed_out" or .conclusion == "action_required" or .conclusion == "stale" or .conclusion == "startup_failure") then if .conclusion == "cancelled" then (.id | tostring) else empty end else error("bad check_suite") end) else error("bad check_suites") end'
JQ_STATUS='if (type == "object") and (.state == "failure" or .state == "error" or .state == "pending" or .state == "success") and (.total_count | type == "number") and ((.total_count | tostring) | (length > 0) and (explode | all(. >= 48 and . <= 57))) then "\(.state)\t\(.total_count)" else error("bad status") end'
JQ_PARENT='if (type == "object") and (.parents | type == "array") then if (.parents | length) == 0 then "ROOT" elif (.parents[0] | type == "object") and (.parents[0].sha | type == "string") and ((.parents[0].sha | length) == 40 or (.parents[0].sha | length) == 64) and (.parents[0].sha | explode | all((. >= 48 and . <= 57) or (. >= 65 and . <= 70) or (. >= 97 and . <= 102))) then .parents[0].sha else error("bad parent") end else error("bad parents") end'

GH_OUT="$TMPD/gh.out"
RUNS_OUT="$TMPD/runs.out"
SUITES_OUT="$TMPD/suites.out"
STATUS_OUT="$TMPD/status.out"
CLASS_OUT="$TMPD/class.out"

run_gh "$GH_OUT" --jq "$JQ_REPO" "repos/$REPO" || fail_read "repo"
repo_lines=0
b_json=""
b_uri=""
while IFS= read -r line || [ -n "$line" ]; do
  repo_lines=$((repo_lines + 1))
  case "$repo_lines" in
    1) b_json="$line" ;;
    2) b_uri="$line" ;;
    *) fail_read "repo" ;;
  esac
done <"$GH_OUT"
[ "$repo_lines" -eq 2 ] || fail_read "repo"
case "$b_json" in
  \"?*\") ;;
  *) fail_read "repo" ;;
esac
case "$b_uri" in
  ''|*[!A-Za-z0-9._~/%-]*) fail_read "repo" ;;
esac
BRANCH_JSON="$b_json"
BRANCH_URI="$b_uri"

run_gh "$GH_OUT" --jq "$JQ_TIP" "repos/$REPO/git/ref/heads/$BRANCH_URI" || fail_read "tip"
read_single_line "$GH_OUT" || fail_read "tip"
is_hex_sha "$SINGLE_LINE" || fail_read "tip"
TIP_SHA="$SINGLE_LINE"
TIP_JSON="\"$TIP_SHA\""

COMMIT_CLASS=""
COMMIT_FAILED_CHECKS="[]"

read_commit() {
  local sha="$1" status_state="" status_count="" tab=$'\t' awk_rc=0 cls_lines=0 c_cls="" c_checks=""

  run_gh "$RUNS_OUT" --paginate --jq "$JQ_RUNS" "repos/$REPO/commits/$sha/check-runs?per_page=100" || fail_read "check-runs"
  [ -s "$RUNS_OUT" ] || fail_read "check-runs"

  run_gh "$SUITES_OUT" --paginate --jq "$JQ_SUITES" "repos/$REPO/commits/$sha/check-suites?per_page=100" || fail_read "check-suites"
  [ -s "$SUITES_OUT" ] || fail_read "check-suites"

  run_gh "$STATUS_OUT" --jq "$JQ_STATUS" "repos/$REPO/commits/$sha/status" || fail_read "status"
  read_single_line "$STATUS_OUT" || fail_read "status"
  case "$SINGLE_LINE" in
    *"$tab"*"$tab"*) fail_read "status" ;;
    *"$tab"*) ;;
    *) fail_read "status" ;;
  esac
  status_state="${SINGLE_LINE%%$tab*}"
  status_count="${SINGLE_LINE#*$tab}"
  case "$status_state" in
    failure|error|pending|success) ;;
    *) fail_read "status" ;;
  esac
  case "$status_count" in
    ''|*[!0-9]*) fail_read "status" ;;
  esac

  awk -F '\t' -v st="$status_state" -v cnt="$status_count" '
    FNR == 1 { fidx++ }
    fidx == 1 {
      if ($1 == "PAGE") {
        if (NF != 3 || $2 !~ /^[0-9]+$/ || $3 !~ /^[0-9]+$/) { bad = 2; exit 2 }
        suite_pages++
        if ($2 + 0 > suite_expected) suite_expected = $2 + 0
        suite_seen += $3 + 0
        next
      }
      if (NF == 1 && $0 ~ /^[0-9]+$/) { gone[$0] = 1; next }
      bad = 2; exit 2
    }
    fidx == 2 {
      if ($1 == "PAGE") {
        if (NF != 3 || $2 !~ /^[0-9]+$/ || $3 !~ /^[0-9]+$/) { bad = 3; exit 3 }
        run_pages++
        if ($2 + 0 > run_expected) run_expected = $2 + 0
        run_page_len += $3 + 0
        next
      }
      if (NF != 3) { bad = 3; exit 3 }
      sid = $1; concl = $2; name_json = $3
      if (sid !~ /^[0-9]+$/) { bad = 3; exit 3 }
      if (substr(name_json, 1, 1) != "\"" || substr(name_json, length(name_json), 1) != "\"" || length(name_json) < 3) {
        bad = 3; exit 3
      }
      run_rows++
      if ((sid in gone) && (concl == "failure" || concl == "timed_out" || concl == "startup_failure")) {
        concl = "cancelled"
      }
      if (concl == "failure" || concl == "timed_out" || concl == "startup_failure") {
        has_fail = 1
        if (failed_list != "") failed_list = failed_list ","
        failed_list = failed_list name_json
      } else if (concl == "running") {
        has_running = 1
      } else if (concl == "success") {
        has_pass = 1
      } else if (concl != "cancelled" && concl != "skipped" && concl != "neutral" && concl != "stale" && concl != "action_required") {
        bad = 3; exit 3
      }
    }
    END {
      if (bad) exit bad
      if (suite_pages < 1 || suite_seen < suite_expected) exit 2
      if (run_pages < 1 || run_rows != run_page_len || run_rows < run_expected) exit 3
      if (cnt + 0 > 0) {
        if (st == "failure" || st == "error") {
          has_fail = 1
          if (failed_list != "") failed_list = failed_list ","
          failed_list = failed_list "\"combined status: " st "\""
        } else if (st == "pending") {
          has_running = 1
        } else if (st == "success") {
          has_pass = 1
        } else {
          exit 4
        }
      }
      if (has_fail) cls = "failed"
      else if (has_running) cls = "running"
      else if (has_pass) cls = "passed"
      else cls = "no-checks"
      print cls
      print "[" failed_list "]"
    }
  ' "$SUITES_OUT" "$RUNS_OUT" >"$CLASS_OUT" || awk_rc=$?

  case "$awk_rc" in
    0) ;;
    2) fail_read "check-suites" ;;
    3) fail_read "check-runs" ;;
    *) fail_read "status" ;;
  esac

  while IFS= read -r line || [ -n "$line" ]; do
    cls_lines=$((cls_lines + 1))
    case "$cls_lines" in
      1) c_cls="$line" ;;
      2) c_checks="$line" ;;
      *) fail_read "check-runs" ;;
    esac
  done <"$CLASS_OUT"
  [ "$cls_lines" -eq 2 ] || fail_read "check-runs"

  COMMIT_CLASS="$c_cls"
  COMMIT_FAILED_CHECKS="$c_checks"
  if [ -n "$READ_SHAS" ]; then
    READ_SHAS="$READ_SHAS,\"$sha\""
  else
    READ_SHAS="\"$sha\""
  fi
}

read_commit "$TIP_SHA"
case "$COMMIT_CLASS" in
  failed)
    emit_json "red" "$READ_SHAS" "\"$TIP_SHA\"" "$COMMIT_FAILED_CHECKS" "null"
    exit 0 ;;
  passed)
    emit_json "passed" "$READ_SHAS" "null" "[]" "null"
    exit 0 ;;
  no-checks)
    emit_json "no-checks" "$READ_SHAS" "null" "[]" "null"
    exit 0 ;;
  running) ;;
  *) fail_read "check-runs" ;;
esac

cur="$TIP_SHA"
walked=0
while [ "$walked" -lt "$WALK_PARENTS" ]; do
  run_gh "$GH_OUT" --jq "$JQ_PARENT" "repos/$REPO/commits/$cur" || fail_read "parent"
  read_single_line "$GH_OUT" || fail_read "parent"
  if [ "$SINGLE_LINE" = "ROOT" ]; then
    break
  fi
  is_hex_sha "$SINGLE_LINE" || fail_read "parent"
  cur="$SINGLE_LINE"
  walked=$((walked + 1))

  read_commit "$cur"
  case "$COMMIT_CLASS" in
    failed)
      emit_json "no-answer" "$READ_SHAS" "\"$cur\"" "$COMMIT_FAILED_CHECKS" "null"
      exit 0 ;;
    passed)
      emit_json "running" "$READ_SHAS" "null" "[]" "null"
      exit 0 ;;
    running|no-checks) ;;
    *) fail_read "check-runs" ;;
  esac
done

emit_json "running" "$READ_SHAS" "null" "[]" "null"
exit 0
