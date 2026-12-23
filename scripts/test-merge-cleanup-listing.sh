#!/usr/bin/env bash
# Offline validation matrix for skills/merge-cleanup/listing-trackers.sh.
# A gh shim serves pages of cross-reference events from fixture files and
# applies the script's own --jq filter with jq, page by page, as gh does.
#
# Usage: test-merge-cleanup-listing.sh
#
# To run it under macOS /bin/bash 3.2, put a `bash` symlink to /bin/bash
# first on PATH, as test-merge-cleanup-refresh.sh describes.
# Exit codes: 0 all passed, 1 a case failed.
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SUT="${LISTING_TRACKERS_SCRIPT:-$ROOT/skills/merge-cleanup/listing-trackers.sh}"
[ -x "$SUT" ] || { echo "not executable: $SUT" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "jq is required" >&2; exit 1; }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
SHIMD="$TMP/shim" FIX="$TMP/fix" OUT="$TMP/out" ERR="$TMP/err"
mkdir -p "$SHIMD" "$FIX"
export FIX
REPO=github.invalid/acme/app
pass=0 fail=0

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $CASE: $1" >&2; }

printf '#!/bin/sh\nexit 0\n' >"$SHIMD/sleep"
cat >"$SHIMD/gh" <<'GH'
#!/usr/bin/env bash
set -u
{ printf '%s' "$*" | tr '\n' ' '; echo; } >>"$FIX/calls.log"
if [ -s "$FIX/gh-stderr" ]; then
  left=$(cat "$FIX/fail-left")
  if [ "$left" -gt 0 ]; then
    echo $((left - 1)) >"$FIX/fail-left"
    echo 99
    cat "$FIX/gh-stderr" >&2
    exit 1
  fi
fi
[ "$1 $2" = "api graphql" ] || { echo "unexpected gh call" >&2; exit 1; }
owner="" name="" number="" query="" jqf="" host="" paginate=false prev=""
for arg in "$@"; do
  case "$prev" in --jq) jqf="$arg" ;; --hostname) host="$arg" ;; esac
  case "$arg" in
    owner=*) owner="${arg#*=}" ;; name=*) name="${arg#*=}" ;;
    number=*) number="${arg#*=}" ;; query=*) query="${arg#*=}" ;;
    --paginate) paginate=true ;;
  esac
  prev="$arg"
done
[ "$host" = github.invalid ] || { echo "unexpected host" >&2; exit 1; }
case "$query" in *'$endCursor'*hasNextPage*endCursor*) ;; *) paginate=false ;; esac
found=false
for page in "$FIX/$owner~$name~$number".*.json; do
  [ -f "$page" ] || continue
  found=true
  jq -r "$jqf" "$page" || exit 1
  [ "$paginate" = true ] || break
done
[ "$found" = true ] || {
  echo "gh: Could not resolve to an Issue with the number of $number." >&2; exit 1; }
GH
chmod +x "$SHIMD/gh" "$SHIMD/sleep"

