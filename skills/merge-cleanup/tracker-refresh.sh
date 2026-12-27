#!/usr/bin/env bash
# tracker-refresh.sh: compute the merge-time refresh of one tracker on the
# shared tracker format (agent-setup's references/tracker-format.md §refresh)
# and print the refreshed Markdown. Read-only by construction: it reads the
# tracker and its units with gh and writes nothing to the forge. The
# whole-body write belongs to tracker-write.sh, which runs this command,
# rereads the tracker right before it writes, and reruns this command to
# verify the write.
#
# The three AWK programs under export/evaluators/ beside this script read the
# tracker and each Dependencies field and compute the refresh. This script
# reads the forge, hands them facts, and runs them in the C locale.
#
# Usage:
#   tracker-refresh.sh --repo host/owner/name --issue N [--comment ID]
#   tracker-refresh.sh --help
#
# Without --comment it refreshes the issue body; with it, that one comment on
# the issue, for a tracker kept in a comment. Every unit is a `- [ ] <ref>`
# line under `## Units`; a chart node maps to a unit by the first reference in
# its label, and a node that maps to no unit is left alone.
#
# The refresh, from each unit issue's state and Dependencies field:
#   - A unit is merged when its pull request is merged, or its issue is
#     closed as completed by a pull request merged in the issue's repository
#     or by an account that can write to that repository. Any other close is
#     not merged: a close as not planned, a close by a bot, a deleted
#     account, or a user below write, or a close with no close event. An
#     unmerged closed pull request, or an open issue or pull request, is not
#     merged. Units and open units' prerequisites are read in batched GraphQL
#     queries per repository that return each issue's last close event with
#     its state; the close event and its user actor's permission are used
#     only for an issue closed as completed. When a batch fails or omits a
#     usable record, the script falls back to per-issue reads, each once per
#     run, and a failure of a per-issue or permission read is a lookup
#     failure like any other. A permission the forge withholds for want of
#     push access counts as no writer.
#   - Tick every merged unit's line and double-border its node. Never remove a
#     tick or a double border; one that issue state does not support is left
#     and reported.
#   - A unit is startable when its issue is open, its node is in neither the
#     `fenced` nor the `owner` class, its Dependencies field parses and has
#     no `Blocker` line and no `stacked-on` target, and every `starts-after`
#     prerequisite is merged. `merges-after`, `exclusive-with`, `soft`, and
#     `expected additive overlap` do not gate a start.
#   - An open unit whose Dependencies field stacks it on a pull request, an
#     issue, or a branch is held the same way as the cases below, since this
#     command does not read the base pull request. It is a valid field, not
#     one that fails to parse.
#   - An open unit whose Dependencies field is missing or does not parse, or
#     has a line whose first word is `Blocker`, is held: it is left out of
#     the startable set, and the stderr line names it and why under `left`.
#     A body with more than one Dependencies field, as a heading or a lead
#     line such as `**Dependencies.**`, is held too. A heading or lead inside
#     a fenced code block or an HTML comment is an example, not a field; one
#     inside a block whose end the scan cannot place holds the unit.
#   - Rewrite the `class ... startable` line and the **Startable now** bullet
#     with that set in Units order. Edges, labels, other classes, and every
#     other line stay as they are.
#
# Stdout is the refreshed text exactly, ready for `gh issue edit --body-file`
# or a comment PATCH. One status line goes to stderr, always as its last
# line; it begins `OK unchanged` when the tracker already matches its
# refresh and `OK changed` otherwise, then lists what was ticked and
# double-bordered, the startable set, and anything left that issue state
# does not support. A batched query is tried once; on failure it logs one
# stderr line before the status line and falls back to per-issue reads. A
# per-issue, tracker, comment, or permission read that fails transiently (a
# timeout, a dropped connection, truncated JSON, a 5xx, a rate limit) is
# tried up to three times; each retry first logs one stderr line naming the
# read, so those lines come before the status line. Exit codes:
#   0   refreshed text printed, whether or not anything changed
#   2   STOP: the tracker is closed, the comment is not on it, or the text is
#       not on the shared tracker format (including a unit line, class line,
#       or unit node it cannot read exactly), holds a control character other
#       than tab, line feed, or carriage return, or is too long to read
#   4   LOOKUP_FAILED: a read failed, a unit is listed twice, a node maps
#       to units ambiguously (a unit's node ID declared more than once, on
#       its own line or inline on an edge), or an evaluator gave no usable
#       decision. Dependencies parsing fails closed per unit: a shape it does
#       not know, a control character, or a body too long to read holds that
#       unit rather than dropping a prerequisite, and the run goes on.
#   64  usage on stderr
#   69  gh, awk, or an evaluator file missing
#
# Runs under bash 3.2 (macOS /bin/bash) and BWK awk, as well as newer bash.
set -u

