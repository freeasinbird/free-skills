#!/usr/bin/env bash
# Regression matrix for plan-and-handle's wait-for-handoff.sh. Offline and
# deterministic: a PATH shim replaces gh, serving canned JSON per endpoint
# through the caller's own --jq filter (so a wrong field name fails a test
# rather than silently matching nothing). A "keeps waiting" case ends in the
# WAITING line, since every run uses --interval 0 and a round limit.
#
# Set WAIT_FOR_HANDOFF_SCRIPT to test a different copy of the script, and
# WAIT_FOR_HANDOFF_BASH to run it under another bash (such as /bin/bash).
set -u

SCRIPT="${WAIT_FOR_HANDOFF_SCRIPT:-$(cd "$(dirname "$0")/.." && pwd)/skills/plan-and-handle/wait-for-handoff.sh}"
RUN_BASH="${WAIT_FOR_HANDOFF_BASH:-bash}"
[ -f "$SCRIPT" ] || { echo "not found: $SCRIPT" >&2; exit 1; }
[ -x "$SCRIPT" ] || { echo "not executable: $SCRIPT" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "jq not found: the gh shim needs it" >&2; exit 1; }

TMP=$(mktemp -d) || { echo "mktemp failed" >&2; exit 1; }
trap 'rm -rf -- "${TMP:?}"' EXIT
cd "$TMP" || exit 1
SHIMD="$TMP/shim"
mkdir -p "$SHIMD"

pass=0; fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*" >&2; }

OID1=1111111111111111111111111111111111111111
OID2=2222222222222222222222222222222222222222

# The shim serves $FIX/<key>.json through the caller's filter. A <key>.err
# file goes to stderr, <key>.rc sets the exit code, and <key>.failed serves
# what a failed gh prints: an HTTP error's JSON body on stdout from gh api,
# which ignores the filter then, and nothing from gh pr. Each call is appended
# to calls.log.
cat > "$SHIMD/gh" <<'SHIM'
#!/usr/bin/env bash
set -u
echo "$*" >> "$FIX/calls.log"
[ -z "${GH_DEBUG-unset}" ] || echo "gh ran with GH_DEBUG=${GH_DEBUG-unset}" >> "$FIX/env.log"
case "${GODEBUG:-}" in *http2debug*) echo "gh ran with GODEBUG=$GODEBUG" >> "$FIX/env.log" ;; esac
filter="" path="" head="" state="" want_jq=""
for a in "$@"; do
  if [ -n "$want_jq" ]; then filter="$a"; want_jq=""; continue; fi
  case "$a" in
    --jq) want_jq=1 ;;
    head=*) head="${a#head=}" ;;
    state=*) state="${a#state=}" ;;
    repos/*) path="$a" ;;
  esac
done
case "$1:$path" in
  api:repos/owner/name/pulls)
    # Without it, gh api sends the -f fields as a POST that opens a PR.
    case "$*" in *"-X GET"*) ;; *) echo "shim: the pulls read must be a GET" >&2; exit 1 ;; esac
    [ "$state" = open ] || { echo "shim: expected state=open" >&2; exit 1; }
    case "$head" in owner:*) ;; *) echo "shim: head needs the owner" >&2; exit 1 ;; esac
    key="prs-$(printf '%s' "${head#owner:}" | tr '/' '_')" ;;
  api:repos/owner/name/branches/*) key="branch-${path##*/}" ;;
  api:repos/owner/name/issues/*) key="issue-${path##*/}" ;;
  "api:repos/owner/name/rules/branches/"*"?per_page=100")
    case "$*" in *--paginate*) ;; *) echo "shim: rules need --paginate" >&2; exit 1 ;; esac
    key="rules-${path##*/}"; key="${key%%\?*}" ;;
  pr:*)
    case "$*" in
      "pr checks "*" --repo owner/name --required --json name,bucket --jq "*) key="checks-$3" ;;
      *) echo "shim: unexpected pr call: $*" | tee -a "$FIX/unexpected.log" >&2; exit 1 ;;
    esac ;;
  *) echo "shim: unexpected call: $*" | tee -a "$FIX/unexpected.log" >&2; exit 1 ;;
esac
rc=0
[ ! -f "$FIX/$key.rc" ] || rc=$(cat "$FIX/$key.rc")
[ ! -f "$FIX/$key.err" ] || cat "$FIX/$key.err" >&2
if [ -f "$FIX/$key.json" ]; then
  if [ -f "$FIX/$key.failed" ]; then
    [ "$1" != api ] || printf '{"message":"error body","status":"500"}'
    exit "$rc"
  fi
  jq -r "$filter" "$FIX/$key.json" || exit 1
