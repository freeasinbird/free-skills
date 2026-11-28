#!/usr/bin/env bash
# trial-records.sh: make ids for, validate, store, and collect trial-model/v1
# records, for the trial-model skill. The record shape is defined in
# references/record.md §record; this script enforces it.
#
# Usage:
#   trial-records.sh id
#     Print a new trial id.
#   trial-records.sh write <file>
#     Validate the record in <file> (one JSON object) and store it in the
#     ledger as $TRIAL_MODEL_DIR/records/<id>.json, replacing the file
#     atomically. Refuses an invalid record, an id that isn't the id format,
#     an example id, a start over a stored end, a start or end that differs
#     from a stored copy of the same event, an end with no stored start, and
#     an end whose start fields differ from the stored start. Writing an
#     identical copy again succeeds and changes nothing.
#   trial-records.sh check [--scan <path>]...
#     Read the ledger and each scanned file or directory, and report
#     malformed records, conflicting copies of one id and event, unmatched
#     starts, ends with no start, and ends whose start fields differ from
#     their start. Identical copies count once.
#   trial-records.sh list [--scan <path>]...
#     Print each distinct valid record as one JSON line, sorted by id with
#     start before end. Records with a conflicting copy are left out and
#     counted on stderr.
#
# A scanned directory is searched for *.md, *.markdown, *.txt, and *.jsonl
# files. A .jsonl file is read line by line, and every JSON string on a line
# that holds a record counts as text; any other file is read as text.
# Records are taken from fenced json blocks that contain "trial-model/v1".
# Examples (ids ending in -00000000) found in scanned files are skipped.
#
# TRIAL_MODEL_DIR defaults to ~/.trial-model.
#
# Output: write prints "ok write <id> <event>"; check prints one
# "<problem> <detail>" line per problem, then "ok <n> records" or
# "problems <n>"; list prints records. Errors go to stderr.
# Exit codes: 0 ok; 1 a refused write or a problem found by check;
# 2 usage error or unreadable input.
set -u

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 2
}

die_usage() { echo "trial-records.sh: $1" >&2; usage; }
die() { echo "trial-records.sh: $1" >&2; exit "${2:-1}"; }

# id needs only date and od, so a lead without jq can still make one.
need_jq() {
  command -v jq >/dev/null 2>&1 || die "jq not found on PATH; write the record message without the ledger and say so in its first line" 2
}

ID_RE='^tm-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}$'

# The validator, shared by write and check. Input: one parsed value.
# Output: a JSON array of problem strings, empty when the record is valid.
read -r -d '' VALIDATE <<'JQ'
# Patterns are anchored with \A and \z: in jq's regex engine ^ and $ also
# match at an inner or final newline, which would let "<id>\n" pass.
def oneof($xs): . as $v | any($xs[]; . == $v);
def text: type == "string" and length > 0;
def ntext: . == null or text;
def int_from($lo): type == "number" and . == floor and . >= $lo;
def model: type == "string" and test("\\A[^/@\\s]+/[^@\\s]+@[^/@\\s]+\\z");
def ts: type == "string" and test("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\\z");

def start_keys($stage):
  ["schema","id","event","started_at","host","machine","stage","lead",
   "candidate","route","model_verified","executed_model","unit"]
  + (if $stage == "implementation" then ["planner"] else [] end);
def end_keys($stage):
  ["ended_at","outcome","first_pass","rounds","stalls","defects",
   "claim_mismatches","scope","lead_effort","unit_profile","verdict",
   "conditions","strengths","weaknesses","candidate_minutes","candidate_cost"]
  + (if $stage == "implementation" then ["plan_deviations"] else [] end);

# Exactly these keys: report the missing and the unknown.
def keyset($path; $want):
  (($want - keys)[] | "\($path)\(.): missing"),
  ((keys - $want)[] | "\($path)\(.): unknown field");

# A field that is present must satisfy f.
def chk($k; f; $msg):
  if has($k) and ((.[$k] | f) | not) then "\($k): \($msg)" else empty end;

