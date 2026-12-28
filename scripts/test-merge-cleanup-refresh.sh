#!/usr/bin/env bash
# Offline validation matrix for skills/merge-cleanup/tracker-refresh.sh.
# A gh shim serves issue and comment JSON from fixture files, so every case
# pins the refreshed text exactly. The lane fixture is modeled on
# freeside-ai/freeside#2021 (a subgraph, a labeled fence edge, a node that is
# not a unit, a cross-repository unit, a label with a second reference); the
# flat fixture has no lanes, no startable line, and CRLF line endings.
#
# Usage: test-merge-cleanup-refresh.sh
#
# To run it under macOS /bin/bash 3.2, put a `bash` symlink to /bin/bash
# first on PATH; the shebang and the `bash "$SUT"` call both resolve `bash`
# from PATH, so the suite, the script, and the shims all run under 3.2:
#   d=$(mktemp -d) && ln -s /bin/bash "$d/bash" &&
#     PATH="$d:$PATH" ./scripts/test-merge-cleanup-refresh.sh
# Exit codes: 0 all passed, 1 a case failed.
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SUT="${TRACKER_REFRESH_SCRIPT:-$ROOT/skills/merge-cleanup/tracker-refresh.sh}"
[ -x "$SUT" ] || { echo "not executable: $SUT" >&2; exit 1; }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
SHIMD="$TMP/shim" FIX="$TMP/fix"
mkdir -p "$SHIMD" "$FIX/issue" "$FIX/comment" "$FIX/close" "$FIX/perm"
export FIX
pass=0 fail=0
REPO=github.invalid/acme/app

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $CASE: $1" >&2; }

run() { # run <args...>: sets RC, OUT (file), ERR (file)
  OUT="$TMP/out" ERR="$TMP/err"
  : >"$FIX/calls.log"; : >"$FIX/sleeps.log"; : >"$FIX/env.log"
  PATH="$SHIMD:$PATH" bash "$SUT" "$@" >"$OUT" 2>"$ERR"
  RC=$?
}
want_rc() {
  [ "$RC" -eq "$1" ] && ok || bad "exit $RC, want $1; stderr: $(cat "$ERR")"
}
want_out() { # want_out <expected-body-file>: stdout is the body exactly
  if cmp -s "$OUT" "$1"; then ok
  else bad "stdout differs from expected:$(diff "$1" "$OUT" | sed 's/^/  /')"; fi
}
want_err() {
  case "$(cat "$ERR")" in *"$1"*) ok ;; *) bad "stderr lacks '$1': $(cat "$ERR")" ;; esac
}
startable_set() { # the startable text from the stderr status line
  sed -n 's/.*; startable now \([^;]*\).*/\1/p' "$ERR"
}
want_call() {
  grep -qF -- "$1" "$FIX/calls.log" && ok || bad "no gh call matching '$1'"
}
want_calls() { # want_calls <n> <pattern>: exactly n gh calls match
  local n
  n=$(grep -cF -- "$2" "$FIX/calls.log")
  [ "$n" -eq "$1" ] && ok || bad "$n gh calls matching '$2', want $1"
}
want_sleeps() { # want_sleeps <durations...>: the sleeps, in order
  local got
  got=$(tr '\n' ' ' <"$FIX/sleeps.log")
  [ "$got" = "${*:+$* }" ] && ok || bad "slept '$got', want '$*'"
}
want_retries() { # want_retries <n>: n retry lines, then the status line last
  local n
  n=$(grep -c '^tracker-refresh.sh: forge read failed (attempt ' "$ERR")
  [ "$n" -eq "$1" ] && ok || bad "$n retry lines, want $1: $(cat "$ERR")"
}
want_last() { # want_last <prefix>: the last stderr line begins with prefix
  case "$(tail -n 1 "$ERR")" in "$1"*) ok ;; *) bad "last stderr line is not '$1...': $(cat "$ERR")" ;; esac
}
# fail_gh <pattern> <message> [count]: gh calls whose arguments contain
# pattern fail with message on stderr, every time or count times.
fail_gh() {
  rm -f "$FIX"/fail-* "$FIX/gh-stderr"
  printf '%s\n%s\n' "$1" "${3:-}" >"$FIX/fail-1"
  printf '%s\n' "$2" >"$FIX/gh-stderr"
}
no_fail_gh() { rm -f "$FIX"/fail-* "$FIX/gh-stderr"; }
# fail_batch: make every batched GraphQL query fail, without touching fail_gh's
# files. Clear with no_fail_batch.
fail_batch() { : >"$FIX/batch-fail"; }
no_fail_batch() { rm -f "$FIX/batch-fail" "$FIX/batch-override" "$FIX/batch-raw"; }

# Retries sleep 1 s and then 2 s; the shim records the duration instead.
printf '#!/bin/sh\nprintf "%%s\\n" "$1" >>"$FIX/sleeps.log"\n' >"$SHIMD/sleep"
chmod +x "$SHIMD/sleep"

# --- validation: no forge needed ---------------------------------------------
cat >"$SHIMD/gh" <<'GH'
#!/bin/sh
{ printf '%s' "$*" | tr '\n' ' '; echo; } >>"$FIX/calls.log"
exit 1
GH
chmod +x "$SHIMD/gh"
CASE=validation
v() {
  want="$1" desc="$2"; shift 2
  run "$@"
  [ "$RC" -eq "$want" ] && ok || bad "$desc: exit $RC, want $want"
}
v_nogh() { # v_nogh <want> <desc> <args...>: also asserts no gh call
  v "$@"
  [ -s "$FIX/calls.log" ] && bad "$2: called gh" || ok
}
v 4 "valid invocation reaches the forge" --repo "$REPO" --issue 1
[ -s "$FIX/calls.log" ] && ok || bad "valid invocation did not log a gh call"
[ -s "$OUT" ] && bad "tracker read failure printed text" || ok
v 64 "no arguments"
v 64 "missing issue" --repo "$REPO"
v 64 "missing repo" --issue 1
v 64 "zero issue" --repo "$REPO" --issue 0
v 64 "leading-zero issue" --repo "$REPO" --issue 01
v 64 "non-numeric comment" --repo "$REPO" --issue 1 --comment abc
v 64 "hostless repo" --repo acme/app --issue 1
v 64 "extra repo segment" --repo "$REPO/x" --issue 1
v 64 "invalid host" --repo .invalid/acme/app --issue 1
v 64 "unknown option" --repo "$REPO" --issue 1 --bogus x
v 64 "trailing bare option" --repo "$REPO" --issue 1 --comment
# An unset variable passed as a value: `--comment "$ID"` with ID unset.
v_nogh 64 "empty repo value" --repo "" --issue 1
v_nogh 64 "empty issue value" --repo "$REPO" --issue ""
v_nogh 64 "empty comment value" --repo "$REPO" --issue 1 --comment ""
run --help
[ "$RC" -eq 0 ] && grep -q -- '--comment ID' "$OUT" && ok || bad "--help failed"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: behavior cases require jq; validation only" >&2
  echo "test-merge-cleanup-refresh: $pass passed, $fail failed"
  [ "$fail" -eq 0 ]; exit
fi

# --- gh shim ------------------------------------------------------------------
cat >"$SHIMD/gh" <<'GH'
#!/usr/bin/env bash
set -u
{ printf '%s' "$*" | tr '\n' ' '; echo; } >>"$FIX/calls.log"
# Record the debug environment gh sees: GH_DEBUG unset, set empty, or set.
if [ -z "${GH_DEBUG+set}" ]; then dbg=unset
elif [ -z "$GH_DEBUG" ]; then dbg=empty
else dbg=set; fi
echo "GH_DEBUG=$dbg GODEBUG=${GODEBUG-}" >>"$FIX/env.log"
# Real gh under GH_DEBUG (or the legacy DEBUG when GH_DEBUG is unset), and
# Go whenever GODEBUG contains http2debug=1 or =2, write request headers to
# stderr on every call.
if [ -n "${GH_DEBUG:-}" ] || { [ -z "${GH_DEBUG+set}" ] && [ -n "${DEBUG:-}" ]; } \
   || [[ "${GODEBUG:-}" == *http2debug=[12]* ]]; then
  echo "> Authorization: token SECRET-462" >&2
fi
# A fail-* file fails each call whose arguments contain its first line, as
# real gh reports a failure: gh-stderr on stderr, exit 1. It also prints a
# partial line to stdout, as a failed paginated read or an error body does,
# so a retry that kept a failed attempt's output would change the result. A
# count on the second line fails only that many matching calls, counted
# down in a .left file, and then the call is served as usual.
for f in "$FIX"/fail-*; do
  [ -e "$f" ] || continue
  case "$f" in *.left) continue ;; esac
  pat='' times=''
  { IFS= read -r pat; IFS= read -r times; } <"$f"
  case "$*" in *"$pat"*) ;; *) continue ;; esac
  if [ -n "$times" ]; then
    [ -f "$f.left" ] || echo "$times" >"$f.left"
    left=$(cat "$f.left")
    [ "$left" -gt 0 ] || continue
    echo $((left - 1)) >"$f.left"
  fi
  echo 'PARTIAL OUTPUT'
  [ -f "$FIX/gh-stderr" ] && cat "$FIX/gh-stderr" >&2
  exit 1
done
sub="$1" repo="" num="" path="" jqf="" prev="" gq_owner="" gq_name="" gq_num="" gq_query=""
for arg in "$@"; do
  case "$prev" in --repo) repo="$arg" ;; --jq) jqf="$arg" ;; esac
  case "$arg" in [0-9]*) [ "$sub" = issue ] && [ -z "$num" ] && num="$arg" ;;
    repos/*) path="$arg" ;; owner=*) gq_owner="${arg#*=}" ;;
    name=*) gq_name="${arg#*=}" ;; number=*) gq_num="${arg#*=}" ;;
    query=*) gq_query="${arg#*=}" ;; esac
  prev="$arg"
done
case "$sub" in
  issue)
    [ "$2" = view ] || exit 1
    r="${repo#*/}"
    fixture="$FIX/issue/$(printf '%s' "$r" | tr '/A-Z' '~a-z')~$num.json" ;;
  api) if [ "$2" = graphql ]; then
         case "$gq_query" in
           *issueOrPullRequest*)
             if [ -f "$FIX/batch-fail" ]; then
               echo 'PARTIAL OUTPUT'
               echo 'gh: batched query failed' >&2
               exit 1
             fi
             if [ -f "$FIX/batch-raw" ]; then
               cat "$FIX/batch-raw"
               exit 0
             fi
             if [ -f "$FIX/batch-override" ]; then
               exec jq -r "$jqf" "$FIX/batch-override"
             fi
             pairs=$(printf '%s\n' "$gq_query" | awk '{
               s = $0
               while (match(s, /[A-Za-z_][A-Za-z0-9_]*[ \t]*:[ \t]*issueOrPullRequest[ \t]*\([ \t]*number[ \t]*:[ \t]*[0-9]+[ \t]*\)/)) {
                 m = substr(s, RSTART, RLENGTH)
                 s = substr(s, RSTART + RLENGTH)
                 a = m; sub(/[ \t]*:.*/, "", a)
                 n = m; sub(/.*number[ \t]*:[ \t]*/, "", n); sub(/[ \t]*\).*/, "", n)
                 print a ":" n
               }
             }')
             [ -n "$pairs" ] || exit 1
             repo_key=$(printf '%s/%s' "$gq_owner" "$gq_name" | tr '/A-Z' '~a-z')
             missing=""
             for pair in $pairs; do
               n="${pair#*:}"
               [ -f "$FIX/issue/${repo_key}~$n.json" ] || { missing="$n"; break; }
             done
             if [ -n "$missing" ]; then
               printf '{"data":{"repository":null},"errors":[{"type":"NOT_FOUND","message":"Could not resolve to an issue or pull request with the number of %s."}]}\n' "$missing"
               printf 'gh: Could not resolve to an issue or pull request with the number of %s.\n' "$missing" >&2
               exit 1
             fi
             case "$gq_query" in *' body '*|*' body}'*) wb=true ;; *) wb=false ;; esac
             {
               for pair in $pairs; do
                 al="${pair%%:*}"; n="${pair#*:}"
                 printf '{"a":"%s"}\n' "$al"
                 cat "$FIX/issue/${repo_key}~$n.json"; printf '\n'
                 if [ -f "$FIX/close/${repo_key}~$n.json" ]; then
                   cat "$FIX/close/${repo_key}~$n.json"; printf '\n'
                 else
                   printf 'null\n'
                 fi
               done
             } | jq -s --argjson wb "$wb" '
               . as $all
               | reduce range(0; $all | length; 3) as $i ({};
                   $all[$i] as $m | $all[$i + 1] as $iss | $all[$i + 2] as $cl
                   | .[$m.a] = (
                       if $iss.state == "MERGED" and $iss.stateReason == null then
                         {__typename:"PullRequest", state:$iss.state}
                         + (if $wb then {body:$iss.body} else {} end)
                       else
                         {__typename:"Issue", state:$iss.state, stateReason:$iss.stateReason,
                          timelineItems:(if $cl != null then $cl.data.repository.issue.timelineItems else {nodes:[]} end)}
                         + (if $wb then {body:$iss.body} else {} end)
                       end
                     )
                 )
               | {data:{repository:.}}
             ' | jq -r "$jqf"
             exit $? ;;
           *)
             fixture="$FIX/close/$gq_owner~$gq_name~$gq_num.json" ;;
         esac
       else case "$path" in
         # A permission read: a login with no fixture reads as none, below
         # write.
         repos/*/collaborators/*/permission)
           p="${path#repos/}"; p="${p%/permission}"
           fixture="$FIX/perm/$(printf '%s' "${p%%/collaborators/*}" | tr '/' '~')~${p##*/}.json"
           [ -f "$fixture" ] || { echo '{"permission":"none"}' | jq -r "$jqf"; exit; } ;;
         *) fixture="$FIX/comment/${path##*/}.json" ;;
       esac; fi ;;
  *) exit 1 ;;
