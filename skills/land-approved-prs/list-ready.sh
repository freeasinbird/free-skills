#!/usr/bin/env bash
# list-ready.sh: the lookup half of the land-approved-prs skill. It owns the
# repository's landing lock and computes which approved PRs are ready, so no
# agent recomputes a filter or the lock by hand. It collects each PR's facts,
# and export/evaluators/readiness.awk, which must sit beside this script,
# decides every filter from them; export/guidance/readiness-facts.md
# describes the facts and the output. After the listing, it reads a fact only
# when that program needs it, and at most once per PR and list. The skill's prose owns the judgment
# (whether a ready PR still holds, rework, hand-back).
#
# Usage:
#   list-ready.sh --repo owner/name --run <id> [--order N,N,...]
#   list-ready.sh --repo owner/name --run <id> --pr <num> --pushed <40-hex-oid>...
#   list-ready.sh --repo owner/name --release <id>
#   list-ready.sh --repo owner/name --cleaned <num>
#   list-ready.sh --repo owner/name --transferred <num>
#   list-ready.sh --repo owner/name --status
#     [--base-remote NAME]   # override remote resolution for the repository
#   list-ready.sh --help
#
# --run       List the ready PRs and take or refresh the lock for run <id>.
#             An empty list releases the lock and ends the batch.
# --order     Land these PRs first, in this order; the rest follow by
#             approval time. A PR sequenced after an open PR that is not
#             ready is excluded with the dependency named.
# --pushed    Record a head this run pushed (a rebase or a rework) to PR
#             --pr in the run's push log and refresh the lock. Repeatable.
#             Lists nothing. A recorded head counts only for that PR, since
#             another branch can be pushed to the same commit.
# --release   Delete the lock held by run <id>: ends a batch early, or frees
#             a stale lock once the owner has confirmed the old run is gone.
#             Reads no landing record and makes no forge call, so a batch
#             whose record broke mid-run can still free its lock.
# --cleaned   Remove PR <num> from the cleanup-pending file once
#             merge-cleanup for it has finished. Needs no lock and lists
#             nothing. While cleanup is delegated it stops
#             cleanup-delegated, since no standalone cleanup finished.
# --transferred
#             Remove PR <num> from the cleanup-pending file because the
#             delegate took over its cleanup. The proof is the delegate's
#             transfer record for that merged PR; without a current one it
#             stops transfer-missing or transfer-stale and keeps the entry.
# --status    Print who owns landing and cleanup, the lock, and the merged
#             PRs awaiting cleanup. Takes, refreshes, and changes nothing.
#
# land.sh appends each PR it merges to
# <git-common-dir>/land-approved-prs/cleanup-pending, and every list
# reports the file's PRs as "cleanup_pending". The file outlives a run and
# a release, so a lander that died before a merge's cleanup finds it on its
# next list.
#
# The landing record is read from AGENTS.md at the fetched default-branch
# tip, never from the working tree. The lock is refs/land/lock on the
# repository's remote: an orphan commit naming the run, the machine, and the
# PR in progress, whose committer date is the heartbeat. A lock held by
# another run, fresh or stale, is reported and never taken over.
#
# The forge's refs/land/delegation says whether the owner assigned landing
# or cleanup to a delegate; the merge-cleanup skill's references/delegation.md
# defines it. While landing is delegated, --run and --pushed stop
# landing-delegated before they touch the lock, and --run reads the record
# again after its scan, right before it takes or refreshes the lock. A
# malformed record stops
# bad-delegation, and a failed read is LOOKUP_FAILED delegation. --release
# reads no record, so a batch the assignment interrupts frees its own lock.
# OK list and OK status carry "delegation_format", "generation", "landing",
# and "cleanup".
#
# A relist reuses an unchanged PR's timeline and CI-run reads from earlier
# lists in the same run. One batched read per list fetches every candidate's
# review threads and its count of label and force-push events; a change to
# that count, the PR's listing fields, the landing record, or the PR's lines
# in the push log rereads the PR. The approver's permission and the review
# threads are read on every list. The cache lives beside the push log and
# goes when the lock is released.
#
# Last line on stdout is the machine-readable result:
#   OK <list|pushed|release|cleaned|transferred|status> <json>
#   STOP <guard> <json>          a guard fired; the guard names are stable
#   LOOKUP_FAILED <what> <json>  a read failed; unknown is not absence; a
#                                failed forge read or git fetch adds
#                                "stderr", the first 300 bytes of the
#                                tool's error output; both retry transient
#                                failures. "evaluator" means the readiness
#                                program is missing, failed, or printed
#                                something outside its rules, so no PR was
#                                judged
# Exit codes: 0 OK; 2 STOP; 4 LOOKUP_FAILED; 64 usage error; 69 gh
# (GitHub CLI) not found on PATH.
set -u

REPO="" RUN="" RELEASE="" CLEANED="" TRANSFERRED="" ORDER="" BASE_REMOTE_OPT="" PUSH_PR="" PUSHED=() STATUS=false

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}

die_usage() { echo "list-ready.sh: $1" >&2; usage; }

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; sed -n '2,/^set -u$/p' "$0" | sed '$d'; exit 0 ;;
esac

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --status) STATUS=true; shift; continue ;;
    --repo|--run|--release|--cleaned|--transferred|--order|--pr|--pushed|--base-remote) ;;
    *) die_usage "unknown option: $opt" ;;
  esac
  [ $# -ge 2 ] || die_usage "$opt requires a value"
  val="$2"; shift 2
  case "$opt" in
    --repo) REPO="$val" ;;
    --run) RUN="$val" ;;
    --release) RELEASE="$val" ;;
    --cleaned) CLEANED="$val" ;;
    --transferred) TRANSFERRED="$val" ;;
    --order) ORDER="$val" ;;
    --pr) PUSH_PR="$val" ;;
    --pushed) PUSHED+=("$(printf '%s' "$val" | tr 'A-F' 'a-f')") ;;
    --base-remote) BASE_REMOTE_OPT="$val" ;;
  esac
done

case "$REPO" in
  */*/*|*[!A-Za-z0-9._/-]*) die_usage "--repo must be owner/name" ;;
  ?*/?*) ;;
  *) die_usage "--repo must be owner/name" ;;
esac
if [ -n "$RUN" ] && [ -n "$RELEASE" ]; then die_usage "--run and --release are exclusive"; fi
for opt in cleaned transferred; do
  if [ "$opt" = cleaned ]; then val="$CLEANED"; else val="$TRANSFERRED"; fi
  [ -n "$val" ] || continue
  [ -z "$RUN$RELEASE$ORDER$PUSH_PR" ] && [ "${#PUSHED[@]}" -eq 0 ] \
    || die_usage "--$opt takes no --run, --release, --order, --pr, or --pushed"
  case "$val" in 0*|*[!0-9]*) die_usage "--$opt must be a PR number without leading zeros" ;; esac