# Each item of a list field, when the field holds a list.
def items($k; $want; f):
  if has($k) and (.[$k] | type) == "array" then
    .[$k] | to_entries[] | .key as $i | .value
    | if type != "object" then "\($k)[\($i)]: must be an object"
      else keyset("\($k)[\($i)]."; $want), (f | "\($k)[\($i)].\(.)") end
  else empty end;

# The start fields an end must repeat unchanged. The host may report the
# executed model only after launch, so model_verified and executed_model
# are left out.
def repeated_keys:
  ["schema","id","started_at","host","machine","stage","lead","candidate",
   "route","unit","planner"];

def problems:
  if type != "object" then ["not a JSON object"] else
  . as $r
  | ($r.stage | if oneof(["planning","implementation"]) then . else null end) as $stage
  | ($r.rounds | if type == "number" and . == floor and . >= 1 and . <= 3 then . else 3 end) as $max_round
  | [
    (if $r.event == "start" then keyset(""; start_keys($stage))
     elif $r.event == "end" then keyset(""; start_keys($stage) + end_keys($stage))
     else empty end),
    chk("schema"; . == "trial-model/v1"; "must be trial-model/v1"),
    chk("id"; type == "string" and test("\\Atm-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}\\z"); "must be tm-<YYYYMMDDTHHMMSSZ>-<8 lowercase hex>"),
    chk("event"; oneof(["start","end"]); "must be start or end"),
    chk("started_at"; ts; "must be UTC YYYY-MM-DDTHH:MM:SSZ"),
    chk("host"; ntext; "must be a name or null"),
    chk("machine"; ntext; "must be a name or null"),
    chk("stage"; oneof(["planning","implementation"]); "must be planning or implementation"),
    chk("lead"; model; "must be provider/model@effort"),
    chk("candidate"; model; "must be provider/model@effort"),
    chk("route"; oneof(["delegation-tool","cli"]); "must be delegation-tool or cli"),
    chk("model_verified"; . == null or type == "boolean"; "must be true, false, or null"),
    chk("executed_model"; ntext; "must be a model name or null"),
    chk("planner"; . == null or model; "must be provider/model@effort or null"),
    (if has("unit") then
       if ($r.unit | type) != "object" then "unit: must be an object"
       else ($r.unit
         | (keyset(""; ["repo","issue","pr","slug"]),
           chk("repo"; . == null or (type == "string" and test("\\A[^/\\s]+/[^/\\s]+\\z")); "must be owner/name or null"),
           chk("issue"; . == null or int_from(1); "must be a positive integer or null"),
           chk("pr"; . == null or int_from(1); "must be a positive integer or null"),
           chk("slug"; ntext; "must be text or null"),
           (if .issue == null and .pr == null and .slug == null then "issue, pr, slug: set at least one" else empty end))
         | "unit.\(.)")
       end
     else empty end),
    chk("ended_at"; ts; "must be UTC YYYY-MM-DDTHH:MM:SSZ"),
    (if ($r.started_at | ts) and ($r.ended_at | ts) and $r.ended_at < $r.started_at
     then "ended_at: earlier than started_at" else empty end),
    chk("outcome"; oneof(["accepted","lead-finished","abandoned"]); "must be accepted, lead-finished, or abandoned"),
    chk("first_pass"; . == null or oneof(["complete-clean","complete-with-findings","incomplete"]); "must be complete-clean, complete-with-findings, incomplete, or null"),
    chk("rounds"; int_from(1) and . <= 3; "must be 1, 2, or 3"),
    chk("stalls"; . == null or type == "array"; "must be a list or null"),
    items("stalls"; ["kind","round","minutes"];
      chk("kind"; oneof(["early-stop","no-progress","timeout","crash"]); "must be early-stop, no-progress, timeout, or crash"),
      chk("round"; int_from(1) and . <= $max_round; "must be a round from 1 to rounds"),
      chk("minutes"; . == null or (type == "number" and . >= 0); "must be a number of minutes or null")),
    chk("defects"; . == null or type == "array"; "must be a list or null"),
    items("defects"; ["what","kind","severity","cause","found_by","round","attempts","outcome","reason","issue"];
      chk("what"; text; "must be text"),
      (if $stage == "planning" then
         chk("kind"; oneof(["wrong-claim","contract-gap","plan-gap","dependency-error","missed-risk"]); "must be a planning kind: wrong-claim, contract-gap, plan-gap, dependency-error, or missed-risk")
       elif $stage == "implementation" then
         chk("kind"; oneof(["behavior","test","docs","convention","scope"]); "must be an implementation kind: behavior, test, docs, convention, or scope")
       else empty end),
      chk("severity"; oneof(["blocker","major","minor","nit"]); "must be blocker, major, minor, or nit"),
      chk("cause"; oneof(["candidate","plan","brief","environment","lead"]); "must be candidate, plan, brief, environment, or lead"),
      chk("found_by"; oneof(["lead","reviewer","candidate","check","owner"]); "must be lead, reviewer, candidate, check, or owner"),
      chk("round"; int_from(1) and . <= $max_round; "must be a round from 1 to rounds"),
      chk("attempts"; . == null or int_from(0); "must be a count from 0 or null"),
      chk("outcome"; oneof(["fixed-by-candidate","fixed-by-lead","declined","deferred"]); "must be fixed-by-candidate, fixed-by-lead, declined, or deferred"),
      chk("reason"; ntext; "must be text or null"),
      chk("issue"; . == null or int_from(1) or (type == "string" and test("\\A[^/\\s]+/[^/\\s]+#[1-9][0-9]*\\z")); "must be an issue number, owner/name#N, or null"),
      (if .outcome == "declined" and (.reason | text | not) then "reason: required when declined" else empty end),
      (if .outcome != "declined" and .reason != null then "reason: only for declined" else empty end),
      (if .outcome == "deferred" and .issue == null then "issue: required when deferred" else empty end),
      (if .outcome != "deferred" and .issue != null then "issue: only for deferred" else empty end)),
    chk("claim_mismatches"; . == null or type == "array"; "must be a list or null"),
    items("claim_mismatches"; ["claim","observed"];
      chk("claim"; text; "must be text"),
      chk("observed"; text; "must be text")),
    chk("plan_deviations"; . == null or type == "array"; "must be a list or null"),
    items("plan_deviations"; ["what","why","justified"];
      chk("what"; text; "must be text"),
      chk("why"; ntext; "must be text or null"),
      chk("justified"; . == null or type == "boolean"; "must be true, false, or null")),
    chk("scope"; . == null or oneof(["clean","extra","violation"]); "must be clean, extra, violation, or null"),
    chk("lead_effort"; . == null or oneof(["less","same","more"]); "must be less, same, more, or null"),
    (if has("unit_profile") and $r.unit_profile != null then
       if ($r.unit_profile | type) != "object" then "unit_profile: must be an object or null"
       else ($r.unit_profile
         | keyset("unit_profile."; ["components","risk","diff_lines"]),
           (chk("components"; . == null or int_from(1); "must be a positive integer or null")
            | "unit_profile.\(.)"),
           (chk("risk"; . == null or oneof(["destructive","credential","trust-boundary","contract","ordinary"]); "must be destructive, credential, trust-boundary, contract, ordinary, or null")
            | "unit_profile.\(.)"),
           (chk("diff_lines"; . == null or int_from(0); "must be a line count or null")
            | "unit_profile.\(.)"),
           (if $stage == "planning" and .diff_lines != null
            then "unit_profile.diff_lines: must be null for planning" else empty end))
       end
     else empty end),
    (if has("verdict") then
       if $r.outcome == "abandoned" then
         (if $r.verdict != null then "verdict: must be null when abandoned" else empty end)
       elif ($r.verdict | oneof(["again","conditional","no"]) | not) then
         "verdict: must be again, conditional, or no"
       else empty end
     else empty end),
    (if has("conditions") then
       if $r.verdict == "conditional" then
         (if ($r.conditions | text | not) then "conditions: required when verdict is conditional" else empty end)
       elif $r.conditions != null then "conditions: only for a conditional verdict"
       else empty end
     else empty end),
    chk("strengths"; . == null or (type == "array" and all(.[]; text)); "must be a list of text or null"),
    chk("weaknesses"; . == null or (type == "array" and all(.[]; text)); "must be a list of text or null"),
    chk("candidate_minutes"; . == null or (type == "number" and . >= 0); "must be a number of minutes or null"),
    chk("candidate_cost"; ntext; "must be text with its unit or null"),
    (if $r.outcome == "accepted" and ($r.defects | type) == "array"
        and any($r.defects[]; type == "object" and .outcome == "fixed-by-lead")
     then "outcome: accepted, but a defect was fixed-by-lead" else empty end)
  ] end;