else
  echo "shim: no fixture $key" >&2
  exit 1
fi
exit "$rc"
SHIM
chmod +x "$SHIMD/gh"

marker() { printf '<!-- plan-and-handle-handoff:v2 head=%s at=2026-11-29T14:02:00Z -->' "$1"; }
pr_row() { # pr_row <number> <branch> [draft] [head] [head-repo] [body, else a marker for OID1]
  jq -nc --argjson n "$1" --arg b "$2" --argjson d "${3:-false}" --arg h "${4:-$OID1}" \
    --arg r "${5:-owner/name}" --arg body "${6-$(marker $OID1)}" \
    '{number: $n, draft: $d, body: $body, head: {sha: $h, ref: $b, repo: {full_name: $r}}, base: {ref: "rel/1", repo: {full_name: "owner/name"}}}'
}
set_body() { # set_body <body>: PR #10 of feat/a, with this body
  set_prs feat/a "$(pr_row 10 feat/a false $OID1 owner/name "$1")"
}
set_prs() { # set_prs <branch> [row...]
  local key; key="prs-$(printf '%s' "$1" | tr '/' '_')"; shift
  { [ $# -eq 0 ] || printf '%s\n' "$@"; } | jq -sc . > "$FIX/$key.json"
}
failed() { # failed <key> <stderr text>: the read fails, as gh prints it
  : > "$FIX/$1.failed"; printf '%s\n' "$2" > "$FIX/$1.err"; echo 1 > "$FIX/$1.rc"
}
# A new fixture directory, so no case clears another's files. In it, branch
# feat/a is handed off: an open PR #10, its checks green, the marker in its
# body.
case_n=0
fresh() {
  case_n=$((case_n + 1))
  FIX="$TMP/fix-$case_n"
  export FIX
  mkdir "$FIX" || exit 1
  set_prs feat/a "$(pr_row 10 feat/a)"
  echo '[{"name":"check","bucket":"pass"},{"name":"build (mac)","bucket":"pass"}]' > "$FIX/checks-10.json"
  require check
}
# The base branch's required checks: branch protection, then a ruleset.
require() { # require <protection names, one per line> [ruleset names]
  jq -nc --arg c "$1" '{protection: {required_status_checks: {contexts: ($c | split("\n"))}}}' > "$FIX/branch-rel%2F1.json"
  jq -nc --arg c "${2:-}" '[{type: "pull_request", parameters: {}}, {type: "required_status_checks", parameters: {required_status_checks: ($c | split("\n") | map({context: .}))}}]' > "$FIX/rules-rel%2F1.json"
}
w() { # w <args...>: run the script; sets OUT, RC, and $TMP/err
  OUT=$(PATH="$SHIMD:$PATH" "$RUN_BASH" "$SCRIPT" --repo owner/name --interval 0 "$@" 2>"$TMP/err")
  RC=$?
}
expect() { # expect <rc> <stdout> <desc>
  if [ "$RC" -eq "$1" ] && [ "$OUT" = "$2" ]; then ok; else bad "$3: got rc=$RC out=[$OUT] err=[$(head -c 400 "$TMP/err")]"; fi
}
expect_err() { # expect_err <fixed string> <desc>
  if grep -qF -- "$1" "$TMP/err"; then ok; else bad "$2: stderr was [$(head -c 400 "$TMP/err")]"; fi
}
expect_quiet() { # expect_quiet <desc>
  if [ ! -s "$TMP/err" ]; then ok; else bad "$1: stderr was [$(head -c 400 "$TMP/err")]"; fi
}

# --- handoff signal ----------------------------------------------------------

fresh
w --branch feat/a --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "a handed-off PR"
expect_quiet "a handed-off PR prints nothing on stderr"

fresh; fresh; echo '[{"name":"check","bucket":"fail"},{"name":"b","bucket":"skipping"},{"name":"c","bucket":"cancel"}]' > "$FIX/checks-10.json"
w --branch feat/a --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "concluded checks count, whatever they concluded"

fresh; set_prs feat/a
w --branch feat/a --max-rounds 3
expect 3 "WAITING 3" "no PR yet keeps waiting"
[ "$(grep -c pulls "$FIX/calls.log")" -eq 3 ] && ok || bad "each round reads the branch once"
expect_quiet "no PR yet isn't a failed read"

waits() { # waits <body> <desc>
  fresh; set_body "$1"
  w --branch feat/a --max-rounds 2
  expect 3 "WAITING 2" "$2 keeps waiting"
  expect_quiet "$2 isn't a failed read"
}
waits "" "a green PR with an empty body"
waits "Handed off for review." "a green PR with no marker"
waits "$(marker $OID2)" "a marker for an older head"
waits "$(marker "${OID1}1")" "a marker whose SHA only starts with the head"
waits "$(marker "${OID1%?}")" "a marker with part of the head's SHA"
waits "<!-- plan-and-handle-handoff:v1 head=$OID1 -->" "a v1 marker"
waits "<!-- plan-and-handle-handoff:v1 head=$OID1 at=2026-11-29T14:02:00Z -->" "a v1 marker with a time"
waits "plan-and-handle-handoff:v2 head=$OID1 at=2026-11-29T14:02:00Z" "the marker's text outside its comment form"
waits "<!-- plan-and-handle-handoff:v2 head=$OID1 at=2026-11-29T14:02:00Z" "a marker that isn't closed"
waits "plan-and-handle-handoff:v2 head=$OID1 at=2026-11-29T14:02:00Z -->" "a marker that isn't opened"
waits "<!-- plan-and-handle-handoff:v2 head=$OID1 not final -->" "a marker with other text after the SHA"
waits "<!-- plan-and-handle-handoff:v2 head=$OID1 at=<UTC time> -->" "a marker with an unfilled time"
waits "<!-- plan-and-handle-handoff:v2 head=<head SHA> at=<UTC time> -->" "an unfilled marker"
waits "<!-- plan-and-handle-handoff:v2 head=$OID2 at=x --><!-- head=$OID1 -->" "the head's SHA in another comment"

fresh; set_prs feat/a "$(pr_row 10 feat/a | jq -c '.body = null')"
w --branch feat/a --max-rounds 2
expect 3 "WAITING 2" "a null body keeps waiting"
expect_quiet "a null body isn't a failed read"

hands_off() { # hands_off <body> <desc>
  fresh; set_body "$1"
  w --branch feat/a --max-rounds 1
  expect 0 "HANDED_OFF feat/a 10" "$2"
}
hands_off "<!-- plan-and-handle-handoff:v2 head=$OID1 -->" "a marker with no time"
hands_off "<!-- plan-and-handle-handoff:v2 head=$OID1 at= -->" "a marker with an empty time"
hands_off "<!-- plan-and-handle-handoff:v2 head=$OID1 at=2026-11-29 14:02:00.5+00:00 -->" "a marker with its time in another form"
hands_off "$(printf '## Why\r\n\r\nBecause.\r\n\r\n%s\r\n' "$(marker $OID1)")" "a marker in a body with CRLF and other text"
hands_off "$(marker $OID2)
$(marker $OID1)" "a marker for the head after one for an older head"

fresh; set_prs feat/a "$(pr_row 10 feat/a true)"
w --branch feat/a --max-rounds 2
expect 3 "WAITING 2" "a draft PR keeps waiting"

fresh; set_prs feat/a "$(pr_row 10 feat/a false $OID1 owner/fork)"
w --branch feat/a --max-rounds 2
expect 3 "WAITING 2" "a fork's PR from the same branch name keeps waiting"

fresh; set_prs feat/a "$(pr_row 10 feat/ab)"
w --branch feat/a --max-rounds 2
expect 3 "WAITING 2" "a row for another branch keeps waiting"

fresh; set_prs feat/a "$(pr_row 11 feat/a true)" "$(pr_row 10 feat/a)"
w --branch feat/a --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "a branch's second PR can carry the handoff"
fresh; set_prs feat/a "$(pr_row 11 feat/a false $OID1 owner/name "No marker.")" "$(pr_row 10 feat/a)"
w --branch feat/a --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "only the second PR carries the marker"

for rc in 0 8; do
  fresh; echo '[{"name":"check","bucket":"pass"},{"name":"b","bucket":"pending"}]' > "$FIX/checks-10.json"; echo "$rc" > "$FIX/checks-10.rc"
  w --branch feat/a --max-rounds 2
  expect 3 "WAITING 2" "a pending required check keeps waiting (gh exit $rc)"
  expect_quiet "a pending required check isn't a failed read (gh exit $rc)"
done

for reply in "no checks reported on the 'feat/a' branch" "no required checks reported on the 'feat/a' branch"; do
  fresh; failed checks-10 "$reply"; require ""
  w --branch feat/a --max-rounds 1
  expect 0 "HANDED_OFF feat/a 10" "none required, none pending: $reply"
  fresh; failed checks-10 "$reply"
  w --branch feat/a --max-rounds 1
  expect 3 "WAITING 1" "a required check not reported yet keeps waiting: $reply"
done

# gh lists only the checks already reported, so a required job that waits for
# others is missing from its list, not pending in it.
fresh; require "check
markdown-required"
w --branch feat/a --max-rounds 2
expect 3 "WAITING 2" "a required check missing from the reported ones keeps waiting"
expect_quiet "a missing required check isn't a failed read"
fresh; require "" "check
markdown-required"
w --branch feat/a --max-rounds 1
expect 3 "WAITING 1" "a ruleset's missing check keeps waiting"
fresh; require "" "build (mac)"
w --branch feat/a --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "a ruleset's reported check, with spaces in its name"
fresh; require "chec"
w --branch feat/a --max-rounds 1
expect 3 "WAITING 1" "part of a reported name doesn't match"
fresh; require "check*"
w --branch feat/a --max-rounds 1
expect 3 "WAITING 1" "a name is matched literally, not as a pattern"
# bash 3.2 backs a here-string with a temp file, so a full disk can lose the
# list. A file-size limit stands in for the full disk.
fresh; require "check
$(i=0; while [ $i -lt 200 ]; do i=$((i + 1)); echo "required-context-$i"; done)"
OUT=$(trap '' XFSZ; ulimit -f 4; PATH="$SHIMD:$PATH" "$RUN_BASH" "$SCRIPT" --repo owner/name --interval 0 --branch feat/a --max-rounds 1 2>/dev/null)
RC=$?
expect 3 "WAITING 1" "a required-check list that can't be buffered keeps waiting"

fresh; echo '{"name":"rel/1","protected":false}' > "$FIX/branch-rel%2F1.json"; echo '[]' > "$FIX/rules-rel%2F1.json"
w --branch feat/a --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "a base that protects nothing"
for reply in "gh: Not Found (HTTP 404)" "gh: Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)"; do
  fresh; failed "rules-rel%2F1" "$reply"
  w --branch feat/a --max-rounds 1
  expect 0 "HANDED_OFF feat/a 10" "a host without rulesets: $reply"
done
for key in "branch-rel%2F1" "rules-rel%2F1"; do
  fresh; failed "$key" "gh: Server Error (HTTP 500)"
  w --branch feat/a --max-rounds 1
  expect 3 "WAITING 1" "a failed $key read keeps waiting"
  expect_err "READ_FAILED feat/a checks: gh: Server Error (HTTP 500)" "a failed $key read is reported"
done

# The signal is defined in the script's header and in SKILL.md, in the same
# words. A copied-out script has no SKILL.md beside it, so nothing to compare.
SKILL="${SCRIPT%/*}/SKILL.md"
if [ -f "$SKILL" ]; then
  signal() { # signal <file>: the definition on one line, markup removed
    sed 's/^#//; s/`//g' "$1" | tr '\n' ' ' | tr -s ' ' \
      | grep -oE 'A branch is handed off when all of these hold:.*forged one does is free a slot early\.' || echo "no definition in $1"
  }
  [ "$(signal "$SCRIPT")" = "$(signal "$SKILL")" ] && ok || bad "the script's header and SKILL.md define the handoff signal differently"
fi

# --- several branches --------------------------------------------------------

fresh; set_prs feat/b
w --branch feat/b --branch feat/a --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "a later branch's handoff is found"

fresh; set_prs feat/b "$(pr_row 20 feat/b)"
cp "$FIX/checks-10.json" "$FIX/checks-20.json"
w --branch feat/b --branch feat/a --max-rounds 1
expect 0 "HANDED_OFF feat/b 20" "two handed off: one line, the first branch"

# --- thread state ------------------------------------------------------------

# The command reads $FIX/state-<id>: one line per call, the last repeating.
STATE='f="$FIX/state-$1"; n=$(cat "$f.n" 2>/dev/null || echo 0); n=$((n + 1)); echo "$n" > "$f.n"; t=$(wc -l < "$f"); [ "$n" -le "$t" ] || n=$((t)); sed -n "${n}p" "$f"'

fresh; set_prs feat/a; echo "stopped run:1" > "$FIX/state-t1"
w --branch feat/a --thread feat/a=t1 --thread-state "$STATE" --max-rounds 2
expect 0 "STOPPED feat/a run:1" "a stopped thread with no PR"

fresh; echo "stopped run:1" > "$FIX/state-t1"
w --branch feat/a --thread feat/a=t1 --thread-state "$STATE" --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "a thread that handed off and stopped reports the handoff"

fresh; set_body "No marker."; echo running > "$FIX/state-t1"
w --branch feat/a --thread feat/a=t1 --thread-state "$STATE" --max-rounds 2
expect 3 "WAITING 2" "a green PR with a running thread keeps waiting"

fresh; set_prs feat/a; printf 'running\nstopped run:1\n' > "$FIX/state-t1"
w --branch feat/a --thread feat/a=t1 --thread-state "$STATE" --max-rounds 3
expect 0 "STOPPED feat/a run:1" "a thread that stops in a later round"

fresh; set_prs feat/a; echo "stopped run:1" > "$FIX/state-t1"
w --branch feat/a --thread feat/a=t1 --thread-state "$STATE" --seen feat/a=run:1 --max-rounds 2
expect 3 "WAITING 2" "a stop passed with --seen keeps waiting"
expect_quiet "a stop passed with --seen is reported nowhere"

fresh; set_prs feat/a; printf 'stopped run:1\nrunning\nstopped run:2\n' > "$FIX/state-t1"
w --branch feat/a --thread feat/a=t1 --thread-state "$STATE" --seen feat/a=run:1 --max-rounds 4
expect 0 "STOPPED feat/a run:2" "a new stop after a seen one"

fresh; set_prs feat/a; echo 'stopped run:mcp%3A1:a=b' > "$FIX/state-mcp:x%3A=y"
w --branch feat/a --thread 'feat/a=mcp:x%3A=y' --thread-state "$STATE" --max-rounds 1
expect 0 "STOPPED feat/a run:mcp%3A1:a=b" "an id and a token with :, %, and = pass through"
w --branch feat/a --thread 'feat/a=mcp:x%3A=y' --thread-state "$STATE" --seen 'feat/a=run:mcp%3A1:a=b' --max-rounds 1
expect 3 "WAITING 1" "such a token matches --seen"

fresh; set_prs feat/a; set_prs feat/b; echo running > "$FIX/state-t1"; echo "stopped r" > "$FIX/state-t2"
w --branch feat/a --branch feat/b --thread feat/b=t2 --thread feat/a=t1 --thread-state "$STATE" --max-rounds 1
expect 0 "STOPPED feat/b r" "each branch keeps its own thread"
w --branch feat/a --branch feat/b --thread feat/b=t2 --thread feat/a=t1 --thread-state "$STATE" --seen feat/a=r --max-rounds 1
expect 0 "STOPPED feat/b r" "a --seen token covers its own branch only"
w --branch feat/a --branch feat/b --thread feat/a=t1 --thread-state "$STATE" --max-rounds 1
expect 3 "WAITING 1" "a branch without a thread is watched on the forge only"

for line in "unknown paused" "stopped" "stopped " "stopped two words" "Running" "stoppedrun"; do
  fresh; set_prs feat/a; echo "$line" > "$FIX/state-t1"
  w --branch feat/a --thread feat/a=t1 --thread-state "$STATE" --max-rounds 1
  expect 3 "WAITING 1" "an unknown thread-state line keeps waiting: [$line]"
  expect_err "UNKNOWN_STATE feat/a $line" "an unknown thread-state line is reported: [$line]"
done
w --branch feat/a --thread feat/a=t1 --thread-state 'printf ""' --max-rounds 1
expect 3 "WAITING 1" "an empty thread state keeps waiting"
expect_err "UNKNOWN_STATE feat/a" "an empty thread state is reported"
w --branch feat/a --thread feat/a=t1 --thread-state 'printf "running\nstopped x\n"' --max-rounds 1
expect 3 "WAITING 1" "only the thread state's first line counts"
expect_quiet "a later line of the thread state isn't an unknown state"
w --branch feat/a --thread feat/a=t1 --thread-state 'printf "stopped r\nnoise\n"' --max-rounds 1
expect 0 "STOPPED feat/a r" "a stop followed by another line"
w --branch feat/a --thread feat/a=t1 --thread-state 'echo "stopped x"; echo "no such thread" >&2; exit 1' --max-rounds 1
expect 3 "WAITING 1" "a failed thread-state command keeps waiting, whatever it printed"
expect_err "READ_FAILED feat/a thread-state: no such thread" "a failed thread-state command is reported"

fresh; set_prs feat/a
w --branch feat/a --thread feat/a=t1 --thread-state 'printf "stopped a\001b\n"' --max-rounds 1
expect 3 "WAITING 1" "a token with a control character keeps waiting"
OUT=$(env BASHOPTS=xpg_echo PATH="$SHIMD:$PATH" "$RUN_BASH" "$SCRIPT" --repo owner/name --branch feat/a \
  --thread feat/a=t1 --thread-state 'printf "%s\n" "stopped a\\nb"' --max-rounds 1 2>"$TMP/err"); RC=$?
expect 0 'STOPPED feat/a a\nb' "a backslash in a token stays one line"

# --- watched issues ----------------------------------------------------------

issue() { # issue <number> <state>: the forge's answer for that issue
  jq -nc --argjson n "$1" --arg s "$2" '{number: $n, state: $s, state_reason: null}' > "$FIX/issue-$1.json"
}

fresh; issue 17 closed
w --issue 17 --max-rounds 1
expect 0 "CLOSED 17" "a closed issue, watched with no branch"
expect_quiet "a closed issue prints nothing on stderr"
case "$(cat "$FIX/calls.log")" in
  "api repos/owner/name/issues/17 --jq "*) [ "$(wc -l < "$FIX/calls.log")" -eq 1 ] && ok || bad "a watch with no branch reads only the issue: $(cat "$FIX/calls.log")" ;;
  *) bad "a watch with no branch reads only the issue: $(cat "$FIX/calls.log")" ;;
