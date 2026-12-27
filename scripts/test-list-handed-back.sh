#!/usr/bin/env bash
# Regression matrix for fix-handed-back-prs' list-handed-back.sh and the
# shared handed-back-lib.sh. Offline and deterministic: a PATH shim replaces
# gh, serving canned JSON per endpoint through the caller's own --jq filter
# (so a wrong field name fails a test rather than silently matching
# nothing), while git runs for real against a bare scratch remote and real
# worktrees. The shim fails any call that isn't a read, and every run asserts
# that none was made.
#
# Two timelines are the real ones the skill was designed from:
# freeside-ai/freeside#3906 and #3908, whose swap events carry one second in
# either order.
#
# Set LIST_HANDED_BACK_SCRIPT to test a different copy of the script.
set -u
export DELEGATION_SHIM="$(cd "$(dirname "$0")" && pwd)/fixtures/delegation-api.sh"
export SRV

SCRIPT="${LIST_HANDED_BACK_SCRIPT:-$(cd "$(dirname "$0")/.." && pwd)/skills/fix-handed-back-prs/list-handed-back.sh}"
[ -f "$SCRIPT" ] || { echo "not found: $SCRIPT" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "jq is required" >&2; exit 1; }

# Every case builds in its own new directory under this one, so the only
# recursive removal is of the directory mktemp made.
TMP=$(mktemp -d) && TMP=$(cd "$TMP" && pwd -P) && [ -n "$TMP" ] || exit 1
trap 'rm -rf -- "${TMP:?}"' EXIT
# Run from scratch, outside any repository: a git -C "$var" whose var came
# back empty then fails instead of acting on the checkout this runs from.
cd "$TMP" || exit 1
DEAD="$TMP/dead"; SHIMD="$TMP/shim"
mkdir -p "$DEAD" "$SHIMD"
printf '#!/bin/sh\nexit 1\n' > "$DEAD/gh"
chmod +x "$DEAD/gh"

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

pass=0; fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*" >&2; }

H1=1111111111111111111111111111111111111111
H2=2222222222222222222222222222222222222222

RECORD_DEFAULT='  - **Mechanism:** `label`.
  - **Approval:** `approved`, added only by the approver; agents never
    add it.
  - **Hand-back:** `needs-rework`.
  - **Approver permission:** `write`.
  - **Reviewer:** `none`.'

case_no=0
new_repo() { # new_repo [record-body]: a fresh remote, clone, and fixtures
  local record="${1-$RECORD_DEFAULT}"
  case_no=$((case_no + 1))
  CASE="$TMP/case$case_no"
  SRV="$CASE/srv/owner/name.git" WORK="$CASE/work" SEED="$CASE/seed" WTS="$CASE/wt"
  export FIX="$CASE/fix"
  mkdir -p "$CASE/srv/owner" "$FIX" "$WTS"
  git init -q --bare -b main "$SRV"
  git init -q -b main "$SEED"
  {
    echo "# Project"; echo
    if [ -n "$record" ]; then
      echo "- **Land approved PRs by label.** This project has the following"
      echo "  landing record:"; echo
      printf '%s\n' "$record"; echo
    fi
    echo "## Other"
  } > "$SEED/AGENTS.md"
  git -C "$SEED" add AGENTS.md
  git -C "$SEED" commit -q -m seed
  git -C "$SEED" push -q "$SRV" main
  git clone -q "$SRV" "$WORK" 2>/dev/null
  : > "$FIX/calls.log"
  echo '{"default_branch":"main"}' > "$FIX/repo.json"
  echo '[]' > "$FIX/prs.json"
  echo '{"permission":"admin","role_name":"admin"}' > "$FIX/role-owner1.json"
}

