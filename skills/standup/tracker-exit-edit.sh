#!/usr/bin/env bash
# tracker-exit-edit.sh: preview or write one Exit edit on one tracker on the
# shared tracker format, so the owner agrees to lines a script printed and an
# agent never composes the whole-body overwrite itself. An Exit edit rewords
# or unticks one Exit item, connects one unit, or does both.
#
# Usage:
#   tracker-exit-edit.sh --repo host/owner/name --issue N [--comment ID]
#     --base FILE --edited FILE [--unit N] [--preview]
#   tracker-exit-edit.sh --help
#
# Without --comment it edits the issue body; with it, that one comment on the
# issue, for a tracker kept in a comment.
#   --base     The tracker text the report rested on, saved exactly as
#              `gh issue view N --json body --jq .body` prints it, or
#              `gh api .../issues/comments/ID --jq .body` for a comment.
#   --edited   A copy of --base with the change made. Where the number of an
#              issue not filed yet goes, it holds the token {NEW}.
#   --unit     The filed issue's number, which replaces every {NEW}.
#   --preview  Check everything, print each changed line, and write nothing.
#              A preview accepts an unfilled {NEW}; a write refuses it.
#
# The sequence:
#   1. Read the tracker. When it differs from --base by a byte, stop.
#   2. Run merge-cleanup's tracker-refresh.sh on it. Anything but exit 0 and
#      an OK status line stops the run, so a closed tracker and one that
#      isn't on the shared format are never edited.
#   3. Compare --edited with --base and refuse whatever isn't listed below,
#      or an edit that changes nothing.
#   4. When the edit adds a unit whose number is known, confirm that it's an
#      open issue in this repository and not a pull request.
#   5. For a preview, print `- <old line>` and `+ <new line>` for each change
#      in tracker order, then stop.
#   6. Reread the tracker and compare it with --base again. Then write it with
#      `gh issue edit --body-file` or a PATCH of the comment body.
#   7. Reread the tracker and rerun the refresh to verify the write.
#
# What an edit may change:
#   ## Exit         One existing checklist item that fits on one line. Its box
#                   may stay as it is or go from ticked to unticked. A box
#                   that stays ticked keeps the text before `Evidence:` and
#                   gains no unit.
#   ## Units        One added line, `- [ ] #N`, for a unit not listed yet.
#   Status chart    Added lines only, below the flowchart line: the new
#                   unit's node as id["#N ..."] with an ID the chart doesn't
#                   use, an edge (-->, -.->, or ==>) between that node and one
#                   declared on its own line, and
#                   `class <id> owner|contract|fenced`.
#   Startable       The `class <ids> startable` line, which gains the new
#                   unit's node only and is added when there is none, and the
#                   **Startable now** bullet. Both only together with an added
#                   unit.
# Every other line keeps its bytes. New and changed lines take the line ending
# around them. The section, unit, node, and class patterns match parse_tracker
# in merge-cleanup's export/evaluators/tracker-refresh.awk; keep them in step.
#
# GitHub updates are unconditional, so an edit that lands between the reread
# and the write in step 6 is still overwritten; the forge's edit history is
# the recovery path.
#
# Stderr carries the refresh's status line and any reason for stopping. The
# last line of stdout is the result, printed on one line:
#   tracker-exit-edit.sh: RESULT <result> attempt=<none|accepted|failed>
#     verify=<none|changed|failed|unknown>
#     recheck=<none|fresh|drifted|unverifiable>
# Results and exit codes:
#   0   previewed, or written (write verified). recheck=drifted means that the
#       write is good and the startable lines need an ordinary repair
#   2   refused: a change not listed above, a unit that isn't an open issue
#       here, or a tracker the refresh can't read
#   3   changed-since-shown: the tracker no longer matches --base
#   4   lookup-failed: a read failed, in this command or the refresh
#   5   write-failed (the write call failed) or unverified (it exited 0, but
#       the reread or the rerun doesn't confirm it)
#   64  usage on stderr
#   69  gh, awk, cmp, or tracker-refresh.sh missing
# Exit 64 and 69 print no result line and make no gh call.
#
# TRACKER_REFRESH_SCRIPT overrides merge-cleanup's tracker-refresh.sh, for
# tests. Runs under bash 3.2 (macOS /bin/bash) and BWK awk, as well as newer
# bash.
set -u