JQ

# A path that begins with "-" would reach find, mkdir, mktemp, or jq as an
# option, so it is made explicitly relative.
safe_path() {
  case "$1" in -*) printf './%s' "$1" ;; *) printf '%s' "$1" ;; esac
}

ledger_dir() {
  if [ -n "${TRIAL_MODEL_DIR:-}" ]; then
    printf '%s/records' "$(safe_path "$TRIAL_MODEL_DIR")"
  elif [ -n "${HOME:-}" ]; then
    printf '%s/.trial-model/records' "$HOME"
  else
    die "set TRIAL_MODEL_DIR or HOME" 2
  fi
}

cmd_id() {
  [ $# -eq 0 ] || die_usage "id takes no arguments"
  local stamp hex
  stamp=$(date -u +%Y%m%dT%H%M%SZ) || die "date failed" 2
  while :; do
    hex=$(od -An -N4 -tx1 /dev/urandom | tr -d ' \n') || die "could not read /dev/urandom" 2
    # The all-zero suffix is reserved for examples.
    [ "$hex" != "00000000" ] && break
  done
  printf 'tm-%s-%s\n' "$stamp" "$hex"
}

cmd_write() {
  [ $# -eq 1 ] || die_usage "write takes one record file"
  local src dir rec problems id event dest stored tmp
  src=$(safe_path "$1")
  [ -f "$src" ] && [ -r "$src" ] || die "cannot read $src" 2
  rec=$(jq -ce '.' "$src" 2>/dev/null) || die "refused: $src is not one JSON value"
  [ "$(printf '%s' "$rec" | jq -s 'length')" = 1 ] || die "refused: $src holds more than one JSON value"
  problems=$(printf '%s' "$rec" | jq -r "$VALIDATE"' problems | .[]') || die "validator failed" 2
  if [ -n "$problems" ]; then
    printf '%s\n' "$problems" | sed 's/^/  /' >&2
    die "refused: invalid record"
  fi
  id=$(printf '%s' "$rec" | jq -r '.id')
  event=$(printf '%s' "$rec" | jq -r '.event')
  # The validator already checked the id; check again here because the id
  # becomes a path, and nothing else may decide what that path is.
  [[ "$id" =~ $ID_RE ]] || die "refused: bad id"
  case "$id" in *-00000000) die "refused: $id is an example id; make one with trial-records.sh id" ;; esac

  dir=$(ledger_dir) || exit 2
  dest="$dir/$id.json"
  if [ -e "$dest" ]; then
    stored=$(jq -ce '.' "$dest" 2>/dev/null) || die "refused: stored $dest is not valid JSON; fix or move it by hand"
    local sevent
    sevent=$(printf '%s' "$stored" | jq -r '.event? // empty')
    if [ "$(jq -n --argjson a "$rec" --argjson b "$stored" '$a == $b')" = true ]; then
      echo "ok write $id $event"
      return 0
    fi
    case "$event:$sevent" in
      start:end) die "refused: $id already has an end record" ;;
      start:start) die "refused: $id already has a different start record" ;;
      end:end) die "refused: $id already has a different end record" ;;
      end:start)
        local diff
        diff=$(jq -nr --argjson a "$rec" --argjson b "$stored" \
          "$VALIDATE"' repeated_keys[] | select($a[.] != $b[.])') || die "compare failed" 2
        if [ -n "$diff" ]; then
          die "refused: end start fields differ from the stored start: $(printf '%s' "$diff" | tr '\n' ' ')"
        fi ;;
      *) die "refused: stored $dest is not a start or end record; fix or move it by hand" ;;
    esac
  elif [ "$event" = end ]; then
    die "refused: no stored start for $id; write the start record first"
  fi

  mkdir -p "$dir" || die "cannot create $dir" 2
  tmp=$(mktemp "$dir/.write.XXXXXX") || die "cannot create a temporary file in $dir" 2
  if printf '%s' "$rec" | jq '.' > "$tmp" && mv -f "$tmp" "$dest"; then
    echo "ok write $id $event"
  else
    rm -f "$tmp"
    die "could not write $dest" 2
  fi
}

