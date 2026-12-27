# shellcheck shell=bash
# handed-back-lib.sh: the read helpers list-handed-back.sh and reapprove.sh
# share. Sourced, never run. It reads the forge and fetches the default
# branch; it writes nothing to the forge.
#
# The reporting, forge-read, remote, role, and CI-read helpers are copies of
# land-approved-prs' own (list-ready.sh and land.sh), so both skills answer
# the same question the same way. Change a copy only with its original.
#
# The caller sets REPO (owner/name) and BASE_REMOTE_OPT (empty or a remote
# name) and sources this file. Sourcing creates the temporary files and sets
# the EXIT trap that removes them. It exports:
#   open_record        Resolves the remote, fetches the default branch, and
#                      reads the landing record at its tip. Sets REMOTE,
#                      DEFAULT, TIP, APPROVAL, HANDBACK, PERMISSION,
#                      PERMISSION_RANK, REVIEWER, and MARKER, and the
#                      DELEGATION_* variables of merge-cleanup's
#                      delegation-record.sh.
#   read_roles         Reads which branch is the default, fetches it, and
#                      rereads only the delegation record. Sets DEFAULT, TIP,
#                      and DELEGATION_*.
#   read_pr <num>      Sets PR_STATE, PR_HEAD, PR_BRANCH, PR_BASE, PR_DRAFT,
#                      PR_CROSS, PR_CREATED, and PR_LABELS.
#   check_handed_back  Applies the four qualifying tests to the last
#                      read_pr. Sets REASON (empty when the PR qualifies),
#                      DETAIL, and the SWAP_* variables.
#   read_repair_slot <head>
#                      Reads who may rework the last read_pr's PR at <head>.
#                      Sets REPAIR_SLOT to empty while landing is standalone,
#                      else to released, missing, or stale by the PR's
#                      landing transfer record, and SLOT_DETAIL to the reason
#                      it isn't released.
#   labels_json        Prints the last read_pr's PR_LABELS as a JSON array
#                      of names, each escaped by json_escape.
#   actor_role, ci_read, json_escape, stop, lookup_failed, gh_read
#                      As their originals.

# --- reporting -------------------------------------------------------------

