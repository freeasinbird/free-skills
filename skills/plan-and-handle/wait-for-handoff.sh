#!/usr/bin/env bash
# wait-for-handoff.sh: plan-and-handle's wake for route 1 threads. Run it as
# a background command: its exit wakes the orchestrator. It only watches. The
# skill's prose decides what a result frees.
#
# Usage:
#   wait-for-handoff.sh --repo <owner/name> --branch <name> [--branch <name>]...
#     [--thread <branch>=<thread-id>]... [--thread-state <command>]
#     [--seen <branch>=<token>]... [--interval <seconds>] [--max-rounds <n>]
#
# --repo          The repository the branches belong to.
# --branch        A running implementer's branch. Repeatable; checked in order.
# --thread        The thread implementing a branch, one per branch. Needs
#                 --thread-state. A branch without one is watched on the
#                 forge only.
# --thread-state  A shell command that prints one thread's state, run as
#                 sh -c "<command>" sh "<thread-id>". Its first line is
#                 "running" or "stopped <token>". The token is one word that
#                 changes when the thread runs again and stays the same while
#                 the thread is idle. The command must end by itself: like
#                 gh's reads, it has no time limit here.
# --seen          A stop the orchestrator already read: while the thread
#                 reports that token, it counts as running. One per branch.
# --interval      Seconds between rounds (default 120).
# --max-rounds    Rounds before the wait ends by itself (default 14: about 26
#                 minutes plus the reads, so it ends before a host that stops
#                 background commands at 30 minutes kills it).
#
# Handoff signal. A branch is handed off when all of these hold:
#   - Its PR is open and not a draft.
#   - No required check is pending.
#   - A PR comment carries the handoff marker for the PR's current head
#     commit.
# A required check that isn't reported yet is pending. Its PR has its head in
# this repository, not in a fork. The marker is
# <!-- plan-and-handle-handoff:v1 head=<head SHA> --> in a comment by the
# PR's author, so no other account's PR or comment frees a slot.
#
# The handoff signal is checked before the thread's state, so a thread that
# handed off and then stopped reports HANDED_OFF.
#
# Exactly one line on stdout:
#   HANDED_OFF <branch> <pr>   exit 0
#   STOPPED <branch> <token>   exit 0
#   WAITING <rounds>           exit 3: the round limit ended the wait
# A failed read never ends the wait and never counts as a result. It prints
# one line on stderr and the branch is read again next round:
#   READ_FAILED <branch> <pr|checks|comments|thread-state>: <what went wrong>
#   UNKNOWN_STATE <branch> <the thread-state command's first line>
# Other exit codes: 64 usage error; 69 gh (GitHub CLI) not found on PATH;
# 70 no temporary file.
set -u

REPO="" THREAD_STATE="" INTERVAL=120 MAX_ROUNDS=14
BRANCHES=() THREAD_ARGS=() SEEN_ARGS=()

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}

die_usage() { echo "wait-for-handoff.sh: $1" >&2; usage; }

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --repo|--branch|--thread|--thread-state|--seen|--interval|--max-rounds) ;;
    *) die_usage "unknown option: $opt" ;;
  esac
  [ $# -ge 2 ] || die_usage "$opt requires a value"
  val="$2"; shift 2
  case "$opt" in
    --repo) REPO="$val" ;;
    --branch) BRANCHES+=("$val") ;;
    --thread) THREAD_ARGS+=("$val") ;;
    --thread-state) THREAD_STATE="$val" ;;
    --seen) SEEN_ARGS+=("$val") ;;
    --interval) INTERVAL="$val" ;;
    --max-rounds) MAX_ROUNDS="$val" ;;
  esac
done

case "$REPO" in
  */*/*|*[!A-Za-z0-9._/-]*) die_usage "--repo must be owner/name" ;;
  ?*/?*) ;;
  *) die_usage "--repo must be owner/name" ;;
esac
# Lengths are capped so no value overflows bash's arithmetic.
case "$INTERVAL" in ''|0?*|*[!0-9]*|??????*) die_usage "--interval must be a whole number of seconds" ;; esac
case "$MAX_ROUNDS" in ''|0*|*[!0-9]*|??????*) die_usage "--max-rounds must be a positive whole number" ;; esac

[ "${#BRANCHES[@]}" -gt 0 ] || die_usage "at least one --branch is required"
# THREADS and SEENS run parallel to BRANCHES (bash 3.2 has no associative
# arrays).
THREADS=() SEENS=()
i=0
for b in "${BRANCHES[@]}"; do
  case "$b" in
    ''|-*|*[[:space:]]*|*[[:cntrl:]]*) die_usage "--branch must be a branch name" ;;
    *=*) die_usage "a branch name with = can't be paired with --thread or --seen" ;;
  esac
  j=0
  while [ "$j" -lt "$i" ]; do
    [ "${BRANCHES[$j]}" != "$b" ] || die_usage "--branch $b is given twice"
    j=$((j + 1))
  done
  THREADS+=("") SEENS+=("")
  i=$((i + 1))