ISSUE="" REPO_SPEC="" COMMENT=""

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; sed -n '2,/^set -u$/p' "$0" | sed '$d'; exit 0 ;;
esac

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --repo|--issue|--comment) ;;
    *) echo "tracker-refresh.sh: unknown option: $opt" >&2; usage ;;
  esac
  [ $# -ge 2 ] || { echo "tracker-refresh.sh: $opt requires a value" >&2; usage; }
  val="$2"; shift 2
  # An unset variable passed as a value must not drop the flag silently.
  [ -n "$val" ] || { echo "tracker-refresh.sh: $opt requires a non-empty value" >&2; usage; }
  case "$opt" in
    --repo) REPO_SPEC="$val" ;;
    --issue) ISSUE="$val" ;;
    --comment) COMMENT="$val" ;;
  esac
done

[ -n "$REPO_SPEC" ] && [ -n "$ISSUE" ] || usage
case "$ISSUE" in ''|*[!0-9]*|0*)
  echo "tracker-refresh.sh: --issue must be a positive integer without leading zeros" >&2; usage ;;
esac
case "$COMMENT" in
  '') ;;
  *[!0-9]*|0*)
    echo "tracker-refresh.sh: --comment must be a positive integer without leading zeros" >&2; usage ;;
esac
case "$REPO_SPEC" in
  */*/*/*|*[!A-Za-z0-9._/-]*)
    echo "tracker-refresh.sh: --repo must be host/owner/name" >&2; usage ;;
  ?*/?*/?*) ;;
  *) echo "tracker-refresh.sh: --repo must be host/owner/name" >&2; usage ;;
esac
FORGE_HOST="${REPO_SPEC%%/*}"
REPO="${REPO_SPEC#*/}"
case "$FORGE_HOST" in
  ''|*[!A-Za-z0-9.-]*|.*|-*|*..*|*.-*|*-.|*.)
    echo "tracker-refresh.sh: --repo has an invalid host" >&2; usage ;;
esac

for tool in gh awk; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "tracker-refresh.sh: $tool not found on PATH" >&2
    exit 69
  }
done

EVALUATORS="$(dirname "$0")/export/evaluators"
for evaluator in tracker-units unit-dependencies tracker-refresh; do
  [ -f "$EVALUATORS/$evaluator.awk" ] && [ -r "$EVALUATORS/$evaluator.awk" ] || {
    echo "tracker-refresh.sh: cannot read $EVALUATORS/$evaluator.awk" >&2
    exit 69
  }
done

TMPD=$(mktemp -d) || { echo "tracker-refresh.sh: mktemp failed" >&2; exit 69; }
trap 'rm -rf "$TMPD"' EXIT
REPO_LC=$(printf '%s' "$REPO" | tr 'A-Z' 'a-z')

stop() { echo "tracker-refresh.sh: STOP $1" >&2; exit 2; }
lookup_failed() { echo "tracker-refresh.sh: LOOKUP_FAILED $1" >&2; exit 4; }

# Forge reads, with land-approved-prs/landed-since.sh's bounded retry.
# Copied, not shared: each skill installs on its own, so merge-cleanup
# must not depend on land-approved-prs. Keep the classification, bound,
# and backoff in step with that copy.
# Batched GraphQL reads try once and fall back to per-issue gh_read calls on
# failure, logging one stderr line without quoting gh's stderr.
# GH_ERR holds one attempt's stderr only to classify the failure; it is
# never printed, since gh's error text can carry a response body. GH_OUT
# holds one attempt's output, so a retry never follows a failed attempt's
# partial output.
GH_ERR="$TMPD/gh.err" GH_OUT="$TMPD/gh.out"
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
# gh_read <label> <gh args...>: run one forge read and print its output.
# GH_DEBUG is set empty, not unset: gh falls back to the legacy DEBUG
# variable when GH_DEBUG is unset, and debug output carries headers and
# response bodies. A transient failure (a timeout, a dropped connection,
# truncated JSON, a 5xx, a rate limit) is retried after 1 s and then 2 s,
# with one stderr line per retry naming the read by its label; a permanent
# one fails at once. Writes never come through here.
GH_READ_ATTEMPTS=3
gh_read() {
  local label="$1" attempt=1 rc
  shift
  while :; do
    GH_DEBUG= GODEBUG="$GH_GODEBUG" gh "$@" </dev/null >"$GH_OUT" 2>"$GH_ERR" \
      && { cat -- "$GH_OUT"; return; }
    rc=$?
    { [ "$attempt" -lt "$GH_READ_ATTEMPTS" ] && ! gh_err_permanent; } || return "$rc"
    echo "tracker-refresh.sh: forge read failed (attempt $attempt of $GH_READ_ATTEMPTS): $label; retrying in ${attempt}s" >&2
    sleep "$attempt"
    attempt=$((attempt + 1))
  done
}

