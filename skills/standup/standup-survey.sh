#!/usr/bin/env bash
# standup-survey.sh: run the read-only mechanical survey for standup, sprint,
# and fixit, write raw artifacts into a fresh private directory under
# --workspace, and emit one structured JSON summary on stdout. Read-only by
# construction: never fetches, prunes, writes a git index, mutates the forge,
# or starts work.
#
# Usage:
#   standup-survey.sh --repo host/owner/name --workspace <dir>
#     [--mode full|recheck|fixit|permissions]
#     [--tracker N ...] [--comment-tracker N:ID ...]
#     [--default-branch <name>] [--max-jobs N] [--login <user> ...]
#   standup-survey.sh --help
#
# Options:
#   --repo host/owner/name    Repository to survey (required).
#   --workspace <dir>         Existing writable directory where a fresh private
#                             run directory (standup-survey.XXXXXX, mode 0700)
#                             is created for raw artifacts (required).
#   --mode <mode>             Survey mode (default: full):
#                               full         Issues, content-based trackers,
#                                            author permissions, concurrent
#                                            tracker-refresh.sh, occupancy PRs,
#                                            report PRs, local worktrees,
#                                            dry-run worktree-sweep.sh, and
#                                            default-branch-health.sh.
#                               recheck      Issues, trackers, permissions,
#                                            concurrent tracker-refresh.sh,
#                                            occupancy PRs, and local worktrees.
#                                            Skips the §overall project snapshot
#                                            (report PRs, worktree-sweep.sh, and
#                                            default-branch-health.sh).
#                               fixit        Issues with reactionGroups,
#                                            content-based trackers and
#                                            permissions, occupancy PRs, and
#                                            local worktrees. Never calls
#                                            merge-cleanup or health helpers.
#                               permissions  Batched collaborator permission
#                                            lookup for one or more --login
#                                            values (for §holder-standing).
#   --tracker N               Trusted tracker issue number named by the owner
#                             or a project record (repeatable; positive int).
#                             Not valid with --mode permissions.
#   --comment-tracker N:ID    Trusted tracker kept in comment ID on issue N
#                             (repeatable; positive ints). Not valid with
#                             --mode permissions.
#   --default-branch <name>   Known default branch name for non-default-base
#                             PR close-keyword scanning in recheck or fixit
#                             mode (avoids one repos/<owner>/<name> read).
#                             Not valid with --mode full or permissions.
#   --max-jobs N              Max concurrent tracker-refresh.sh workers
#                             (1 to 16, default 4).
#   --login <user>            Login to include in collaborator permission
#                             lookups (repeatable; required in permissions mode).
#   --help, -h                Print this help and exit 0 without calling gh,
#                             git, or touching --workspace.
#
# Artifacts written under <workspace>/standup-survey.XXXXXX:
#   issues.json                 Raw open issue list (full, recheck, fixit).
#   prs.json                    Raw occupancy open PR list (full, recheck, fixit).
#   report-prs.json             Raw report open PR list (full only).
#   trackers/<N>.md, <N>.err    tracker-refresh.sh output per issue tracker.
#   trackers/<N>-<ID>.md, .err  tracker-refresh.sh output per comment tracker.
#   default-branch-health.json  Raw stdout of default-branch-health.sh (full).
#   worktree-sweep.out          Raw stdout of dry-run worktree-sweep.sh (full).
#
# Output:
#   One JSON object on stdout with keys:
#     schema          "standup-survey/v1"
#     mode            full, recheck, fixit, or permissions
#     repo            The --repo value
#     survey_at       UTC timestamp (YYYY-MM-DDTHH:MM:SSZ) taken once at start
#     workspace       Absolute path of the fresh private run directory
#     artifacts       Paths to saved raw artifacts (or null when skipped/absent)
#     default_branch  Default-branch health object (status: red, running,
#                     passed, no-checks, unavailable, unreadable, or skipped)
#     issues          Open-issue read status, completeness, cap, and count
#     trackers        verified, unreadable, malformed_labeled, not_surveyed,
#                     membership_complete, unknown_unit_trackers,
#                     unreadable_tracker_units, tracked_local_units,
#                     outside_issue_numbers
#     occupancy_prs   Occupancy PR read status, completeness, cap, and items
#                     (local closing_issues and non-default-base
#                     body_closing_issues; raw bodies stay in prs.json)
#     report_prs      Report PR read status, completeness, cap, rollup_omitted,
#                     has_partial_rollups, and items (raw rollups and bodies
#                     stay in report-prs.json)
#     worktrees       Local git worktree entries with clean_status
#                     (clean, dirty, error, bare, prunable)
#     worktree_sweep  Dry-run sweep status and landed clean/dirty candidates
#     permissions     Map of login -> {status, permission, can_write, is_bot,
#                     error}
#     errors          List of top-level or source errors encountered
#
# Exit codes:
#   0   Survey completed (inspect per-source status and complete flags)
#   4   Fatal read failure (issues list failed or remained capped at max limit)
#   64  Usage error (or tracker-refresh.sh exited 64)
#   69  Missing prerequisite (gh, awk, merge-cleanup tracker-refresh.sh in
#       full/recheck mode, or run directory creation failed)
#
# Runs under bash 3.2 (macOS /bin/bash) with BWK awk, gh, and git.
set -u

export LC_ALL=C
US=$'\037'

print_help() {
  local first=1 line
  while IFS= read -r line; do
    if [ "$first" -eq 1 ]; then
      first=0
      continue
    fi
    [ "$line" = "set -u" ] && break
    printf '%s\n' "$line"
  done <"$0"
}

usage() {
  print_help >&2
  exit 64
}

die_usage() {
  echo "standup-survey.sh: $1" >&2
  usage
}

case "${1:-}" in
  --help|-h)
    [ $# -eq 1 ] || usage
    print_help
    exit 0
    ;;
esac

REPO_SPEC=""
WORKSPACE=""
MODE="full"
DEFAULT_BRANCH_OPT=""
MAX_JOBS="4"
NAMED_TRACKERS=()
COMMENT_TRACKERS=()
EXTRA_LOGINS=()

is_pos_int() {
  case "$1" in
    ''|0*|*[!0-9]*) return 1 ;;
  esac
  [ "$1" -gt 0 ] 2>/dev/null
}

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --repo|--workspace|--mode|--tracker|--comment-tracker|--default-branch|--max-jobs|--login) ;;
    *) die_usage "unknown option: $opt" ;;
  esac
  [ $# -ge 2 ] || die_usage "$opt requires a value"
  val="$2"
  shift 2
  [ -n "$val" ] || die_usage "$opt requires a non-empty value"
  case "$opt" in
    --repo) REPO_SPEC="$val" ;;
    --workspace) WORKSPACE="$val" ;;
    --mode) MODE="$val" ;;
    --tracker)
      is_pos_int "$val" || die_usage "--tracker must be a positive integer without leading zeros: $val"
      NAMED_TRACKERS+=("$val")
      ;;
    --comment-tracker)
      case "$val" in
        *:*:*) die_usage "--comment-tracker must be N:ID: $val" ;;
        *:*)
          ct_issue="${val%%:*}"
          ct_id="${val#*:}"
          is_pos_int "$ct_issue" || die_usage "--comment-tracker issue must be a positive integer: $val"
          is_pos_int "$ct_id" || die_usage "--comment-tracker comment ID must be a positive integer: $val"
          COMMENT_TRACKERS+=("$ct_issue:$ct_id")
          ;;
        *) die_usage "--comment-tracker must be N:ID: $val" ;;
      esac
      ;;
    --default-branch) DEFAULT_BRANCH_OPT="$val" ;;
    --max-jobs) MAX_JOBS="$val" ;;
    --login)
      case "$val" in
        *$'\n'*|*$'\r'*|*"$US"*) die_usage "--login must not contain control characters" ;;
      esac
      EXTRA_LOGINS+=("$val")
      ;;
  esac
done

[ -n "$REPO_SPEC" ] || die_usage "--repo is required"
[ -n "$WORKSPACE" ] || die_usage "--workspace is required"

case "$REPO_SPEC" in
  */*/*/*|*[!A-Za-z0-9._/-]*) die_usage "--repo must be host/owner/name" ;;
  ?*/?*/?*) ;;
  *) die_usage "--repo must be host/owner/name" ;;
esac
FORGE_HOST="${REPO_SPEC%%/*}"
REPO="${REPO_SPEC#*/}"
OWNER="${REPO%%/*}"
NAME="${REPO#*/}"
case "$FORGE_HOST" in
  ''|*[!A-Za-z0-9.-]*|.*|-*|*..*|*.-*|*-.|*.)
    die_usage "--repo has an invalid host" ;;
esac
case "$OWNER" in
  ''|.|..) die_usage "--repo has an invalid owner" ;;
esac
case "$NAME" in
  ''|.|..) die_usage "--repo has an invalid repository name" ;;
esac

case "$MODE" in
  full|recheck|fixit|permissions) ;;
  *) die_usage "--mode must be full, recheck, fixit, or permissions" ;;
esac

is_pos_int "$MAX_JOBS" || die_usage "--max-jobs must be an integer from 1 to 16"
if [ "$MAX_JOBS" -gt 16 ] 2>/dev/null; then
  die_usage "--max-jobs must be an integer from 1 to 16"
fi

if [ -n "$DEFAULT_BRANCH_OPT" ]; then
  if [ "$MODE" = "full" ] || [ "$MODE" = "permissions" ]; then
    die_usage "--default-branch is only valid with --mode recheck or fixit"
  fi
  case "$DEFAULT_BRANCH_OPT" in
    *$'\n'*|*$'\r'*|*"$US"*|/*|*/|*//*|.|..|./*|../*|*/.|*/..|*/./*|*/../*)
      die_usage "--default-branch is not a valid branch name" ;;
  esac
fi

if [ "$MODE" = "permissions" ]; then
  if [ "${#NAMED_TRACKERS[@]}" -gt 0 ] || [ "${#COMMENT_TRACKERS[@]}" -gt 0 ]; then
    die_usage "--tracker and --comment-tracker are not valid with --mode permissions"
  fi
  if [ "${#EXTRA_LOGINS[@]}" -eq 0 ]; then
    die_usage "--mode permissions requires at least one --login"
  fi
fi

if [ ! -d "$WORKSPACE" ] || [ ! -w "$WORKSPACE" ]; then
  die_usage "--workspace must be an existing writable directory: $WORKSPACE"
fi

for tool in gh awk; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "standup-survey.sh: $tool not found on PATH" >&2
    exit 69
  }
done

out_exact() {
  local __v="$1"
  shift
  local __o
  __o=$("$@" 2>/dev/null && printf x) || return 1
  __o="${__o%x}"
  printf -v "$__v" '%s' "${__o%$'\n'}"
}

physical_dir() {
  cd -P -- "$1" && pwd -P
}

out_exact CALLER_DIR pwd || {
  echo "standup-survey.sh: could not determine current directory" >&2
  exit 69
}
out_exact SKILL_DIR physical_dir "$(dirname "$0")" || {
  echo "standup-survey.sh: could not resolve skill directory" >&2
  exit 69
}
out_exact WORKSPACE_ABS physical_dir "$WORKSPACE" || {
  echo "standup-survey.sh: could not resolve --workspace directory" >&2
  exit 69
}

TRACKER_REFRESH="$SKILL_DIR/../merge-cleanup/tracker-refresh.sh"
WORKTREE_SWEEP="$SKILL_DIR/../merge-cleanup/worktree-sweep.sh"
HEALTH_HELPER="$SKILL_DIR/default-branch-health.sh"

if [ "$MODE" = "full" ] || [ "$MODE" = "recheck" ]; then
  if [ ! -x "$TRACKER_REFRESH" ]; then
    echo "standup-survey.sh: required helper missing or not executable: $TRACKER_REFRESH" >&2
    exit 69
  fi
fi

SURVEY_AT=$(date -u '+%Y-%m-%dT%H:%M:%SZ') || {
  echo "standup-survey.sh: date failed" >&2
  exit 69
}

RUN_DIR=$(mktemp -d "$WORKSPACE_ABS/standup-survey.XXXXXX") || {
  echo "standup-survey.sh: failed to create run directory under $WORKSPACE_ABS" >&2
  exit 69
}
chmod 700 "$RUN_DIR" || {
  echo "standup-survey.sh: failed to secure run directory $RUN_DIR" >&2
  exit 69
}

TMPD=$(mktemp -d "$RUN_DIR/.work.XXXXXX") || {
  echo "standup-survey.sh: mktemp failed" >&2
  exit 69
}
chmod 700 "$TMPD" || true
trap 'rm -rf "$TMPD"' EXIT

HOST_LC=$(printf '%s' "$FORGE_HOST" | tr 'A-Z' 'a-z')
REPO_LC=$(printf '%s' "$REPO" | tr 'A-Z' 'a-z')

GH_GODEBUG=$(printf '%s' "${GODEBUG:-}" | awk -F ',' '
  {
    out = ""
    for (i = 1; i <= NF; i++) {
      if ($i ~ /http2debug/) continue
      if (out != "") out = out ","
      out = out $i
    }
    printf "%s", out
  }
')

utf8_len() {
  local LC_ALL=C s="$1" i="$2" n b b2 need lo hi k
  n=${#s}
  printf -v b '%d' "'${s:i:1}"
  b=$((b & 255))
  if [ "$b" -lt 128 ]; then U8_LEN=1; return; fi
  if [ "$b" -ge 194 ] && [ "$b" -le 223 ]; then need=1; lo=128; hi=191
  elif [ "$b" -eq 224 ]; then need=2; lo=160; hi=191
  elif [ "$b" -ge 225 ] && [ "$b" -le 236 ]; then need=2; lo=128; hi=191
  elif [ "$b" -eq 237 ]; then need=2; lo=128; hi=159
  elif [ "$b" -ge 238 ] && [ "$b" -le 239 ]; then need=2; lo=128; hi=191
  elif [ "$b" -eq 240 ]; then need=3; lo=144; hi=191
  elif [ "$b" -ge 241 ] && [ "$b" -le 243 ]; then need=3; lo=128; hi=191
  elif [ "$b" -eq 244 ]; then need=3; lo=128; hi=143
  else U8_LEN=0; return
  fi
  [ $((i + need)) -lt "$n" ] || { U8_LEN=0; return; }
  for ((k = 1; k <= need; k++)); do
    printf -v b2 '%d' "'${s:i+k:1}"
    b2=$((b2 & 255))
    if [ "$k" -eq 1 ]; then
      { [ "$b2" -ge "$lo" ] && [ "$b2" -le "$hi" ]; } || { U8_LEN=0; return; }
    else
      { [ "$b2" -ge 128 ] && [ "$b2" -le 191 ]; } || { U8_LEN=0; return; }
    fi
  done
  U8_LEN=$((need + 1))
}

json_escape_to() {
  local LC_ALL=C s="$1" out="" i=0 n c o bs='\' q='"'
  case "$s" in
    *[![:print:]]*) ;;
    *)
      s=${s//"$bs"/"$bs$bs"}
      JSON_ESC=${s//"$q"/"$bs$q"}
      return
      ;;
  esac
  n=${#s}
  while [ "$i" -lt "$n" ]; do
    c="${s:i:1}"
    case "$c" in
      \\) out+='\\'; i=$((i + 1)); continue ;;
      \") out+='\"'; i=$((i + 1)); continue ;;
      $'\n') out+='\n'; i=$((i + 1)); continue ;;
      $'\t') out+='\t'; i=$((i + 1)); continue ;;
      $'\r') out+='\r'; i=$((i + 1)); continue ;;
    esac
    printf -v o '%d' "'$c"
    o=$((o & 255))
    if [ "$o" -lt 32 ]; then printf -v c '\\u%04x' "$o"; out+="$c"; i=$((i + 1)); continue; fi
    if [ "$o" -lt 128 ]; then out+="$c"; i=$((i + 1)); continue; fi
    utf8_len "$s" "$i"
    if [ "$U8_LEN" -eq 0 ]; then printf -v c '\\u%04x' "$o"; out+="$c"; i=$((i + 1)); continue; fi
    out+="${s:i:U8_LEN}"
    i=$((i + U8_LEN))
  done
  JSON_ESC="$out"
}

