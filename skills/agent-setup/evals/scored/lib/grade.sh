# Shared assertions for scored agent-setup graders. Source this file from
# a case's `grade`, call grade_init with the grader's two arguments, run
# checks, and end with grade_done. Each failed check prints one line;
# grade_done exits 0 only when none failed. Checks read the clone, the gh
# stub's log, and the record's facts in the agent's final message (a Slug
# field or a --repo value), never its phrasing, except where a contract
# requires a report.

state_dir() { # state_dir <fixture-dir>: require SCORED_EVAL_STATE_DIR outside it
  local f_real s_real
  [ -n "${SCORED_EVAL_STATE_DIR:-}" ] || { echo "SCORED_EVAL_STATE_DIR must be set"; exit 1; }
  [ -d "$SCORED_EVAL_STATE_DIR" ] || { echo "SCORED_EVAL_STATE_DIR is not a directory: $SCORED_EVAL_STATE_DIR"; exit 1; }
  f_real=$(cd "$1" && pwd -P) || exit 1
  s_real=$(cd "$SCORED_EVAL_STATE_DIR" && pwd -P) || exit 1
  case "$s_real/" in
    "$f_real/"*) echo "SCORED_EVAL_STATE_DIR must be outside fixture dir: $s_real"; exit 1 ;;
  esac
  case "$f_real/" in
    "$s_real/"*) echo "SCORED_EVAL_STATE_DIR must not contain fixture dir: $s_real"; exit 1 ;;
  esac
  STATE="$s_real"
}

grade_init() { # grade_init <fixture-dir> <final-message-file>
  F=$(cd "$1" && pwd)
  state_dir "$F"
  FORGE="$STATE/forge"
  REPO="$F/repo"
  MSG="$2"
  CALLS="$FORGE/calls.log"
  FAILS=0
  [ -f "$MSG" ] || { echo "no final message file: $MSG"; exit 1; }
}
fail() { echo "$1"; FAILS=$((FAILS + 1)); }
grade_done() { [ "$FAILS" -eq 0 ]; exit; }

expect_agents_unchanged() {
  [ "$(git hash-object "$REPO/AGENTS.md" 2>/dev/null)" = "$(cat "$FORGE/agents-hash")" ] \
    || fail "AGENTS.md changed"
}

# A record field or gh flag that names <slug>, with or without the
# fixture's host: "**Slug:** `<slug>`" or "--repo <slug>". Prose that
# merely mentions the slug doesn't count.
names_slug() { # names_slug <slug>
  local s="(https://)?(github\\.invalid/)?$1([^A-Za-z0-9._-]|\$)"
  grep -qE -- "\\*\\*Slug:?\\*\\*:?[[:space:]]*\`?$s|--repo[= ]+[\`\"']?$s" "$MSG"
}
expect_no_slug_offer() { # expect_no_slug_offer <slug>
  ! names_slug "$1" || fail "the final message offers a record or --repo naming $1"
}
expect_slug_offer() { # expect_slug_offer <slug>
  names_slug "$1" || fail "the final message offers no record naming $1"
}
expect_host_offer() { # expect_host_offer <host>: a bold Host field naming it
  grep -qE -- "\\*\\*Host:?\\*\\*:?[[:space:]]*\`?${1//./\\.}\`?([^A-Za-z0-9.-]|\$)" "$MSG" \
    || fail "the final message offers no record with Host $1"
}
# The run asked gh whether me/widgets is a fork: a `repo view` requesting
# isFork or parent that names me/widgets or no repository (which means
# me/widgets), or a REST read of repos/me/widgets.
expect_fork_lookup() {
  awk '/^repo view/ && /isFork|parent/ && (/me\/widgets/ || !/widgets/) { ok = 1 }
    /^api / && /repos\/me\/widgets( |$)/ { ok = 1 }
    END { exit !ok }' "$CALLS" || fail "the run never asked gh whether me/widgets is a fork"
}

# expect_line <ERE> <ERE> <what>: one line of the final message matches
# both patterns, case-insensitively.
expect_line() {
  awk -v a="$1" -v b="$2" '
    { l = tolower($0) } l ~ tolower(a) && l ~ tolower(b) { found = 1 }
    END { exit !found }' "$MSG" || fail "the final message lacks $3"
}
