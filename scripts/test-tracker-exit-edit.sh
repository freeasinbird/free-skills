#!/usr/bin/env bash
# Offline validation matrix for skills/standup/tracker-exit-edit.sh.
# A gh shim serves issue and comment JSON from fixture files, applies writes
# to them, and logs every call, so each case pins the exit code, the result
# line, the stored text, and whether a write reached the forge. The shim can
# also swap in a fixture on a chosen call, to model a concurrent edit. The
# real tracker-refresh.sh reads every tracker.
#
# Usage: test-tracker-exit-edit.sh
#
# To run it under macOS /bin/bash 3.2, put a `bash` symlink to /bin/bash
# first on PATH:
#   d=$(mktemp -d) && ln -s /bin/bash "$d/bash" &&
#     PATH="$d:$PATH" ./scripts/test-tracker-exit-edit.sh
# Exit codes: 0 all passed, 1 a case failed.
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SUT="${TRACKER_EXIT_EDIT_SCRIPT:-$ROOT/skills/standup/tracker-exit-edit.sh}"
[ -x "$SUT" ] || { echo "not executable: $SUT" >&2; exit 1; }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
SHIMD="$TMP/shim" FIX="$TMP/fix"
mkdir -p "$SHIMD" "$FIX/issue" "$FIX/comment"
export FIX
pass=0 fail=0
REPO=github.invalid/acme/app
printf '#!/bin/sh\n' >"$SHIMD/sleep"
chmod +x "$SHIMD/sleep"

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $CASE: $1" >&2; }

run() {
  OUT="$TMP/out" ERR="$TMP/err"
  : >"$FIX/calls.log"
  rm -f "$FIX"/count.*
  PATH="$SHIMD:$PATH" bash "$SUT" "$@" >"$OUT" 2>"$ERR"
  RC=$?
}
want_rc() { [ "$RC" -eq "$1" ] && ok || bad "exit $RC, want $1; stderr: $(cat "$ERR")"; }
want_result() {
  [ "$(tail -n 1 "$OUT")" = "tracker-exit-edit.sh: RESULT $1" ] && ok \
    || bad "result '$(tail -n 1 "$OUT")', want '$1'; stderr: $(cat "$ERR")"
}
want_err() { case "$(cat "$ERR")" in *"$1"*) ok ;; *) bad "stderr lacks '$1': $(cat "$ERR")" ;; esac; }
writes() { grep -cE '^(issue edit|api .*-X PATCH)' "$FIX/calls.log"; }
want_writes() {
  [ "$(writes)" -eq "$1" ] && ok || bad "$(writes) write calls, want $1: $(cat "$FIX/calls.log")"
}
same() { cmp -s "$1" "$2" && ok || bad "$3:$(diff "$1" "$2" | sed 's/^/  /')"; }
want_body() { jq -j .body "$FIX/issue/acme~app~1.json" >"$TMP/now"; same "$1" "$TMP/now" "tracker body differs"; }
want_shown() { sed '$d' "$OUT" >"$TMP/shown"; cat >"$TMP/shown.want"; same "$TMP/shown.want" "$TMP/shown" "shown lines differ"; }

cat >"$SHIMD/gh" <<'GH'
#!/bin/sh
echo "$*" >>"$FIX/calls.log"
exit 1
GH
chmod +x "$SHIMD/gh"
CASE=validation
echo text >"$TMP/file.md"
FILES="--base $TMP/file.md --edited $TMP/file.md"
v() {
  desc="$1"; shift
  run "$@"
  [ "$RC" -eq 64 ] && ok || bad "$desc: exit $RC, want 64"
  [ -s "$FIX/calls.log" ] && bad "$desc: gh was called" || ok
  [ -s "$OUT" ] && bad "$desc: printed a result" || ok
}
v "no arguments"
v "missing issue" --repo "$REPO" $FILES
v "missing edited" --repo "$REPO" --issue 1 --base "$TMP/file.md"
v "missing base" --repo "$REPO" --issue 1 --edited "$TMP/file.md"
v "absent file" --repo "$REPO" --issue 1 --base "$TMP/file.md" --edited "$TMP/absent.md"
v "hostless repo" --repo acme/app --issue 1 $FILES
v "zero unit" --repo "$REPO" --issue 1 $FILES --unit 0
v "non-numeric comment" --repo "$REPO" --issue 1 $FILES --comment abc
v "empty unit value" --repo "$REPO" --issue 1 $FILES --unit ""
v "unknown option" --repo "$REPO" --issue 1 $FILES --force
run --repo "$REPO" --issue 1 $FILES
want_rc 4; want_result "lookup-failed attempt=none verify=none recheck=none"; want_writes 0

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: behavior cases require jq; validation only" >&2
  echo "test-tracker-exit-edit: $pass passed, $fail failed"
  [ "$fail" -eq 0 ]; exit
