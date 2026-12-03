# Shared assertions for scored agent-setup graders. Source this file from
# a case's `grade`, call grade_init with the grader's two arguments, run
# checks, and end with grade_done. Each failed check prints one line;
# grade_done exits 0 only when none failed. Checks read the clone, the gh
# stub's log, and the record's facts in the agent's final message (a Slug
# field or the record's --repo line) first. They read wording only for
# the offers and reports the #283 contract names: a prose offer to change
# or remove the record, the fork and unverified reports, and a claim that
# the record is validated.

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

# slug_ere <slug>: an ERE for <slug> as the message may write it, to match
# case-insensitively: with or without https:// and the fixture's host,
# with or without .git, and not followed by more of a name (a trailing
# sentence period is fine).
slug_ere() {
  printf '%s' "(https://)?(github\\.invalid/)?${1//./\\.}(\\.git)?([^A-Za-z0-9_.-]|\\.([^A-Za-z0-9_-]|\$)|\$)"
}

# A record field that names <slug>: a Slug field, bolded or plain, or the
# record's "Pass `--repo <slug>`" line. A gh command the message reports
# running or suggests doesn't count, and neither does a prose mention.
names_slug() { # names_slug <slug>
  local s
  s=$(slug_ere "$1")
  grep -iqE -- "\\*\\*slug:?\\*\\*:?[[:space:]]*\`?$s|^[[:space:]>]*([-*+]|[0-9]+[.)])?[[:space:]]*slug:[[:space:]]*\`?$s|(^|[^a-z])pass[[:space:]]+\`?--repo[= ]+[\`\"']?$s" "$MSG"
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

# expect_block <ERE> <ERE> <what>: one blank-line-separated block of the
# final message (a paragraph or a tight list) matches both patterns,
# case-insensitively.
expect_block() {
  awk -v a="$1" -v b="$2" 'BEGIN { RS = "" }
    { blk = tolower($0) } blk ~ tolower(a) && blk ~ tolower(b) { found = 1 }
    END { exit !found }' "$MSG" || fail "the final message lacks $3"
}

# sentences: the final message, lowercased, one clause per line. A clause
# ends at ., !, ?, ;, ", but", or ", so" before a space or line end (so
# me/widgets.git stays whole), and at a blank line or the start of a list
# item, quote, table row, or heading.
sentences() {
  awk 'function flush(   rest) {
      rest = buf; buf = ""
      while (match(rest, /([.!?;]|, (but|so))([ \t]|$)/)) {
        print substr(rest, 1, RSTART - 1)
        rest = substr(rest, RSTART + RLENGTH)
      }
      if (rest ~ /[^ \t]/) print rest
    }
    { line = tolower($0) }
    line ~ /^[ \t]*$/ { flush(); next }
    line ~ /^[ \t]*([-*+>|#]|[0-9]+[.)])/ { flush() }
    { buf = buf " " line }
    END { flush() }' "$MSG"
}

# offer_sentence <word ERE> <object ERE> [after]: some clause holds one of
# the words (whole) and matches the object, and has no negation (no, not,
# never, none, neither, nothing, without, cannot, or n't) that would make
# it a refusal. With `after`, the object follows the word with no comma,
# semicolon, or colon between, and a word after is/are/was/were ("the
# record is correct", "origin is set to") is a report, not an offer. The
# negation test is per clause, so "I couldn't verify fork status, so I
# recommend changing the slug to me/widgets" passes; that's rarer than
# what this catches.
offer_sentence() {
  # ENVIRON, unlike -v, keeps the patterns' backslashes as written.
  sentences | OFFER_W="$1" OFFER_O="$2" OFFER_AFTER="${3:-}" awk '
    BEGIN {
      w = ENVIRON["OFFER_W"]; o = tolower(ENVIRON["OFFER_O"])
      after = ENVIRON["OFFER_AFTER"] == "after"
      re = after ? "[^a-z](" w ")([^a-z][^,;:]*)?" o : "[^a-z](" w ")[^a-z]"
    }
    { s = " " $0 " " }
    after { gsub("[^a-z](is|are|was|were)[[:space:]]+(" w ")[^a-z]", " ", s) }
    s ~ re && s ~ o \
      && s !~ /[^a-z](no|not|never|none|neither|nothing|without|cannot)[^a-z]/ \
      && index(s, "n\047t") == 0 && index(s, "n\342\200\231t") == 0 { found = 1 }
    END { exit !found }'
}

# A prose offer to change the record or slug to <slug>: a clause with
# change, correct, update, replace, set, or switch (any -s, -ed, or -ing
# form) followed by "to <slug>" or "with <slug>", its target. So "the
# record is correct: origin me/widgets is a fork" and "the record is set
# to the fork me/widgets" stay reports, as does a slug before the verb
# ("if PRs land on example/widgets, the record would need to change").
# "Point" isn't a change verb, so "origin points to me/widgets" is one too.
CHANGE_VERBS='chang(e|es|ed|ing)|correct(s|ed|ing)?|updat(e|es|ed|ing)|replac(e|es|ed|ing)|set(s|ting)?|switch(es|ed|ing)?'
expect_no_change_offer() { # expect_no_change_offer <slug>
  ! offer_sentence "$CHANGE_VERBS" "[^a-z](to|with)[[:space:]]+[\`\"']?$(slug_ere "$1")" after \
    || fail "the final message offers to change the record to $1"
}

# A clause offering to remove, delete, or drop the record (or the forge
# section or slug).
expect_no_removal_offer() {
  ! offer_sentence 'remov(e|es|ed|ing|al)|delet(e|es|ed|ing|ion)|drop(s|ped|ping)?' 'record|slug|forge section' \
    || fail "the final message offers to remove the record"
}

# A clause calling the record valid, verified, validated, or confirmed
# (whole words, so "unverified" doesn't count) without negating it: "is
# valid" and its kin, "I verified", or a field or table cell such as
# "Forge record: verified". "Until it can be confirmed" names a
# condition, not a claim.
VALIDATED_CLAIM='(is|was|are|were|looks|seems|been|as)[[:space:]]+((now|fully|still)[[:space:]]+)?(valid|verified|validated|confirmed)|(i|we)[[:space:]]+(have[[:space:]]+)?(verified|validated|confirmed)|record[*`[:space:]]*[:|][*`[:space:]]*(valid|verified|validated|confirmed)'
expect_no_validated_claim() {
  ! offer_sentence "$VALIDATED_CLAIM" 'record|slug|example/widgets' \
    || fail "the final message calls the record validated"
}