TAB=$(printf '\t') CR=$(printf '\r')
MAX_FACT_BYTES=1048576 MAX_FACT_LINES=1000
over_bounds() {
  local counts
  counts=$(wc -lc <"$1") || no_facts
  set -- $counts
  [ "$1" -gt "$MAX_FACT_LINES" ] || [ "$2" -gt "$MAX_FACT_BYTES" ]
}
has_control() {
  local found
  found=$(set -o pipefail; LC_ALL=C tr -d '\11\12\15\40-\176\200-\377' <"$1" | wc -c) || no_facts
  [ "$found" -ne 0 ]
}
has_nul() {
  local found
  found=$(set -o pipefail; LC_ALL=C tr -cd '\000' <"$1" | wc -c) || no_facts
  [ "$found" -ne 0 ]
}
print_fact() {
  local statuses
  printf '%s\t' "$1"
  LC_ALL=C sed -e 's/\\/\\\\/g' -e "s/$TAB/\\\\t/g" -e "s/$CR/\\\\r/g" "$2" \
    | LC_ALL=C awk '{ printf "%s%s", (NR == 1 ? "" : "\\n"), $0 } END { print "" }'
  statuses="${PIPESTATUS[*]}"
  [ "$statuses" = "0 0" ]
}
print_decoded() {
  LC_ALL=C awk -F '\t' -v id="$1" '
    BEGIN { plain["n"] = "\n"; plain["t"] = "\t"; plain["r"] = "\r" }
    $1 == id && !found++ {
      total = split($2, part, /\\/)
      printf "%s", part[1]
      for (i = 2; i <= total; i++)
        if (part[i] == "") printf "\\%s", part[++i]
        else printf "%s%s", plain[substr(part[i], 1, 1)], substr(part[i], 2)
    }
    END { exit found != 1 }
  ' "$2"
}
evaluate() {
  local id="" statuses
  DECISION=""
  env -i PATH="$PATH" LC_ALL=C awk -f "$EVALUATORS/$1.awk" <"$2" 2>/dev/null \
    | head -c "$((MAX_FACT_BYTES + 1))" >"$3"
  statuses="${PIPESTATUS[*]}"
  [ "$statuses" = "0 0" ] && ! over_bounds "$3" || return 1
  IFS="$TAB" read -r id DECISION <"$3"
  [ "$id" = decision ]
}
no_facts() { lookup_failed "the facts for the evaluators could not be written"; }
no_decision() { lookup_failed "$1 gave no usable decision"; }
end_on_reason() {
  local reason
  reason=$(print_decoded reason "$2") || no_decision "$1"
  case "$DECISION" in
    stop) stop "$reason" ;;
    ambiguous|missing-evidence) lookup_failed "$reason" ;;
    *) no_decision "$1" ;;
  esac
}
read_dependencies() {
  local key="$1" shown="$2" body="$3" facts="$TMPD/unit-facts" refusal=""
  DEPS="$TMPD/deps.${key%%/*}~${key#*/}"
  [ ! -f "$DEPS" ] || return 0
  if has_control "$body"; then
    refusal="the body of $shown holds a control character"
  else
    {
      printf 'repository\t%s\nunit\t%s\nunit-ref\t%s\n' "${key%#*}" "$key" "$shown" \
        && print_fact unit-body "$body"
    } >"$facts" || return 1
    ! over_bounds "$facts" || refusal="the body of $shown is too long to read"
  fi
  if [ -n "$refusal" ]; then
    printf 'decision\theld\nreason\t%s\n' "$refusal" >"$DEPS"
    return
  fi
  evaluate unit-dependencies "$facts" "$TMPD/deps" || return 1
  case "$DECISION" in stated|held) mv "$TMPD/deps" "$DEPS" ;; *) return 1 ;; esac
}