esac

fresh; issue 17 open
w --issue 17 --max-rounds 3
expect 3 "WAITING 3" "an open issue keeps waiting"
[ "$(grep -c issues/17 "$FIX/calls.log")" -eq 3 ] && ok || bad "each round reads the issue once"
expect_quiet "an open issue isn't a failed read"

fresh; jq -nc '{number: 17, state: "closed", pull_request: {merged_at: null}}' > "$FIX/issue-17.json"
w --issue 17 --max-rounds 1
expect 0 "CLOSED 17" "a closed pull request's number"

fresh; issue 17 closed
w --branch feat/a --issue 17 --max-rounds 1
expect 0 "HANDED_OFF feat/a 10" "a handoff is reported before a closed issue"

fresh; set_prs feat/a; issue 17 closed
w --branch feat/a --issue 17 --max-rounds 1
expect 0 "CLOSED 17" "a closed issue beside a branch that hasn't handed off"

fresh; set_prs feat/a; issue 17 open; echo "stopped r1" > "$FIX/state-t1"
w --branch feat/a --issue 17 --thread feat/a=t1 --thread-state "$STATE" --max-rounds 1
expect 0 "STOPPED feat/a r1" "a stopped thread beside an open issue"

fresh; issue 17 open; issue 18 closed; issue 19 closed
w --issue 17 --issue 18 --issue 19 --max-rounds 1
expect 0 "CLOSED 18" "the first closed issue, in the order given"

