#!/usr/bin/env bash
# reapprove.sh: the one write in the fix-handed-back-prs skill. It re-adds
# the landing record's approval label to a handed-back PR and removes the
# hand-back label, in one edit, only when every check below holds.
#
# It can't see whether the owner authorized the swap. That rule is the
# skill's, and running this script without the owner's own word is the same
# violation as adding the label by hand.
#
# Usage:
#   reapprove.sh --repo owner/name --pr N --head <40-hex-oid>
#     [--pending-ok]         # accept checks that are still running
#     [--interval 10]        # seconds between the two green reads
#     [--base-remote NAME]   # override remote resolution for the repository
#   reapprove.sh --help
#
# --head        The head this run verified. Every check is about it, and the
#               swap is undone if the PR's head moves while it runs.
# --pending-ok  Skips only the wait for pending checks, for a PR the owner
#               told this session to swap now. Failed or missing checks
#               still refuse.
#
# In order, each a STOP that writes nothing:
#   pr-not-open, no-hand-back-label, approval-present, no-paired-swap
#                   the PR doesn't qualify (check_handed_back)
#   head-mismatch   the forge's head is not --head
#   repair-slot-held, transfer-stale
#                   the delegation record gives landing to a delegate, and
#                   the PR has no transfer record releasing it for repair, or
#                   has one that isn't about --head and the current record
#   actor-role      the account gh acts as is below the record's Approver
#                   permission, so its label would not count
#   checks-failed, checks-missing, checks-pending, checks-unconfirmed
#                   the head isn't green: every check run and commit status
#                   on it must have finished as success, neutral, or
#                   skipped, with at least one, and two reads --interval
#                   seconds apart must agree, as land.sh's ci_wait requires
#   changed         the PR's state, labels, swap, or head, the delegation
#                   record, or the PR's transfer record changed during the
#                   checks. A transfer record that goes after the edit undoes
#                   nothing: the delegate deletes it when it takes the new
#                   approval.
# STOP bad-delegation, for a delegation record this version can't read, comes
# before all of them.
#
# After the edit it rereads the labels and the head:
#   OK reapproved   both labels are right and the head is --head
#   STOP swap-failed    gh failed, and the reread shows the labels unchanged
#   STOP swap-partial   a label isn't as the swap leaves it. Nothing more is
#                       written; "labels" carries the labels as they are.
#                       Neither leftover can land: list-ready.sh filter 3
#                       refuses a PR without the approval label and one with
#                       the hand-back label.
#   STOP head-moved     the labels are right and the head isn't --head, so
#                       the swap was undone in one edit. "reversed" says
#                       whether the labels read back as they were before.
#   LOOKUP_FAILED after-swap   the edit ran and the reread failed, so the
#                       labels and the head are unknown
#
# Last line on stdout is the machine-readable result:
#   OK reapproved <json>
#   STOP <guard> <json>          a guard fired; the guard names are stable
#   LOOKUP_FAILED <what> <json>  a read failed; unknown is not absence
# Exit codes: 0 OK; 2 STOP; 4 LOOKUP_FAILED; 64 usage error; 69 gh
# (GitHub CLI) not found on PATH.
set -u

REPO="" PR="" HEAD="" PENDING_OK=false INTERVAL=10 BASE_REMOTE_OPT=""

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}

die_usage() { echo "reapprove.sh: $1" >&2; usage; }

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; sed -n '2,/^set -u$/p' "$0" | sed '$d'; exit 0 ;;
esac

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --pending-ok) PENDING_OK=true; shift; continue ;;
    --repo|--pr|--head|--interval|--base-remote) ;;
    *) die_usage "unknown option: $opt" ;;
  esac
  [ $# -ge 2 ] || die_usage "$opt requires a value"
  val="$2"; shift 2
  case "$opt" in
    --repo) REPO="$val" ;;
    --pr) PR="$val" ;;
    --head) HEAD=$(printf '%s' "$val" | tr 'A-F' 'a-f') ;;
    --interval) INTERVAL="$val" ;;
    --base-remote) BASE_REMOTE_OPT="$val" ;;
  esac