done

# Set PAIR_AT to the index of the branch a <branch>=<value> argument names,
# and PAIR_VALUE to its value. Split at the first =, since thread ids and
# tokens hold : and % and may hold =.
split_pair() { # split_pair <option> <argument>
  local name
  case "$2" in ?*=?*) ;; *) die_usage "$1 must be <branch>=<value>" ;; esac
  name="${2%%=*}"
  PAIR_VALUE="${2#*=}"
  case "$PAIR_VALUE" in *[[:space:]]*|*[[:cntrl:]]*) die_usage "$1 $name: the value must be one word" ;; esac
  PAIR_AT=0
  while [ "$PAIR_AT" -lt "${#BRANCHES[@]}" ]; do
    [ "${BRANCHES[$PAIR_AT]}" != "$name" ] || return 0
    PAIR_AT=$((PAIR_AT + 1))
  done
  die_usage "$1 names $name, which no --branch lists"
}

for arg in ${THREAD_ARGS[@]+"${THREAD_ARGS[@]}"}; do
  split_pair --thread "$arg"
  [ -z "${THREADS[$PAIR_AT]}" ] || die_usage "--thread is given twice for ${BRANCHES[$PAIR_AT]}"
  THREADS[PAIR_AT]="$PAIR_VALUE"
done
for arg in ${SEEN_ARGS[@]+"${SEEN_ARGS[@]}"}; do
  split_pair --seen "$arg"
  [ -n "${THREADS[$PAIR_AT]}" ] || die_usage "--seen needs a --thread for ${BRANCHES[$PAIR_AT]}"
  [ -z "${SEENS[$PAIR_AT]}" ] || die_usage "--seen is given twice for ${BRANCHES[$PAIR_AT]}"
  SEENS[PAIR_AT]="$PAIR_VALUE"
done
# Either flag alone would watch no thread while looking as if it did.
if [ "${#THREAD_ARGS[@]}" -gt 0 ] && [ -z "$THREAD_STATE" ]; then die_usage "--thread needs --thread-state"; fi
if [ "${#THREAD_ARGS[@]}" -eq 0 ] && [ -n "$THREAD_STATE" ]; then die_usage "--thread-state needs --thread"; fi

command -v gh >/dev/null 2>&1 || {
  echo "wait-for-handoff.sh: gh (GitHub CLI) not found on PATH; route 1 needs it for its wake" >&2
  exit 69
}

ERR=$(mktemp) || { echo "wait-for-handoff.sh: mktemp failed" >&2; exit 70; }
trap 'rm -f -- "$ERR"' EXIT

# Go's http2debug trace prints the Authorization header unredacted, and gh's
# own debug output carries headers, so neither may reach a READ_FAILED line.
# GH_DEBUG is set empty, not unset: gh falls back to the legacy DEBUG
# variable when it's unset.
GH_GODEBUG=$(printf '%s' "${GODEBUG:-}" | sed -E 's/(^|,)[^,]*http2debug[^,]*//g; s/^,//')
gh_read() {
  GH_DEBUG='' GODEBUG="$GH_GODEBUG" gh "$@" 2>"$ERR" </dev/null
}

# One printable line of at most 300 bytes, whatever the source held.
one_line() { LC_ALL=C tr '\n\r\t' '   ' | LC_ALL=C tr -d '\000-\037\177' | head -c 300; }

read_failed() { # read_failed <branch> <what> [detail, else stderr's text]
  local detail="${3:-}"
  [ -n "$detail" ] || detail=$(one_line < "$ERR")
  echo "READ_FAILED $1 $2: ${detail:-no error output}" >&2
}

# The base branch's required check names, one per line, from branch protection
# and from rulesets. A host without rulesets answers 404, and a plan without
# them says to upgrade; both mean it has none. Each read is captured first,
# because on an HTTP error gh api prints the error's JSON body on stdout,
# whatever the filter. A ruleset's required workflow names no check, so one
# that isn't reported yet can't be noticed here.
required_contexts() { # required_contexts <branch> <base, URI-encoded>
  local protection rules
  protection=$(gh_read api "repos/$REPO/branches/$2" \
    --jq '.protection.required_status_checks.contexts // [] | .[]') \
    || { read_failed "$1" checks; return 1; }
  if ! rules=$(gh_read api --paginate "repos/$REPO/rules/branches/$2?per_page=100" \
    --jq '.[] | select(.type == "required_status_checks") | .parameters.required_status_checks[].context'); then
    grep -qE '\(HTTP 404\)|Upgrade to GitHub' "$ERR" || { read_failed "$1" checks; return 1; }
    rules=""
  fi
  printf '%s\n%s\n' "$protection" "$rules"
}

