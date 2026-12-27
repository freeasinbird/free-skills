#!/usr/bin/env bash
# list-handed-back.sh: the lookup half of the fix-handed-back-prs skill. It
# names the PRs a landing batch handed back and gathers the facts triage
# starts from: the swap, the head then and now, and the worktree that holds
# the branch. It decides nothing beyond which PRs qualify; the skill's prose
# owns the recheck, the class, and the fix.
#
# Usage:
#   list-handed-back.sh --repo owner/name [--pr N]...
#     [--base-remote NAME]   # override remote resolution for the repository
#   list-handed-back.sh --help
#
# --pr        Check only these PRs, open or not; repeatable. The script
#             fetches the default branch, reads the landing record, and scans
#             worktrees once for the whole call. Each distinct PR appears
#             once, under "handed_back" or "left_out", in the order named
#             within each list; exact repeats are read once. If any named
#             PR's read fails, the whole call ends with LOOKUP_FAILED
#             (exit 4) and prints no OK list line.
#
# A PR qualifies for "handed_back" when it is open, carries the landing
# record's hand-back label, lacks its approval label, and its timeline shows
# the lander's paired swap (paired_swap in handed-back-lib.sh): one account
# adding the hand-back label and removing an approval that counted (added by
# an account at or above Approver permission), within 60 seconds. Every other
# PR that carries the hand-back label, or that --pr named, is listed under
# "left_out" with its reason: pr-not-open, no-hand-back-label,
# approval-present, or no-paired-swap, and with the PR's "state" (OPEN,
# CLOSED, or MERGED), "head_oid", and "labels" (an array of label names) as
# read. A draft, a fork head, or a stacked base is reported, not refused.
#
# For each qualifying PR:
#   draft, base, cross_repository
#                     Facts from the PR as read; none is refused.
#   head_at_handback  The newest CI run or force-push at or before the event
#                     that added the hand-back label, read the way
#                     list-ready.sh filter 4 reads evidence; null when there
#                     is none. "head_moved" is true when the head differs
#                     from it or a force-push followed the hand-back, and
#                     null when the earlier head is unknown and no force-push
#                     followed. When "swap_undone" is true (the removed
#                     approval was one re-approval that lasted ten minutes or
#                     less, as reapprove.sh leaves when it undoes a swap),
#                     both "head_at_handback" and "head_at_approval" are null
#                     (unknown), and "head_moved" is null unless a force-push
#                     followed the hand-back.
#   head_at_approval  The same, for "approved_at" (when the removed approval
#                     was added). A push after it and before the hand-back is
#                     the lander's own, or one nobody approved.
#   comment_url       The swap actor's latest comment in the 10 minutes
#                     before the swap, or null. Its text is never printed: it
#                     is the thread's, and the session reads it there.
#   worktree          Where the branch is checked out, or null. A rebase or a
#                     bisect detaches HEAD, so a worktree paused in one is
#                     matched by the branch that operation will return to.
#                     "missing" means git lists a directory that is gone, or
#                     that has lost its .git.
#   local_tip_seen    Whether the local branch's tip is the PR's head or a
#                     head in its evidence. A tip the forge never saw may
#                     hold work that exists nowhere else.
#   labels            The PR's label names as read.
#   repair_slot       null while landing is standalone. While it's delegated,
#                     whether the delegate released this PR for repair at its
#                     current head: released, missing (no transfer record), or
#                     stale (a record of another head, generation, or PR).
#                     Only a released PR may be reworked or re-approved here.
#
# Top-level fields of the OK list JSON object: "repo", "default_branch",
# "tip", "remote", "approval", "approval_rule" (the record's wording on who
# adds the approval label), "hand_back", "approver_permission", "reviewer"
# (the record's automated reviewer, or "none"), "read_at", "handed_back",
# and "left_out", and the four delegation fields: "delegation_format" (1),
# "generation" (null with no .landing-delegation file), and "landing" and
# "cleanup", each standalone or delegated.
#
# "read_at" is the UTC time, to the second, taken just before the first PR
# row is read, so it marks the start of the reads. Rows in a multi-PR call
# can reflect different moments.
#
# The landing record is read from AGENTS.md, and the delegation record from
# .landing-delegation, at the fetched default-branch tip. A delegation record
# this version can't read is STOP bad-delegation. The script takes no lock and
# writes nothing to the forge, to a branch, or to a worktree; it only fetches
# the default branch and the delegate's transfer records.
#
# Last line on stdout is the machine-readable result:
#   OK list <json>
#   STOP <guard> <json>          a guard fired; the guard names are stable
#   LOOKUP_FAILED <what> <json>  a read failed; unknown is not absence
# Exit codes: 0 OK; 2 STOP; 4 LOOKUP_FAILED; 64 usage error; 69 gh
# (GitHub CLI) not found on PATH.
set -u