esac
[ -f "$fixture" ] || exit 1
exec jq -r "$jqf" "$fixture"
GH
chmod +x "$SHIMD/gh"

# issue <owner/repo> <N> <state> <reason> <body-file>: an issue closed as
# completed is closed by a merged pull request unless closed_by says
# otherwise, so a $MERGED fixture reads as merged.
issue() {
  jq -n --arg s "$3" --arg r "$4" --rawfile b "$5" \
    '{state:$s, stateReason:(if $r == "" then null else $r end), body:$b}' \
    >"$FIX/issue/$(printf '%s' "$1" | tr '/' '~')~$2.json"
  [ "$3 $4" != "CLOSED COMPLETED" ] || closed_by "$1" "$2" User owner PullRequest true
}
# closed_by <owner/repo> <N> <actor type> <login> <closer type> <merged>
# [closer repo]: the issue's last close event. An empty actor type is a
# deleted account (null actor), an empty closer type no closer, and `none`
# as the actor type no close event at all. A closing pull request belongs
# to the issue's repository unless a closer repo is given.
closed_by() {
  jq -n --arg at "$3" --arg l "$4" --arg ct "$5" --arg m "$6" --arg cr "${7:-$1}" '
    {data:{repository:{issue:{timelineItems:{nodes:(if $at == "none" then [] else [{
      actor:(if $at == "" then null else {__typename:$at, login:$l} end),
      closer:(if $ct == "" then null else
        {__typename:$ct, merged:($m == "true"), repository:{nameWithOwner:$cr}} end)
    }] end)}}}}}' >"$FIX/close/$(printf '%s' "$1" | tr '/' '~')~$2.json"
}
perm() { # perm <owner/repo> <login> <permission>
  jq -n --arg p "$3" '{permission:$p}' \
    >"$FIX/perm/$(printf '%s' "$1" | tr '/' '~')~$2.json"
}
body() { printf '%s' "$2" >"$TMP/$1.md"; }
tracker() { issue acme/app 1 "${2:-OPEN}" "" "$1"; }
# A later run reads the refreshed text as the current body.
retracker() { cp "$OUT" "$TMP/again.md"; tracker "$TMP/again.md"; }

# --- unit issues -------------------------------------------------------------
body dep-none $'### Dependencies\n\n_No response_\n'
# Freeside's prose notes: the Reverse line names starts-after for other
# issues, so reading it as an entry would make #10 wait on itself.
body dep-reverse $'### Dependencies\n\n- starts-after: none.\n\nReverse: #11 and #12 declare `starts-after` #10.\nRefs #99.\n\n### Scope\n\n- starts-after #13\n'
body dep-on-10 $'### Dependencies\n\n- `starts-after` #10: the reader needs the schema.\n- merges-after #13\n- `exclusive-with` other open contract units.\n'
body dep-fenced $'### Dependencies\n\n- starts-after #10\n\nFence: the owner lifts it.\n'
body dep-tools $'### Dependencies\n\n- starts-after acme/tools#5\n'
body dep-lead-none $'**Objective.** A helper.\n\n**Dependencies.** none. The proposal\nmerged earlier.\n'
body dep-bad $'### Dependencies\n\n- starts after #10\n'
body dep-bad-lead $'**Dependencies.** after #10 lands.\n'
body dep-lead-20 $'**Dependencies:** starts-after #20.\n'