cat > "$SHIMD/gh" <<'SHIMEOF'
#!/bin/bash
echo "$*" >> "$FIX/calls.log"
. "$DELEGATION_SHIM" "$SRV" "$@"
sub='' verb='' api='' jqval='' prev='' branch='' num=''
for a in "$@"; do
  case "$prev" in
    --jq) jqval="$a" ;;
    -f) case "$a" in branch=*) branch="${a#branch=}" ;; esac ;;
    view) num="$a" ;;
  esac
  case "$a" in
    pr|api) [ -z "$sub" ] && sub="$a" ;;
    list|view|edit) [ "$sub" = pr ] && [ -z "$verb" ] && verb="$a" ;;
    repos/*) [ -z "$api" ] && api="$a" ;;
  esac
  prev="$a"
done
fixture='' default=''
case "$sub:$verb:$api" in
  pr:list:*) fixture="$FIX/prs.json" ;;
  pr:view:*)
    if [ -f "$FIX/view-$num.json" ]; then
      fixture="$FIX/view-$num.json"
    else
      jq --argjson n "${num:-0}" '.[] | select(.number == $n)' "$FIX/prs.json" > "$FIX/one.json"
      if ! grep -q . "$FIX/one.json"; then
        echo "GraphQL: Could not resolve to a PullRequest with the number of $num." >&2; exit 1
      fi
      fixture="$FIX/one.json"
    fi ;;
  api::*/issues/*/timeline*)
    n="${api#*/issues/}"; n="${n%%/*}"; fixture="$FIX/timeline-$n.json"; default='[]' ;;
  api::*/issues/*/comments*)
    n="${api#*/issues/}"; n="${n%%/*}"; fixture="$FIX/comments-$n.json"; default='[]' ;;
  api::*/actions/runs*)
    fixture="$FIX/runs-$(printf '%s' "$branch" | tr / _).json"; default='{"workflow_runs":[]}' ;;
  api::*/collaborators/*/permission*)
    u="${api#*/collaborators/}"; u="${u%%/*}"
    fixture="$FIX/role-$u.json"; default='{"permission":"none","role_name":""}' ;;
  api::repos/owner/name) fixture="$FIX/repo.json" ;;
  *) echo "not a read: $*" >> "$FIX/writes.log"; exit 1 ;;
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
chmod +x "$SHIMD/gh"

# --- fixture builders ---

edit_json() { # edit_json <file> <default> <jq-args...>
  local f="$1" d="$2"; shift 2
  [ -f "$f" ] || echo "$d" > "$f"
  jq "$@" "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
pr_add() { # pr_add <num> <branch> <oid> [labels-json]
  local l='["needs-rework"]'; [ $# -lt 4 ] || l="$4"
  edit_json "$FIX/prs.json" '[]' --argjson n "$1" --arg b "$2" --arg o "$3" --argjson l "$l" \
    '. + [{number:$n, state:"OPEN", isDraft:false, baseRefName:"main", headRefName:$b, headRefOid:$o,
           isCrossRepository:false, createdAt:"2026-10-01T00:00:00Z", labels:($l | map({name:.}))}]'
}
pr_set() { edit_json "$FIX/prs.json" '[]' --argjson n "$1" "map(if .number == \$n then $2 else . end)"; }
event() { # event <num> <labeled|unlabeled> <at> <label> [actor]; actor "" is a deleted account
  edit_json "$FIX/timeline-$1.json" '[]' --arg e "$2" --arg at "$3" --arg l "$4" --arg a "${5-owner1}" \
    '. + [{event:$e, created_at:$at, label:{name:$l}, actor:(if $a == "" then null else {login:$a} end)}]'
}
force_pushed() { # force_pushed <num> <at> <oid>
  edit_json "$FIX/timeline-$1.json" '[]' --arg at "$2" --arg o "$3" \
    '. + [{event:"head_ref_force_pushed", created_at:$at, commit_id:$o, actor:{login:"owner1"}}]'
}
ci_run() { # ci_run <branch> <at> <oid> [head-repository]
  edit_json "$FIX/runs-$(printf '%s' "$1" | tr / _).json" '{"workflow_runs":[]}' --arg at "$2" --arg o "$3" --arg r "${4:-Owner/Name}" \
    '.workflow_runs += [{created_at:$at, head_sha:$o, head_repository:{full_name:$r}}]'
}
comment() { # comment <num> <at> <id> [login] [body]
  edit_json "$FIX/comments-$1.json" '[]' --arg at "$2" --arg i "$3" --arg u "${4-owner1}" --arg b "${5:-Handed back}" \
    '. + [{user:(if $u == "" then null else {login:$u} end), created_at:$at, html_url:("https://forge.test/c/" + $i), body:$b}]'
}
role() { echo "{\"permission\":\"$2\",\"role_name\":\"$2\"}" > "$FIX/role-$1.json"; }

# A PR a batch handed back: approved, CI on the head, comment, paired swap.
handed_back() { # handed_back <num> <branch> <oid>
  pr_add "$1" "$2" "$3"
  ci_run "$2" 2026-10-01T01:00:00Z "$3"
  event "$1" labeled 2026-10-02T00:00:00Z approved
  comment "$1" 2026-10-03T00:00:00Z "h$1"
  event "$1" unlabeled 2026-10-03T00:00:02Z approved
  event "$1" labeled 2026-10-03T00:00:02Z needs-rework
}

delegate() {
  local oid
  oid=$(printf 'format 1\ngeneration 3\nlanding %s\ncleanup %s\n' "$1" "$2" | git -C "$SRV" hash-object -w --stdin)
  git -C "$SRV" update-ref refs/land/delegation "$oid"
}
release() { # release <num> <head>: the delegate releases that PR for repair
  local c
  c=$(printf 'land transfer\n\nformat: 1\nrole: landing\npr: %s\nhead: %s\ngeneration: 3\nto: standalone\n' "$1" "$2" \
    | git -C "$SRV" commit-tree "$(git -C "$SRV" mktree < /dev/null)")
  git -C "$SRV" update-ref "refs/land/transfer/landing/$1" "$c"
}

# --- runner and assertions ---

RC=0 LAST="" JSON=""
result() { LAST=$(tail -n 1 "$TMP/out"); JSON="${LAST#* }"; JSON="${JSON#* }"; }
lh() { # lh <args...>: run from the work clone with the fixture shim
  (cd "$WORK" && PATH="$SHIMD:$PATH" bash "$SCRIPT" --repo owner/name "$@") > "$TMP/out" 2> "$TMP/err"
  RC=$?
  result
  if [ -e "$FIX/writes.log" ] || grep -qE -- '-X (POST|PUT|PATCH|DELETE)|--method|--input' "$FIX/calls.log"; then
    bad "a call that isn't a read was made: $(cat "$FIX/calls.log")"
  else ok; fi
}
field() { printf '%s' "$JSON" | jq -c "$1" 2>/dev/null; }
expect() { # expect <jq> <want> <desc>
  local got
  got=$(field "$1")
  if [ "$RC" -eq 0 ] && [ "$got" = "$2" ]; then ok; else bad "$3: $1 is '$got', want '$2' (exit $RC): $LAST"; fi
}
expect_listed() { expect '[.handed_back[].number]' "[$1]" "$2"; }
expect_left() { # expect_left <num> <reason> <desc> [detail-substring]
  local got detail
  got=$(field ".left_out[] | select(.number == $1) | .reason")
  detail=$(field ".left_out[] | select(.number == $1) | .detail")
  if [ "$RC" -eq 0 ] && [ "$got" = "\"$2\"" ] && [[ "$detail" == *"${4:-}"* ]] \
    && [ "$(field "[.handed_back[].number] | index($1)")" = null ]; then ok
  else bad "$3: #$1 reason '$got' ($detail), want '$2' ${4:-} (exit $RC): $LAST"; fi
}
expect_stop() { # expect_stop <guard> <desc>
  case "$LAST" in "STOP $1 "*) [ "$RC" -eq 2 ] && { ok; return; } ;; esac
  bad "$2: want STOP $1, got exit $RC: $LAST"
}
expect_lookup() { # expect_lookup <what> <desc>
  case "$LAST" in "LOOKUP_FAILED $1 "*) [ "$RC" -eq 4 ] && { ok; return; } ;; esac
  bad "$2: want LOOKUP_FAILED $1, got exit $RC: $LAST"
}

# --- arguments ---

new_repo
t() { # t <exit> <desc> <args...>, against a gh that fails every call
  local want="$1" desc="$2" got; shift 2
  (cd "$WORK" && PATH="$DEAD:$PATH" bash "$SCRIPT" "$@") >/dev/null 2>&1
  got=$?
  if [ "$got" -eq "$want" ]; then ok; else bad "($got != $want) $desc: $*"; fi
}
t 4 "a valid list reaches the forge read" --repo owner/name
t 4 "a valid named PR reaches the forge read" --repo owner/name --pr 7
t 64 "no arguments"
t 64 "missing repo" --pr 7
t 64 "unknown option" --repo owner/name --bogus x
t 64 "trailing bare option" --repo owner/name --pr
t 64 "repo extra segment" --repo a/b/c
t 64 "repo injection" --repo 'a/b?x=1'
t 64 "empty pr" --repo owner/name --pr ''
t 64 "pr leading zero" --repo owner/name --pr 07
t 64 "pr non-numeric" --repo owner/name --pr 7x
t 64 "first invalid pr is rejected before a second" --repo owner/name --pr 7x --pr 8
t 64 "second invalid pr is rejected" --repo owner/name --pr 8 --pr 08
t 64 "second empty pr is rejected" --repo owner/name --pr 8 --pr ''
t 64 "base remote leading hyphen" --repo owner/name --base-remote --upload-pack=/x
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
t 2 "unknown base remote" --repo owner/name --base-remote nosuch
(cd "$TMP" && PATH="$DEAD:$PATH" bash "$SCRIPT" --repo owner/name) > "$TMP/out" 2>/dev/null
RC=$?; result
expect_stop not-a-repo "outside a repository"
mkdir "$TMP/nogh"
for tool in dirname sed tr; do ln -s "$(command -v "$tool")" "$TMP/nogh/$tool"; done
(cd "$WORK" && PATH="$TMP/nogh" "$(command -v bash)" "$SCRIPT" --repo owner/name) >/dev/null 2>&1
if [ $? -eq 69 ]; then ok; else bad "a missing gh exits 69"; fi
git -C "$WORK" remote add mirror "$SRV"
lh; expect_stop remote-ambiguous "two remotes name the repository"
lh --base-remote mirror
expect .remote '"mirror"' "the override picks among them"

# --- the record ---

new_repo
git -C "$WORK" remote set-url origin "$CASE/srv/forker/name.git"
lh; expect_stop remote-unresolved "no remote names the repository"

new_repo ""
lh; expect_stop no-landing-record "no record"
new_repo "$(printf '%s\n' "$RECORD_DEFAULT" | sed 's/`label`/`queue`/')"
lh; expect_stop unsupported-mechanism "another mechanism"
new_repo "$(printf '%s\n' "$RECORD_DEFAULT" | sed 's/`write`/`read`/')"
lh; expect_stop bad-record "a permission below write"
new_repo "$(printf '%s\n' "$RECORD_DEFAULT" | sed '/Reviewer/d')"
lh; expect_stop bad-record "a missing Reviewer"
new_repo "$(printf '%s\n' "$RECORD_DEFAULT" | sed 's/`needs-rework`/`needs-rework,x`/')"
lh; expect_stop bad-record "a label name with a comma"
new_repo "$RECORD_DEFAULT
  - **Mechanism:** \`label\`."
lh; expect_stop bad-record "a duplicated key"

new_repo "$(printf '%s\n' "$RECORD_DEFAULT" | sed 's/`approved`/`ship-it`/; s/`needs-rework`/`redo`/')"
pr_add 1 feat/one "$H1" '["redo"]'
event 1 labeled 2026-10-02T00:00:00Z ship-it
event 1 unlabeled 2026-10-03T00:00:00Z ship-it
event 1 labeled 2026-10-03T00:00:00Z redo
pr_add 2 feat/two "$H2" '["needs-rework"]'
lh
expect_listed 1 "renamed labels come from the record"
expect .approval '"ship-it"' "the approval label is reported"
expect .hand_back '"redo"' "the hand-back label is reported"
expect .left_out '[]' "a label the record doesn't name is not in question"

# The fetched tip's record wins over the checkout's.
new_repo
handed_back 1 feat/one "$H1"
git -C "$WORK" checkout -q -b local
sed 's/needs-rework/other/' "$SEED/AGENTS.md" > "$WORK/AGENTS.md"
git -C "$WORK" commit -q -am local
lh
expect_listed 1 "the record is read at the default-branch tip"
expect .tip "\"$(git -C "$SRV" rev-parse main)\"" "the fetched tip is reported"
expect .approval_rule '"`approved`, added only by the approver; agents never add it."' "the record's approval wording is reported"
git -C "$SEED" commit -q --allow-empty -m more
git -C "$SEED" push -q "$SRV" main
lh
expect .tip "\"$(git -C "$SRV" rev-parse main)\"" "a moved tip is fetched"

new_repo
ALONE="$CASE/alone/fix-handed-back-prs"
mkdir -p "$ALONE" "$CASE/bare/fix-handed-back-prs"
cp "$(dirname "$SCRIPT")/"*.sh "$ALONE/"
cp "$SCRIPT" "$CASE/bare/fix-handed-back-prs/"
(cd "$WORK" && PATH="$SHIMD:$PATH" bash "$ALONE/list-handed-back.sh" --repo owner/name) > "$TMP/out" 2>/dev/null
RC=$?; result
expect_lookup record "land-approved-prs is not installed beside the skill"
(cd "$WORK" && PATH="$SHIMD:$PATH" bash "$CASE/bare/fix-handed-back-prs/list-handed-back.sh" --repo owner/name) > "$TMP/out" 2>/dev/null
RC=$?; result
expect_lookup lib "the shared library is missing"

# --- which PRs qualify ---

new_repo
handed_back 1 feat/one "$H1"
pr_add 2 feat/two "$H2" '[]'
pr_add 3 feat/three "$H2" '["approved"]'
lh
expect_listed 1 "a handed-back PR is listed"
expect .left_out '[]' "an unnamed PR without the hand-back label is not reported"
expect '.handed_back[0] | [.handed_back_at, .approval_removed_at, .handed_back_by, .approved_by]' \
  '["2026-10-03T00:00:02Z","2026-10-03T00:00:02Z","owner1","owner1"]' "the swap's facts"
expect '.handed_back[0] | [.head_branch, .head_oid, .head_at_handback, .head_moved]' \
  "[\"feat/one\",\"$H1\",\"$H1\",false]" "the head's facts"
expect '.handed_back[0].labels' '["needs-rework"]' "a handed-back PR carries its labels"
lh --pr 2; expect_left 2 no-hand-back-label "a named PR without the label is left out with its reason"
lh --pr 3; expect_left 3 no-hand-back-label "a named approved PR is left out"
lh --pr 1; expect_listed 1 "a named PR that qualifies"
lh --pr 99; expect_lookup pr-read "a PR that doesn't exist"

lh --pr 1 --pr 2
expect_listed 1 "a multi-PR call keeps the qualifying PR"
expect_left 2 no-hand-back-label "a multi-PR call keeps the left-out PR with its reason"
expect '.left_out[0] | [.state, .head_oid, .labels]' "[\"OPEN\",\"$H2\",[]]" \
  "a left-out PR in a multi-PR call carries its state, head, and labels"

lh --pr 1 --pr 99
expect_lookup pr-read "a failed second named PR fails the whole call"
if [[ "$(field .detail)" == *99* ]]; then ok
else bad "failed second named PR detail omits 99: $LAST"; fi
if grep -q '^OK list ' "$TMP/out"; then bad "a failed multi-PR call emitted OK list"
else ok; fi

new_repo
handed_back 1 feat/one "$H1"
handed_back 2 feat/two "$H2"
pr_add 3 feat/three "$H1" '[]'
pr_add 4 feat/four "$H2" '["approved"]'
: > "$FIX/calls.log"
lh --pr 4 --pr 2 --pr 3 --pr 1 --pr 2 --pr 4
expect_listed 2,1 "named qualifying PRs preserve order and skip exact repeats"
expect '[.left_out[].number]' '[4,3]' "named left-out PRs preserve order and skip exact repeats"
if [ "$(grep -c '^api repos/owner/name ' "$FIX/calls.log")" -eq 1 ]; then ok
else bad "multi-PR call read the default branch more than once: $(cat "$FIX/calls.log")"; fi
if [ "$(grep -c '^pr view ' "$FIX/calls.log")" -eq 4 ]; then ok
else bad "multi-PR call did not view each distinct PR once: $(cat "$FIX/calls.log")"; fi

jq '.[] | select(.number == 3)' "$FIX/prs.json" > "$FIX/view-2.json"
lh --pr 1 --pr 2
expect_lookup pr-read "a second reply with the wrong PR number fails"
if grep -q '^OK list ' "$TMP/out"; then bad "wrong-number second reply emitted OK list"
else ok; fi

jq '.[] | select(.number == 2 or .number == 1)' "$FIX/prs.json" > "$FIX/view-2.json"
lh --pr 1 --pr 2
expect_lookup pr-read "a multi-row reply for a named PR fails"
if grep -q '^OK list ' "$TMP/out"; then bad "multi-row reply emitted OK list"
else ok; fi

: > "$FIX/view-2.json"
lh --pr 1 --pr 2
expect_lookup pr-read "an empty reply for a second named PR fails"
if [[ "$(field .detail)" == *2* ]]; then ok
else bad "empty reply detail omits PR 2: $LAST"; fi
if grep -q '^OK list ' "$TMP/out"; then bad "empty reply emitted OK list"
else ok; fi
rm -f "$FIX/view-2.json"

new_repo
handed_back 1 feat/one "$H1"; pr_set 1 '.labels += [{name:"approved"}]'
lh; expect_left 1 approval-present "both labels"
expect '.left_out[0] | [.state, .head_oid, .labels]' "[\"OPEN\",\"$H1\",[\"needs-rework\",\"approved\"]]" \
  "a left-out PR carries its state, head, and labels"
if [[ "$(field .read_at)" =~ ^\"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\"$ ]]; then ok
else bad "read_at is a UTC time to the second: $LAST"; fi
pr_set 1 '.state = "CLOSED"'
lh --pr 1; expect_left 1 pr-not-open "a closed PR" CLOSED
expect '.left_out[0].state' '"CLOSED"' "a closed PR's state is reported"
pr_set 1 '.state = "MERGED"'
lh --pr 1; expect_left 1 pr-not-open "a merged PR" MERGED
expect '.left_out[0].state' '"MERGED"' "a merged PR's state is reported"
pr_set 1 '.labels += [{name:"area: \"x\""}]'
lh --pr 1
expect '.left_out[0].labels' '["needs-rework","approved","area: \"x\""]' "a label holding a quote round-trips"

new_repo
handed_back 1 feat/one "$H1"
pr_set 1 '.isDraft = true | .baseRefName = "feat/parent"'
lh
expect '.handed_back[0] | [.draft, .base]' '[true,"feat/parent"]' "a draft and a stacked base are reported, not refused"

new_repo
handed_back 1 feat/one "$H1"; pr_set 1 '.isCrossRepository = true'
git -C "$WORK" branch feat/one
lh
expect '.handed_back[0] | [.cross_repository, .head_at_handback, .local_tip, .worktree]' '[true,null,null,null]' \
  "a fork head is reported, and a same-named branch here is not its branch"

# --- the paired swap ---

# The real events, in the forge's order.
new_repo
pr_add 3906 fix/open-block-hold-waits 6437b673da7da6cfee5a1860dfc2fce96b6167fb
pr_set 3906 '.createdAt = "2026-11-30T06:18:06Z"'
ci_run fix/open-block-hold-waits 2026-11-30T06:18:10Z 6437b673da7da6cfee5a1860dfc2fce96b6167fb
event 3906 labeled 2026-11-30T15:24:49Z approved
comment 3906 2026-11-30T15:51:49Z 3906
event 3906 unlabeled 2026-11-30T15:51:51Z approved
event 3906 labeled 2026-11-30T15:51:51Z needs-rework
pr_add 3908 fix/keep-refusal-hold 9a42a814d260569ad6081ffed5f66f98f4e683ec
pr_set 3908 '.createdAt = "2026-11-30T06:46:20Z"'
ci_run fix/keep-refusal-hold 2026-11-30T06:46:24Z 22d38120c8ee70381587c89dfe41192ddb444bb7
event 3908 labeled 2026-11-30T15:25:06Z approved
force_pushed 3908 2026-11-30T16:14:53Z 9a42a814d260569ad6081ffed5f66f98f4e683ec
ci_run fix/keep-refusal-hold 2026-11-30T16:14:58Z 9a42a814d260569ad6081ffed5f66f98f4e683ec
comment 3908 2026-11-30T16:46:23Z 3908
event 3908 unlabeled 2026-11-30T16:46:25Z approved
event 3908 labeled 2026-11-30T16:46:25Z needs-rework
lh
expect_listed 3906,3908 "the two real hand-backs qualify"
expect '[.handed_back[] | [.head_moved, .comment_url]]' \
  '[[false,"https://forge.test/c/3906"],[false,"https://forge.test/c/3908"]]' "their heads and comments"

swap_case() { # swap_case <removed-at> <added-at>: a PR with that swap
  new_repo
  pr_add 1 feat/one "$H1"
  event 1 labeled 2026-10-02T00:00:00Z approved
  if [[ "$1" > "$2" ]]; then
    event 1 labeled "$2" needs-rework; event 1 unlabeled "$1" approved
  else
    event 1 unlabeled "$1" approved; event 1 labeled "$2" needs-rework
  fi
  lh
}
swap_case 2026-10-03T00:00:05Z 2026-10-03T00:00:00Z
expect_listed 1 "the removal may follow the hand-back"
swap_case 2026-10-03T00:00:00Z 2026-10-03T00:01:00Z
expect_listed 1 "60 seconds apart pairs"
swap_case 2026-10-03T00:00:00Z 2026-10-03T00:01:01Z
expect_left 1 no-paired-swap "61 seconds apart doesn't pair" "within 60 seconds"
swap_case 2026-10-03T00:01:01Z 2026-10-03T00:00:00Z
expect_left 1 no-paired-swap "61 seconds apart the other way doesn't pair" "within 60 seconds"

app_swap() { # app_swap <first-event> <second-event-at>: an App's swap that starts at 00:00:00
  new_repo
  pr_add 1 feat/one "$H1"
  event 1 labeled 2026-10-02T00:00:00Z approved
  case "$1" in
    removal)
      event 1 unlabeled 2026-10-03T00:00:00Z approved 'landing-app[bot]'
      event 1 labeled "$2" needs-rework 'landing-app[bot]' ;;
    addition)
      event 1 labeled 2026-10-03T00:00:00Z needs-rework 'landing-app[bot]'
      event 1 unlabeled "$2" approved 'landing-app[bot]' ;;
  esac
  lh
}
for first in removal addition; do
  app_swap "$first" 2026-10-03T00:01:00Z
  expect_listed 1 "an App's split requests 60 seconds apart, $first first"
  expect '.handed_back[0].handed_back_by' '"landing-app[bot]"' "and the App is named"
  app_swap "$first" 2026-10-03T00:01:01Z
  expect_left 1 no-paired-swap "an App's split requests 61 seconds apart, $first first" "within 60 seconds"
done
app_swap removal 2026-10-03T06:00:00Z
comment 1 2026-10-03T00:00:00Z late 'landing-app[bot]' 'Handed back: the label follows'
lh; expect_left 1 no-paired-swap "a label hours late, with a comment that announced it" "within 60 seconds"

new_repo
handed_back 1 feat/one "$H1"
event 1 unlabeled 2026-10-04T00:00:00Z needs-rework
event 1 labeled 2026-10-04T00:00:05Z approved
event 1 unlabeled 2026-10-05T00:00:00Z approved 'landing-app[bot]'
event 1 labeled 2026-10-05T00:02:00Z needs-rework 'landing-app[bot]'
lh; expect_left 1 no-paired-swap "an older pair behind a newer, unpaired hand-back" "within 60 seconds"

new_repo
pr_add 1 feat/one "$H1"
event 1 unlabeled 2026-10-03T00:00:00Z approved
event 1 labeled 2026-10-03T00:00:10Z approved
event 1 labeled 2026-10-03T00:00:20Z needs-rework
lh; expect_left 1 no-paired-swap "an approval added only after the removal" "after the removal"

new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-02T00:00:00Z approved
event 1 labeled 2026-10-03T00:00:00Z needs-rework
event 1 unlabeled 2026-10-03T00:00:00Z approved
lh; expect_listed 1 "the same second with the hand-back first"

new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-02T00:00:00Z approved
event 1 unlabeled 2026-10-03T00:00:00Z approved owner1
event 1 labeled 2026-10-03T00:00:00Z needs-rework someone
lh; expect_left 1 no-paired-swap "two actors don't pair" "someone added needs-rework"

new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-02T00:00:00Z approved
event 1 unlabeled 2026-10-03T00:00:00Z approved ""
event 1 labeled 2026-10-03T00:00:00Z needs-rework ""
lh; expect_left 1 no-paired-swap "two deleted accounts are not one actor" "is gone"

new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-03T00:00:00Z needs-rework
lh; expect_left 1 no-paired-swap "a label added by hand" "did not remove approved"

new_repo
pr_add 1 feat/one "$H1"
lh; expect_left 1 no-paired-swap "a label with no event" "no event added needs-rework"

new_repo
pr_add 1 feat/one "$H1"
event 1 unlabeled 2026-10-03T00:00:00Z approved
event 1 labeled 2026-10-03T00:00:00Z needs-rework
lh; expect_left 1 no-paired-swap "a removal with no earlier approval" "no event added the approved label"

new_repo
pr_add 1 feat/one "$H1"
event 1 unlabeled 2026-10-03T00:00:00Z approved
event 1 labeled 2026-10-03T00:00:00Z needs-rework
event 1 labeled 2026-10-03T00:00:30Z approved
lh; expect_left 1 no-paired-swap "an approval added after the removal is a later word" "after the removal"

approver_case() { # approver_case <role-or-empty>
  new_repo
  [ -z "$1" ] || role helper "$1"
  pr_add 1 feat/one "$H1"
  event 1 labeled 2026-10-02T00:00:00Z approved helper
  event 1 unlabeled 2026-10-03T00:00:00Z approved
  event 1 labeled 2026-10-03T00:00:00Z needs-rework
  lh
}
approver_case triage
expect_left 1 no-paired-swap "an approval added below the permission" "permission is triage, below the recorded write"
approver_case ""
expect_left 1 no-paired-swap "an approval added by a non-collaborator" "permission is none"
approver_case write
expect_listed 1 "an approval added at the permission"
expect '.handed_back[0].approved_by' '"helper"' "the approver is reported"

# The last approval before the removal is the one removed.
new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-02T00:00:00Z approved owner1
event 1 unlabeled 2026-10-02T01:00:00Z approved owner1
event 1 labeled 2026-10-02T02:00:00Z approved intruder
event 1 unlabeled 2026-10-03T00:00:00Z approved
event 1 labeled 2026-10-03T00:00:00Z needs-rework
lh; expect_left 1 no-paired-swap "the latest approval decides" "added by intruder"

new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-02T00:00:00Z approved ""
event 1 unlabeled 2026-10-03T00:00:00Z approved
event 1 labeled 2026-10-03T00:00:00Z needs-rework
lh; expect_left 1 no-paired-swap "an approval by a deleted account" "is gone"

# An older paired swap doesn't vouch for a label added by hand later.
new_repo
handed_back 1 feat/one "$H1"
event 1 unlabeled 2026-10-04T00:00:00Z needs-rework
event 1 labeled 2026-10-05T00:00:00Z needs-rework
lh; expect_left 1 no-paired-swap "only the latest hand-back event counts" "2026-10-05"

# An approval added again and withdrawn is a later word than the pair.
new_repo
handed_back 1 feat/one "$H1"
event 1 labeled 2026-10-04T00:00:00Z approved
event 1 unlabeled 2026-10-05T00:00:00Z approved
lh; expect_left 1 no-paired-swap "a later approval, withdrawn" "after the removal"

# reapprove.sh's undone swap is a pair too, newer than the foreign push.
new_repo
handed_back 1 feat/one "$H1"; pr_set 1 ".headRefOid = \"$H2\""
event 1 unlabeled 2026-10-04T00:00:00Z needs-rework
event 1 labeled 2026-10-04T00:00:00Z approved
event 1 unlabeled 2026-10-04T00:09:00Z approved
event 1 labeled 2026-10-04T00:09:00Z needs-rework
ci_run feat/one 2026-10-04T00:00:03Z "$H2"
lh
expect '.handed_back[0] | [.head_at_handback, .head_moved, .head_at_approval, .swap_undone]' '[null,null,null,true]' "an undone swap vouches for no head"
# The push can come before the edit that the undoing follows.
new_repo
handed_back 1 feat/one "$H1"; pr_set 1 ".headRefOid = \"$H2\""
ci_run feat/one 2026-10-04T00:00:00Z "$H2"
event 1 unlabeled 2026-10-04T00:00:01Z needs-rework
event 1 labeled 2026-10-04T00:00:01Z approved
event 1 unlabeled 2026-10-04T00:00:05Z approved
event 1 labeled 2026-10-04T00:00:05Z needs-rework
lh
expect '.handed_back[0] | [.head_at_handback, .head_moved, .head_at_approval, .swap_undone]' '[null,null,null,true]' "a push just before the undone swap"
# A first approval that a batch hands back at once is an ordinary hand-back.
new_repo
pr_add 1 feat/one "$H1"
ci_run feat/one 2026-10-01T01:00:00Z "$H1"
event 1 labeled 2026-10-03T00:00:00Z approved
event 1 unlabeled 2026-10-03T00:05:00Z approved
event 1 labeled 2026-10-03T00:05:00Z needs-rework
lh
expect '.handed_back[0] | [.head_at_handback, .head_moved, .swap_undone]' "[\"$H1\",false,false]" "a short first approval"
# So is a re-approval that a batch takes ten minutes to hand back.
new_repo
handed_back 1 feat/one "$H1"
event 1 unlabeled 2026-10-04T00:00:00Z needs-rework
event 1 labeled 2026-10-04T00:00:00Z approved
event 1 unlabeled 2026-10-04T00:10:01Z approved
event 1 labeled 2026-10-04T00:10:01Z needs-rework
lh
expect '.handed_back[0].swap_undone' false "a longer re-approval"

# A second hand-back after a re-approval.
new_repo
handed_back 1 feat/one "$H1"
event 1 unlabeled 2026-10-04T00:00:00Z needs-rework
event 1 labeled 2026-10-04T00:00:00Z approved
event 1 unlabeled 2026-10-05T00:00:00Z approved
event 1 labeled 2026-10-05T00:00:01Z needs-rework
lh
expect '.handed_back[0].handed_back_at' '"2026-10-05T00:00:01Z"' "the latest swap is the one reported"

# --- the comment ---

comment_case() { # comment_case <comment-at> [login]
  new_repo
  pr_add 1 feat/one "$H1"
  event 1 labeled 2026-10-02T00:00:00Z approved
  event 1 unlabeled 2026-10-03T01:00:00Z approved
  event 1 labeled 2026-10-03T01:00:00Z needs-rework
  comment 1 "$1" c1 "${2-owner1}" 'SECRET BODY'
  lh
}
comment_case 2026-10-03T00:50:00Z
expect '.handed_back[0].comment_url' '"https://forge.test/c/c1"' "10 minutes before counts"
if grep -q 'SECRET BODY' "$TMP/out" "$TMP/err"; then bad "the comment's body was printed"; else ok; fi
comment_case 2026-10-03T00:49:59Z
expect '.handed_back[0].comment_url' null "over 10 minutes before doesn't"
comment_case 2026-10-03T01:00:01Z
expect '.handed_back[0].comment_url' null "after the swap doesn't"
comment_case 2026-10-03T00:59:00Z someone
expect '.handed_back[0].comment_url' null "another account's doesn't"
comment_case 2026-10-03T00:59:00Z ""
expect '.handed_back[0].comment_url' null "a deleted account's doesn't"
comment_case 2026-10-03T00:55:00Z
comment 1 2026-10-03T00:59:00Z c2; comment 1 2026-10-03T00:57:00Z c3
lh
expect '.handed_back[0].comment_url' '"https://forge.test/c/c2"' "the latest in the window wins"
echo comments > "$FIX/fail"
lh; expect_lookup comments "unreadable comments are not a missing comment"

# --- the head ---

new_repo
handed_back 1 feat/one "$H1"; pr_set 1 ".headRefOid = \"$H2\""
lh
expect '.handed_back[0] | [.head_at_handback, .head_moved]' "[\"$H1\",true]" "a plain push after the hand-back"
new_repo
handed_back 1 feat/one "$H1"; force_pushed 1 2026-10-04T00:00:00Z "$H2"; force_pushed 1 2026-10-04T01:00:00Z "$H1"
lh
expect '.handed_back[0].head_moved' true "a force-push away and back"
new_repo
handed_back 1 feat/one "$H2"; force_pushed 1 2026-10-01T02:00:00Z "$H1"; pr_set 1 ".headRefOid = \"$H1\""
lh
expect '.handed_back[0] | [.head_at_handback, .head_moved]' "[\"$H1\",false]" "a force-push before the hand-back is its head"
new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-02T00:00:00Z approved
event 1 unlabeled 2026-10-03T00:00:00Z approved
event 1 labeled 2026-10-03T00:00:00Z needs-rework
ci_run feat/one 2026-09-20T00:00:00Z "$H1"
ci_run feat/one 2026-10-01T01:00:00Z "$H1" stranger/name
lh
expect '.handed_back[0] | [.head_at_handback, .head_moved]' '[null,null]' "an older PR's run and a fork's run are no evidence"
force_pushed 1 2026-10-04T00:00:00Z "$H1"
lh
expect '.handed_back[0].head_moved' true "a later force-push moved an unknown head"
new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-02T00:00:00Z approved
event 1 unlabeled 2026-10-03T00:00:02Z approved
event 1 labeled 2026-10-03T00:00:02Z needs-rework
ci_run feat/one 2026-10-03T00:00:02Z "$H1"
lh
expect '.handed_back[0].head_moved' false "evidence in the swap's own second counts"

for what in timeline:timeline actions/runs:actions-runs collaborators:permission; do
  new_repo
  handed_back 1 feat/one "$H1"
  echo "${what%%:*}" > "$FIX/fail"
  lh; expect_lookup "${what#*:}" "a failed ${what%%:*} read"
done
new_repo
echo list > "$FIX/fail"; lh; expect_lookup pr-list "a failed PR list"
new_repo
pr_add 1 feat/one abc
lh; expect_lookup pr-read "an abbreviated head"
new_repo
jq -n '[range(1; 1001) | {number:., state:"OPEN", isDraft:false, baseRefName:"main", headRefName:"b", headRefOid:("1" * 40),
  isCrossRepository:false, createdAt:"2026-10-01T00:00:00Z", labels:[]}]' > "$FIX/prs.json"
lh; expect_lookup pr-list "a list that may be cut short"

# A push after the approval and before the hand-back is in neither answer
# about the hand-back's own head.
new_repo
handed_back 1 feat/one "$H1"; pr_set 1 ".headRefOid = \"$H2\""
ci_run feat/one 2026-10-02T12:00:00Z "$H2"
lh
expect '.handed_back[0] | [.head_at_approval, .head_at_handback, .head_moved]' "[\"$H1\",\"$H2\",false]" "a push between the approval and the hand-back"
expect '.handed_back[0].approved_at' '"2026-10-02T00:00:00Z"' "the removed approval's time"
new_repo
pr_add 1 feat/one "$H1"
event 1 labeled 2026-10-02T00:00:00Z approved
event 1 unlabeled 2026-10-03T00:00:00Z approved
event 1 labeled 2026-10-03T00:00:00Z needs-rework
lh
expect '.handed_back[0].head_at_approval' null "no evidence at the approval"

# --- the worktree ---

wt_repo() { # PR 1 whose branch exists here and on the remote
  new_repo
  git -C "$SEED" checkout -q -b feat/one
  echo one > "$SEED/one"; git -C "$SEED" add one; git -C "$SEED" commit -q -m one
  git -C "$SEED" push -q "$SRV" feat/one
  git -C "$WORK" fetch -q origin
  git -C "$WORK" branch -q feat/one origin/feat/one
  OID=$(git -C "$SRV" rev-parse feat/one)
  handed_back 1 feat/one "$OID"
  WT="$WTS/one"
}
expect_wt() { expect ".handed_back[0].worktree | $1" "$2" "$3"; }

wt_repo
lh
expect '.handed_back[0] | [.worktree, .local_tip, .local_tip_seen]' "[null,\"$OID\",true]" "a local branch with no worktree"
git -C "$WORK" branch -q -D feat/one
lh
expect '.handed_back[0] | [.worktree, .local_tip, .local_tip_seen]' '[null,null,null]' "no local branch"

wt_repo
git -C "$WORK" worktree add -q "$WT" feat/one
lh
expect_wt '[.path, .missing, .dirty, .locked, .paused]' "[\"$WT\",false,false,false,null]" "a clean worktree"
echo x > "$WT/new"
lh; expect_wt .dirty true "an untracked file is dirty"
git -C "$WT" config status.showUntrackedFiles no
lh; expect_wt .dirty true "a setting that hides untracked files doesn't hide them here"
wt_repo
git -C "$WORK" worktree add -q "$WT" feat/one
echo x >> "$WT/one"
lh; expect_wt .dirty true "a changed file is dirty"
wt_repo
git -C "$WORK" worktree add -q "$WT" feat/one
git -C "$WORK" worktree lock --reason 'session 9' "$WT"
lh; expect_wt .locked true "a locked worktree"
wt_repo
git -C "$WORK" worktree add -q "$WT" feat/one
mv "$WT" "$WT.elsewhere"
lh; expect_wt '[.path, .missing, .dirty]' "[\"$WT\",true,null]" "a worktree whose directory is gone"

wt_repo
git -C "$WORK" worktree add -q "$WT" feat/one
git -C "$WT" commit -q --allow-empty -m unpushed
lh
expect '.handed_back[0].local_tip_seen' false "a local commit the forge never saw"
wt_repo
git -C "$WORK" branch -q -f feat/one origin/main
ci_run feat/one 2026-10-01T00:30:00Z "$(git -C "$SRV" rev-parse main)"
lh
expect '.handed_back[0].local_tip_seen' true "an earlier head in the PR's evidence"

wt_repo
git -C "$WORK" worktree add -q "$WT" feat/one
rm -- "$WT/.git"
lh; expect_wt '[.path, .missing, .dirty]' "[\"$WT\",true,null]" "a worktree without its .git"
# Nested in the primary checkout, git would answer for the primary instead.
wt_repo
echo /nested > "$WORK/.git/info/exclude"
git -C "$WORK" worktree add -q "$WORK/nested" feat/one
rm -- "$WORK/nested/.git"
lh; expect_wt '[.missing, .dirty]' "[true,null]" "a nested worktree without its .git isn't the primary"
wt_repo
git -C "$WORK" worktree add -q --detach "$WT" main
rm -- "$WT/.git"
lh; expect_listed 1 "an unrelated broken worktree doesn't fail the list"

# Paused operations. A rebase and a bisect detach HEAD, so git no longer
# lists the worktree under its branch.
paused_repo() {
  wt_repo
  git -C "$SEED" checkout -q main; echo two > "$SEED/one"
  git -C "$SEED" add one; git -C "$SEED" commit -q -m two; git -C "$SEED" push -q "$SRV" main
  git -C "$WORK" fetch -q origin
  git -C "$WORK" worktree add -q "$WT" feat/one
}
paused_repo; git -C "$WT" rebase -q origin/main >/dev/null 2>&1
lh; expect_wt '[.path, .paused]' "[\"$WT\",\"rebase-merge\"]" "a paused rebase is found by the branch it returns to"
paused_repo; git -C "$WT" rebase -q --apply origin/main >/dev/null 2>&1
lh; expect_wt '[.path, .paused]' "[\"$WT\",\"rebase-apply\"]" "a paused apply rebase"
paused_repo; mkdir "$(git -C "$WT" rev-parse --git-path sequencer)"
lh; expect_wt .paused '"sequencer"' "a series stopped between its steps"
paused_repo; git -C "$WT" merge -q origin/main >/dev/null 2>&1
lh; expect_wt '[.path, .paused]' "[\"$WT\",\"MERGE_HEAD\"]" "a paused merge"
paused_repo
git -C "$WT" bisect start >/dev/null 2>&1
git -C "$WT" checkout -q --detach
lh; expect_wt '[.path, .paused]' "[\"$WT\",\"BISECT_START\"]" "a bisect is found by the branch it returns to"

# A path and a branch with awkward bytes round-trip.
new_repo
git -C "$WORK" branch 'feat/é"q'
WT="$WTS/a
b \"c\""
git -C "$WORK" worktree add -q "$WT" 'feat/é"q'
handed_back 1 'feat/é"q' "$H1"
lh
if [ "$(printf '%s' "$JSON" | jq -j '.handed_back[0].worktree.path')" = "$WT" ]; then ok; else bad "a path with a newline: $LAST"; fi
expect '.handed_back[0].head_branch' '"feat/é\"q"' "a UTF-8 branch with a quote"
expect '.handed_back[0].local_tip_seen' false "its tip was never pushed"

# Nothing is written to the clone but the fetched default branch.
wt_repo
git -C "$WORK" worktree add -q "$WT" feat/one
state() { git -C "$WORK" for-each-ref; git -C "$WORK" worktree list; git -C "$SRV" for-each-ref; }
before=$(state)
lh
if [ "$before" = "$(state)" ]; then ok; else bad "a ref or a worktree changed"; fi

# --- delegated roles ---

ROLES='[.delegation_format, .generation, .landing, .cleanup]'
new_repo
handed_back 1 feat/one "$H1"
lh; expect "$ROLES" '[1,null,"standalone","standalone"]' "no delegation record reads as both standalone"
expect '.handed_back[0].repair_slot' null "and a hand-back needs no slot"
delegate standalone 'delegated freeside'
lh; expect "$ROLES" '[1,3,"standalone","delegated"]' "cleanup alone delegated"
expect '.handed_back[0].repair_slot' null "and a hand-back still needs no slot"
delegate 'delegated freeside' standalone
handed_back 2 feat/two "$H2"
handed_back 3 feat/three "$H1"
release 1 "$H1"; release 2 "$H1"
lh; expect "$ROLES" '[1,3,"delegated","standalone"]' "landing alone delegated"
expect '[.handed_back[] | [.number, .repair_slot]]' '[[1,"released"],[2,"stale"],[3,"missing"]]' "each hand-back's slot"
delegate 'delegated Freeside' standalone
lh; expect_stop bad-delegation "a delegation record with a bad name"

echo "list-handed-back: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