REPO="" BASE_REMOTE_OPT=""
PRS=()

usage() {
  sed -n '2,/^set -u$/p' "$0" | sed '$d' >&2
  exit 64
}

die_usage() { echo "list-handed-back.sh: $1" >&2; usage; }

add_pr() {
  local val="$1" existing
  case "$val" in ''|0*|*[!0-9]*) die_usage "--pr must be a PR number without leading zeros" ;; esac
  for existing in ${PRS[@]+"${PRS[@]}"}; do
    [ "$existing" = "$val" ] && return 0
  done
  PRS+=("$val")
}

case "${1:-}" in
  --help|-h) [ $# -eq 1 ] || usage; sed -n '2,/^set -u$/p' "$0" | sed '$d'; exit 0 ;;
esac

while [ $# -gt 0 ]; do
  opt="$1"
  case "$opt" in
    --repo|--pr|--base-remote) ;;
    *) die_usage "unknown option: $opt" ;;
  esac
  [ $# -ge 2 ] || die_usage "$opt requires a value"
  val="$2"; shift 2
  case "$opt" in
    --repo) REPO="$val" ;;
    --pr) add_pr "$val" ;;
    --base-remote) BASE_REMOTE_OPT="$val" ;;
  esac
done

case "$REPO" in
  */*/*|*[!A-Za-z0-9._/-]*) die_usage "--repo must be owner/name" ;;
  ?*/?*) ;;
  *) die_usage "--repo must be owner/name" ;;
esac
case "$BASE_REMOTE_OPT" in -*) die_usage "remote names must not begin with a hyphen" ;; esac

command -v gh >/dev/null 2>&1 || {
  echo "list-handed-back.sh: gh (GitHub CLI) not found on PATH; the skill needs an authenticated forge CLI, so stop and tell the owner" >&2
  exit 69
}

LIB="$(dirname "$0")/handed-back-lib.sh"
[ -r "$LIB" ] || { echo 'LOOKUP_FAILED lib {"detail":"handed-back-lib.sh is missing beside the script"}'; exit 4; }
# shellcheck source=handed-back-lib.sh
. "$LIB"

open_record
REPO_LC=$(printf '%s' "$REPO" | tr 'A-Z' 'a-z')

# --- worktrees -----------------------------------------------------------------

# Every worktree once, NUL-aware as land.sh's worktree_scan: the porcelain
# output is NUL-terminated fields, so a path holding a newline stays whole.
# Parallel arrays: macOS ships bash 3.2.
W_PATH=() W_REF=() W_LOCK=()
load_worktrees() {
  local field n=-1
  git worktree list --porcelain -z > "$TMPD/worktrees" 2>/dev/null \
    || lookup_failed worktree-scan "git worktree list failed"
  while IFS= read -r -d '' field; do
    case "$field" in
      "worktree "*) n=$((n + 1)); W_PATH[n]="${field#worktree }" W_REF[n]="" W_LOCK[n]=false ;;
      "branch "*) W_REF[n]="${field#branch }" ;;
      locked|"locked "*) W_LOCK[n]=true ;;
    esac
  done < "$TMPD/worktrees"
}