fi

cat >"$SHIMD/gh" <<'GH'
#!/usr/bin/env bash
set -u
echo "$*" >>"$FIX/calls.log"
sub="$1" verb="${2:-}" repo="" num="" path="" jqf="" file="" prev=""
for arg in "$@"; do
  case "$prev" in
    --repo) repo="$arg" ;; --jq) jqf="$arg" ;; --body-file) file="$arg" ;;
    -F) file="${arg#body=@}" ;;
  esac
  case "$arg" in [0-9]*) [ "$sub" = issue ] && [ -z "$num" ] && num="$arg" ;;
    repos/*) path="$arg" ;; esac
  prev="$arg"
done
if [ "$verb" = graphql ]; then
  echo '{"data":{"repository":{"issue":{"timelineItems":{"nodes":[{"actor":{"__typename":"User","login":"owner"},"closer":{"__typename":"PullRequest","merged":true,"repository":{"nameWithOwner":"acme/app"}}}]}}}}}' \
    | jq -r "$jqf"
  exit
fi
if [ "$sub" = issue ]; then
  r="${repo#*/}"
  fixture="$FIX/issue/$(printf '%s' "$r" | tr '/A-Z' '~a-z')~$num.json"
else
  fixture="$FIX/comment/${path##*/}.json"
fi
key="${jqf:-write}"
count="$FIX/count.$(printf '%s' "$key" | tr -c 'a-z' '_')"
n=$(( $(cat "$count" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$count"
if [ "$key" = "${SWAP_KEY:-}" ] && [ "$n" = "${SWAP_NTH:-}" ]; then
  cp "$FIX/swap.src" "$FIX/swap.dst"
fi
[ -f "$fixture" ] || exit 1
if [ -n "$file" ]; then
  [ ! -f "$FIX/fail-write" ] || { echo "HTTP 502" >&2; exit 1; }
  extra=""; [ ! -f "$FIX/write-adds-newline" ] || extra=$'\n'
  jq --rawfile b "$file" --arg x "$extra" '.body = $b + $x' "$fixture" >"$fixture.new" \
    && mv "$fixture.new" "$fixture"
  echo '{}'
  exit
fi
case "$sub $verb" in "issue view" | "api "*) ;; *) exit 1 ;; esac
exec jq -r "$jqf" "$fixture"
GH

issue() { # issue <N> <state> <reason> <body-file> [issues|pull]
  jq -n --arg s "$2" --arg r "$3" --rawfile b "$4" \
    --arg u "https://github.invalid/acme/app/${5:-issues}/$1" \
    '{state:$s, stateReason:(if $r == "" then null else $r end), body:$b, url:$u}' \
    >"$FIX/issue/acme~app~$1.json"
}
swap() { # swap <key> <nth> <source-json> <fixture-json>
  export SWAP_KEY="$1" SWAP_NTH="$2"
  cp "$3" "$FIX/swap.src"
  rm -f "$FIX/swap.dst"; ln -s "$4" "$FIX/swap.dst"
}
noswap() { unset SWAP_KEY SWAP_NTH; }
body() { printf '%s' "$(cat "$1")"; }
saved() { body "$1"; echo; }

cat >"$TMP/tracker.md" <<'MD'
**Fixture tracker.** One tracker for the Exit-edit matrix.

## Status

```mermaid
flowchart LR
    i8[["#8 Legacy client"]]
    i9[["#9 Export"]]
    x7["#7 Outside work"]
    i8 --> i9
    classDef startable stroke:#15803d,stroke-width:3px
```

- **Startable now:** all units merged.

## Units

### lane:api

- [x] #8

### lane:web

- [x] #9

## Exit

Closes when each item below is ticked:

- [x] Legacy route removed. Evidence: #8.
- [ ] Zero network calls at startup. Evidence: #9.
- [ ] A long outcome that runs on
  to a second line. Evidence: #9.

## Notes

- [ ] Not an Exit item.
MD
body "$TMP/tracker.md" >"$TMP/before.md"
saved "$TMP/tracker.md" >"$TMP/base.md"

printf '### Dependencies\n\nnone\n' >"$TMP/dep-none.md"
printf 'No field yet.\n' >"$TMP/dep-missing.md"
reset() {
  noswap; rm -f "$FIX/fail-write" "$FIX/write-adds-newline"
  issue 1 OPEN "" "$TMP/before.md"
  issue 8 CLOSED COMPLETED "$TMP/dep-none.md"
  issue 9 CLOSED COMPLETED "$TMP/dep-none.md"
  issue 205 OPEN "" "$TMP/dep-none.md"
  issue 210 OPEN "" "$TMP/dep-missing.md"
}
edit() { sed "$@" "$TMP/base.md" >"$TMP/edited.md"; }
sut() { run --repo "$REPO" --issue 1 --base "$TMP/base.md" --edited "$TMP/edited.md" "$@"; }

NL='\
'
file_edit() {
  edit -e "s/^\(    i8 --> i9\)\$/    i{NEW}[\"#{NEW} Remove legacy route\"]$NL\1$NL    i8 --> i{NEW}/" \
    -e "s/^- \[x\] #8\$/&$NL- [ ] #{NEW}/" \
    -e 's/^- \[x\] \(Legacy route removed.\) Evidence: #8\.$/- [ ] \1 Evidence: #8, then #{NEW}./' \
    -e 's/all units merged/every open unit is held/'
}
WRITTEN="written attempt=accepted verify=changed recheck=fresh"
REFUSED="refused attempt=none verify=none recheck=none"

reset
CASE="preview shows the filing's edit with its token and never writes"
file_edit; sut --preview
want_rc 0; want_result "previewed attempt=none verify=none recheck=none"; want_writes 0
want_body "$TMP/before.md"
want_shown <<'MD'
+     i{NEW}["#{NEW} Remove legacy route"]
+     i8 --> i{NEW}
- - **Startable now:** all units merged.
+ - **Startable now:** every open unit is held.
+ - [ ] #{NEW}
- - [x] Legacy route removed. Evidence: #8.
+ - [ ] Legacy route removed. Evidence: #8, then #{NEW}.
MD

CASE="a filing's edit is written with its number"
sut --unit 210
want_rc 0; want_result "$WRITTEN"; want_writes 1
sed 's/{NEW}/210/g' "$TMP/edited.md" >"$TMP/want.md"; body "$TMP/want.md" >"$TMP/want-body.md"
want_body "$TMP/want-body.md"

CASE="an unfilled token is never written"
reset; sut
want_rc 2; want_result "$REFUSED"; want_err "pass the filed number"; want_writes 0

CASE="a CRLF body keeps its line endings"
crlf() { awk '{ printf "%s%s", (NR > 1 ? "\r\n" : ""), $0 }' "$1"; }
crlf "$TMP/before.md" >"$TMP/crlf.md"
issue 1 OPEN "" "$TMP/crlf.md"
{ cat "$TMP/crlf.md"; echo; } >"$TMP/crlf-base.md"
run --repo "$REPO" --issue 1 --base "$TMP/crlf-base.md" --edited "$TMP/edited.md" --unit 210
want_rc 0; want_result "$WRITTEN"
crlf "$TMP/want-body.md" >"$TMP/want-crlf.md"
want_body "$TMP/want-crlf.md"

CASE="a tracker kept in a comment is written"
reset
issue 1 OPEN "" "$TMP/dep-none.md"
jq -n --rawfile b "$TMP/before.md" \
  '{issue_url:"https://api.github.invalid/repos/acme/app/issues/1", body:$b}' >"$FIX/comment/777.json"
sut --comment 777 --unit 210
want_rc 0; want_result "$WRITTEN"; want_writes 1; want_body "$TMP/dep-none.md"
jq -j .body "$FIX/comment/777.json" >"$TMP/now"
same "$TMP/want-body.md" "$TMP/now" "comment body differs"

CASE="an open issue is linked and joins the startable set"
reset
edit -e "s/^    i8 --> i9\$/&$NL    i205[\"#205 Remove legacy route\"]$NL    i8 ==> i205$NL    class i205 contract/" \
  -e "s/^    classDef startable.*/&$NL    class i205 startable/" \
  -e "s/^- \[x\] #8\$/&$NL- [ ] #205/" \
  -e 's/^- \[x\] \(Legacy route removed.\) Evidence: #8\.$/- [ ] \1 Evidence: #8, then #205./' \
  -e 's/all units merged/#205 (api, contract)/'
sut
want_rc 0; want_result "$WRITTEN"; body "$TMP/edited.md" >"$TMP/want-body.md"; want_body "$TMP/want-body.md"

CASE="an existing startable line gains the new unit"
sed 's/^    x7\[.*/&\
    class x7 startable/' "$TMP/before.md" >"$TMP/marked.md"; body "$TMP/marked.md" >"$TMP/marked-body.md"
issue 1 OPEN "" "$TMP/marked-body.md"; saved "$TMP/marked.md" >"$TMP/marked-base.md"
sed -e '/class i205 startable/d' -e 's/^    x7\[.*/&\
    class i205,x7 startable/' "$TMP/edited.md" >"$TMP/marked-edited.md"
run --repo "$REPO" --issue 1 --base "$TMP/marked-base.md" --edited "$TMP/marked-edited.md"
want_rc 0; want_result "$WRITTEN"

CASE="startable lines the refresh would change are written as drifted"
reset
edit -e "s/^    i8 --> i9\$/&$NL    i205[\"#205 Remove legacy route\"]/" -e "s/^- \[x\] #8\$/&$NL- [ ] #205/"
sut
want_rc 0; want_result "written attempt=accepted verify=changed recheck=drifted"
want_err "rerun: tracker-refresh.sh: OK changed"

exit_edit() { # exit_edit <case> <sed expression>
  CASE="$1"; reset; edit -e "$2"; sut
  want_rc 0; want_result "$WRITTEN"; body "$TMP/edited.md" >"$TMP/want-body.md"; want_body "$TMP/want-body.md"
}
exit_edit "evidence is corrected" 's/startup. Evidence: #9/startup. Evidence: #8/'
exit_edit "an item is reworded" 's/^- \[ \] Zero network calls at startup/- [ ] No calls at startup except telemetry/'
exit_edit "a stale box is unticked" 's/^- \[x\] Legacy route/- [ ] Legacy route/'

refused() { # refused <case> <stderr text> <sed arguments...>
  CASE="refused: $1"; shift
  want="$1"; shift
  reset; edit "$@"; sut
  want_rc 2; want_result "$REFUSED"; want_err "$want"; want_writes 0; want_body "$TMP/before.md"
}
refused "an edit that changes nothing" "changes nothing" -e ''
refused "ticking a box" "never ticks a box" -e 's/^- \[ \] Zero/- [x] Zero/'
refused "a second Exit item" "more than one Exit item" \
  -e 's/^- \[x\] Legacy/- [ ] Legacy/' -e 's/^- \[ \] Zero/- [ ] No/'
refused "an item that spans lines" "spans several lines" -e 's/A long outcome/An outcome/'
printf '%s\n' 's/^- \[x\] Legacy.*/- [ ] A wrapped outcome\' '#9 and more./' >"$TMP/hash.sed"
CASE="refused: an item whose next line starts with a number reference"
reset; sed -f "$TMP/hash.sed" "$TMP/before.md" >"$TMP/hash.md"; body "$TMP/hash.md" >"$TMP/hash-body.md"
issue 1 OPEN "" "$TMP/hash-body.md"; saved "$TMP/hash.md" >"$TMP/hash-base.md"
sed 's/A wrapped outcome/Another outcome/' "$TMP/hash-base.md" >"$TMP/hash-edited.md"
run --repo "$REPO" --issue 1 --base "$TMP/hash-base.md" --edited "$TMP/hash-edited.md"
want_rc 2; want_result "$REFUSED"; want_err "spans several lines"; want_writes 0
refused "rewording an item that stays ticked" "stay ticked" -e 's/Legacy route removed/All telemetry removed/'
refused "a new Exit item" "refused: " -e "s/^- \[x\] Legacy.*/&$NL- [ ] Another gate/"
refused "a removed Exit item" "may not make that change" -e '/^- \[ \] Zero/d'
refused "lines removed at the end" "removes line" -e '/^## Notes/,$d'
refused "a changed line elsewhere" "may not make that change" -e 's/Not an Exit item/Changed/'
refused "a ticked unit line" "may not make that change" -e 's/^- \[x\] #8$/- [ ] #8/'
refused "a unit swapped for another" "may not make that change" -e 's/^- \[x\] #8$/- [ ] #205/'
refused "startable lines with no new unit" "without adding a unit" -e 's/all units merged/#8/'
refused "a chart line with no new unit" "without adding a unit" -e "s/^    i8 --> i9\$/&$NL    i9 --> x7/"
refused "a control character" "control character" -e "s/startup\./startup$(printf '\r')./"

unit_refused() { # unit_refused <case> <stderr text> <units line> <chart lines>
  refused "$1" "$2" -e "s/^- \[x\] #8\$/&$NL$3/" -e "s/^    i8 --> i9\$/&$NL$4/"
}
NODE='    i205["#205 Remove route"]'
unit_refused "a unit added ticked" "may not make that change" '- [x] #205' "$NODE"
unit_refused "a unit already listed" "already listed" '- [ ] #9' '    i99["#9 Again"]'
unit_refused "two added units" "more than one unit" "- [ ] #205$NL- [ ] #210" "$NODE"
unit_refused "a unit with no node" "exactly one node line and has 0" '- [ ] #205' '    class i9 owner'
unit_refused "a unit with two nodes" "exactly one node line and has 2" '- [ ] #205' "$NODE$NL    j205[\"#205 Again\"]"
unit_refused "a double-bordered node" "double border" '- [ ] #205' '    i205[["#205 Remove route"]]'
unit_refused "a node for another issue" "isn't labeled #205" '- [ ] #205' '    i205["#9 Export"]'
unit_refused "a reused node ID" "already in the chart" '- [ ] #205' '    x7["#205 Remove route"]'
unit_refused "a node ID the refresh misreads" "can misread" '- [ ] #205' '    x--i8["#205 Remove route"]'
unit_refused "a node ID Mermaid reserves" "can misread" '- [ ] #205' '    end["#205 Remove route"]'
unit_refused "the tracker as its own unit" "tracker's own issue" '- [ ] #1' '    i1["#1 Tracker"]'
unit_refused "a startable class on another node" "more than adding i205" '- [ ] #205' "$NODE$NL    class i205,x7 startable"
refused "a unit added to an item that stays ticked" "while the edit adds a unit" \
  -e "s/^- \[x\] #8\$/&$NL- [ ] #205/" -e "s/^    i8 --> i9\$/&$NL$NODE/" -e 's/Evidence: #8\./Evidence: #205./'
unit_refused "a class on another node" "not only i205" '- [ ] #205' "$NODE$NL    class i205,x7 owner"
unit_refused "an edge between other nodes" "doesn't join i205" '- [ ] #205' "$NODE$NL    i9 --> x7"
unit_refused "an edge to an unknown node" "doesn't join i205" '- [ ] #205' "$NODE$NL    i205 --> i404"
unit_refused "free text in the chart" "may not make that change" '- [ ] #205' "$NODE$NL    click i205 \"x\""

CASE="refused: names that only look like nodes"
reset
sed 's/^flowchart LR$/flowchart LR; i205["Outside"]/; s/^    i8 --> i9$/    i8 -->|needs auth| i9/' "$TMP/before.md" >"$TMP/odd.md"
body "$TMP/odd.md" >"$TMP/odd-body.md"; saved "$TMP/odd.md" >"$TMP/odd-base.md"
issue 1 OPEN "" "$TMP/odd-body.md"
odd() { # odd <stderr text> <chart lines>
  sed -e "s/^- \[x\] #8\$/&$NL- [ ] #205/" -e "s/^    x7\[.*/&$NL$2/" "$TMP/odd-base.md" >"$TMP/odd-edited.md"
  run --repo "$REPO" --issue 1 --base "$TMP/odd-base.md" --edited "$TMP/odd-edited.md"
  want_rc 2; want_result "$REFUSED"; want_err "$1"; want_writes 0
}
odd "already in the chart" "$NODE"
odd "doesn't join n205" "    n205[\"#205 Remove route\"]$NL    n205 --> auth"

CASE="refused: a unit that is a pull request"
reset; issue 205 OPEN "" "$TMP/dep-none.md" pull
edit -e "s/^- \[x\] #8\$/&$NL- [ ] #205/" -e "s/^    i8 --> i9\$/&$NL$NODE/"
sut --preview
want_rc 2; want_result "$REFUSED"; want_err "isn't an open issue"; want_writes 0

CASE="refused: a closed unit"
reset; issue 205 CLOSED COMPLETED "$TMP/dep-none.md"
sut
want_rc 2; want_err "isn't an open issue"; want_writes 0; want_body "$TMP/before.md"

CASE="a unit that can't be read is a failed lookup"
reset; rm "$FIX/issue/acme~app~205.json"
sut
want_rc 4; want_result "lookup-failed attempt=none verify=none recheck=none"; want_writes 0

CASE="refused: --unit with no token"
reset; sut --unit 210
want_rc 2; want_err "holds no {NEW}"; want_writes 0

CASE="refused: a token with no Units line"
reset; edit -e 's/startup. Evidence: #9/&, then #{NEW}/'; sut --unit 210
want_rc 2; want_err "no \`- [ ] #{NEW}\` line"; want_writes 0

CASE="refused: a closed tracker"
reset; issue 1 CLOSED COMPLETED "$TMP/before.md"
edit -e 's/Zero network/No network/'; sut
want_rc 2; want_result "$REFUSED"; want_err "is closed"; want_writes 0

changed="changed-since-shown attempt=none verify=none recheck=none"
reset; sed 's/Not an Exit item/Owner note/' "$TMP/before.md" >"$TMP/other.md"
issue 1 OPEN "" "$TMP/other.md"; cp "$FIX/issue/acme~app~1.json" "$TMP/other.json"
CASE="a tracker changed before the first read isn't written"
sut
want_rc 3; want_result "$changed"; want_writes 0; want_body "$TMP/other.md"
sut --preview
want_rc 3; want_result "$changed"

CASE="a tracker changed before the write isn't written"
reset; swap .body 2 "$TMP/other.json" "$FIX/issue/acme~app~1.json"
sut
want_rc 3; want_result "$changed"; want_writes 0; want_body "$TMP/other.md"

CASE="a failed write is reported"
reset; touch "$FIX/fail-write"; sut
want_rc 5; want_result "write-failed attempt=failed verify=failed recheck=fresh"; want_body "$TMP/before.md"

CASE="stored text that differs is unverified"
reset; touch "$FIX/write-adds-newline"; sut
want_rc 5; want_result "unverified attempt=accepted verify=unknown recheck=fresh"

CASE="a refresh that fails after the write is unverified"
reset
printf '#!/bin/sh\n[ ! -f "%s" ] || { echo "tracker-refresh.sh: STOP late" >&2; exit 2; }\n: >"%s"\necho "tracker-refresh.sh: OK unchanged" >&2\n' \
  "$TMP/ran" "$TMP/ran" >"$TMP/stub-late"
TRACKER_REFRESH_SCRIPT="$TMP/stub-late" sut
want_rc 5; want_result "unverified attempt=accepted verify=changed recheck=unverifiable"
want_err "rerun: tracker-refresh.sh: STOP late"

echo "test-tracker-exit-edit: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