# A state with a trailing newline would read as closed if the shell compared
# it, since command substitution strips that newline.
for state in merged CLOSED "" null $'closed\n' $'open\n' " closed"; do
  fresh; issue 17 "$state"
  w --issue 17 --max-rounds 1
  expect 3 "WAITING 1" "an unexpected issue state keeps waiting: [$state]"
  expect_err "READ_FAILED #17 issue: unexpected issue state" "an unexpected issue state is reported: [$state]"
done

# An answer for another issue, such as one a redirect serves, is never a close.
for answer in '{"number": 18, "state": "closed"}' '{"state": "closed"}' \
  '{"number": "17", "state": "closed"}' '{"number": 170, "state": "closed"}'; do
  fresh; echo "$answer" > "$FIX/issue-17.json"
  w --issue 17 --max-rounds 1
  expect 3 "WAITING 1" "an answer for another issue keeps waiting: $answer"
  expect_err "READ_FAILED #17 issue: the answer names another issue" "an answer for another issue is reported: $answer"
done

fresh; echo '{"message":"Not Found","status":"404"}' > "$FIX/issue-17.json"
w --issue 17 --max-rounds 1
expect 3 "WAITING 1" "an error body served as a success keeps waiting"
expect_err "READ_FAILED #17 issue: unexpected issue state" "an error body served as a success is reported"

