#!/usr/bin/env bash
# delegation-status.sh: print who owns landing and cleanup in one repository,
# from the delegation record on the repository remote. It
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
# shellcheck source=delegation-record.sh
. "$READER"

read_delegation_record "$REPO" gh api --hostname "$FORGE_HOST" 2>/dev/null
delegation_summary
printf 'OK delegation {%s}\n' "$(delegation_fields)"