done
if [ -n "$CLEANED" ] && [ -n "$TRANSFERRED" ]; then die_usage "--cleaned and --transferred are exclusive"; fi
if [ "$STATUS" = true ]; then
  [ -z "$RUN$RELEASE$CLEANED$TRANSFERRED$ORDER$PUSH_PR" ] && [ "${#PUSHED[@]}" -eq 0 ] \
    || die_usage "--status takes no --run, --release, --cleaned, --transferred, --order, --pr, or --pushed"
else
  [ -n "$RUN$RELEASE$CLEANED$TRANSFERRED" ] \
    || die_usage "one of --run, --release, --cleaned, --transferred, or --status is required"
fi
# A run id lands in a ref's commit message and a file name, so it gets the
# narrowest shape that still holds a host-and-time id.
for id in "$RUN" "$RELEASE"; do
  [ -n "$id" ] || continue
  case "$id" in
    -*|.*|*[!A-Za-z0-9._-]*) die_usage "run ids use letters, digits, dot, underscore, and hyphen, and start with a letter or digit" ;;
  esac
  [ "${#id}" -le 64 ] || die_usage "run ids are at most 64 characters"
done
if [ -n "$RELEASE" ] && { [ -n "$ORDER" ] || [ "${#PUSHED[@]}" -gt 0 ]; }; then
  die_usage "--release takes no --order or --pushed"
fi
if [ -n "$ORDER" ] && [ "${#PUSHED[@]}" -gt 0 ]; then
  die_usage "--pushed lists nothing, so it takes no --order"
fi
if [ -n "$ORDER" ]; then
  case ",$ORDER," in
    *,,*|*,0*|*[!0-9,]*) die_usage "--order must be comma-separated PR numbers without leading zeros" ;;
  esac
fi
if [ "${#PUSHED[@]}" -gt 0 ] || [ -n "$PUSH_PR" ]; then
  [ "${#PUSHED[@]}" -gt 0 ] && [ -n "$PUSH_PR" ] \
    || die_usage "--pushed and --pr go together: name the PR each pushed head belongs to"
  case "$PUSH_PR" in 0*|*[!0-9]*) die_usage "--pr must be a PR number without leading zeros" ;; esac
fi
for p in ${PUSHED[@]+"${PUSHED[@]}"}; do
  case "$p" in *[!0-9a-f]*|'') die_usage "--pushed must be a full 40-hex commit OID" ;; esac
  [ "${#p}" -eq 40 ] || die_usage "--pushed must be a full 40-hex commit OID"
done
case "$BASE_REMOTE_OPT" in -*) die_usage "remote names must not begin with a hyphen" ;; esac

command -v gh >/dev/null 2>&1 || {
  echo "list-ready.sh: gh (GitHub CLI) not found on PATH; the skill needs an authenticated forge CLI, so stop and hand the batch to the owner" >&2
  exit 69
}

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

# --- repository and record -------------------------------------------------

GIT_COMMON=$(git rev-parse --git-common-dir 2>/dev/null) \
  || stop not-a-repo "run from a checkout of $REPO"
GIT_COMMON=$(cd "$GIT_COMMON" && pwd -P)
CLEANUP_FILE="$GIT_COMMON/land-approved-prs/cleanup-pending"

# Whether a URL names the repository: it ends in /owner/name or
# :owner/name, ignoring case, a trailing slash, and .git.
# The host is deliberately unchecked: remotes here use SSH host aliases,
# so any host serving owner/name passes, and land.sh resolves aliases
# before it pushes or merges.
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
# The override only picks among remotes that name the repository. A fork or
# sibling remote would serve its own lock and landing record while the forge
# calls still read $REPO.
if [ -n "$BASE_REMOTE_OPT" ]; then
  git remote get-url -- "$BASE_REMOTE_OPT" >/dev/null 2>&1 \
    || stop remote-unresolved "no remote named $BASE_REMOTE_OPT"
  remote_names_repo "$BASE_REMOTE_OPT" \
    || stop remote-repo-mismatch "remote $BASE_REMOTE_OPT's fetch or push URL does not name $REPO"
  REMOTE="$BASE_REMOTE_OPT"
else
  resolve_remote
fi

PUSHLOG_DIR="$GIT_COMMON/land-approved-prs"

# --- the lock ---------------------------------------------------------------

LOCK_REF=refs/land/lock
LOCK_OID="" LOCK_RUN="" LOCK_HOST="" LOCK_PR="" LOCK_AGE=0
# Set from the landing record, which release never reads, so a release
# reports it as null and never calls a lock stale.
STALE_MINUTES=""

read_lock() {
  local out msg ct got
  out=$(git ls-remote -- "$REMOTE" "$LOCK_REF" 2>/dev/null) \
    || lookup_failed lock-read "could not read $LOCK_REF from $REMOTE"
  LOCK_OID=$(printf '%s\n' "$out" | awk -F'\t' -v r="$LOCK_REF" '$2 == r { print $1 }')
  LOCK_RUN="" LOCK_HOST="" LOCK_PR="" LOCK_AGE=0
  [ -n "$LOCK_OID" ] || return 0
  # A lock released between ls-remote and this fetch makes git say the
  # ref is missing. That is the race the OID check below reports, not a
  # missing branch, so it drops git's text and asks for a fresh list.
  if ! git_fetch -q --no-tags -- "$REMOTE" "+$LOCK_REF:refs/land/seen-lock"; then
    if grep -q "couldn't find remote ref" "$GH_ERR"; then
      : > "$GH_ERR"
      lookup_failed lock-read "$LOCK_REF moved while it was read; list again"
    fi
    lookup_failed lock-read "could not fetch $LOCK_REF from $REMOTE"
  fi
  got=$(git rev-parse --verify --quiet refs/land/seen-lock) || got=""
  git update-ref -d refs/land/seen-lock 2>/dev/null
  [ "$got" = "$LOCK_OID" ] \
    || lookup_failed lock-read "$LOCK_REF moved while it was read; list again"
  msg=$(git log -1 --format=%B "$LOCK_OID" 2>/dev/null) \
    || lookup_failed lock-read "could not read the lock commit $LOCK_OID"
  ct=$(git log -1 --format=%ct "$LOCK_OID" 2>/dev/null) \
    || lookup_failed lock-read "could not read the lock commit's date"
  LOCK_RUN=$(printf '%s\n' "$msg" | sed -n 's/^run: //p' | head -n 1)
  LOCK_HOST=$(printf '%s\n' "$msg" | sed -n 's/^host: //p' | head -n 1)
  LOCK_PR=$(printf '%s\n' "$msg" | sed -n 's/^pr: //p' | head -n 1)
  LOCK_AGE=$(( ($(date +%s) - ct) / 60 ))
  [ "$LOCK_AGE" -ge 0 ] || LOCK_AGE=0
}

lock_fields() {
  printf '"run":"%s","host":"%s","pr":"%s","age_minutes":%s,"stale_minutes":%s' \
    "$(json_escape "$LOCK_RUN")" "$(json_escape "$LOCK_HOST")" \
    "$(json_escape "$LOCK_PR")" "$LOCK_AGE" "${STALE_MINUTES:-null}"
}