reset() { rm -f "$FIX"/*; : >"$FIX/calls.log"; }
# source_event <Issue|PullRequest> <owner/name> <number> <state> <body>
source_event() {
  jq -cn --arg t "$1" --arg r "$2" --argjson n "$3" --arg s "$4" --arg b "$5" '
    {source: (if $t == "Issue"
      then {__typename:$t, number:$n, state:$s, body:$b, repository:{nameWithOwner:$r}}
      else {__typename:$t} end)}'
}
# page <owner~name~N> <page number>: events on stdin
page() {
  jq -s '{data:{repository:{issue:{timelineItems:
    {pageInfo:{hasNextPage:false,endCursor:null}, nodes:.}}}}}' >"$FIX/$1.$2.json"
}
fail_gh() { printf '%s\n' "$1" >"$FIX/gh-stderr"; echo "$2" >"$FIX/fail-left"; }
run() {
  : >"$FIX/calls.log"
  PATH="$SHIMD:$PATH" bash "$SUT" "$@" >"$OUT" 2>"$ERR"
  RC=$?
}
want() { # want <exit code> <stdout as space-separated numbers>
  local got
  got=$(paste -sd' ' - <"$OUT")
  [ "$RC" -eq "$1" ] && [ "$got" = "$2" ] && ok \
    || bad "exit $RC with '$got', want $1 with '$2'; stderr: $(cat "$ERR")"
}
want_calls() {
  local n
  n=$(grep -c . "$FIX/calls.log")
  [ "$n" -eq "$1" ] && ok || bad "$n gh calls, want $1"
}
units() { printf '**T.** Scope.\n\n## Status\n\n## Units\n\n%s\n\n## Exit\n\n- [ ] Done.\n' "$1"; }

CASE="bad arguments are refused before any forge call"
reset
for args in "" "--repo $REPO" "--issue 10" "--repo acme/app --issue 10" \
  "--repo $REPO/x --issue 10" "--repo .bad/acme/app --issue 10" \
  "--repo $REPO --issue 010" "--repo $REPO --issue app#10" \
  "--repo $REPO --issue a/b/c#10" "--repo $REPO --issue acme/app#" \
  "--repo $REPO --issue 10 --bogus x" "--repo $REPO --issue"; do
  # shellcheck disable=SC2086
  run $args
  want 64 ""; want_calls 0
done
run --repo "$REPO" --issue ""
want 64 ""; want_calls 0
run --repo "$REPO" --issue 'acme/app"|halt#10'
want 64 ""; want_calls 0

CASE="ticked and unticked listings are found, sorted and once each"
reset
{
  source_event Issue acme/app 30 OPEN "$(units '- [x] #10')"
  source_event Issue acme/app 4 OPEN "$(units $'### lane:core\n\n- [ ] #9\n- [ ] #10  \n- [ ] #11')"
  source_event Issue Acme/App 5 OPEN "$(units '- [ ] #10' | sed $'s/$/\r/')"
  source_event Issue acme/app 6 OPEN "$(units '- [ ] Acme/App#10')"
  source_event Issue acme/app 30 OPEN "$(units '- [x] #10')"
} | page acme~app~10 1
run --repo "$REPO" --issue 10
want 0 "4 5 6 30"; want_calls 1
[ -s "$ERR" ] && bad "stderr is not empty: $(cat "$ERR")" || ok

CASE="anything but an open issue's own Units line in the repository is ignored"
reset
{
  source_event Issue acme/app 1 CLOSED "$(units '- [ ] #10')"
  source_event Issue acme/app 2 OPEN $'## Notes\n\n- [ ] #10\n\n## Units\n\n- [ ] #11\n\n## Exit\n\n- [ ] #10\n'
  source_event Issue acme/app 3 OPEN "$(units '- [ ] #100')"
  source_event Issue acme/app 4 OPEN "$(units '- [ ] #10 and more')"
  source_event Issue acme/app 5 OPEN "$(units '- [ ] other/lib#10')"
  source_event PullRequest acme/app 6 OPEN "$(units '- [ ] #10')"
  source_event Issue other/lib 7 OPEN "$(units '- [ ] acme/app#10')"
  source_event Issue acme/app 8 OPEN ""
} | page acme~app~10 1
run --repo "$REPO" --issue 10
want 0 ""; want_calls 1

CASE="a cross-repository closing issue matches only its full reference"
reset
{
  source_event Issue acme/app 1 OPEN "$(units '- [ ] #10')"
  source_event Issue acme/app 2 OPEN "$(units '- [ ] other/lib#10')"
  source_event Issue other/lib 3 OPEN "$(units '- [ ] #10')"
} | page other~lib~10 1
run --repo "$REPO" --issue other/lib#10
want 0 "2"

CASE="a match on the second page is found"
reset
source_event Issue acme/app 1 OPEN "$(units '- [ ] #11')" | page acme~app~10 1
source_event Issue acme/app 2 OPEN "$(units '- [ ] #10')" | page acme~app~10 2
run --repo "$REPO" --issue 10
want 0 "2"

CASE="a read that keeps failing prints no number and hides gh's error text"
fail_gh 'gh: SECRET-TEXT (HTTP 502)' 9
run --repo "$REPO" --issue 10
want 4 ""; want_calls 3
grep -q 'LOOKUP_FAILED' "$ERR" && ! grep -q 'SECRET-TEXT' "$ERR" && ok \
  || bad "stderr is wrong: $(cat "$ERR")"

CASE="a transient failure is retried without keeping its partial output"
fail_gh 'gh: Bad Gateway (HTTP 502)' 1
run --repo "$REPO" --issue 10
want 0 "2"; want_calls 2

CASE="a missing issue fails at once"
reset
run --repo "$REPO" --issue 10
want 4 ""; want_calls 1

CASE="an answer without the expected shape is a failure, not an empty list"
reset
echo '{"data":{"repository":null}}' >"$FIX/acme~app~10.1.json"
run --repo "$REPO" --issue 10
want 4 ""

echo "test-merge-cleanup-listing: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