ISSUE="" REPO_SPEC="" COMMENT="" BASE="" EDITED="" UNIT="" PREVIEW=0

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}
say() { echo "tracker-exit-edit.sh: $1" >&2; }
bad_usage() { say "$1"; usage; }

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; sed -n '2,/^set -u$/p' "$0" | sed '$d'; exit 0 ;;
esac

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --preview) PREVIEW=1; shift; continue ;;
    --repo|--issue|--comment|--base|--edited|--unit) ;;
    *) bad_usage "unknown option: $opt" ;;
  esac
  [ $# -ge 2 ] || bad_usage "$opt requires a value"
  val="$2"; shift 2
  [ -n "$val" ] || bad_usage "$opt requires a non-empty value"
  case "$opt" in
    --repo) REPO_SPEC="$val" ;;
    --issue) ISSUE="$val" ;;
    --comment) COMMENT="$val" ;;
    --base) BASE="$val" ;;
    --edited) EDITED="$val" ;;
    --unit) UNIT="$val" ;;
  esac
done

[ -n "$REPO_SPEC" ] && [ -n "$ISSUE" ] && [ -n "$BASE" ] && [ -n "$EDITED" ] || usage
positive() {
  case "$2" in
    *[!0-9]*|0*) bad_usage "$1 must be a positive integer without leading zeros" ;;
  esac
}
positive --issue "$ISSUE"
positive --comment "$COMMENT"
positive --unit "$UNIT"
case "$REPO_SPEC" in
  */*/*/*|*[!A-Za-z0-9._/-]*) bad_usage "--repo must be host/owner/name" ;;
  ?*/?*/?*) ;;
  *) bad_usage "--repo must be host/owner/name" ;;
esac
FORGE_HOST="${REPO_SPEC%%/*}"
REPO="${REPO_SPEC#*/}"
case "$FORGE_HOST" in
  ''|*[!A-Za-z0-9.-]*|.*|-*|*..*|*.-*|*-.|*.) bad_usage "--repo has an invalid host" ;;
esac
for f in "$BASE" "$EDITED"; do
  [ -f "$f" ] && [ -r "$f" ] || bad_usage "not a readable file: $f"
done

for tool in gh awk cmp; do
  command -v "$tool" >/dev/null 2>&1 || { say "$tool not found on PATH"; exit 69; }
done
REFRESH="${TRACKER_REFRESH_SCRIPT:-$(dirname "$0")/../merge-cleanup/tracker-refresh.sh}"
[ -f "$REFRESH" ] && [ -r "$REFRESH" ] || { say "tracker-refresh.sh not found: $REFRESH"; exit 69; }

TMPD=$(mktemp -d) || { say "mktemp failed"; exit 69; }
trap 'rm -rf "$TMPD"' EXIT
cat -- "$BASE" >"$TMPD/base" && cat -- "$EDITED" >"$TMPD/edited" \
  || { say "--base or --edited could not be copied"; exit 69; }

result() {
  echo "tracker-exit-edit.sh: RESULT $2 attempt=$3 verify=$4 recheck=$5"
  exit "$1"
}
stop() { result "$1" "$2" none none none; }

read_target() {
  if [ -z "$COMMENT" ]; then
    gh issue view "$ISSUE" --repo "$REPO_SPEC" --json body --jq .body \
      </dev/null >"$1" 2>/dev/null
  else
    gh api --hostname "$FORGE_HOST" "repos/$REPO/issues/comments/$COMMENT" \
      --jq .body </dev/null >"$1" 2>/dev/null
  fi
}
holds() { { cat "$1"; printf '\n'; } | cmp -s - "$2"; }

refresh() {
  bash "$REFRESH" --repo "$REPO_SPEC" --issue "$ISSUE" ${COMMENT:+--comment "$COMMENT"} \
    </dev/null >/dev/null 2>"$1"
  RRC=$?
  RSTATUS=$(tail -n 1 "$1")
}