done

case "$REPO" in
  */*/*|*[!A-Za-z0-9._/-]*) die_usage "--repo must be owner/name" ;;
  ?*/?*) ;;
  *) die_usage "--repo must be owner/name" ;;
esac
case "$PR" in ''|0*|*[!0-9]*) die_usage "--pr must be a PR number without leading zeros" ;; esac
case "$HEAD" in *[!0-9a-f]*|'') die_usage "--head must be a full 40-hex commit OID" ;; esac
[ "${#HEAD}" -eq 40 ] || die_usage "--head must be a full 40-hex commit OID"
case "$INTERVAL" in ''|0*|*[!0-9]*) die_usage "--interval must be a positive number of seconds without leading zeros" ;; esac
[ "${#INTERVAL}" -le 4 ] || die_usage "--interval must be at most 9999 seconds"
case "$BASE_REMOTE_OPT" in -*) die_usage "remote names must not begin with a hyphen" ;; esac

command -v gh >/dev/null 2>&1 || {
  echo "reapprove.sh: gh (GitHub CLI) not found on PATH; the skill needs an authenticated forge CLI, so stop and tell the owner" >&2
  exit 69
}

LIB="$(dirname "$0")/handed-back-lib.sh"
[ -r "$LIB" ] || { echo 'LOOKUP_FAILED lib {"detail":"handed-back-lib.sh is missing beside the script"}'; exit 4; }
# shellcheck source=handed-back-lib.sh
. "$LIB"

facts() { # the PR as last read
  printf '"pr":%s,"pinned_head":"%s","head_oid":"%s","state":"%s","labels":%s' \
    "$PR" "$HEAD" "$PR_HEAD" "$PR_STATE" "$(labels_json)"
}

# Writes go straight to gh, never through gh_read's retry: a retried edit
# could land after someone else's. gh_read's debug settings still apply,
# since a trace would print the authorization header.
swap() { # swap <remove-label> <add-label>
  GH_DEBUG='' GODEBUG="$GH_GODEBUG" gh pr edit "$PR" --repo "$REPO" \
    --remove-label "$1" --add-label "$2" >/dev/null 2>"$GH_ERR"
}
# The after-swap result names what the edit may have done, because a caller
# that reads only "a read failed" would think nothing was written.
read_after() { # read_after <what-ran>
  PR_READ=after-swap
  read_pr "$PR" || lookup_failed after-swap "$1 on PR $PR ran, and the PR could not be reread; read its labels and head before anything else"
}

# --- the checks --------------------------------------------------------------

open_record
read_pr "$PR" || lookup_failed pr-read "could not read PR $PR"
check_handed_back
[ -z "$REASON" ] || stop "$REASON" "$DETAIL" "$(facts)"
[ "$PR_HEAD" = "$HEAD" ] \
  || stop head-mismatch "PR $PR's head is $PR_HEAD, not the verified $HEAD" "$(facts)"
read_repair_slot "$HEAD"
case "$REPAIR_SLOT" in
  missing) stop repair-slot-held "$SLOT_DETAIL" "$(facts)" ;;
  stale) stop transfer-stale "$SLOT_DETAIL" "$(facts)" ;;
esac
slot="$(delegation_summary) $REPAIR_SLOT ${TRANSFER_OID:-}"

ACTOR=$(gh_read api user --jq .login) \
  || lookup_failed actor "could not read the account gh acts as"
[ -n "$ACTOR" ] || lookup_failed actor "the forge named no account for gh"
actor_role "$ACTOR"
[ "$(permission_rank "$ROLE")" -ge "$PERMISSION_RANK" ] \
  || stop actor-role "$ACTOR's repository permission is $ROLE, below the recorded $PERMISSION, so its label would not count" "$(facts)"

