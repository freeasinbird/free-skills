#!/usr/bin/env bash
# Regression matrix for fix-handed-back-prs' reapprove.sh, the skill's one
# forge write. Offline and deterministic: a PATH shim replaces gh, serving
# canned JSON through the caller's own --jq filter and applying label edits
# to that JSON, so the script's rereads see what its edits did. A sleep shim
# records each wait. git runs for real against a bare scratch remote.
#
# Every refusal asserts that no edit was made.
#
# Set REAPPROVE_SCRIPT to test a different copy of the script.
set -u
export DELEGATION_SHIM="$(cd "$(dirname "$0")" && pwd)/fixtures/delegation-api.sh"
export WORK

SCRIPT="${REAPPROVE_SCRIPT:-$(cd "$(dirname "$0")/.." && pwd)/skills/fix-handed-back-prs/reapprove.sh}"
[ -f "$SCRIPT" ] || { echo "not found: $SCRIPT" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "jq is required" >&2; exit 1; }

# Every case builds in its own new directory under this one, so the only
# recursive removal is of the directory mktemp made.
TMP=$(mktemp -d) && TMP=$(cd "$TMP" && pwd -P) && [ -n "$TMP" ] || exit 1
trap 'rm -rf -- "${TMP:?}"' EXIT
cd "$TMP" || exit 1
SHIMD="$TMP/shim"; DEAD="$TMP/dead"
mkdir -p "$SHIMD" "$DEAD"
printf '#!/bin/sh\nexit 1\n' > "$DEAD/gh"
chmod +x "$DEAD/gh"

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

pass=0; fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*" >&2; }

H1=abcdef1111111111111111111111111111111111
H2=2222222222222222222222222222222222222222

RECORD_DEFAULT='  - **Mechanism:** `label`.
  - **Approval:** `approved`, added by the owner.
  - **Hand-back:** `needs-rework`.
  - **Approver permission:** `write`.
  - **Reviewer:** `none`.'

# The remote and clone are shared: no case changes them but the record ones.
new_remote() { # new_remote <name> [record]
  local dir="$TMP/$1" record="${2-$RECORD_DEFAULT}"
  mkdir -p "$dir/srv/owner"
  git init -q --bare -b main "$dir/srv/owner/name.git"
  git init -q -b main "$dir/seed"
  printf '# Project\n\n- **Land approved PRs by label.** This project has the following\n  landing record:\n\n%s\n\n## Other\n' "$record" > "$dir/seed/AGENTS.md"
  git -C "$dir/seed" add AGENTS.md
  git -C "$dir/seed" commit -q -m seed
  git -C "$dir/seed" push -q "$dir/srv/owner/name.git" main
  git clone -q "$dir/srv/owner/name.git" "$dir/work" 2>/dev/null
  WORK="$dir/work"
}
new_remote base
MAIN_WORK="$WORK"

roles_remote() { # roles_remote <name> <landing> <cleanup>: a clone with that delegation record
  new_remote "$1"
  local srv="$TMP/$1/srv/owner/name.git" oid
  oid=$(printf 'format 1\ngeneration 3\nlanding %s\ncleanup %s\n' "$2" "$3" | git -C "$srv" hash-object -w --stdin)
  git -C "$srv" update-ref refs/land/delegation "$oid"
}
release() { # release <name> [head] [generation]: the delegate releases PR 1 for repair
  local srv="$TMP/$1/srv/owner/name.git" c
  c=$(printf 'land transfer\n\nformat: 1\nrole: landing\npr: 1\nhead: %s\ngeneration: %s\nto: standalone\n' "${2:-$H1}" "${3:-3}" \
    | git -C "$srv" commit-tree "$(git -C "$srv" mktree < /dev/null)")
  git -C "$srv" update-ref refs/land/transfer/landing/1 "$c"
}