require_base() {
  read_target "$TMPD/$1" || {
    say "LOOKUP_FAILED the tracker text could not be read"
    stop 4 lookup-failed
  }
  cmp -s "$TMPD/base" "$TMPD/$1" || {
    say "the tracker no longer matches --base; nothing was written"
    stop 3 changed-since-shown
  }
}

IFS= read -r -d '' EDIT_PROG <<'AWK' || true
function refuse(msg) {
  print "tracker-exit-edit.sh: refused: " msg > "/dev/stderr"
  exit 1
}
function bare(s) { sub(/\r$/, "", s); return s }
function eol(s) { return s ~ /\r$/ ? "\r" : "" }
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]*;?[ \t]*$/, "", s); return s }
function indent(s) { match(s, /^[ \t]*/); return RLENGTH }

function locate(   i, t) {
  for (i = 1; i <= n; i++) {
    t = bare(B[i])
    if (t !~ /^## /) continue
    if (s0 && !s1) s1 = i
    if (u0 && !u1) u1 = i
    if (x0 && !x1) x1 = i
    if (!s0 && t ~ /^## Status[ \t]*$/) s0 = i
    else if (!u0 && t ~ /^## Units[ \t]*$/) u0 = i
    else if (!x0 && t ~ /^## Exit[ \t]*$/) x0 = i
  }
  if (!s0 || !u0) refuse("--base has no ## Status or ## Units section")
  if (!s1) s1 = n + 1
  if (!u1) u1 = n + 1
  if (x0 && !x1) x1 = n + 1
  for (i = s0 + 1; i < s1; i++) {
    t = bare(B[i])
    if (!f0) { if (t ~ /^[ \t]*```[ \t]*mermaid[ \t]*$/) f0 = i; continue }
    if (t ~ /^[ \t]*```[ \t]*$/) { f1 = i; break }
    if (!flow && t ~ /^[ \t]*(flowchart|graph)([ \t;]|$)/) flow = i
  }
  if (!f1 || !flow) refuse("--base has no mermaid flowchart under ## Status")
  for (i = f1 + 1; i < s1; i++) if (bullet(bare(B[i]))) { b0 = i; break }
}

function bullet(t) { return t ~ /^- \*\*Startable now:\*\*[ \t]+[^ \t]/ }
function read_class(t,   r) {
  CIDS = CNAME = ""
  if (t !~ /^[ \t]*class[ \t]+[^ \t]+[ \t]+[A-Za-z0-9_-]+[ \t]*;?[ \t]*$/) return 0
  r = trim(t); sub(/^class[ \t]+/, "", r)
  match(r, /[ \t]+/)
  CIDS = substr(r, 1, RSTART - 1); CNAME = substr(r, RSTART + RLENGTH)
  return 1
}
function startable(t) { return read_class(t) && CNAME == "startable" }
function read_node(t,   p, dbl) {
  NID = NREF = ""; NDBL = 0
  if (t !~ /^[ \t]*[A-Za-z0-9_-]+(\["[^"]*"\]|\[\["[^"]*"\]\])[ \t]*;?[ \t]*$/) return 0
  t = trim(t); p = index(t, "[")
  NID = substr(t, 1, p - 1)
  NDBL = (substr(t, p, 2) == "[[")
  if (match(t, /([A-Za-z0-9_.-]+\/)?[A-Za-z0-9_.-]*#[0-9]+/)) NREF = substr(t, RSTART, RLENGTH)
  return 1
}
function read_edge(t,   part) {
  EFROM = ETO = ""
  if (t !~ /^[ \t]*[A-Za-z0-9_-]+[ \t]+(-->|-\.->|==>)[ \t]+[A-Za-z0-9_-]+[ \t]*;?[ \t]*$/) return 0
  split(trim(t), part, /[ \t]+/)
  EFROM = part[1]; ETO = part[3]
  return 1
}
function is_unit(ref,   h, pre, short) {
  if ((h = index(ref, "#")) == 0 || substr(ref, h + 1) + 0 != unit + 0) return 0
  pre = tolower(substr(ref, 1, h - 1)); short = repo; sub(/.*\//, "", short)
  return pre == "" || pre == repo || pre == short
}

function chart_ids(   i, t, c, part, j, chart) {
  for (i = flow; i < f1; i++) {
    t = bare(B[i]); chart = chart " " t
    if (startable(t)) has_startable = 1
    if (read_node(t)) DRAWN[NID] = 1
  }
  gsub(/"[^"]*"/, " ", chart); gsub(/-\.+->?|--+>?|==+>?/, " ", chart)
  c = split(chart, part, /[^A-Za-z0-9_-]+/)
  for (j = 1; j <= c; j++) USED[part[j]] = 1
}
function plain_id(id) {
  return id ~ /^[A-Za-z0-9_]+$/ && tolower(id) !~ /^(end|graph|flowchart|subgraph|class|classdef|style|linkstyle|click|direction|default)$/
}
function only_adds(old, new, id,   c, part, j, rest, hits) {
  c = split(new, part, ",")
  for (j = 1; j <= c; j++) if (part[j] == id) hits++; else rest = rest "," part[j]
  return hits == 1 && substr(rest, 2) == old
}

function exit_item(t) {
  if (!match(t, /^[ \t]*[-*+][ \t]+\[/)) return 0
  XPRE = substr(t, 1, RLENGTH); XBOX = substr(t, RLENGTH + 1, 1)
  XGATE = substr(t, RLENGTH + 2); sub(/Evidence:.*/, "", XGATE); sub(/[ \t]+$/, "", XGATE)
  return XBOX ~ /[ xX]/ && substr(t, RLENGTH + 2) ~ /^\][ \t]+[^ \t]/
}
function wraps(i,   k, t) {
  for (k = i + 1; k < x1; k++) {
    t = bare(B[k])
    if (t ~ /^[ \t]*$/) continue
    if (indent(t) > indent(bare(B[i]))) return 1
    return k == i + 1 && t !~ /^[ \t]*[-*+][ \t]/ && t !~ /^#+([ \t]|$)/
  }
  return 0
}

function added_kind(t, i) {
  if (i > u0 && i <= u1 && t ~ /^- \[ \] #[1-9][0-9]*$/) return "unit"
  if (i <= flow || i > f1) return ""
  if (read_node(t)) return "node"
  if (read_edge(t)) return "edge"
  if (!read_class(t)) return ""
  if (CNAME ~ /^(owner|contract|fenced)$/) return "class"
  return CNAME == "startable" && !has_startable ? "startable" : ""
}
function change_kind(i, t,   old, pre, box, gate) {
  old = bare(B[i])
  if (i == b0) return bullet(t) ? "startable" : ""
  if (i > flow && i < f1 && startable(old)) {
    OLDIDS[++nset] = CIDS
    if (!startable(t)) return ""
    NEWIDS[nset] = CIDS
    return "startable"
  }
  if (!(x0 && i > x0 && i < x1 && exit_item(old))) return ""
  pre = XPRE; box = XBOX; gate = XGATE
  if (!exit_item(t) || XPRE != pre) return ""
  if (XBOX != box && XBOX != " ") refuse("line " i " of --base would be ticked; an Exit edit never ticks a box")
  if (XBOX != " " && XGATE != gate) refuse("line " i " of --base would be reworded and stay ticked")
  if (XBOX != " ") kept_tick = i
  if (wraps(i)) refuse("line " i " of --base is an Exit item that spans several lines")
  return "exit"
}

function show(mark, text) { SHOWN[++shown] = mark " " text }
function visible(j,   t) {
  t = bare(E[j])
  if (t ~ /[\001-\010\013-\037\177]/) refuse("line " j " of --edited holds a control character")
}

function walk(   i, j, t, kind) {
  i = j = 1
  while (j <= m) {
    t = bare(E[j])
    if (i <= n && t == bare(B[i])) { OUT[++o] = B[i]; i++; j++; continue }
    visible(j)
    if ((kind = added_kind(t, i)) != "") {
      if (i > n) OUT[o] = OUT[o] eol(B[f0])
      OUT[++o] = t (i > n ? "" : eol(B[i - 1]))
      ADDED[++na] = t; AKIND[na] = kind
      if (kind == "unit") {
        if (++nunit > 1) refuse("it adds more than one unit")
        unit = t; sub(/.*#/, "", unit)
      }
      if (kind == "startable") { has_startable = 1; nstart++; read_class(t); OLDIDS[++nset] = ""; NEWIDS[nset] = CIDS }
      show("+", bare(R[j])); j++; continue
    }
    if (i > n) refuse("line " j " of --edited is an added line that an Exit edit may not add")
    if ((kind = change_kind(i, t)) == "")
      refuse("line " j " of --edited doesn't match line " i " of --base, and an Exit edit may not make that change")
    if (kind == "exit" && ++nexit > 1) refuse("it changes more than one Exit item")
    if (kind == "startable") nstart++
    OUT[++o] = t eol(B[i])
    show("-", bare(B[i])); show("+", bare(R[j])); i++; j++
  }
  if (i <= n) refuse("it removes line " i " of --base")
  if (!shown) refuse("it changes nothing")
}

function check_unit(   i, k, t, nodes, node) {
  if (!nunit) {
    if (na) refuse("it adds a chart line without adding a unit")
    if (nstart) refuse("it changes the startable lines without adding a unit")
    if (filled != "") refuse("{NEW} is used, but no `- [ ] #{NEW}` line is added under ## Units")
    return
  }
  if (kept_tick) refuse("line " kept_tick " of --base would stay ticked while the edit adds a unit")
  if (unit == issue) refuse("the added unit is the tracker's own issue")
  if (filled != "" && unit != filled) refuse("the added unit is #" unit ", not the {NEW} issue")
  for (i = u0 + 1; i < u1; i++) {
    t = bare(B[i])
    if (t !~ /^- \[[ xX]\] /) continue
    t = substr(t, 7); sub(/[ \t]+$/, "", t)
    if (t ~ /^#/ || index(t, "/")) if (is_unit(t)) refuse("unit #" unit " is already listed under ## Units")
  }
  for (i = f0 + 1; i < f1; i++) if (read_node(bare(B[i])) && is_unit(NREF)) {
    if (NDBL) refuse("node " NID " of unit #" unit " already has a double border")
    nodes++; node = NID
  }
  for (k = 1; k <= na; k++) if (AKIND[k] == "node") {
    read_node(ADDED[k])
    if (NDBL) refuse("added node " NID " has a double border")
    if (NREF != "#" unit) refuse("added node " NID " isn't labeled #" unit)
    if (!plain_id(NID)) refuse("added node ID " NID " is one Mermaid or the refresh can misread")
    if (NID in USED) refuse("added node ID " NID " is already in the chart")
    nodes++; node = NID
  }
  if (nodes != 1) refuse("unit #" unit " needs exactly one node line and has " nodes + 0)
  for (k = 1; k <= nset; k++) if (!only_adds(OLDIDS[k], NEWIDS[k], node))
    refuse("the startable class line changes more than adding " node)
  for (k = 1; k <= na; k++) {
    if (AKIND[k] == "class" && read_class(ADDED[k]) && CIDS != node)
      refuse("an added class line names " CIDS ", not only " node)
    if (AKIND[k] == "edge" && read_edge(ADDED[k]) \
        && !((EFROM == node && ETO != node && ETO in DRAWN) || (ETO == node && EFROM != node && EFROM in DRAWN)))
      refuse("added edge " EFROM " to " ETO " doesn't join " node " to a node in the chart")
  }
}

FNR == 1 { file++ }
file == 1 { B[++n] = $0; next }
file == 2 { E[++m] = $0; next }
{ R[FNR] = $0 }
END {
  locate(); chart_ids(); walk(); check_unit()
  for (i = 1; i <= shown; i++) print SHOWN[i] > shown_file
  if (nunit) print unit > unit_file
  for (i = 1; i <= o; i++) printf "%s%s", OUT[i], (i < o ? "\n" : "")
}
AWK

require_base first

refresh "$TMPD/refresh.err"
cat "$TMPD/refresh.err" >&2
case "$RRC" in
  0) ;;
  4) stop 4 lookup-failed ;;
  *) stop 2 refused ;;
esac
case "$RSTATUS" in
  "tracker-refresh.sh: OK "*) ;;
  *) say "refused: the refresh printed no OK status line"; stop 2 refused ;;
esac

if grep -qF '{NEW}' "$TMPD/base"; then
  say "refused: --base already holds the text {NEW}"; stop 2 refused
fi
FILLED=""
if grep -qF '{NEW}' "$TMPD/edited"; then
  FILLED="$UNIT"
  if [ -z "$FILLED" ]; then
    [ "$PREVIEW" -eq 1 ] || { say "refused: --edited holds {NEW}; pass the filed number as --unit"; stop 2 refused; }
    FILLED=900000001
    while grep -qF "$FILLED" "$TMPD/base" "$TMPD/edited"; do FILLED=$((FILLED + 1)); done
  fi
elif [ -n "$UNIT" ]; then
  say "refused: --unit was passed, but --edited holds no {NEW}"; stop 2 refused
fi
LC_ALL=C sed "s/{NEW}/$FILLED/g" "$TMPD/edited" >"$TMPD/filled" || stop 2 refused

: >"$TMPD/shown"; : >"$TMPD/unit"
LC_ALL=C awk -v repo="$(printf '%s' "$REPO" | tr 'A-Z' 'a-z')" -v filled="$FILLED" -v issue="$ISSUE" \
  -v shown_file="$TMPD/shown" -v unit_file="$TMPD/unit" \
  "$EDIT_PROG" "$TMPD/base" "$TMPD/filled" "$TMPD/edited" >"$TMPD/write" || stop 2 refused

ADDED_UNIT=$(cat "$TMPD/unit")
if [ -n "$ADDED_UNIT" ] && { [ -z "$FILLED" ] || [ -n "$UNIT" ]; }; then
  gh issue view "$ADDED_UNIT" --repo "$REPO_SPEC" --json state,url --jq '.state, .url' \
    </dev/null >"$TMPD/unit-state" 2>/dev/null || {
    say "LOOKUP_FAILED issue #$ADDED_UNIT could not be read"
    stop 4 lookup-failed
  }
  want=$(printf 'open\nhttps://%s/%s/issues/%s' "$FORGE_HOST" "$REPO" "$ADDED_UNIT" | tr 'A-Z' 'a-z')
  [ "$(tr 'A-Z' 'a-z' <"$TMPD/unit-state")" = "$want" ] || {
    say "refused: #$ADDED_UNIT isn't an open issue in $REPO"
    stop 2 refused
  }
fi

if [ "$PREVIEW" -eq 1 ]; then
  cat "$TMPD/shown"
  stop 0 previewed
fi

require_base guard

if [ -z "$COMMENT" ]; then
  gh issue edit "$ISSUE" --repo "$REPO_SPEC" --body-file "$TMPD/write" \
    </dev/null >/dev/null 2>"$TMPD/write.err"
else
  gh api --hostname "$FORGE_HOST" -X PATCH "repos/$REPO/issues/comments/$COMMENT" \
    -F "body=@$TMPD/write" </dev/null >/dev/null 2>"$TMPD/write.err"
fi
WRC=$?
attempt=accepted
[ "$WRC" -eq 0 ] || { attempt=failed; say "the write call exited $WRC: $(sed -n 1p "$TMPD/write.err")"; }

if ! read_target "$TMPD/after"; then verify=unknown
elif holds "$TMPD/write" "$TMPD/after"; then verify=changed
elif cmp -s "$TMPD/base" "$TMPD/after"; then verify=failed
else verify=unknown
fi

refresh "$TMPD/rerun.err"
recheck=unverifiable
if [ "$RRC" -eq 0 ]; then
  case "$RSTATUS" in
    "tracker-refresh.sh: OK unchanged"*) recheck=fresh ;;
    "tracker-refresh.sh: OK changed"*) recheck=drifted ;;
  esac
fi
[ "$recheck" = fresh ] || say "rerun: ${RSTATUS:-exit $RRC}"

[ "$attempt" = accepted ] || result 5 write-failed "$attempt" "$verify" "$recheck"
if [ "$verify" = changed ] && [ "$recheck" != unverifiable ]; then
  result 0 written "$attempt" "$verify" "$recheck"
fi
say "the write is not verified: the tracker reread is $verify and the rerun is $recheck"
result 5 unverified "$attempt" "$verify" "$recheck"
