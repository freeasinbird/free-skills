#!/usr/bin/env bash
# listing-trackers.sh: print the open issues in one repository whose
# `## Units` section lists a given closed issue, as a ticked or unticked
# `- [ ] <ref>` line. Read-only: it makes one paginated read of the closed
# issue's cross-references and writes nothing. Its output is for a report
# only; it never makes a tracker one that merge-cleanup may edit. See
# references/project-obligations.md §unrefreshed-trackers.
#
# Usage:
#   listing-trackers.sh --repo host/owner/name --issue N
#   listing-trackers.sh --repo host/owner/name --issue owner/name#N
#   listing-trackers.sh --help
#
# --repo is the merged pull request's repository, the only one whose issues
# are printed. A bare --issue number belongs to that repository; the longer
# form names a closing issue in another repository on the same host. A line
# matches as a whole and by the full reference, so #10 never matches #100,
# and `#N` counts only when the closed issue is in --repo. A tracker the
# account can't read, and one kept in a comment, stay unlisted.
#
# Stdout is the matching issue numbers, one per line, ascending, and nothing
# else. Titles, bodies, and gh's error text are never printed, because
# anyone who can open an issue can write them. A transient read failure is
# tried up to three times, with one stderr line per retry. Exit codes:
#   0   the read finished; no output means no open tracker lists the issue
#   4   LOOKUP_FAILED on stderr: the read failed, and nothing was printed
#   64  usage on stderr
#   69  gh, mktemp, or sort missing, or mktemp failed
#
# The argument checks and the gh_read retry are copied from
# tracker-refresh.sh, which explains them. Runs under bash 3.2 (macOS
# /bin/bash) as well as newer bash.
set -u

REPO_SPEC="" ISSUE=""

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}
usage_error() { echo "listing-trackers.sh: $1" >&2; usage; }

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; sed -n '2,/^set -u$/p' "$0" | sed '$d'; exit 0 ;;
esac

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --repo|--issue) ;;
    *) usage_error "unknown option: $opt" ;;
  esac
  [ $# -ge 2 ] || usage_error "$opt requires a value"
  val="$2"; shift 2
  [ -n "$val" ] || usage_error "$opt requires a non-empty value"
  case "$opt" in
    --repo) REPO_SPEC="$val" ;;
    --issue) ISSUE="$val" ;;
  esac
done

[ -n "$REPO_SPEC" ] && [ -n "$ISSUE" ] || usage
case "$REPO_SPEC" in
  */*/*/*|*[!A-Za-z0-9._/-]*) usage_error "--repo must be host/owner/name" ;;
  ?*/?*/?*) ;;
  *) usage_error "--repo must be host/owner/name" ;;
esac
FORGE_HOST="${REPO_SPEC%%/*}"
REPO="${REPO_SPEC#*/}"
case "$FORGE_HOST" in
  ''|*[!A-Za-z0-9.-]*|.*|-*|*..*|*.-*|*-.|*.) usage_error "--repo has an invalid host" ;;
esac
case "$ISSUE" in
  *'#'*) ISSUE_REPO="${ISSUE%%#*}" ISSUE_NUMBER="${ISSUE#*#}" ;;
  *) ISSUE_REPO="$REPO" ISSUE_NUMBER="$ISSUE" ;;
esac
case "$ISSUE_REPO" in
  */*/*|*[!A-Za-z0-9._/-]*) usage_error "--issue must be N or owner/name#N" ;;
  ?*/?*) ;;
  *) usage_error "--issue must be N or owner/name#N" ;;
esac
case "$ISSUE_NUMBER" in
  ''|*[!0-9]*|0*) usage_error "--issue number must be a positive integer without leading zeros" ;;
esac

for tool in gh mktemp sort; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "listing-trackers.sh: $tool not found on PATH" >&2
    exit 69
  }
done

TMPD=$(mktemp -d) || { echo "listing-trackers.sh: mktemp failed" >&2; exit 69; }
trap 'rm -rf "$TMPD"' EXIT

lowercase() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }
REPO_LC=$(lowercase "$REPO")
ISSUE_REPO_LC=$(lowercase "$ISSUE_REPO")

GH_ERR="$TMPD/gh.err" GH_OUT="$TMPD/gh.out"
GH_GODEBUG=$(printf '%s' "${GODEBUG:-}" | sed -E 's/(^|,)[^,]*http2debug[^,]*//g; s/^,//')
gh_err_permanent() {
  grep -qi 'rate limit' "$GH_ERR" && return 1
  grep -qE '\(HTTP (401|403|404|422)\)|^HTTP (401|403|404|422):|^(GraphQL|gh): Could not resolve to ' "$GH_ERR"
}
GH_READ_ATTEMPTS=3
gh_read() {
  local label="$1" attempt=1 rc
  shift
  while :; do
    GH_DEBUG= GODEBUG="$GH_GODEBUG" gh "$@" </dev/null >"$GH_OUT" 2>"$GH_ERR" \
      && { cat -- "$GH_OUT"; return; }
    rc=$?
    { [ "$attempt" -lt "$GH_READ_ATTEMPTS" ] && ! gh_err_permanent; } || return "$rc"
    echo "listing-trackers.sh: forge read failed (attempt $attempt of $GH_READ_ATTEMPTS): $label; retrying in ${attempt}s" >&2
    sleep "$attempt"
    attempt=$((attempt + 1))
  done
}

REFS="\"$ISSUE_REPO_LC#$ISSUE_NUMBER\""
[ "$ISSUE_REPO_LC" != "$REPO_LC" ] || REFS="$REFS, \"#$ISSUE_NUMBER\""

QUERY='query($owner:String!,$name:String!,$number:Int!,$endCursor:String){
  repository(owner:$owner,name:$name){issue(number:$number){
    timelineItems(itemTypes:[CROSS_REFERENCED_EVENT],first:50,after:$endCursor){
      pageInfo{hasNextPage endCursor}
      nodes{... on CrossReferencedEvent{source{__typename
        ... on Issue{number state body repository{nameWithOwner}}}}}}}}}'

FILTER='[('"$REFS"') | "- [ ] " + ., "- [x] " + .] as $wanted
  | .data.repository.issue.timelineItems.nodes[].source
  | select(.__typename == "Issue" and .state == "OPEN")
  | select((.repository.nameWithOwner | ascii_downcase) == "'"$REPO_LC"'")
  | select(
      "\n" + (.body // "" | gsub("\r"; "")) | split("\n## ")[1:]
      | map(split("\n") | select(.[0] | test("^Units[ \t]*$")) | .[1:][]
            | sub("[ \t]+$"; "") | ascii_downcase)
      | any(IN($wanted[])))
  | .number'

LABEL="cross-references of $ISSUE_REPO#$ISSUE_NUMBER"
gh_read "$LABEL" api graphql --hostname "$FORGE_HOST" --paginate \
  -f owner="${ISSUE_REPO%%/*}" -f name="${ISSUE_REPO#*/}" -F number="$ISSUE_NUMBER" \
  -f query="$QUERY" --jq "$FILTER" >"$TMPD/numbers" || {
  echo "listing-trackers.sh: LOOKUP_FAILED $LABEL" >&2
  exit 4
}
sort -un "$TMPD/numbers"