# Another run's lock is never taken: a stale heartbeat means the run is
# suspected dead, not known dead, and its land may still be waiting on CI.
refuse_foreign_lock() {
  [ -n "$LOCK_OID" ] || return 0
  [ "$LOCK_RUN" != "$1" ] || return 0
  if [ -n "$STALE_MINUTES" ] && [ "$LOCK_AGE" -ge "$STALE_MINUTES" ]; then
    stop lock-stale "run '$LOCK_RUN' on $LOCK_HOST holds $LOCK_REF with a heartbeat $LOCK_AGE minutes old, past the $STALE_MINUTES-minute stale age; once the owner confirms that session and any land it started are gone, release it with --release $LOCK_RUN" "$(lock_fields)"
  fi
  stop lock-held "run '$LOCK_RUN' on $LOCK_HOST holds $LOCK_REF (heartbeat $LOCK_AGE minutes ago, PR ${LOCK_PR:-none}); one lander per repository" "$(lock_fields)"
}

lock_commit() { # lock_commit <run> <pr>: prints the new lock commit
  local tree
  tree=$(git mktree < /dev/null) || return 1
  printf 'land lock\n\nrun: %s\nhost: %s\npr: %s\n' "$1" "$(hostname 2>/dev/null || echo unknown)" "$2" \
    | GIT_AUTHOR_NAME=land-approved-prs GIT_AUTHOR_EMAIL=land-approved-prs@localhost \
      GIT_COMMITTER_NAME=land-approved-prs GIT_COMMITTER_EMAIL=land-approved-prs@localhost \
      git commit-tree "$tree"
}

# A lease that expects the ref absent succeeds for exactly one lander; one
# that expects the previous OID fails if anyone else moved it.
lock_push() { # lock_push <refspec> <expected-oid-or-empty>
  git push --quiet --force-with-lease="$LOCK_REF:$2" -- "$REMOTE" "$1" >/dev/null 2>&1
}

lock_push_or_stop() { # lock_push_or_stop <refspec> <expected> <what>
  lock_push "$1" "$2" && return 0
  local expected="$2"
  read_lock
  if [ "$LOCK_OID" != "$expected" ]; then
    [ -z "$LOCK_OID" ] || [ "$LOCK_RUN" = "$RUN$RELEASE" ] || refuse_foreign_lock "$RUN$RELEASE"
    stop lock-lost "$LOCK_REF changed while this run was $3 it; another lander or the owner moved it" "$(lock_fields)"
  fi
  lookup_failed lock-push "could not push $LOCK_REF to $REMOTE while $3 it"
}

# Leaves LOCK_STATE as acquired or refreshed.
hold_lock() { # hold_lock <pr-in-progress>
  local new
  new=$(lock_commit "$RUN" "$1") || lookup_failed lock-commit "could not create the lock commit"
  if [ -z "$LOCK_OID" ]; then
    lock_push_or_stop "$new:$LOCK_REF" "" acquiring
    LOCK_STATE=acquired
  else
    lock_push_or_stop "$new:$LOCK_REF" "$LOCK_OID" refreshing
    LOCK_STATE=refreshed
  fi
  LOCK_OID="$new"
}

release_lock() { # release_lock <run>
  if [ -n "$LOCK_OID" ]; then
    lock_push_or_stop ":$LOCK_REF" "$LOCK_OID" releasing
    LOCK_STATE=released
  else
    LOCK_STATE=absent
  fi
  # The run id's shape (validated above) keeps both paths inside
  # PUSHLOG_DIR.
  rm -f -- "$PUSHLOG_DIR/pushed-$1"
  rm -rf -- "$PUSHLOG_DIR/listed-$1"
}

# --- release mode ---------------------------------------------------------

# Release needs only the remote and the lock ref, so it runs before the
# forge read and the record parse: a batch whose landing record broke
# mid-run can still free its own lock.
if [ -n "$RELEASE" ]; then
  read_lock
  if [ -n "$LOCK_OID" ] && [ "$LOCK_RUN" != "$RELEASE" ]; then
    stop lock-held "$LOCK_REF is held by run '$LOCK_RUN', not '$RELEASE'; nothing was released" "$(lock_fields)"
  fi
  release_lock "$RELEASE"
  echo "lock: $LOCK_STATE $LOCK_REF for run $RELEASE"
  echo "OK release {\"run\":\"$RELEASE\",\"lock\":\"$LOCK_STATE\"}"
  exit 0
fi

DELEGATION_HELPER="$(cd "$(dirname "$0")/.." && pwd)/merge-cleanup/delegation-record.sh"
[ -r "$DELEGATION_HELPER" ] \
  || lookup_failed delegation "$DELEGATION_HELPER is missing; install or update merge-cleanup beside this skill"
# shellcheck source=../merge-cleanup/delegation-record.sh
. "$DELEGATION_HELPER"

# Merged PRs whose merge-cleanup hasn't finished, oldest first. Anything
# that isn't a PR number is skipped rather than trusted into the JSON.
pending_cleanup() { # sets cleanup_json
  local num listed seen=","
  cleanup_json=""
  if [ -f "$CLEANUP_FILE" ]; then
    listed=$(cat -- "$CLEANUP_FILE" 2>/dev/null) \
      || lookup_failed cleanup-pending "could not read $CLEANUP_FILE"
    while IFS= read -r num; do
      case "$num" in ''|0*|*[!0-9]*) continue ;; esac
      case "$seen" in *",$num,"*) continue ;; esac
      seen+="$num,"
      cleanup_json+=",$num"
    done <<< "$listed"
  fi
  if [ -n "$cleanup_json" ]; then
    echo "cleanup pending: #$(printf '%s' "${cleanup_json#,}" | sed 's/,/, #/g')"
  else
    echo "cleanup pending: (none)"
  fi
}

# --- status mode ----------------------------------------------------------

if [ "$STATUS" = true ]; then
  read_delegation_record "$REPO" gh_read api
  read_lock
  delegation_summary
  if [ -n "$LOCK_OID" ]; then
    echo "lock: held $LOCK_REF by run $LOCK_RUN on $LOCK_HOST (heartbeat $LOCK_AGE minutes ago, PR ${LOCK_PR:-none})"
    lock_json="\"held\",$(lock_fields)"
  else
    echo "lock: absent $LOCK_REF"
    lock_json='"absent"'
  fi
  pending_cleanup
  echo "OK status {$(delegation_fields),\"lock\":$lock_json,\"cleanup_pending\":[${cleanup_json#,}]}"
  exit 0
fi

# --- pending-cleanup modes --------------------------------------------------