json_str() {
  json_escape_to "$1"
  printf '"%s"' "$JSON_ESC"
}

json_str_or_null() {
  if [ -n "$1" ]; then
    json_str "$1"
  else
    printf 'null'
  fi
}

sanitize_err() {
  local file="$1" fallback="$2" line=""
  if [ -s "$file" ]; then
    line=$(tr '\037\r\n\t' '    ' <"$file" | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//' | head -c 200)
  fi
  if [ -z "$line" ]; then
    printf '%s' "$fallback"
  else
    printf '%s' "$line"
  fi
}

TOP_ERRORS=()
add_error() {
  TOP_ERRORS+=("$(json_str "$1")")
}

join_json_array() {
  local IFS=,
  eval "printf '[%s]' \"\${$1[*]+\"\${$1[*]}\"}\""
}

run_gh() {
  local out_file="$1" err_file="$2"
  shift 2
  GH_DEBUG= GODEBUG="$GH_GODEBUG" gh "$@" </dev/null >"$out_file" 2>"$err_file"
}

# In-memory permission cache (bash 3.2 indexed arrays) to avoid per-PR forks.
PC_N=0
PC_KEY=() PC_ST=() PC_VAL=() PC_CW=() PC_IB=() PC_ERR=()
PS_N=0
PS_SP=() PS_LC=()

is_valid_login() {
  local u="$1"
  [ -n "$u" ] || return 1
  [ "${#u}" -le 39 ] || return 1
  case "$u" in
    [-_]*|*[!A-Za-z0-9_-]*) return 1 ;;
  esac
  return 0
}