units() { # units <state of #10> <#11> <#12> <#13> <acme/tools#5>, each STATE[:REASON]
  local s
  set -- 10 "$1" dep-reverse 11 "$2" dep-on-10 12 "$3" dep-fenced 13 "$4" dep-tools 5 "$5" dep-lead-none
  while [ $# -gt 0 ]; do
    s="$2"
    if [ "$1" = 5 ]; then issue acme/tools 5 "${s%%:*}" "${s#*:}" "$TMP/$3.md"
    else issue acme/app "$1" "${s%%:*}" "${s#*:}" "$TMP/$3.md"; fi
    shift 3
  done
}
OPEN=OPEN: MERGED=CLOSED:COMPLETED DROPPED=CLOSED:NOT_PLANNED

# --- lane fixture -------------------------------------------------------------
LEGEND='**Legend:** thick arrow critical path · arrow starts-after · dotted arrow soft dependency · double border merged · green outline startable now · orange contract · grey dashed owner-run · dashed outline fenced.'
# lane_tracker <merged units> <ticked units> <startable line> <bullet>: a unit
# list such as "10 5" double-borders or ticks those units.
lane_tracker() {
  local m=" $1 " t=" $2 " sl=""
  [ -z "$3" ] || sl="$3"$'\n'
  cat <<EOF
**Fixture tracker.** One tracker for the refresh matrix.

- **Plan:** the fixture.

## Status

\`\`\`mermaid
flowchart LR
    subgraph spine["Spine work"]
    $(node i10 10 '#10 Schema change')
    $(node i11 11 '#11 Reader for schema (#10)')
    end
    $(node i12 12 '#12 Fenced switch')
    $(node i13 13 '#13 Docs pass')
    $(node fs5 5 'tools#5 Shared helper')
    i90["#90 Other tracker work"]
    i10 ==> i11
    i10 ==> i12
    i90 -- fence --> i12
    fs5 --> i13
    classDef contract fill:#fde2c8,stroke:#c2410c,color:#000
    classDef owner fill:#e5e7eb,stroke:#6b7280,stroke-dasharray:5 5,color:#000
    classDef fenced stroke-dasharray:5 5
    classDef startable stroke:#15803d,stroke-width:3px
    class i10 contract
    class i12 fenced
$sl\`\`\`

$LEGEND

- **Startable now:** $4.
- **Fenced:** #12 until the owner lifts it.

## Units

### lane:spine

- [$(tick 10)] #10
- [$(tick 11)] #11
- [$(tick 12)] #12

### lane:docs

- [$(tick 13)] #13

### tools

- [$(tick 5)] acme/tools#5

## Exit

- [ ] The schema lands. Evidence: #10.
EOF
}
node() { case "$m" in *" $2 "*) printf '%s[["%s"]]' "$1" "$3" ;; *) printf '%s["%s"]' "$1" "$3" ;; esac; }
tick() { case "$t" in *" $1 "*) printf x ;; *) printf ' ' ;; esac; }
rev_br() { [ "$1" = '[[' ] && printf ']]' || printf ']'; }
SL() { printf '    class %s startable\n' "$1"; }

lane_tracker '' '' "$(SL i10,fs5)" '#10 (spine, contract), acme/tools#5' >"$TMP/lane-open.md"

CASE="unchanged tracker diffs empty"
tracker "$TMP/lane-open.md"; units $OPEN $OPEN $OPEN $OPEN $OPEN
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/lane-open.md"; want_err "OK unchanged; ticked none"
if grep -qE ' edit |-X|PATCH|POST' "$FIX/calls.log"; then bad "a gh call writes"; else ok; fi

CASE="merge ticks, double-borders, and moves startable"
units $MERGED $OPEN $OPEN $OPEN $OPEN
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"; want_err "OK changed; ticked #10; double-bordered i10"

CASE="second run changes nothing"
retracker
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/want.md"; want_err "OK unchanged; ticked none; double-bordered none"
tracker "$TMP/lane-open.md"

# --- forge read retries ---------------------------------------------------------
# The fixture of "merge ticks ...": #11 is a unit read once, and the
# tracker read is the only call with --json state,body.
UNIT11='issue view 11 ' TRACKER_READ='--json state,body'
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/retry-want.md"
fail_batch

CASE="a unit read recovers after two transient failures"
fail_gh "$UNIT11" 'gh: Service Unavailable (HTTP 503)' 2
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/retry-want.md"; want_calls 3 "$UNIT11"; want_sleeps 1 2
want_retries 2; want_last "tracker-refresh.sh: OK changed"
want_err "forge read failed (attempt 1 of 3): issue acme/app#11; retrying in 1s"
want_err "forge read failed (attempt 2 of 3): issue acme/app#11; retrying in 2s"
grep -q 'Service Unavailable' "$ERR" && bad "quoted gh's stderr" || ok

CASE="the tracker read recovers after a transient failure"
fail_gh "$TRACKER_READ" 'gh: Bad Gateway (HTTP 502)' 1
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/retry-want.md"; want_calls 2 "$TRACKER_READ"; want_sleeps 1
want_retries 1; want_last "tracker-refresh.sh: OK changed"
want_err "forge read failed (attempt 1 of 3): tracker issue #1; retrying in 1s"

CASE="a persistent transient failure is a lookup failure after three attempts"
fail_gh "$UNIT11" 'gh: Service Unavailable (HTTP 503)'
run --repo "$REPO" --issue 1
want_rc 4; want_calls 3 "$UNIT11"; want_sleeps 1 2
want_retries 2; want_last "tracker-refresh.sh: LOOKUP_FAILED issue acme/app#11"
[ -s "$OUT" ] && bad "printed text on a lookup failure" || ok

permanent() { # permanent <desc> <gh stderr>: fails on the first attempt
  CASE="a permanent failure is not retried ($1)"
  fail_gh "$UNIT11" "$2"
  run --repo "$REPO" --issue 1
  want_rc 4; want_calls 1 "$UNIT11"; want_sleeps; want_retries 0
  want_last "tracker-refresh.sh: LOOKUP_FAILED issue acme/app#11"
}
permanent "GraphQL could not resolve" \
  'GraphQL: Could not resolve to an issue or pull request with the number of 11. (repository.issue)'
permanent "401" 'HTTP 401: Bad credentials (https://api.github.invalid/graphql)'
permanent "plain 403" 'gh: Resource not accessible by integration (HTTP 403)'
permanent "422" 'gh: Validation Failed (HTTP 422)'

transient() { # transient <desc> <gh stderr>: retried, then served
  CASE="a transient failure is retried ($1)"
  fail_gh "$UNIT11" "$2" 1
  run --repo "$REPO" --issue 1
  want_rc 0; want_out "$TMP/retry-want.md"; want_calls 2 "$UNIT11"; want_sleeps 1
  want_retries 1; want_last "tracker-refresh.sh: OK changed"
}
transient "rate-limit 403" 'gh: API rate limit exceeded for user ID 1. (HTTP 403)'
transient "truncated JSON" 'unexpected end of JSON input'
transient "no stderr" ''

# Real gh prints request headers under GH_DEBUG, the legacy DEBUG when
# GH_DEBUG is unset, or GODEBUG=http2debug; the shim prints a fake token
# then. Every read must run with debug off, and no gh stderr may surface.
debug_env() { # debug_env <desc> <want GODEBUG>
  CASE="reads run with debug output off ($1)"
  want_rc 0; want_out "$TMP/retry-want.md"; want_retries 1
  grep -q SECRET-462 "$ERR" "$OUT" && bad "a debug header reached the output" || ok
  [ -s "$FIX/env.log" ] && ! grep -qvxF "GH_DEBUG=empty GODEBUG=$2" "$FIX/env.log" \
    && ok || bad "gh saw: $(sort -u "$FIX/env.log")"
}
fail_gh "$UNIT11" 'gh: Service Unavailable (HTTP 503)' 1
GH_DEBUG=api GODEBUG='a=1, http2debug=2' run --repo "$REPO" --issue 1
debug_env "GH_DEBUG and a spaced http2debug" a=1
fail_gh "$UNIT11" 'gh: Service Unavailable (HTTP 503)' 1
(unset GH_DEBUG; DEBUG=1 GODEBUG='http2debug=1,b=2' run --repo "$REPO" --issue 1; echo "$RC" >"$TMP/rc")
RC=$(cat "$TMP/rc")
debug_env "legacy DEBUG and a leading http2debug" b=2
no_fail_gh
no_fail_batch

CASE="non-unit node keeps its own startable class"
lane_tracker '' '' "$(SL i10,i90,fs5)" '#10 (spine, contract), acme/tools#5' >"$TMP/nonunit.md"
tracker "$TMP/nonunit.md"
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,fs5,i90)" '#11 (spine), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
tracker "$TMP/lane-open.md"

CASE="closed as not planned is not merged"
units $DROPPED $OPEN $OPEN $OPEN $OPEN
run --repo "$REPO" --issue 1
lane_tracker '' '' "$(SL fs5)" 'acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"

# --- who closed an issue as completed ----------------------------------------
# Only a merged pull request as closer, or a user who can write to the
# issue's own repository, makes a close as completed a merge. #11 starts
# after #10, so each case shows whether #10's close lets #11 start.
CLOSE10='-F number=10 ' PERM_READ='/collaborators/'
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/close-merged.md"
lane_tracker '' '' "$(SL fs5)" 'acme/tools#5' >"$TMP/close-unmerged.md"
close_case() { # close_case <desc> <merged|unmerged> <permission reads>
  CASE="close as completed: $1"
  run --repo "$REPO" --issue 1
  want_rc 0; want_out "$TMP/close-$2.md"; want_calls 1 "$CLOSE10"
  want_calls "$3" "$PERM_READ"
}
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
fail_batch
close_case "a merged pull request closed it" merged 0
for p in write admin; do
  closed_by acme/app 10 User alice "" ""; perm acme/app alice "$p"
  close_case "closed by a user with $p" merged 1
  want_call "api --hostname github.invalid repos/acme/app/collaborators/alice/permission"
done
for p in read none; do
  closed_by acme/app 10 User bob "" ""; perm acme/app bob "$p"
  close_case "closed by its author with $p" unmerged 1
done
rm -f "$FIX/perm/acme~app~bob.json"
closed_by acme/app 10 User bob PullRequest false
close_case "an unmerged pull request and a non-writer" unmerged 1
closed_by acme/app 10 User alice PullRequest false; perm acme/app alice write
close_case "an unmerged pull request and a writer" merged 1
# A pull request merged elsewhere can close an issue here, so its merge
# counts only through its actor's standing here.
closed_by acme/app 10 User bob PullRequest true evil/x
close_case "a pull request merged in another repository" unmerged 1
closed_by acme/app 10 User alice PullRequest true evil/x; perm acme/app alice write
close_case "another repository's pull request merged by a writer here" merged 1
closed_by acme/app 10 User bob PullRequest true Acme/App
close_case "a pull request whose repository differs only in case" merged 0
closed_by acme/app 10 Bot github-actions "" ""
close_case "closed by a bot" unmerged 0
closed_by acme/app 10 "" "" "" ""
close_case "closed by a deleted account" unmerged 0
closed_by acme/app 10 none "" "" ""
close_case "no close event" unmerged 0
# A login is part of a request path, so one that isn't a plain GitHub
# login is never sent and counts as no writer.
closed_by acme/app 10 User '../../x' "" ""
close_case "an actor login that isn't a plain login" unmerged 0

CASE="close as not planned reads no close event"
units $DROPPED $OPEN $OPEN $OPEN $OPEN
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/close-unmerged.md"; want_calls 0 "-F number="
want_calls 0 "$PERM_READ"

CASE="one closer's permission is read once per run"
units $MERGED $OPEN $MERGED $OPEN $OPEN
closed_by acme/app 10 User alice "" ""; closed_by acme/app 12 User alice "" ""
perm acme/app alice write
run --repo "$REPO" --issue 1
lane_tracker '10 12' '10 12' "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"; want_calls 2 "-F number="; want_calls 1 "$PERM_READ"
no_fail_batch

CASE="a closer is checked against the issue's own repository"
units $OPEN $OPEN $OPEN $OPEN $MERGED
closed_by acme/tools 5 User alice "" ""
run --repo "$REPO" --issue 1
lane_tracker '' '' "$(SL i10)" '#10 (spine, contract)' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
want_call "repos/acme/tools/collaborators/alice/permission"

# GitHub shows a permission only to an account with push access. That
# refusal means the closer can't be shown to write here; any other 403
# stays a lookup failure.
CASE="a permission withheld for want of push access counts as no writer"
fail_gh "repos/acme/tools/collaborators/" 'gh: Must have push access to view collaborator permission. (HTTP 403)'
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/want.md"; want_calls 1 "$PERM_READ"; want_retries 0

CASE="a permission read refused another way is a lookup failure"
fail_gh "repos/acme/tools/collaborators/" 'gh: Resource not accessible by integration (HTTP 403)'
run --repo "$REPO" --issue 1
want_rc 4; want_last "tracker-refresh.sh: LOOKUP_FAILED permission alice on acme/tools"
no_fail_gh

# acme/tools#5 is #13's prerequisite and is listed after it, so it is read
# as a prerequisite first and as a unit second.
CASE="a unit that is also a prerequisite reads its close once"
fail_batch
perm acme/tools alice write
run --repo "$REPO" --issue 1
lane_tracker 5 5 "$(SL i10,i13)" '#10 (spine, contract), #13 (docs)' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"; want_calls 1 "-F number=5 "; want_calls 1 "$PERM_READ"
no_fail_batch
rm -f "$FIX/perm/acme~tools~alice.json"

CASE="an Enterprise Managed Users login can be a writer"
units $MERGED $OPEN $OPEN $OPEN $OPEN
closed_by acme/app 10 User jdoe_acme "" ""; perm acme/app jdoe_acme admin
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/close-merged.md"
want_call "repos/acme/app/collaborators/jdoe_acme/permission"

CASE="a prerequisite outside the tracker gets the same test"
body dep-41 $'### Dependencies\n\n- starts-after #41\n'
units $MERGED $OPEN $OPEN $OPEN $OPEN
issue acme/app 13 OPEN "" "$TMP/dep-41.md"
issue acme/app 41 CLOSED COMPLETED "$TMP/dep-none.md"
closed_by acme/app 41 User bob "" ""
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/close-merged.md"
perm acme/app bob write
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,i13,fs5)" '#11 (spine), #13 (docs), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
rm -f "$FIX/perm/acme~app~bob.json"

# The waits list names a close that doesn't count, as it names a close as
# not planned in "open units waiting on unmerged prerequisites".
CASE="units wait on closes that don't count"
units $MERGED $OPEN $MERGED $OPEN $MERGED
closed_by acme/app 10 User bob "" ""; closed_by acme/tools 5 Bot dependabot "" ""
run --repo "$REPO" --issue 1
lane_tracker 12 12 '' 'every open unit waits on #10, acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"

CASE="a ticked unit whose close no longer counts stays ticked"
tracker "$TMP/close-merged.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
closed_by acme/app 10 User bob "" ""
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL fs5)" 'acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"; want_err "left #10 ticked but not merged"
tracker "$TMP/lane-open.md"

CASE="a failed close-event read is a lookup failure"
fail_batch
units $MERGED $OPEN $OPEN $OPEN $OPEN
fail_gh "$CLOSE10" 'gh: Not Found (HTTP 404)'
run --repo "$REPO" --issue 1
want_rc 4; want_calls 1 "$CLOSE10"; want_retries 0
want_last "tracker-refresh.sh: LOOKUP_FAILED close event acme/app#10"
[ -s "$OUT" ] && bad "printed text on a lookup failure" || ok

CASE="a transient close-event failure is retried"
fail_gh "$CLOSE10" 'gh: Service Unavailable (HTTP 503)' 1
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/close-merged.md"; want_calls 2 "$CLOSE10"; want_sleeps 1
want_err "forge read failed (attempt 1 of 3): close event acme/app#10; retrying in 1s"

closed_by acme/app 10 User alice "" ""; perm acme/app alice write
CASE="a failed permission read is a lookup failure"
fail_gh "$PERM_READ" 'gh: Not Found (HTTP 404)'
run --repo "$REPO" --issue 1
want_rc 4; want_calls 1 "$PERM_READ"; want_retries 0
want_last "tracker-refresh.sh: LOOKUP_FAILED permission alice on acme/app"
[ -s "$OUT" ] && bad "printed text on a lookup failure" || ok

CASE="a transient permission failure is retried"
fail_gh "$PERM_READ" 'gh: API rate limit exceeded for user ID 1. (HTTP 403)' 1
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/close-merged.md"; want_calls 2 "$PERM_READ"; want_sleeps 1
want_err "forge read failed (attempt 1 of 3): permission alice on acme/app; retrying in 1s"
no_fail_gh; no_fail_batch; rm -f "$FIX/perm/acme~app~alice.json"

CASE="cross-repository unit is looked up in its own repository"
fail_batch
units $MERGED $OPEN $OPEN $OPEN $MERGED
run --repo "$REPO" --issue 1
lane_tracker '10 5' '10 5' "$(SL i11,i13)" '#11 (spine), #13 (docs)' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"; want_call "issue view 5 --repo github.invalid/acme/tools"
no_fail_batch

CASE="fenced unit never gains startable"
grep -q 'i12' "$OUT" && ! grep -q 'class .*i12.* startable' "$OUT" && ok \
  || bad "i12 gained startable"

# No fixture draws an owner node, so this adds one to lane_tracker output.
owned() { awk -v line="    class $1 owner" '{ print } /^    class i12 fenced$/ { print line }'; }

# owner_case <name> <owner node> <#5 state> <merged> <startable> <bullet>
# <listed startable> <listed bullet>: a tracker without the owner unit stays
# as it is, a tracker that lists it loses it, and the rerun changes nothing.
owner_case() {
  CASE="owner unit, $1: stays out of the startable set"
  lane_tracker "$4" "$4" "$(SL "$5")" "$6" | owned "$2" >"$TMP/owner.md"
  tracker "$TMP/owner.md"; units $OPEN $OPEN $OPEN $OPEN "$3"
  run --repo "$REPO" --issue 1
  want_rc 0; want_out "$TMP/owner.md"; want_err "OK unchanged; ticked none"

  CASE="owner unit, $1: a tracker that lists it loses it"
  lane_tracker "$4" "$4" "$(SL "$7")" "$8" | owned "$2" >"$TMP/owner-listed.md"
  tracker "$TMP/owner-listed.md"
  run --repo "$REPO" --issue 1
  want_rc 0; want_out "$TMP/owner.md"; want_err "OK changed; ticked none"

  CASE="owner unit, $1: a second refresh reports unchanged"
  retracker
  run --repo "$REPO" --issue 1
  want_rc 0; want_out "$TMP/owner.md"; want_err "OK unchanged; ticked none"
}
owner_case 'no prerequisites' fs5 $OPEN '' i10 '#10 (spine, contract)' \
  i10,fs5 '#10 (spine, contract), acme/tools#5'
owner_case 'merged prerequisites' i13 $MERGED 5 i10 '#10 (spine, contract)' \
  i10,i13 '#10 (spine, contract), #13 (docs)'

# owner_reason <#11> <#12> <#13> <merged> <reason> [held unit]: #10 and
# acme/tools#5 are open and owner-run, so neither is listed nor waited on by
# name unless another unit needs it.
owner_reason() {
  CASE="nothing startable: $5"
  lane_tracker "$4" "$4" "$(SL i10,fs5)" '#10 (spine, contract), acme/tools#5' \
    | owned i10,fs5 >"$TMP/owner-listed.md"
  tracker "$TMP/owner-listed.md"; units $OPEN "$1" "$2" "$3" $OPEN
  [ -z "${6:-}" ] || issue acme/app "$6" OPEN "" "$TMP/dep-bad.md"
  run --repo "$REPO" --issue 1
  lane_tracker "$4" "$4" '' "$5" | owned i10,fs5 >"$TMP/want.md"
  want_rc 0; want_out "$TMP/want.md"
}
owner_reason $DROPPED $DROPPED $DROPPED '' 'every open unit is owner-run'
owner_reason $DROPPED $OPEN $DROPPED '' 'every open unit is fenced or owner-run'
owner_reason $OPEN $DROPPED $DROPPED '' 'every open unit is held or owner-run' 11
owner_reason $OPEN $MERGED $OPEN 12 'every open unit is owner-run or waits on #10, acme/tools#5'
owner_reason $OPEN $OPEN $OPEN '' 'every open unit is fenced, owner-run, or waits on #10, acme/tools#5'
owner_reason $OPEN $OPEN $OPEN '' 'every open unit is fenced, held, owner-run, or waits on acme/tools#5' 11

CASE="owner unit adds nothing to the waits list"
lane_tracker '' '' '' 'every open unit is owner-run' | owned i11 >"$TMP/owner.md"
tracker "$TMP/owner.md"; units $DROPPED $OPEN $DROPPED $DROPPED $DROPPED
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/owner.md"; want_err "OK unchanged; ticked none"

CASE="merged owner unit adds no reason"
lane_tracker 11 11 '' 'every open unit waits on acme/tools#5' | owned i11 >"$TMP/owner.md"
tracker "$TMP/owner.md"; units $DROPPED $MERGED $DROPPED $OPEN $DROPPED
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/owner.md"; want_err "OK unchanged; ticked none"

# Owner-run is an owner unit's normal state, so only the field an owner can
# repair is named under left, and the reason does not call the unit held.
CASE="owner unit with held Dependencies is named under left"
lane_tracker '' '' '' 'every open unit is owner-run' | owned i10,fs5 >"$TMP/owner.md"
tracker "$TMP/owner.md"; units $OPEN $DROPPED $DROPPED $DROPPED $OPEN
issue acme/app 10 OPEN "" "$TMP/dep-bad.md"
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/owner.md"; want_err "; left #10 held: "
units $OPEN $DROPPED $DROPPED $DROPPED $OPEN
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/owner.md"
if grep -q '; left' "$ERR"; then bad "owner-run alone was named under left"; else ok; fi

CASE="non-unit owner node keeps its own startable class"
lane_tracker '' '' "$(SL i10,i90,fs5)" '#10 (spine, contract), acme/tools#5' | owned i90 >"$TMP/nonunit.md"
tracker "$TMP/nonunit.md"; units $OPEN $OPEN $OPEN $OPEN $OPEN
run --repo "$REPO" --issue 1
lane_tracker '' '' "$(SL i10,fs5,i90)" '#10 (spine, contract), acme/tools#5' | owned i90 >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
tracker "$TMP/lane-open.md"

CASE="all merged drops the startable line"
units $MERGED $MERGED $MERGED $MERGED $MERGED
run --repo "$REPO" --issue 1
lane_tracker '10 11 12 13 5' '10 11 12 13 5' '' 'all units merged' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"; want_err "startable now all units merged"
grep -q 'i90\["#90 Other tracker work"\]' "$OUT" && ok || bad "non-unit node changed"

CASE="open units waiting on unmerged prerequisites"
units $DROPPED $OPEN $MERGED $OPEN $DROPPED
run --repo "$REPO" --issue 1
lane_tracker 12 12 '' 'every open unit waits on #10, acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"

# The fenced #12 waits on nothing named in the reason, so the reason must
# not claim every open unit waits.
CASE="open units fenced or waiting"
units $DROPPED $OPEN $OPEN $OPEN $DROPPED
run --repo "$REPO" --issue 1
lane_tracker '' '' '' 'every open unit is fenced or waits on #10, acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"

CASE="ticked but unmerged line is left and reported"
lane_tracker '' 11 "$(SL i10,fs5)" '#10 (spine, contract), acme/tools#5' >"$TMP/ticked.md"
tracker "$TMP/ticked.md"; units $OPEN $OPEN $OPEN $OPEN $OPEN
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/ticked.md"; want_err "left #11 ticked but not merged"

CASE="double border without a merge is left and reported"
lane_tracker 10 '' "$(SL i10,fs5)" '#10 (spine, contract), acme/tools#5' >"$TMP/bordered.md"
tracker "$TMP/bordered.md"
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/bordered.md"; want_err "i10 double-bordered but not merged"

# #11 would be startable once #10 merges, so only the hold keeps it out.
CASE="unparseable Dependencies entry holds the unit and names it"
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
issue acme/app 11 OPEN "" "$TMP/dep-bad.md"
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL fs5)" 'acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
want_err "left #11 held: cannot parse a Dependencies entry of #11: starts after #10"

CASE="unparseable bold-lead Dependencies holds the unit and names it"
issue acme/app 11 OPEN "" "$TMP/dep-bad-lead.md"
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/want.md"; want_err "#11 held: cannot parse the Dependencies field of #11"

CASE="a closed unit's Dependencies field is never read"
units $DROPPED $MERGED $OPEN $OPEN $OPEN
issue acme/app 11 CLOSED COMPLETED "$TMP/dep-bad.md"
run --repo "$REPO" --issue 1
lane_tracker 11 11 "$(SL fs5)" 'acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"

# Dependencies shapes from the refute-first review. #13 waits on #11, which
# is open, in every shape: the run must either hold #13 or keep it off the
# startable set by its prerequisite. Dropping #11 would list #13 as startable.
units $MERGED $OPEN $OPEN $OPEN $MERGED
lane_tracker '10 5' '10 5' "$(SL i11)" '#11 (spine)' >"$TMP/want13.md"
dep13() { # dep13 <want: hold|block> <desc> <body>
  CASE="Dependencies shape ($2)"
  body d13 "$3"
  issue acme/app 13 OPEN "" "$TMP/d13.md"
  run --repo "$REPO" --issue 1
  want_rc 0; want_out "$TMP/want13.md"
  case "$(startable_set)" in *"#13"*) bad "#13 listed startable: $(cat "$ERR")" ;; *) ok ;; esac
  case "$1" in
    hold) want_err "left #13 held: " ;;
    block) case "$(cat "$ERR")" in *"#13 held"*) bad "#13 held: $(cat "$ERR")" ;; *) ok ;; esac ;;
  esac
}
dep13 hold "two bare references" $'### Dependencies\n\n- starts-after #10 #11\n'
dep13 hold "or" $'### Dependencies\n\n- starts-after #10 or #11\n'
dep13 hold "ampersand" $'### Dependencies\n\n- starts-after #10 & #11\n'
dep13 hold "slash" $'### Dependencies\n\n- starts-after #10/#11\n'
dep13 hold "bare reference line" $'### Dependencies\n\n#11\n'
dep13 hold "then" $'**Dependencies.** starts-after #10, then #11.\n'
dep13 hold "lead none with a prerequisite" $'**Dependencies.** None besides starts-after #11.\n'
dep13 hold "prose prerequisite" $'### Dependencies\n\nThis also starts-after #11.\n'
dep13 hold "subhead list item" $'## Dependencies\n\n### Starts after\n\n- #11\n'
dep13 hold "missing field" $'### Scope\n\nNothing about order.\n'
dep13 hold "empty section" $'### Dependencies\n\n### Scope\n\nNothing about order.\n'
dep13 hold "section of notes only" $'### Dependencies\n\nRefs #99.\n'
dep13 block "parenthetical" $'### Dependencies\n\n- starts-after #10 (schema), #11\n'
dep13 block "continuation line" $'### Dependencies\n\n- starts-after #10,\n  #11\n'
dep13 block "continuation and" $'### Dependencies\n\n- starts-after #10,\n  and #11\n'
dep13 block "after another relation" $'### Dependencies\n\n- merges-after #10, starts-after #11\n'
dep13 block "after exclusive-with" $'### Dependencies\n\n- exclusive-with #20; starts-after #11\n'
dep13 block "numbered item" $'### Dependencies\n\n1. starts-after #11\n'
dep13 block "quoted line" $'### Dependencies\n\n> starts-after #11\n'
dep13 block "heading with a qualifier" $'### Dependencies (hard)\n\n- starts-after #11\n'
dep13 block "unbolded lead" $'Dependencies: starts-after #11.\n'
dep13 hold "note after a period" $'### Dependencies\n\n- starts-after #10. Also starts-after #11\n'
dep13 hold "note after a colon" $'### Dependencies\n\n- starts-after #10: and starts-after #11\n'
dep13 hold "lead note after a period" $'**Dependencies.** starts-after #10. Also starts-after #11.\n'
dep13 hold "fence line naming a prerequisite" $'### Dependencies\n\n- starts-after #10\n\nFence: starts-after #11 too.\n'
dep13 hold "none, then an entry" $'### Dependencies\n\nnone\n\n- starts-after #11\n'
dep13 hold "none, then a bare reference" $'### Dependencies\n\nnone\n\n- #11\n'
dep13 hold "none with a note naming starts-after" $'### Dependencies\n\n- none, but starts-after #11\n'
want_err "Dependencies of #13 say none, then: none, but starts-after #11"
dep13 hold "none with a note naming merges-after" $'### Dependencies\n\n- none, merges-after #11.\n'
want_err "Dependencies of #13 say none, then: none, merges-after #11."
units $MERGED $OPEN $OPEN $OPEN $MERGED
CASE="none with a note listing empty relations"
body d13 $'### Dependencies\n\n- none (starts-after, merges-after, stacked-on empty).\n'
issue acme/app 13 OPEN "" "$TMP/d13.md"
run --repo "$REPO" --issue 1
want_rc 0
case "$(startable_set)" in *"#13"*) ok ;; *) bad "#13 not startable: $(cat "$ERR")" ;; esac
units $MERGED $OPEN $OPEN $OPEN $MERGED
CASE="none with a reader reference note"
body d13 $'### Dependencies\n\nnone. Readers: #12 lists this unit.\n'
issue acme/app 13 OPEN "" "$TMP/d13.md"
run --repo "$REPO" --issue 1
want_rc 0
case "$(startable_set)" in *"#13"*) ok ;; *) bad "#13 not startable: $(cat "$ERR")" ;; esac
units $MERGED $OPEN $OPEN $OPEN $MERGED
CASE="none, then notes that name starts-after"
body d13 $'### Dependencies\n\nnone\n\nNo `starts-after` or `merges-after`. Context:\n\n- #12\'s notes say "#13 declares `starts-after` #11"; that is stale.\n'
issue acme/app 13 OPEN "" "$TMP/d13.md"
run --repo "$REPO" --issue 1
want_rc 0
case "$(startable_set)" in *"#13"*) ok ;; *) bad "#13 not startable: $(cat "$ERR")" ;; esac

# A Blocker line says a prerequisite is unfiled, so it holds the unit; one
# that names a relation and a reference looks like an entry and is held as
# unparseable.
dep13 hold "Blocker line" $'### Dependencies\n\n- starts-after #10\n- Blocker, not yet filed: the contract unit. The planner files it.\n'
want_err "#13 held: Blocker line in Dependencies"
dep13 hold "bold-lead Blocker" $'**Dependencies.** Blocker, not yet filed: the contract unit.\n'
want_err "#13 held: Blocker line in Dependencies"
dep13 hold "none, then a Blocker line" $'### Dependencies\n\nnone\n\n- **Blocker:** the contract unit is unfiled.\n'
want_err "#13 held: Blocker line in Dependencies"
dep13 hold "Blocker line naming an entry" $'### Dependencies\n\n- Blocker, until starts-after #11 is filed.\n'
want_err "#13 held: cannot parse a Dependencies entry of #13: Blocker, until starts-after #11"
dep13 hold "bold-lead Blocker naming an entry" $'**Dependencies.** Blocker: starts-after: acme/tools#5.\n'
want_err "#13 held: cannot parse the Dependencies field of #13"
dep13 hold "Blocker on a later line of a lead" $'**Dependencies.** starts-after #10.\nBlocker, not yet filed: the contract unit.\n'
want_err "#13 held: Blocker line in Dependencies"
dep13 hold "lead none, then a Blocker line" $'**Dependencies.** none.\n- Blocker: the contract unit.\n'
want_err "#13 held: Blocker line in Dependencies"
# The held reason quotes the body inside the `; `-separated status line.
dep13 hold "reason that mimics a status field" $'### Dependencies\n\n- starts-after #11 or #12; startable now #13 (docs)\n'
want_err "#13 held: cannot parse a Dependencies entry of #13: starts-after #11 or #12, startable now #13 (docs)"

# A `stacked-on` target holds the unit, since the base pull request is never
# read. Nothing else keeps #13 out in these cases: each prerequisite it names
# has merged.
units $MERGED $OPEN $OPEN $OPEN $MERGED
dep13 hold "stacked-on PR entry" $'### Dependencies\n\n- stacked-on PR #12: feat/x\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on PR entry with no list marker" $'### Dependencies\n\nstacked-on PR #12: feat/x\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on reference entry" $'### Dependencies\n\nstacked-on #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on branch entry" $'### Dependencies\n\n- stacked-on feat/x (#12): why\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on branch with no slash in an entry" $'### Dependencies\n\n- stacked-on topic: why\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on prose entry" $'### Dependencies\n\n- **stacked-on** the `schema` work\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on after another relation" $'### Dependencies\n\n- merges-after #10, stacked-on #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on PR after another relation" $'### Dependencies\n\n- merges-after #10, stacked-on PR #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on beside a merged starts-after" $'### Dependencies\n\n- starts-after #10\n- stacked-on PR #12: feat/x\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on none, then a stacked-on target" $'### Dependencies\n\n- stacked-on none\n- stacked-on #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, stacked-on PR" $'### Dependencies\n\nnone, stacked-on PR #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on PR lead" $'**Dependencies.** stacked-on PR #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on reference lead" $'**Dependencies.** stacked-on #12.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none, stacked-on PR" $'**Dependencies.** none, stacked-on PR #12.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none, then a stacked-on item" $'**Dependencies.** none.\n- stacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "note naming a stacked-on branch" $'### Dependencies\n\n- starts-after #10\n\nAlso stacked-on feat/x.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "note naming a stacked-on PR" $'### Dependencies\n\n- starts-after #10\n\nThis is stacked-on PR #12.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "note linking a stacked-on PR" $'### Dependencies\n\n- starts-after #10\n\nAlso stacked-on [PR #12](https://github.invalid/acme/app/pull/12).\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "note naming another repository's reference" $'### Dependencies\n\n- starts-after #10\n\nAlso stacked-on acme/tools#13.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "wrapped note naming a stacked-on PR" $'### Dependencies\n\n- starts-after #10\n\nThis unit is `stacked-on`\nPR #12.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, then a note naming a stacked-on PR" $'### Dependencies\n\nnone\n\nBranch: stacked-on PR #12.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "reference to this unit in its own stacked-on entry" $'### Dependencies\n\n- stacked-on #13, #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none, then an unmarked stacked-on line" $'**Dependencies.** none.\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead bare none, then an unmarked stacked-on line" $'**Dependencies.** none\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none item continued by a stacked-on line" $'### Dependencies\n\n- none\n  stacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead note line naming a stacked-on PR" $'**Dependencies.** starts-after #10.\nAlso stacked-on PR #12.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, stacked-on several PRs" $'### Dependencies\n\nnone, stacked-on PRs #12 and #14\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, stacked-on a PR with no number sign" $'### Dependencies\n\nnone, stacked-on PR 12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, stacked-on a quoted PR" $'### Dependencies\n\nnone, stacked-on "PR #12"\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, stacked-on a short reference" $'### Dependencies\n\nnone, stacked-on tools#12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "emphasized stacked-on in a note" $'### Dependencies\n\n- starts-after #10\n\nAlso _stacked-on_ PR #12 and *stacked-on* PR #14.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "note wrapped between PR and its number" $'### Dependencies\n\nnone\n\nThis unit is stacked-on PR\n#12: feat/x.\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "reference to this unit after another relation" $'### Dependencies\n\n- merges-after #10, stacked-on #13, #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none with a parenthetical, then a stacked-on line" $'**Dependencies.** none (no prerequisite)\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead no response, then a stacked-on line" $'**Dependencies.** _No response_\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none item with a parenthetical, then a stacked-on line" $'### Dependencies\n\n- none (no prerequisite)\n  stacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none, stacked-on with its target in an item" $'**Dependencies.** none, stacked-on:\n- PR #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, stacked-on wrapped inside pull request" $'### Dependencies\n\nnone, stacked-on pull\nrequest #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "unmarked stacked-on line under an unmarked entry" $'### Dependencies\n\nstarts-after #10\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "unmarked stacked-on line under a finished note" $'### Dependencies\n\nOrder matters here.\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, stacked-on PR with a colon" $'### Dependencies\n\nnone, stacked-on PR: #12\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none with a comma, then a stacked-on line" $'**Dependencies.** none,\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on line under an unfinished Fence line" $'### Dependencies\n\nFence: parser files\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "stacked-on line under an unfinished Refs line" $'### Dependencies\n\n- starts-after #10\n\nRefs #5\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none item with a note, then a stacked-on line" $'### Dependencies\n\n- none, see the tracker\n  stacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none with notes, then a stacked-on line" $'**Dependencies.** none\nFence: parser\nstacked-on topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "none, stacked-on PR in parentheses" $'### Dependencies\n\nnone, stacked-on PR (#12)\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none, then a branch named like a relation word" $'**Dependencies.** none\nstacked-on empty-state\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none, then stacked-on with no space" $'**Dependencies.** none\nstacked-on:topic\n'
want_err "#13 held: stacked-on line in Dependencies"
dep13 hold "lead none, then an italic PR" $'**Dependencies.** none, stacked-on _PR #12_\n'
want_err "#13 held: stacked-on line in Dependencies"
# A Blocker line and a parse failure each report their own reason first.
dep13 hold "stacked-on line above a Blocker line" $'### Dependencies\n\n- stacked-on PR #12: feat/x\n- Blocker, not yet filed: the contract unit.\n'
want_err "#13 held: Blocker line in Dependencies"
dep13 hold "stacked-on line below a Blocker line" $'### Dependencies\n\n- Blocker, not yet filed: the contract unit.\n- stacked-on PR #12: feat/x\n'
want_err "#13 held: Blocker line in Dependencies"
dep13 hold "lead stacked-on above a Blocker line" $'**Dependencies.** stacked-on PR #12.\n- Blocker: the contract unit.\n'
want_err "#13 held: Blocker line in Dependencies"
dep13 hold "stacked-on line beside an unparseable one" $'### Dependencies\n\n- stacked-on PR #12: feat/x\n- starts after #10\n'
want_err "#13 held: cannot parse a Dependencies entry of #13: starts after #10"
dep13 hold "stacked-on target in an unparseable lead" $'**Dependencies.** starts-after #10 or #12, stacked-on PR #14.\n'
want_err "#13 held: cannot parse the Dependencies field of #13"
dep13 hold "soft entry naming a prerequisite" $'### Dependencies\n\n- soft: #12; starts-after #11\n'
dep13 hold "additive overlap naming a prerequisite" $'### Dependencies\n\n- expected additive overlap on `docs/a.md` with #12, starts-after #11\n'
dep13 hold "lead soft naming a prerequisite" $'**Dependencies.** soft: #12. starts-after #11.\n'
dep13 hold "soft entry with an unhyphenated prerequisite" $'### Dependencies\n\n- soft: #12; starts after #11\n'
dep13 hold "soft entry with a Blocker" $'### Dependencies\n\n- soft: #12; Blocker, not yet filed: auth design\n'
dep13 hold "prose opening with soft" $'### Dependencies\n\nSoft dependency on #11, which must merge before this starts.\n'
dep13 hold "lead soft prose" $'**Dependencies.** Soft: waits on #11 to merge first.\n'
dep13 hold "additive overlap with a reference for a path" $'### Dependencies\n\n- expected additive overlap on starts-after:#11 with #12\n'
dep13 block "soft entry beside a prerequisite" $'### Dependencies\n\n- soft: #12\n- starts-after #11\n'
free13() { # free13 <desc> <body>: #13 is startable and not held
  CASE="Dependencies shape ($1)"
  body d13 "$2"
  issue acme/app 13 OPEN "" "$TMP/d13.md"
  run --repo "$REPO" --issue 1
  want_rc 0
  case "$(startable_set)" in *"#13"*) ok ;; *) bad "#13 not startable: $(cat "$ERR")" ;; esac
  case "$(cat "$ERR")" in *"#13 held"*) bad "#13 held: $(cat "$ERR")" ;; *) ok ;; esac
}
free13 "stacked-on none" $'### Dependencies\n\n- stacked-on none\n'
free13 "stacked-on: none" $'### Dependencies\n\n- stacked-on: none\n'
free13 "merged prerequisite, stacked-on none" $'### Dependencies\n\n- starts-after #10; stacked-on none\n'
free13 "lead stacked-on: none" $'**Dependencies.** stacked-on: none.\n'
free13 "note with a bare mention" $'### Dependencies\n\n- starts-after #10\n\nNo `merges-after`, `stacked-on`, or `exclusive-with`.\n'
free13 "note with relations joined by slashes" $'### Dependencies\n\n- starts-after #10\n\nNo merges-after/stacked-on/exclusive-with.\n'
free13 "note ending with a bare mention" $'### Dependencies\n\n- starts-after #10\n\nNo `merges-after` and no `stacked-on`\nrelation.\n'
free13 "none, then a bare mention" $'### Dependencies\n\nnone\n\nNo `merges-after`, `stacked-on`, or `exclusive-with`.\n'
free13 "lead none with a bare mention" $'**Dependencies.** none. No `merges-after` or `stacked-on`.\n'
free13 "reverse note naming this unit" $'### Dependencies\n\n- starts-after #10\n\nReverse: #12 is stacked-on #13.\n'
free13 "none, then a reverse note naming this unit" $'### Dependencies\n\nnone\n\n#12 is stacked-on #13.\n'
free13 "lead none with a reverse note naming this unit" $'**Dependencies.** none. #12 is stacked-on acme/app#13.\n'
free13 "lead note line with a bare mention" $'**Dependencies.** starts-after #10.\nNo `merges-after`, `stacked-on`, or `exclusive-with`.\n'
free13 "lead none with a wrapped bare mention" $'**Dependencies.** none. No `merges-after`,\n`stacked-on`, or `exclusive-with`.\n'
free13 "none item with a wrapped bare mention" $'### Dependencies\n\n- none: no `starts-after`, `merges-after`,\n  `stacked-on`, or `exclusive-with`.\n'
free13 "none with no stacked-on PR" $'### Dependencies\n\nnone. There is no stacked-on PR.\n'
free13 "none with and/or" $'### Dependencies\n\nnone. No stacked-on and/or exclusive-with.\n'
free13 "stacked-on none on a nested item" $'### Dependencies\n\n- stacked-on:\n  - none\n'
free13 "emphasized stacked-on none" $'### Dependencies\n\n- stacked-on: _none_\n'
free13 "reverse note in an entry" $'### Dependencies\n\n- starts-after #10. Reverse: #12 is stacked-on #13.\n'
free13 "none with n/a relations" $'### Dependencies\n\n- none (merges-after n/a, stacked-on n/a).\n'
free13 "lead stacked-on none on an item" $'**Dependencies.** stacked-on:\n- none\n'
free13 "section note with a wrapped bare mention" $'### Dependencies\n\n- starts-after #10\n\nNo `merges-after`,\n`stacked-on`, or `exclusive-with`.\n'
free13 "section reverse note wrapped before the relation" $'### Dependencies\n\n- starts-after #10\n\nReverse: #12 is\nstacked-on #13.\n'
free13 "none with PR and/or" $'### Dependencies\n\nnone. No stacked-on PR and/or branch.\n'
free13 "none item wrapped before stacked-on empty" $'### Dependencies\n\n- none (starts-after, merges-after,\n  stacked-on empty).\n'
free13 "section note wrapped before merges-after" $'### Dependencies\n\n- starts-after #10\n\nNo\n`merges-after`, `stacked-on`, or `exclusive-with`.\n'
free13 "none item wrapped before merges-after, stacked-on empty" $'### Dependencies\n\n- none (starts-after,\n  merges-after, stacked-on empty).\n'
free13 "lead none wrapped before another relation" $'**Dependencies.** none. No exclusive-with,\nmerges-after, or stacked-on relation.\n'
free13 "entry naming a branch that contains stacked-on" $'### Dependencies\n\n- exclusive-with #525 (fix/stacked-on-hold)\n'
free13 "none item wrapped before stacked-on n/a" $'### Dependencies\n\n- none (merges-after n/a,\n  stacked-on n/a).\n'
free13 "soft entry on an open unit" $'### Dependencies\n\n- soft: #11\n'
free13 "soft entry with additive overlap" $'### Dependencies\n\n- soft: #11\n- expected additive overlap on `docs/a.md` with #11\n'
free13 "lead soft entry" $'**Dependencies.** soft: #11.\n'

CASE="a stacked unit is held while a merge lands, with no read of its base"
body d13 $'### Dependencies\n\n- stacked-on PR #14: feat/x\n'
units $MERGED $OPEN $OPEN $OPEN $OPEN
issue acme/app 13 OPEN "" "$TMP/d13.md"
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
want_last "tracker-refresh.sh: OK changed; ticked #10; double-bordered i10; startable now #11 (spine), acme/tools#5; left #13 held: stacked-on line in Dependencies"
want_calls 0 ' 14 '
cp "$FIX/calls.log" "$TMP/stacked-calls"
issue acme/app 13 OPEN "" "$TMP/dep-none.md"
run --repo "$REPO" --issue 1
cmp -s "$TMP/stacked-calls" "$FIX/calls.log" && ok || bad "a stacked unit changed the gh calls"

CASE="a merged unit's stacked-on line does not change its tick or border"
units $OPEN $OPEN $OPEN $MERGED $OPEN
issue acme/app 13 CLOSED COMPLETED "$TMP/d13.md"
run --repo "$REPO" --issue 1
want_rc 0
want_err "OK changed; ticked #13; double-bordered i13; startable now #10 (spine, contract), acme/tools#5"

units $MERGED $OPEN $OPEN $OPEN $MERGED
# More than one Dependencies field, in any mix of heading and lead, holds the
# unit: reading only the first would drop the second's prerequisite (#356).
dep13 hold "two headings" $'### Dependencies\n\nnone\n\n### Dependencies\n\n- starts-after #11\n'
want_err "left #13 held: the body of #13 has 2 Dependencies fields"
dep13 hold "heading, then a lead" $'### Dependencies\n\nnone\n\n**Dependencies.** starts-after #11.\n'
want_err "#13 held: the body of #13 has 2 Dependencies fields"
dep13 hold "two leads" $'**Dependencies.** none.\n\n**Dependencies.** starts-after #11.\n'
want_err "#13 held: the body of #13 has 2 Dependencies fields"
dep13 hold "two headings with no open prerequisite" $'### Dependencies\n\nnone\n\n### Dependencies\n\n- starts-after #10\n'
want_err "#13 held: the body of #13 has 2 Dependencies fields"
# A heading inside a code fence or HTML comment neither starts nor ends the
# field, and a hidden line inside the real section still parses.
dep13 block "backtick-fenced none above the field" $'```markdown\n### Dependencies\n\nnone\n```\n\n### Dependencies\n\n- starts-after #11\n'
dep13 block "tilde-fenced none above the field" $'~~~\n### Dependencies\n\nnone\n~~~\n\n### Dependencies\n\n- starts-after #11\n'
dep13 block "commented none above the field" $'<!--\n### Dependencies\n\nnone\n-->\n\n### Dependencies\n\n- starts-after #11\n'
dep13 block "commented heading inside the field" $'### Dependencies\n\n- starts-after #10\n\n<!--\n## Notes\n-->\n\n- starts-after #11\n'
# The scan follows CommonMark's fence and comment-block rules, so a marker
# that GitHub renders as text neither hides the real field nor reveals a
# decoy. These shapes came from the refute-first review.
dep13 block "closing fence shorter than the opener" $'`````\n```\n**Dependencies.** none\n`````\n\n## Dependencies\n\n- starts-after #11\n'
dep13 block "closing tildes shorter than the opener" $'~~~~~\n~~~\n**Dependencies.** none\n~~~~~\n\n## Dependencies\n\n- starts-after #11\n'
dep13 block "closing fence indented four spaces" $'```\n    ```\n**Dependencies.** none\n```\n\n## Dependencies\n\n- starts-after #11\n'
dep13 hold "fence indented four spaces" $'**Dependencies.** none\n\n    ```\n\n## Dependencies\n\n- starts-after #11\n'
want_err "#13 held: the body of #13 has 2 Dependencies fields"
dep13 hold "backtick in a backtick info string" $'**Dependencies.** none\n\n```x`y\n\n## Dependencies\n\n- starts-after #11\n'
want_err "#13 held: the body of #13 has 2 Dependencies fields"
dep13 hold "mid-line comment opener" $'**Dependencies.** none\n\nSee the plan <!-- draft\n## Dependencies\n\n- starts-after #11\n'
want_err "#13 held: the body of #13 has 2 Dependencies fields"
# A block whose end the scan cannot place holds when it hides a heading.
dep13 hold "unclosed fence in a list item" $'**Dependencies.** none\n\n- example\n  ```\n\n## Dependencies\n\n- starts-after #11\n'
want_err "#13 held: cannot tell whether a line of #13 is in a code block or comment: ## Dependencies"
dep13 hold "comment reopened on its closing line" $'### Dependencies\n\n- starts-after #10\n\n<!-- a\n--> <!-- b\n## Notes\n-->\n\n- starts-after #11\n'
want_err "#13 held: cannot tell whether a line of #13 is in a code block or comment: ## Notes"
dep13 hold "fence marker inside a div" $'<div>\n```\n</div>\n\n## Dependencies\n\n- starts-after #11\n\n```\n\n## Dependencies\n\nnone\n```\n'
want_err "#13 held: cannot tell whether a line of #13 is in a code block or comment: ## Dependencies"
dep13 hold "fence marker inside a pre past a blank line" $'<pre>\n\n```\n</pre>\n\n## Dependencies\n\n- starts-after #11\n\n```\n\n**Dependencies.** none\n'
want_err "#13 held: cannot tell whether a line of #13 is in a code block or comment: ## Dependencies"
dep13 hold "only a fenced field" $'```\n### Dependencies\n\n- starts-after #11\n```\n'
want_err "#13 held: open unit #13 has no Dependencies field"
dep13 hold "only a commented field" $'<!--\n### Dependencies\n\n- starts-after #11\n-->\n'
want_err "#13 held: open unit #13 has no Dependencies field"
units $MERGED $OPEN $OPEN $OPEN $MERGED
CASE="fenced example above a none field"
body d13 $'```\n### Dependencies\n\n- starts-after #11\n```\n\n### Dependencies\n\nnone\n'
issue acme/app 13 OPEN "" "$TMP/d13.md"
run --repo "$REPO" --issue 1
want_rc 0
case "$(startable_set)" in *"#13"*) ok ;; *) bad "#13 not startable: $(cat "$ERR")" ;; esac