# The path of one of a worktree's own git files. The x keeps a trailing
# newline in the directory's name, which a bare $( ) would strip.
git_path() { # git_path <dir> <name>: sets GP, absolute
  GP=$(git -C "$1" rev-parse --git-path "$2" 2>/dev/null && printf x) || return 1
  GP="${GP%x}"; GP="${GP%$'\n'}"
  case "$GP" in /*) ;; *) GP="$1/$GP" ;; esac
}

# Is a git operation paused in the worktree? land.sh's op_probe, with each
# marker's path made absolute instead of probed from inside the directory.
# sequencer outlives CHERRY_PICK_HEAD between the steps of a series.
paused_op() { # paused_op <dir>: sets OP, empty when none
  local p
  OP=""
  for p in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_START rebase-merge rebase-apply sequencer; do
    git_path "$1" "$p" || lookup_failed op-probe "could not resolve $p inside $1"
    if [ -e "$GP" ] || [ -L "$GP" ]; then OP="$p"; return; fi
  done
}

# The branch a paused rebase or bisect will return a detached worktree to.
returns_to() { # returns_to <dir> <branch>
  local f
  for f in rebase-merge/head-name rebase-apply/head-name; do
    git_path "$1" "$f" || lookup_failed op-probe "could not resolve $f inside $1"
    [ -f "$GP" ] && [ "$(cat -- "$GP" 2>/dev/null)" = "refs/heads/$2" ] && return 0
  done
  git_path "$1" BISECT_START || lookup_failed op-probe "could not resolve BISECT_START inside $1"
  [ -f "$GP" ] && [ "$(cat -- "$GP" 2>/dev/null)" = "$2" ]
}

worktree_json() { # worktree_json <branch>: sets WT_JSON and WT_LINE
  local i match=-1 out dirty
  WT_JSON=null WT_LINE="no worktree"
  for (( i = 0; i < ${#W_PATH[@]}; i++ )); do
    if [ "${W_REF[i]}" = "refs/heads/$1" ]; then match=$i; break; fi
    if [ -z "${W_REF[i]}" ] && [ -e "${W_PATH[i]}/.git" ] && returns_to "${W_PATH[i]}" "$1"; then match=$i; break; fi
  done
  [ "$match" -ge 0 ] || return 0
  local path="${W_PATH[match]}" lock="${W_LOCK[match]}"
  # Without its .git, git -C would answer for whatever repository surrounds
  # the directory, such as the primary checkout.
  if [ ! -e "$path/.git" ]; then
    WT_JSON="{\"path\":\"$(json_escape "$path")\",\"missing\":true,\"dirty\":null,\"locked\":$lock,\"paused\":null}"
    WT_LINE="worktree $path is missing from disk, or its .git is"
    return
  fi
  # A user's status settings could hide untracked files or submodule changes,
  # and status would otherwise refresh the index, which is a write.
  out=$(git --no-optional-locks -C "$path" status --porcelain --untracked-files=normal --ignore-submodules=none 2>/dev/null) \
    || lookup_failed worktree-status "git status failed in $path"
  dirty=false; [ -z "$out" ] || dirty=true
  paused_op "$path"
  WT_JSON="{\"path\":\"$(json_escape "$path")\",\"missing\":false,\"dirty\":$dirty,\"locked\":$lock,\"paused\":"
  if [ -n "$OP" ]; then WT_JSON+="\"$OP\"}"; else WT_JSON+="null}"; fi
  WT_LINE="worktree $path, dirty $dirty, locked $lock, paused ${OP:-no}"
}

# --- one PR's facts --------------------------------------------------------------

json_or_null() { if [ -n "$1" ]; then printf '"%s"' "$(json_escape "$1")"; else printf null; fi; }

# The heads the forge saw, oldest first, the way filter 4 reads them: force
# pushes from the timeline, and pull_request runs from this repository that
# are no older than the PR. A fork's head gets no runs, since a same-named
# branch here is another branch.
read_evidence() { # writes $TMPD/evidence: time, commit, kind
  local kind at sec name actor sha runs
  : > "$TMPD/evidence.raw"
  while IFS=$'\t' read -r kind at sec name actor sha; do
    [ "$kind" = head_ref_force_pushed ] || continue
    printf '%s\t%s\tforce-push\n' "$at" "$sha" >> "$TMPD/evidence.raw"
  done <<< "$EVENTS"
  if [ "$PR_CROSS" = false ]; then
    runs=$(gh_read api -X GET --paginate "repos/$REPO/actions/runs" -f event=pull_request \
      -f branch="$PR_BRANCH" -f per_page=100 \
      --jq ".workflow_runs[] | select((.head_repository.full_name // \"\" | ascii_downcase) == \"$REPO_LC\") | [.created_at, .head_sha] | @tsv") \
      || lookup_failed actions-runs "could not read PR $PR_NUM's CI runs"
    while IFS=$'\t' read -r at sha; do
      [ -n "$at" ] || continue
      [[ "$at" < "$PR_CREATED" ]] && continue
      printf '%s\t%s\tci-run\n' "$at" "$sha" >> "$TMPD/evidence.raw"
    done <<< "$runs"
  fi
  sort -t $'\t' -k1,1 "$TMPD/evidence.raw" > "$TMPD/evidence"
}

# The swap actor's latest comment in the 10 minutes before the swap. The
# author is matched here, not in the jq program, so a login never becomes
# part of one.
read_comment() { # sets COMMENT_URL
  local rows login sec url best=-1
  COMMENT_URL=""
  rows=$(gh_read api --paginate "repos/$REPO/issues/$PR_NUM/comments?per_page=100" \
    --jq '.[] | [(.user.login // "-"), (.created_at | fromdateiso8601 | tostring), .html_url] | @tsv') \
    || lookup_failed comments "could not read PR $PR_NUM's comments"
  while IFS=$'\t' read -r login sec url; do
    [ "$login" = "$SWAP_ACTOR" ] || continue
    case "$sec" in ''|*[!0-9]*) lookup_failed comments "a comment on PR $PR_NUM carries no readable time" ;; esac
    [ "$sec" -le "$SWAP_SEC" ] && [ $(( SWAP_SEC - sec )) -le 600 ] && [ "$sec" -ge "$best" ] || continue
    best="$sec" COMMENT_URL="$url"
  done <<< "$rows"
}

describe() { # prints the PR's lines and appends its JSON to $TMPD/listed
  local at sha kind h0="" ha="" moved later="" tip="" seen=null
  read_evidence
  while IFS=$'\t' read -r at sha kind; do
    [[ "$at" > "$SWAP_APPROVED_AT" ]] || ha="$sha"
    if [[ "$at" > "$SWAP_AT" ]]; then
      [ "$kind" != force-push ] || later=true
    else
      h0="$sha"
    fi
  done < "$TMPD/evidence"
  # An undone swap is dated after the push that undid it, so its pair says
  # nothing about either head.
  [ "$SWAP_UNDONE" = false ] || { h0=""; ha=""; }
  if [ -n "$later" ]; then moved=true
  elif [ -z "$h0" ]; then moved=null
  elif [ "$h0" = "$PR_HEAD" ]; then moved=false
  else moved=true
  fi
  read_comment
  read_repair_slot "$PR_HEAD"
  # A fork's branch name says nothing about a branch here.
  WT_JSON=null WT_LINE="no worktree (the head branch is in another repository)"
  if [ "$PR_CROSS" = false ]; then
    worktree_json "$PR_BRANCH"
    tip=$(git rev-parse --verify --quiet "refs/heads/$PR_BRANCH^{commit}") || tip=""
    if [ -n "$tip" ]; then
      seen=false
      if [ "$tip" = "$PR_HEAD" ] || cut -f2 "$TMPD/evidence" | grep -qxF -- "$tip"; then seen=true; fi
    fi
  fi
  echo "  #$PR_NUM $(json_escape "$PR_BRANCH") head ${PR_HEAD:0:7}, at the hand-back ${h0:-unknown}, moved $moved"
  echo "    swap by $SWAP_ACTOR at $SWAP_AT, comment ${COMMENT_URL:-not found}"
  echo "    $(json_escape "$WT_LINE"); local tip ${tip:-none}, seen by the forge $seen"
  [ -z "$REPAIR_SLOT" ] || echo "    repair slot $REPAIR_SLOT${SLOT_DETAIL:+: $(json_escape "$SLOT_DETAIL")}"
  {
    printf ',{"number":%s,"draft":%s,"base":"%s","cross_repository":%s,' "$PR_NUM" "$PR_DRAFT" "$(json_escape "$PR_BASE")" "$PR_CROSS"
    printf '"head_branch":"%s","head_oid":"%s",' "$(json_escape "$PR_BRANCH")" "$PR_HEAD"
    printf '"head_at_approval":%s,"head_at_handback":%s,' "$(json_or_null "$ha")" "$(json_or_null "$h0")"
    printf '"head_moved":%s,"swap_undone":%s,' "$moved" "$SWAP_UNDONE"
    printf '"handed_back_at":"%s","approved_at":"%s","approval_removed_at":"%s",' "$SWAP_AT" "$SWAP_APPROVED_AT" "$SWAP_REMOVED_AT"
    printf '"handed_back_by":"%s","approved_by":"%s",' "$(json_escape "$SWAP_ACTOR")" "$(json_escape "$SWAP_APPROVER")"
    printf '"comment_url":%s,"worktree":%s,' "$(json_or_null "$COMMENT_URL")" "$WT_JSON"
    printf '"local_tip":%s,"local_tip_seen":%s,"labels":%s,"repair_slot":%s}' "$(json_or_null "$tip")" "$seen" "$(labels_json)" "$(json_or_null "$REPAIR_SLOT")"
  } >> "$TMPD/listed"
}

# --- the list --------------------------------------------------------------------

read_named_pr() {
  local pr="$1" line count=0
  ROW=""
  gh_read pr view "$pr" --repo "$REPO" --json "$PR_FIELDS" --jq "$PR_ROW" > "$TMPD/one" \
    || lookup_failed pr-read "could not read PR $pr"
  while IFS= read -r line || [ -n "$line" ]; do
    [ -n "$line" ] || continue
    count=$((count + 1))
    if [ "$count" -eq 1 ]; then ROW="$line"
    else lookup_failed pr-read "the forge returned more than one row for PR $pr"
    fi
  done < "$TMPD/one"
  [ "$count" -eq 1 ] || lookup_failed pr-read "the forge returned nothing for PR $pr"
  pr_row "$pr" "$ROW"
}

classify_pr() {
  check_handed_back
  if [ -n "$REASON" ]; then
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$PR_NUM" "$REASON" "$PR_STATE" "$PR_HEAD" "$(labels_json)" "$DETAIL" >> "$TMPD/left"
  else
    describe
  fi
}

: > "$TMPD/prs"; : > "$TMPD/listed"; : > "$TMPD/left"
load_worktrees
READ_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)
NAMED_ROWS=()
if [ "${#PRS[@]}" -gt 0 ]; then
  for (( i = 0; i < ${#PRS[@]}; i++ )); do
    read_named_pr "${PRS[i]}"
    NAMED_ROWS[i]="$ROW"
  done
else
  gh_read pr list --repo "$REPO" --state open --limit 1000 \
    --json "$PR_FIELDS" --jq ".[] | $PR_ROW" > "$TMPD/prs" \
    || lookup_failed pr-list "could not list $REPO's open PRs"
  # A full page may not be the whole list, and a PR past it would go missing
  # from both lists without a word.
  [ "$(grep -c . "$TMPD/prs")" -lt 1000 ] \
    || lookup_failed pr-list "$REPO has 1000 or more open PRs, so the list may be cut short; name PRs with --pr"
fi

echo "landing record: approval $APPROVAL by $PERMISSION or higher, hand-back $HANDBACK, reviewer $REVIEWER"
delegation_summary
echo "handed back:"
if [ "${#PRS[@]}" -gt 0 ]; then
  for (( i = 0; i < ${#PRS[@]}; i++ )); do
    pr_row "${PRS[i]}" "${NAMED_ROWS[i]}"
    classify_pr
  done
else
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    pr_row "" "$row"
    # An unnamed PR without the hand-back label was never in question.
    if ! has_label "$HANDBACK" "$PR_LABELS"; then continue; fi
    classify_pr
  done < "$TMPD/prs"
fi
[ -s "$TMPD/listed" ] || echo "  (none)"
echo "left out:"
left_json=""
while IFS=$'\t' read -r num reason state head labels detail; do
  echo "  #$num $reason: $detail"
  left_json+=",{\"number\":$num,\"reason\":\"$reason\",\"detail\":\"$(json_escape "$detail")\",\"state\":\"$state\",\"head_oid\":\"$head\",\"labels\":$labels}"
done < "$TMPD/left"
[ -n "$left_json" ] || echo "  (none)"
listed=$(cat -- "$TMPD/listed")
echo "OK list {\"repo\":\"$REPO\",\"default_branch\":\"$(json_escape "$DEFAULT")\",\"tip\":\"$TIP\",\"remote\":\"$(json_escape "$REMOTE")\",\"approval\":\"$(json_escape "$APPROVAL")\",\"approval_rule\":\"$(json_escape "$(record_value Approval)")\",\"hand_back\":\"$(json_escape "$HANDBACK")\",\"approver_permission\":\"$PERMISSION\",\"reviewer\":\"$REVIEWER\",\"read_at\":\"$READ_AT\",$(delegation_fields),\"handed_back\":[${listed#,}],\"left_out\":[${left_json#,}]}"
