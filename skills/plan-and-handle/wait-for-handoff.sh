#!/usr/bin/env bash
# wait-for-handoff.sh: plan-and-handle's wake for route 1 threads, and for
# the issues a batch kept open waits on. Run it as a background command: its
# exit wakes the orchestrator. It only watches. The skill's prose decides what
# a result frees or starts.
#
# Usage:
#   wait-for-handoff.sh --repo <owner/name> [--branch <name>]...
#     [--issue <number>]... [--thread <branch>=<thread-id>]...
#     [--thread-state <command>] [--seen <branch>=<token>]...
#     [--interval <seconds>] [--max-rounds <n>]
#   wait-for-handoff.sh --help
#
# At least one --branch or --issue is required.
#
# --repo          The repository the branches and issues belong to.
# --branch        A running implementer's branch. Repeatable; checked in order.
#                 It must have the safe shape: 1 to 200 bytes of ASCII
#                 letters, digits, . _ - and /; starting with a letter or a
#                 digit; with no .., //, or /.; not ending with / or .; no
#                 part ending with .lock; and not HEAD. Every such name is a
#                 legal git branch.
# --issue         An issue to watch until it closes. A pull request's number
#                 works too. Repeatable; checked in order, after the branches.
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
#   - The PR's body carries the handoff marker for the PR's current head
#     commit.
# A required check that isn't reported yet is pending. Its PR has its head in
# this repository, not in a fork. The marker is
# <!-- plan-and-handle-handoff:v2 head=<head SHA> at=<UTC time> -->, and the
# at part may be missing. The PR's author and any account with write access
# can write it, and the most a forged one does is free a slot early.
#
# The handoff signal is checked before the thread's state, so a thread that
# handed off and then stopped reports HANDED_OFF.
#
# A watched issue is closed when the forge says its state is closed. The line
# doesn't say why: merged, completed, and closed as not planned all print it,
# so the caller reads the forge again before it starts anything. Whoever can
# close the issue can cause the wake, and the most that does is one early
# read.
#
# Exactly one line on stdout:
#   HANDED_OFF <branch> <pr>   exit 0
#   STOPPED <branch> <token>   exit 0
#   CLOSED <issue>             exit 0
#   WAITING <rounds>           exit 3: the round limit ended the wait
# A failed read never ends the wait and never counts as a result. It prints
# one line on stderr and the branch or issue is read again next round:
#   READ_FAILED <branch> <pr|checks|thread-state>: <what went wrong>
#   READ_FAILED #<issue> issue: <what went wrong>
#   UNKNOWN_STATE <branch> <the thread-state command's first line>
# Other exit codes: 64 usage error; 69 gh (GitHub CLI) not found on PATH;
# 70 no temporary file.
set -u

REPO="" THREAD_STATE="" INTERVAL=120 MAX_ROUNDS=14
BRANCHES=() ISSUES=() THREAD_ARGS=() SEEN_ARGS=()

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}

die_usage() { echo "wait-for-handoff.sh: $1" >&2; usage; }

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; sed -n '2,/^set -u$/p' "$0" | sed '$d'; exit 0 ;;
esac