# Control bytes encode as \u00XX and every other byte passes through, so a
# UTF-8 branch name or label stays itself and the result line stays valid
# JSON.
json_escape() {
  local LC_ALL=C s="$1" out="" c i o
  for (( i = 0; i < ${#s}; i++ )); do
    c="${s:i:1}"
    case "$c" in
      \\) out+='\\' ;;
      \") out+='\"' ;;
      *)
        o=$(( $(printf '%d' "'$c") & 255 ))
        if [ "$o" -lt 32 ] || [ "$o" -eq 127 ]; then out+=$(printf '\\u%04x' "$o")
        else out+="$c"; fi ;;
    esac
  done
  printf '%s' "$out"
}
stop() { # stop <guard> <detail> [extra-json-fields]
  echo "STOP $1 {\"detail\":\"$(json_escape "$2")\"${3:+,$3}}"
  exit 2
}
lookup_failed() { # lookup_failed <what> <detail>
  local excerpt="" extra=""
  [ -s "${GH_ERR:-}" ] && excerpt=$(tr -d '\0' < "$GH_ERR" | head -c 300)
  [ -z "$excerpt" ] || extra=",\"stderr\":\"$(json_escape "$excerpt")\""
  echo "LOOKUP_FAILED $1 {\"detail\":\"$(json_escape "$2")\"$extra}"
  exit 4
}

# Forge reads keep gh's stderr here so lookup_failed can quote why a read
# failed. head, not tail: gh's summary line comes first, before any body.
# GH_OUT holds one attempt's output, so a retry never follows a failed
# attempt's partial output (a page of a paginated read, an error body).
GH_ERR=$(mktemp) || lookup_failed tmp "mktemp failed"
GH_OUT=$(mktemp) || { rm -f -- "$GH_ERR"; lookup_failed tmp "mktemp failed"; }
trap 'rm -f -- "$GH_ERR" "$GH_OUT"' EXIT
TMPD=$(mktemp -d) || lookup_failed tmp "mktemp failed"
trap 'rm -rf -- "$TMPD" "$GH_ERR" "$GH_OUT"' EXIT
# Go's http2debug trace prints the Authorization header unredacted. Drop
# that one setting and keep any other GODEBUG setting gh may rely on. Go
# turns the trace on when GODEBUG merely contains http2debug=1 or =2, so
# drop every element that mentions it, however it is spaced or nested.
GH_GODEBUG=$(printf '%s' "${GODEBUG:-}" | sed -E 's/(^|,)[^,]*http2debug[^,]*//g; s/^,//')
# Is the failure in GH_ERR an answer rather than a blip? gh exits 1 for
# every failure and names the HTTP status only in its stderr: gh api as
# "gh: Not Found (HTTP 404)", gh pr as "HTTP 401: Bad credentials (url)",
# and a GraphQL lookup of something absent as "GraphQL: Could not resolve
# to ...". GitHub answers a rate limit with a 403 that names it, so that
# 403 is transient.
gh_err_permanent() {
  grep -qi 'rate limit' "$GH_ERR" && return 1
  grep -qE '\(HTTP (401|403|404|422)\)|^HTTP (401|403|404|422):|^GraphQL: Could not resolve to ' "$GH_ERR"
}
# Run one forge read, keeping its stderr only when it fails, so a warning
# from a read that worked can't attach to a later failure. GH_DEBUG is set
# empty, not unset: gh falls back to the legacy DEBUG variable when
# GH_DEBUG is unset, and debug output carries headers and response bodies.
# A transient failure (a timeout, a dropped connection, truncated JSON, a
# 5xx, a rate limit) is retried after 1 s and then 2 s, so one blip
# doesn't end a batch; a permanent one fails at once. Each attempt
# overwrites GH_ERR, so lookup_failed quotes the last. A caller that
# already polls sets GH_READ_ATTEMPTS=1. Writes never come through here.
GH_READ_ATTEMPTS=3
gh_read() {
  local attempt=1 rc line
  while :; do
    GH_DEBUG= GODEBUG="$GH_GODEBUG" gh "$@" >"$GH_OUT" 2>"$GH_ERR" \
      && { : > "$GH_ERR"; cat -- "$GH_OUT"; return; }
    rc=$?
    { [ "$attempt" -lt "$GH_READ_ATTEMPTS" ] && ! gh_err_permanent; } || return "$rc"
    line=$(tr -d '\0' < "$GH_ERR" | head -n 1 | head -c 300)
    echo "${0##*/}: forge read failed (attempt $attempt of $GH_READ_ATTEMPTS): ${line:-gh exited $rc}; retrying in ${attempt}s" >&2
    sleep "$attempt"
    attempt=$((attempt + 1))
  done
}

# Is the git fetch failure in GH_ERR an answer rather than a blip? These
# are git's messages for a missing branch, a missing or unreadable
# repository (git names an HTTP 404 "repository '<url>' not found"), and
# refused credentials. Anything else (DNS, a refused or
# reset connection, a timeout, early EOF, an HTTP 5xx) is retried, as
# gh_read treats a failure it can't name.
git_fetch_err_permanent() {
  grep -qE "couldn't find remote ref|does not appear to be a git repository|Repository not found|repository '[^']*' not found|Authentication failed|Permission denied|could not read Username|The requested URL returned error: (401|403|404)" "$GH_ERR"
}
# Run one git fetch with gh_read's retry, keeping git's stderr only when
# the fetch fails, so a successful fetch's "From ..." lines can't attach
# to a later failure. Git's trace settings are dropped first: with
# GIT_TRACE or GIT_TRACE_CURL on and GIT_TRACE_REDACT=0, git writes the
# remote URL's userinfo and request headers to stderr, which
# lookup_failed would then quote. Git's own messages don't always hide
# userinfo either (a redirect error prints the asked-for URL whole), so
# everything from a "://" to the last "@" before whitespace is dropped
# from its stderr before anything reads it: a password may hold a raw "/"
# or quote, and a path's "@" costs only the host. If that pass fails, the
# text is dropped. The stderr goes to a file, not a pipe: a pipe waits
# for every process holding it, and an SSH ControlPersist master git
# leaves running can hold it open. Callers pass git fetch's arguments.
git_fetch() {
  local attempt=1 rc line v
  while :; do
    (
      for v in $(compgen -e); do
        case "$v" in GIT_TRACE*|GIT_CURL_VERBOSE) unset "$v" ;; esac
      done
      exec git fetch "$@"
    ) >/dev/null 2>"$GH_ERR"
    rc=$?
    [ "$rc" -ne 0 ] || { : > "$GH_ERR"; return 0; }
    if LC_ALL=C sed -E 's#(://)[^[:space:]]*@#\1#g' "$GH_ERR" > "$GH_OUT"; then
      cat -- "$GH_OUT" > "$GH_ERR"
    else
      : > "$GH_ERR"
    fi
    { [ "$attempt" -lt "$GH_READ_ATTEMPTS" ] && ! git_fetch_err_permanent; } || return "$rc"
    line=$(tr -d '\0' < "$GH_ERR" | head -n 1 | head -c 300)
    echo "${0##*/}: git fetch failed (attempt $attempt of $GH_READ_ATTEMPTS): ${line:-git exited $rc}; retrying in ${attempt}s" >&2
    sleep "$attempt"
    attempt=$((attempt + 1))
  done
}