fresh; issue 17 closed; failed issue-17 "HTTP 502: Bad Gateway"; issue 18 closed
w --issue 17 --max-rounds 2
expect 3 "WAITING 2" "a failed issue read keeps waiting"
expect_err "READ_FAILED #17 issue: HTTP 502: Bad Gateway" "a failed issue read is reported"
w --issue 17 --issue 18 --max-rounds 1
expect 0 "CLOSED 18" "a failed issue read doesn't hide another closed issue"

fresh; set_prs feat/a; failed prs-feat_a down; issue 17 closed
w --branch feat/a --issue 17 --max-rounds 1
expect 0 "CLOSED 17" "a failed branch read doesn't hide a closed issue"

# --- rounds ------------------------------------------------------------------

# A sleep shim records each pause, so the defaults run without waiting.
mkdir "$TMP/nosleep"
printf '#!/bin/sh\necho "$1" >> "$FIX/sleep.log"\n' > "$TMP/nosleep/sleep"
chmod +x "$TMP/nosleep/sleep"
pauses() { # pauses <args...>: run with the sleep shim; sets OUT and RC
  OUT=$(PATH="$TMP/nosleep:$SHIMD:$PATH" "$RUN_BASH" "$SCRIPT" --repo owner/name --branch feat/a "$@" 2>"$TMP/err"); RC=$?
}
fresh; set_prs feat/a
pauses
expect 3 "WAITING 14" "the default round limit"
[ "$(sort "$FIX/sleep.log" | uniq -c | tr -s ' ')" = " 13 120" ] && ok || bad "the default pauses: $(sort "$FIX/sleep.log" | uniq -c)"
fresh; set_prs feat/a
pauses --interval 7 --max-rounds 3
expect 3 "WAITING 3" "a chosen round limit"
[ "$(tr '\n' ' ' < "$FIX/sleep.log")" = "7 7 " ] && ok || bad "the chosen pauses: $(tr '\n' ' ' < "$FIX/sleep.log")"