# Are the PR's required checks concluded? gh lists only the checks already
# reported on the head, so each required name must also be among them: a check
# that waits for other jobs to finish isn't reported until they have.
# gh 2.99 exits 0 with --json even while a check is pending, and other
# versions exit 8, so the output decides and the exit code doesn't. A PR with
# no checks is a failure with a message.
checks_concluded() { # checks_concluded <branch> <pr> <base, URI-encoded>
  local out reported contexts context
  out=$(gh_read pr checks "$2" --repo "$REPO" --required --json name,bucket \
    --jq 'if type == "array" then (if any(.[]; .bucket == "pending") then "pending" else "concluded", .[].name end) else "unexpected" end')
  case "${out%%$'\n'*}" in
    concluded) reported="${out#concluded}" ;;
    pending) return 1 ;;
    *)
      if [ -n "$out" ] || ! grep -qE '^no (required )?checks reported' "$ERR"; then
        read_failed "$1" checks
        return 1
      fi
      reported="" ;;
  esac
  contexts=$(required_contexts "$1" "$3") || return 1
  while IFS= read -r context; do
    case "$reported"$'\n' in *$'\n'"$context"$'\n'*) ;; *) [ -z "$context" ] || return 1 ;; esac
  done <<<"$contexts" || return 1 # bash 3.2 skips the loop when the temp disk is full
  return 0
}

# Is there a comment by the PR's author with the marker for this head?
marker_posted() { # marker_posted <branch> <pr> <head> <author-id>
  local out
  # The interpolated values are a PR number, a hex SHA, and a numeric user
  # id, each checked by the caller, so none can change the filter.
  if ! out=$(gh_read api --paginate "repos/$REPO/issues/$2/comments?per_page=100" \
    --jq ".[] | select(.user.id == $4) | select((.body // \"\") | contains(\"<!-- plan-and-handle-handoff:v1 head=$3 -->\")) | .id"); then
    read_failed "$1" comments
    return 1
  fi
  [ -n "$out" ]
}

# Set PR to the branch's handed-off PR and succeed, or fail. REST, not
# gh pr list: both reads then name an author by the same numeric id, while
# gh pr spells an app's login differently on a PR and on a comment.
handed_off() { # handed_off <branch>
  local rows number draft head author ref base
  if ! rows=$(gh_read api -X GET "repos/$REPO/pulls" -f state=open \
    -f "head=${REPO%%/*}:$1" -f per_page=100 \
    --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .draft, .head.sha, .user.id, .head.ref, (.base.ref | @uri)] | @tsv'); then
    read_failed "$1" pr
    return 1
  fi
  while IFS=$'\t' read -r number draft head author ref base; do
    [ -n "$number" ] || continue
    [ "$ref" = "$1" ] || continue
    case "$number$author" in *[!0-9]*) read_failed "$1" pr "unexpected pull request row"; continue ;; esac
    case "$base" in ''|*[!A-Za-z0-9._~%-]*) read_failed "$1" pr "unexpected pull request row"; continue ;; esac
    case "$head" in ''|*[!0-9a-f]*) read_failed "$1" pr "unexpected pull request row"; continue ;; esac
    [ "$draft" = false ] || continue
    marker_posted "$1" "$number" "$head" "$author" || continue
    checks_concluded "$1" "$number" "$base" || continue
    PR="$number"
    return 0
  done <<<"$rows"
  return 1
}

# Set TOKEN to the thread's unread stop and succeed, or fail.
stopped() { # stopped <branch> <thread-id> <seen>
  local out token
  if ! out=$(sh -c "$THREAD_STATE" sh "$2" 2>"$ERR" </dev/null); then
    read_failed "$1" thread-state
    return 1
  fi
  out="${out%%$'\n'*}"
  case "$out" in
    running) return 1 ;;
    "stopped "?*)
      token="${out#stopped }"
      case "$token" in
        *[[:space:]]*|*[[:cntrl:]]*) ;;
        *)
          [ "$token" != "$3" ] || return 1
          TOKEN="$token"
          return 0 ;;
      esac ;;
  esac
  echo "UNKNOWN_STATE $1 $(printf '%s' "$out" | one_line)" >&2
  return 1
}

PR="" TOKEN="" round=1
while :; do
  i=0
  for b in "${BRANCHES[@]}"; do
    if handed_off "$b"; then
      printf 'HANDED_OFF %s %s\n' "$b" "$PR"
      exit 0
    fi
    if [ -n "${THREADS[$i]}" ] && stopped "$b" "${THREADS[$i]}" "${SEENS[$i]}"; then
      printf 'STOPPED %s %s\n' "$b" "$TOKEN"
      exit 0
    fi
    i=$((i + 1))
  done
  [ "$round" -lt "$MAX_ROUNDS" ] || break
  round=$((round + 1))
  sleep "$INTERVAL"
done
printf 'WAITING %s\n' "$MAX_ROUNDS"
exit 3