drop_pending() { # drop_pending <pr>: sets removed
  local tmp
  removed=false
  if [ -f "$CLEANUP_FILE" ]; then
    grep -qxF -- "$1" "$CLEANUP_FILE" && removed=true
    # A temporary file in the same directory, so the mv replaces the file
    # in one step and a killed run leaves the old list whole.
    tmp=$(mktemp "$CLEANUP_FILE.XXXXXX") || lookup_failed cleanup-pending "mktemp failed"
    { grep -vxF -- "$1" "$CLEANUP_FILE" > "$tmp"; [ $? -le 1 ]; } \
      && mv -f -- "$tmp" "$CLEANUP_FILE" \
      || { rm -f -- "$tmp"; lookup_failed cleanup-pending "could not rewrite $CLEANUP_FILE"; }
  fi
  echo "cleanup pending: PR $1 $([ "$removed" = true ] && echo removed || echo was not listed)"
}

if [ -n "$CLEANED" ]; then
  read_delegation_record "$REPO" gh_read api
  [ "$DELEGATION_CLEANUP" = standalone ] \
    || stop cleanup-delegated "$DELEGATION_REF assigns cleanup to '$DELEGATION_CLEANUP_TO'; PR $CLEANED stays pending until --transferred finds the delegate's transfer record"
  drop_pending "$CLEANED"
  echo "OK cleaned {\"pr\":$CLEANED,\"removed\":$removed}"
  exit 0
fi

if [ -n "$TRANSFERRED" ]; then
  read_delegation_record "$REPO" gh_read api
  facts=$(gh_read pr view "$TRANSFERRED" --repo "$REPO" --json state,headRefOid \
    --jq '[.state, .headRefOid] | @tsv') \
    || lookup_failed pr-view "could not read PR $TRANSFERRED"
  IFS=$'\t' read -r state head <<< "$facts"
  case "$head" in *[!0-9a-f]*|'') lookup_failed pr-view "PR $TRANSFERRED reported head '$head'" ;; esac
  read_transfer_record "$REMOTE" cleanup "$TRANSFERRED" "$head"
  if [ "$TRANSFER_STATE" = current ] && [ "$state" != MERGED ]; then
    TRANSFER_STATE=stale TRANSFER_DETAIL="the transfer record names PR $TRANSFERRED, which reads $state, not MERGED"
  fi
  case "$TRANSFER_STATE" in
    current) ;;
    missing) stop transfer-missing "no transfer record says a delegate took over PR $TRANSFERRED's cleanup; it stays pending" ;;
    *) stop transfer-stale "$TRANSFER_DETAIL; PR $TRANSFERRED stays pending" ;;
  esac
  drop_pending "$TRANSFERRED"
  echo "OK transferred {\"pr\":$TRANSFERRED,\"removed\":$removed}"
  exit 0
fi

DEFAULT=$(gh_read api "repos/$REPO" --jq .default_branch) \
  || lookup_failed repo "could not read $REPO's default branch"
[ -n "$DEFAULT" ] || lookup_failed repo "$REPO reported no default branch"
git_fetch -q --no-tags -- "$REMOTE" "+refs/heads/$DEFAULT:refs/remotes/$REMOTE/$DEFAULT" \
  || lookup_failed base-fetch "could not fetch $DEFAULT from $REMOTE"

LANDING_RECORD_HELPER="$(cd "$(dirname "$0")" && pwd)/landing-record.sh"
[ -r "$LANDING_RECORD_HELPER" ] \
  || lookup_failed record "landing-record.sh is missing beside $0"
# shellcheck source=landing-record.sh
. "$LANDING_RECORD_HELPER"
read_landing_record "refs/remotes/$REMOTE/$DEFAULT" "$DEFAULT"
require_landing_here() {
  read_delegation_record "$REPO" gh_read api
  [ "$DELEGATION_LANDING" = standalone ] \
    || stop landing-delegated "$DELEGATION_REF assigns landing to '$DELEGATION_LANDING_TO'; nothing was listed or recorded, and the lock was not taken or refreshed"
}
require_landing_here

# Repository roles from lowest to highest. The approval label counts when
# its actor's role is at or above the recorded Approver permission.
permission_rank() { # permission_rank <role>: -1 for a role outside the order
  case "$1" in admin) echo 4 ;; maintain) echo 3 ;; write) echo 2 ;; triage) echo 1 ;; read) echo 0 ;; *) echo -1 ;; esac
}

first_span() { printf '%s' "$1" | sed -n 's/^[^`]*`\([^`]*\)`.*$/\1/p'; }
record_span() { first_span "$(record_value "$1")"; }

MECHANISM=$(record_span Mechanism)
[ "$MECHANISM" = label ] \
  || stop unsupported-mechanism "the landing record's mechanism is '${MECHANISM:-missing}'; this version lands only the label mechanism"
APPROVAL=$(record_span Approval)
HANDBACK=$(record_span Hand-back)
PERMISSION=$(record_span "Approver permission")
[ -n "$APPROVAL" ] && [ -n "$HANDBACK" ] && [ -n "$PERMISSION" ] \
  || stop bad-record "the landing record needs Approval, Hand-back, and Approver permission values in backticks; a record naming one Approver login predates this version"
[ "$(permission_rank "$PERMISSION")" -ge 2 ] \
  || stop bad-record "Approver permission '$PERMISSION' is not write, maintain, or admin"
# A bullet present without a backticked value is a mistake, not a request
# for the default.
STALE_MINUTES=$(record_span "Stale lock age")
[ -n "$STALE_MINUTES" ] || [ -z "$(record_value "Stale lock age")" ] \
  || stop bad-record "Stale lock age needs its minutes in backticks"
STALE_MINUTES="${STALE_MINUTES:-240}"
case "$STALE_MINUTES" in ''|0*|*[!0-9]*) stop bad-record "Stale lock age must be a positive number of minutes" ;; esac
[ "${#STALE_MINUTES}" -le 6 ] || stop bad-record "Stale lock age is beyond any useful wait"
# Logins and the marker reach a jq program as string literals, so they get a
# shape that needs no escaping there.
# Reviewer has no default: a missing or unparsed bullet would otherwise
# turn filter 6 off without anyone choosing that.
REVIEWER=$(record_span Reviewer)
[ -n "$REVIEWER" ] \
  || stop bad-record "the landing record needs a Reviewer value in backticks, \`none\` when the project records no reviewer"
MARKER=""
if [ "$REVIEWER" != none ]; then
  case "$REVIEWER" in *[!A-Za-z0-9-]*) stop bad-record "Reviewer '$REVIEWER' is not a GitHub login (omit any [bot] suffix)" ;; esac
  MARKER=$(record_span "Reviewer completion marker")
  case "$MARKER" in ''|*[!A-Za-z0-9._-]*) stop bad-record "a recorded Reviewer needs a Reviewer completion marker of letters, digits, dot, underscore, or hyphen" ;; esac
fi

# --- push-log mode ----------------------------------------------------------

read_lock

refuse_foreign_lock "$RUN"