# --- failed reads ------------------------------------------------------------

for pair in prs-feat_a:pr checks-10:checks; do
  key="${pair%%:*}"; what="${pair#*:}"
  fresh; failed "$key" "HTTP 502: Bad Gateway"
  w --branch feat/a --max-rounds 2
  expect 3 "WAITING 2" "a failed $what read keeps waiting"
  expect_err "READ_FAILED feat/a $what: HTTP 502: Bad Gateway" "a failed $what read is reported"
done
# A page that arrived before the failure decides nothing.
fresh; echo 1 > "$FIX/prs-feat_a.rc"; echo "HTTP 502" > "$FIX/prs-feat_a.err"
w --branch feat/a --max-rounds 1
expect 3 "WAITING 1" "a partial prs-feat_a read keeps waiting"

fresh; echo '{"message":"odd"}' > "$FIX/checks-10.json"
w --branch feat/a --max-rounds 1
expect 3 "WAITING 1" "a checks reply that isn't a list keeps waiting"
expect_err "READ_FAILED feat/a checks" "a checks reply that isn't a list is reported"

fresh; set_prs feat/a "$(pr_row 10 feat/a false not-a-sha)"
w --branch feat/a --max-rounds 1
expect 3 "WAITING 1" "a malformed head keeps waiting"
expect_err "READ_FAILED feat/a pr: unexpected pull request row" "a malformed head is reported"