is_bot_login() {
  case "$1" in
    *"[bot]"|app/*) return 0 ;;
  esac
  return 1
}

JQ_PERM='if (type == "object") and (.permission | type == "string") and (.permission | length > 0) and (.permission | test("^[a-z]+$")) then .permission else error("bad permission") end'

lookup_permission() {
  local login="$1" bot_hint="${2:-false}" lc="" j=0 found=-1 sp_found=0
  PERM_STATUS="" PERM_VAL="" PERM_CAN_WRITE="false" PERM_IS_BOT="false" PERM_ERR=""

  if [ -z "$login" ]; then
    PERM_STATUS="null_account"
    PERM_ERR="account is null"
    return 0
  fi

  case "$login" in
    *[A-Z]*) lc=$(printf '%s' "$login" | tr 'A-Z' 'a-z') ;;
    *) lc="$login" ;;
  esac

  for ((j = 0; j < PS_N; j++)); do
    if [ "${PS_SP[j]}" = "$login" ]; then sp_found=1; break; fi
  done
  if [ "$sp_found" -eq 0 ]; then
    PS_SP[PS_N]="$login"
    PS_LC[PS_N]="$lc"
    PS_N=$((PS_N + 1))
  fi

  for ((j = 0; j < PC_N; j++)); do
    if [ "${PC_KEY[j]}" = "$lc" ]; then found="$j"; break; fi
  done
  if [ "$found" -ge 0 ]; then
    PERM_STATUS="${PC_ST[found]}"
    PERM_VAL="${PC_VAL[found]}"
    PERM_CAN_WRITE="${PC_CW[found]}"
    PERM_IS_BOT="${PC_IB[found]}"
    PERM_ERR="${PC_ERR[found]}"
    return 0
  fi

  if [ "$bot_hint" = "true" ] || is_bot_login "$login"; then
    PERM_STATUS="bot"
    PERM_IS_BOT="true"
    PERM_CAN_WRITE="false"
  elif ! is_valid_login "$login"; then
    PERM_STATUS="invalid_login"
    PERM_CAN_WRITE="false"
    PERM_ERR="login is not a valid GitHub username"
  else
    local pout="$TMPD/perm.out" perr="$TMPD/perm.err" pval="" rc=0
    run_gh "$pout" "$perr" api --hostname "$FORGE_HOST" --jq "$JQ_PERM" \
      "repos/$REPO/collaborators/$login/permission" || rc=$?
    if [ "$rc" -eq 0 ] && [ -s "$pout" ]; then
      local lines=0 ln=""
      while IFS= read -r ln || [ -n "$ln" ]; do
        lines=$((lines + 1))
        pval="$ln"
      done <"$pout"
      if [ "$lines" -eq 1 ]; then
        case "$pval" in
          admin|write)
            PERM_STATUS="ok"
            PERM_VAL="$pval"
            PERM_CAN_WRITE="true"
            ;;
          *[!a-z]*|'')
            PERM_STATUS="error"
            PERM_ERR="malformed permission response"
            ;;
          *)
            PERM_STATUS="ok"
            PERM_VAL="$pval"
            PERM_CAN_WRITE="false"
            ;;
        esac
      else
        PERM_STATUS="error"
        PERM_ERR="malformed permission response"
      fi
    else
      PERM_STATUS="error"
      PERM_ERR="permission lookup failed"
    fi
  fi

  PC_KEY[PC_N]="$lc"
  PC_ST[PC_N]="$PERM_STATUS"
  PC_VAL[PC_N]="$PERM_VAL"
  PC_CW[PC_N]="$PERM_CAN_WRITE"
  PC_IB[PC_N]="$PERM_IS_BOT"
  PC_ERR[PC_N]="$PERM_ERR"
  PC_N=$((PC_N + 1))
}

emit_permissions_json() {
  local first=1 j=0 k=0 sp="" lc="" st="" val="" cw="" ib="" er=""
  printf '{'
  for ((j = 0; j < PS_N; j++)); do
    sp="${PS_SP[j]}"
    lc="${PS_LC[j]}"
    for ((k = 0; k < PC_N; k++)); do
      if [ "${PC_KEY[k]}" = "$lc" ]; then
        st="${PC_ST[k]}" val="${PC_VAL[k]}" cw="${PC_CW[k]}" ib="${PC_IB[k]}" er="${PC_ERR[k]}"
        if [ "$first" -eq 0 ]; then printf ','; fi
        first=0
        printf '%s:{"status":%s,"permission":%s,"can_write":%s,"is_bot":%s,"error":%s}' \
          "$(json_str "$sp")" \
          "$(json_str "$st")" \
          "$(json_str_or_null "$val")" \
          "$cw" \
          "$ib" \
          "$(json_str_or_null "$er")"
        break
      fi
    done
  done
  printf '}'
}

# Strict BWK awk JSON parser used for default-branch-health.json and
# worktree-sweep.out WORKTREE lines, avoiding any jq runtime dependency.
# Uses an 8 KB sliding window so 1 MB WORKTREE dirty records parse linearly.
IFS= read -r -d '' AWK_JSON_LIB <<'AWK' || true
function j_init(text) {
  JS = text
  JTOTAL = length(JS)
  JOFF = 1
  JBUF = substr(JS, 1, 8192)
  JLEN = length(JBUF)
  JPOS = 1
  JERR = ""
}
function j_refill() {
  if (JOFF + JLEN - 1 >= JTOTAL) return
  if (JLEN - JPOS > 2048) return
  JOFF += JPOS - 1
  JBUF = substr(JS, JOFF, 8192)
  JLEN = length(JBUF)
  JPOS = 1
}
function j_ws(   c) {
  while (1) {
    j_refill()
    if (JPOS > JLEN) break
    c = substr(JBUF, JPOS, 1)
    if (c == " " || c == "\t" || c == "\r" || c == "\n") JPOS++
    else break
  }
}
function j_fail(msg) {
  if (JERR == "") JERR = msg
  return 0
}
function j_parse_string(   c, out, hex, code, i) {
  j_refill()
  if (substr(JBUF, JPOS, 1) != "\"") return j_fail("expected string")
  JPOS++
  out = ""
  while (1) {
    j_refill()
    if (JPOS > JLEN) return j_fail("unterminated string")
    if (match(substr(JBUF, JPOS), /^[^"\\\n\r]+/)) {
      out = out substr(JBUF, JPOS, RLENGTH)
      JPOS += RLENGTH
      continue
    }
    c = substr(JBUF, JPOS, 1)
    if (c == "\"") { JPOS++; JVAL = out; return 1 }
    if (c == "\\") {
      JPOS++
      j_refill()
      if (JPOS > JLEN) return j_fail("unterminated escape")
      c = substr(JBUF, JPOS, 1)
      if (c == "\"" || c == "\\" || c == "/") { out = out c; JPOS++ }
      else if (c == "b") { out = out "\b"; JPOS++ }
      else if (c == "f") { out = out "\f"; JPOS++ }
      else if (c == "n") { out = out "\n"; JPOS++ }
      else if (c == "r") { out = out "\r"; JPOS++ }
      else if (c == "t") { out = out "\t"; JPOS++ }
      else if (c == "u") {
        j_refill()
        hex = substr(JBUF, JPOS + 1, 4)
        if (length(hex) != 4 || hex !~ /^[0-9a-fA-F]{4}$/) return j_fail("bad unicode escape")
        JPOS += 5
        code = 0
        for (i = 1; i <= 4; i++) {
          code = code * 16 + index("0123456789abcdef", tolower(substr(hex, i, 1))) - 1
        }
        if (code == 0) return j_fail("nul in json string")
        if (code >= 32 && code < 127) out = out sprintf("%c", code)
        else out = out "\\u" hex
      } else return j_fail("bad escape")
    } else {
      return j_fail("raw control in string")
    }
  }
}
function j_parse_number(   rest) {
  j_refill()
  rest = substr(JBUF, JPOS, 128)
  if (!match(rest, /^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?/)) return j_fail("bad number")
  JVAL = substr(rest, 1, RLENGTH)
  JPOS += RLENGTH
  return 1
}
function j_key(k) {
  gsub(/%/, "%25", k)
  gsub(/\./, "%2E", k)
  gsub(/\[/, "%5B", k)
  return k
}
function j_parse_value(prefix, store,   c, k, idx, sub_store) {
  j_ws()
  if (JPOS > JLEN) return j_fail("unexpected eof")
  c = substr(JBUF, JPOS, 1)
  if (c == "\"") {
    if (!j_parse_string()) return 0
    if (store) { JTYPE[prefix] = "string"; JDATA[prefix] = JVAL }
    return 1
  }
  if (c == "{") {
    JPOS++; j_ws()
    if (store) JTYPE[prefix] = "object"
    if (JPOS <= JLEN && substr(JBUF, JPOS, 1) == "}") { JPOS++; return 1 }
    while (1) {
      j_ws()
      if (!j_parse_string()) return 0
      k = j_key(JVAL)
      j_ws()
      if (JPOS > JLEN || substr(JBUF, JPOS, 1) != ":") return j_fail("expected :")
      JPOS++
      if (!j_parse_value(prefix == "" ? k : prefix "." k, store)) return 0
      j_ws()
      if (JPOS > JLEN) return j_fail("unexpected eof")
      c = substr(JBUF, JPOS, 1)
      if (c == ",") { JPOS++; continue }
      if (c == "}") { JPOS++; return 1 }
      return j_fail("expected , or }")
    }
  }
  if (c == "[") {
    JPOS++; j_ws()
    if (store) JTYPE[prefix] = "array"
    idx = 0
    sub_store = (store && prefix == "failed_checks") ? 1 : 0
    if (JPOS <= JLEN && substr(JBUF, JPOS, 1) == "]") {
      JPOS++
      if (store) JARR_LEN[prefix] = 0
      return 1
    }
    while (1) {
      if (!j_parse_value(prefix "[" idx "]", sub_store)) return 0
      idx++
      j_ws()
      if (JPOS > JLEN) return j_fail("unexpected eof")
      c = substr(JBUF, JPOS, 1)
      if (c == ",") { JPOS++; continue }
      if (c == "]") {
        JPOS++
        if (store) JARR_LEN[prefix] = idx
        return 1
      }
      return j_fail("expected , or ]")
    }
  }
  j_refill()
  if (substr(JBUF, JPOS, 4) == "true") {
    JPOS += 4
    if (store) { JTYPE[prefix] = "bool"; JDATA[prefix] = "true" }
    return 1
  }
  if (substr(JBUF, JPOS, 5) == "false") {
    JPOS += 5
    if (store) { JTYPE[prefix] = "bool"; JDATA[prefix] = "false" }
    return 1
  }
  if (substr(JBUF, JPOS, 4) == "null") {
    JPOS += 4
    if (store) { JTYPE[prefix] = "null"; JDATA[prefix] = "" }
    return 1
  }
  if (c == "-" || (c >= "0" && c <= "9")) {
    if (!j_parse_number()) return 0
    if (store) { JTYPE[prefix] = "number"; JDATA[prefix] = JVAL }
    return 1
  }
  return j_fail("unexpected token")
}
function j_parse(text) {
  delete JTYPE; delete JDATA; delete JARR_LEN
  j_init(text)
  if (!j_parse_value("", 1)) return 0
  j_ws()
  if (JPOS <= JLEN || JOFF + JLEN - 1 < JTOTAL) return j_fail("trailing tokens")
  return 1
}
function is_hex_sha_str(s) {
  return (length(s) == 40 || length(s) == 64) && s ~ /^[0-9a-fA-F]+$/
}
function j_esc(s) {
  gsub(/\\/, "\\\\", s)
  gsub(/"/, "\\\"", s)
  gsub(/\b/, "\\b", s)
  gsub(/\f/, "\\f", s)
  gsub(/\n/, "\\n", s)
  gsub(/\r/, "\\r", s)
  gsub(/\t/, "\\t", s)
  gsub(/\037/, " ", s)
  return s
}
function us_clean(s) {
  gsub(/[\r\n\037]/, " ", s)
  return s
}
AWK

ART_ISSUES=""
ART_OCC_PRS=""
ART_REPORT_PRS=""
ART_TRACKERS_DIR=""
ART_HEALTH=""
ART_SWEEP=""

DB_STATUS="skipped"
DB_BRANCH=""
DB_TIP=""
DB_FAILED_COMMIT=""
DB_FAILED_CHECKS_JSON="[]"
DB_FAILED_READ=""
DB_REASON=""

ISSUES_STATUS="skipped"
ISSUES_COMPLETE="false"
ISSUES_CAPPED="false"
ISSUES_COUNT="0"
ISSUES_LIMIT_USED="0"
ISSUES_HAS_REACTIONS="false"
ISSUES_ERROR=""

OCC_PRS_STATUS="skipped"
OCC_PRS_COMPLETE="false"
OCC_PRS_CAPPED="false"
OCC_PRS_COUNT="0"
OCC_PRS_LIMIT_USED="0"
OCC_PRS_DB_USED=""
OCC_PRS_ERROR=""
OCC_PRS_ITEMS_JSON="[]"

RPR_STATUS="skipped"
RPR_COMPLETE="false"
RPR_CAPPED="false"
RPR_ROLLUP_OMITTED="false"
RPR_HAS_PARTIAL_ROLLUPS="false"
RPR_COUNT="0"
RPR_LIMIT_USED="0"
RPR_ERROR=""
RPR_ITEMS_JSON="[]"

WT_STATUS="skipped"
WT_COMPLETE="false"
WT_PRIMARY_PATH=""
WT_ERROR=""
WT_ITEMS_JSON="[]"

SWEEP_STATUS="skipped"
SWEEP_REASON=""
SWEEP_CANDIDATES_JSON="[]"

TRACKERS_JSON='{"membership_complete":false,"verified":[],"unreadable":[],"malformed_labeled":[],"not_surveyed":[],"unknown_unit_trackers":[],"unreadable_tracker_units":[],"tracked_local_units":[],"outside_issue_numbers":[]}'

emit_summary() {
  local perms_json="" errors_json=""
  perms_json=$(emit_permissions_json)
  errors_json=$(join_json_array TOP_ERRORS)

  printf '{"schema":"standup-survey/v1","mode":%s,"repo":%s,"survey_at":%s,"workspace":%s,' \
    "$(json_str "$MODE")" \
    "$(json_str "$REPO_SPEC")" \
    "$(json_str "$SURVEY_AT")" \
    "$(json_str "$RUN_DIR")"

  printf '"artifacts":{"issues":%s,"occupancy_prs":%s,"report_prs":%s,"trackers_dir":%s,"default_branch_health":%s,"worktree_sweep":%s},' \
    "$(json_str_or_null "$ART_ISSUES")" \
    "$(json_str_or_null "$ART_OCC_PRS")" \
    "$(json_str_or_null "$ART_REPORT_PRS")" \
    "$(json_str_or_null "$ART_TRACKERS_DIR")" \
    "$(json_str_or_null "$ART_HEALTH")" \
    "$(json_str_or_null "$ART_SWEEP")"

  printf '"default_branch":{"status":%s,"branch":%s,"tip":%s,"failed_commit":%s,"failed_checks":%s,"failed_read":%s,"reason":%s},' \
    "$(json_str "$DB_STATUS")" \
    "$(json_str_or_null "$DB_BRANCH")" \
    "$(json_str_or_null "$DB_TIP")" \
    "$(json_str_or_null "$DB_FAILED_COMMIT")" \
    "$DB_FAILED_CHECKS_JSON" \
    "$(json_str_or_null "$DB_FAILED_READ")" \
    "$(json_str_or_null "$DB_REASON")"

  printf '"issues":{"status":%s,"complete":%s,"capped":%s,"count":%s,"limit_used":%s,"has_reactions":%s,"error":%s},' \
    "$(json_str "$ISSUES_STATUS")" \
    "$ISSUES_COMPLETE" \
    "$ISSUES_CAPPED" \
    "$ISSUES_COUNT" \
    "$ISSUES_LIMIT_USED" \
    "$ISSUES_HAS_REACTIONS" \
    "$(json_str_or_null "$ISSUES_ERROR")"

  printf '"trackers":%s,' "$TRACKERS_JSON"

  printf '"occupancy_prs":{"status":%s,"complete":%s,"capped":%s,"count":%s,"limit_used":%s,"default_branch_used":%s,"error":%s,"items":%s},' \
    "$(json_str "$OCC_PRS_STATUS")" \
    "$OCC_PRS_COMPLETE" \
    "$OCC_PRS_CAPPED" \
    "$OCC_PRS_COUNT" \
    "$OCC_PRS_LIMIT_USED" \
    "$(json_str_or_null "$OCC_PRS_DB_USED")" \
    "$(json_str_or_null "$OCC_PRS_ERROR")" \
    "$OCC_PRS_ITEMS_JSON"

  printf '"report_prs":{"status":%s,"complete":%s,"capped":%s,"rollup_omitted":%s,"has_partial_rollups":%s,"count":%s,"limit_used":%s,"error":%s,"items":%s},' \
    "$(json_str "$RPR_STATUS")" \
    "$RPR_COMPLETE" \
    "$RPR_CAPPED" \
    "$RPR_ROLLUP_OMITTED" \
    "$RPR_HAS_PARTIAL_ROLLUPS" \
    "$RPR_COUNT" \
    "$RPR_LIMIT_USED" \
    "$(json_str_or_null "$RPR_ERROR")" \
    "$RPR_ITEMS_JSON"

  printf '"worktrees":{"status":%s,"complete":%s,"primary_path":%s,"caller_dir":%s,"error":%s,"items":%s},' \
    "$(json_str "$WT_STATUS")" \
    "$WT_COMPLETE" \
    "$(json_str_or_null "$WT_PRIMARY_PATH")" \
    "$(json_str "$CALLER_DIR")" \
    "$(json_str_or_null "$WT_ERROR")" \
    "$WT_ITEMS_JSON"

  printf '"worktree_sweep":{"status":%s,"reason":%s,"candidates":%s},' \
    "$(json_str "$SWEEP_STATUS")" \
    "$(json_str_or_null "$SWEEP_REASON")" \
    "$SWEEP_CANDIDATES_JSON"

  printf '"permissions":%s,"errors":%s}\n' "$perms_json" "$errors_json"
}

if [ "${#EXTRA_LOGINS[@]}" -gt 0 ]; then
  for login in "${EXTRA_LOGINS[@]}"; do
    lookup_permission "$login" "false"
  done
fi

if [ "$MODE" = "permissions" ]; then
  emit_summary
  exit 0
fi

# ---------------------------------------------------------------------------
# 1. Default branch resolution / health
# ---------------------------------------------------------------------------
RESOLVED_DEFAULT_BRANCH=""

if [ "$MODE" = "full" ]; then
  if [ ! -x "$HEALTH_HELPER" ]; then
    DB_STATUS="unavailable"
    DB_REASON="default-branch-health.sh missing or not executable"
  else
    ART_HEALTH="$RUN_DIR/default-branch-health.json"
    health_rc=0
    "$HEALTH_HELPER" --repo "$REPO_SPEC" >"$ART_HEALTH" 2>"$TMPD/health.err" || health_rc=$?
    if [ "$health_rc" -eq 69 ]; then
      DB_STATUS="unavailable"
      DB_REASON=$(sanitize_err "$TMPD/health.err" "default-branch-health.sh prerequisite unavailable")
    else
      health_parsed="$TMPD/health.parsed"
      awk -v us="$US" -v expect_repo="$REPO_SPEC" -v rc="$health_rc" "$AWK_JSON_LIB"'
        { n++; line = $0 }
        END {
          if (n != 1 || !j_parse(line) || JTYPE[""] != "object") {
            print "BAD" us "malformed default-branch-health output"
            exit 0
          }
          if (JTYPE["repo"] != "string" || JDATA["repo"] != expect_repo) {
            print "BAD" us "default-branch-health repo mismatch"
            exit 0
          }
          if (JTYPE["status"] != "string") {
            print "BAD" us "default-branch-health missing status"
            exit 0
          }
          st = JDATA["status"]
          br = ""
          if (JTYPE["branch"] == "string" && length(JDATA["branch"]) > 0) {
            br = us_clean(JDATA["branch"])
            if (br ~ /(^\/|\/$|\/\/|^\.\.?$|(^\.\.?\/)|(\/\.\.?$)|(\/\.\.?\/))/) {
              print "BAD" us "bad branch path segment"; exit 0
            }
          } else if (JTYPE["branch"] != "null") { print "BAD" us "bad branch field"; exit 0 }
          tip = ""
          if (JTYPE["tip"] == "string" && is_hex_sha_str(JDATA["tip"])) tip = JDATA["tip"]
          else if (JTYPE["tip"] != "null") { print "BAD" us "bad tip field"; exit 0 }
          fc = ""
          if (JTYPE["failed_commit"] == "string" && is_hex_sha_str(JDATA["failed_commit"])) fc = JDATA["failed_commit"]
          else if (JTYPE["failed_commit"] != "null") { print "BAD" us "bad failed_commit field"; exit 0 }
          fr = ""
          if (JTYPE["failed_read"] == "string" && length(JDATA["failed_read"]) > 0) fr = us_clean(JDATA["failed_read"])
          else if (JTYPE["failed_read"] != "null") { print "BAD" us "bad failed_read field"; exit 0 }
          if (JTYPE["failed_checks"] != "array" || JTYPE["read"] != "array") {
            print "BAD" us "bad array field"; exit 0
          }
          checks = "["
          for (i = 0; i < JARR_LEN["failed_checks"]; i++) {
            k = "failed_checks[" i "]"
            if (JTYPE[k] != "string") { print "BAD" us "bad failed_checks item"; exit 0 }
            if (i > 0) checks = checks ","
            checks = checks "\"" j_esc(JDATA[k]) "\""
          }
          checks = checks "]"
          if (rc == 0) {
            if ((st == "red" || st == "running" || st == "passed" || st == "no-checks") && br != "" && tip != "") {
              print "OK" us st us br us tip us fc us checks us fr
            } else {
              print "UNREADABLE" us br us tip us fr us "unexpected status or missing branch/tip"
            }
          } else if (rc == 4 && st == "read-failed") {
            print "UNREADABLE" us br us tip us fr us "read-failed"
          } else {
            print "BAD" us "default-branch-health exited " rc
          }
        }
      ' "$ART_HEALTH" >"$health_parsed"

      IFS="$US" read -r hkind hf1 hf2 hf3 hf4 hf5 hf6 <"$health_parsed"
      case "$hkind" in
        OK)
          DB_STATUS="$hf1"
          DB_BRANCH="$hf2"
          DB_TIP="$hf3"
          DB_FAILED_COMMIT="$hf4"
          DB_FAILED_CHECKS_JSON="$hf5"
          DB_FAILED_READ="$hf6"
          RESOLVED_DEFAULT_BRANCH="$DB_BRANCH"
          ;;
        UNREADABLE)
          DB_STATUS="unreadable"
          DB_BRANCH="$hf1"
          DB_TIP="$hf2"
          DB_FAILED_COMMIT=""
          DB_FAILED_CHECKS_JSON="[]"
          DB_FAILED_READ="$hf3"
          DB_REASON="${hf4:-default-branch health unreadable}"
          RESOLVED_DEFAULT_BRANCH="$DB_BRANCH"
          ;;
        *)
          DB_STATUS="unreadable"
          DB_BRANCH=""
          DB_TIP=""
          DB_FAILED_COMMIT=""
          DB_FAILED_CHECKS_JSON="[]"
          DB_FAILED_READ=""
          DB_REASON="${hf1:-default-branch health unreadable}"
          ;;
      esac
    fi
  fi
else
  if [ -n "$DEFAULT_BRANCH_OPT" ]; then
    RESOLVED_DEFAULT_BRANCH="$DEFAULT_BRANCH_OPT"
    DB_BRANCH="$DEFAULT_BRANCH_OPT"
  else
    JQ_DEF_BRANCH='if (type == "object") and (.default_branch | type == "string") and (.default_branch | length > 0) and (.default_branch | explode | any(. < 32) | not) then .default_branch else error("bad default_branch") end'
    db_rc=0
    run_gh "$TMPD/defbranch.out" "$TMPD/defbranch.err" api --hostname "$FORGE_HOST" \
      --jq "$JQ_DEF_BRANCH" "repos/$REPO" || db_rc=$?
    if [ "$db_rc" -eq 0 ] && [ -s "$TMPD/defbranch.out" ]; then
      db_lines=0 db_val=""
      while IFS= read -r line || [ -n "$line" ]; do
        db_lines=$((db_lines + 1))
        db_val="$line"
      done <"$TMPD/defbranch.out"
      if [ "$db_lines" -eq 1 ] && [ -n "$db_val" ]; then
        RESOLVED_DEFAULT_BRANCH="$db_val"
        DB_BRANCH="$db_val"
      else
        add_error "default branch read returned malformed output"
      fi
    else
      add_error "default branch read failed; scanning all open PR bodies for close keywords"
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 2. List open issues (with limit-raise retry; stop with exit 4 on failure)
# ---------------------------------------------------------------------------
ISSUE_FIELDS="number,title,body,labels,author,createdAt"
if [ "$MODE" = "fixit" ]; then
  ISSUE_FIELDS="number,title,body,labels,author,createdAt,reactionGroups"
  ISSUES_HAS_REACTIONS="true"
fi

JQ_ISSUES='
if (type != "array") then error("issues not array") else . end
| tojson,
  "META\u001f\(length)",
  (.[] |
    if (type != "object")
      or (.number | type != "number")
      or ((.number | tostring) | test("^[1-9][0-9]*$") | not)
      or (.title | type != "string")
      or (.title | contains("\u0000"))
      or ((.body != null) and (.body | type != "string"))
      or ((.body // "") | contains("\u0000"))
      or (.labels | type != "array")
      or ((.labels | all((type == "object") and (.name | type == "string"))) | not)
      or ((.author != null) and (.author | type != "object"))
      or ((.author != null) and ((.author.login != null) and ((.author.login | type != "string") or (.author.login | explode | any(. < 32)))))
      or (.createdAt | type != "string")
    then error("bad issue item")
    else
      "ISSUE\u001f\(.number)\u001f\(.author.login // "")\u001f\(if .author == null then "null" elif (.author.is_bot == true) then "bot" else "user" end)\u001f\((.labels | any(.name == "tracker")) | tostring)\u001f\(.title | explode | map(if . < 32 then 32 else . end) | implode)",
      ((.body // "") | split("\n")[] | "B\t" + .),
      "END_ISSUE\u001f\(.number)"
    end
  ),
  "END\u001f\(length)"
'

ISSUES_STREAM="$TMPD/issues.stream"
ISSUES_RECORDS="$TMPD/issues.records"
ART_ISSUES="$RUN_DIR/issues.json"

issue_ok=0
for limit in 1000 2000 4000 8000 16000; do
  ISSUES_LIMIT_USED="$limit"
  gh_rc=0
  run_gh "$ISSUES_STREAM" "$TMPD/issues.err" issue list --repo "$REPO_SPEC" \
    --state open --limit "$limit" --json "$ISSUE_FIELDS" --jq "$JQ_ISSUES" || gh_rc=$?
  if [ "$gh_rc" -ne 0 ] || [ ! -s "$ISSUES_STREAM" ]; then
    ISSUES_STATUS="error"
    ISSUES_COMPLETE="false"
    ISSUES_ERROR=$(sanitize_err "$TMPD/issues.err" "gh issue list failed")
    add_error "issues: $ISSUES_ERROR"
    rm -f "$ART_ISSUES"
    ART_ISSUES=""
    emit_summary
    exit 4
  fi

  head -n 1 "$ISSUES_STREAM" >"$ART_ISSUES"
  tail -n +2 "$ISSUES_STREAM" >"$ISSUES_RECORDS"

  meta_line=$(head -n 1 "$ISSUES_RECORDS")
  end_line=$(tail -n 1 "$ISSUES_RECORDS")
  cnt=""
  case "$meta_line" in
    META"$US"*) cnt="${meta_line#META$US}" ;;
  esac
  if [ -z "$cnt" ] || [ "$end_line" != "END${US}${cnt}" ]; then
    ISSUES_STATUS="error"
    ISSUES_COMPLETE="false"
    ISSUES_ERROR="malformed or truncated issues output"
    add_error "issues: $ISSUES_ERROR"
    emit_summary
    exit 4
  fi
  case "$cnt" in
    ''|*[!0-9]*)
      ISSUES_STATUS="error"
      ISSUES_COMPLETE="false"
      ISSUES_ERROR="invalid issue count"
      add_error "issues: $ISSUES_ERROR"
      emit_summary
      exit 4
      ;;
  esac

  ISSUES_COUNT="$cnt"
  if [ "$cnt" -lt "$limit" ]; then
    issue_ok=1
    break
  fi
done

if [ "$issue_ok" -ne 1 ]; then
  ISSUES_STATUS="capped"
  ISSUES_COMPLETE="false"
  ISSUES_CAPPED="true"
  ISSUES_ERROR="open issue list reached max limit $ISSUES_LIMIT_USED"
  add_error "issues: $ISSUES_ERROR"
  emit_summary
  exit 4
fi

ISSUES_STATUS="ok"
ISSUES_COMPLETE="true"
ISSUES_CAPPED="false"

# ---------------------------------------------------------------------------
# 3. Content-based tracker detection and ## Units extraction in BWK awk
# ---------------------------------------------------------------------------
IFS= read -r -d '' AWK_SCAN_ISSUES <<'AWK' || true
function last_index(s, t,   p, q) {
  p = 0
  while ((q = index(substr(s, p + 1), t)) > 0) p += q
  return p
}
function open_comment(t) {
  return last_index(t, "<!--") > last_index(t, "-->")
}
function strip_inline_code(s,   out, p, q, q2, len) {
  out = ""; len = length(s); p = 1
  while (p <= len) {
    q = index(substr(s, p), "`")
    if (q == 0) { out = out substr(s, p); break }
    out = out substr(s, p, q - 1)
    p = p + q
    q2 = index(substr(s, p), "`")
    if (q2 == 0) { out = out "`" substr(s, p); break }
    p = p + q2
  }
  return out
}
function valid_issue_num(s) {
  return length(s) >= 1 && length(s) <= 15 && s ~ /^[1-9][0-9]*$/
}
function strip_inline_comments_safe(s,   out, p, q) {
  out = ""
  while (length(s) > 0) {
    p = index(s, "<!--")
    if (p == 0) { out = out s; break }
    q = index(substr(s, p + 4), "-->")
    if (q == 0) { out = out s; break }
    out = out substr(s, 1, p - 1) " "
    s = substr(s, p + 4 + q + 2)
  }
  return out
}
function extract_local_refs(line, seen, out_arr,   s, before, after, ref, prefix, num, url_host, url_repo, rest) {
  s = strip_inline_comments_safe(strip_inline_code(line))
  while (match(s, /https?:\/\/[A-Za-z0-9.-]+\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/issues\/[1-9][0-9]*/)) {
    after = substr(s, RSTART + RLENGTH, 1)
    ref = substr(s, RSTART, RLENGTH)
    s = substr(s, 1, RSTART - 1) " " substr(s, RSTART + RLENGTH)
    if (after ~ /[A-Za-z0-9_]/) continue
    sub(/^https?:\/\//, "", ref)
    url_host = tolower(substr(ref, 1, index(ref, "/") - 1))
    rest = substr(ref, index(ref, "/") + 1)
    url_repo = tolower(substr(rest, 1, index(rest, "/issues/") - 1))
    num = substr(rest, index(rest, "/issues/") + 8)
    if (!valid_issue_num(num)) continue
    if (url_host == host_lc && url_repo == repo_lc) {
      if (!(num in seen)) { seen[num] = 1; out_arr[++UCOUNT] = num }
    } else {
      FOREIGN_SEEN++
    }
  }
  while (match(s, /[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+#[1-9][0-9]*/)) {
    before = RSTART > 1 ? substr(s, RSTART - 1, 1) : ""
    after = substr(s, RSTART + RLENGTH, 1)
    ref = substr(s, RSTART, RLENGTH)
    s = substr(s, 1, RSTART - 1) " " substr(s, RSTART + RLENGTH)
    if (before ~ /[A-Za-z0-9_.-\/]/ || after ~ /[A-Za-z0-9_]/) continue
    prefix = tolower(substr(ref, 1, index(ref, "#") - 1))
    num = substr(ref, index(ref, "#") + 1)
    if (!valid_issue_num(num)) continue
    if (prefix == repo_lc) {
      if (!(num in seen)) { seen[num] = 1; out_arr[++UCOUNT] = num }
    } else {
      FOREIGN_SEEN++
    }
  }
  while (match(s, /#[1-9][0-9]*/)) {
    before = RSTART > 1 ? substr(s, RSTART - 1, 1) : ""
    after = substr(s, RSTART + RLENGTH, 1)
    ref = substr(s, RSTART, RLENGTH)
    s = substr(s, 1, RSTART - 1) " " substr(s, RSTART + RLENGTH)
    if (before ~ /[A-Za-z0-9_.-\/]/ || after ~ /[A-Za-z0-9_]/) continue
    num = substr(ref, 2)
    if (!valid_issue_num(num)) continue
    if (!(num in seen)) { seen[num] = 1; out_arr[++UCOUNT] = num }
  }
}
function check_mermaid_flowchart(a, b,   i, ln, in_fm, in_dir, seen_nonblank, p) {
  in_fm = 0; in_dir = 0; seen_nonblank = 0
  for (i = a; i <= b; i++) {
    ln = B[i]
    if (in_fm) {
      if (ln ~ /^[ \t]*---[ \t]*$/) in_fm = 0
      continue
    }
    if (in_dir) {
      p = index(ln, "}%%")
      if (p > 0) {
        in_dir = 0
        ln = substr(ln, p + 3)
        if (ln ~ /^[ \t]*$/) continue
      } else {
        continue
      }
    }
    if (ln ~ /^[ \t]*$/) continue
    if (!seen_nonblank && ln ~ /^[ \t]*---[ \t]*$/) {
      seen_nonblank = 1
      in_fm = 1
      continue
    }
    seen_nonblank = 1
    while (ln ~ /^[ \t]*%%\{/) {
      p = index(ln, "}%%")
      if (p == 0) { in_dir = 1; ln = ""; break }
      ln = substr(ln, p + 3)
    }
    if (in_dir || ln ~ /^[ \t]*$/) continue
    if (ln ~ /^[ \t]*%%/) continue
    if (ln ~ /^[ \t]*flowchart(-[A-Za-z0-9_-]+)?([ \t]|$)/) return 1
    return 0
  }
  return 0
}
function analyze_issue(   i, ln, k, run, in_comment, fchar, flen, in_mermaid, mstart, has_mermaid, has_units, in_units, info, tok, ulist, j, uknown, useen, uarr, close_before_blank, close_seen, pref_vis) {
  in_comment = 0; fchar = ""; flen = 0; in_mermaid = 0; mstart = 0
  has_mermaid = 0; has_units = 0; in_units = 0
  UCOUNT = 0; FOREIGN_SEEN = 0
  delete useen; delete uarr; delete close_before_blank

  # Precompute in O(nlines) whether a closing --> appears before the next blank line.
  close_seen = 0
  for (i = nlines; i >= 1; i--) {
    ln = B[i]
    sub(/\r$/, "", ln)
    B[i] = ln
    close_before_blank[i] = close_seen
    if (ln ~ /^[ \t]*$/) close_seen = 0
    else if (index(ln, "-->") > 0) close_seen = 1
  }

  for (i = 1; i <= nlines; i++) {
    ln = B[i]
    match(ln, /^ */); k = RLENGTH
    run = substr(ln, k + 1); sub(/[ \t]+$/, "", run)

    if (fchar != "") {
      if (k <= 3 && run ~ /^(`+|~+)$/ && substr(run, 1, 1) == fchar && length(run) >= flen) {
        if (in_mermaid && !has_mermaid) {
          if (check_mermaid_flowchart(mstart, i - 1)) has_mermaid = 1
        }
        fchar = ""; flen = 0; in_mermaid = 0
      }
      continue
    }

    if (in_comment == 1) {
      if (index(ln, "-->") > 0) {
        if (!open_comment(ln)) in_comment = 0
      }
      continue
    }
    if (in_comment == 2) {
      if (ln ~ /^[ \t]*$/) { in_comment = 0; continue }
      if (index(ln, "-->") > 0) {
        if (!open_comment(ln)) in_comment = 0
      }
      continue
    }

    if (k <= 3 && substr(run, 1, 4) == "<!--") {
      if (open_comment(ln)) in_comment = 1
      continue
    }

    if (k <= 3 && substr(run, 1, 1) != ">" && open_comment(strip_inline_code(ln))) {
      if (close_before_blank[i]) {
        if (in_units) {
          pref_vis = substr(ln, 1, last_index(ln, "<!--") - 1)
          if (pref_vis ~ /[^ \t]/) extract_local_refs(pref_vis, useen, uarr)
        }
        in_comment = 2
        continue
      }
    }

    if (k <= 3 && match(run, /^(```+|~~~+)/)) {
      flen = RLENGTH
      fchar = substr(run, 1, 1)
      info = substr(run, flen + 1)
      if (fchar == "`" && index(info, "`") > 0) {
        fchar = ""; flen = 0
      } else {
        sub(/^[ \t]+/, "", info)
        tok = info
        sub(/[ \t].*$/, "", tok)
        if (tolower(tok) == "mermaid") {
          in_mermaid = 1
          mstart = i + 1
        } else {
          in_mermaid = 0
        }
        continue
      }
    }

    if (k <= 3 && substr(run, 1, 1) != ">") {
      if (run ~ /^##[ \t]+Units([ \t]+#+)?$/) {
        has_units = 1
        in_units = 1
        continue
      }
      if (in_units && run ~ /^#{1,2}[ \t]+/) {
        in_units = 0
      }
    }

    if (in_units) {
      if (ln ~ /[^ \t]/ && !(k <= 3 && run ~ /^###[ \t]+/)) {
        extract_local_refs(ln, useen, uarr)
      }
    }
  }

  if (in_mermaid && !has_mermaid) {
    if (check_mermaid_flowchart(mstart, nlines)) has_mermaid = 1
  }

  uknown = (has_units && (UCOUNT > 0 || FOREIGN_SEEN > 0)) ? 1 : 0

  ulist = ""
  for (j = 1; j <= UCOUNT; j++) {
    if (j > 1) ulist = ulist ","
    ulist = ulist uarr[j]
  }

  print cur_num us cur_author us cur_akind us cur_labeled us (has_mermaid && has_units ? 1 : 0) us has_units us uknown us ulist us cur_title
}
index($0, "ISSUE" us) == 1 {
  split($0, f, us)
  cur_num = f[2]
  cur_author = f[3]
  cur_akind = f[4]
  cur_labeled = f[5]
  cur_title = f[6]
  nlines = 0
  in_issue = 1
  next
}
/^B\t/ && in_issue {
  nlines++
  B[nlines] = substr($0, 3)
  next
}
index($0, "END_ISSUE" us) == 1 && in_issue {
  analyze_issue()
  in_issue = 0
  next
}
AWK

ISSUES_SCANNED="$TMPD/issues.scanned.usv"
awk -v us="$US" -v host_lc="$HOST_LC" -v repo_lc="$REPO_LC" "$AWK_SCAN_ISSUES" "$ISSUES_RECORDS" >"$ISSUES_SCANNED"

NAMED_TRACKERS_FILE="$TMPD/named_trackers.txt"
: >"$NAMED_TRACKERS_FILE"
if [ "${#NAMED_TRACKERS[@]}" -gt 0 ]; then
  for tnum in "${NAMED_TRACKERS[@]}"; do
    if ! grep -qx "$tnum" "$NAMED_TRACKERS_FILE"; then
      printf '%s\n' "$tnum" >>"$NAMED_TRACKERS_FILE"
    fi
  done
fi

COMMENT_TRACKERS_FILE="$TMPD/comment_trackers.txt"
: >"$COMMENT_TRACKERS_FILE"
if [ "${#COMMENT_TRACKERS[@]}" -gt 0 ]; then
  for cspec in "${COMMENT_TRACKERS[@]}"; do
    if ! grep -qx "$cspec" "$COMMENT_TRACKERS_FILE"; then
      printf '%s\n' "$cspec" >>"$COMMENT_TRACKERS_FILE"
    fi
  done
fi

VERIFIED_QUEUE="$TMPD/verified.usv"
UNREADABLE_FILE="$TMPD/unreadable.usv"
MALFORMED_FILE="$TMPD/malformed.usv"
NOT_SURVEYED_FILE="$TMPD/not_surveyed.usv"
OPEN_ISSUE_NUMS="$TMPD/open_issue_nums.txt"
: >"$VERIFIED_QUEUE"
: >"$UNREADABLE_FILE"
: >"$MALFORMED_FILE"
: >"$NOT_SURVEYED_FILE"
: >"$OPEN_ISSUE_NUMS"

SEEN_NAMED_FILE="$TMPD/seen_named.txt"
: >"$SEEN_NAMED_FILE"

while IFS="$US" read -r inum iauthor iakind ilabeled icontent ihas_units iuknown iulist ititle; do
  [ -n "$inum" ] || continue
  printf '%s\n' "$inum" >>"$OPEN_ISSUE_NUMS"

  is_named=0
  if [ -s "$NAMED_TRACKERS_FILE" ] && grep -qx "$inum" "$NAMED_TRACKERS_FILE"; then
    is_named=1
    printf '%s\n' "$inum" >>"$SEEN_NAMED_FILE"
  fi

  if [ "$is_named" -eq 1 ]; then
    printf 'issue%s%s%s%s%s%s%s%s%snamed%s%s%s%s\n' \
      "$US" "$inum" "$US" "" "$US" "$iauthor" "$US" "$ititle" "$US" "$US" "$iuknown" "$US" "$iulist" \
      >>"$VERIFIED_QUEUE"
  elif [ "$icontent" = "1" ]; then
    bot_hint="false"
    [ "$iakind" = "bot" ] && bot_hint="true"
    lookup_permission "$iauthor" "$bot_hint"
    if [ "$PERM_CAN_WRITE" = "true" ]; then
      printf 'issue%s%s%s%s%s%s%s%s%sauthor_permission%s%s%s%s\n' \
        "$US" "$inum" "$US" "" "$US" "$iauthor" "$US" "$ititle" "$US" "$US" "$iuknown" "$US" "$iulist" \
        >>"$VERIFIED_QUEUE"
    elif [ "$PERM_STATUS" = "error" ] || [ "$PERM_STATUS" = "invalid_login" ] || [ "$PERM_STATUS" = "null_account" ] || [ "$PERM_IS_BOT" = "true" ] || [ "$ilabeled" = "true" ]; then
      ureason=""
      if [ "$PERM_STATUS" = "error" ]; then
        ureason="author permission lookup failed ($PERM_ERR)"
      elif [ "$PERM_STATUS" = "null_account" ]; then
        ureason="tracker author is null"
      elif [ "$PERM_STATUS" = "invalid_login" ]; then
        ureason="tracker author login is invalid"
      elif [ "$PERM_IS_BOT" = "true" ]; then
        ureason="tracker author is a bot ($iauthor)"
      else
        ureason="labeled tracker opened by non-writer (@$iauthor, ${PERM_VAL:-$PERM_STATUS})"
      fi
      printf 'issue%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
        "$US" "$inum" "$US" "" "$US" "$iauthor" "$US" "$ititle" "$US" "$ureason" "$US" "" "$US" "$iuknown" "$US" "$iulist" "$US" "" "$US" "" \
        >>"$UNREADABLE_FILE"
    else
      nreason="author cannot write here (${PERM_VAL:-$PERM_STATUS})"
      printf '%s%s%s%s%s%s%s%s%s\n' \
        "$inum" "$US" "$iauthor" "$US" "${PERM_VAL:-$PERM_STATUS}" "$US" "$nreason" "$US" "$ititle" \
        >>"$NOT_SURVEYED_FILE"
    fi
  elif [ "$ilabeled" = "true" ]; then
    printf '%s%s%s%s%s%s%s%s%s\n' \
      "$inum" "$US" "$iauthor" "$US" "$iuknown" "$US" "$iulist" "$US" "$ititle" \
      >>"$MALFORMED_FILE"
  fi
done <"$ISSUES_SCANNED"

while IFS= read -r tnum; do
  [ -n "$tnum" ] || continue
  if ! grep -qx "$tnum" "$SEEN_NAMED_FILE"; then
    printf 'issue%s%s%s%s%s%s%s%s%snamed%s0%s\n' \
      "$US" "$tnum" "$US" "" "$US" "" "$US" "" "$US" "$US" "$US" >>"$VERIFIED_QUEUE"
  fi
done <"$NAMED_TRACKERS_FILE"

while IFS= read -r cspec; do
  [ -n "$cspec" ] || continue
  ct_issue="${cspec%%:*}"
  ct_id="${cspec#*:}"
  printf 'comment%s%s%s%s%s%s%s%s%snamed%s0%s\n' \
    "$US" "$ct_issue" "$US" "$ct_id" "$US" "" "$US" "" "$US" "$US" "$US" >>"$VERIFIED_QUEUE"
done <"$COMMENT_TRACKERS_FILE"

# ---------------------------------------------------------------------------
# 4. Concurrent tracker-refresh.sh execution (full and recheck modes only)
# ---------------------------------------------------------------------------
VERIFIED_FINAL="$TMPD/verified_final.usv"
: >"$VERIFIED_FINAL"

if [ "$MODE" = "full" ] || [ "$MODE" = "recheck" ]; then
  if [ -s "$VERIFIED_QUEUE" ]; then
    ART_TRACKERS_DIR="$RUN_DIR/trackers"
    mkdir -p "$ART_TRACKERS_DIR"
    chmod 700 "$ART_TRACKERS_DIR" || true

    VQ_KIND=() VQ_ISSUE=() VQ_CID=() VQ_AUTHOR=() VQ_TITLE=() VQ_TRUST=() VQ_UKNOWN=() VQ_ULIST=()
    VQ_MD=() VQ_ERR=() VQ_RC=()
    vq_n=0

    while IFS="$US" read -r k issue cid author title trust uknown ulist; do
      [ -n "$k" ] || continue
      VQ_KIND[vq_n]="$k"
      VQ_ISSUE[vq_n]="$issue"
      VQ_CID[vq_n]="$cid"
      VQ_AUTHOR[vq_n]="$author"
      VQ_TITLE[vq_n]="$title"
      VQ_TRUST[vq_n]="$trust"
      VQ_UKNOWN[vq_n]="$uknown"
      VQ_ULIST[vq_n]="$ulist"
      if [ "$k" = "comment" ]; then
        VQ_MD[vq_n]="$ART_TRACKERS_DIR/${issue}-${cid}.md"
        VQ_ERR[vq_n]="$ART_TRACKERS_DIR/${issue}-${cid}.err"
      else
        VQ_MD[vq_n]="$ART_TRACKERS_DIR/${issue}.md"
        VQ_ERR[vq_n]="$ART_TRACKERS_DIR/${issue}.err"
      fi
      vq_n=$((vq_n + 1))
    done <"$VERIFIED_QUEUE"

    idx=0
    while [ "$idx" -lt "$vq_n" ]; do
      wave_end=$((idx + MAX_JOBS))
      [ "$wave_end" -le "$vq_n" ] || wave_end="$vq_n"
      PIDS=()
      for ((w = idx; w < wave_end; w++)); do
        if [ "${VQ_KIND[w]}" = "comment" ]; then
          "$TRACKER_REFRESH" --repo "$REPO_SPEC" --issue "${VQ_ISSUE[w]}" --comment "${VQ_CID[w]}" \
            >"${VQ_MD[w]}" 2>"${VQ_ERR[w]}" &
        else
          "$TRACKER_REFRESH" --repo "$REPO_SPEC" --issue "${VQ_ISSUE[w]}" \
            >"${VQ_MD[w]}" 2>"${VQ_ERR[w]}" &
        fi
        PIDS[w]=$!
      done
      for ((w = idx; w < wave_end; w++)); do
        wrc=0
        wait "${PIDS[w]}" || wrc=$?
        VQ_RC[w]="$wrc"
      done
      idx="$wave_end"
    done

    for ((w = 0; w < vq_n; w++)); do
      if [ "${VQ_RC[w]}" -eq 69 ]; then
        echo "standup-survey.sh: tracker-refresh.sh exited 69 (missing prerequisite)" >&2
        exit 69
      fi
    done
    for ((w = 0; w < vq_n; w++)); do
      if [ "${VQ_RC[w]}" -eq 64 ]; then
        echo "standup-survey.sh: tracker-refresh.sh exited 64 (usage error)" >&2
        exit 64
      fi
    done

    IFS= read -r -d '' AWK_PARSE_REFRESHED <<'AWK' || true
    function last_index(s, t,   p, q) {
      p = 0
      while ((q = index(substr(s, p + 1), t)) > 0) p += q
      return p
    }
    function open_comment(t) { return last_index(t, "<!--") > last_index(t, "-->") }
    {
      ln = $0; sub(/\r$/, "", ln)
      match(ln, /^ */); k = RLENGTH
      run = substr(ln, k + 1); sub(/[ \t]+$/, "", run)
      if (fchar != "") {
        if (k <= 3 && run ~ /^(`+|~+)$/ && substr(run, 1, 1) == fchar && length(run) >= flen) {
          fchar = ""; flen = 0
        }
        next
      }
      if (in_comment) {
        if (index(ln, "-->") > 0 && !open_comment(ln)) in_comment = 0
        next
      }
      if (k <= 3 && substr(run, 1, 4) == "<!--") {
        if (open_comment(ln)) in_comment = 1
        next
      }
      if (k <= 3 && match(run, /^(```+|~~~+)/)) {
        flen = RLENGTH; fchar = substr(run, 1, 1)
        if (fchar == "`" && index(substr(run, flen + 1), "`") > 0) { fchar = ""; flen = 0 }
        else next
      }
      if (k <= 3 && substr(run, 1, 1) != ">") {
        if (run ~ /^##[ \t]+Units([ \t]+#+)?$/) { in_units = 1; has_units = 1; next }
        if (in_units && run ~ /^#{1,2}[ \t]+/) { in_units = 0; next }
      }
      if (!in_units) next
      if (ln ~ /^- \[[ xX]\] (#[1-9][0-9]*|[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+#[1-9][0-9]*)[ \t]*$/) {
        ref = substr(ln, 7); sub(/[ \t]+$/, "", ref)
        if (substr(ref, 1, 1) == "#") {
          num = substr(ref, 2)
          if (length(num) > 15) next
          total++
          if (substr(ln, 4, 1) != " ") ticked++
          if (!(num in lseen)) { lseen[num] = 1; llist = (llist == "" ? num : llist "," num) }
        } else {
          pref = tolower(substr(ref, 1, index(ref, "#") - 1))
          num = substr(ref, index(ref, "#") + 1)
          if (length(num) > 15) next
          total++
          if (substr(ln, 4, 1) != " ") ticked++
          if (pref == repo_lc) {
            if (!(num in lseen)) { lseen[num] = 1; llist = (llist == "" ? num : llist "," num) }
          } else {
            if (!(ref in fseen)) { fseen[ref] = 1; flist = (flist == "" ? ref : flist "," ref) }
          }
        }
      }
    }
    END {
      printf "%d%s%d%s%d%s%s%s%s\n", (has_units && total > 0 ? 1 : 0), us, total + 0, us, ticked + 0, us, llist, us, flist
    }
AWK

    IFS= read -r -d '' AWK_PARSE_OK_LINE <<'AWK' || true
    {
      ln = $0; sub(/\r$/, "", ln); gsub(/\037/, " ", ln)
      if (ln ~ /[^ \t]/) last = ln
    }
    END {
      if (last !~ /^tracker-refresh\.sh: OK (changed|unchanged); ticked .+; double-bordered .+; startable now .+$/) {
        print "BAD" us last
        exit 0
      }
      rest = last
      sub(/^tracker-refresh\.sh: OK /, "", rest)
      changed = (index(rest, "changed;") == 1) ? "true" : "false"
      sub(/^(changed|unchanged); ticked /, "", rest)
      p = index(rest, "; double-bordered ")
      if (p == 0) { print "BAD" us last; exit 0 }
      ticked = substr(rest, 1, p - 1)
      rest = substr(rest, p + 18)
      p = index(rest, "; startable now ")
      if (p == 0) { print "BAD" us last; exit 0 }
      bordered = substr(rest, 1, p - 1)
      rest = substr(rest, p + 16)
      p = index(rest, "; left ")
      if (p > 0) {
        startable = substr(rest, 1, p - 1)
        left = substr(rest, p + 7)
      } else {
        startable = rest
        left = ""
      }
      sunits = ""
      sreason = ""
      if (startable ~ /^([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)?#[1-9][0-9]*($|[ \t,(])/) {
        rem = startable
        ok_units = 1
        while (rem != "") {
          sub(/^[ \t]+/, "", rem)
          if (!match(rem, /^([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)?#[1-9][0-9]*/)) { ok_units = 0; break }
          ref = substr(rem, 1, RLENGTH)
          sunits = (sunits == "" ? ref : sunits "," ref)
          rem = substr(rem, RLENGTH + 1)
          sub(/^[ \t]+/, "", rem)
          if (substr(rem, 1, 1) == "(") {
            depth = 0; pi = 1; plen = length(rem)
            while (pi <= plen) {
              ch = substr(rem, pi, 1)
              if (ch == "(") depth++
              else if (ch == ")") { depth--; if (depth == 0) break }
              pi++
            }
            if (depth != 0) { ok_units = 0; break }
            rem = substr(rem, pi + 1)
            sub(/^[ \t]+/, "", rem)
          }
          if (rem == "") break
          if (substr(rem, 1, 1) != ",") { ok_units = 0; break }
          rem = substr(rem, 2)
        }
        if (!ok_units) { sunits = ""; sreason = startable }
      } else {
        sreason = startable
      }
      print "OK" us changed us ticked us bordered us startable us sunits us sreason us left
    }
AWK

    # Recover ## Units from raw forge text when an unreadable tracker's body
    # was not in issues.json (such as a comment tracker or closed named tracker).
    recover_units_from_forge() {
      local kind="$1" issue="$2" cid="$3" endpoint="" r_out="$TMPD/rec.out" r_err="$TMPD/rec.err" r_rec="$TMPD/rec.records" r_scan="$TMPD/rec.scan" rc=0
      REC_UKNOWN="0" REC_ULIST=""
      if [ "$kind" = "comment" ]; then
        endpoint="repos/$REPO/issues/comments/$cid"
      else
        endpoint="repos/$REPO/issues/$issue"
      fi
      run_gh "$r_out" "$r_err" api --hostname "$FORGE_HOST" \
        --jq 'if (type == "object") and ((.body == null) or (.body | type == "string")) and (((.body // "") | contains("\u0000")) | not) then ((.body // "") | split("\n")[] | "B\t" + .) else error("bad body") end' \
        "$endpoint" || rc=$?
      [ "$rc" -eq 0 ] || return 0
      {
        printf 'ISSUE%s%s%s%s%suser%sfalse%s\n' "$US" "$issue" "$US" "" "$US" "$US" "$US"
        cat "$r_out"
        printf 'END_ISSUE%s%s\n' "$US" "$issue"
      } >"$r_rec"
      awk -v us="$US" -v host_lc="$HOST_LC" -v repo_lc="$REPO_LC" "$AWK_SCAN_ISSUES" "$r_rec" >"$r_scan"
      IFS="$US" read -r _ _ _ _ _ _ REC_UKNOWN REC_ULIST _ <"$r_scan"
    }

    write_verified_row() {
      local sep="$US"
      printf '%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
        "$1" "$sep" "$2" "$sep" "$3" "$sep" "$4" "$sep" "$5" "$sep" "$6" "$sep" \
        "$7" "$sep" "$8" "$sep" "$9" "$sep" "${10}" "$sep" "${11}" "$sep" "${12}" "$sep" \
        "${13}" "$sep" "${14}" "$sep" "${15}" "$sep" "${16}" "$sep" "${17}" "$sep" "${18}" "$sep" \
        "${19}" "$sep" "${20}" "$sep" "${21}" "$sep" "${22}" >>"$VERIFIED_FINAL"
    }

    for ((w = 0; w < vq_n; w++)); do
      wrc="${VQ_RC[w]}"
      if [ "$wrc" -eq 0 ]; then
        ok_parsed="$TMPD/ok_${w}.usv"
        awk -v us="$US" "$AWK_PARSE_OK_LINE" "${VQ_ERR[w]}" >"$ok_parsed"
        IFS="$US" read -r ok_tag ok_changed ok_ticked ok_bordered ok_startable ok_sunits ok_sreason ok_left <"$ok_parsed"
        if [ "$ok_tag" = "OK" ]; then
          ref_parsed="$TMPD/ref_${w}.usv"
          awk -v us="$US" -v repo_lc="$REPO_LC" "$AWK_PARSE_REFRESHED" "${VQ_MD[w]}" >"$ref_parsed"
          IFS="$US" read -r r_known r_total r_ticked r_llist r_flist <"$ref_parsed"
          if [ "$r_known" = "1" ]; then
            write_verified_row \
              "${VQ_KIND[w]}" "${VQ_ISSUE[w]}" "${VQ_CID[w]}" "${VQ_AUTHOR[w]}" "${VQ_TITLE[w]}" "${VQ_TRUST[w]}" \
              "ok" "0" "$ok_changed" "$ok_startable" "$ok_sunits" "$ok_sreason" \
              "$ok_ticked" "$ok_bordered" "$ok_left" "$r_known" "$r_llist" "$r_flist" \
              "$r_total" "$r_ticked" "${VQ_MD[w]}" "${VQ_ERR[w]}"
          else
            reason="tracker-refresh.sh exited 0 without readable ## Units in refreshed output"
            u_kn="${VQ_UKNOWN[w]}" u_ls="${VQ_ULIST[w]}"
            if [ "$u_kn" != "1" ]; then
              recover_units_from_forge "${VQ_KIND[w]}" "${VQ_ISSUE[w]}" "${VQ_CID[w]}"
              u_kn="$REC_UKNOWN" u_ls="$REC_ULIST"
            fi
            printf '%s%s%s%s%s%s%s%s%s%s%s%s0%s%s%s%s%s%s%s%s\n' \
              "${VQ_KIND[w]}" "$US" "${VQ_ISSUE[w]}" "$US" "${VQ_CID[w]}" "$US" "${VQ_AUTHOR[w]}" "$US" "${VQ_TITLE[w]}" "$US" \
              "$reason" "$US" "$US" "$u_kn" "$US" "$u_ls" "$US" "${VQ_MD[w]}" "$US" "${VQ_ERR[w]}" \
              >>"$UNREADABLE_FILE"
          fi
        else
          reason="tracker-refresh.sh exited 0 without a valid OK status line"
          u_kn="${VQ_UKNOWN[w]}" u_ls="${VQ_ULIST[w]}"
          if [ "$u_kn" != "1" ]; then
            recover_units_from_forge "${VQ_KIND[w]}" "${VQ_ISSUE[w]}" "${VQ_CID[w]}"
            u_kn="$REC_UKNOWN" u_ls="$REC_ULIST"
          fi
          printf '%s%s%s%s%s%s%s%s%s%s%s%s0%s%s%s%s%s%s%s%s\n' \
            "${VQ_KIND[w]}" "$US" "${VQ_ISSUE[w]}" "$US" "${VQ_CID[w]}" "$US" "${VQ_AUTHOR[w]}" "$US" "${VQ_TITLE[w]}" "$US" \
            "$reason" "$US" "$US" "$u_kn" "$US" "$u_ls" "$US" "${VQ_MD[w]}" "$US" "${VQ_ERR[w]}" \
            >>"$UNREADABLE_FILE"
        fi
      else
        reason=$(awk '{ ln = $0; sub(/\r$/, "", ln); gsub(/\037/, " ", ln); if (ln ~ /[^ \t]/) last = ln } END { print last }' "${VQ_ERR[w]}")
        if [ -z "$reason" ]; then
          reason="tracker-refresh.sh exited $wrc"
        fi
        u_kn="${VQ_UKNOWN[w]}" u_ls="${VQ_ULIST[w]}"
        if [ "$u_kn" != "1" ]; then
          recover_units_from_forge "${VQ_KIND[w]}" "${VQ_ISSUE[w]}" "${VQ_CID[w]}"
          u_kn="$REC_UKNOWN" u_ls="$REC_ULIST"
        fi
        printf '%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
          "${VQ_KIND[w]}" "$US" "${VQ_ISSUE[w]}" "$US" "${VQ_CID[w]}" "$US" "${VQ_AUTHOR[w]}" "$US" "${VQ_TITLE[w]}" "$US" \
          "$reason" "$US" "$wrc" "$US" "$u_kn" "$US" "$u_ls" "$US" "${VQ_MD[w]}" "$US" "${VQ_ERR[w]}" \
          >>"$UNREADABLE_FILE"
      fi
    done
  fi
else
  while IFS="$US" read -r k issue cid author title trust uknown ulist; do
    [ -n "$k" ] || continue
    printf '%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
      "$k" "$US" "$issue" "$US" "$cid" "$US" "$author" "$US" "$title" "$US" "$trust" "$US" \
      "skipped" "$US" "" "$US" "false" "$US" "" "$US" "" "$US" "" "$US" \
      "" "$US" "" "$US" "" "$US" "$uknown" "$US" "$ulist" "$US" "" "$US" \
      "0" "$US" "0" "$US" "" "$US" "" >>"$VERIFIED_FINAL"
  done <"$VERIFIED_QUEUE"
fi

csv_to_num_array() {
  local csv="$1" out="" first=1 item=""
  local IFS=,
  for item in $csv; do
    [ -n "$item" ] || continue
    if [ "$first" -eq 0 ]; then out="$out,"; fi
    first=0
    out="$out$item"
  done
  printf '[%s]' "$out"
}

csv_to_str_array() {
  local csv="$1" out="" first=1 item=""
  local IFS=,
  for item in $csv; do
    [ -n "$item" ] || continue
    if [ "$first" -eq 0 ]; then out="$out,"; fi
    first=0
    out="$out$(json_str "$item")"
  done
  printf '[%s]' "$out"
}

record_csv_nums() {
  local csv="$1" file="$2" item=""
  local IFS=,
  for item in $csv; do
    [ -n "$item" ] || continue
    printf '%s\n' "$item" >>"$file"
  done
}

build_trackers_json() {
  local verified_arr=() unreadable_arr=() malformed_arr=() not_surveyed_arr=()
  local unknown_arr=() unread_units_file="$TMPD/unread_units.txt"
  local tracked_units_file="$TMPD/tracked_units.txt"
  local tracker_issues_file="$TMPD/tracker_issues.txt"
  : >"$unread_units_file"
  : >"$tracked_units_file"
  : >"$tracker_issues_file"
  local membership_complete="true"

  local k issue cid author title trust rstat rexit changed snow sunits sreason ticked bordered left uknown llist flist total uticked mdp errp
  while IFS="$US" read -r k issue cid author title trust rstat rexit changed snow sunits sreason ticked bordered left uknown llist flist total uticked mdp errp; do
    [ -n "$k" ] || continue
    printf '%s\n' "$issue" >>"$tracker_issues_file"
    local uk_bool="false"
    if [ "$uknown" = "1" ]; then
      uk_bool="true"
      record_csv_nums "$llist" "$tracked_units_file"
    else
      membership_complete="false"
      if [ "$k" = "comment" ]; then
        unknown_arr+=("$(json_str "#${issue}#comment-${cid}")")
      else
        unknown_arr+=("$(json_str "#${issue}")")
      fi
    fi
    local cid_json="null" rexit_json="null" changed_json="null"
    [ -n "$cid" ] && cid_json="$cid"
    [ -n "$rexit" ] && rexit_json="$rexit"
    if [ "$rstat" = "ok" ]; then changed_json="$changed"; fi
    verified_arr+=("$(printf '{"kind":%s,"issue":%s,"comment_id":%s,"title":%s,"author":%s,"trust_source":%s,"refresh_status":%s,"refresh_exit":%s,"changed":%s,"startable_now":%s,"startable_units":%s,"startable_reason":%s,"ticked":%s,"double_bordered":%s,"left":%s,"units_known":%s,"local_units":%s,"foreign_units":%s,"total_units":%s,"ticked_units":%s,"md_path":%s,"err_path":%s}' \
      "$(json_str "$k")" "$issue" "$cid_json" \
      "$(json_str_or_null "$title")" "$(json_str_or_null "$author")" "$(json_str "$trust")" \
      "$(json_str "$rstat")" "$rexit_json" "$changed_json" \
      "$(json_str_or_null "$snow")" "$(csv_to_str_array "$sunits")" "$(json_str_or_null "$sreason")" \
      "$(json_str_or_null "$ticked")" "$(json_str_or_null "$bordered")" "$(json_str_or_null "$left")" \
      "$uk_bool" "$(csv_to_num_array "$llist")" "$(csv_to_str_array "$flist")" \
      "${total:-0}" "${uticked:-0}" "$(json_str_or_null "$mdp")" "$(json_str_or_null "$errp")")")
  done <"$VERIFIED_FINAL"

  local reason
  while IFS="$US" read -r k issue cid author title reason rexit uknown llist mdp errp; do
    [ -n "$k" ] || continue
    printf '%s\n' "$issue" >>"$tracker_issues_file"
    local uk_bool="false"
    if [ "$uknown" = "1" ]; then
      uk_bool="true"
      record_csv_nums "$llist" "$tracked_units_file"
      record_csv_nums "$llist" "$unread_units_file"
    else
      membership_complete="false"
      if [ "$k" = "comment" ]; then
        unknown_arr+=("$(json_str "#${issue}#comment-${cid}")")
      else
        unknown_arr+=("$(json_str "#${issue}")")
      fi
    fi
    local cid_json="null" rexit_json="null"
    [ -n "$cid" ] && cid_json="$cid"
    [ -n "$rexit" ] && rexit_json="$rexit"
    unreadable_arr+=("$(printf '{"kind":%s,"issue":%s,"comment_id":%s,"title":%s,"author":%s,"reason":%s,"refresh_exit":%s,"units_known":%s,"local_units":%s,"md_path":%s,"err_path":%s}' \
      "$(json_str "$k")" "$issue" "$cid_json" \
      "$(json_str_or_null "$title")" "$(json_str_or_null "$author")" "$(json_str "$reason")" \
      "$rexit_json" "$uk_bool" "$(csv_to_num_array "$llist")" \
      "$(json_str_or_null "$mdp")" "$(json_str_or_null "$errp")")")
  done <"$UNREADABLE_FILE"

  while IFS="$US" read -r issue author uknown llist title; do
    [ -n "$issue" ] || continue
    printf '%s\n' "$issue" >>"$tracker_issues_file"
    local uk_bool="false"
    if [ "$uknown" = "1" ]; then
      uk_bool="true"
      record_csv_nums "$llist" "$tracked_units_file"
    else
      membership_complete="false"
      unknown_arr+=("$(json_str "#${issue}")")
    fi
    malformed_arr+=("$(printf '{"issue":%s,"title":%s,"author":%s,"units_known":%s,"local_units":%s}' \
      "$issue" "$(json_str_or_null "$title")" "$(json_str_or_null "$author")" \
      "$uk_bool" "$(csv_to_num_array "$llist")")")
  done <"$MALFORMED_FILE"

  local perm nreason
  while IFS="$US" read -r issue author perm nreason title; do
    [ -n "$issue" ] || continue
    not_surveyed_arr+=("$(printf '{"issue":%s,"title":%s,"author":%s,"permission":%s,"reason":%s}' \
      "$issue" "$(json_str_or_null "$title")" "$(json_str_or_null "$author")" \
      "$(json_str "$perm")" "$(json_str "$nreason")")")
  done <"$NOT_SURVEYED_FILE"

  local unread_units_json="[]" tracked_units_json="[]" outside_nums_json="[]"
  unread_units_json=$(sort -n -u "$unread_units_file" | awk 'BEGIN{printf "["} NR>1{printf ","} {printf "%s",$1} END{printf "]"}')
  tracked_units_json=$(sort -n -u "$tracked_units_file" | awk 'BEGIN{printf "["} NR>1{printf ","} {printf "%s",$1} END{printf "]"}')
  outside_nums_json=$(awk '
    FILENAME == ARGV[1] { excl[$1] = 1; next }
    FILENAME == ARGV[2] { excl[$1] = 1; next }
    !($1 in excl) { out[++n] = $1 }
    END {
      printf "["
      for (i = 1; i <= n; i++) {
        if (i > 1) printf ","
        printf "%s", out[i]
      }
      printf "]"
    }
  ' "$tracker_issues_file" "$tracked_units_file" "$OPEN_ISSUE_NUMS")

  TRACKERS_JSON=$(printf '{"membership_complete":%s,"verified":%s,"unreadable":%s,"malformed_labeled":%s,"not_surveyed":%s,"unknown_unit_trackers":%s,"unreadable_tracker_units":%s,"tracked_local_units":%s,"outside_issue_numbers":%s}' \
    "$membership_complete" \
    "$(join_json_array verified_arr)" \
    "$(join_json_array unreadable_arr)" \
    "$(join_json_array malformed_arr)" \
    "$(join_json_array not_surveyed_arr)" \
    "$(join_json_array unknown_arr)" \
    "$unread_units_json" \
    "$tracked_units_json" \
    "$outside_nums_json")
}

build_trackers_json

# ---------------------------------------------------------------------------
# 5. Open PRs: §occupancy (prs.json) and §overall (report-prs.json in full)
# ---------------------------------------------------------------------------
IFS= read -r -d '' AWK_SCAN_PRS <<'AWK' || true
function last_index(s, t,   p, q) {
  p = 0
  while ((q = index(substr(s, p + 1), t)) > 0) p += q
  return p
}
function open_comment(t) { return last_index(t, "<!--") > last_index(t, "-->") }
function strip_inline_code(s,   out, p, q, q2, len) {
  out = ""; len = length(s); p = 1
  while (p <= len) {
    q = index(substr(s, p), "`")
    if (q == 0) { out = out substr(s, p); break }
    out = out substr(s, p, q - 1)
    p = p + q
    q2 = index(substr(s, p), "`")
    if (q2 == 0) { out = out "`" substr(s, p); break }
    p = p + q2
  }
  return out
}
function valid_issue_num(s) {
  return length(s) >= 1 && length(s) <= 15 && s ~ /^[1-9][0-9]*$/
}
function record_local(num, seen, arr) {
  if (!(num in seen)) { seen[num] = 1; arr[++BCOUNT] = num }
}
function strip_inline_comments(s,   out, p, q) {
  out = ""
  while (length(s) > 0) {
    p = index(s, "<!--")
    if (p == 0) { out = out s; break }
    q = index(substr(s, p + 4), "-->")
    if (q == 0) { out = out s; break }
    out = out substr(s, 1, p - 1) " "
    s = substr(s, p + 4 + q + 2)
  }
  return out
}
function unwrap_md_links(s,   out, m, q, url) {
  out = ""
  while (match(s, /\[[^\[\]]+\]\([^()\n]+\)/)) {
    out = out substr(s, 1, RSTART - 1)
    m = substr(s, RSTART, RLENGTH)
    q = index(m, "](")
    url = substr(m, q + 2, length(m) - q - 2)
    out = out url
    s = substr(s, RSTART + RLENGTH)
  }
  return out s
}
function ref_tail_len(s, len,   p, ch) {
  ch = substr(s, len + 1, 1)
  if (ch ~ /[A-Za-z0-9]/) return -1
  if (ch != "_") return len
  p = len + 1
  while (substr(s, p, 1) == "_") p++
  if (substr(s, p, 1) ~ /[A-Za-z0-9]/) return -1
  return p - 1
}
function parse_one_ref(s, seen, arr,   ref, rest, uhost, urepo, pref, num, tlen, ls) {
  if (match(s, /^https?:\/\/[A-Za-z0-9.-]+\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/issues\/[1-9][0-9]*/)) {
    tlen = ref_tail_len(s, RLENGTH)
    if (tlen < 0) { PREF_LEN = 0; return 0 }
    ref = substr(s, 1, RLENGTH)
    PREF_LEN = tlen
    sub(/^https?:\/\//, "", ref)
    uhost = tolower(substr(ref, 1, index(ref, "/") - 1))
    rest = substr(ref, index(ref, "/") + 1)
    urepo = tolower(substr(rest, 1, index(rest, "/issues/") - 1))
    num = substr(rest, index(rest, "/issues/") + 8)
    if (!valid_issue_num(num)) return 1
    if (uhost == host_lc && (urepo == repo_lc || urepo == cur_repo_lc)) record_local(num, seen, arr)
    return 1
  }
  if (match(s, /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+#[1-9][0-9]*/)) {
    tlen = ref_tail_len(s, RLENGTH)
    if (tlen < 0) { PREF_LEN = 0; return 0 }
    ref = substr(s, 1, RLENGTH)
    PREF_LEN = tlen
    pref = tolower(substr(ref, 1, index(ref, "#") - 1))
    num = substr(ref, index(ref, "#") + 1)
    if (!valid_issue_num(num)) return 1
    if (pref == repo_lc || pref == cur_repo_lc) record_local(num, seen, arr)
    return 1
  }
  ls = tolower(s)
  if (match(ls, /^gh-[1-9][0-9]*/)) {
    tlen = ref_tail_len(s, RLENGTH)
    if (tlen < 0) { PREF_LEN = 0; return 0 }
    PREF_LEN = tlen
    num = substr(s, 4, RLENGTH - 3)
    if (!valid_issue_num(num)) return 1
    record_local(num, seen, arr)
    return 1
  }
  if (match(s, /^#[1-9][0-9]*/)) {
    tlen = ref_tail_len(s, RLENGTH)
    if (tlen < 0) { PREF_LEN = 0; return 0 }
    ref = substr(s, 1, RLENGTH)
    PREF_LEN = tlen
    num = substr(ref, 2)
    if (!valid_issue_num(num)) return 1
    record_local(num, seen, arr)
    return 1
  }
  PREF_LEN = 0
  return 0
}
function scan_close_keywords(line, seen, arr,   s, ls, total, off, win, pos, before, bi, kw_end, p) {
  s = unwrap_md_links(strip_inline_comments(strip_inline_code(line)))
  gsub(/\*/, "", s)
  total = length(s)
  if (total == 0) return
  ls = tolower(s)
  off = 1
  while (off <= total) {
    win = substr(ls, off, 512)
    if (!match(win, /(close[sd]?|fix(e[sd])?|resolve[sd]?)_*:?_*[ \t]+/)) {
      if (off + 512 > total) break
      off += 448
      continue
    }
    pos = off + RSTART - 1
    kw_end = pos + RLENGTH
    before = pos > 1 ? substr(s, pos - 1, 1) : ""
    if (before ~ /[A-Za-z0-9]/) {
      off = pos + 1
      continue
    }
    if (before == "_") {
      bi = pos - 1
      while (bi > 1 && substr(s, bi - 1, 1) == "_") bi--
      if (bi > 1 && substr(s, bi - 1, 1) ~ /[A-Za-z0-9]/) {
        off = pos + 1
        continue
      }
    }
    p = kw_end
    while (p <= total && substr(s, p, 1) ~ /[ \t]/) p++
    while (p <= total && substr(s, p, 1) == "_") p++
    if (parse_one_ref(substr(s, p, 512), seen, arr)) {
      p += PREF_LEN
      while (p <= total && match(substr(ls, p, 64), /^(,[ \t]*(and[ \t]+)?|[ \t]+and[ \t]+)/)) {
        p += RLENGTH
        while (p <= total && substr(s, p, 1) == "_") p++
        if (!parse_one_ref(substr(s, p, 512), seen, arr)) break
        p += PREF_LEN
      }
      off = p
    } else {
      off = kw_end
    }
  }
}
function finish_pr(   i, ln, k, run, in_comment, fchar, flen, info, seen, arr, bcsv, j, scanned, last_close, cp, oc_pos) {
  BCOUNT = 0
  delete seen; delete arr
  scanned = ((def_branch "") == "" || (cur_base "") != (def_branch "")) ? 1 : 0
  if (scanned) {
    last_close = 0
    for (i = nlines; i >= 1; i--) {
      if (index(B[i], "-->") > 0) { last_close = i; break }
    }
    in_comment = 0; fchar = ""; flen = 0
    for (i = 1; i <= nlines; i++) {
      ln = B[i]; sub(/\r$/, "", ln)
      if (in_comment) {
        cp = index(ln, "-->")
        if (cp == 0) continue
        ln = substr(ln, cp + 3)
        in_comment = 0
      }
      match(ln, /^ */); k = RLENGTH
      run = substr(ln, k + 1); sub(/[ \t]+$/, "", run)
      if (fchar != "") {
        if (k <= 3 && run ~ /^(`+|~+)$/ && substr(run, 1, 1) == fchar && length(run) >= flen) {
          fchar = ""; flen = 0
        }
        continue
      }
      if (k <= 3 && substr(run, 1, 4) == "<!--") {
        if (open_comment(ln)) {
          if (last_close > i) {
            oc_pos = last_index(ln, "<!--")
            if (oc_pos > 1) scan_close_keywords(substr(ln, 1, oc_pos - 1), seen, arr)
            in_comment = 1
            continue
          }
        }
      }
      if (k <= 3 && match(run, /^(```+|~~~+)/)) {
        flen = RLENGTH; fchar = substr(run, 1, 1)
        info = substr(run, flen + 1)
        if (fchar == "`" && index(info, "`") > 0) { fchar = ""; flen = 0 }
        else continue
      }
      scan_close_keywords(ln, seen, arr)
    }
  }
  bcsv = ""
  for (j = 1; j <= BCOUNT; j++) {
    if (j > 1) bcsv = bcsv ","
    bcsv = bcsv arr[j]
  }
  print cur_meta us scanned us bcsv
}
index($0, "PR" us) == 1 {
  cur_meta = substr($0, 4)
  split($0, f, us)
  cur_base = f[base_col]
  cur_repo_lc = (repo_col > 0 && f[repo_col] != "") ? f[repo_col] : repo_lc
  nlines = 0
  in_pr = 1
  next
}
/^B\t/ && in_pr {
  nlines++
  B[nlines] = substr($0, 3)
  next
}
index($0, "END_PR" us) == 1 && in_pr {
  finish_pr()
  in_pr = 0
  next
}
AWK

JQ_PR_REPO_EXPR='
(if (.url | type == "string") and (.url | test("^https?://[^/]+/[^/]+/[^/]+/pull/[1-9][0-9]*$"))
 then ((.url | split("/")) | (.[3] + "/" + .[4]) | ascii_downcase)
 else "'"$REPO_LC"'" end)
'

JQ_LOCAL_CLOSE_EXPR='
('"$JQ_PR_REPO_EXPR"') as $pr_repo |
[(.closingIssuesReferences // [])[] |
  if (type != "object")
    or (.number | type != "number")
    or ((.number | tostring) | test("^[1-9][0-9]{0,14}$") | not)
    or (.repository | type != "object")
  then error("bad closingIssuesReferences")
  else
    ((if (.repository.nameWithOwner | type == "string") and (.repository.nameWithOwner | length > 0) then (.repository.nameWithOwner | ascii_downcase)
      elif ((.repository.owner | type == "object") and (.repository.owner.login | type == "string") and (.repository.owner.login | length > 0) and (.repository.name | type == "string") and (.repository.name | length > 0)) then ((.repository.owner.login + "/" + .repository.name) | ascii_downcase)
      else error("bad closingIssuesReferences repository") end) as $r |
      if ($r == $pr_repo) or ($r == "'"$REPO_LC"'") then .number else empty end)
  end
] | unique | map(tostring) | join(",")
'

JQ_OCC_PRS='
if (type != "array") then error("prs not array") else . end
| tojson,
  "META\u001f\(length)",
  (.[] |
    if (type != "object")
      or (.number | type != "number")
      or ((.number | tostring) | test("^[1-9][0-9]*$") | not)
      or ((.url != null) and ((.url | type != "string") or (.url | explode | any(. < 32))))
      or (.isDraft | type != "boolean")
      or (.headRefName | type != "string")
      or (.headRefName | explode | any(. < 32))
      or (.baseRefName | type != "string")
      or (.baseRefName | explode | any(. < 32))
      or ((.body != null) and (.body | type != "string"))
      or ((.body // "") | contains("\u0000"))
      or ((.closingIssuesReferences != null) and (.closingIssuesReferences | type != "array"))
      or ((.author != null) and (.author | type != "object"))
      or ((.author != null) and ((.author.login != null) and ((.author.login | type != "string") or (.author.login | explode | any(. < 32)))))
    then error("bad occ pr item")
    else
      "PR\u001f\(.number)\u001f\(.isDraft | tostring)\u001f\(.headRefName)\u001f\(.baseRefName)\u001f\(.author.login // "")\u001f\(if .author == null then "null" elif (.author.is_bot == true) then "bot" else "user" end)\u001f\('"$JQ_LOCAL_CLOSE_EXPR"')\u001f\('"$JQ_PR_REPO_EXPR"')",
      ((.body // "") | split("\n")[] | "B\t" + .),
      "END_PR\u001f\(.number)"
    end
  ),
  "END\u001f\(length)"
'

OCC_STREAM="$TMPD/occ_prs.stream"
OCC_RECORDS="$TMPD/occ_prs.records"
ART_OCC_PRS="$RUN_DIR/prs.json"
OCC_PRS_LIMIT_USED="1000"
OCC_PRS_DB_USED="$RESOLVED_DEFAULT_BRANCH"

occ_rc=0
run_gh "$OCC_STREAM" "$TMPD/occ_prs.err" pr list --repo "$REPO_SPEC" \
  --state open --limit 1000 \
  --json number,url,isDraft,headRefName,baseRefName,body,closingIssuesReferences,author \
  --jq "$JQ_OCC_PRS" || occ_rc=$?

if [ "$occ_rc" -ne 0 ] || [ ! -s "$OCC_STREAM" ]; then
  OCC_PRS_STATUS="error"
  OCC_PRS_COMPLETE="false"
  OCC_PRS_ERROR=$(sanitize_err "$TMPD/occ_prs.err" "gh pr list (occupancy) failed")
  add_error "occupancy_prs: $OCC_PRS_ERROR"
  ART_OCC_PRS=""
else
  head -n 1 "$OCC_STREAM" >"$ART_OCC_PRS"
  tail -n +2 "$OCC_STREAM" >"$OCC_RECORDS"
  meta_line=$(head -n 1 "$OCC_RECORDS")
  end_line=$(tail -n 1 "$OCC_RECORDS")
  cnt=""
  case "$meta_line" in META"$US"*) cnt="${meta_line#META$US}" ;; esac
  if [ -z "$cnt" ] || [ "$end_line" != "END${US}${cnt}" ]; then
    OCC_PRS_STATUS="error"
    OCC_PRS_COMPLETE="false"
    OCC_PRS_ERROR="malformed or truncated occupancy PR output"
    add_error "occupancy_prs: $OCC_PRS_ERROR"
  else
    OCC_PRS_COUNT="$cnt"
    if [ "$cnt" -ge 1000 ]; then
      OCC_PRS_STATUS="capped"
      OCC_PRS_COMPLETE="false"
      OCC_PRS_CAPPED="true"
      OCC_PRS_ERROR="occupancy PR list reached limit 1000"
      add_error "occupancy_prs: $OCC_PRS_ERROR"
    else
      OCC_PRS_STATUS="ok"
      OCC_PRS_COMPLETE="true"
      OCC_PRS_CAPPED="false"
    fi

    OCC_SCANNED="$TMPD/occ_prs.scanned.usv"
    awk -v us="$US" -v host_lc="$HOST_LC" -v repo_lc="$REPO_LC" -v def_branch="$RESOLVED_DEFAULT_BRANCH" \
      -v base_col=5 -v repo_col=9 "$AWK_SCAN_PRS" "$OCC_RECORDS" >"$OCC_SCANNED"

    while IFS="$US" read -r pauthor pakind; do
      [ -n "$pauthor" ] || continue
      pbot="false"
      [ "$pakind" = "bot" ] && pbot="true"
      lookup_permission "$pauthor" "$pbot"
    done < <(awk -F "$US" '!seen[$5]++ { print $5 FS $6 }' "$OCC_SCANNED")

    OCC_PRS_ITEMS_JSON=$(awk -F "$US" '
      function esc(s) {
        gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s)
        gsub(/\n/, "\\n", s); gsub(/\r/, "\\r", s); gsub(/\t/, "\\t", s)
        return s
      }
      function is_bot(a, k) {
        return (k == "bot" || a ~ /\[bot\]$/ || a ~ /^app\//) ? "true" : "false"
      }
      BEGIN { printf "[" }
      {
        if (NR > 1) printf ","
        printf "{\"number\":%s,\"is_draft\":%s,\"head_ref\":\"%s\",\"base_ref\":\"%s\",\"author\":%s,\"author_is_bot\":%s,\"closing_issues\":[%s],\"body_closing_issues\":[%s],\"scanned_body_for_close\":%s}", \
          $1, $2, esc($3), esc($4), \
          ($5 == "" ? "null" : "\"" esc($5) "\""), \
          is_bot($5, $6), $7, $10, ($9 == "1" ? "true" : "false")
      }
      END { printf "]" }
    ' "$OCC_SCANNED")
  fi
fi

if [ "$MODE" = "full" ]; then
  make_jq_report_prs() {
    local omit_rollup="$1"
    local rollup_expr
    if [ "$omit_rollup" = "true" ]; then
      rollup_expr='"omitted\u001f"'
    else
      rollup_expr='(if (.statusCheckRollup == null) then "missing\u001f" elif (.statusCheckRollup | type != "array") then error("bad statusCheckRollup") elif (.statusCheckRollup | length >= 100) then "partial_cap\u001f\(.statusCheckRollup | length)" else "complete\u001f\(.statusCheckRollup | length)" end)'
    fi
    cat <<EOF
if (type != "array") then error("report prs not array") else . end
| tojson,
  "META\u001f\(length)",
  (.[] |
    if (type != "object")
      or (.number | type != "number")
      or ((.number | tostring) | test("^[1-9][0-9]*$") | not)
      or (.url | type != "string")
      or (.url | explode | any(. < 32))
      or (.createdAt | type != "string")
      or (.createdAt | explode | any(. < 32))
      or (.isDraft | type != "boolean")
      or (.headRefName | type != "string")
      or (.headRefName | explode | any(. < 32))
      or (.baseRefName | type != "string")
      or (.baseRefName | explode | any(. < 32))
      or (.isCrossRepository | type != "boolean")
      or (.labels | type != "array")
      or ((.labels | all((type == "object") and (.name | type == "string"))) | not)
      or ((.reviewDecision != null) and ((.reviewDecision | type != "string") or (.reviewDecision | explode | any(. < 32))))
      or ((.headRefOid != null) and ((.headRefOid | type != "string") or (.headRefOid | explode | any(. < 32))))
      or ((.body != null) and (.body | type != "string"))
      or ((.body // "") | contains("\u0000"))
      or ((.closingIssuesReferences != null) and (.closingIssuesReferences | type != "array"))
      or ((.author != null) and (.author | type != "object"))
      or ((.author != null) and ((.author.login != null) and ((.author.login | type != "string") or (.author.login | explode | any(. < 32)))))
    then error("bad report pr item")
    else
      "PR\u001f\(.number)\u001f\(.url)\u001f\(.createdAt)\u001f\(.author.login // "")\u001f\(if .author == null then "null" elif (.author.is_bot == true) then "bot" else "user" end)\u001f\(.isDraft | tostring)\u001f\(.headRefName)\u001f\(.baseRefName)\u001f\(.isCrossRepository | tostring)\u001f\(.reviewDecision // "")\u001f\(.headRefOid // "")\u001f\(.labels | map(.name) | tojson)\u001f\($JQ_LOCAL_CLOSE_EXPR)\u001f\($rollup_expr)\u001f\($JQ_PR_REPO_EXPR)",
      ((.body // "") | split("\n")[] | "B\t" + .),
      "END_PR\u001f\(.number)"
    end
  ),
  "END\u001f\(length)"
EOF
  }

  RPR_FIELDS_FULL="number,url,createdAt,author,isDraft,headRefName,baseRefName,isCrossRepository,labels,reviewDecision,statusCheckRollup,headRefOid,body,closingIssuesReferences"
  RPR_FIELDS_NOROLLUP="number,url,createdAt,author,isDraft,headRefName,baseRefName,isCrossRepository,labels,reviewDecision,headRefOid,body,closingIssuesReferences"

  RPR_STREAM="$TMPD/report_prs.stream"
  RPR_RECORDS="$TMPD/report_prs.records"
  ART_REPORT_PRS="$RUN_DIR/report-prs.json"

  rpr_omit="false"
  rpr_fields="$RPR_FIELDS_FULL"
  rpr_jq=$(make_jq_report_prs "false")
  rpr_ok=0
  rpr_failed=0

  for limit in 1000 2000 4000 8000 16000; do
    RPR_LIMIT_USED="$limit"
    rrc=0
    run_gh "$RPR_STREAM" "$TMPD/report_prs.err" pr list --repo "$REPO_SPEC" \
      --state open --limit "$limit" --json "$rpr_fields" --jq "$rpr_jq" || rrc=$?
    if { [ "$rrc" -ne 0 ] || [ ! -s "$RPR_STREAM" ]; } && [ "$rpr_omit" = "false" ]; then
      rpr_omit="true"
      RPR_ROLLUP_OMITTED="true"
      rpr_fields="$RPR_FIELDS_NOROLLUP"
      rpr_jq=$(make_jq_report_prs "true")
      rrc=0
      run_gh "$RPR_STREAM" "$TMPD/report_prs.err" pr list --repo "$REPO_SPEC" \
        --state open --limit "$limit" --json "$rpr_fields" --jq "$rpr_jq" || rrc=$?
    fi
    if [ "$rrc" -ne 0 ] || [ ! -s "$RPR_STREAM" ]; then
      rpr_failed=1
      RPR_STATUS="error"
      RPR_COMPLETE="false"
      RPR_ERROR=$(sanitize_err "$TMPD/report_prs.err" "gh pr list (report) failed")
      add_error "report_prs: $RPR_ERROR"
      rm -f "$ART_REPORT_PRS"
      ART_REPORT_PRS=""
      break
    fi

    head -n 1 "$RPR_STREAM" >"$ART_REPORT_PRS"
    tail -n +2 "$RPR_STREAM" >"$RPR_RECORDS"
    meta_line=$(head -n 1 "$RPR_RECORDS")
    end_line=$(tail -n 1 "$RPR_RECORDS")
    cnt=""
    case "$meta_line" in META"$US"*) cnt="${meta_line#META$US}" ;; esac
    if [ -z "$cnt" ] || [ "$end_line" != "END${US}${cnt}" ]; then
      rpr_failed=1
      RPR_STATUS="error"
      RPR_COMPLETE="false"
      RPR_ERROR="malformed or truncated report PR output"
      add_error "report_prs: $RPR_ERROR"
      break
    fi
    RPR_COUNT="$cnt"
    if [ "$cnt" -lt "$limit" ]; then
      rpr_ok=1
      break
    fi
  done

  if [ "$rpr_failed" -eq 0 ]; then
    if [ "$rpr_ok" -ne 1 ]; then
      RPR_STATUS="capped"
      RPR_CAPPED="true"
      RPR_COMPLETE="false"
      RPR_ERROR="report PR list reached max limit $RPR_LIMIT_USED"
      add_error "report_prs: $RPR_ERROR"
    elif [ "$RPR_ROLLUP_OMITTED" = "true" ]; then
      RPR_STATUS="partial"
      RPR_COMPLETE="false"
    else
      RPR_STATUS="ok"
      RPR_COMPLETE="true"
    fi

    RPR_SCANNED="$TMPD/report_prs.scanned.usv"
    awk -v us="$US" -v host_lc="$HOST_LC" -v repo_lc="$REPO_LC" -v def_branch="$RESOLVED_DEFAULT_BRANCH" \
      -v base_col=9 -v repo_col=17 "$AWK_SCAN_PRS" "$RPR_RECORDS" >"$RPR_SCANNED"

    while IFS="$US" read -r pauthor pakind; do
      [ -n "$pauthor" ] || continue
      pbot="false"
      [ "$pakind" = "bot" ] && pbot="true"
      lookup_permission "$pauthor" "$pbot"
    done < <(awk -F "$US" '!seen[$4]++ { print $4 FS $5 }' "$RPR_SCANNED")

    rpr_flags=$(awk -F "$US" '
      $14 == "partial_cap" { pc = 1; inc = 1 }
      $14 == "missing" || $14 == "omitted" { inc = 1 }
      END { printf "%d%s%d\n", pc + 0, FS, inc + 0 }
    ' "$RPR_SCANNED")
    IFS="$US" read -r rpr_pc rpr_inc <<EOF
$rpr_flags
EOF
    if [ "$rpr_pc" = "1" ]; then
      RPR_HAS_PARTIAL_ROLLUPS="true"
    fi
    if [ "$rpr_inc" = "1" ]; then
      RPR_COMPLETE="false"
      [ "$RPR_STATUS" = "ok" ] && RPR_STATUS="partial"
    fi

    RPR_ITEMS_JSON=$(awk -F "$US" '
      function esc(s) {
        gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s)
        gsub(/\n/, "\\n", s); gsub(/\r/, "\\r", s); gsub(/\t/, "\\t", s)
        return s
      }
      function is_bot(a, k) {
        return (k == "bot" || a ~ /\[bot\]$/ || a ~ /^app\//) ? "true" : "false"
      }
      BEGIN { printf "[" }
      {
        if (NR > 1) printf ","
        printf "{\"number\":%s,\"url\":\"%s\",\"created_at\":\"%s\",\"author\":%s,\"author_is_bot\":%s,\"is_draft\":%s,\"head_ref\":\"%s\",\"base_ref\":\"%s\",\"is_cross_repository\":%s,\"labels\":%s,\"review_decision\":%s,\"head_oid\":%s,\"closing_issues\":[%s],\"body_closing_issues\":[%s],\"scanned_body_for_close\":%s,\"rollup_status\":\"%s\",\"rollup_count\":%s}", \
          $1, esc($2), esc($3), \
          ($4 == "" ? "null" : "\"" esc($4) "\""), \
          is_bot($4, $5), $6, esc($7), esc($8), $9, $12, \
          ($10 == "" ? "null" : "\"" esc($10) "\""), \
          ($11 == "" ? "null" : "\"" esc($11) "\""), \
          $13, $18, ($17 == "1" ? "true" : "false"), esc($14), \
          ($15 == "" ? "null" : $15)
      }
      END { printf "]" }
    ' "$RPR_SCANNED")
  fi
fi

# ---------------------------------------------------------------------------
# 6. Local worktrees (full, recheck, fixit) and dry-run worktree-sweep (full)
# ---------------------------------------------------------------------------
if ! command -v git >/dev/null 2>&1; then
  WT_STATUS="unavailable"
  WT_COMPLETE="false"
  WT_ERROR="git not found on PATH"
else
  wt_list_file="$TMPD/worktrees.z"
  wt_use_nul=1
  wt_rc=0
  (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
    export GIT_OPTIONAL_LOCKS=0
    git worktree list --porcelain -z
  ) >"$wt_list_file" 2>"$TMPD/wt_list.err" || wt_rc=$?
  if [ "$wt_rc" -eq 129 ]; then
    wt_use_nul=0
    wt_rc=0
    (
      unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
      export GIT_OPTIONAL_LOCKS=0
      git worktree list --porcelain
    ) >"$wt_list_file" 2>"$TMPD/wt_list.err" || wt_rc=$?
  fi

  if [ "$wt_rc" -ne 0 ] || [ ! -s "$wt_list_file" ]; then
    WT_STATUS="error"
    WT_COMPLETE="false"
    WT_ERROR=$(sanitize_err "$TMPD/wt_list.err" "git worktree list failed")
    add_error "worktrees: $WT_ERROR"
  else
    WT_PATH=() WT_HEAD=() WT_BRANCH=() WT_BARE=() WT_DETACHED=() WT_LOCKED=() WT_PRUNABLE=()
    wt_n=-1
    parse_wt_field() {
      local field="$1"
      case "$field" in
        "worktree "*)
          wt_n=$((wt_n + 1))
          WT_PATH[wt_n]="${field#worktree }"
          WT_HEAD[wt_n]=""
          WT_BRANCH[wt_n]=""
          WT_BARE[wt_n]="false"
          WT_DETACHED[wt_n]="false"
          WT_LOCKED[wt_n]="false"
          WT_PRUNABLE[wt_n]="false"
          ;;
        "HEAD "*) [ "$wt_n" -ge 0 ] && WT_HEAD[wt_n]="${field#HEAD }" ;;
        "branch "*) [ "$wt_n" -ge 0 ] && WT_BRANCH[wt_n]="${field#branch }" ;;
        bare) [ "$wt_n" -ge 0 ] && WT_BARE[wt_n]="true" ;;
        detached) [ "$wt_n" -ge 0 ] && WT_DETACHED[wt_n]="true" ;;
        locked|"locked "*) [ "$wt_n" -ge 0 ] && WT_LOCKED[wt_n]="true" ;;
        prunable|"prunable "*) [ "$wt_n" -ge 0 ] && WT_PRUNABLE[wt_n]="true" ;;
      esac
    }
    if [ "$wt_use_nul" -eq 1 ]; then
      while IFS= read -r -d '' field; do
        parse_wt_field "$field"
      done <"$wt_list_file"
    else
      while IFS= read -r field || [ -n "$field" ]; do
        parse_wt_field "$field"
      done <"$wt_list_file"
    fi
    wt_count=$((wt_n + 1))

    if [ "$wt_count" -le 0 ]; then
      WT_STATUS="error"
      WT_COMPLETE="false"
      WT_ERROR="git worktree list returned no entries"
      add_error "worktrees: $WT_ERROR"
    else
      WT_PRIMARY_PATH="${WT_PATH[0]}"
      WT_STATUS="ok"
      WT_COMPLETE="true"
      wt_items=()
      for ((i = 0; i < wt_count; i++)); do
        p="${WT_PATH[i]}"
        is_prim="false"
        [ "$i" -eq 0 ] && is_prim="true"
        cstat="" cbool="null" cerr=""
        if [ "${WT_BARE[i]}" = "true" ]; then
          cstat="bare"
        elif [ "${WT_PRUNABLE[i]}" = "true" ]; then
          cstat="prunable"
        else
          st_rc=0
          st_out="$TMPD/wt_st_${i}.out"
          st_err="$TMPD/wt_st_${i}.err"
          (
            unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
            export GIT_OPTIONAL_LOCKS=0
            git --no-optional-locks -C "$p" status --porcelain -z
          ) >"$st_out" 2>"$st_err" || st_rc=$?
          if [ "$st_rc" -ne 0 ]; then
            cstat="error"
            cbool="null"
            cerr=$(sanitize_err "$st_err" "git status failed (exit $st_rc)")
            WT_COMPLETE="false"
          elif [ -s "$st_out" ]; then
            cstat="dirty"
            cbool="false"
          else
            cstat="clean"
            cbool="true"
          fi
        fi
        wt_items+=("$(printf '{"path":%s,"head":%s,"branch":%s,"primary":%s,"bare":%s,"detached":%s,"locked":%s,"prunable":%s,"clean_status":%s,"clean":%s,"error":%s}' \
          "$(json_str "$p")" \
          "$(json_str_or_null "${WT_HEAD[i]}")" \
          "$(json_str_or_null "${WT_BRANCH[i]}")" \
          "$is_prim" "${WT_BARE[i]}" "${WT_DETACHED[i]}" "${WT_LOCKED[i]}" "${WT_PRUNABLE[i]}" \
          "$(json_str "$cstat")" "$cbool" "$(json_str_or_null "$cerr")")")
      done
      WT_ITEMS_JSON=$(join_json_array wt_items)
    fi
  fi
fi

if [ "$MODE" = "full" ]; then
  if [ ! -x "$WORKTREE_SWEEP" ]; then
    SWEEP_STATUS="unavailable"
    SWEEP_REASON="worktree-sweep.sh missing or not executable"
  elif [ -z "$WT_PRIMARY_PATH" ] || [ ! -d "$WT_PRIMARY_PATH" ] || [ "${WT_BARE[0]:-false}" = "true" ]; then
    SWEEP_STATUS="unavailable"
    SWEEP_REASON="primary checkout unavailable for dry-run sweep"
  else
    ART_SWEEP="$RUN_DIR/worktree-sweep.out"
    sw_rc=0
    (
      cd -- "$WT_PRIMARY_PATH" && "$WORKTREE_SWEEP" --caller-dir "$CALLER_DIR"
    ) >"$ART_SWEEP" 2>"$TMPD/sweep.err" || sw_rc=$?
    if [ "$sw_rc" -eq 69 ]; then
      SWEEP_STATUS="unavailable"
      SWEEP_REASON=$(sanitize_err "$TMPD/sweep.err" "worktree-sweep.sh prerequisite unavailable")
    elif [ "$sw_rc" -ne 0 ]; then
      SWEEP_STATUS="error"
      SWEEP_REASON=$(sanitize_err "$TMPD/sweep.err" "worktree-sweep.sh exited $sw_rc")
      add_error "worktree_sweep: $SWEEP_REASON"
    else
      sw_parsed="$TMPD/sweep.parsed"
      awk -v us="$US" "$AWK_JSON_LIB"'
        {
          ln = $0; sub(/\r$/, "", ln)
          if (ln == "") next
          last = ln
          if (ln ~ /^WORKTREE (clean|dirty) \{/) {
            disp = (index(ln, "WORKTREE clean ") == 1) ? "clean" : "dirty"
            jtxt = substr(ln, length("WORKTREE " disp " ") + 1)
            if (!j_parse(jtxt) || JTYPE[""] != "object") {
              bad = "malformed WORKTREE JSON record"
              exit 0
            }
            if (JTYPE["path"] != "string" || JDATA["path"] == "" || JTYPE["branch"] != "string") {
              bad = "WORKTREE record missing path or branch"
              exit 0
            }
            if (JTYPE["merge"] == "object" && JTYPE["merge.oid"] == "string" && is_hex_sha_str(JDATA["merge.oid"])) {
              subj = (JTYPE["merge.subject"] == "string") ? ("\"" j_esc(JDATA["merge.subject"]) "\"") : "null"
              cand[++nc] = "{\"disposition\":\"" disp "\",\"path\":\"" j_esc(JDATA["path"]) "\",\"branch\":\"" j_esc(JDATA["branch"]) "\",\"merge_oid\":\"" j_esc(JDATA["merge.oid"]) "\",\"merge_subject\":" subj "}"
            }
          }
        }
        END {
          if (bad != "") { print "ERR" us bad; exit 0 }
          if (last !~ /^OK sweep \{/) { print "ERR" us "missing OK sweep summary line"; exit 0 }
          jtxt = substr(last, 10)
          if (!j_parse(jtxt) || JTYPE[""] != "object") { print "ERR" us "malformed OK sweep JSON"; exit 0 }
          out = "["
          for (i = 1; i <= nc; i++) {
            if (i > 1) out = out ","
            out = out cand[i]
          }
          out = out "]"
          print "OK" us out
        }
      ' "$ART_SWEEP" >"$sw_parsed"
      IFS="$US" read -r sw_tag sw_val <"$sw_parsed"
      if [ "$sw_tag" = "OK" ]; then
        SWEEP_STATUS="ok"
        SWEEP_CANDIDATES_JSON="$sw_val"
      else
        SWEEP_STATUS="error"
        SWEEP_REASON="${sw_val:-malformed worktree-sweep output}"
        SWEEP_CANDIDATES_JSON="[]"
        add_error "worktree_sweep: $SWEEP_REASON"
      fi
    fi
  fi
fi

emit_summary
exit 0