# Print one JSON item per source to stdout: {source, kind, text}. A ledger
# item's text is the whole file; a text item's text may hold fenced records.
gather() {
  local dir f p found
  dir=$(ledger_dir) || exit 2
  if [ -d "$dir" ]; then
    for f in "$dir"/*.json; do
      [ -f "$f" ] || continue
      jq -Rs --arg src "$f" --arg name "$(basename "$f" .json)" \
        '{source: $src, kind: "ledger", name: $name, text: .}' "$f" || return 2
    done
  fi
  for p in "${SCANS[@]+"${SCANS[@]}"}"; do
    if [ -d "$p" ]; then
      # Listed to a file first, so a find error (such as an unreadable
      # subdirectory) fails the run instead of silently shrinking the scan.
      found=$(mktemp "${TMPDIR:-/tmp}/trial-records.XXXXXX") || return 2
      if ! find "$p" -type f \( -name '*.md' -o -name '*.markdown' -o -name '*.txt' -o -name '*.jsonl' \) -print0 > "$found"; then
        rm -f "$found"
        echo "trial-records.sh: could not search $p" >&2
        return 2
      fi
      while IFS= read -r -d '' f; do
        gather_file "$f" || { rm -f "$found"; return 2; }
      done < <(LC_ALL=C sort -z "$found")
      rm -f "$found"
    else
      gather_file "$p" || return 2
    fi
  done
}

gather_file() {
  local f="$1"
  case "$f" in
    *.jsonl)
      # A line that isn't JSON can't hold a quoted record; skip it.
      jq -R --arg src "$f" \
        'fromjson? // empty | .. | strings | select(contains("trial-model/v1"))
         | {source: $src, kind: "text", text: .}' "$f" ;;
    *)
      jq -Rs --arg src "$f" '{source: $src, kind: "text", text: .}' "$f" ;;
  esac
}

# Reads the gathered items as one array and prints one JSON report:
# {records: [...], problems: [...], skipped: n}.
read -r -d '' COLLECT <<'JQ'
def fenced:
  reduce (split("\n")[] | sub("\r$"; "")) as $l ({open: false, cur: [], out: []};
    if .open then
      if ($l | test("^\\s*```\\s*$")) then .out += [.cur | join("\n")] | .open = false | .cur = []
      else .cur += [$l] end
    elif ($l | test("^\\s*```\\s*json\\s*$"; "i")) then .open = true | .cur = []
    else . end)
  | .out[] | select(contains("trial-model/v1"));

def example: (.id? | type) == "string" and (.id | endswith("-00000000"));

[ .[]
  | . as $item
  | if .kind == "ledger" then
      (try (.text | fromjson) catch null) as $v
      | if $v == null then {source, error: "not valid JSON"}
        else ($v | problems) as $p
        | if ($p | length) > 0 then {source, error: ($p | join("; "))}
          elif $v.id != $item.name then {source, error: "file name does not match id \($v.id)"}
          elif ($v | example) then {source, error: "example id in the ledger"}
          else {source, record: $v, ledger: true} end
        end
    else
      .text | fenced
      | (try fromjson catch null) as $v
      | if $v == null then {source: $item.source, error: "fenced record is not valid JSON"}
        elif ($v | type) != "object" then {source: $item.source, error: "fenced record is not a JSON object"}
        elif ($v | example) then {source: $item.source, example: true}
        else ($v | problems) as $p
        | if ($p | length) > 0 then {source: $item.source, error: (($v.id? // "no id" | tostring) + ": " + ($p | join("; ")))}
          else {source: $item.source, record: $v} end
        end
    end
] as $found
| [ $found[] | select(.record) ] as $valid
| ($valid | group_by([.record.id, .record.event])) as $groups
| [ $groups[] | {id: .[0].record.id, event: .[0].record.event,
                 copies: ([.[].record] | unique), sources: ([.[].source] | unique)} ] as $keys
| [ $keys[] | select((.copies | length) == 1) ] as $clean
| ($clean | map({key: "\(.id) \(.event)", value: .copies[0]}) | from_entries) as $by
| [ $keys | map(.id) | unique | .[] ] as $ids
# The ledger file is rewritten at end, and write refuses an end without a
# stored start, so an end read from the ledger had its start.
| [ $valid[] | select(.ledger and .record.event == "end") | .record.id ] as $ledger_ends
| {
    records: [ $clean | sort_by(.id, (.event != "start")) | .[].copies[0] ],
    skipped: ([ $found[] | select(.example) ] | length),
    problems: [
      ($found[] | select(.error) | "malformed \(.source): \(.error)"),
      ($keys[] | select((.copies | length) > 1)
        | "conflict \(.id) \(.event): \(.copies | length) different copies in \(.sources | join(", "))"),
      ($ids[] | . as $id
        | ($by["\($id) start"]) as $s | ($by["\($id) end"]) as $e
        | ([ $keys[] | select(.id == $id and (.copies | length) > 1) ] | length > 0) as $conflicted
        | if $conflicted then empty
          elif $s != null and $e == null then "unmatched-start \($id)"
          elif $s == null and $e != null then
            (if any($ledger_ends[]; . == $id) then empty else "orphan-end \($id)" end)
          elif $s != null and $e != null then
            ([ repeated_keys[] | select($s[.] != $e[.]) ]) as $d
            | if ($d | length) > 0 then "start-mismatch \($id): \($d | join(", "))" else empty end
          else empty end)
    ]
  }
JQ

collect() {
  local items
  items=$(gather) || exit 2
  printf '%s' "$items" | jq -s "$VALIDATE $COLLECT" || die "collector failed" 2
}

parse_scans() {
  SCANS=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --scan)
        [ $# -ge 2 ] || die_usage "--scan requires a path"
        [ -e "$2" ] || die "no such file or directory: $2" 2
        [ -r "$2" ] || die "cannot read $2" 2
        SCANS+=("$(safe_path "$2")"); shift 2 ;;
      *) die_usage "unknown argument: $1" ;;
    esac
  done
}

cmd_check() {
  parse_scans "$@"
  local report n
  report=$(collect) || exit 2
  printf '%s' "$report" | jq -r '.problems[]'
  n=$(printf '%s' "$report" | jq '.problems | length')
  if [ "$n" -gt 0 ]; then
    echo "problems $n"
    return 1
  fi
  echo "ok $(printf '%s' "$report" | jq '.records | length') records"
}

cmd_list() {
  parse_scans "$@"
  local report n
  report=$(collect) || exit 2
  printf '%s' "$report" | jq -c '.records[]'
  n=$(printf '%s' "$report" | jq '.problems | length')
  [ "$n" -eq 0 ] || echo "trial-records.sh: $n problems left records out; run check" >&2
}

[ $# -ge 1 ] || usage
sub="$1"; shift
case "$sub" in
  id) cmd_id "$@" ;;
  write) need_jq; cmd_write "$@" ;;
  check) need_jq; cmd_check "$@" ;;
  list) need_jq; cmd_list "$@" ;;
  -h|help) usage ;;
  *) die_usage "unknown command: $sub" ;;
esac