if [ "${#PUSHED[@]}" -gt 0 ]; then
  # A push without the lock means this run lost it; recording the head
  # would let filter 4 accept a push no lock covered.
  [ -n "$LOCK_OID" ] \
    || stop lock-not-held "run '$RUN' holds no lock, so its push cannot be recorded; list first"
  mkdir -p -- "$PUSHLOG_DIR" || lookup_failed push-log "could not create $PUSHLOG_DIR"
  for p in "${PUSHED[@]}"; do printf '%s %s\n' "$PUSH_PR" "$p"; done >> "$PUSHLOG_DIR/pushed-$RUN" \
    || lookup_failed push-log "could not write the push log"
  hold_lock "$LOCK_PR"
  list=""
  for p in "${PUSHED[@]}"; do list+=",\"$p\""; done
  echo "recorded ${#PUSHED[@]} pushed head(s) of PR $PUSH_PR for run $RUN; lock $LOCK_STATE"
  echo "OK pushed {\"run\":\"$RUN\",\"pr\":$PUSH_PR,\"pushed\":[${list#,}],\"lock\":\"$LOCK_STATE\"}"
  exit 0
fi

# --- readiness filters -------------------------------------------------------

EVALUATOR="$(cd "$(dirname "$0")" && pwd)/export/evaluators/readiness.awk"
[ -f "$EVALUATOR" ] && [ -r "$EVALUATOR" ] \
  || lookup_failed evaluator "export/evaluators/readiness.awk is missing or unreadable beside $0"

pushes_by_run() { # pushes_by_run <pr>: prints the heads this run pushed to it
  [ ! -f "$PUSHLOG_DIR/pushed-$RUN" ] \
    || sed -nE "s/^$1 ([0-9a-f]{40})\$/\1/p" "$PUSHLOG_DIR/pushed-$RUN"
}

US=$'\037'

OWNER="${REPO%%/*}" NAME="${REPO#*/}"
REPO_LC=$(printf '%s' "$REPO" | tr 'A-Z' 'a-z')

open_threads() { # open_threads <pr>: prints the unresolved thread count
  local q n more cursor t_open total
  q='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){pullRequest(number:$n){reviewThreads(first:100){pageInfo{hasNextPage endCursor} nodes{isResolved}}}}}'
  read -r n more cursor <<< "$(gh_read api graphql -f query="$q" -F o="$OWNER" -F r="$NAME" -F n="$1" \
    --jq '.data.repository.pullRequest.reviewThreads | "\([.nodes[] | select(.isResolved == false)] | length) \(.pageInfo.hasNextPage) \(.pageInfo.endCursor // "none")"')"
  case "${n:-x}" in *[!0-9]*) return 1 ;; esac
  total="$n"
  q='query($o:String!,$r:String!,$n:Int!,$c:String!){repository(owner:$o,name:$r){pullRequest(number:$n){reviewThreads(first:100,after:$c){pageInfo{hasNextPage endCursor} nodes{isResolved}}}}}'
  while [ "$more" = true ]; do
    read -r t_open more cursor <<< "$(gh_read api graphql -f query="$q" -F o="$OWNER" -F r="$NAME" -F n="$1" -f c="$cursor" \
      --jq '.data.repository.pullRequest.reviewThreads | "\([.nodes[] | select(.isResolved == false)] | length) \(.pageInfo.hasNextPage) \(.pageInfo.endCursor // "none")"')"
    case "${t_open:-x}" in *[!0-9]*) return 1 ;; esac
    total=$((total + t_open))
  done
  echo "$total"
}

TMPD=$(mktemp -d) || lookup_failed tmp "mktemp failed"
# This replaces the EXIT trap that removes GH_ERR and GH_OUT, so it
# removes all three.
trap 'rm -rf "$TMPD" "$GH_ERR" "$GH_OUT"' EXIT

gh_read pr list --repo "$REPO" --state open --limit 1000 \
  --json number,isDraft,baseRefName,headRefName,headRefOid,isCrossRepository,createdAt,labels \
  --jq '.[] | [(.number|tostring), (.isDraft|tostring), .baseRefName, .headRefName, .headRefOid, (.isCrossRepository|tostring), .createdAt, ([.labels[].name] | join("\u001f"))] | @tsv' \
  > "$TMPD/prs" \
  || lookup_failed pr-list "could not list $REPO's open PRs"

: > "$TMPD/ready"; : > "$TMPD/excluded"; : > "$TMPD/open"

exclude() { # exclude <pr> <filter> <detail>
  printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$TMPD/excluded"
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

# --- the per-run cache --------------------------------------------------------

# One file per PR under listed-<run>, written whole through a temporary file
# and a rename. It holds the key it was written under, the timeline's label
# and force-push events (e lines), the CI runs once read (a runs line, then
# r lines), the head a reviewer round was found complete on, and an end
# line. The cache only saves reads, so a file that doesn't parse is a miss,
# never a result, and a cache that can't be written leaves the list uncached.
CACHE_DIR="$PUSHLOG_DIR/listed-$RUN"
CACHE_WRITABLE=true
TAB=$'\t'
C_EVENTS="" C_HAS_RUNS=false C_RUNS="" C_REVIEWED="" C_STORE=false

cache_reset() { C_EVENTS="" C_HAS_RUNS=false C_RUNS="" C_REVIEWED=""; }

# The key covers every input the cached reads depend on: the landing
# record's values, the PR's listing fields, its count of label and
# force-push events, and its lines in the push log. Prints nothing when it
# can't hash, which turns the cache off for that PR.
cache_key() { # cache_key <num> <listing-fields>... <event-count>
  local key
  key=$({
    printf '%s\n' listed-v1 "$REPO" "$DEFAULT" "$APPROVAL" "$REVIEWER" "$MARKER" "$@"
    [ ! -f "$PUSHLOG_DIR/pushed-$RUN" ] || grep -- "^$1 " "$PUSHLOG_DIR/pushed-$RUN"
  } | git hash-object --stdin 2>/dev/null)
  case "$key" in *[!0-9a-f]*|'') return ;; esac
  printf '%s' "$key"
}

has_paired_backslashes() {
  case "${1//\\\\/}" in *\\*) return 1 ;; esac
}

cache_load() { # cache_load <num> <key> <event-count>: sets C_*, 1 on a miss
  local f="$CACHE_DIR/$1" body
  cache_reset
  [ -n "$2" ] && [ -f "$f" ] || return 1
  body=$(cat -- "$f" 2>/dev/null) || return 1
  [ "$(printf '%s\n' "$body" | head -n 1)" = "key${TAB}$2" ] || return 1
  [ "$(printf '%s\n' "$body" | tail -n 1)" = end ] || return 1
  if printf '%s\n' "$body" | grep -qvE "^(key${TAB}[0-9a-f]+|e${TAB}[a-z_]+(${TAB}[^${TAB}]*){4}|runs|r${TAB}[^${TAB}]*${TAB}[^${TAB}]*|reviewed${TAB}[0-9a-f]{40}|end)\$"; then
    return 1
  fi
  C_EVENTS=$(printf '%s\n' "$body" | sed -n "s/^e${TAB}//p")
  has_paired_backslashes "$C_EVENTS" || { cache_reset; return 1; }
  [ "$(grep -c . <<< "$C_EVENTS")" = "$3" ] || { cache_reset; return 1; }
  if printf '%s\n' "$body" | grep -qx runs; then
    C_HAS_RUNS=true
    C_RUNS=$(printf '%s\n' "$body" | sed -n "s/^r${TAB}//p")
  fi
  C_REVIEWED=$(printf '%s\n' "$body" | sed -n "s/^reviewed${TAB}//p" | head -n 1)
}