LIB_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) \
  || lookup_failed record "could not find this skill's directory"

# --- repository and record -------------------------------------------------

# Whether a URL names the repository: it ends in /owner/name or
# :owner/name, ignoring case, a trailing slash, and .git.
# The host is deliberately unchecked: remotes here use SSH host aliases,
# so any host serving owner/name passes. gh reads the PR, its swap, and the
# actor's role from its own host, whichever remote the record came from.
url_names_repo() { # url_names_repo <url>
  local want url
  want=$(printf '%s' "$REPO" | tr 'A-Z' 'a-z')
  url=$(printf '%s' "$1" | tr 'A-Z' 'a-z')
  url="${url%/}"; url="${url%.git}"
  case "$url" in */"$want"|*:"$want") return 0 ;; esac
  return 1
}
# Whether a remote's fetch URL and every push URL name the repository. The
# lock is read from the fetch side but written to the push side, so a
# pushurl aimed at a fork would hide this run's lock from other landers.
remote_names_repo() { # remote_names_repo <remote>
  local url pushes u
  url=$(git remote get-url -- "$1" 2>/dev/null) || return 1
  url_names_repo "$url" || return 1
  pushes=$(git remote get-url --push --all -- "$1" 2>/dev/null) || return 1
  [ -n "$pushes" ] || return 1
  while IFS= read -r u; do
    url_names_repo "$u" || return 1
  done <<< "$pushes"
}
# The remote whose URLs name the repository. Two matches are refused rather
# than guessed: the lock must live on exactly one server.
resolve_remote() {
  local r match="" n=0
  while IFS= read -r r; do
    remote_names_repo "$r" || continue
    match="$r"; n=$((n + 1))
  done < <(git remote)
  [ "$n" -gt 0 ] || stop remote-unresolved "no remote's URL names $REPO; add one"
  [ "$n" -eq 1 ] || stop remote-ambiguous "$n remotes name $REPO; pass --base-remote"
  REMOTE="$match"
}

# Repository roles from lowest to highest. The approval label counts when
# its actor's role is at or above the recorded Approver permission.
permission_rank() { # permission_rank <role>: -1 for a role outside the order
  case "$1" in admin) echo 4 ;; maintain) echo 3 ;; write) echo 2 ;; triage) echo 1 ;; read) echo 0 ;; *) echo -1 ;; esac
}

first_span() { printf '%s' "$1" | sed -n 's/^[^`]*`\([^`]*\)`.*$/\1/p'; }
record_span() { first_span "$(record_value "$1")"; }