cat > "$SHIMD/sleep" <<'SHIMEOF'
#!/bin/bash
echo "sleep $*" >> "$FIX/calls.log"
SHIMEOF
cat > "$SHIMD/gh" <<'SHIMEOF'
#!/bin/bash
echo "$*" >> "$FIX/calls.log"
. "$DELEGATION_SHIM" "$WORK/../srv/owner/name.git" "$@"
count() { echo x >> "$FIX/n-$1"; N=$(wc -l < "$FIX/n-$1" | tr -d ' '); }
mutate() { jq "$1" "$FIX/prs.json" > "$FIX/prs.tmp" && mv "$FIX/prs.tmp" "$FIX/prs.json"; }
sub='' verb='' api='' jqval='' prev='' num='' remove='' add=''
for a in "$@"; do
  case "$prev" in
    --jq) jqval="$a" ;;
    view|edit) num="$a" ;;
    --remove-label) remove="$a" ;;
    --add-label) add="$a" ;;
  esac
  case "$a" in
    pr|api) [ -z "$sub" ] && sub="$a" ;;
    view|edit) [ "$sub" = pr ] && [ -z "$verb" ] && verb="$a" ;;
    repos/*|user) [ -z "$api" ] && api="$a" ;;
  esac
  prev="$a"
done
fixture='' default=''
case "$sub:$verb:$api" in
  pr:edit:*)
    count edit
    mode=ok; [ ! -f "$FIX/edit-$N.mode" ] || mode=$(cat "$FIX/edit-$N.mode")
    drop="map(select(.number == $num).labels |= map(select(.name != \"$remove\")))"
    put="map(select(.number == $num).labels += [{name:\"$add\"}])"
    case "$mode" in ok|lost-reply|drop-only) mutate "$drop" ;; esac
    case "$mode" in ok|lost-reply|add-only) mutate "$put" ;; esac
    [ ! -f "$FIX/edit-$N.jq" ] || mutate "$(cat "$FIX/edit-$N.jq")"
    [ ! -f "$FIX/edit-$N.sh" ] || bash "$FIX/edit-$N.sh" >/dev/null 2>&1
    [ "$mode" = ok ] && exit 0
    echo "gh: edit refused" >&2; exit 1 ;;
  pr:view:*)
    count view
    if [ -f "$FIX/view-empty-from" ] && [ "$N" -ge "$(cat "$FIX/view-empty-from")" ]; then exit 0; fi
    if [ -f "$FIX/view-fails-from" ] && [ "$N" -ge "$(cat "$FIX/view-fails-from")" ]; then
      echo "gh: Not Found (HTTP 404)" >&2; exit 1
    fi
    jq --argjson n "$num" '.[] | select(.number == $n)' "$FIX/prs.json" > "$FIX/one.json"
    fixture="$FIX/one.json" ;;
  api::user) fixture="$FIX/user.json" ;;
  api::*/issues/*/timeline*)
    fixture="$FIX/timeline.json"
    if [ -f "$FIX/timeline-after-checks.json" ] && [ -f "$FIX/n-checks" ]; then
      fixture="$FIX/timeline-after-checks.json"
    fi ;;
  api::*/check-runs*)
    count checks
    [ ! -f "$FIX/checks-$N.jq" ] || mutate "$(cat "$FIX/checks-$N.jq")"
    [ ! -f "$FIX/checks-$N.sh" ] || bash "$FIX/checks-$N.sh" >/dev/null 2>&1
    fixture="$FIX/checks.json"; [ ! -f "$FIX/checks-$N.json" ] || fixture="$FIX/checks-$N.json" ;;
  api::*/status*) fixture="$FIX/status.json" ;;
  api::*/collaborators/*/permission*)
    u="${api#*/collaborators/}"; u="${u%%/*}"
    fixture="$FIX/role-$u.json"; default='{"permission":"none","role_name":""}' ;;
  api::repos/owner/name) fixture="$FIX/repo.json" ;;
  *) echo "$*" >> "$FIX/other.log"; exit 1 ;;
esac
if [ -f "$FIX/fail" ]; then
  case "$verb$api" in *"$(cat "$FIX/fail")"*) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;; esac
fi
if [ ! -f "$fixture" ]; then
  [ -n "$default" ] || exit 1
  printf '%s\n' "$default" > "$FIX/default.json"; fixture="$FIX/default.json"
fi
echo "gh: notice from a read that worked" >&2
if [ -n "$jqval" ]; then exec jq -r "$jqval" "$fixture"; fi
exec cat "$fixture"
SHIMEOF
chmod +x "$SHIMD/gh" "$SHIMD/sleep"

# --- fixtures ---

case_no=0
new_case() { # a handed-back PR 1 at H1, green, and gh acting as the owner
  case_no=$((case_no + 1))
  export FIX="$TMP/case$case_no"
  mkdir "$FIX"
  WORK="$MAIN_WORK"
  : > "$FIX/calls.log"
  echo '{"default_branch":"main"}' > "$FIX/repo.json"
  echo '{"login":"owner1"}' > "$FIX/user.json"
  role owner1 admin
  jq -n --arg h "$H1" '[{number:1, state:"OPEN", isDraft:false, baseRefName:"main", headRefName:"feat/one",
    headRefOid:$h, isCrossRepository:false, createdAt:"2026-10-01T00:00:00Z",
    labels:[{name:"needs-rework"}, {name:"area: \"x\""}]}]' > "$FIX/prs.json"
  events '[["labeled","2026-10-02T00:00:00Z","approved","owner1"],
    ["unlabeled","2026-10-03T00:00:00Z","approved","owner1"],
    ["labeled","2026-10-03T00:00:00Z","needs-rework","owner1"]]'
  checks checks.json '["completed","success","check"]' '["completed","skipped","lint"]'
  statuses pending 0
}
role() { echo "{\"permission\":\"$2\",\"role_name\":\"$2\"}" > "$FIX/role-$1.json"; }
events() { # events <[[event, at, label, actor], ...]>
  jq -n --argjson e "$1" '$e | map({event:.[0], created_at:.[1], label:{name:.[2]}, actor:{login:.[3]}})' > "$FIX/timeline.json"
}
checks() { # checks <file> [[status, conclusion, name]...]
  local f="$1"; shift
  printf '%s\n' "$@" | jq -s '{check_runs: map({id:1, status:.[0], conclusion:.[1], name:.[2],
    app:{slug:"github-actions"}, details_url:"https://github.com/owner/name/actions/runs/5/job/1", html_url:""})}' > "$FIX/$f"
}
statuses() { # statuses <state> <count>
  echo "{\"state\":\"$1\",\"total_count\":$2,\"statuses\":[]}" > "$FIX/status.json"
}
pr_set() { jq "map($1)" "$FIX/prs.json" > "$FIX/prs.tmp" && mv "$FIX/prs.tmp" "$FIX/prs.json"; }

# --- runner and assertions ---

RC=0 LAST="" JSON=""
ra() { # ra [args...]: run on PR 1 at H1 unless the args say otherwise
  (cd "$WORK" && PATH="$SHIMD:$PATH" bash "$SCRIPT" --repo owner/name --pr 1 --head "$H1" "$@") > "$TMP/out" 2> "$TMP/err"
  RC=$?
  LAST=$(tail -n 1 "$TMP/out"); JSON="${LAST#* }"; JSON="${JSON#* }"
  if [ -e "$FIX/other.log" ]; then bad "an unexpected call was made: $(cat "$FIX/other.log")"; fi
}
edits() { grep -c '^pr edit' "$FIX/calls.log"; }
labels() { jq -c '.[0].labels | map(.name)' "$FIX/prs.json"; }
expect_edits() { # expect_edits <n> <desc>
  if [ "$(edits)" -eq "$1" ]; then ok; else bad "$2: $(edits) edits, want $1"; fi
}
expect_labels() { # expect_labels <json> <desc>
  if [ "$(labels)" = "$1" ]; then ok; else bad "$2: labels are $(labels), want $1"; fi
}
expect() { # expect <jq> <want> <desc>
  local got
  got=$(printf '%s' "$JSON" | jq -c "$1" 2>/dev/null)
  if [ "$got" = "$2" ]; then ok; else bad "$3: $1 is '$got', want '$2': $LAST"; fi
}
expect_result() { # expect_result <prefix> <exit> <desc>
  case "$LAST" in "$1 "*) [ "$RC" -eq "$2" ] && { ok; return; } ;; esac
  bad "$3: want $1 (exit $2), got exit $RC: $LAST"
}
refused() { # refused <guard> <desc>: a STOP that wrote nothing
  expect_result "STOP $1" 2 "$2"; expect_edits 0 "$2"
}
unread() { # unread <what> <desc>: a failed read that wrote nothing
  expect_result "LOOKUP_FAILED $1" 4 "$2"; expect_edits 0 "$2"
}
OTHER='"area: \"x\""'

# --- arguments ---

t() { # t <exit> <desc> <args...>, against a gh that fails every call
  local want="$1" desc="$2" got; shift 2
  (cd "$MAIN_WORK" && PATH="$DEAD:$SHIMD:$PATH" bash "$SCRIPT" "$@") >/dev/null 2>&1
  got=$?
  if [ "$got" -eq "$want" ]; then ok; else bad "($got != $want) $desc: $*"; fi
}
new_case
t 4 "valid arguments reach the forge read" --repo owner/name --pr 1 --head "$H1"
t 4 "every option together" --repo owner/name --pr 1 --head "$H1" --pending-ok --interval 5 --base-remote origin
t 64 "no arguments"
t 64 "missing repo" --pr 1 --head "$H1"
t 64 "missing pr" --repo owner/name --head "$H1"
t 64 "missing head" --repo owner/name --pr 1
t 64 "short head" --repo owner/name --pr 1 --head abcdef1
t 64 "long head" --repo owner/name --pr 1 --head "${H1}1"
t 64 "non-hex head" --repo owner/name --pr 1 --head "${H1%1}g"
t 64 "pr leading zero" --repo owner/name --pr 01 --head "$H1"
t 64 "pr option-like" --repo owner/name --pr --web --head "$H1"
t 64 "repo injection" --repo 'a/b?x' --pr 1 --head "$H1"
t 64 "zero interval" --repo owner/name --pr 1 --head "$H1" --interval 0
t 64 "huge interval" --repo owner/name --pr 1 --head "$H1" --interval 10000
t 64 "trailing bare option" --repo owner/name --pr 1 --head
t 64 "unknown option" --repo owner/name --pr 1 --head "$H1" --force
t 64 "base remote leading hyphen" --repo owner/name --pr 1 --head "$H1" --base-remote -x
t 64 "help with another argument" --help --repo owner/name
t 64 "short help with another argument" -h --repo owner/name
mkdir "$TMP/sed-only"
ln -s "$(command -v sed)" "$TMP/sed-only/sed"
awk 'NR == 1 { next } /^#/ { print; next } { exit }' "$SCRIPT" > "$TMP/help.want"
PATH="$TMP/sed-only" "$(command -v bash)" "$SCRIPT" --help > "$TMP/help.out" 2> "$TMP/help.err"
got=$?
if [ "$got" -eq 0 ] && [ ! -s "$TMP/help.err" ] && cmp -s "$TMP/help.want" "$TMP/help.out"; then ok
else bad "--help output or stderr mismatch ($got)"; fi
PATH="$TMP/sed-only" "$(command -v bash)" "$SCRIPT" -h > "$TMP/h.out" 2> "$TMP/h.err"
got=$?
if [ "$got" -eq 0 ] && [ ! -s "$TMP/h.err" ] && cmp -s "$TMP/help.out" "$TMP/h.out"; then ok
else bad "-h output or stderr mismatch ($got)"; fi
mkdir "$TMP/nogh"
for tool in dirname sed tr; do ln -s "$(command -v "$tool")" "$TMP/nogh/$tool"; done
(cd "$MAIN_WORK" && PATH="$TMP/nogh" "$(command -v bash)" "$SCRIPT" --repo owner/name --pr 1 --head "$H1") >/dev/null 2>&1
if [ $? -eq 69 ]; then ok; else bad "a missing gh exits 69"; fi

# --- a clean swap ---

new_case; ra
expect_result "OK reapproved" 0 "a green handed-back PR"
expect_edits 1 "one edit"
expect_labels "[$OTHER,\"approved\"]" "the labels are swapped and the others kept"
expect '[.actor, .checks, .pr, .pinned_head, .head_oid, .state]' "[\"owner1\",\"passed\",1,\"$H1\",\"$H1\",\"OPEN\"]" "the result's facts"
expect .labels "[$OTHER,\"approved\"]" "the result's labels are the reread ones"
if grep -qx 'pr edit 1 --repo owner/name --remove-label needs-rework --add-label approved' "$FIX/calls.log"; then ok
else bad "the edit's arguments: $(grep '^pr edit' "$FIX/calls.log")"; fi
if grep -qx 'sleep 10' "$FIX/calls.log"; then ok; else bad "no wait between the two green reads"; fi
if grep -q 'notice from a read' "$TMP/out"; then bad "gh's stderr reached stdout"; else ok; fi

new_case; ra --interval 3
if grep -qx 'sleep 3' "$FIX/calls.log"; then ok; else bad "--interval sets the wait"; fi
new_case; ra --head "$(printf '%s' "$H1" | tr 'a-f' 'A-F')"
expect_result "OK reapproved" 0 "an upper-case head"
new_case; statuses success 2; ra
expect_result "OK reapproved" 0 "check runs and commit statuses, all green"
new_case; checks checks.json; statuses success 1; ra
expect_result "OK reapproved" 0 "commit statuses alone are enough"
new_case; role owner1 write; ra
expect_result "OK reapproved" 0 "the permission floor itself"
new_case; role helper maintain
events '[["labeled","2026-10-02T00:00:00Z","approved","helper"],
  ["unlabeled","2026-10-03T00:00:00Z","approved","owner1"],
  ["labeled","2026-10-03T00:00:00Z","needs-rework","owner1"]]'
ra; expect_result "OK reapproved" 0 "the first approval came from another approver"
new_remote renamed "$(printf '%s\n' "$RECORD_DEFAULT" | sed 's/`approved`/`ship it`/; s/`needs-rework`/`redo: now`/')"
renamed="$WORK"; new_case; WORK="$renamed"
pr_set '.labels = [{name:"redo: now"}]'
events '[["labeled","2026-10-02T00:00:00Z","ship it","owner1"],
  ["unlabeled","2026-10-03T00:00:00Z","ship it","owner1"],
  ["labeled","2026-10-03T00:00:00Z","redo: now","owner1"]]'
ra; expect_result "OK reapproved" 0 "the record's own label names"
expect_labels '["ship it"]' "labels with spaces and a colon"

# --- refusals ---

new_case; pr_set '.state = "CLOSED"'; ra; refused pr-not-open "a closed PR"
new_case; pr_set '.state = "MERGED"'; ra; refused pr-not-open "a merged PR"
new_case; pr_set '.labels = []'; ra; refused no-hand-back-label "no hand-back label"
new_case; pr_set '.labels = [{name:"approved"}]'; ra; refused no-hand-back-label "already approved"
new_case; pr_set '.labels += [{name:"approved"}]'; ra; refused approval-present "both labels"
new_case
events '[["labeled","2026-10-03T00:00:00Z","needs-rework","owner1"]]'
ra; refused no-paired-swap "a hand-back label added by hand, never approved"
new_case; role owner1 triage; role helper write
events '[["labeled","2026-10-02T00:00:00Z","approved","owner1"],
  ["unlabeled","2026-10-03T00:00:00Z","approved","helper"],
  ["labeled","2026-10-03T00:00:00Z","needs-rework","helper"]]'
echo '{"login":"helper"}' > "$FIX/user.json"
ra; refused no-paired-swap "the first approval never counted"
new_case
events '[["labeled","2026-10-02T00:00:00Z","approved","owner1"],
  ["unlabeled","2026-10-03T00:00:00Z","approved","owner1"],
  ["labeled","2026-10-03T00:00:00Z","needs-rework","owner1"],
  ["labeled","2026-10-04T00:00:00Z","approved","owner1"],
  ["unlabeled","2026-10-05T00:00:00Z","approved","owner1"]]'
ra; refused no-paired-swap "an approval added again and withdrawn"
new_case
events '[["labeled","2026-10-02T00:00:00Z","approved","owner1"],
  ["unlabeled","2026-10-03T00:00:00Z","approved","owner1"],
  ["labeled","2026-10-03T00:00:00Z","needs-rework","owner1"],
  ["labeled","2026-10-03T00:00:20Z","approved","owner1"],
  ["unlabeled","2026-10-03T00:00:50Z","approved","owner1"]]'
ra; refused no-paired-swap "an approval added again and withdrawn within the window"
new_case; pr_set ".headRefOid = \"$H2\""; ra; refused head-mismatch "the head isn't the verified one"
expect '[.pinned_head, .head_oid]' "[\"$H1\",\"$H2\"]" "both heads are reported"
new_case; ra --pr 2; unread pr-read "a PR that doesn't exist"

new_case; echo '{"login":"bot1"}' > "$FIX/user.json"
role bot1 triage; ra; refused actor-role "an account below the permission"
role bot1 none; ra; refused actor-role "an account with no permission"
role bot1 custom; ra; refused actor-role "a role the forge doesn't define"
new_remote strict "$(printf '%s\n' "$RECORD_DEFAULT" | sed 's/`write`/`admin`/')"
strict="$WORK"; new_case; WORK="$strict"
role bot1 maintain; echo '{"login":"bot1"}' > "$FIX/user.json"
ra; refused actor-role "below a higher recorded permission"
new_remote norecord "  - **Other:** \`x\`."
norecord="$WORK"; new_case; WORK="$norecord"
ra; refused no-landing-record "a project with no landing record"

for c in failure cancelled timed_out action_required startup_failure stale; do
  new_case; checks checks.json '["completed","success","check"]' "[\"completed\",\"$c\",\"lint\"]"
  ra; refused checks-failed "a check that ended as $c"
done
new_case; statuses failure 1; ra; refused checks-failed "a failed commit status"
new_case; statuses error 1; ra; refused checks-failed "an errored commit status"
for s in queued in_progress waiting requested pending; do
  new_case; checks checks.json '["completed","success","check"]' "[\"$s\",null,\"lint\"]"
  ra; refused checks-pending "a check that is $s"
done
new_case; statuses pending 1; ra; refused checks-pending "a pending commit status"
new_case; checks checks.json; ra; refused checks-missing "no check at all"
new_case; checks checks.json '["in_progress",null,"check"]' '["completed","failure","lint"]'
ra; refused checks-failed "a failure beside a pending check"

# One green read can be a fast check finishing before a slow one exists.
new_case; checks checks-2.json '["completed","success","check"]' '["completed","skipped","lint"]' '["queued",null,"late"]'
ra; refused checks-pending "a late check appears pending"
new_case; checks checks-2.json '["completed","success","check"]' '["completed","skipped","lint"]' '["completed","success","late"]'
ra; refused checks-unconfirmed "a late check appears already green"
new_case; checks checks-2.json '["completed","success","check"]' '["completed","failure","lint"]'
ra; refused checks-failed "the second read fails"
new_case; checks checks-2.json; ra; refused checks-missing "the checks vanish"

# --- --pending-ok ---

new_case; checks checks.json '["queued",null,"check"]'
ra --pending-ok
expect_result "OK reapproved" 0 "--pending-ok accepts a running check"
expect .checks '"pending"' "and says they were pending"
expect_edits 1 "with one edit"
new_case; ra --pending-ok
expect .checks '"passed"' "--pending-ok on a green head"
new_case; checks checks-2.json '["completed","success","check"]' '["queued",null,"late"]'
ra --pending-ok
expect .checks '"pending"' "--pending-ok with a check that appears late"
new_case; checks checks.json '["queued",null,"check"]' '["completed","failure","lint"]'
ra --pending-ok; refused checks-failed "--pending-ok doesn't accept a failure"
new_case; checks checks.json
ra --pending-ok; refused checks-missing "--pending-ok doesn't accept no checks"
new_case; statuses error 1
ra --pending-ok; refused checks-failed "--pending-ok doesn't accept an errored status"
new_case; pr_set ".headRefOid = \"$H2\""
ra --pending-ok; refused head-mismatch "--pending-ok skips no other check"

# --- the PR changes while its checks are read ---

changes() { # changes <jq> <desc>: the change lands with the second checks read
  new_case; echo "map($1)" > "$FIX/checks-2.jq"
  ra; refused changed "$2"
}
changes ".headRefOid = \"$H2\"" "the head moves between the check and the edit"
changes '.state = "CLOSED"' "the PR closes"
changes '.state = "MERGED"' "the PR merges"
changes '.labels = []' "the owner removes the hand-back label"
changes '.labels += [{name:"approved"}]' "the owner approves it"
# The labels end as they began, and the pair behind them is gone.
new_case;
jq '. + [{event:"unlabeled",created_at:"2026-10-06T00:00:00Z",label:{name:"needs-rework"},actor:{login:"owner1"}},
  {event:"labeled",created_at:"2026-10-06T00:00:05Z",label:{name:"needs-rework"},actor:{login:"owner1"}}]' \
  "$FIX/timeline.json" > "$FIX/timeline-after-checks.json"
ra; refused changed "the hand-back label is removed and re-added during the wait"
new_case; checks checks.json '["queued",null,"check"]'
echo "map(.headRefOid = \"$H2\")" > "$FIX/checks-1.jq"
ra --pending-ok; refused changed "--pending-ok still rereads before the edit"

# --- delegated roles ---

n=0
for landing in standalone 'delegated freeside'; do
  for cleanup in standalone 'delegated freeside'; do
    n=$((n + 1)); roles="landing $landing, cleanup $cleanup"
    roles_remote "roles$n" "$landing" "$cleanup"; roles_work="$WORK"
    [ "$landing" = standalone ] || release "roles$n"
    in_roles() { new_case; WORK="$roles_work"; }
    in_roles; echo '{"login":"bot1"}' > "$FIX/user.json"; role bot1 triage
    ra; refused actor-role "$roles: an account below the permission"
    in_roles; pr_set ".headRefOid = \"$H2\""
    ra; refused head-mismatch "$roles: the head isn't the verified one"
    in_roles; ra; expect_result "OK reapproved" 0 "$roles: a releasable PR"
    expect_edits 1 "$roles: one edit"
  done
done

roles_remote slot 'delegated freeside' standalone; slot_work="$WORK"
SLOT_SRV="$TMP/slot/srv/owner/name.git"
in_slot() { new_case; WORK="$slot_work"; }
in_slot; ra; refused repair-slot-held "the delegate released nothing"
release slot "$H2"; in_slot; ra; refused transfer-stale "a release of another head"
release slot "$H1" 2; in_slot; ra; refused transfer-stale "a release from another generation"
release slot; in_slot; pr_set '.labels = []'
ra; refused no-hand-back-label "a released slot stands in for no hand-back"

during() { # during <desc> <command>: the command runs with the second checks read
  release slot; in_slot
  printf '%s\n' "$2" > "$FIX/checks-2.sh"
  ra; refused changed "$1"
}
during "the delegate takes the slot back during the checks" \
  "git -C '$SLOT_SRV' update-ref -d refs/land/transfer/landing/1"
other=$(printf 'land transfer\n\nformat: 1\nrole: landing\npr: 1\nhead: %s\ngeneration: 3\nto: standalone\n' "$H1" \
  | GIT_COMMITTER_DATE='2026-01-01T00:00:00Z' git -C "$SLOT_SRV" commit-tree "$(git -C "$SLOT_SRV" mktree < /dev/null)")
during "the slot is taken back and released again during the checks" \
  "git -C '$SLOT_SRV' update-ref refs/land/transfer/landing/1 $other"
release slot; in_slot
echo "git -C '$SLOT_SRV' update-ref -d refs/land/transfer/landing/1" > "$FIX/edit-1.sh"
ra; expect_result "OK reapproved" 0 "the delegate takes the slot back once the approval is on"
expect_edits 1 "and nothing is undone"

roles_remote late standalone standalone; late_work="$WORK"
new_case; WORK="$late_work"
new_role=$(printf 'format 1\ngeneration 4\nlanding delegated freeside\ncleanup standalone\n' | git -C "$TMP/late/srv/owner/name.git" hash-object -w --stdin)
echo "git -C '$TMP/late/srv/owner/name.git' update-ref refs/land/delegation $new_role" > "$FIX/checks-2.sh"
ra; refused changed "landing is delegated during the checks"
new_case; WORK="$late_work"; ra; refused repair-slot-held "and the next run holds"
roles_remote switched standalone standalone; switched_work="$WORK"
git -C "$TMP/switched/seed" checkout -q -b trunk
git -C "$TMP/switched/seed" push -q "$TMP/switched/srv/owner/name.git" trunk
new_case; WORK="$switched_work"
echo "echo '{\"default_branch\":\"trunk\"}' > '$FIX/repo.json'" > "$FIX/checks-2.sh"
echo "git -C '$TMP/switched/srv/owner/name.git' update-ref refs/land/delegation $(printf 'format 1\ngeneration 4\nlanding standalone\ncleanup standalone\n' | git -C "$TMP/switched/srv/owner/name.git" hash-object -w --stdin)" >> "$FIX/checks-2.sh"
ra; refused changed "a generation change during a default branch switch still stops the swap"
roles_remote unread 'delegated Freeside' standalone; bad_work="$WORK"
new_case; WORK="$bad_work"; ra; refused bad-delegation "a delegation record with a bad name"

# --- failed reads ---

for what in collaborators:permission user:actor check-runs:check-runs /status:commit-status timeline:timeline; do
  new_case; echo "${what%%:*}" > "$FIX/fail"
  ra; unread "${what#*:}" "a failed ${what%%:*} read"
done
new_case; echo '{"login":""}' > "$FIX/user.json"; ra; unread actor "no account"
new_case; echo 1 > "$FIX/view-fails-from"; ra; unread pr-read "a failed PR read"
new_case; echo 2 > "$FIX/view-fails-from"; ra; unread pr-read "a failed reread before the edit"
new_case; echo '{"state":"odd","total_count":1,"statuses":[]}' > "$FIX/status.json"
ra; unread commit-status "an unknown combined state"
mkdir -p "$TMP/bare/fix-handed-back-prs"; cp "$SCRIPT" "$TMP/bare/fix-handed-back-prs/"
new_case
(cd "$WORK" && PATH="$SHIMD:$PATH" bash "$TMP/bare/fix-handed-back-prs/reapprove.sh" --repo owner/name --pr 1 --head "$H1") > "$TMP/out" 2>/dev/null
RC=$?; LAST=$(tail -n 1 "$TMP/out"); unread lib "the shared library is missing"
skills="$(cd "$(dirname "$SCRIPT")/.." && pwd -P)"
cp "$skills/fix-handed-back-prs/handed-back-lib.sh" "$TMP/bare/fix-handed-back-prs/"
cp -R "$skills/land-approved-prs" "$TMP/bare/land-approved-prs"
new_case
(cd "$WORK" && PATH="$SHIMD:$PATH" bash "$TMP/bare/fix-handed-back-prs/reapprove.sh" --repo owner/name --pr 1 --head "$H1") > "$TMP/out" 2>/dev/null
RC=$?; LAST=$(tail -n 1 "$TMP/out"); unread delegation "merge-cleanup's reader is missing"

# --- after the edit ---

new_case; echo refuse > "$FIX/edit-1.mode"; ra
expect_result "STOP swap-failed" 2 "an edit that changed nothing"
expect_edits 1 "a failed edit isn't retried"
case "$LAST" in *"gh: edit refused"*) ok ;; *) bad "gh's own error is reported: $LAST" ;; esac
new_case; echo lost-reply > "$FIX/edit-1.mode"; ra
expect_result "OK reapproved" 0 "an edit that worked and reported failure"
expect_edits 1 "and isn't repeated"

partial() { # partial <mode> <labels> <desc>
  new_case; echo "$1" > "$FIX/edit-1.mode"; ra
  expect_result "STOP swap-partial" 2 "$3"
  expect_edits 1 "$3: nothing more is written"
  expect .labels "$2" "$3: the labels as they are"
}
partial drop-only "[$OTHER]" "neither label is left"
partial add-only "[\"needs-rework\",$OTHER,\"approved\"]" "both labels are left"
new_case; echo "map(.labels = [{name:\"needs-rework\"}])" > "$FIX/edit-1.jq"; ra
expect_result "STOP swap-partial" 2 "an edit reported done whose labels aren't there"
expect_edits 1 "and nothing more is written"
new_case; echo drop-only > "$FIX/edit-1.mode"
echo "map(.headRefOid = \"$H2\")" > "$FIX/edit-1.jq"; ra
expect_result "STOP swap-partial" 2 "wrong labels decide before a moved head"
expect .head_oid "\"$H2\"" "and the moved head is in the facts"
expect_edits 1 "with no reversal"

new_case; echo "map(.headRefOid = \"$H2\")" > "$FIX/edit-1.jq"; ra
expect_result "STOP head-moved" 2 "the head moved during the edit"
expect '[.reversed, .head_oid]' "[true,\"$H2\"]" "the swap was undone"
expect_edits 2 "in one more edit"
expect_labels "[$OTHER,\"needs-rework\"]" "the labels are back"
if tail -n 2 "$FIX/calls.log" | grep -qx 'pr edit 1 --repo owner/name --remove-label approved --add-label needs-rework'; then ok
else bad "the reversal's arguments: $(grep '^pr edit' "$FIX/calls.log")"; fi
new_case; echo "map(.headRefOid = \"$H2\")" > "$FIX/edit-1.jq"; echo refuse > "$FIX/edit-2.mode"; ra
expect_result "STOP head-moved" 2 "a reversal that failed"
expect .reversed false "says so"
expect .labels "[$OTHER,\"approved\"]" "with the labels as they are"
expect_edits 2 "and isn't retried"
case "$LAST" in *"NOT fully undone"*) ok ;; *) bad "the message names the failed reversal: $LAST" ;; esac
new_case; echo "map(.headRefOid = \"$H2\")" > "$FIX/edit-1.jq"; echo add-only > "$FIX/edit-2.mode"; ra
expect .reversed false "a half-done reversal isn't a reversal"
new_case; echo "map(.headRefOid = \"$H2\")" > "$FIX/edit-1.jq"; echo drop-only > "$FIX/edit-2.mode"; ra
expect '[.reversed, .labels]' "[false,[$OTHER]]" "a reversal that only removed the approval"
new_case; echo "map(.headRefOid = \"$H2\")" > "$FIX/edit-1.jq"; echo lost-reply > "$FIX/edit-2.mode"; ra
expect .reversed true "a reversal that worked and reported failure"

new_case; echo 3 > "$FIX/view-fails-from"; ra
expect_result "LOOKUP_FAILED after-swap" 4 "the reread after the edit fails"
expect_edits 1 "and nothing more is written"
new_case; echo "map(.headRefOid = \"$H2\")" > "$FIX/edit-1.jq"; echo 4 > "$FIX/view-fails-from"; ra
expect_result "LOOKUP_FAILED after-swap" 4 "the reread after the reversal fails"
expect_edits 2 "after both edits"

new_case; echo 3 > "$FIX/view-empty-from"; ra
expect_result "LOOKUP_FAILED after-swap" 4 "an empty reread after the edit never reads as nothing written"
expect_edits 1 "and nothing more is written"
new_case; echo "map(.headRefOid = \"$H2\")" > "$FIX/edit-1.jq"; echo 4 > "$FIX/view-empty-from"; ra
expect_result "LOOKUP_FAILED after-swap" 4 "an empty reread after the reversal"
new_case; echo 2 > "$FIX/view-empty-from"; ra; unread pr-read "an empty reread before the edit"

echo "reapprove: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