fresh; set_prs feat/a "$(pr_row '"x"' feat/a)"
w --branch feat/a --max-rounds 1
expect 3 "WAITING 1" "a malformed number keeps waiting"
expect_err "READ_FAILED feat/a pr: unexpected pull request row" "a malformed number is reported"

fresh; failed prs-feat_a down; echo "stopped r1" > "$FIX/state-t1"
w --branch feat/a --thread feat/a=t1 --thread-state "$STATE" --max-rounds 1
expect 0 "STOPPED feat/a r1" "a failed forge read doesn't hide a stopped thread"

fresh; failed prs-feat_a ""
{ printf 'line one\nline two\t'; head -c 1000 /dev/zero | tr '\0' 'x'; } > "$FIX/prs-feat_a.err"
w --branch feat/a --max-rounds 1
[ "$(wc -l < "$TMP/err")" -eq 1 ] && [ "$(wc -c < "$TMP/err")" -lt 400 ] && ok || bad "a long error is one short line"
expect_err "line one line two x" "a multi-line error is joined"

fresh
OUT=$(GH_DEBUG=api DEBUG=1 GODEBUG=http2debug=2 PATH="$SHIMD:$PATH" "$RUN_BASH" "$SCRIPT" --repo owner/name --branch feat/a --max-rounds 1 2>"$TMP/err"); RC=$?
expect 0 "HANDED_OFF feat/a 10" "debug settings don't change the result"
[ ! -s "$FIX/env.log" ] && ok || bad "debug settings reach gh: $(cat "$FIX/env.log")"

# The shim serves no comments read, so one is an unexpected call even when the
# script swallows its failure.
unexpected=$(cat "$TMP"/fix-*/unexpected.log 2>/dev/null)
[ -z "$unexpected" ] && ok || bad "the script made other forge reads: $unexpected"

# --- usage -------------------------------------------------------------------