fetch_tip() {
  DEFAULT=$(gh_read api "repos/$REPO" --jq .default_branch) \
    || lookup_failed repo "could not read $REPO's default branch"
  [ -n "$DEFAULT" ] || lookup_failed repo "$REPO reported no default branch"
  git_fetch -q --no-tags -- "$REMOTE" "+refs/heads/$DEFAULT:refs/remotes/$REMOTE/$DEFAULT" \
    || lookup_failed base-fetch "could not fetch $DEFAULT from $REMOTE"
  TIP=$(git rev-parse --verify --quiet "refs/remotes/$REMOTE/$DEFAULT^{commit}") \
    || lookup_failed base-fetch "could not resolve $DEFAULT's fetched tip"
}

read_roles() {
  fetch_tip
  read_delegation_record "$TIP" "$DEFAULT"
}

read_repair_slot() {
  REPAIR_SLOT="" SLOT_DETAIL=""
  [ "$DELEGATION_LANDING" = delegated ] || return 0
  read_transfer_record "$REMOTE" landing "$PR_NUM" "$1"
  case "$TRANSFER_STATE" in
    current) REPAIR_SLOT=released ;;
    missing)
      REPAIR_SLOT=missing
      SLOT_DETAIL="landing is delegated to $DELEGATION_LANDING_TO, which has not released PR $PR_NUM for repair" ;;
    *) REPAIR_SLOT=stale SLOT_DETAIL="$TRANSFER_DETAIL" ;;
  esac
}

open_record() {
  local helper common
  common=$(git rev-parse --git-common-dir 2>/dev/null) && [ -n "$common" ] \
    || stop not-a-repo "run from a checkout of $REPO"
  # The override only picks among remotes that name the repository.
  if [ -n "$BASE_REMOTE_OPT" ]; then
    git remote get-url -- "$BASE_REMOTE_OPT" >/dev/null 2>&1 \
      || stop remote-unresolved "no remote named $BASE_REMOTE_OPT"
    remote_names_repo "$BASE_REMOTE_OPT" \
      || stop remote-repo-mismatch "remote $BASE_REMOTE_OPT's fetch or push URL does not name $REPO"
    REMOTE="$BASE_REMOTE_OPT"
  else
    resolve_remote
  fi
  fetch_tip

  helper="$LIB_DIR/../land-approved-prs/landing-record.sh"
  [ -r "$helper" ] \
    || lookup_failed record "landing-record.sh is missing; install land-approved-prs beside this skill"
  # shellcheck source=../land-approved-prs/landing-record.sh
  . "$helper"
  # Read at the resolved commit, so a fetch by another session between here
  # and the read can't pair one tip's rules with another's OID.
  read_landing_record "$TIP" "$DEFAULT"
  helper="$LIB_DIR/../merge-cleanup/delegation-record.sh"
  [ -r "$helper" ] \
    || lookup_failed delegation "delegation-record.sh is missing; install or update merge-cleanup beside this skill"
  # shellcheck source=../merge-cleanup/delegation-record.sh
  . "$helper"
  read_delegation_record "$TIP" "$DEFAULT"

  local mechanism
  mechanism=$(record_span Mechanism)
  [ "$mechanism" = label ] \
    || stop unsupported-mechanism "the landing record's mechanism is '${mechanism:-missing}'; this version handles only the label mechanism"
  APPROVAL=$(record_span Approval)
  HANDBACK=$(record_span Hand-back)
  PERMISSION=$(record_span "Approver permission")
  [ -n "$APPROVAL" ] && [ -n "$HANDBACK" ] && [ -n "$PERMISSION" ] \
    || stop bad-record "the landing record needs Approval, Hand-back, and Approver permission values in backticks"
  # gh takes a comma-separated list for --add-label, so a name holding a
  # comma would edit other labels.
  case "$APPROVAL$HANDBACK" in
    *,*) stop bad-record "a label name in the landing record holds a comma, which the label edit would split" ;;
  esac
  PERMISSION_RANK=$(permission_rank "$PERMISSION")
  [ "$PERMISSION_RANK" -ge 2 ] \
    || stop bad-record "Approver permission '$PERMISSION' is not write, maintain, or admin"
  REVIEWER=$(record_span Reviewer)
  [ -n "$REVIEWER" ] \
    || stop bad-record "the landing record needs a Reviewer value in backticks, \`none\` when the project records no reviewer"
  MARKER=""
  if [ "$REVIEWER" != none ]; then
    case "$REVIEWER" in *[!A-Za-z0-9-]*) stop bad-record "Reviewer '$REVIEWER' is not a GitHub login (omit any [bot] suffix)" ;; esac
    MARKER=$(record_span "Reviewer completion marker")
    case "$MARKER" in ''|*[!A-Za-z0-9._-]*) stop bad-record "a recorded Reviewer needs a Reviewer completion marker of letters, digits, dot, underscore, or hyphen" ;; esac
  fi
}