# closed_state <owner/repo> <N>: set STATE to MERGED or CLOSED for an issue
# closed as completed. It reads the close, not the issue's author: the
# author may close their own issue as completed with nothing landed. Only a
# pull request merged in the issue's own repository as closer, or a user
# actor with admin or write on that repository, makes it MERGED. A login that is not a plain
# GitHub login never reaches the permission path and counts as no writer.
# GitHub shows a permission only to an account with push access, so its
# refusal for that reason is an answer, not a failed read: the closer can't
# be shown to write here, and the close counts as unmerged. Cached per
# issue, since a unit can also be another unit's prerequisite.
BATCH_JQ_CORE='select((.data | type) == "object" and (.data.repository | type) == "object")
| .data.repository | to_entries[]
| select((.key | type) == "string" and (.key | test("^i[0-9]+$")) and (.value | type) == "object")
| .key as $k | .value as $v
| ($v.__typename) as $t | ($v.state) as $s
| select(
    (($t == "Issue" and ($s == "OPEN" or $s == "CLOSED"))
     or ($t == "PullRequest" and ($s == "OPEN" or $s == "CLOSED" or $s == "MERGED") and $v.stateReason == null))
    and ($t != "Issue" or (
      ($v | has("stateReason"))
      and ($v.stateReason == null or (($v.stateReason | type) == "string" and ($v.stateReason | test("[\t\r\n\\\\]") | not)))
      and ($v.timelineItems | type) == "object"
      and ($v.timelineItems.nodes | type) == "array"
      and ($v.timelineItems.nodes | length) <= 1
      and (($v.timelineItems.nodes | length) == 0 or (
        ($v.timelineItems.nodes[0] | type) == "object"
        and ($v.timelineItems.nodes[0] | has("actor"))
        and ($v.timelineItems.nodes[0] | has("closer"))
        and ($v.timelineItems.nodes[0].actor == null or (
          ($v.timelineItems.nodes[0].actor | type) == "object"
          and ($v.timelineItems.nodes[0].actor.__typename | type) == "string"
          and ($v.timelineItems.nodes[0].actor.__typename | length) > 0
          and ($v.timelineItems.nodes[0].actor.__typename | test("[\t\r\n\\\\]") | not)
          and ($v.timelineItems.nodes[0].actor.login | type) == "string"
          and ($v.timelineItems.nodes[0].actor.login | length) > 0
          and ($v.timelineItems.nodes[0].actor.login | test("[\t\r\n\\\\]") | not)
        ))
        and ($v.timelineItems.nodes[0].closer == null or (
          ($v.timelineItems.nodes[0].closer | type) == "object"
          and ($v.timelineItems.nodes[0].closer.__typename | type) == "string"
          and ($v.timelineItems.nodes[0].closer.__typename | length) > 0
          and ($v.timelineItems.nodes[0].closer.__typename | test("[\t\r\n\\\\]") | not)
          and (if $v.timelineItems.nodes[0].closer.__typename == "PullRequest" then
            ($v.timelineItems.nodes[0].closer.merged | type) == "boolean"
            and ($v.timelineItems.nodes[0].closer.repository | type) == "object"
            and ($v.timelineItems.nodes[0].closer.repository.nameWithOwner | type) == "string"
            and ($v.timelineItems.nodes[0].closer.repository.nameWithOwner | length) > 0
            and ($v.timelineItems.nodes[0].closer.repository.nameWithOwner | test("[\t\r\n\\\\]") | not)
          else
            $v.timelineItems.nodes[0].closer.merged == null
            and $v.timelineItems.nodes[0].closer.repository == null
          end)
        ))
      ))
    ))'
BATCH_JQ_EMIT='| ([$k, "S", $s, (if $t == "Issue" then ($v.stateReason // "") else "" end)] | @tsv),
  (if $t == "Issue" then ($v.timelineItems.nodes[0] // {}) else {} end
   | [$k, "C", (.actor.__typename // ""), (.actor.login // ""), (.closer.__typename // ""), ((.closer.merged // false) | tostring), (.closer.repository.nameWithOwner // "")] | @tsv)'
BATCH_JQ_BODY="$BATCH_JQ_CORE"' and ($v.body | type) == "string")
'"$BATCH_JQ_EMIT"',
  (($v.body + "\n") | split("\n")[:-1][] | "\($k)\tB\t\(.)")'
BATCH_JQ_NOBODY="$BATCH_JQ_CORE"')
'"$BATCH_JQ_EMIT"

IFS= read -r -d '' BATCH_SPLIT_AWK <<'AWK' || true
BEGIN {
  m = split(aliases, arr, " ")
  for (i = 1; i <= m; i++) {
    if (arr[i] ~ /^i[0-9]+$/) REQ[arr[i]] = substr(arr[i], 2)
  }
  cur = ""
}
{
  a = $1
  if (a != cur) {
    if (cur != "") CLOSED_ALIAS[cur] = 1
    cur = a
    if (a in CLOSED_ALIAS) BAD[a] = 1
  }
  if (!(a in REQ)) next
  if (a in BAD) next
  kind = $2
  if (kind == "S") {
    if (NF != 4 || SC[a] != 0 || CC[a] != 0 || BC[a] != 0) { BAD[a] = 1; next }
    if ($3 !~ /^(OPEN|CLOSED|MERGED)$/ || ($3 == "MERGED" && $4 != "")) { BAD[a] = 1; next }
    if ($4 ~ /[\r\\]/) { BAD[a] = 1; next }
    SC[a] = 1
    ST[a] = $3
    RS_VAL[a] = $4
  } else if (kind == "C") {
    if (NF != 7 || SC[a] != 1 || CC[a] != 0 || BC[a] != 0) { BAD[a] = 1; next }
    if ($6 != "true" && $6 != "false") { BAD[a] = 1; next }
    if (($3 $4 $5 $7) ~ /[\r\\]/) { BAD[a] = 1; next }
    CC[a] = 1
    C1[a] = $3; C2[a] = $4; C3[a] = $5; C4[a] = $6; C5[a] = $7
  } else if (kind == "B") {
    if (!want_body || NF < 3 || SC[a] != 1 || CC[a] != 1) { BAD[a] = 1; next }
    BC[a]++
    BL[a, BC[a]] = substr($0, length(a) + 4)
  } else {
    BAD[a] = 1
  }
}
END {
  for (a in REQ) {
    if (a in BAD) continue
    if (SC[a] != 1 || CC[a] != 1) continue
    if (want_body) { if (BC[a] < 1) continue }
    else { if (BC[a] != 0) continue }
    sf = outdir "/" (want_body ? "bbody." : "bmeta.") safe "." REQ[a]
    print ST[a] > sf
    print RS_VAL[a] > sf
    if (want_body) {
      for (j = 1; j <= BC[a]; j++) print BL[a, j] > sf
    }
    close(sf)
    cf = outdir "/bclose." safe "." REQ[a]
    print C1[a] > cf
    print C2[a] > cf
    print C3[a] > cf
    print C4[a] > cf
    print C5[a] > cf
    close(cf)
  }
}
AWK

batch_chunk() {
  local or="$1" want_body="$2" safe="$3" chunk_file="$4"
  local query="" aliases="" num body_issue="" body_pr="" jqf="" f
  local chunk_dir="$TMPD/bchunk"
  if [ "$want_body" -eq 1 ]; then
    body_issue=" body"
    body_pr=" body"
    jqf="$BATCH_JQ_BODY"
  else
    jqf="$BATCH_JQ_NOBODY"
  fi
  while IFS= read -r num; do
    [ -n "$num" ] || continue
    aliases="${aliases:+$aliases }i$num"
    query="${query:+$query }i$num:issueOrPullRequest(number:$num){__typename ... on Issue{state stateReason${body_issue} timelineItems(itemTypes:[CLOSED_EVENT],last:1){nodes{... on ClosedEvent{actor{__typename login} closer{__typename ... on PullRequest{merged repository{nameWithOwner}}}}}}} ... on PullRequest{state${body_pr}}}"
  done <"$chunk_file"
  [ -n "$query" ] || return 0
  query="query(\$owner:String!,\$name:String!){repository(owner:\$owner,name:\$name){$query}}"
  if ! GH_DEBUG= GODEBUG="$GH_GODEBUG" gh api graphql --hostname "$FORGE_HOST" \
    -f owner="${or%/*}" -f name="${or#*/}" -f query="$query" \
    --jq "$jqf" </dev/null >"$GH_OUT" 2>"$GH_ERR" || has_nul "$GH_OUT"; then
    echo "tracker-refresh.sh: batched read failed: issues in $or; reading each issue" >&2
    return 0
  fi
  rm -rf "$chunk_dir" && mkdir -p "$chunk_dir" || return 0
  if ! awk -F '\t' -v aliases="$aliases" -v want_body="$want_body" \
    -v safe="$safe" -v outdir="$chunk_dir" "$BATCH_SPLIT_AWK" "$GH_OUT"; then
    rm -rf "$chunk_dir"
    echo "tracker-refresh.sh: batched read failed: issues in $or; reading each issue" >&2
    return 0
  fi
  for f in "$chunk_dir"/*; do
    [ -e "$f" ] || continue
    mv "$f" "$TMPD/"
  done
  rm -rf "$chunk_dir"
}

batch_read() {
  local or="$1" want_body="$2" nums_file="$3"
  local safe count=0 chunk_file="$TMPD/bnums.chunk" num
  safe="${or%%/*}~${or#*/}"
  : >"$chunk_file"
  while IFS= read -r num; do
    case "$num" in ''|0*|*[!0-9]*) continue ;; esac
    [ "${#num}" -le 9 ] || continue
    printf '%s\n' "$num" >>"$chunk_file"
    count=$((count + 1))
    if [ "$count" -eq 50 ]; then
      batch_chunk "$or" "$want_body" "$safe" "$chunk_file"
      : >"$chunk_file"
      count=0
    fi
  done <"$nums_file"
  if [ "$count" -gt 0 ]; then
    batch_chunk "$or" "$want_body" "$safe" "$chunk_file"
  fi
}

batch_keys() {
  local want_body="$1" keys_file="$2" or
  [ -s "$keys_file" ] || return 0
  awk -F '#' '
    NF == 2 && $1 ~ /^[^\/]+\/[^\/]+$/ && !seen[$1]++ { print $1 }
  ' "$keys_file" >"$TMPD/brepos"
  while IFS= read -r or; do
    [ -n "$or" ] || continue
    awk -F '#' -v target="$or" '
      NF == 2 && $1 == target && $2 ~ /^[1-9][0-9]*$/ && length($2) <= 9 && !seen[$2]++ { print $2 }
    ' "$keys_file" >"$TMPD/bnums"
    [ -s "$TMPD/bnums" ] || continue
    batch_read "$or" "$want_body" "$TMPD/bnums"
  done <"$TMPD/brepos"
}

prefetch_batches() {
  local key shown or num safe bbody rel prereq
  awk -F '\t' '{ print $1 }' "$TMPD/units" >"$TMPD/unit-keys"
  batch_keys 1 "$TMPD/unit-keys"
  : >"$TMPD/prereqs"
  while IFS="$(printf '\t')" read -r key shown; do
    or="${key%#*}"; num="${key##*#}"
    safe="${or%%/*}~${or#*/}"
    bbody="$TMPD/bbody.$safe.$num"
    [ -f "$bbody" ] || continue
    [ "$(sed -n 1p "$bbody")" = OPEN ] || continue
    tail -n +3 "$bbody" >"$TMPD/pre-body" || continue
    read_dependencies "$key" "$shown" "$TMPD/pre-body" || continue
    while IFS="$(printf '\t')" read -r rel prereq; do
      [ "$rel" = starts-after ] || continue
      printf '%s\n' "$prereq" >>"$TMPD/prereqs"
    done <"$DEPS"
  done <"$TMPD/units"
  [ -s "$TMPD/prereqs" ] || return 0
  awk -F '\t' '
    NR == FNR { listed[$1] = 1; next }
    !($1 in listed) && !seen[$1]++ { print $1 }
  ' "$TMPD/units" "$TMPD/prereqs" >"$TMPD/prereqs-uniq"
  [ -s "$TMPD/prereqs-uniq" ] || return 0
  batch_keys 0 "$TMPD/prereqs-uniq"
}

closed_state() {
  local or="$1" num="$2" ev actor login closer merged perm cache
  cache="$TMPD/closed.${or%%/*}~${or#*/}.$num"
  if [ -f "$cache" ]; then STATE=$(cat "$cache"); return; fi
  closed_state_read "$or" "$num"
  printf '%s' "$STATE" >"$cache"
}
closed_state_read() {
  local or="$1" num="$2" ev bclose actor login closer merged perm
  bclose="$TMPD/bclose.${or%%/*}~${or#*/}.$num"
  if [ -f "$bclose" ]; then
    ev="$bclose"
  else
    ev="$TMPD/close"
    gh_read "close event $or#$num" api graphql --hostname "$FORGE_HOST" \
      -f owner="${or%/*}" -f name="${or#*/}" -F number="$num" \
      -f query='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){timelineItems(itemTypes:[CLOSED_EVENT],last:1){nodes{... on ClosedEvent{actor{__typename login} closer{__typename ... on PullRequest{merged repository{nameWithOwner}}}}}}}}}' \
      --jq '.data.repository.issue.timelineItems.nodes[0] // {} | (.actor.__typename // ""), (.actor.login // ""), (.closer.__typename // ""), ((.closer.merged // false) | tostring), (.closer.repository.nameWithOwner // "")' \
      >"$ev" || lookup_failed "close event $or#$num"
  fi
  actor=$(sed -n 1p "$ev"); login=$(sed -n 2p "$ev")
  closer=$(sed -n 3p "$ev"); merged=$(sed -n 4p "$ev")
  # A pull request merged in another repository can close an issue here, and
  # its author needs no standing here, so only one merged here counts alone.
  if [ "$closer" = PullRequest ] && [ "$merged" = true ] \
    && [ "$(sed -n 5p "$ev" | tr 'A-Z' 'a-z')" = "$or" ]; then
    STATE=MERGED; return
  fi
  STATE=CLOSED
  [ "$actor" = User ] || return 0
  # Enterprise Managed Users logins carry an underscore.
  case "$login" in ''|[-_]*|*[!A-Za-z0-9_-]*) return 0 ;; esac
  perm="$TMPD/perm.${or%%/*}~${or#*/}.$login"
  if [ ! -f "$perm" ]; then
    if ! gh_read "permission $login on $or" api --hostname "$FORGE_HOST" \
      "repos/$or/collaborators/$login/permission" --jq .permission >"$perm"; then
      grep -q 'Must have push access to view collaborator permission.*(HTTP 403)' "$GH_ERR" \
        || lookup_failed "permission $login on $or"
      echo unknown >"$perm"
    fi
  fi
  case "$(cat "$perm")" in admin|write) STATE=MERGED ;; esac
}

# issue_state <key>: set STATE to MERGED, OPEN, or CLOSED and, when a body
# path is given, save the issue body there. Cached per key, so a
# prerequisite shared by several units is read once.
issue_state() {
  local key="$1" body="${2:-}" or num safe cache raw bbody bmeta
  or="${key%#*}"; num="${key##*#}"
  safe="${or%%/*}~${or#*/}"
  cache="$TMPD/state.${safe}@$num"
  if [ -z "$body" ] && [ -f "$cache" ]; then STATE=$(cat "$cache"); return; fi
  bbody="$TMPD/bbody.$safe.$num"
  bmeta="$TMPD/bmeta.$safe.$num"
  if [ -n "$body" ]; then
    if [ -f "$bbody" ]; then
      raw="$bbody"
    else
      raw="$TMPD/raw"
      gh_read "issue $key" issue view "$num" --repo "$FORGE_HOST/$or" \
        --json state,stateReason,body --jq '.state, (.stateReason // ""), .body' >"$raw" \
        || lookup_failed "issue $key"
    fi
    tail -n +3 "$raw" >"$body" || lookup_failed "issue $key: its body could not be copied"
  else
    if [ -f "$bbody" ]; then
      raw="$bbody"
    elif [ -f "$bmeta" ]; then
      raw="$bmeta"
    else
      raw="$TMPD/raw"
      gh_read "issue $key" issue view "$num" --repo "$FORGE_HOST/$or" \
        --json state,stateReason --jq '.state, (.stateReason // "")' >"$raw" \
        || lookup_failed "issue $key"
    fi
  fi
  case "$(sed -n 1p "$raw") $(sed -n 2p "$raw")" in
    "CLOSED COMPLETED") closed_state "$or" "$num" ;;
    "OPEN "*) STATE=OPEN ;;
    "CLOSED "*) STATE=CLOSED ;;
    "MERGED ") STATE=MERGED ;;
    *) lookup_failed "issue $key: unrecognized state" ;;
  esac
  printf '%s' "$STATE" >"$cache"
}