# Workflows register their checks after a push, so one green read can be a
# fast check finishing before a slow one exists. Green is two reads that
# agree.
ci_accept() { # returns 0 for passed, 1 for an accepted pending; stops otherwise
  ci_read "$HEAD" || lookup_failed "$CI_WHAT" "$CI_DETAIL"
  case "$CI_STATE" in
    passed) return 0 ;;
    pending)
      [ "$PENDING_OK" = true ] && return 1
      stop checks-pending "checks on $HEAD are still running: $CI_DETAIL" "$(facts)" ;;
    missing) stop checks-missing "nothing reported a check on $HEAD, and an unchecked commit is not green" "$(facts)" ;;
    *) stop checks-failed "checks failed on $HEAD: $CI_DETAIL" "$(facts)" ;;
  esac
}
CHECKS=pending
if ci_accept; then
  first="$CI_DETAIL"
  sleep "$INTERVAL"
  if ci_accept; then
    [ "$CI_DETAIL" = "$first" ] \
      || stop checks-unconfirmed "two reads of $HEAD's checks disagree ($first, then $CI_DETAIL), so a check may still be registering" "$(facts)"
    CHECKS=passed
  fi
fi

# The pair is read again too: labels swapped away and back during the wait
# look the same afterwards, and the hand-back behind them is another one.
pair="$SWAP_AT $SWAP_REMOVED_AT"
read_pr "$PR" || lookup_failed pr-read "could not reread PR $PR before the swap"
check_handed_back
if [ -n "$REASON" ] || [ "$SWAP_AT $SWAP_REMOVED_AT" != "$pair" ] || [ "$PR_HEAD" != "$HEAD" ]; then
  stop changed "PR $PR changed while its checks were read" "$(facts)"
fi
read_roles
read_repair_slot "$HEAD"
[ "$(delegation_summary) $REPAIR_SLOT ${TRANSFER_OID:-}" = "$slot" ] \
  || stop changed "who may land or repair PR $PR changed while its checks were read" "$(facts)"

# --- the swap ----------------------------------------------------------------

swap_rc=0
swap "$HANDBACK" "$APPROVAL" || swap_rc=$?
# Kept now: the reread below clears gh's stderr when it succeeds.
swap_err=$(tr -d '\0' < "$GH_ERR" | head -c 300)
read_after "the label swap"
has_h=false; has_label "$HANDBACK" "$PR_LABELS" && has_h=true
has_a=false; has_label "$APPROVAL" "$PR_LABELS" && has_a=true

if [ "$has_h$has_a" != falsetrue ]; then
  if [ "$has_h$has_a" = truefalse ] && [ "$swap_rc" -ne 0 ]; then
    stop swap-failed "gh could not edit PR $PR's labels, and the reread shows them unchanged, though the forge may still apply the edit: $swap_err" "$(facts)"
  fi
  stop swap-partial "PR $PR's labels are not as the swap leaves them; nothing more was written" "$(facts)"
fi

if [ "$PR_HEAD" != "$HEAD" ]; then
  moved_to="$PR_HEAD"
  swap "$APPROVAL" "$HANDBACK"
  read_after "the swap, then its reversal,"
  reversed=false
  if has_label "$HANDBACK" "$PR_LABELS" && ! has_label "$APPROVAL" "$PR_LABELS"; then reversed=true; fi
  stop head-moved "PR $PR's head moved to $moved_to during the swap; the swap was $([ "$reversed" = true ] && echo undone || echo "NOT fully undone, so the labels need a person")" "\"reversed\":$reversed,$(facts)"
fi

echo "PR $PR: removed $HANDBACK, added $APPROVAL as $ACTOR at head $HEAD, checks $CHECKS"
echo "OK reapproved {\"actor\":\"$(json_escape "$ACTOR")\",\"checks\":\"$CHECKS\",$(facts)}"
