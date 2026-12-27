#!/usr/bin/env bash
# delegation-status.sh: print who owns landing and cleanup in one repository,
# from the delegation record at the default branch's tip on the forge. It
# reads through gh, needs no checkout, and changes nothing. It also proves an
# install knows the record: one without this script predates delegation.
#
# Usage:
#   delegation-status.sh --repo host/owner/name
#   delegation-status.sh --help
#
# references/delegation.md holds the record's grammar and the cutover
# procedure. Stdout is one line for people, then the machine-readable result:
#   OK delegation <json>              delegation_format, generation, landing,
#                                     and cleanup; generation is null when
#                                     the repository has no record
#   STOP bad-delegation <json>        the record is malformed or unknown
#   LOOKUP_FAILED delegation <json>   a read failed; unknown is not absence
# Exit codes: 0 OK; 2 STOP; 4 LOOKUP_FAILED; 64 usage; 69 gh or the bundled
# delegation-record.sh missing.
set -u

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}
die_usage() { echo "delegation-status.sh: $1" >&2; usage; }

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; sed -n '2,/^set -u$/p' "$0" | sed '$d'; exit 0 ;;
esac

REPO_SPEC=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) ;;
    *) die_usage "unknown option: $1" ;;
  esac
  [ $# -ge 2 ] || die_usage "$1 requires a value"
  REPO_SPEC="$2"
  shift 2
done
case "$REPO_SPEC" in
  */*/*/*|*[!A-Za-z0-9._/-]*) die_usage "--repo must be host/owner/name" ;;
  ?*/?*/?*) ;;
  *) die_usage "--repo must be host/owner/name" ;;
esac
FORGE_HOST="${REPO_SPEC%%/*}"
REPO="${REPO_SPEC#*/}"
case "$FORGE_HOST" in
  ''|*[!A-Za-z0-9.-]*|.*|-*|*..*|*.-*|*-.|*.) die_usage "--repo has an invalid host" ;;
esac

command -v gh >/dev/null 2>&1 \
  || { echo "delegation-status.sh: gh (GitHub CLI) not found on PATH" >&2; exit 69; }
READER="$(cd "$(dirname "$0")" && pwd)/delegation-record.sh"
[ -r "$READER" ] \
  || { echo "delegation-status.sh: delegation-record.sh is missing beside $0" >&2; exit 69; }

result() {
  local detail="$3"
  detail="${detail//\\/\\\\}"
  detail="${detail//\"/\\\"}"
  printf '%s %s {"detail":"%s"}\n' "$1" "$2" "$detail"
}
stop() { result STOP "$1" "$2"; exit 2; }
lookup_failed() { result LOOKUP_FAILED "$1" "$2"; exit 4; }
forge() { gh api --hostname "$FORGE_HOST" "$@" </dev/null 2>/dev/null; }
is_oid() { case "$1" in *[!0-9a-f]*|'') return 1 ;; esac; [ "${#1}" -eq 40 ]; }

# shellcheck source=delegation-record.sh
. "$READER"

TMPD=$(mktemp -d) || lookup_failed tmp "mktemp failed"
trap 'rm -rf -- "$TMPD"' EXIT

BRANCH=$(forge "repos/$REPO" --jq '.default_branch | split("/") | map(@uri) | join("/")') \
  && [ -n "$BRANCH" ] \
  || lookup_failed delegation "could not read the default branch of $REPO"
TIP=$(forge "repos/$REPO/git/ref/heads/$BRANCH" --jq .object.sha) && is_oid "$TIP" \
  || lookup_failed delegation "could not read the tip of $BRANCH in $REPO"
WHERE="${BRANCH}'s tip ${TIP:0:12}"
ENTRY=$(forge "repos/$REPO/git/trees/$TIP" \
  --jq "if .truncated then \"truncated\" else (.tree[] | select(.path == \"$DELEGATION_FILE\") | \"\(.mode) \(.type) \(.sha)\t\(.path)\"), \"end\" end") \
  || lookup_failed delegation "could not list the files at $WHERE"
case "$ENTRY" in
  end) ENTRY="" ;;
  *$'\n'end) ENTRY="${ENTRY%$'\n'end}" ;;
  *) lookup_failed delegation "the file list at $WHERE is incomplete" ;;
esac

if delegation_entry "$ENTRY" "$WHERE"; then
  BLOB="${ENTRY#* blob }"
  BLOB="${BLOB%%$'\t'*}"
  is_oid "$BLOB" || lookup_failed delegation "could not read $DELEGATION_FILE's object name at $WHERE"
  forge -H 'Accept: application/vnd.github.raw' "repos/$REPO/git/blobs/$BLOB" > "$TMPD/record" \
    || lookup_failed delegation "could not read $DELEGATION_FILE at $WHERE"
  parse_delegation_record "$TMPD/record" "$WHERE"
fi
delegation_summary
printf 'OK delegation {%s}\n' "$(delegation_fields)"