# Print the safe-shape rule a branch name breaks, or nothing. A name can come
# from issue text and reaches gh's arguments, so the script accepts only this
# generic shape, a subset of what git check-ref-format --branch accepts. The
# orchestrator checks the project's own branch rule. The body runs in a
# subshell so LC_ALL=C (ASCII ranges, byte lengths) stays here. With no = in
# the shape, --thread and --seen can split <branch>=<value> at the first =.
branch_shape_error() ( # branch_shape_error <name>
  LC_ALL=C
  case "$1" in
    '') echo "it is empty" ;;
    *[!A-Za-z0-9._/-]*) echo "it may hold only ASCII letters, digits, . _ - and /" ;;
    [!A-Za-z0-9]*) echo "it must start with a letter or a digit" ;;
    *..*|*//*|*/.*) echo "it may not hold .., //, or /." ;;
    */|*.) echo "it may not end with / or ." ;;
    *.lock|*.lock/*) echo "no part of it may end with .lock" ;;
    HEAD) echo "git doesn't allow HEAD as a branch name" ;;
    *) [ "${#1}" -le 200 ] || echo "it is longer than 200 bytes" ;;
  esac
)

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --repo|--branch|--issue|--thread|--thread-state|--seen|--interval|--max-rounds) ;;
    *) die_usage "unknown option: $opt" ;;
  esac
  [ $# -ge 2 ] || die_usage "$opt requires a value"
  val="$2"; shift 2
  case "$opt" in
    --repo) REPO="$val" ;;
    --branch) BRANCHES+=("$val") ;;
    --issue) ISSUES+=("$val") ;;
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

[ "${#BRANCHES[@]}" -gt 0 ] || [ "${#ISSUES[@]}" -gt 0 ] \
  || die_usage "at least one --branch or --issue is required"
# The number goes into a URL path, so it must be digits only. Ten digits is
# more than any forge's issue count and keeps the value out of arithmetic.
i=0
for n in ${ISSUES[@]+"${ISSUES[@]}"}; do
  case "$n" in ''|0*|*[!0-9]*|???????????*) die_usage "--issue must be an issue number" ;; esac
  j=0
  while [ "$j" -lt "$i" ]; do
    [ "${ISSUES[$j]}" != "$n" ] || die_usage "--issue $n is given twice"
    j=$((j + 1))
  done
  i=$((i + 1))
done
# THREADS and SEENS run parallel to BRANCHES (bash 3.2 has no associative
# arrays).
THREADS=() SEENS=()
i=0
for b in ${BRANCHES[@]+"${BRANCHES[@]}"}; do
  shape=$(branch_shape_error "$b")
  [ -z "$shape" ] || die_usage "--branch must be a branch name: $shape"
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
  echo "wait-for-handoff.sh: gh (GitHub CLI) not found on PATH; the wake needs it" >&2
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

read_failed() { # read_failed <branch or #issue> <what> [detail, else stderr's text]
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

# Set PR to the branch's handed-off PR and succeed, or fail. REST, not
# gh pr list: one read gives the head, the head's repository, and the body, so
# the marker is matched against the head it was read with. The PR is bound
# first, because inside test the input is the body. The signal doesn't
# read the at value, so any text without < or > matches.
handed_off() { # handed_off <branch>
  local rows number draft marked head ref base
  if ! rows=$(gh_read api -X GET "repos/$REPO/pulls" -f state=open \
    -f "head=${REPO%%/*}:$1" -f per_page=100 \
    --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | .head.sha as $sha
      | [.number, .draft, ((.body // "") | test("<!-- plan-and-handle-handoff:v2 head=" + $sha + "( at=[^<>]*)? -->")),
         $sha, .head.ref, (.base.ref | @uri)] | @tsv'); then
    read_failed "$1" pr
    return 1
  fi
  while IFS=$'\t' read -r number draft marked head ref base; do
    [ -n "$number" ] || continue
    [ "$ref" = "$1" ] || continue
    case "$number" in *[!0-9]*) read_failed "$1" pr "unexpected pull request row"; continue ;; esac
    case "$base" in ''|*[!A-Za-z0-9._~%-]*) read_failed "$1" pr "unexpected pull request row"; continue ;; esac
    case "$head" in ''|*[!0-9a-f]*) read_failed "$1" pr "unexpected pull request row"; continue ;; esac
    [ "$draft" = false ] || continue
    [ "$marked" = true ] || continue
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

# Is the issue closed? The issues endpoint answers for a pull request's number
# too. The filter matches the state whole, since the shell would strip a
# trailing newline from it. An HTTP error's JSON body, which gh api prints on
# stdout whatever the filter, is then never a close either. The answer must
# also carry the number asked for, so another issue's state never counts. The
# number is digits only (checked above), so it's safe inside the filter.
closed() { # closed <issue>
  local state
  if ! state=$(gh_read api "repos/$REPO/issues/$1" \
    --jq "if (.state == \"closed\" or .state == \"open\") | not then \"unexpected\" elif .number != $1 then \"other\" else .state end"); then
    read_failed "#$1" issue
    return 1
  fi
  case "$state" in
    closed) return 0 ;;
    open) return 1 ;;
    other) read_failed "#$1" issue "the answer names another issue"; return 1 ;;
  esac
  read_failed "#$1" issue "unexpected issue state"
  return 1
}

PR="" TOKEN="" round=1
while :; do
  i=0
  for b in ${BRANCHES[@]+"${BRANCHES[@]}"}; do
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
  for n in ${ISSUES[@]+"${ISSUES[@]}"}; do
    if closed "$n"; then
      printf 'CLOSED %s\n' "$n"
      exit 0
    fi
  done
  [ "$round" -lt "$MAX_ROUNDS" ] || break
  round=$((round + 1))
  sleep "$INTERVAL"
done
printf 'WAITING %s\n' "$MAX_ROUNDS"
exit 3
