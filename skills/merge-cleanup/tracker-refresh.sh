#!/usr/bin/env bash
# tracker-refresh.sh: compute the merge-time refresh of one tracker on the
# shared tracker format (agent-setup's references/tracker-format.md §refresh)
# and print the refreshed Markdown. Read-only by construction: it reads the
# tracker and its units with gh and writes nothing to the forge. The
# whole-body write belongs to tracker-write.sh, which runs this command,
# rereads the tracker right before it writes, and reruns this command to
# verify the write.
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
#       or unit node it cannot read exactly)
#   4   LOOKUP_FAILED: a read failed, a unit is listed twice, or a node maps
#       to units ambiguously (a unit's node ID declared more than once, on
#       its own line or inline on an edge). Dependencies parsing fails closed
#       per unit: a shape it does not know holds that unit rather than
#       dropping a prerequisite, and the run goes on.
#   64  usage on stderr
#   69  gh or awk missing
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

# One awk program serves three modes, so the reference grammar is defined
# once. scan: list the Units lines. deps: list one unit body's dependency
# entries. rewrite: apply the refresh from a facts file.
# Read with `read`, not `$(cat <<'AWK' ...)`: bash 3.2 (macOS /bin/bash)
# misparses a heredoc inside `$(...)` whose body has unbalanced parentheses.
# `read -d ''` returns 1 at end of input, so `|| true` marks that as success.
IFS= read -r -d '' AWK_PROG <<'AWK' || true
function die(code, msg) {
  print "tracker-refresh.sh: " (code == 2 ? "STOP " : "LOOKUP_FAILED ") msg > "/dev/stderr"
  failed = code
  exit code
}
# hold: in deps mode, end the unit's records with one that keeps the unit
# out of the startable set, so one unreadable field never stops the run.
# The message quotes the issue body and lands in the `; `-separated status
# line, so a `;` in it becomes `,` and cannot forge a field there.
function hold(msg) { gsub(/;/, ",", msg); print "held\t" msg; exit 0 }
# full_key: canonical lowercase owner/repo#N for `#N` (relative to base) or
# `owner/repo#N`. A chart's short `repo#N` form returns "" with RP_PRE and
# RP_NUM set, for the caller to resolve against the Units list.
function full_key(ref, base,   h) {
  h = index(ref, "#")
  RP_PRE = tolower(substr(ref, 1, h - 1))
  RP_NUM = substr(ref, h + 1) + 0
  if (RP_PRE == "") return tolower(base) "#" RP_NUM
  if (index(RP_PRE, "/")) return RP_PRE "#" RP_NUM
  return ""
}
function last_index(s, t,   p, q) {
  p = 0
  while ((q = index(substr(s, p + 1), t)) > 0) p += q
  return p
}
function join(list, item) { return list == "" ? item : list ", " item }