# The role an actor holds on the repository, read once per actor into ROLE.
# role_name carries the fine-grained role (maintain and triage included, or
# an organization's custom role). A custom role is outside the order, so its
# base role is taken from the user.permissions flags; the legacy permission
# field maps maintain to write and triage to read, so it is only the last
# resort. A user who isn't a collaborator reads as none, not as a failure.
actor_role() { # actor_role <login>: sets ROLE
  local cache="$TMPD/role-$1" encoded out perm name
  [[ "$1" =~ ^[][A-Za-z0-9_-]+$ ]] || { ROLE=none; return; }
  if [ ! -f "$cache" ]; then
    encoded=$(printf '%s' "$1" | sed 's/\[/%5B/g; s/\]/%5D/g')
    out=$(gh_read api "repos/$REPO/collaborators/$encoded/permission" \
      --jq '[((.user.permissions // {}) | if .admin then "admin"
               elif .maintain then "maintain" elif .push then "write"
               elif .triage then "triage" elif .pull then "read"
               else null end) // .permission // "none",
             (.role_name // "")] | @tsv') \
      || lookup_failed permission "could not read $1's permission on $REPO"
    IFS=$'\t' read -r perm name <<< "$out"
    [ "$(permission_rank "$name")" -ge 0 ] || name="$perm"
    printf '%s\n' "$name" > "$cache"
  fi
  ROLE=$(cat "$cache")
}

# --- one PR ----------------------------------------------------------------

US=$'\037'
has_label() { case "$US$2$US" in *"$US$1$US"*) return 0 ;; esac; return 1; }
labels_json() { # prints PR_LABELS as a JSON array
  local rest="$PR_LABELS" out=""
  while [ -n "$rest" ]; do
    out+=",\"$(json_escape "${rest%%"$US"*}")\""
    case "$rest" in *"$US"*) rest="${rest#*"$US"}" ;; *) rest="" ;; esac
  done
  printf '[%s]' "${out#,}"
}

PR_FIELDS=number,state,isDraft,baseRefName,headRefName,headRefOid,isCrossRepository,createdAt,labels
PR_ROW='[(.number|tostring), .state, (.isDraft|tostring), .baseRefName, .headRefName, .headRefOid, (.isCrossRepository|tostring), .createdAt, ([.labels[].name] | join("\u001f"))] | @tsv'

# Take one PR_ROW line into the PR_* variables, refusing any field whose
# shape a later comparison would trust.
# What a malformed PR read is called. A script that has already written sets
# it, so the result never reads as though nothing was.
PR_READ=pr-read
pr_row() { # pr_row <want-number-or-empty> <row>
  IFS=$'\t' read -r PR_NUM PR_STATE PR_DRAFT PR_BASE PR_BRANCH PR_HEAD PR_CROSS PR_CREATED PR_LABELS <<< "$2"
  case "$PR_NUM" in ''|0*|*[!0-9]*) lookup_failed "$PR_READ" "the forge reported PR number '$PR_NUM'" ;; esac
  [ -z "$1" ] || [ "$PR_NUM" = "$1" ] \
    || lookup_failed "$PR_READ" "asked for PR $1, the forge answered with PR $PR_NUM"
  case "$PR_STATE" in OPEN|CLOSED|MERGED) ;; *) lookup_failed "$PR_READ" "PR $PR_NUM reported state '$PR_STATE'" ;; esac
  case "$PR_HEAD" in *[!0-9a-f]*|'') lookup_failed "$PR_READ" "PR $PR_NUM reported head '$PR_HEAD'" ;; esac
  [ "${#PR_HEAD}" -eq 40 ] || lookup_failed "$PR_READ" "PR $PR_NUM reported head '$PR_HEAD'"
  case "$PR_DRAFT$PR_CROSS" in
    truetrue|truefalse|falsetrue|falsefalse) ;;
    *) lookup_failed "$PR_READ" "PR $PR_NUM reported draft '$PR_DRAFT', cross-repository '$PR_CROSS'" ;;
  esac
  [ -n "$PR_BRANCH" ] || lookup_failed "$PR_READ" "PR $PR_NUM reported no head branch"
}