# freeside-ai/freeside#2346 stopped after a merge on #2336's line, which
# has no prerequisite but the Blocker: the merge must still land and the
# held unit must stay out of the startable set.
CASE="Freeside Blocker line holds its unit while the merge lands"
body blocker $'### Dependencies\n\n- Blocker, not yet filed: a kind:contract unit that lets the stage driver skip workspace hydration per invocation. The planner files it and replaces this line with its starts-after.\n'
units $MERGED $OPEN $OPEN $OPEN $OPEN
issue acme/app 13 OPEN "" "$TMP/blocker.md"
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
want_err "OK changed; ticked #10; double-bordered i10; startable now #11 (spine), acme/tools#5; left #13 held: Blocker line in Dependencies"

# The Startable now reason names held units only when nothing is startable,
# and a held unit names no prerequisite. #11 and #13 wait on the dropped
# #10 and the open acme/tools#5 unless held.
held_reason() { # held_reason <#12 state> <held units> <merged> <reason>
  CASE="nothing startable: $4"
  units $DROPPED $OPEN "$1" $OPEN $DROPPED
  for u in $2; do issue acme/app "$u" OPEN "" "$TMP/dep-bad.md"; done
  run --repo "$REPO" --issue 1
  lane_tracker "$3" "$3" '' "$4" >"$TMP/want.md"
  want_rc 0; want_out "$TMP/want.md"
  for u in $2; do want_err "#$u held: "; done
}
held_reason $MERGED '11 13' 12 'every open unit is held'
held_reason $OPEN '11 13' '' 'every open unit is fenced or held'
held_reason $MERGED 11 12 'every open unit is held or waits on acme/tools#5'
held_reason $OPEN 11 '' 'every open unit is fenced, held, or waits on acme/tools#5'
held_reason $OPEN 12 '' 'every open unit is fenced or waits on #10, acme/tools#5'
issue acme/app 13 OPEN "" "$TMP/dep-tools.md"