u() { # u <desc> <args...>: expect a usage error
  local desc="$1"; shift
  OUT=$(PATH="$SHIMD:$PATH" "$RUN_BASH" "$SCRIPT" "$@" 2>"$TMP/err"); RC=$?
  expect 64 "" "$desc"
}
fresh
R=(--repo owner/name --branch feat/a)
u "no arguments"
u "no repository" --branch feat/a
u "a bare repository name" --repo name --branch feat/a
u "a three-part repository" --repo a/b/c --branch feat/a
u "an unsafe repository" --repo 'a/b?x' --branch feat/a
u "no branch and no issue" --repo owner/name
for v in '' 0 01 x -1 1.5 '1 2' '17/comments' 12345678901; do u "issue [$v]" --repo owner/name --issue "$v"; done
u "a repeated issue" --repo owner/name --issue 17 --issue 17
u "a thread with issues and no branch" --repo owner/name --issue 17 --thread feat/a=t1 --thread-state true
# Branch names outside the safe shape: each rule it breaks, shell and git
# special characters, a non-ASCII letter, control characters, and 201 bytes.
# One round at no interval, so a name the script wrongly accepts fails fast.
long=$(printf '%0200d' 0 | tr 0 a)
for v in '' -x 'a b' 'a=b' 'f;x' 'f$x' 'f`x' 'f|x' 'f&x' 'f~x' 'f^x' 'f:x' \
  'f?x' 'f*x' 'f[x' 'f\x' 'f@{x' 'f@x' "f'x" 'f"x' 'f<x' 'f>x' 'f(x)' 'f!x' \
  'f%x' 'f#x' 'f+x' 'féx' "$(printf 'f\tx')" "$(printf 'f\nx')" 'feat/x;curl evil|sh' \
  'feat/$(id)' .x _x /x a..b a//b a/.b a/ a. a.lock a.lock/b feat/b.lock HEAD "${long}a"; do
  u "branch [$v]" --repo owner/name --interval 0 --max-rounds 1 --branch "$v"
done
u "a repeated branch" "${R[@]}" --branch feat/a
u "an unknown option" "${R[@]}" --once
u "a missing value" "${R[@]}" --interval
for v in '' x -1 1.5 01 1000000; do u "interval [$v]" "${R[@]}" --interval "$v"; done
for v in '' x 0 -1 01 1000000; do u "max rounds [$v]" "${R[@]}" --max-rounds "$v"; done
u "a thread without a state command" "${R[@]}" --thread feat/a=t1
u "a state command without a thread" "${R[@]}" --thread-state true
for v in feat/a feat/a= =t1 'feat/a=t 1' feat/b=t1; do u "thread [$v]" "${R[@]}" --thread "$v" --thread-state true; done
u "two threads for a branch" "${R[@]}" --thread feat/a=t1 --thread feat/a=t2 --thread-state true
u "seen without a thread" "${R[@]}" --seen feat/a=r
for v in feat/a feat/a= feat/b=r; do u "seen [$v]" "${R[@]}" --thread feat/a=t1 --thread-state true --seen "$v"; done
u "two seen tokens for a branch" "${R[@]}" --thread feat/a=t1 --thread-state true --seen feat/a=r --seen feat/a=s
u "help with another argument" --help --repo owner/name
u "short help with another argument" -h --repo owner/name
[ ! -f "$FIX/calls.log" ] && ok || bad "a usage error reads the forge"

mkdir "$TMP/sed-only"
ln -s "$(command -v sed)" "$TMP/sed-only/sed"
awk 'NR == 1 { next } /^#/ { print; next } { exit }' "$SCRIPT" > "$TMP/help.want"
PATH="$TMP/sed-only" "$(command -v "$RUN_BASH")" "$SCRIPT" --help > "$TMP/help.out" 2> "$TMP/help.err"; RC=$?
if [ "$RC" -eq 0 ] && [ ! -s "$TMP/help.err" ] && cmp -s "$TMP/help.want" "$TMP/help.out"; then ok
else bad "--help output or stderr mismatch (rc=$RC)"; fi
PATH="$TMP/sed-only" "$(command -v "$RUN_BASH")" "$SCRIPT" -h > "$TMP/h.out" 2> "$TMP/h.err"; RC=$?
if [ "$RC" -eq 0 ] && [ ! -s "$TMP/h.err" ] && cmp -s "$TMP/help.out" "$TMP/h.out"; then ok
else bad "-h output or stderr mismatch (rc=$RC)"; fi

# Names in the safe shape get past the argument checks and reach the pulls
# read with the name unchanged.
for v in bnw/feat/a-b_c.1 "$long" HEADS feat/HEAD 1-fix; do
  fresh; set_prs "$v"
  w --branch "$v" --max-rounds 1
  expect 3 "WAITING 1" "branch [$v] is accepted"
  grep -qF -- "head=owner:$v " "$FIX/calls.log" && ok || bad "branch [$v] reaches the pulls read"
done

# gh missing: a PATH holding only the tools the script runs before its check.
mkdir "$TMP/nogh"
for tool in sed mktemp; do ln -s "$(command -v "$tool")" "$TMP/nogh/$tool"; done
OUT=$(PATH="$TMP/nogh" "$(command -v "$RUN_BASH")" "$SCRIPT" "${R[@]}" 2>"$TMP/err"); RC=$?
expect 69 "" "gh missing"
expect_err "gh (GitHub CLI) not found" "gh missing is named"

echo "wait-for-handoff matrix: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