read_pr() { # read_pr <num>: returns 1 when the read fails
  local row
  row=$(gh_read pr view "$1" --repo "$REPO" --json "$PR_FIELDS" --jq "$PR_ROW") || return 1
  pr_row "$1" "$row"
}

# The timeline's label and force-push events, in the forge's order:
# event, created_at, its epoch second, label, actor, commit.
read_timeline() { # read_timeline <num>: sets EVENTS
  EVENTS=$(gh_read api --paginate "repos/$REPO/issues/$1/timeline?per_page=100" \
    --jq '.[] | select(.event == "labeled" or .event == "unlabeled" or .event == "head_ref_force_pushed")
      | [.event, .created_at, (.created_at | fromdateiso8601 | tostring), (.label.name // "-"), (.actor.login // "-"), (.commit_id // "-")] | @tsv') \
    || lookup_failed timeline "could not read PR $1's timeline"
}

# The lander's paired swap, from EVENTS: the latest event that added the
# hand-back label, and an event that removed the approval label, by the same
# actor, at most 60 seconds apart in either order; and the removed label was
# added earlier by an account at or above the Approver permission, with no
# approval label event after the removal. The lander
# makes both in one command and leaves no marker, so the pair is the evidence
# that a batch, not a person, set the label. A removal by a deleted account
# (no actor) pairs with nothing.
#
# Returns 1 with DETAIL set when there is no such pair.
paired_swap() {
  local kind at sec name actor sha i=0 n=0 j gap
  local k=() a=() s=() l=() w=()
  local hb=-1 rm=-1 add=-1
  SWAP_AT="" SWAP_SEC="" SWAP_ACTOR="" SWAP_REMOVED_AT="" SWAP_APPROVED_AT="" SWAP_APPROVER="" DETAIL=""
  while IFS=$'\t' read -r kind at sec name actor sha; do
    [ -n "$kind" ] || continue
    case "$sec" in ''|*[!0-9]*) lookup_failed timeline "a timeline event carries the time '$at'" ;; esac
    k[n]="$kind" a[n]="$at" s[n]="$sec" l[n]="$name" w[n]="$actor"
    n=$((n + 1))
  done <<< "$EVENTS"
  for (( i = 0; i < n; i++ )); do
    [ "${k[i]}" = labeled ] && [ "${l[i]}" = "$HANDBACK" ] || continue
    if [ "$hb" -lt 0 ] || [ "${s[i]}" -ge "${s[hb]}" ]; then hb=$i; fi
  done
  if [ "$hb" -lt 0 ]; then DETAIL="no event added $HANDBACK"; return 1; fi
  if [ "${w[hb]}" = - ]; then DETAIL="the account that added $HANDBACK is gone"; return 1; fi
  for (( i = 0; i < n; i++ )); do
    [ "${k[i]}" = unlabeled ] && [ "${l[i]}" = "$APPROVAL" ] && [ "${w[i]}" = "${w[hb]}" ] || continue
    gap=$(( s[i] - s[hb] )); [ "$gap" -ge 0 ] || gap=$(( -gap ))
    [ "$gap" -le 60 ] || continue
    rm=$i
    break
  done
  if [ "$rm" -lt 0 ]; then
    DETAIL="${w[hb]} added $HANDBACK at ${a[hb]} and did not remove $APPROVAL within 60 seconds of it"
    return 1
  fi
  # The first removal in the window, so any approval event since, inside the
  # window or after it, is a later word on the PR than the pair.
  for (( j = rm + 1; j < n; j++ )); do
    if [ "${l[j]}" = "$APPROVAL" ] && [ "${k[j]}" != head_ref_force_pushed ]; then
      DETAIL="$APPROVAL was ${k[j]} again at ${a[j]}, after the removal at ${a[rm]}"
      return 1
    fi
  done
  for (( j = 0; j < rm; j++ )); do
    [ "${k[j]}" = labeled ] && [ "${l[j]}" = "$APPROVAL" ] && add=$j
  done
  if [ "$add" -lt 0 ]; then DETAIL="no event added the $APPROVAL label removed at ${a[rm]}"; return 1; fi
  if [ "${w[add]}" = - ]; then DETAIL="the account that added $APPROVAL is gone"; return 1; fi
  actor_role "${w[add]}"
  if [ "$(permission_rank "$ROLE")" -lt "$PERMISSION_RANK" ]; then
    DETAIL="$APPROVAL was added by ${w[add]}, whose repository permission is $ROLE, below the recorded $PERMISSION"
    return 1
  fi
  SWAP_AT="${a[hb]}" SWAP_SEC="${s[hb]}" SWAP_ACTOR="${w[hb]}"
  SWAP_REMOVED_AT="${a[rm]}" SWAP_APPROVED_AT="${a[add]}" SWAP_APPROVER="${w[add]}"
  # reapprove.sh undoes its own swap when the head moved under it, and that
  # leaves a pair too, dated after the push that moved the head. Its mark is
  # an approval that came with a removal of the hand-back label by the same
  # actor and soon went.
  SWAP_UNDONE=false
  # Ten minutes, since the reread before the reversal may retry.
  [ $(( s[rm] - s[add] )) -le 600 ] || return 0
  for (( i = 0; i < n; i++ )); do
    [ "${k[i]}" = unlabeled ] && [ "${l[i]}" = "$HANDBACK" ] && [ "${w[i]}" = "${w[add]}" ] || continue
    gap=$(( s[i] - s[add] )); [ "$gap" -ge 0 ] || gap=$(( -gap ))
    [ "$gap" -gt 60 ] || SWAP_UNDONE=true
  done
}

# The qualifying tests, cheapest first. Reads the timeline only for a PR
# whose labels qualify.
check_handed_back() { # sets REASON and DETAIL, both empty when the PR qualifies
  REASON="" DETAIL=""
  if [ "$PR_STATE" != OPEN ]; then
    REASON=pr-not-open DETAIL="PR $PR_NUM is $PR_STATE"; return
  fi
  if ! has_label "$HANDBACK" "$PR_LABELS"; then
    REASON=no-hand-back-label DETAIL="PR $PR_NUM doesn't carry $HANDBACK"; return
  fi
  if has_label "$APPROVAL" "$PR_LABELS"; then
    REASON=approval-present DETAIL="PR $PR_NUM carries $APPROVAL beside $HANDBACK"; return
  fi
  read_timeline "$PR_NUM"
  paired_swap || REASON=no-paired-swap
}

# --- CI ----------------------------------------------------------------------

# Read CI for one commit once. Sets CI_STATE to passed, failed, pending, or
# missing, and CI_DETAIL to what is not green. Only success, neutral, and
# skipped pass; every other conclusion (cancelled, timed_out,
# action_required, stale) fails. No check run and no commit status is
# missing, never green: CI that has not reported has not passed. A failed
# read sets CI_STATE to unread, CI_WHAT to the read that failed, and
# CI_DETAIL to why, then returns 1; the caller decides whether to poll
# again.
#
# Each failed check also becomes a JSON entry in CI_FAILED_ENTRIES, built
# by gh's jq so any check name stays escaped: {name, run_id, job_id, url}.
# CI_FAILED_ENTRY_JOBS holds each entry's job id at the same index, or "-".
# A GitHub Actions job's check-run id is its job id, and its details URL
# names its workflow run; any other check, and every failing commit
# status, gets null ids and "-", and CI_UNRERUNNABLE turns true because
# `gh run rerun` cannot retry it. CI_FAILED_JOBS lists "<run> <job>" for
# each failed Actions job. Plain indexed arrays: macOS ships bash 3.2.
ci_read() { # ci_read <oid>
  local oid="$1" runs status st concl run job entry name line total=0 bad="" waiting=""
  local s_state="" s_total="" first=true
  local status_failed=()
  CI_FAILED_ENTRIES=() CI_FAILED_ENTRY_JOBS=() CI_FAILED_JOBS="" CI_UNRERUNNABLE=false
  # The entry sits before the name: every field before the name is never
  # empty, and an empty field would vanish from a tab-separated read.
  # tojson never emits a raw tab or newline, so the entry stays one field.
  if ! runs=$(gh_read api --paginate "repos/$REPO/commits/$oid/check-runs?per_page=100" \
    --jq '.check_runs[]
      | (if .app.slug == "github-actions"
         then ((.details_url // "") | capture("/actions/runs/(?<run>[0-9]+)/job/[0-9]+$") | .run) // null
         else null end) as $run
      | ([.status, (.conclusion // "none"), ($run // "-"),
          (if $run then (.id | tostring) else "-" end)] | @tsv)
        + "\t" + ({name, run_id: ($run | if . then tonumber else null end),
                   job_id: (if $run then .id else null end),
                   url: (.details_url // .html_url)} | tojson)
        + "\t" + ([.name] | @tsv)'); then
    CI_STATE=unread CI_WHAT=check-runs CI_DETAIL="could not read check runs for $oid"
    return 1
  fi
  while IFS=$'\t' read -r st concl run job entry name; do
    [ -n "$st" ] || continue
    total=$((total + 1))
    if [ "$st" != completed ]; then
      waiting+=", $name ($st)"
    else
      case "$concl" in
        success|neutral|skipped) ;;
        *)
          bad+=", $name ($concl)"
          CI_FAILED_ENTRIES+=("$entry") CI_FAILED_ENTRY_JOBS+=("$job")
          if [ "$run" = - ]; then CI_UNRERUNNABLE=true
          else CI_FAILED_JOBS+="$run $job"$'\n'
          fi ;;
      esac
    fi
  done <<< "$runs"
  # The combined status lists only the latest status per context. Its
  # first line is the state and count; each failing status follows as an
  # entry.
  if ! status=$(gh_read api "repos/$REPO/commits/$oid/status?per_page=100" \
    --jq '([.state, (.total_count|tostring)] | @tsv),
      (.statuses[]? | select(.state == "failure" or .state == "error")
       | {name: .context, run_id: null, job_id: null, url: .target_url} | tojson)'); then
    CI_STATE=unread CI_WHAT=commit-status CI_DETAIL="could not read the combined status for $oid"
    return 1
  fi
  while IFS= read -r line; do
    if [ "$first" = true ]; then
      IFS=$'\t' read -r s_state s_total <<< "$line"; first=false; continue
    fi
    [ -z "$line" ] || status_failed+=("$line")
  done <<< "$status"
  case "$s_total" in ''|*[!0-9]*)
    lookup_failed commit-status "unparseable status count for $oid: $s_total" ;;
  esac
  # The combined state reads pending when no status exists at all, so it
  # means something only when the count is nonzero.
  if [ "$s_total" -gt 0 ]; then
    total=$((total + s_total))
    case "$s_state" in
      success) ;;
      pending) waiting+=", commit statuses (pending)" ;;
      failure|error)
        bad+=", commit statuses ($s_state)"
        for line in ${status_failed[@]+"${status_failed[@]}"}; do
          CI_FAILED_ENTRIES+=("$line") CI_FAILED_ENTRY_JOBS+=(-)
        done
        CI_UNRERUNNABLE=true ;;
      *) lookup_failed commit-status "unexpected combined state for $oid: $s_state" ;;
    esac
  fi
  if [ -n "$bad" ]; then CI_STATE=failed; CI_DETAIL="${bad#, }"
  elif [ -n "$waiting" ]; then CI_STATE=pending; CI_DETAIL="${waiting#, }"
  elif [ "$total" -eq 0 ]; then CI_STATE=missing; CI_DETAIL="no check runs or commit statuses"
  else CI_STATE=passed; CI_DETAIL="$total check(s) green"
  fi
}