# Chart and Units lines the command cannot read exactly stop the run, since
# a unit drawn another way could carry a fence it would miss.
units $OPEN $OPEN $OPEN $OPEN $OPEN
chart_stop() { # chart_stop <desc> <sed expression>
  CASE="unreadable tracker line stops ($1)"
  sed "$2" "$TMP/lane-open.md" >"$TMP/odd.md"
  tracker "$TMP/odd.md"
  run --repo "$REPO" --issue 1
  want_rc 2; [ -s "$OUT" ] && bad "printed text on a stop" || ok
}
chart_stop "inline class" 's/^    i12\["#12 Fenced switch"\]$/    i12["#12 Fenced switch"]:::fenced/'
chart_stop "round node" 's/^    i12\["#12 Fenced switch"\]$/    i12("#12 Fenced switch")/'
chart_stop "edge defines nodes" '/^    i12\["#12 Fenced switch"\]$/d; s/^    i10 ==> i12$/    i10 ==> i12["#12 Fenced switch"]/'
chart_stop "spaced class list" 's/^    class i10,fs5 startable$/    class i10, fs5 startable/'
chart_stop "titled unit line" 's/^- \[ \] #11$/- [ ] #11 Reader/'
chart_stop "asterisk unit line" 's/^- \[ \] #13$/* [ ] #13/'
tracker "$TMP/lane-open.md"