cache_store() { # cache_store <num> <key>
  [ "$C_STORE" = true ] && [ "$CACHE_WRITABLE" = true ] || return 0
  local tmp line
  if mkdir -p -- "$CACHE_DIR" 2>/dev/null && tmp=$(mktemp "$CACHE_DIR/.tmp.XXXXXX" 2>/dev/null); then
    if {
      printf 'key\t%s\n' "$2"
      while IFS= read -r line; do [ -z "$line" ] || printf 'e\t%s\n' "$line"; done <<< "$C_EVENTS"
      if [ "$C_HAS_RUNS" = true ]; then
        echo runs
        while IFS= read -r line; do [ -z "$line" ] || printf 'r\t%s\n' "$line"; done <<< "$C_RUNS"
      fi
      [ -z "$C_REVIEWED" ] || printf 'reviewed\t%s\n' "$C_REVIEWED"
      echo end
    } > "$tmp" && mv -f -- "$tmp" "$CACHE_DIR/$1"; then
      return 0
    fi
    rm -f -- "$tmp"
  fi
  CACHE_WRITABLE=false
  echo "${0##*/}: could not write the list cache in $CACHE_DIR; listing on without it" >&2
}

# --- the batched read ----------------------------------------------------------

# One GraphQL read per 50 candidates fetches each one's first page of review
# threads and its count of label and force-push events. The count moves
# whenever the approval label is added or removed or the head is
# force-pushed, which are the events the cached timeline depends on.
BATCH_FIELDS='reviewThreads(first:100){pageInfo{hasNextPage} nodes{isResolved}} timelineItems(itemTypes:[LABELED_EVENT,UNLABELED_EVENT,HEAD_REF_FORCE_PUSHED_EVENT]){filteredCount}'
batch_read() { # batch_read: reads $TMPD/survivors, writes $TMPD/batch
  local nums=() num rest i q
  while IFS=$'\t' read -r num rest; do nums+=("$num"); done < "$TMPD/survivors"
  : > "$TMPD/batch"
  for (( i = 0; i < ${#nums[@]}; i += 50 )); do
    q='query($o:String!,$r:String!){repository(owner:$o,name:$r){'
    for num in "${nums[@]:i:50}"; do q+="p$num:pullRequest(number:$num){$BATCH_FIELDS} "; done
    q+='}}'
    gh_read api graphql -f query="$q" -F o="$OWNER" -F r="$NAME" \
      --jq '.data.repository | to_entries[] | .value as $v | [(.key | ltrimstr("p")),
              (if $v.reviewThreads.nodes == null then "null" else [$v.reviewThreads.nodes[] | select(.isResolved == false)] | length | tostring end),
              ($v.reviewThreads.pageInfo.hasNextPage | tostring), ($v.timelineItems.filteredCount | tostring)] | @tsv' \
      >> "$TMPD/batch" \
      || lookup_failed review-threads "could not read the review threads and event counts of PRs ${nums[*]:i:50}"
  done
}

batch_entry() { # batch_entry <num>: sets B_OPEN, B_MORE, and B_COUNT, or stops
  local line rest
  line=$(awk -F'\t' -v n="$1" '$1 == n { print; exit }' "$TMPD/batch")
  B_OPEN="" B_MORE="" B_COUNT=""
  IFS=$'\t' read -r rest B_OPEN B_MORE B_COUNT <<< "$line"
  case "${B_OPEN:-x}${B_COUNT:-x}" in *[!0-9]*) lookup_failed review-threads "the batched read returned no review threads or event count for PR $1" ;; esac
  case "$B_MORE" in true|false) ;; *) lookup_failed review-threads "the batched read returned no review-thread paging for PR $1" ;; esac
}

# --- the filters ----------------------------------------------------------------

NL=$'\n' CR=$'\r'
mkdir "$TMPD/facts" || lookup_failed tmp "could not create the facts directory"

escaped() ( # escaped <value>: prints it as one line, escaped as the export contract says
  set -o pipefail
  case "$1" in
    *[\\"$TAB$NL$CR"]*)
      printf '%s\n' "$1" \
        | LC_ALL=C sed -e 's/\\/\\\\/g' -e "s/$TAB/\\\\t/g" -e "s/$CR/\\\\r/g" -e '$!s/$/\\n/' \
        | LC_ALL=C tr -d '\n' ;;
    *) printf '%s' "$1" ;;
  esac
)

put_fact() { # put_fact <id> <value>
  local value="$2"
  case "$1" in
    labels|timeline)
      has_paired_backslashes "$value" || lookup_failed evaluator "unexpected TSV escape in $1"
      value="${value//\\\\/$BACKSLASH}" ;;
  esac
  { printf '%s\t' "$1" && escaped "$value" && echo; } > "$TMPD/facts/$1" \
    || lookup_failed evaluator "could not write the $1 fact"
}

BACKSLASH='\'
MAX_FACT_BYTES=1048576 MAX_FACT_LINES=1000 MAX_EVALUATOR_SECONDS=10
within_bounds() { # within_bounds <file>: the export contract's size and text rules
  [ "$(wc -c < "$1")" -le "$MAX_FACT_BYTES" ] \
    && [ "$(wc -l < "$1")" -le "$MAX_FACT_LINES" ] \
    && [ "$(LC_ALL=C tr -d '\11\12\40-\176\200-\377' < "$1" | wc -c)" -eq 0 ]
}