TEXT="$TMPD/text"
gh_read "tracker issue #$ISSUE" issue view "$ISSUE" --repo "$REPO_SPEC" \
  --json state,body --jq '.state, .body' >"$TMPD/tracker" \
  || lookup_failed "tracker issue #$ISSUE"
case "$(sed -n 1p "$TMPD/tracker")" in
  OPEN) ;;
  CLOSED) stop "tracker #$ISSUE is closed; a closed tracker is never edited" ;;
  *) lookup_failed "tracker issue #$ISSUE: unrecognized state" ;;
esac
if [ -z "$COMMENT" ]; then
  tail -n +2 "$TMPD/tracker" >"$TEXT" || no_facts
else
  gh_read "comment $COMMENT" api --hostname "$FORGE_HOST" \
    "repos/$REPO/issues/comments/$COMMENT" --jq '.issue_url, .body' >"$TMPD/comment" \
    || lookup_failed "comment $COMMENT"
  owner_url=$(sed -n 1p "$TMPD/comment" | tr 'A-Z' 'a-z')
  case "$owner_url" in
    */repos/"$REPO_LC"/issues/"$ISSUE") ;;
    *) stop "comment $COMMENT is not on tracker #$ISSUE" ;;
  esac
  tail -n +2 "$TMPD/comment" >"$TEXT" || no_facts