# count_node_declarations: set NIDC[id] to how many times chart lines a..b
# declare node id, on its own line or inline on an edge. A declaration is an
# ID followed at once by a shape opener. The scan reads the chart as one
# stream and tells apart only what can make a mention look like one: front
# matter; strings, which may span lines; `%%` comments; statements that open
# with a keyword such as `subgraph` or `accTitle`; edge text; shape bodies;
# and longer IDs. Anything else is passed over, so unknown syntax can at
# worst hide a redeclaration, never stop a valid chart.
function count_node_declarations(a, b,   s, i, len, p, c, d, e, q, w, stmt, stmt_was) {
  # Mermaid strips front matter before it parses the chart.
  if (L[a] ~ /^[ \t]*---[ \t]*$/)
    for (i = a + 1; i <= b; i++) if (L[i] ~ /^[ \t]*---[ \t]*$/) { a = i + 1; break }
  s = ""
  for (i = a; i <= b; i++) s = s L[i] "\n"
  len = length(s); p = 1; stmt = 1
  while (p <= len) {
    c = substr(s, p, 1); d = substr(s, p, 2)
    if (c == "\n" || c == ";") { stmt = 1; p++; continue }
    if (c == " " || c == "\t") { p++; continue }
    if (d == "%%") { p = line_end(s, p); continue }
    stmt_was = stmt; stmt = 0
    if (stmt_was && match(substr(s, p, 12), /^[A-Za-z]+/)) {
      w = substr(s, p, RLENGTH); e = substr(s, p + RLENGTH, 1)
      if (w ~ /^acc(Title|Descr)$/ && e ~ /[ \t:{]/) {
        for (p += RLENGTH; substr(s, p, 1) ~ /[ \t]/; p++) ;
        if (substr(s, p, 1) != "{") { p = line_end(s, p); continue }
        q = index(substr(s, p), "}")
        p = q ? p + q : len + 1
        continue
      }
      if (w ~ /^(subgraph|end|direction|class|classDef|style|linkStyle|click|flowchart|graph)$/ && (e == "" || e ~ /[ \t\n;]/)) {
        p = statement_end(s, p + RLENGTH); continue
      }
    }
    if (c == "\"") { p = string_end(s, p); continue }
    if (d == "--" || d == "-." || d == "==") { p = edge_end(s, p); continue }
    # As in Mermaid, an ID runs to whitespace, a quote, `;`, one of
    # ()<=>@[]^{|}~, or an arrow, so `a-->b` is two IDs while `lane-i10`,
    # `lane.i10`, and `a&i10` are each one.
    for (q = p; q <= len && substr(s, q, 1) !~ /[] \t\n";()<=>@[^{|}~]/ && substr(s, q, 2) !~ /^-[-.>]/; q++) ;
    if (q == p) { p++; continue }
    w = substr(s, p, q - p); p = q
    c = substr(s, p, 1)
    if (c == "[" || c == "(" || c == "{" || c == ">" || substr(s, p, 2) == "@{") {
      NIDC[w]++
      p = shape_end(s, p + (c == "@" ? 2 : 1))
    }
  }
}
# string_end: p is at an opening quote; return the index past its closing
# quote, or past the end of s when it never closes.
function string_end(s, p,   q) {
  q = index(substr(s, p + 1), "\"")
  return q ? p + q + 1 : length(s) + 1
}
# line_end: the index of the newline that ends p's line.
function line_end(s, p,   q) {
  q = index(substr(s, p), "\n")
  return q ? p + q - 1 : length(s) + 1
}
# statement_end: the index of the newline or `;` that ends p's statement,
# passing over strings and stopping at a `%%` comment.
function statement_end(s, p,   c, len) {
  len = length(s)
  while (p <= len) {
    c = substr(s, p, 1)
    if (c == "\n" || c == ";" || substr(s, p, 2) == "%%") return p
    p = (c == "\"") ? string_end(s, p) : p + 1
  }
  return p
}
# shape_end: p is past a shape opener; return the index past the closing
# run, such as `]`, `]]`, `)]`, or `}}`, passing over strings.
function shape_end(s, p,   c, len) {
  len = length(s)
  while (p <= len) {
    c = substr(s, p, 1)
    if (c == "\"") { p = string_end(s, p); continue }
    p++
    if (c ~ /[])}]/) {
      while (substr(s, p, 1) ~ /[])}]/) p++
      return p
    }
  }
  return p
}
# edge_end: p is at an edge's `--`, `-.`, or `==`. An arrow continues at once
# (`-->`, `-.->`, `==>`, `--o`); otherwise the edge has text, as in
# `-- text -->`, that runs to the closing arrow on the same line. Return the
# index past the arrow and any `|text|` after it. Text with no closing
# arrow is not edge text, and the scan resumes after the opening pair.
function edge_end(s, p,   q, c, len, closer) {
  len = length(s); q = p + 2
  if (substr(s, q, 1) ~ /[-.=xo>]/) return arrow_end(s, q)
  closer = (substr(s, p, 2) == "-.") ? ".-" : substr(s, p, 2)
  while (q <= len) {
    c = substr(s, q, 1)
    if (c == "\n") break
    if (substr(s, q, 2) == closer) return arrow_end(s, q + 2)
    q = (c == "\"") ? string_end(s, q) : q + 1
  }
  return p + 2
}
# arrow_end: q is past an arrow's opening pair; return the index past the
# rest of the arrow (more `-`, `.`, or `=`, then one `x`, `o`, or `>`) and
# any `|text|` label after it.
function arrow_end(s, q,   r, c, len) {
  len = length(s)
  while (substr(s, q, 1) ~ /[-.=]/) q++
  if (substr(s, q, 1) ~ /[xo>]/) q++
  for (r = q; substr(s, r, 1) ~ /[ \t]/; r++) ;
  if (substr(s, r, 1) != "|") return q
  for (r++; r <= len; ) {
    c = substr(s, r, 1)
    if (c == "|") return r + 1
    if (c == "\n") return q
    r = (c == "\"") ? string_end(s, r) : r + 1
  }
  return r
}