run_evaluator() { # run_evaluator <num> <supplied-evidence>: sets DECISION and its details, or fails the list
  local num="$1" supplied=" $2 " status id value unpaired evidence reason="" operation="" seen=" "
  DECISION="" REASON_FILTER="" REASON="" APPROVED_AT="" APPROVER="" NEEDS=""
  cat "$TMPD"/facts/* > "$TMPD/facts-in" \
    || lookup_failed evaluator "could not collect PR $num's facts"
  within_bounds "$TMPD/facts-in" \
    || lookup_failed evaluator "PR $num's facts are over the evaluator's bounds or hold a control character"
  {
    status=0
    (
      ulimit -t "$MAX_EVALUATOR_SECONDS"
      exec env -i PATH="$PATH" LC_ALL=C awk -f "$EVALUATOR" < "$TMPD/facts-in" 2>/dev/null
    ) || status=$?
    echo "$status" > "$TMPD/evaluator-status"
  } | head -c "$((MAX_FACT_BYTES + 1))" > "$TMPD/evaluated"
  status=$(cat "$TMPD/evaluator-status")
  [ "$status" = 0 ] || lookup_failed evaluator "the readiness evaluator exited $status on PR $num"
  within_bounds "$TMPD/evaluated" && [ -z "$(tail -c 1 "$TMPD/evaluated")" ] \
    || lookup_failed evaluator "the readiness evaluator's output for PR $num is malformed"
  while IFS= read -r value; do
    id="${value%%"$TAB"*}"
    [ "$id" != "$value" ] || lookup_failed evaluator "the readiness evaluator printed a malformed line for PR $num"
    value="${value#*"$TAB"}"
    case "$seen" in *" $id "*) lookup_failed evaluator "the readiness evaluator repeated $id for PR $num" ;; esac
    case "$seen$id" in " decision"|" decision "*) ;; *) lookup_failed evaluator "the readiness evaluator printed no decision first for PR $num" ;; esac
    seen+="$id "
    unpaired="${value//\\\\/}"
    case "$unpaired" in *\\*|*"$TAB"*) lookup_failed evaluator "the readiness evaluator printed a malformed $id for PR $num" ;; esac
    [ -n "$value" ] || lookup_failed evaluator "the readiness evaluator printed an empty $id for PR $num"
    value="${value//\\\\/$BACKSLASH}"
    case "$id" in
      decision) DECISION="$value" ;;
      filter) REASON_FILTER="$value" ;;
      detail) REASON="$value" ;;
      approved-at) APPROVED_AT="$value" ;;
      approver) APPROVER="$value" ;;
      needs) NEEDS="$value" ;;
      reason) reason="$value" ;;
      operation) operation="$value" ;;
      *) lookup_failed evaluator "the readiness evaluator printed an unknown $id line for PR $num" ;;
    esac
  done < "$TMPD/evaluated"
  case "$DECISION $REASON_FILTER $reason $operation$NEEDS" in
    "ready   land"|"excluded 6 review-incomplete ") evidence="timeline roles ci-runs open-threads completed-reviews" ;;
    "excluded 5 unresolved-threads "|"undetermined  missing-evidence completed-reviews") evidence="timeline roles ci-runs open-threads" ;;
    "excluded 4 foreign-force-push hand-back"|"excluded 4 approved-head-unknown hand-back"|"excluded 4 head-not-approved hand-back"|"undetermined  missing-evidence open-threads")
      evidence="timeline roles ci-runs" ;;
    "excluded 3 approver-below-permission "|"undetermined  missing-evidence ci-runs") evidence="timeline roles" ;;
    "excluded 3 no-approval-event "|"undetermined  missing-evidence roles") evidence="timeline" ;;
    "excluded 1 draft "|"excluded 2 not-default-base "|"excluded 3 no-approval-label "|"excluded 3 handed-back "|"excluded 7 fork-head "|"undetermined  missing-evidence timeline") evidence="" ;;
    *) lookup_failed evaluator "the readiness evaluator gave no usable decision for PR $num" ;;
  esac
  for id in $evidence; do
    case "$id $REVIEWER $DECISION" in "completed-reviews none ready") continue ;; esac
    case "$supplied" in *" $id "*) ;; *) lookup_failed evaluator "the readiness evaluator called PR $num $DECISION before its $id were read" ;; esac
  done
  case "$evidence $reason" in
    timeline*" no-approval-event"|" "*) ;;
    *) [ -n "$APPROVER" ] || lookup_failed evaluator "the readiness evaluator named no approver for PR $num" ;;
  esac
  case "$DECISION" in
    ready)
      [[ "$APPROVED_AT" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] \
        && [ -z "$REASON$NEEDS" ] ;;
    excluded)
      [ -n "$REASON" ] && [ -z "$APPROVED_AT$NEEDS" ] ;;
    undetermined)
      case "$supplied" in *" $NEEDS "*) lookup_failed evaluator "the readiness evaluator asked again for PR $num's $NEEDS" ;; esac
      [ -n "$NEEDS" ] && [ -z "$REASON$APPROVED_AT" ] ;;
  esac || lookup_failed evaluator "the readiness evaluator gave no usable decision for PR $num"
}

put_listing_facts() { # put_listing_facts <draft> <base> <oid> <cross> <created> <labels>
  local id
  put_fact draft "$1"
  put_fact base-branch "$2"
  put_fact head "$3"
  put_fact cross-repository "$4"
  put_fact created-at "$5"
  put_fact labels "${6//$US/$NL}"
  for id in timeline ci-runs open-threads completed-reviews; do put_fact "$id" unread; done
  put_fact roles ""
  put_fact own-pushes ""
}

read_timeline() { # read_timeline <num> <key>
  local events
  events=$(gh_read api --paginate "repos/$REPO/issues/$1/timeline?per_page=100" \
    --jq '.[] | select(.event == "labeled" or .event == "unlabeled" or .event == "head_ref_force_pushed") | [.event, .created_at, (.label.name // "-"), (.actor.login // "-"), (.commit_id // "-")] | @tsv') \
    || lookup_failed timeline "could not read PR $1's timeline"
  C_EVENTS="$events"
  # A timeline that disagrees with the batched count (one side saw an
  # event the other hasn't yet) is used for this list but not kept.
  C_STORE=false
  if [ -n "$2" ] && [ "$(grep -c . <<< "$events")" = "$B_COUNT" ]; then C_STORE=true; fi
}

# A pull_request run whose head lives in another repository belongs to a
# fork's PR from a same-named branch.
read_ci_runs() { # read_ci_runs <num> <head-branch>
  C_RUNS=$(gh_read api -X GET --paginate "repos/$REPO/actions/runs" -f event=pull_request \
    -f branch="$2" -f per_page=100 \
    --jq ".workflow_runs[] | select((.head_repository.full_name // \"\" | ascii_downcase) == \"$REPO_LC\") | [.created_at, .head_sha] | @tsv") \
    || lookup_failed actions-runs "could not read PR $1's CI runs"
  C_HAS_RUNS=true
}

completed_reviews() { # completed_reviews <num>: prints each completed round's commit
  gh_read api --paginate "repos/$REPO/issues/$1/comments?per_page=100" \
    --jq ".[] | select(.user.type == \"Bot\" and (.user.login == \"$REVIEWER\" or .user.login == \"${REVIEWER}[bot]\") and (.body | contains(\"$MARKER\"))) | .body | split(\"\\n\")[] | select(contains(\"**Completed**\") and test(\"\`[0-9a-f]{7,40}\`\")) | capture(\"\`(?<sha>[0-9a-f]{7,40})\`\").sha"
}

# Filter 5 stays fresh on every list. A PR with more than one page of
# threads is counted by the paginated read. A reviewer round found complete
# on this head is kept; a missing round is read again, since the reviewer
# may edit its summary in place.
evaluate() { # evaluate <num> <head> <oid> <key>
  local num="$1" head="$2" oid="$3" key="$4" supplied="" value
  if cache_load "$num" "$key" "$B_COUNT"; then
    C_STORE=true
    put_fact timeline "$C_EVENTS"
    supplied+=" timeline"
    if [ "$C_HAS_RUNS" = true ]; then put_fact ci-runs "$C_RUNS"; supplied+=" ci-runs"; fi
    if [ "$C_REVIEWED" = "$oid" ]; then put_fact completed-reviews "$oid"; supplied+=" completed-reviews"; fi
  fi
  value=$(pushes_by_run "$num") || lookup_failed evaluator "could not read the pushes run $RUN recorded for PR $num"
  put_fact own-pushes "$value"
  if [ "$B_MORE" = false ]; then put_fact open-threads "$B_OPEN"; supplied+=" open-threads"; fi
  while :; do
    run_evaluator "$num" "$supplied"
    [ "$DECISION" = undetermined ] || break
    case "$NEEDS" in
      timeline) read_timeline "$num" "$key"; value="$C_EVENTS" ;;
      roles) actor_role "$APPROVER"; value="$APPROVER$TAB$ROLE" ;;
      ci-runs) read_ci_runs "$num" "$head"; value="$C_RUNS" ;;
      open-threads) value=$(open_threads "$num") || lookup_failed review-threads "could not read PR $num's review threads" ;;
      completed-reviews) value=$(completed_reviews "$num") || lookup_failed reviewer "could not read PR $num's comments for the reviewer's summary" ;;
    esac
    put_fact "$NEEDS" "$value"
    supplied+=" $NEEDS"
  done
  if [ "$DECISION" = ready ] && [ "$REVIEWER" != none ]; then C_REVIEWED="$oid"; fi
}

put_fact default-branch "$DEFAULT"
put_fact approval-label "$APPROVAL"
put_fact hand-back-label "$HANDBACK"
put_fact approver-permission "$PERMISSION"
put_fact reviewer "$REVIEWER"

# Pass 1 judges every open PR from the listing alone. The batched read
# covers the survivors, and pass 2 judges them with the facts it reads.
: > "$TMPD/survivors"
while IFS= read -r row; do
  IFS=$'\t' read -r num draft base head oid cross created labels <<< "$row"
  [ -n "$num" ] || continue
  echo "$num" >> "$TMPD/open"
  # The number goes into the batched query's text, so it gets a strict shape.
  case "$num" in 0*|*[!0-9]*|'') lookup_failed pr-list "the PR list reported number '$num'" ;; esac
  case "$oid" in *[!0-9a-f]*|'') lookup_failed pr-list "PR $num reported head '$oid'" ;; esac
  [ "${#oid}" -eq 40 ] || lookup_failed pr-list "PR $num reported head '$oid'"
  put_listing_facts "$draft" "$base" "$oid" "$cross" "$created" "${labels:-}"
  run_evaluator "$num" ""
  if [ "$DECISION" = excluded ]; then
    exclude "$num" "$REASON_FILTER" "$REASON"
  else
    printf '%s\n' "$row" >> "$TMPD/survivors"
  fi
done < "$TMPD/prs"

batch_read
while IFS=$'\t' read -r num rest; do batch_entry "$num"; done < "$TMPD/survivors"

while IFS=$'\t' read -r num draft base head oid cross created labels; do
  batch_entry "$num"
  key=$(cache_key "$num" "$draft" "$base" "$head" "$oid" "$cross" "$created" "$labels" "$B_COUNT")
  put_listing_facts "$draft" "$base" "$oid" "$cross" "$created" "${labels:-}"
  evaluate "$num" "$head" "$oid" "$key"
  cache_store "$num" "$key"
  if [ "$DECISION" = excluded ]; then
    exclude "$num" "$REASON_FILTER" "$REASON"
  else
    printf '%s\t%s\t%s\t%s\n' "$APPROVED_AT" "$num" "$oid" "$head" >> "$TMPD/ready"
  fi
done < "$TMPD/survivors"

# Oldest approval first; a typed order goes ahead of it. An ordered PR that
# is open but not ready holds back every ordered PR after it.
sort -t $'\t' -k1,1 -k2,2n "$TMPD/ready" > "$TMPD/by-approval"
: > "$TMPD/final"
blocker=""
if [ -n "$ORDER" ]; then
  IFS=, read -r -a ordered <<< "$ORDER"
  seen=","
  for n in "${ordered[@]}"; do
    case "$seen" in *",$n,"*) continue ;; esac
    seen+="$n,"
    line=$(awk -F'\t' -v n="$n" '$2 == n' "$TMPD/by-approval")
    if [ -n "$blocker" ] && [ -n "$line" ]; then
      exclude "$n" order "sequenced after #$blocker, which is not ready"
    elif [ -n "$line" ]; then
      printf '%s\n' "$line" >> "$TMPD/final"
    elif grep -qxF -- "$n" "$TMPD/open"; then
      blocker="${blocker:-$n}"
    else
      echo "note: ordered #$n is not an open PR; skipped"
    fi
  done
  awk -F'\t' -v o=",$ORDER," 'index(o, "," $2 ",") == 0' "$TMPD/by-approval" >> "$TMPD/final"
else
  cp "$TMPD/by-approval" "$TMPD/final"
fi

FIRST=$(awk -F'\t' 'NR == 1 { print $2 }' "$TMPD/final")
if [ -n "$FIRST" ]; then
  require_landing_here
  hold_lock "$FIRST"
else
  release_lock "$RUN"
fi

echo "landing record: $MECHANISM mechanism, $APPROVAL by $PERMISSION or higher, hand-back $HANDBACK, reviewer $REVIEWER, stale lock age $STALE_MINUTES minutes"
ready_json="" excluded_json=""
echo "ready:"
while IFS=$'\t' read -r at num oid head; do
  [ -n "$num" ] || continue
  echo "  #$num $head head ${oid:0:7}, approved $at"
  ready_json+=",{\"number\":$num,\"head_oid\":\"$oid\",\"head_branch\":\"$(json_escape "$head")\",\"approved_at\":\"$at\"}"
done < "$TMPD/final"
[ -n "$ready_json" ] || echo "  (none)"
echo "excluded:"
while IFS=$'\t' read -r num filter detail; do
  [ -n "$num" ] || continue
  echo "  #$num filter $filter: $detail"
  excluded_json+=",{\"number\":$num,\"filter\":\"$filter\",\"detail\":\"$(json_escape "$detail")\"}"
done < <(sort -t $'\t' -k1,1n "$TMPD/excluded")
[ -n "$excluded_json" ] || echo "  (none)"
echo "lock: $LOCK_STATE $LOCK_REF for run $RUN${FIRST:+ (PR $FIRST)}"
delegation_summary
pending_cleanup
echo "OK list {\"run\":\"$RUN\",\"lock\":\"$LOCK_STATE\",\"ready\":[${ready_json#,}],\"excluded\":[${excluded_json#,}],\"cleanup_pending\":[${cleanup_json#,}],$(delegation_fields)}"