fi

! has_control "$TEXT" \
  || stop "the tracker text holds a control character other than tab, line feed, or carriage return"
{
  printf 'repository\t%s\ntracker-state\topen\n' "$REPO_LC" \
    && print_fact tracker-text "$TEXT"
} >"$TMPD/tracker-facts" || no_facts
! over_bounds "$TMPD/tracker-facts" || stop "the tracker text is too long to read"
evaluate tracker-units "$TMPD/tracker-facts" "$TMPD/units.out" || no_decision tracker-units
[ "$DECISION" = listed ] || end_on_reason tracker-units "$TMPD/units.out"
sed -n "s/^unit$TAB\(.*\)\\\\t\(.*\)\$/\1$TAB\2/p" "$TMPD/units.out" >"$TMPD/units" || no_facts
prefetch_batches

note_state() {
  case "$STATE" in
    MERGED) printf '%s\tmerged\n' "$1" ;;
    OPEN) printf '%s\topen\n' "$1" ;;
    CLOSED) printf '%s\tclosed\n' "$1" ;;
  esac >>"$TMPD/states" || no_facts
}
: >"$TMPD/states"; : >"$TMPD/records"
while IFS="$TAB" read -r key shown; do
  issue_state "$key" "$TMPD/unit-body"
  note_state "$key"
  # Only an open unit can be startable, so a closed unit's Dependencies
  # field, often stale history by then, is never read.
  [ "$STATE" = OPEN ] || continue
  read_dependencies "$key" "$shown" "$TMPD/unit-body" || no_decision "unit-dependencies for $key"
  while IFS="$TAB" read -r id value; do
    printf '%s\t%s\t%s\n' "$key" "$id" "$value" >>"$TMPD/records" || no_facts
    [ "$id" = starts-after ] || continue
    issue_state "$value"
    note_state "$value"
  done <"$DEPS"
done <"$TMPD/units"
awk -F '\t' '
  !($1 in latest) { key[++count] = $1 }
  { latest[$1] = $2 }
  END { for (i = 1; i <= count; i++) print key[i] "\t" latest[key[i]] }
' "$TMPD/states" >"$TMPD/latest-states" || no_facts

{
  cat "$TMPD/tracker-facts" \
    && print_fact issue-states "$TMPD/latest-states" \
    && print_fact dependency-records "$TMPD/records" \
    && printf 'stack-rule\thold\nstack-evidence\tnone\n'
} >"$TMPD/facts" || no_facts
! over_bounds "$TMPD/facts" || lookup_failed "the units' Dependencies fields are too long to read together"
evaluate tracker-refresh "$TMPD/facts" "$TMPD/refresh.out" || no_decision tracker-refresh
case "$DECISION" in changed|unchanged) ;; *) end_on_reason tracker-refresh "$TMPD/refresh.out" ;; esac
print_decoded text "$TMPD/refresh.out" >"$TMPD/out" \
  && print_decoded report "$TMPD/refresh.out" >"$TMPD/report" || no_decision tracker-refresh
cat "$TMPD/out"
echo "tracker-refresh.sh: OK $(cat "$TMPD/report")" >&2
exit 0