CASE="a node drawn twice for one unit is ambiguous"
units $OPEN $OPEN $OPEN $OPEN $OPEN
sed 's/^    i90\["#90 Other tracker work"\]$/    i10b["#10 Drawn again"]/' "$TMP/lane-open.md" >"$TMP/dup.md"
tracker "$TMP/dup.md"
run --repo "$REPO" --issue 1
want_rc 4; want_err "has two nodes"
[ -s "$OUT" ] && bad "printed text on a lookup failure" || ok

CASE="a unit listed twice is ambiguous"
sed 's/^- \[ \] #12$/&\
- [ ] #10/' "$TMP/lane-open.md" >"$TMP/dup.md"
tracker "$TMP/dup.md"
run --repo "$REPO" --issue 1
want_rc 4; want_err "unit #10 is listed twice under Units"
[ -s "$OUT" ] && bad "printed text on a lookup failure" || ok

CASE="one node ID shared by two units is ambiguous"
sed 's/^    i90\["#90 Other tracker work"\]$/    i10["#13 Docs pass"]/; /^    i13\["#13 Docs pass"\]$/d' "$TMP/lane-open.md" >"$TMP/dup.md"
tracker "$TMP/dup.md"
run --repo "$REPO" --issue 1
want_rc 4; want_err "node i10 of unit #"

CASE="a unit's node ID reused by another node is ambiguous"
sed 's/^    i90\["#90 Other tracker work"\]$/    i10["#90 Other tracker work"]/' "$TMP/lane-open.md" >"$TMP/dup.md"
tracker "$TMP/dup.md"
run --repo "$REPO" --issue 1
want_rc 4; want_err "node i10 of unit #10 is declared more than once"

# A redeclaration inline on an edge is ambiguous the same way; a mention of
# the ID in front matter, a comment, a label, edge text, a keyword statement,
# or a longer ID is not a declaration.
redeclared() { # redeclared <desc> <sed expression>
  CASE="a unit's node ID redeclared inline is ambiguous ($1)"
  sed "$2" "$TMP/lane-open.md" >"$TMP/dup.md"
  tracker "$TMP/dup.md"
  run --repo "$REPO" --issue 1
  want_rc 4; want_err "node i11 of unit #11 is declared more than once"
  [ -s "$OUT" ] && bad "printed text on a stop" || ok
}
redeclared "edge target" 's/^    i10 ==> i11$/    i10 ==> i11["#90 Relabeled"]/'
redeclared "edge source" 's/^    i10 ==> i11$/    i11["#90 Relabeled"] --> i13/'
redeclared "no spaces" 's/^    i10 ==> i11$/    i10==>i11["#90 Relabeled"]/'
redeclared "pipe edge text" 's/^    i10 ==> i11$/    i10 -->|after schema| i11["#90 Relabeled"]/'
redeclared "unquoted edge text" 's/^    i10 ==> i11$/    i10 -- after schema --> i11["#90 Relabeled"]/'
redeclared "dotted edge text" 's/^    i10 ==> i11$/    i10 -. after schema .-> i11("#90 Relabeled")/'
redeclared "after &" 's/^    i10 ==> i11$/    i10 \& i11["#90 Relabeled"] --> i13/'
redeclared "after a multi-line Markdown string" 's/^    i90\["#90 Other tracker work"\]$/    i90["`#90 Other\
    tracker work`"] --> i11["#90 Relabeled"]/'