function parse_tracker(   i, s0, s1, u0, u1, lane, ref, k, ln, rest, p, dbl, lbl, q, nm, cnt, j, t, ids, m, cls, x, key_name) {
  s0 = s1 = u0 = u1 = 0
  for (i = 1; i <= n; i++) {
    if (L[i] !~ /^## /) continue
    if (s0 && !s1) s1 = i
    if (u0 && !u1) u1 = i
    if (!s0 && L[i] ~ /^## Status[ \t]*$/) s0 = i
    else if (!u0 && L[i] ~ /^## Units[ \t]*$/) u0 = i
  }
  if (!s0 || !u0) die(2, "not on the shared tracker format: no ## Status or ## Units section")
  if (!s1) s1 = n + 1
  if (!u1) u1 = n + 1

  lane = ""
  for (i = u0 + 1; i < u1; i++) {
    if (L[i] ~ /^### /) {
      lane = ""
      if (L[i] ~ /^### lane:[^ \t]/) { lane = substr(L[i], 10); sub(/[ \t]+$/, "", lane) }
      continue
    }
    if (L[i] !~ /^[ \t]*[-*+][ \t]+\[[ xX]\]/) continue
    if (L[i] !~ /^- \[[ xX]\] (#[0-9]+|[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+#[0-9]+)[ \t]*$/)
      die(2, "not on the shared tracker format: unit line is not `- [ ] #N`: " L[i])
    ref = substr(L[i], 7); sub(/[ \t]+$/, "", ref)
    k = full_key(ref, repo)
    if (k in UIDX) die(4, "unit " ref " is listed twice under Units")
    nu++; UK[nu] = k; UD[nu] = ref; UL[nu] = i; UIDX[k] = nu
    ULANE[k] = lane
    UT[k] = (substr(L[i], 4, 1) != " ")
  }
  if (!nu) die(2, "not on the shared tracker format: no unit lines under ## Units")
  if (mode == "scan") return

  f0 = f1 = 0
  for (i = s0 + 1; i < s1; i++) {
    if (!f0) { if (L[i] ~ /^[ \t]*```[ \t]*mermaid[ \t]*$/) f0 = i; continue }
    if (L[i] ~ /^[ \t]*```[ \t]*$/) { f1 = i; break }
  }
  if (!f1) die(2, "not on the shared tracker format: no mermaid chart under ## Status")
  b0 = 0
  for (i = f1 + 1; i < s1; i++) if (L[i] ~ /^- \*\*Startable now:\*\*/) { b0 = i; break }
  if (!b0) die(2, "not on the shared tracker format: no **Startable now** bullet")
  bend = b0
  while (bend + 1 < s1 && L[bend + 1] ~ /^[ \t]+[^ \t]/) bend++

  count_node_declarations(f0 + 1, f1 - 1)
  IND = ""
  for (i = f0 + 1; i < f1; i++) {
    ln = L[i]
    if (ln ~ /[^ \t]/) { match(ln, /^[ \t]*/); IND = substr(ln, 1, RLENGTH) }
    if (ln ~ /^[ \t]*class[ \t]+[^ \t]+[ \t]+[A-Za-z0-9_-]+[ \t]*;?[ \t]*$/) {
      t = ln; sub(/^[ \t]*class[ \t]+/, "", t); sub(/[ \t]*;?[ \t]*$/, "", t)
      match(t, /[ \t]+/)
      cls = substr(t, RSTART + RLENGTH)
      m = split(substr(t, 1, RSTART - 1), ids, ",")
      for (j = 1; j <= m; j++) CLS[ids[j], cls] = 1
      if (cls == "startable") {
        nsl++; SL[nsl] = i
        if (nsl == 1) { match(ln, /^[ \t]*/); SLIND = substr(ln, 1, RLENGTH) }
        for (j = 1; j <= m; j++) if (!(ids[j] in SEEN)) { SEEN[ids[j]] = 1; nso++; SO[nso] = ids[j] }
      }
      continue
    }
    if (ln ~ /^[ \t]*class[ \t]/) die(2, "not on the shared tracker format: class line does not parse: " ln)
    # A node standing on its own line: id["label"] or id[["label"]]. A
    # quoted Mermaid label holds no bare quote, so an edge line that defines
    # two nodes never matches.
    if (ln !~ /^[ \t]*[A-Za-z0-9_-]+(\["[^"]*"\]|\[\["[^"]*"\]\])[ \t]*;?[ \t]*$/) continue
    match(ln, /^[ \t]*/); rest = substr(ln, RLENGTH + 1)
    p = index(rest, "[")
    id = substr(rest, 1, p - 1)
    dbl = (substr(rest, p, 3) == "[[\"")
    lbl = substr(rest, p + (dbl ? 3 : 2))
    lbl = substr(lbl, 1, last_index(lbl, "\"") - 1)
    if (!match(lbl, /([A-Za-z0-9_.-]+\/)?[A-Za-z0-9_.-]*#[0-9]+/)) continue
    ref = substr(lbl, RSTART, RLENGTH)
    k = full_key(ref, repo)
    if (k == "") {
      nm = RP_PRE; cnt = 0
      for (j = 1; j <= nu; j++) {
        key_name = UK[j]; sub(/#.*/, "", key_name); sub(/.*\//, "", key_name)
        x = UK[j]; sub(/.*#/, "", x)
        if (key_name == nm && x + 0 == RP_NUM) { cnt++; k = UK[j] }
      }
      if (cnt > 1) die(4, "node " id " (" ref ") matches more than one unit")
      if (!cnt) continue
    }
    if (!(k in UIDX)) continue
    if (k in NODE) die(4, "unit " UD[UIDX[k]] " has two nodes, " NODE[k] " and " id)
    NODE[k] = id; NL[k] = i; ND[k] = dbl; NODE_UNIT[id] = k
  }
  # Mermaid draws a repeated ID as one node with the last label, so a
  # border or class on that ID could land on another issue's box.
  for (k in NODE) if (NIDC[NODE[k]] > 1) die(4, "node " NODE[k] " of unit " UD[UIDX[k]] " is declared more than once")
}

function rewrite(   changed, j, k, i, p, q, fen, own, ids, s, item, quals, out, anyopen, anyfenced, anyowner, anyheld, allmerged, waits, nw, w, wl, why, nwhy, ticked, bordered, left, text) {
  ticked = bordered = left = ids = out = waits = ""
  anyopen = anyfenced = anyowner = anyheld = 0; allmerged = 1
  for (j = 1; j <= nu; j++) {
    k = UK[j]
    if (!(k in M)) die(4, "no issue facts for unit " UD[j])
    # A unit drawn some other way, such as inline on an edge or with a
    # `:::` class, could carry a fence this command cannot see.
    if (!(k in NODE)) die(2, "not on the shared tracker format: unit " UD[j] " has no node line of the form id[\"#N ...\"]")
    i = UL[j]
    if (M[k] && !UT[k]) { L[i] = "- [x]" substr(L[i], 6); ticked = join(ticked, UD[j]) }
    else if (UT[k] && !M[k]) left = join(left, UD[j] " ticked but not merged")
    if (k in NODE) {
      i = NL[k]
      if (M[k] && !ND[k]) {
        p = index(L[i], "[\""); q = last_index(L[i], "\"]")
        L[i] = substr(L[i], 1, p - 1) "[[\"" substr(L[i], p + 2, q - p - 2) "\"]]" substr(L[i], q + 2)
        bordered = join(bordered, NODE[k])
      } else if (ND[k] && !M[k]) left = join(left, NODE[k] " double-bordered but not merged")
    }
    fen = (k in NODE) && ((NODE[k], "fenced") in CLS)
    own = (k in NODE) && ((NODE[k], "owner") in CLS)
    if (!M[k]) allmerged = 0
    if (O[k]) anyopen = 1
    if (O[k] && fen) anyfenced = 1
    if (O[k] && own) anyowner = 1
    if (O[k] && H[k] != "") {
      left = join(left, UD[j] " held: " H[k])
      if (!fen && !own) anyheld = 1
    }
    if (O[k] && !fen && !own && !R[k]) {
      nw = split(W[k], wl, ",")
      for (w = 1; w <= nw; w++) if (!(wl[w] in WSEEN)) { WSEEN[wl[w]] = 1; waits = join(waits, wl[w]) }
    }
    if (!(O[k] && R[k] && !fen && !own)) continue
    quals = ULANE[k]
    if ((k in NODE) && ((NODE[k], "contract") in CLS)) quals = (quals == "" ? "contract" : quals ", contract")
    out = join(out, UD[j] (quals == "" ? "" : " (" quals ")"))
    if (k in NODE) ids = ids (ids == "" ? "" : ",") NODE[k]
  }
  # Keep a non-unit node's own startable membership: it is not this
  # tracker's to refresh.
  for (s = 1; s <= nso; s++) if (!(SO[s] in NODE_UNIT)) ids = ids (ids == "" ? "" : ",") SO[s]

  if (nsl) {
    if (ids != "") L[SL[1]] = SLIND "class " ids " startable"
    else DEL[SL[1]] = 1
    for (s = 2; s <= nsl; s++) DEL[SL[s]] = 1
  } else if (ids != "") INS = IND "class " ids " startable"

  text = out
  if (text == "") {
    if (!anyopen) text = allmerged ? "all units merged" : "no unit is open"
    else {
      # An open unit left out of the set is fenced, owner-run, held, or
      # waiting, so at least one reason applies.
      nwhy = 0
      if (anyfenced) why[++nwhy] = "fenced"
      if (anyheld) why[++nwhy] = "held"
      if (anyowner) why[++nwhy] = "owner-run"
      if (waits != "") why[++nwhy] = "waits on " waits
      text = "every open unit " (nwhy == 1 && waits != "" ? "" : "is ") why[1]
      for (s = 2; s <= nwhy; s++) text = text (nwhy == 2 ? " or " : (s == nwhy ? ", or " : ", ")) why[s]
    }
  }
  L[b0] = "- **Startable now:** " text "."
  for (i = b0 + 1; i <= bend; i++) DEL[i] = 1

  # The text was read with the one newline gh's --jq adds after the body,
  # so the last line is printed without one: stdout is the body exactly, and
  # a write of it reads back the same.
  changed = (INS != "")
  for (i = 1; i <= n; i++) {
    if (i == f1 && INS != "") printf "%s\n", INS (CR[i] ? "\r" : "")
    if (i in DEL) { changed = 1; continue }
    if (L[i] != ORIG[i]) changed = 1
    printf "%s%s", L[i] (CR[i] ? "\r" : ""), (i < n ? "\n" : "")
  }
  print (changed ? "changed" : "unchanged") \
    "; ticked " (ticked == "" ? "none" : ticked) \
    "; double-bordered " (bordered == "" ? "none" : bordered) \
    "; startable now " text \
    (left == "" ? "" : "; left " left) > report
}

# parse_entry: emit `relation<TAB>key` for each relation in t and return 1
# only when the whole entry parses. An entry is a relation followed by
# `none` or by references joined with `,` or `and`, each optionally followed
# by a parenthetical. Relations may follow one another after `,` or `;`. A
# colon or a period ends the entry and starts a note, which may name
# `starts-after` only as reverse_only allows. Anything else after a
# reference, such as `or`, `&`, or a bare second reference, returns 0, so an
# unforeseen shape stops the run rather than dropping a prerequisite.
function parse_entry(t,   rel, got, s) {
  t = tolower(t)
  while (1) {
    if (!match(t, /^(starts-after|merges-after|stacked-on|exclusive-with)/)) return 0
    rel = substr(t, 1, RLENGTH)
    t = substr(t, RLENGTH + 1)
    if (!sub(/^:?[ \t]+/, "", t)) return 0
    if (t ~ /^none([^a-z0-9]|$)/) t = substr(t, 5)
    else {
      got = 0
      while (match(t, /^([a-z0-9_.-]+\/[a-z0-9_.-]+)?#[0-9]+/)) {
        print rel "\t" full_key(substr(t, 1, RLENGTH), base)
        got++
        t = substr(t, RLENGTH + 1)
        sub(/^[ \t]*\([^)]*\)/, "", t)
        if (t !~ /^(,[ \t]*(and[ \t]+)?|[ \t]+and[ \t]+)([a-z0-9_.-]+\/[a-z0-9_.-]+)?#[0-9]+/) break
        match(t, /^(,[ \t]*(and[ \t]+)?|[ \t]+and[ \t]+)/)
        t = substr(t, RLENGTH + 1)
      }
      if (!got) return 0
    }
    if (t ~ /^[ \t]*$/) return 1
    if (t ~ /^[ \t]*(:|\.([ \t]|$))/) return reverse_only(t)
    if (!match(t, /^[ \t]*[;,][ \t]*(and[ \t]+)?/) && !match(t, /^[ \t]+and[ \t]+/)) return 0
    s = substr(t, RLENGTH + 1)
    if (s !~ /^(starts-after|merges-after|stacked-on|exclusive-with)/) return 0
    t = s
  }
}

# reverse_only: prose may name `starts-after` only to say which issues wait
# on this unit, as Freeside's `Reverse:` lines do; every other mention is a
# prerequisite this command cannot place.
function reverse_only(t) {
  t = tolower(t)
  while (match(t, /starts-after/)) {
    t = substr(t, RSTART + RLENGTH)
    sub(/^:?[ \t]+/, "", t)
    if (!match(t, /^([a-z0-9_.-]+\/[a-z0-9_.-]+)?#[0-9]+/)) return 0
    if (full_key(substr(t, 1, RLENGTH), base) != self) return 0
  }
  return 1
}

# blocker_line: whether line t, past any list marker and emphasis, begins
# with the word `Blocker`.
function blocker_line(t) {
  gsub(/\*\*|`/, "", t); sub(/^[ \t]*(([-*+]|[0-9]+[.)]|>)[ \t]+)?/, "", t)
  return tolower(t) ~ /^blocker([^a-z]|$)/
}

# ungated: whether lowercase t, with its blanks collapsed, is exactly an entry
# for a relation that never gates a start: `soft` and references joined with
# `,` or `and`, or `expected additive overlap on <path> with <reference>`,
# each optionally ending in a period. The path holds no `#`, so it can't be
# a reference. Any other text fails, so a soft line can't carry an unread
# prerequisite or Blocker past the parse.
function ungated(t,   ref) {
  ref = "([a-z0-9_.-]+/[a-z0-9_.-]+)?#[0-9]+"
  sub(/ $/, "", t)
  return t ~ ("^soft:? " ref "((,| and|, and) " ref ")*\\.?$") ||
    t ~ ("^expected additive overlap on [^ #]+ with " ref "\\.?$")
}

# names_entry: whether lowercase t names a relation followed at once by a
# reference, the shape of a typed entry.
function names_entry(t) {
  return t ~ /(starts-after|merges-after|stacked-on|exclusive-with):?[ \t]+([a-z0-9_.-]+\/[a-z0-9_.-]+)?#[0-9]+/
}

# plain: text t in lowercase, with its list marker, its emphasis, and runs of
# blanks removed.
function plain(t) {
  t = tolower(t)
  gsub(/\*|`/, "", t); gsub(/_+stacked-on:?_+/, "stacked-on", t)
  sub(/^[ \t]*(([-+]|[0-9]+[.)]|>)[ \t]+)?/, "", t)
  gsub(/[ \t]+/, " ", t); sub(/^ /, "", t); sub(/ $/, "", t)
  return t
}

# stacked: whether text t stacks this unit on something. In an entry, text
# that begins with a relation, `stacked-on` followed by anything but `none`
# does. Elsewhere only `stacked-on` followed by a PR, a reference, or a token
# with a slash does, since a note may name the relation alone. A reference to
# this unit says what is stacked on it, as in reverse_only, unless the entry
# declares the relation there. `and/or` and `n/a` have a slash but name no
# branch.
function stacked(t,   entry, declares, rest, sep) {
  t = plain(t)
  entry = (t ~ /^(starts-after|merges-after|stacked-on|exclusive-with)/)
  while (match(t, /stacked-on/)) {
    declares = entry && substr(t, 1, RSTART - 1) ~ /(^|[,;] ?)(and )?$/
    t = rest = substr(t, RSTART + RLENGTH)
    if (rest ~ /^[a-z0-9-]/) continue # part of a longer word or branch name
    sub(/^ ?:? ?/, "", rest)
    sep = length(rest) < length(t)
    if (rest ~ /^_?none([^a-z0-9]|$)/) continue
    if (declares) return 1
    sub(/^["'[(<_]+/, "", rest)
    sub(/^(prs?|pull requests?):? [[("]*#?/, "#", rest)
    if (match(rest, /^([a-z0-9_.-]+\/)?[a-z0-9_.-]*#[0-9]+/)) {
      if (full_key(substr(rest, 1, RLENGTH), base) != self) return 1
      continue
    }
    if (entry || (sep && rest ~ /^[^ ]+\// && rest !~ /^#?(and\/or|n\/a)([^a-z0-9\/]|$)/)) return 1
  }
  return 0
}
# open_end: whether text t ends at `stacked-on`, so that the next line holds
# its target.
function open_end(t) { return plain(t) ~ /stacked-on ?:?( prs?| pull( requests?)?)?$/ }
# ends_line: whether text t ends at punctuation that closes a thought, so that
# the next line of its paragraph stands on its own.
function ends_line(t) { return plain(t) ~ /[.;:)]$/ }
# starts_entry: whether line t begins with a relation and is an entry, not the
# rest of a wrapped sentence that names the relation alone, such as
# `stacked-on, or exclusive-with`, or that names an issue stacked on this unit.
function starts_entry(t) {
  t = plain(t)
  if (t !~ /^(starts-after|merges-after|stacked-on|exclusive-with)/) return 0
  gsub(/stacked-on (and|or|nor|empty|n\/a|relations?|#[0-9]+)([^a-z0-9-]|$)/, "", t)
  return t ~ /stacked-on(: ?| )[^ ]/
}

# dep_text: one entry or note from the field. An entry for a relation whose
# targets are not read here may be prose, such as `exclusive-with other open
# contract units`, unless it also names `starts-after`. A `stacked-on` target
# holds the unit through stacked instead, so it need not parse here.
function dep_text(t, item,   lt) {
  lt = tolower(t)
  if (lt ~ /^(starts-after|merges-after|stacked-on|exclusive-with)/) {
    if (parse_entry(t)) return
    if (lt ~ /starts-after/) hold("cannot parse a Dependencies entry of " unit ": " t)
    return
  }
  if (item || lt ~ /^([a-z0-9_.-]+\/[a-z0-9_.-]+)?#[0-9]+/ || !reverse_only(t))
    hold("cannot parse a Dependencies entry of " unit ": " t)
}

# mark_hidden: set HID[i] for each body line inside a fenced code block or an
# HTML comment block, by CommonMark's block rules, so the rendered page and
# this scan agree on which headings are real. A fence opens on a line of up
# to three spaces, then three or more backticks or tildes, with no backtick
# after a backtick run. It closes on a line of up to three spaces, then at
# least as many of the same character, then only blanks. A comment opens on
# a line of up to three spaces, then `<!--`, and closes on the first line
# with `-->`, the opening line included. Every line of either block is
# hidden, and markers inside the other block are text. A mid-line `<!--`
# hides nothing, since on the page it cannot hide a heading.
#
# A scan that hides a real field can leave a visible decoy `none` to read,
# so a block whose end the scan cannot place sets HID_DOUBT to the first
# heading or Dependencies lead it hides, and parse_deps holds on it. Those
# are a block opened by an indented line, which ends early on the page when
# it sits in a list item; a comment that a `<!--` reopens on its `-->` line,
# which on GitHub hides the rest of the body; a block opened inside raw HTML,
# where the page shows its marker as text; and a block still open at the end
# of the body. Raw HTML runs from a line that starts with a tag to the next
# blank line, or for `pre`, `script`, `style`, and `textarea` to the closing
# tag. Reading too much as raw HTML only adds holds.
function mark_hidden(   i, t, k, run, kind, len, unsure, shown, html) {
  kind = ""
  for (i = 1; i <= n; i++) {
    t = L[i]; HID[i] = 0
    match(t, /^ */); k = RLENGTH
    run = substr(t, k + 1); sub(/[ \t]+$/, "", run)
    if (kind != "") {
      HID[i] = 1
      if (shown == "" && (t ~ /^#+[ \t]/ || t ~ /^([-*][ \t]+)?(\*\*)?Dependencies(\*\*)?[:.]/)) shown = t
      if (kind == "comment") {
        if (index(t, "-->")) { if (open_comment(t)) unsure = 1; else kind = "" }
      } else if (k <= 3 && run ~ /^(`+|~+)$/ && substr(run, 1, 1) == kind && length(run) >= len) kind = ""
      if (kind == "" && unsure && shown != "" && HID_DOUBT == "") HID_DOUBT = shown
      continue
    }
    if (html == "pre") { if (tolower(t) ~ /<\/(pre|script|style|textarea)>/) html = "" }
    else if (t !~ /[^ \t]/) html = ""
    if (k > 3) continue
    if (match(run, /^(```+|~~~+)/)) {
      len = RLENGTH; kind = substr(run, 1, 1)
      if (kind == "`" && index(substr(run, len + 1), "`")) { kind = ""; continue }
    } else if (substr(run, 1, 4) == "<!--") {
      HID[i] = 1
      if (!open_comment(t)) continue
      kind = "comment"
    } else {
      if (html == "" && run ~ /^<[A-Za-z\/?!]/) {
        html = tolower(run) ~ /^<(pre|script|style|textarea)([ \t>]|$)/ ? "pre" : "raw"
        if (html == "pre" && tolower(run) ~ /<\/(pre|script|style|textarea)>/) html = ""
      }
      continue
    }
    HID[i] = 1; shown = ""; unsure = k > 0 || index(t, "-->") > 0 || html != ""
  }
  if (kind != "" && shown != "" && HID_DOUBT == "") HID_DOUBT = shown
}
# open_comment: whether a comment is open after line t: its last `<!--`
# follows its last `-->`.
function open_comment(t) { return last_index(t, "<!--") > last_index(t, "-->") }

# parse_deps reads a `Dependencies` heading's section, or failing that a
# `**Dependencies.**` lead and its paragraph. In a section, every list item
# and every line that begins with a relation or a reference is an entry; a
# list item's indented continuation lines join it. `Fence:` lines and
# other prose, such as Freeside's `Refs` lines, are notes. A section that
# opens with a line leading with `none` or `_No response_` declares no
# dependency. The rest of that line is a note; it holds the unit if it names
# a relation followed by a reference. Unlike reverse_only, this permits bare
# relation names, as in `none (starts-after, merges-after, stacked-on empty)`.
# Later lines explain the none, as Freeside's #2019 does; a line there shaped
# like an entry contradicts it and fails. A field that is
# absent, or a section with neither an entry nor `none`, fails, since this
# runs only for an open unit and its prerequisites cannot be known. A failure
# holds the unit. A list item, or a lead's whole paragraph, that is exactly a
# `soft` or `expected additive overlap` entry by ungated, as Straylight's
# Dependencies vocabulary writes them, states a relation that gates nothing
# and counts as a stated entry; any other such line parses as before. A line
# whose first word is `Blocker`, such as Freeside's
# `Blocker, not yet filed: ...`, says a prerequisite is unfiled: it holds the
# unit as a stated field, and it fails like an entry if it names a relation
# followed by a reference.
#
# A `stacked` record says the field stacks the unit on something, and holds it
# as a stated field too. It comes before the `none` test, so a line such as
# `none, stacked-on PR #12` is caught. It leaves the rest of the parse alone,
# so a failure or a `Blocker` line still holds the unit under its own reason.
#
# A hard wrap must neither hide a target nor make a bare mention look like an
# entry, so `stacked` sees some lines joined. The next line joins one that ends
# in the relation, or in `PR` after it. In a section, a line that begins with a
# relation but is no entry by starts_entry joins the note line above it. In a
# lead, a list item or an entry starts a new line, and so does anything after
# closing punctuation.
#
# Only lines outside fenced code blocks and HTML comments can be a field's
# heading or lead, or end its section; a hidden line inside the section still
# parses as an entry or note. More than one field, in any mix of the two
# forms, holds the unit, since parsing either one alone could drop the
# other's prerequisite. So does a hidden heading or lead that mark_hidden
# cannot place.
function parse_deps(   i, lvl, t, lt, item, para, seen, nonef, stated, blk, c, hd, ld, line, prev) {
  mark_hidden()
  if (HID_DOUBT != "") hold("cannot tell whether a line of " unit " is in a code block or comment: " HID_DOUBT)
  for (i = 1; i <= n; i++) {
    if (HID[i]) continue
    if (L[i] ~ /^#+[ \t]+Dependencies([^A-Za-z]|$)/) { c++; if (!hd) hd = i }
    else if (L[i] ~ /^([-*][ \t]+)?(\*\*)?Dependencies(\*\*)?[:.](\*\*)?/) { c++; if (!ld) ld = i }
  }
  if (c > 1) hold("the body of " unit " has " c " Dependencies fields")
  if (hd) {
    i = hd
    match(L[i], /^#+/); lvl = RLENGTH
    for (i++; i <= n; i++) {
      t = L[i]
      if (!HID[i] && t ~ /^#+[ \t]/) { match(t, /^#+/); if (RLENGTH <= lvl) break; prev = ""; continue }
      item = (t ~ /^[ \t]*([-*+]|[0-9]+[.)]|>)[ \t]+/)
      if (item)
        while (i < n && L[i + 1] ~ /^[ \t]+[^ \t]/ && L[i + 1] !~ /^[ \t]*([-*+]|[0-9]+[.)]|>)[ \t]+/) {
          if (starts_entry(L[i + 1]) && stacked(L[i + 1])) print "stacked\t" L[i + 1]
          t = t " " L[++i]
        }
      sub(/^[ \t]*(([-*+]|[0-9]+[.)]|>)[ \t]+)?/, "", t); gsub(/\*\*|`/, "", t)
      gsub(/[ \t]+/, " ", t); sub(/[ \t]+$/, "", t)
      if (t == "") { prev = ""; continue }
      lt = tolower(t)
      line = (!item && !starts_entry(t) && lt ~ /^(starts-after|merges-after|stacked-on|exclusive-with)/) ? prev " " t : t
      prev = item ? "" : t
      if (stacked(open_end(line) && i < n ? line " " plain(L[i + 1]) : line)) print "stacked\t" t
      if (lt ~ /^(none|_no response_)([^a-z0-9_]|$)/) {
        if (names_entry(lt)) hold("Dependencies of " unit " say none, then: " t)
        if (!seen) nonef = 1; seen = stated = 1; continue
      }
      seen = 1
      if (blocker_line(t)) {
        if (names_entry(lt)) hold("cannot parse a Dependencies entry of " unit ": " t)
        print "blocker\t" t; stated = 1
        continue
      }
      if (lt ~ /^fence[.:]/) {
        if (!reverse_only(t)) hold("cannot parse a Dependencies entry of " unit ": " t)
        continue
      }
      if (item && ungated(lt)) { stated = 1; continue }
      if (!nonef) {
        dep_text(t, item)
        if (lt ~ /^(starts-after|merges-after|stacked-on|exclusive-with)/) stated = 1
        continue
      }
      if (lt ~ /^(starts-after|merges-after|stacked-on|exclusive-with)/ || lt ~ /^(([a-z0-9_.-]+\/[a-z0-9_.-]+)?#[0-9]+[ \t,.]*(and[ \t]+)?)+$/)
        hold("Dependencies of " unit " say none, then: " t)
    }
    if (!stated) hold("the Dependencies section of " unit " has no entry and no none")
    return
  }
  if (!ld) hold("open unit " unit " has no Dependencies field")
  i = ld
  para = L[i]
  sub(/^([-*][ \t]+)?(\*\*)?Dependencies(\*\*)?[:.](\*\*)?[ \t]*/, "", para)
  # A Blocker line holds the unit wherever it falls in the paragraph.
  blk = blocker_line(para) ? para : ""
  line = para
  for (i++; i <= n && L[i] ~ /[^ \t]/; i++) {
    para = para " " L[i]
    if (blk == "" && blocker_line(L[i])) blk = L[i]
    # A list item, or a line after one that ended, is a line of its own here.
    if (open_end(line)) line = line " " plain(L[i])
    else if (L[i] ~ /^[ \t]*([-*+]|[0-9]+[.)]|>)[ \t]+/ || ends_line(line) || starts_entry(L[i])) {
      if (stacked(line)) print "stacked\t" line
      line = L[i]
    } else line = line " " L[i]
  }
  gsub(/\*\*|`/, "", para); gsub(/[ \t]+/, " ", para)
  lt = tolower(para)
  if (stacked(line)) print "stacked\t" line
  if (blk != "") {
    gsub(/\*\*|`/, "", blk); gsub(/[ \t]+/, " ", blk)
    if (names_entry(tolower(blk))) hold("cannot parse the Dependencies field of " unit ": " para)
    print "blocker\t" blk
    return
  }
  if (lt ~ /^(none|_no response_)([^a-z0-9_]|$)/) {
    if (!reverse_only(para)) hold("cannot parse the Dependencies field of " unit ": " para)
    return
  }
  # The lead's paragraph is the field's value, never a note.
  if (lt ~ /^(starts-after|merges-after|stacked-on|exclusive-with)/ && (parse_entry(para) || lt !~ /starts-after/)) return
  if (ungated(lt)) return
  hold("cannot parse the Dependencies field of " unit ": " para)
}

mode == "rewrite" && FILENAME == facts {
  split($0, f, "\t")
  M[f[1]] = f[2] + 0; O[f[1]] = f[3] + 0; R[f[1]] = f[4] + 0; W[f[1]] = f[5]; H[f[1]] = f[6]
  next
}
{ line = $0; cr = sub(/\r$/, "", line); n++; L[n] = ORIG[n] = line; CR[n] = cr }
END {
  if (failed) exit failed
  if (mode == "deps") { parse_deps(); exit }
  parse_tracker()
  if (mode == "scan") { for (j = 1; j <= nu; j++) print UK[j] "\t" UD[j]; exit }
  rewrite()
}
AWK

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
    --jq "$jqf" </dev/null >"$GH_OUT" 2>"$GH_ERR"; then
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
  safe=$(printf '%s' "$or" | tr '/' '~')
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
    safe=$(printf '%s' "$or" | tr '/' '~')
    bbody="$TMPD/bbody.$safe.$num"
    [ -f "$bbody" ] || continue
    [ "$(sed -n 1p "$bbody")" = OPEN ] || continue
    tail -n +3 "$bbody" >"$TMPD/pre-body"
    awk -v mode=deps -v base="$or" -v self="$key" -v unit="$shown" "$AWK_PROG" \
      "$TMPD/pre-body" >"$TMPD/pre-deps" 2>/dev/null || continue
    while IFS="$(printf '\t')" read -r rel prereq; do
      [ "$rel" = starts-after ] || continue
      printf '%s\n' "$prereq" >>"$TMPD/prereqs"
    done <"$TMPD/pre-deps"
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
  cache="$TMPD/closed.$(printf '%s' "$or" | tr '/' '~').$num"
  if [ -f "$cache" ]; then STATE=$(cat "$cache"); return; fi
  closed_state_read "$or" "$num"
  printf '%s' "$STATE" >"$cache"
}
closed_state_read() {
  local or="$1" num="$2" ev bclose actor login closer merged perm
  bclose="$TMPD/bclose.$(printf '%s' "$or" | tr '/' '~').$num"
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
  perm="$TMPD/perm.$(printf '%s' "$or" | tr '/' '~').$login"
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
  safe=$(printf '%s' "$or" | tr '/' '~')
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
    tail -n +3 "$raw" >"$body"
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

display() { # display <key>: the form a tracker in this repository writes
  case "${1%#*}" in
    "$REPO_LC") printf '#%s' "${1##*#}" ;;
    *) printf '%s' "$1" ;;
  esac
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
  tail -n +2 "$TMPD/tracker" >"$TEXT"
else
  gh_read "comment $COMMENT" api --hostname "$FORGE_HOST" \
    "repos/$REPO/issues/comments/$COMMENT" --jq '.issue_url, .body' >"$TMPD/comment" \
    || lookup_failed "comment $COMMENT"
  owner_url=$(sed -n 1p "$TMPD/comment" | tr 'A-Z' 'a-z')
  case "$owner_url" in
    */repos/"$REPO_LC"/issues/"$ISSUE") ;;
    *) stop "comment $COMMENT is not on tracker #$ISSUE" ;;
  esac
  tail -n +2 "$TMPD/comment" >"$TEXT"
fi

awk -v mode=scan -v repo="$REPO_LC" "$AWK_PROG" "$TEXT" >"$TMPD/units" || exit $?
prefetch_batches

FACTS="$TMPD/facts"
: >"$FACTS"
while IFS="$(printf '\t')" read -r key shown; do
  issue_state "$key" "$TMPD/unit-body"
  unit_state="$STATE"
  ready=1 waits="" hold=""
  # Only an open unit can be startable, so a closed unit's Dependencies
  # field, often stale history by then, is never read.
  if [ "$unit_state" = OPEN ]; then
    awk -v mode=deps -v base="${key%#*}" -v self="$key" -v unit="$shown" "$AWK_PROG" \
      "$TMPD/unit-body" >"$TMPD/deps" || exit $?
    while IFS="$(printf '\t')" read -r rel prereq; do
      # A `held` record comes last and names the parse failure; a `Blocker`
      # line's reason goes before a `stacked-on` line's in either order.
      case "$rel" in
        held) hold="$prereq"; continue ;;
        blocker) hold="Blocker line in Dependencies"; continue ;;
        stacked) hold="${hold:-stacked-on line in Dependencies}"; continue ;;
      esac
      [ "$rel" = starts-after ] || continue
      issue_state "$prereq"
      [ "$STATE" = MERGED ] && continue
      ready=0
      waits="${waits:+$waits,}$(display "$prereq")"
    done <"$TMPD/deps"
    # A held unit's prerequisite list may be incomplete, so it names none.
    [ -z "$hold" ] || { ready=0; waits=""; }
  fi
  merged=0 open=0
  [ "$unit_state" = MERGED ] && merged=1
  [ "$unit_state" = OPEN ] && open=1
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$key" "$merged" "$open" "$ready" "$waits" "$hold" >>"$FACTS"
done <"$TMPD/units"

awk -v mode=rewrite -v repo="$REPO_LC" -v facts="$FACTS" -v report="$TMPD/report" \
  "$AWK_PROG" "$FACTS" "$TEXT" >"$TMPD/out" || exit $?
cat "$TMPD/out"
echo "tracker-refresh.sh: OK $(cat "$TMPD/report")" >&2
exit 0