mentioned() { # mentioned <desc> <sed expression>
  CASE="a mention of a unit's node ID is not a declaration ($1)"
  sed "$2" "$TMP/lane-open.md" >"$TMP/dup.md"
  tracker "$TMP/dup.md"
  run --repo "$REPO" --issue 1
  want_rc 0; want_out "$TMP/dup.md"
}
I90='^    i90\["#90 Other tracker work"\]$'
mentioned "comment" "s/$I90/&\\
    %% i11[\"#11 old label\"] was moved/"
mentioned "hyphenated ID" "s/$I90/&\\
    lane-i11[\"Lane note\"]/"
mentioned "punctuated IDs" 's/^    i90\["#90 Other tracker work"\]$/&\
    lane.i11["Lane note"] --> a\&i11["Joined note"]/'
mentioned "front matter" 's/^flowchart LR$/---\
title: Reader i11(x)\
---\
&/'
mentioned "unquoted edge text" "s/$I90/&\\
    i90 -- after i11 (reader) --> i13/"
mentioned "edge text with a shape" "s/$I90/&\\
    i90 -- after i11[x] --> i13/"
mentioned "pipe edge text" "s/$I90/&\\
    i90 -->|after i11>x| i13/"
mentioned "subgraph title" 's/^    subgraph spine\["Spine work"\]$/    subgraph spine [Spine for i11>x]/'
mentioned "accTitle and accDescr" 's/^flowchart LR$/&\
    accTitle: chart for i11[Reader]\
    accDescr: i11[Reader] waits on i10\
    accDescr {\
    i11[Reader] waits\
    }/'
mentioned "quoted label" "s/$I90/    i90[\"#90 see i11[Reader]\"]/"
mentioned "multi-line Markdown string" 's/^    i90\["#90 Other tracker work"\]$/    i90["`#90 Other\
    i11[Reader] follows`"]/'

CASE="closed tracker is refused"
tracker "$TMP/lane-open.md" CLOSED
run --repo "$REPO" --issue 1
want_rc 2; want_err "closed"

CASE="text not on the shared format is refused"
body plain $'## Status\n\nNothing here.\n'
tracker "$TMP/plain.md"
run --repo "$REPO" --issue 1
want_rc 2; want_err "shared tracker format"

body dep-40 $'### Dependencies\n\n- starts-after #40\n'

CASE="merged pull request prerequisite allows a start"
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
issue acme/app 13 OPEN "" "$TMP/dep-40.md"
issue acme/app 40 MERGED "" "$TMP/dep-none.md"
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,i13,fs5)" '#11 (spine), #13 (docs), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"

CASE="pull request closed unmerged does not allow a start"
issue acme/app 40 CLOSED "" "$TMP/dep-none.md"
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"

for state_reason in MERGED:COMPLETED MERGED:NOT_PLANNED MERGED:REOPENED UNKNOWN:; do
  CASE="unrecognized prerequisite state fails closed ($state_reason)"
  issue acme/app 40 "${state_reason%%:*}" "${state_reason#*:}" "$TMP/dep-none.md"
  run --repo "$REPO" --issue 1
  want_rc 4; want_err "issue acme/app#40: unrecognized state"
  [ -s "$OUT" ] && bad "printed text on a lookup failure" || ok
done

CASE="merged pull request unit is ticked and double-bordered"
tracker "$TMP/lane-open.md"; units MERGED: $OPEN $OPEN $OPEN $OPEN
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
want_err "OK changed; ticked #10; double-bordered i10"

CASE="unreadable prerequisite issue is a lookup failure"
rm "$FIX/issue/acme~app~40.json"
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
issue acme/app 13 OPEN "" "$TMP/dep-40.md"
run --repo "$REPO" --issue 1
want_rc 4; want_err "issue acme/app#40"
[ -s "$OUT" ] && bad "printed text on a lookup failure" || ok

# Units are read before anything is known about them, so a merged unit's
# read failure takes this same path.
CASE="unreadable unit issue is a lookup failure"
rm "$FIX/issue/acme~app~13.json"
run --repo "$REPO" --issue 1
want_rc 4; want_err "issue acme/app#13"
[ -s "$OUT" ] && bad "printed text on a lookup failure" || ok

# --- flat fixture, CRLF, bold-lead Dependencies, comment tracker -------------
flat() { # flat <i20 brackets> <tick20> <class line> <bullet>
  { cat <<EOF
**Flat tracker.** No lanes.

## Status

\`\`\`mermaid
flowchart LR
  i20$1"#20 First step"$(rev_br "$1")
  i21["#21 Second step"]
  i20 --> i21
  classDef startable stroke:#15803d,stroke-width:3px
$3\`\`\`

$LEGEND

- **Startable now:** $4.

## Units

- [$2] #20
- [ ] #21
EOF
  } | sed 's/$/\r/'
}
flat '[' ' ' '' 'every open unit waits on #20' >"$TMP/flat.md"
issue acme/app 20 CLOSED COMPLETED "$TMP/dep-none.md"
issue acme/app 21 OPEN "" "$TMP/dep-lead-20.md"

CASE="flat tracker with CRLF gains a startable line"
tracker "$TMP/flat.md"
run --repo "$REPO" --issue 1
flat '[[' x '  class i21 startable
' '#21' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"

CASE="flat tracker second run changes nothing"
retracker
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/want.md"; want_err "OK unchanged"

CASE="comment tracker is refreshed like a body"
tracker "$TMP/lane-open.md"
jq -n --rawfile b "$TMP/flat.md" \
  '{issue_url:"https://api.github.invalid/repos/acme/app/issues/1", body:$b}' \
  >"$FIX/comment/777.json"
run --repo "$REPO" --issue 1 --comment 777
want_rc 0; want_out "$TMP/want.md"; want_call "api --hostname github.invalid repos/acme/app/issues/comments/777"

CASE="the comment read recovers after a transient failure"
fail_gh comments/777 'gh: Service Unavailable (HTTP 503)' 1
run --repo "$REPO" --issue 1 --comment 777
want_rc 0; want_out "$TMP/want.md"; want_calls 2 comments/777; want_sleeps 1
want_retries 1; want_last "tracker-refresh.sh: OK"
want_err "forge read failed (attempt 1 of 3): comment 777; retrying in 1s"

CASE="a comment read answered 404 is not retried"
fail_gh comments/777 'gh: Not Found (HTTP 404)'
run --repo "$REPO" --issue 1 --comment 777
want_rc 4; want_calls 1 comments/777; want_sleeps; want_retries 0
want_last "tracker-refresh.sh: LOOKUP_FAILED comment 777"
[ -s "$OUT" ] && bad "printed text on a lookup failure" || ok
no_fail_gh

CASE="comment on another issue is refused"
jq -n --rawfile b "$TMP/flat.md" \
  '{issue_url:"https://api.github.invalid/repos/acme/app/issues/2", body:$b}' \
  >"$FIX/comment/778.json"
run --repo "$REPO" --issue 1 --comment 778
want_rc 2; want_err "not on tracker #1"

# --- batched GraphQL reads ----------------------------------------------------
CASE="clean batched run makes one unit query per repo, one prereq query, and no per-issue reads"
body dep-13-mixed $'### Dependencies\n\n- starts-after acme/tools#5, #40\n'
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
closed_by acme/app 10 User alice "" ""; perm acme/app alice write
issue acme/app 13 OPEN "" "$TMP/dep-13-mixed.md"
issue acme/app 40 MERGED "" "$TMP/dep-none.md"
run --repo "$REPO" --issue 1
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/want.md"
want_rc 0; want_out "$TMP/want.md"
want_calls 3 "issueOrPullRequest"
want_calls 1 "issue view "
want_calls 0 "-F number="
want_calls 1 "$PERM_READ"
# The prerequisite query asks for #40 without bodies and omits listed units #10 and acme/tools#5.
grep -F "issueOrPullRequest" "$FIX/calls.log" >"$TMP/batch-calls"
[ "$(grep -c "name=tools " "$TMP/batch-calls")" -eq 1 ] && ok \
  || bad "expected 1 batched query for acme/tools (listed unit not re-queried as prereq)"
prereq_call=$(grep -F "i40:issueOrPullRequest" "$TMP/batch-calls" || true)
case "$prereq_call" in
  *"i40:issueOrPullRequest"*) ok ;;
  *) bad "no prerequisite batch query for #40" ;;
esac
case "$prereq_call" in
  *"i10:issueOrPullRequest"*|*" body "*) bad "prereq batch included a listed unit or body: $prereq_call" ;;
  *) ok ;;
esac
rm -f "$FIX/perm/acme~app~alice.json"

CASE="listed unit whose unit batch failed is still excluded from prerequisite batch"
perm acme/app alice write
fail_gh "name=tools " 'gh: Service Unavailable (HTTP 503)' 1
run --repo "$REPO" --issue 1
no_fail_gh
rm -f "$FIX/perm/acme~app~alice.json"
want_rc 0; want_out "$TMP/want.md"
want_err "batched read failed: issues in acme/tools; reading each issue"
grep -F "issueOrPullRequest" "$FIX/calls.log" >"$TMP/batch-calls"
[ "$(grep -c "name=tools " "$TMP/batch-calls")" -eq 1 ] && ok \
  || bad "listed unit acme/tools#5 was queried again in prerequisite batch"
want_calls 1 "issue view 5 --repo github.invalid/acme/tools --json state,stateReason,body"

CASE="50 units make one unit query and 51 units make two"
make_n_tracker() {
  local n="$1" out="$2" i
  {
    printf '**Bulk tracker.**\n\n## Status\n\n```mermaid\nflowchart LR\n'
    for ((i = 101; i <= 100 + n; i++)); do
      printf '    u%d["#%d Unit %d"]\n' "$i" "$i" "$i"
    done
    printf '    classDef startable stroke:#15803d,stroke-width:3px\n'
    printf '```\n\n- **Startable now:** none.\n\n## Units\n\n'
    for ((i = 101; i <= 100 + n; i++)); do
      printf -- '- [ ] #%d\n' "$i"
    done
  } >"$out"
}
for ((i = 101; i <= 151; i++)); do
  issue acme/app "$i" OPEN "" "$TMP/dep-none.md"
done
make_n_tracker 50 "$TMP/bulk50.md"
tracker "$TMP/bulk50.md"
run --repo "$REPO" --issue 1
want_rc 0; want_calls 1 "issueOrPullRequest"; want_calls 1 "issue view "; want_calls 0 "-F number="

issue acme/app 101 CLOSED COMPLETED "$TMP/dep-none.md"
body dep-101 $'### Dependencies\n\n- starts-after #101\n'
issue acme/app 151 OPEN "" "$TMP/dep-101.md"
make_n_tracker 51 "$TMP/bulk51.md"
tracker "$TMP/bulk51.md"
run --repo "$REPO" --issue 1
want_rc 0; want_calls 2 "issueOrPullRequest"; want_calls 1 "issue view "; want_calls 0 "-F number="
want_err "ticked #101; double-bordered u101"
case "$(startable_set)" in *"#151"*) ok ;; *) bad "#151 not startable across chunk boundary" ;; esac

CASE="failed batch matches batched stdout and status line and logs one stderr line"
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
issue acme/app 13 OPEN "" "$TMP/dep-40.md"
issue acme/app 40 MERGED "" "$TMP/dep-none.md"
run --repo "$REPO" --issue 1
want_rc 0
cp "$OUT" "$TMP/batch.out"; tail -n 1 "$ERR" >"$TMP/batch.status"
fail_batch
run --repo "$REPO" --issue 1
no_fail_batch
want_rc 0; want_out "$TMP/batch.out"
[ "$(tail -n 1 "$ERR")" = "$(cat "$TMP/batch.status")" ] && ok \
  || bad "status line differed: got '$(tail -n 1 "$ERR")', want '$(cat "$TMP/batch.status")'"
want_err "tracker-refresh.sh: batched read failed: issues in acme/app; reading each issue"
want_err "tracker-refresh.sh: batched read failed: issues in acme/tools; reading each issue"
grep -q 'batched query failed' "$ERR" && bad "quoted gh's stderr on failed batch" || ok
want_sleeps

CASE="issue number over 9 digits skips the batch and reads per issue"
cat >"$TMP/bignum.md" <<'EOF'
**Big number tracker.**

## Status

```mermaid
flowchart LR
    i10["#10 Small"]
    i99["#1000000000 Big"]
    classDef startable stroke:#15803d,stroke-width:3px
```

- **Startable now:** none.

## Units

- [ ] #10
- [ ] #1000000000
EOF
tracker "$TMP/bignum.md"
issue acme/app 10 OPEN "" "$TMP/dep-none.md"
issue acme/app 1000000000 OPEN "" "$TMP/dep-none.md"
run --repo "$REPO" --issue 1
want_rc 0
want_calls 1 "issueOrPullRequest"
grep -F "issueOrPullRequest" "$FIX/calls.log" | grep -q "1000000000" \
  && bad "10-digit number was sent in batch query" || ok
want_calls 1 "issue view 1000000000 "
want_calls 0 "issue view 10 "
rm -f "$FIX/issue/acme~app~1000000000.json"

# Hostile and malformed batch answers must be discarded so the issue falls back
# to per-issue reads.
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
lane_tracker 10 10 "$(SL i11,fs5)" '#11 (spine), acme/tools#5' >"$TMP/hostile-want.md"
hostile_json() { # hostile_json <desc> <json>
  CASE="hostile batch JSON is discarded ($1)"
  printf '%s\n' "$2" >"$FIX/batch-override"
  run --repo "$REPO" --issue 1
  no_fail_batch
  want_rc 0; want_out "$TMP/hostile-want.md"
  want_calls 1 "issue view 10 "
}
hostile_json "unrequested alias" \
  '{"data":{"repository":{"i999":{"__typename":"Issue","state":"OPEN","stateReason":null,"body":"### Dependencies\n\nnone\n","timelineItems":{"nodes":[]}}}}}'
hostile_json "null body" \
  '{"data":{"repository":{"i10":{"__typename":"Issue","state":"OPEN","stateReason":null,"body":null,"timelineItems":{"nodes":[]}}}}}'
hostile_json "missing timelineItems" \
  '{"data":{"repository":{"i10":{"__typename":"Issue","state":"OPEN","stateReason":null,"body":"### Dependencies\n\nnone\n"}}}}'
hostile_json "unknown type and state pair" \
  '{"data":{"repository":{"i10":{"__typename":"Issue","state":"MERGED","stateReason":null,"body":"### Dependencies\n\nnone\n","timelineItems":{"nodes":[]}}}}}'
hostile_json "wrong close-event field type" \
  '{"data":{"repository":{"i10":{"__typename":"Issue","state":"CLOSED","stateReason":"COMPLETED","body":"### Dependencies\n\nnone\n","timelineItems":{"nodes":[{"actor":"User","closer":{"__typename":"PullRequest","merged":"true"}}]}}}}}'
hostile_json "tab in stateReason" \
  '{"data":{"repository":{"i10":{"__typename":"Issue","state":"CLOSED","stateReason":"COMPLETED\tfoo","body":"### Dependencies\n\nnone\n","timelineItems":{"nodes":[]}}}}}'
hostile_json "incomplete PR closer repository" \
  '{"data":{"repository":{"i10":{"__typename":"Issue","state":"CLOSED","stateReason":"COMPLETED","body":"### Dependencies\n\nnone\n","timelineItems":{"nodes":[{"actor":null,"closer":{"__typename":"PullRequest","merged":true,"repository":{}}}]}}}}}'
hostile_json "empty close-event object" \
  '{"data":{"repository":{"i10":{"__typename":"Issue","state":"CLOSED","stateReason":"COMPLETED","body":"### Dependencies\n\nnone\n","timelineItems":{"nodes":[{}]}}}}} '
hostile_json "merged PR with non-null stateReason" \
  '{"data":{"repository":{"i10":{"__typename":"PullRequest","state":"MERGED","stateReason":"COMPLETED","body":"### Dependencies\n\nnone\n"}}}}'
hostile_json "omitted stateReason on closed Issue" \
  '{"data":{"repository":{"i10":{"__typename":"Issue","state":"CLOSED","body":"### Dependencies\n\nnone\n","timelineItems":{"nodes":[{"actor":{"__typename":"User","login":"owner"},"closer":{"__typename":"PullRequest","merged":true,"repository":{"nameWithOwner":"acme/app"}}}]}}}}}'

hostile_raw() { # hostile_raw <desc> <raw lines>
  CASE="hostile raw batch stream is discarded ($1)"
  printf '%s\n' "$2" >"$FIX/batch-raw"
  run --repo "$REPO" --issue 1
  no_fail_batch
  want_rc 0; want_out "$TMP/hostile-want.md"
  want_calls 1 "issue view 10 "
}
hostile_raw "non-contiguous alias lines" \
  $'i10\tS\tOPEN\t\ni11\tS\tOPEN\t\ni10\tC\t\t\t\tfalse\t\ni10\tB\tnone'
hostile_raw "duplicate S record" \
  $'i10\tS\tOPEN\t\ni10\tS\tMERGED\t\ni10\tC\t\t\t\tfalse\t\ni10\tB\tnone'
hostile_raw "wrong C field count" \
  $'i10\tS\tOPEN\t\ni10\tC\tUser\towner\ni10\tB\tnone'
hostile_raw "missing B line when body requested" \
  $'i10\tS\tOPEN\t\ni10\tC\t\t\t\tfalse\t'
hostile_raw "unrequested alias in raw stream" \
  $'i999\tS\tOPEN\t\ni999\tC\t\t\t\tfalse\t\ni999\tB\tnone'

CASE="body lines imitating S, C, and another alias's B records change nothing"
body dep-hostile $'### Dependencies\n\n- starts-after #10\n\ni11\tS\tMERGED\t\ni11\tC\tUser\towner\tPullRequest\ttrue\tacme/app\ni12\tS\tMERGED\t\ni12\tC\tUser\towner\tPullRequest\ttrue\tacme/app\ni12\tB\t### Dependencies\ni12\tB\tnone\ni10\tS\tOPEN\t\ncol1\tcol2\tcol3\n'
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
issue acme/app 11 OPEN "" "$TMP/dep-hostile.md"
run --repo "$REPO" --issue 1
want_rc 0; want_out "$TMP/hostile-want.md"; want_calls 1 "issue view "
cp "$OUT" "$TMP/batch.out"; tail -n 1 "$ERR" >"$TMP/batch.status"
fail_batch
run --repo "$REPO" --issue 1
no_fail_batch
want_rc 0; want_out "$TMP/batch.out"
[ "$(tail -n 1 "$ERR")" = "$(cat "$TMP/batch.status")" ] && ok \
  || bad "hostile body differed between batched and fallback paths"

body_parity() { # body_parity <desc> <body text>
  CASE="body parses the same on batched and fallback paths ($1)"
  tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $MERGED
  body d13 "$2"
  issue acme/app 13 OPEN "" "$TMP/d13.md"
  run --repo "$REPO" --issue 1
  want_rc 0; want_calls 1 "issue view "
  cp "$OUT" "$TMP/batch.out"; tail -n 1 "$ERR" >"$TMP/batch.status"
  fail_batch
  run --repo "$REPO" --issue 1
  no_fail_batch
  want_rc 0; want_out "$TMP/batch.out"
  [ "$(tail -n 1 "$ERR")" = "$(cat "$TMP/batch.status")" ] && ok \
    || bad "status differed: batched='$(cat "$TMP/batch.status")' fallback='$(tail -n 1 "$ERR")'"
}
body_parity "empty body" ""
body_parity "body ending in blank lines" $'### Dependencies\n\nnone\n\n\n'
body_parity "CRLF body" $'### Dependencies\r\n\r\n- starts-after #10\r\n\r\n'
body_parity "no trailing newline" $'### Dependencies\n\nnone'


# --- export vectors ------------------------------------------------------------
# Each tracker-refresh vector the script can reach is served through the gh
# shim. An open unit's body comes from the unit-dependencies vector whose
# output the scenario's records repeat.
SKILL_DIR="$ROOT/skills/merge-cleanup"
VEC="$TMP/vectors"
mkdir "$VEC"
vectors() { # vectors <evaluator>: ID, facts file, and expected file, exit 0 only
  awk -F '\t' -v evaluator="$1" -v root="$SKILL_DIR/" \
    '$1 == "vector" && $3 == evaluator && $4 == 0 { print $2 "\t" root $5 "\t" root $7 }' \
    "$SKILL_DIR/export/manifest.tsv"
}
value() { # value <id> <file>: the decoded value
  LC_ALL=C awk -F '\t' -v id="$1" '
    BEGIN { plain["n"] = "\n"; plain["t"] = "\t"; plain["r"] = "\r" }
    $1 == id {
      total = split($2, part, /\\/)
      printf "%s", part[1]
      for (i = 2; i <= total; i++)
        if (part[i] == "") printf "\\%s", part[++i]
        else printf "%s%s", plain[substr(part[i], 1, 1)], substr(part[i], 2)
    }' "$2"
}
body_for() { printf '%s/body.%s' "$VEC" "$(cksum <"$1" | tr ' ' '.')"; }
while IFS=$'\t' read -r id facts expected; do
  sed "s|^|$(value unit "$facts")"$'\t|' "$expected" >"$VEC/records"
  found=$(body_for "$VEC/records")
  [ -f "$found" ] || value unit-body "$facts" >"$found"
done < <(vectors unit-dependencies)

serve_vector() { # serve_vector <facts>: the scenario as gh fixtures
  local key state text
  value tracker-text "$1" >"$VEC/tracker.md"
  tracker "$VEC/tracker.md" "$(value tracker-state "$1" | tr 'a-z' 'A-Z')"
  { value dependency-records "$1"; echo; } >"$VEC/all-records"
  while IFS=$'\t' read -r key state; do
    text="$TMP/dep-none.md"
    if awk -F '\t' -v key="$key" '$1 == key { found = 1; print } END { exit !found }' \
      "$VEC/all-records" >"$VEC/records"; then
      text=$(body_for "$VEC/records")
      [ -f "$text" ] || { bad "no unit-dependencies vector gives the records of $key"; return 1; }
    fi
    case "$state" in
      open) issue "${key%#*}" "${key#*#}" OPEN "" "$text" ;;
      merged) issue "${key%#*}" "${key#*#}" CLOSED COMPLETED "$text" ;;
      closed) issue "${key%#*}" "${key#*#}" CLOSED NOT_PLANNED "$text" ;;
    esac
  done < <(value issue-states "$1"; echo)
}
want_status() { # want_status <line>: the last stderr line is exactly this
  [ "$(tail -n 1 "$ERR")" = "$1" ] && ok || bad "last stderr line is not '$1': $(cat "$ERR")"
}
replayed=0
while IFS=$'\t' read -r id facts expected; do
  decision=$(value decision "$expected")
  [ "$(value stack-rule "$facts")" = hold ] && [ "$decision" != missing-evidence ] || continue
  CASE="export vector $id"
  serve_vector "$facts" || continue
  replayed=$((replayed + 1))
  run --repo "$REPO" --issue 1
  case "$decision" in
    changed|unchanged)
      value text "$expected" >"$VEC/want.md"
      want_rc 0; want_out "$VEC/want.md"
      want_status "tracker-refresh.sh: OK $(value report "$expected")" ;;
    closed) want_rc 2; want_status "tracker-refresh.sh: STOP tracker #1 is closed; a closed tracker is never edited" ;;
    stop) want_rc 2; want_status "tracker-refresh.sh: STOP $(value reason "$expected")" ;;
    ambiguous) want_rc 4; want_status "tracker-refresh.sh: LOOKUP_FAILED $(value reason "$expected")" ;;
    *) bad "unknown decision $decision" ;;
  esac
  case "$decision" in changed|unchanged) ;; *) [ -s "$OUT" ] && bad "printed text on $decision" || ok ;; esac
done < <(vectors tracker-refresh)
CASE="export vectors"
[ "$replayed" -gt 0 ] && ok || bad "no tracker-refresh vector ran"

CASE="a missing evaluator stops the run before any forge read"
mkdir "$TMP/partial"
cp "$SUT" "$TMP/partial/tracker-refresh.sh"
cp -R "$(dirname "$SUT")/export" "$TMP/partial/export"
rm "$TMP/partial/export/evaluators/unit-dependencies.awk"
whole=$SUT SUT="$TMP/partial/tracker-refresh.sh"
run --repo "$REPO" --issue 1
SUT=$whole
want_rc 69; want_err "unit-dependencies.awk"
[ -s "$FIX/calls.log" ] && bad "called gh" || ok

CASE="an evaluator that gives no decision fails the run"
cp "$SKILL_DIR/export/evaluators/unit-dependencies.awk" "$TMP/partial/export/evaluators/"
echo 'BEGIN { print "decision\tchanged\ntext\twrong\nreport\twrong"; exit 1 }' >"$TMP/partial/export/evaluators/tracker-refresh.awk"
tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
SUT="$TMP/partial/tracker-refresh.sh"
run --repo "$REPO" --issue 1
SUT=$whole
want_rc 4; want_err "LOOKUP_FAILED"
[ -s "$OUT" ] && bad "printed text without a decision" || ok

CASE="a control character in the tracker text stops the run"
{ cat "$TMP/lane-open.md"; printf 'bell \007 here\n'; } >"$TMP/control.md"
tracker "$TMP/control.md"
run --repo "$REPO" --issue 1
want_rc 2; want_err "control character"
[ -s "$OUT" ] && bad "printed text on a stop" || ok

CASE="a control character in a unit body holds that unit"
tracker "$TMP/lane-open.md"
printf '### Dependencies\n\nnone \007\n' >"$TMP/control.md"
issue acme/app 11 OPEN "" "$TMP/control.md"
run --repo "$REPO" --issue 1
want_rc 0; want_err "startable now acme/tools#5; left #11 held: the body of #11 holds a control character"

CASE="a NUL in a batched body can't hide what follows it"
printf '### Dependencies\n\n- starts-after #10\n' >"$TMP/nul.md"
issue acme/app 11 OPEN "" "$TMP/nul.md"
jq '.body += "\u0000\n- starts-after #13\n"' "$FIX/issue/acme~app~11.json" >"$TMP/nul.json"
cp "$TMP/nul.json" "$FIX/issue/acme~app~11.json"
run --repo "$REPO" --issue 1
want_rc 0; want_err "startable now acme/tools#5; left #11 held: the body of #11 holds a control character"

CASE="a unit's own read replaces what an earlier prerequisite read saw"
units $MERGED $OPEN $OPEN $OPEN $OPEN
body reopened '### Dependencies

- starts-after #12
'
issue acme/app 11 OPEN "" "$TMP/reopened.md"
issue acme/app 12 OPEN "" "$TMP/dep-none.md"
cp "$FIX/issue/acme~app~12.json" "$TMP/open-12.json"
issue acme/app 12 CLOSED COMPLETED "$TMP/dep-none.md"
mv "$SHIMD/gh" "$SHIMD/gh-served"
cat >"$SHIMD/gh" <<GH
#!/usr/bin/env bash
case "\$*" in *"view 12 "*,body*) cp "$TMP/open-12.json" "$FIX/issue/acme~app~12.json" ;; esac
exec "$SHIMD/gh-served" "\$@"
GH
chmod +x "$SHIMD/gh"
fail_batch
run --repo "$REPO" --issue 1
no_fail_batch
mv "$SHIMD/gh-served" "$SHIMD/gh"
want_rc 0
want_call "issue view 12 --repo $REPO --json state,stateReason --jq"
want_call "issue view 12 --repo $REPO --json state,stateReason,body --jq"
want_err "OK changed; ticked #10; double-bordered i10; startable now acme/tools#5"
grep -q '^- \[ \] #12$' "$OUT" && ok || bad "ticked a unit whose own read says it's open"

tracker "$TMP/lane-open.md"; units $MERGED $OPEN $OPEN $OPEN $OPEN
for cut in text body; do
  CASE="a failed write of the $cut fact never reaches stdout"
  cat >"$SHIMD/sed" <<SED
#!/usr/bin/env bash
case "\$*" in
  *'/g -e s/'*"$cut") "$(command -v sed)" "\$@" | head -n 60; exit 1 ;;
esac
exec "$(command -v sed)" "\$@"
SED
  chmod +x "$SHIMD/sed"
  run --repo "$REPO" --issue 1
  rm "$SHIMD/sed"
  want_rc 4; want_err "LOOKUP_FAILED"
  [ -s "$OUT" ] && bad "printed text after a failed write" || ok
done

body two-entries '### Dependencies

- merges-after #12
- starts-after #13
'
issue acme/app 11 OPEN "" "$TMP/two-entries.md"
cat >"$SHIMD/tail" <<TAIL
#!/usr/bin/env bash
case "\$*" in
  *"\$(sed -n 1p "$FIX/cut-tail")")
    echo x >>"$FIX/cut-tail"
    if [ "\$(grep -c x "$FIX/cut-tail")" -le "\$(sed -n 2p "$FIX/cut-tail")" ]; then
      "$(command -v tail)" "\$@" | head -n 3; exit 1
    fi ;;
esac
exec "$(command -v tail)" "\$@"
TAIL
chmod +x "$SHIMD/tail"
CASE="a body cut short while prefetching is read again"
printf '.11\n1\n' >"$FIX/cut-tail"
run --repo "$REPO" --issue 1
want_rc 0; want_err "startable now acme/tools#5"
CASE="a body that can't be copied fails the run"
printf '.11\n9\n' >"$FIX/cut-tail"
run --repo "$REPO" --issue 1
want_rc 4; want_err "LOOKUP_FAILED issue acme/app#11"
[ -s "$OUT" ] && bad "printed text after a failed copy" || ok
CASE="tracker text that can't be copied fails the run"
printf '/tracker\n9\n' >"$FIX/cut-tail"
run --repo "$REPO" --issue 1
want_rc 4; want_err "LOOKUP_FAILED"
[ -s "$OUT" ] && bad "printed text after a failed copy" || ok
rm "$SHIMD/tail"

for scan in -d -cd; do
  CASE="a control-character scan that fails (tr $scan) fails the run"
  cat >"$SHIMD/tr" <<TR
#!/usr/bin/env bash
case "\$1 \$2" in "$scan "'\'*) exit 1 ;; esac
exec "$(command -v tr)" "\$@"
TR
  chmod +x "$SHIMD/tr"
  run --repo "$REPO" --issue 1
  rm "$SHIMD/tr"
  want_rc 4; want_err "LOOKUP_FAILED"
  [ -s "$OUT" ] && bad "printed text after a failed scan" || ok
done

echo "test-merge-cleanup-refresh: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
