#!/usr/bin/env bash
# Regression matrix for land-approved-prs' landing engine, land.sh. Offline and deterministic:
# a PATH shim replaces gh (serving canned JSON through the caller's own
# --jq filter, so a wrong field name fails a test rather than silently
# matching nothing), while git runs for real against scratch repositories
# with file:// remotes, because the hazards this script guards (ignored
# files, tag shadowing, worktree parsing, ancestry) live in git itself.
#
# Grown one adversarial case per verified hazard in the work unit's
# decision note (devlog/2026-07-24-2311-self-merge-resync-guards.md); add
# a case with every future fix so the class stops recurring one finding
# at a time.
#
# Set LAND_SCRIPT to test a different copy of the script.
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="${LAND_SCRIPT:-$ROOT/skills/land-approved-prs/land.sh}"
[ -f "$SCRIPT" ] || { echo "not found: $SCRIPT" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
# Run from scratch, outside any repository: a git -C "$var" whose var came
# back empty then fails instead of acting on the checkout this runs from.
cd "$TMP" || exit 1
SHIM="$TMP/dead"; FIX="$TMP/fix"; SHIMD="$TMP/shim"
mkdir -p "$SHIM" "$FIX" "$SHIMD"
printf '#!/bin/sh\nexit 1\n' > "$SHIM/gh"
chmod +x "$SHIM/gh"

pass=0; fail=0; skip=0

# --- validation half: dead gh shim ------------------------------------------
# Any input that passes validation reaches the first forge read against the
# dead shim and exits 4 (LOOKUP_FAILED); rejected input exits 64 first.

t() {
  expected="$1"; desc="$2"; shift 2
  PATH="$SHIM:$PATH" bash "$SCRIPT" "$@" >/dev/null 2>&1
  got=$?
  if [ "$got" -eq "$expected" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL ($got != $expected): $desc: $*" >&2
  fi
}

OID=0123456789abcdef0123456789abcdef01234567

t 4 "valid check reaches the forge read" check --pr 83 --repo owner/name
t 4 "check with a pinned head reaches the forge read" check --pr 83 --repo owner/name --head "$OID"
t 64 "check with an abbreviated head" check --pr 83 --repo owner/name --head 0123456
t 4 "valid merge reaches the forge read" merge --pr 83 --repo owner/name --head "$OID"
t 4 "valid rerun reaches the forge read" rerun --pr 83 --repo owner/name --head "$OID"
t 64 "cleanup is no longer a phase" cleanup --pr 83 --repo owner/name --head "$OID"
t 4 "uppercase head normalized" merge --pr 83 --repo owner/name --head "$(printf '%s' "$OID" | tr 'a-f' 'A-F')"
t 4 "valid land reaches the forge read" land --pr 83 --repo owner/name --head "$OID"
t 4 "land dry run reaches the forge read" land --pr 83 --repo owner/name --head "$OID" --dry-run
t 4 "zero CI cap is accepted" land --pr 83 --repo owner/name --head "$OID" --ci-cap-minutes 0

t 64 "no arguments at all"
t 64 "unknown phase" tidy --pr 83 --repo owner/name
t 64 "missing repo" check --pr 83
t 64 "missing pr" check --repo owner/name
t 64 "trailing bare option" check --pr 83 --repo
t 64 "unknown option" check --pr 83 --repo owner/name --bogus x
t 64 "pr zero" check --pr 0 --repo owner/name
t 64 "pr leading zeros" check --pr 007 --repo owner/name
t 64 "pr non-numeric" check --pr abc --repo owner/name
t 64 "pr negative reads as usage error" check --pr -5 --repo owner/name
t 64 "repo extra segment" check --pr 83 --repo a/b/c
t 64 "repo query injection" check --pr 83 --repo 'a/b?x=1'
t 64 "repo missing name" check --pr 83 --repo a/
t 64 "merge without head" merge --pr 83 --repo owner/name
t 64 "land without head" land --pr 83 --repo owner/name
t 64 "rerun without head" rerun --pr 83 --repo owner/name
t 64 "dry run takes no value" land --pr 83 --repo owner/name --head "$OID" --dry-run yes
t 64 "dry run outside land never merges" merge --pr 83 --repo owner/name --head "$OID" --dry-run
t 64 "dry run is not a rerun option" rerun --pr 83 --repo owner/name --head "$OID" --dry-run
t 4 "rerun with infra retry reaches the forge read" rerun --pr 83 --repo owner/name --head "$OID" --infra-retry
t 64 "infra retry outside rerun" land --pr 83 --repo owner/name --head "$OID" --infra-retry
t 64 "infra retry takes no value" rerun --pr 83 --repo owner/name --head "$OID" --infra-retry yes
t 4 "valid prepare reaches the forge read" prepare --pr 83 --repo owner/name --head "$OID" --onto "$OID"
t 4 "valid prepared land reaches the forge read" land --pr 83 --repo owner/name --head "$OID" --prepared "$OID"
t 64 "prepare without onto" prepare --pr 83 --repo owner/name --head "$OID"
t 64 "prepare without head" prepare --pr 83 --repo owner/name --onto "$OID"
t 64 "short onto" prepare --pr 83 --repo owner/name --head "$OID" --onto 0123456
t 64 "non-hex prepared" land --pr 83 --repo owner/name --head "$OID" --prepared "${OID%?}g"
t 64 "prepared with a dry run" land --pr 83 --repo owner/name --head "$OID" --prepared "$OID" --dry-run
t 64 "prepared outside land" merge --pr 83 --repo owner/name --head "$OID" --prepared "$OID"
t 64 "onto outside prepare" land --pr 83 --repo owner/name --head "$OID" --onto "$OID"
t 64 "worktree outside drop and prepare" land --pr 83 --repo owner/name --head "$OID" --worktree /x
t 64 "prepare with an empty worktree" prepare --pr 83 --repo owner/name --head "$OID" --onto "$OID" --worktree ''
t 64 "drop without worktree" drop --pr 83 --repo owner/name
t 64 "drop with an empty worktree" drop --pr 83 --repo owner/name --worktree ''
# drop reads nothing from the forge, so a path it refuses stops before the
# dead shim is reached.
t 2 "drop refuses a missing path" drop --pr 83 --repo owner/name --worktree /nonexistent/land-wt.abcdef/wt
t 64 "ci cap non-numeric" land --pr 83 --repo owner/name --head "$OID" --ci-cap-minutes xyz
t 64 "ci cap leading zeros" land --pr 83 --repo owner/name --head "$OID" --ci-cap-minutes 08
t 64 "ci cap beyond arithmetic bound" land --pr 83 --repo owner/name --head "$OID" --ci-cap-minutes 10000000
t 64 "head abbreviated" merge --pr 83 --repo owner/name --head 0123456
t 64 "head non-hex" merge --pr 83 --repo owner/name --head zz23456789abcdef0123456789abcdef01234567
t 64 "interval zero" check --pr 83 --repo owner/name --interval 0
t 64 "interval leading zeros" check --pr 83 --repo owner/name --interval 08
t 64 "interval beyond arithmetic bound" check --pr 83 --repo owner/name --interval 1000000000
t 64 "cap non-numeric" check --pr 83 --repo owner/name --cap-minutes xyz
t 64 "cap leading zeros" check --pr 83 --repo owner/name --cap-minutes 08
t 64 "cap beyond arithmetic bound" check --pr 83 --repo owner/name --cap-minutes 10000000
t 64 "base-remote leading hyphen" land --pr 83 --repo owner/name --head "$OID" --base-remote --upload-pack=/x
t 64 "head-remote leading hyphen" land --pr 83 --repo owner/name --head "$OID" --head-remote -r
t 64 "help with another argument" --help extra
t 64 "short help with another argument" -h extra
t 64 "phase followed by help" land --help

# Help: prints the header on stdout, exits 0, needs only sed (no gh or git).
BASH_BIN=$(command -v bash)
mkdir "$TMP/sed-only"
ln -s "$(command -v sed)" "$TMP/sed-only/sed"
awk 'NR == 1 { next } /^#/ { print; next } { exit }' "$SCRIPT" > "$TMP/help.want"
PATH="$TMP/sed-only" "$BASH_BIN" "$SCRIPT" --help > "$TMP/help.out" 2> "$TMP/help.err"
got=$?
if [ "$got" -eq 0 ] && [ ! -s "$TMP/help.err" ] && cmp -s "$TMP/help.want" "$TMP/help.out"; then
  pass=$((pass + 1))
else
  fail=$((fail + 1)); echo "FAIL ($got != 0): --help output or stderr mismatch" >&2
fi
PATH="$TMP/sed-only" "$BASH_BIN" "$SCRIPT" -h > "$TMP/h.out" 2> "$TMP/h.err"
got=$?
if [ "$got" -eq 0 ] && [ ! -s "$TMP/h.err" ] && cmp -s "$TMP/help.out" "$TMP/h.out"; then
  pass=$((pass + 1))
else
  fail=$((fail + 1)); echo "FAIL ($got != 0): -h output or stderr mismatch" >&2
fi

# Missing gh: preflight must exit 69 immediately.
NOGH=$(mktemp -d)
MISSING_GH_ERR="$TMP/missing-gh.err"
PATH="$NOGH" "$BASH_BIN" "$SCRIPT" check --pr 83 --repo owner/name \
  >/dev/null 2>"$MISSING_GH_ERR"
got=$?
if [ "$got" -eq 69 ]; then pass=$((pass + 1)); else
  fail=$((fail + 1)); echo "FAIL ($got != 69): missing gh preflight" >&2
fi
if grep -qF 'stop and hand off unless another authenticated PR-host CLI' \
  "$MISSING_GH_ERR"; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  echo "FAIL: missing gh preflight did not stop and hand off" >&2
fi
rm -rf "$NOGH"

# Git before 2.42 has no show-ref --exists. Keep raw-ref detection on the
# older symbolic-ref plus show-ref --verify primitives.
if grep -qF 'git show-ref --exists' "$SCRIPT"; then
  fail=$((fail + 1))
  echo "FAIL: script requires version-new git show-ref --exists" >&2
else
  pass=$((pass + 1))
fi

# --- behavior half: fixture-serving gh shim + real scratch git repos --------

if ! command -v jq >/dev/null 2>&1; then
  skip=1
  echo "SKIP: behavior cases need jq on PATH; only validation ran" >&2
else

{
  echo '#!/bin/bash'
  echo "FIX=\"$FIX\""
  cat <<'SHIMEOF'
echo "$*" >> "$FIX/calls.log"
# Real gh under GH_DEBUG (or the legacy DEBUG when GH_DEBUG is unset), and
# Go whenever GODEBUG contains http2debug=1 or =2, write request headers to
# stderr on every call.
if [ -n "${GH_DEBUG:-}" ] || { [ -z "${GH_DEBUG+set}" ] && [ -n "${DEBUG:-}" ]; } \
   || [[ "${GODEBUG:-}" == *http2debug=[12]* ]]; then
  echo "> Authorization: token SECRET-313" >&2
fi
# A fail-* file fails each call whose arguments contain its first line, as
# real gh reports a failure: the message on stderr, exit 1. An optional
# second line fails only that many matching calls, and an optional third
# line serves that many matching calls first; a .left file counts both
# down, and every other matching call is served as usual.
for f in "$FIX"/fail-*; do
  [ -e "$f" ] || continue
  case "$f" in *.left) continue ;; esac
  pat='' times='' after=''
  { IFS= read -r pat; IFS= read -r times; IFS= read -r after; } < "$f"
  case "$*" in *"$pat"*) ;; *) continue ;; esac
  if [ -n "$times" ]; then
    [ -f "$f.left" ] || echo "${after:-0} $times" > "$f.left"
    read -r skip left < "$f.left"
    if [ "$skip" -gt 0 ]; then echo "$((skip - 1)) $left" > "$f.left"; continue; fi
    [ "$left" -gt 0 ] || continue
    echo "0 $((left - 1))" > "$f.left"
  fi
  [ -f "$FIX/gh-stderr" ] && cat "$FIX/gh-stderr" >&2
  exit 1
done
jsonval='' jqval='' prev='' sub='' api='' paginate=''
for a in "$@"; do
  case "$prev" in
    --json) jsonval="$a" ;;
    --jq) jqval="$a" ;;
  esac
  case "$a" in
    --json=*) jsonval="${a#--json=}" ;;
    --jq=*) jqval="${a#--jq=}" ;;
    pr|api|run) [ -z "$sub" ] && sub="$a" ;;
    view|list|merge) [ "$sub" = pr ] && [ -z "${verb:-}" ] && verb="$a" ;;
    rerun|cancel) [ "$sub" = run ] && [ -z "${verb:-}" ] && verb="$a" ;;
    repos/*) api="$a" ;;
    graphql) [ "$sub" = api ] && [ -z "$api" ] && api=graphql ;;
    --paginate) paginate=1 ;;
    --head=*) headflag=1 ;;
    --base=*) baseflag=1 ;;
  esac
  prev="$a"
done
fixture=''
if [ "$sub" = api ]; then
  case "$api" in
    graphql) fixture="$FIX/force-pushes.json" ;;
    */rules/branches/*)
      # A failed read as real gh reports it: the error body on stdout, the
      # message and status on stderr, exit 1.
      if [ -f "$FIX/rules-error.json" ]; then
        cat "$FIX/rules-error.json"
        cat "$FIX/gh-stderr" >&2
        exit 1
      fi
      fixture="$FIX/rules.json" ;;
    */commits/*/check-runs*)
      fixture="$FIX/checks.json"
      # A rerun that registers late: this read still sees the old check
      # runs, and every later read sees the rerun jobs.
      if [ -f "$FIX/swap-armed" ]; then
        cp "$FIX/checks.json" "$FIX/checks-stale.json"
        fixture="$FIX/checks-stale.json"
        cp "$FIX/checks-after-rerun.json" "$FIX/checks.json"
        rm -f "$FIX/swap-armed"
      fi ;;
    */commits/*/status*) fixture="$FIX/status.json" ;;
    */actions/runs\?*)
      # The head's workflow runs: runs.json on the first read, then
      # runs-next.json when present, as runs finish between polls.
      fixture="$FIX/runs.json"
      if [ -f "$FIX/runs-next.json" ]; then
        [ -f "$FIX/runs-read-once" ] && fixture="$FIX/runs-next.json"
        : > "$FIX/runs-read-once"
      fi ;;
    */actions/runs/*/jobs*)
      run="${api%%/jobs*}"; fixture="$FIX/run-${run##*/}-jobs.json" ;;
    */actions/jobs/*/logs)
      # A job's raw log, served without --jq as the forge serves it.
      job="${api%/logs}"; fixture="$FIX/job-${job##*/}.txt" ;;
    */actions/jobs/*) fixture="$FIX/job-${api##*/}.json" ;;
    */check-runs/*/annotations*)
      job="${api%%/annotations*}"; fixture="$FIX/annotations-${job##*/}.json" ;;
    */git/ref/heads/*) fixture="$FIX/base-ref.json" ;;
    */pulls\?*) fixture="$FIX/fork-shared.json" ;;
    */pulls/[0-9]*) fixture="$FIX/pr-rest.json" ;;
    repos/*/*)
      if [ -f "$FIX/repo-next.json" ]; then
        if [ -f "$FIX/repo-read-once" ]; then
          fixture="$FIX/repo-next.json"
        else
          fixture="$FIX/repo.json"
          : > "$FIX/repo-read-once"
        fi
      else
        fixture="$FIX/repo.json"
      fi
      ;;
  esac
elif [ "$sub" = pr ] && [ "${verb:-}" = view ]; then
  case "$jsonval" in
    *headRefName*|*headRefOid*) fixture="$FIX/pr-full.json" ;;
    *mergedAt*) fixture="$FIX/pr-state.json" ;;
    title) fixture="$FIX/title.json" ;;
  esac
elif [ "$sub" = pr ] && [ "${verb:-}" = list ]; then
  if [ -n "${headflag:-}" ]; then fixture="$FIX/shared.json"
  elif [ -n "${baseflag:-}" ]; then fixture="$FIX/stacked.json"; fi
elif [ "$sub" = run ] && [ "${verb:-}" = cancel ]; then
  # gh run cancel: on success the run finishes cancelled, so later reads
  # of the head's runs serve runs-after-cancel.json.
  printf 'GH_DEBUG=%s GODEBUG=%s\n' "${GH_DEBUG-<unset>}" "${GODEBUG-<unset>}" >> "$FIX/rerun-env.log"
  [ ! -f "$FIX/runs-after-cancel.json" ] || cp "$FIX/runs-after-cancel.json" "$FIX/runs.json"
  exit 0
elif [ "$sub" = run ]; then
  # gh run rerun: record the debug settings it ran under, exit with the
  # fixture's code, and on success let the rerun jobs replace the failed
  # check runs when the scenario supplies them.
  printf 'GH_DEBUG=%s GODEBUG=%s\n' "${GH_DEBUG-<unset>}" "${GODEBUG-<unset>}" >> "$FIX/rerun-env.log"
  rc=0
  [ -f "$FIX/rerun-rc" ] && rc=$(cat "$FIX/rerun-rc")
  if [ "$rc" -ne 0 ]; then echo "rerun refused by fixture" >&2; exit "$rc"; fi
  if [ -f "$FIX/rerun-registers-late" ]; then : > "$FIX/swap-armed"
  elif [ -f "$FIX/checks-after-rerun.json" ]; then
    cp "$FIX/checks-after-rerun.json" "$FIX/checks.json"
  fi
  exit 0
elif [ "$sub" = pr ] && [ "${verb:-}" = merge ]; then
  # gh pr merge: merge-rc fails every call, merge-fails fails that many
  # calls first, merge-stderr replaces the refusal text, a success
  # installs pr-state-after-merge.json as the PR's state, and a failure
  # installs pr-state-after-refusal.json.
  printf 'GH_DEBUG=%s GODEBUG=%s\n' "${GH_DEBUG-<unset>}" "${GODEBUG-<unset>}" >> "$FIX/merge-env.log"
  rc=0
  [ -f "$FIX/merge-rc" ] && rc=$(cat "$FIX/merge-rc")
  if [ -f "$FIX/merge-fails" ] && [ "$(cat "$FIX/merge-fails")" -gt 0 ]; then
    echo $(( $(cat "$FIX/merge-fails") - 1 )) > "$FIX/merge-fails"
    rc=1
  fi
  if [ "$rc" -ne 0 ]; then
    if [ -f "$FIX/merge-stderr" ]; then cat "$FIX/merge-stderr" >&2
    else echo "merge refused by fixture" >&2; fi
    [ ! -f "$FIX/pr-state-after-refusal.json" ] \
      || cp "$FIX/pr-state-after-refusal.json" "$FIX/pr-state.json"
  elif [ -f "$FIX/pr-state-after-merge.json" ]; then
    cp "$FIX/pr-state-after-merge.json" "$FIX/pr-state.json"
  fi
  exit "$rc"
fi
if [ "$fixture" = "$FIX/pr-full.json" ] && [ -f "$FIX/pr-next-armed" ]; then
  if [ -f "$FIX/pr-read-once" ]; then fixture="$FIX/pr-next.json"
  else : > "$FIX/pr-read-once"; fi
fi
if [ -z "$fixture" ] || [ ! -f "$fixture" ]; then
  [ -f "$FIX/gh-stderr" ] && cat "$FIX/gh-stderr" >&2
  exit 1
fi
# A live head: report the scratch remote's current head OID, as the forge
# would after a push.
if [ "$fixture" = "$FIX/pr-full.json" ] && [ -f "$FIX/live-remote" ]; then
  live=$(git -C "$(cat "$FIX/live-remote")" rev-parse \
    "refs/heads/$(jq -r .headRefName "$fixture")") || exit 1
  jq --arg o "$live" '.headRefOid = $o' "$fixture" > "$FIX/pr-live.json"
  fixture="$FIX/pr-live.json"
fi
# A read that works can still write to stderr; none of it may reach a
# later failure's excerpt.
echo "gh: notice from a read that worked" >&2
if [ -n "$jqval" ]; then
  if [ -n "$paginate" ] \
     && [ "$fixture" = "$FIX/rules.json" ] \
     && [ -f "$FIX/rules-page2-fail" ]; then
    # Page 1's output, then a failure, as gh --paginate streams it. A count
    # in the file fails only that many reads.
    left=$(cat "$FIX/rules-page2-fail")
    if [ -z "$left" ] || [ "$left" -gt 0 ]; then
      [ -z "$left" ] || echo $((left - 1)) > "$FIX/rules-page2-fail"
      jq -r "$jqval" "$fixture"
      exit 1
    fi
  fi
  if [ -n "$paginate" ] \
     && [ "$fixture" = "$FIX/force-pushes.json" ] \
     && [ -f "$FIX/force-pushes-page2.json" ]; then
    exec jq -r "$jqval" "$fixture" "$FIX/force-pushes-page2.json"
  fi
  if [ -n "$paginate" ] \
     && [ "$fixture" = "$FIX/rules.json" ] \
     && [ -f "$FIX/rules-page2.json" ]; then
    exec jq -r "$jqval" "$fixture" "$FIX/rules-page2.json"
  fi
  exec jq -r "$jqval" "$fixture"
fi
exec cat "$fixture"
SHIMEOF
} > "$SHIMD/gh"
chmod +x "$SHIMD/gh"

SCENARIO=""
scenario() {
  SCENARIO="$1"
  rm -f "$FIX"/*.json "$FIX"/calls.log "$FIX"/merge-rc "$FIX"/merge-env.log \
    "$FIX"/repo-read-once "$FIX"/rules-page2-fail "$FIX"/live-remote \
    "$FIX"/pr-next-armed "$FIX"/pr-read-once "$FIX"/gh-stderr "$FIX"/fail-* \
    "$FIX"/runs-read-once "$FIX"/rerun-rc "$FIX"/rerun-env.log \
    "$FIX"/rerun-registers-late "$FIX"/swap-armed "$FIX"/job-*.txt \
    "$FIX"/git-fetch-* "$FIX"/merge-fails "$FIX"/merge-stderr
  SCEN="$TMP/scen-$((pass + fail))"
  mkdir -p "$SCEN"
}
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $SCENARIO: $1" >&2; }
run_sm() {
  OUT=$(cd "$WORK" && PATH="$SHIMD:$PATH" bash "$SCRIPT" "$@" 2>"$FIX/stderr")
  RC=$?
}
run_sm_with_git_shim() { # run_sm_with_git_shim <shim-dir> <args...>
  local git_shim="$1"
  shift
  OUT=$(cd "$WORK" && PATH="$SHIMD:$git_shim:$PATH" bash "$SCRIPT" "$@" 2>"$FIX/stderr")
  RC=$?
}
# FETCH_SHIM fails each git fetch whose arguments contain the first line
# of $FIX/git-fetch-fail, writing $FIX/git-fetch-stderr and exiting 128 as
# git does. A second line caps how many matching calls fail (absent: all);
# with $FIX/git-fetch-fake-ok, a matching call past the cap writes the same
# stderr and exits 0 without fetching. $FIX/git-fetch-calls counts the
# matching calls. Every other git command runs the real git.
FETCH_SHIM="$TMP/fetch-shim"
mkdir -p "$FETCH_SHIM"
{
  echo '#!/bin/bash'
  printf 'REAL_GIT=%q\n' "$(command -v git)"
  printf 'FIX=%q\n' "$FIX"
  cat <<'FETCHEOF'
if [ "${1:-}" = fetch ] && [ -f "$FIX/git-fetch-fail" ]; then
  { IFS= read -r match; IFS= read -r cap; } < "$FIX/git-fetch-fail"
  case " $* " in
    *"$match"*)
      n=$(( $(cat "$FIX/git-fetch-calls" 2>/dev/null || echo 0) + 1 ))
      echo "$n" > "$FIX/git-fetch-calls"
      if [ -z "$cap" ] || [ "$n" -le "$cap" ]; then
        cat "$FIX/git-fetch-stderr" >&2; exit 128
      fi
      if [ -f "$FIX/git-fetch-fake-ok" ]; then
        cat "$FIX/git-fetch-stderr" >&2; exit 0
      fi
      ;;
  esac
fi
exec "$REAL_GIT" "$@"
FETCHEOF
} > "$FETCH_SHIM/git"
chmod +x "$FETCH_SHIM/git"
fetch_fail_fx() { # fetch_fail_fx <arg-text> <cap-or-empty> <stderr>
  printf '%s\n%s\n' "$1" "$2" > "$FIX/git-fetch-fail"
  printf '%s\n' "$3" > "$FIX/git-fetch-stderr"
}
want_fetch_calls() { # want_fetch_calls <count>: matching git fetch calls
  local n
  n=$(cat "$FIX/git-fetch-calls" 2>/dev/null)
  [ "${n:-0}" -eq "$1" ] && ok || bad "${n:-0} matching git fetch calls, want $1"
}
want_rc() { if [ "$RC" -eq "$1" ]; then ok; else bad "exit $RC, want $1 (out: $OUT; err: $(tail -c 200 "$FIX/stderr" 2>/dev/null))"; fi; }
want_out() { case "$OUT" in *"$1"*) ok ;; *) bad "stdout lacks '$1' (got: $OUT)" ;; esac; }
want_err() { grep -qF -- "$1" "$FIX/stderr" && ok || bad "stderr lacks '$1' (got: $(tail -c 200 "$FIX/stderr"))"; }
want_no_out() { case "$OUT" in *"$1"*) bad "stdout has '$1' (got: $OUT)" ;; *) ok ;; esac; }
want_call() {
  if grep -qF -- "$1" "$FIX/calls.log" 2>/dev/null; then ok; else
    bad "no gh call contained '$1' (log: $(cat "$FIX/calls.log" 2>/dev/null | tr '\n' ';'))"
  fi
}
want_no_call() {
  if grep -qF -- "$1" "$FIX/calls.log" 2>/dev/null; then
    bad "a gh call contained '$1'"
  else ok; fi
}
want_calls() { # want_calls <count> <text>: exactly <count> gh calls contained <text>
  local n
  n=$(grep -cF -- "$2" "$FIX/calls.log" 2>/dev/null)
  [ "${n:-0}" -eq "$1" ] && ok || bad "${n:-0} gh calls contained '$2', want $1"
}
want_no_err() { grep -qF -- "$1" "$FIX/stderr" && bad "stderr has '$1'" || ok; }

# pr_full <state> <head> <base> <headOid> <fork> <owner> <name>
# The url's host is what remote auto-resolution matches; .invalid is the
# RFC 2606 reserved TLD, so nothing here can ever touch a real network.
pr_full() {
  jq -n --arg s "$1" --arg h "$2" --arg b "$3" --arg o "$4" \
        --argjson f "$5" --arg ow "$6" --arg rn "$7" \
    '{state:$s, headRefName:$h, baseRefName:$b, headRefOid:$o,
      title:"T",
      isCrossRepository:$f,
      headRepositoryOwner:{login:$ow}, headRepository:{name:$rn},
      url:"https://github.invalid/owner/name/pull/83"}' \
    > "$FIX/pr-full.json"
}
repo_fx() { # repo_fx <default-branch> [parent-full-name] [delete-on-merge] [forks-count]
  local delete="${3:-false}" forks="${4:-0}"
  if [ -n "${2:-}" ]; then
    jq -n --arg d "$1" --arg p "$2" --argjson delete "$delete" --argjson forks "$forks" \
      '{default_branch:$d, fork:true, forks_count:$forks, delete_branch_on_merge:$delete,
        parent:{full_name:$p}, source:{full_name:$p},
        clone_url:"https://github.invalid/owner/name.git",
        ssh_url:"git@github.invalid:owner/name.git",
        merge_commit_title:"PR_TITLE", merge_commit_message:"BLANK"}' \
      > "$FIX/repo.json"
  else
    jq -n --arg d "$1" --argjson delete "$delete" --argjson forks "$forks" \
      '{default_branch:$d, fork:false, forks_count:$forks, delete_branch_on_merge:$delete,
        clone_url:"https://github.invalid/owner/name.git",
        ssh_url:"git@github.invalid:owner/name.git",
        merge_commit_title:"PR_TITLE", merge_commit_message:"BLANK"}' \
      > "$FIX/repo.json"
  fi
}
rules_fx() { printf '%s' "$1" > "$FIX/rules.json"; }
rules_err_fx() { # rules_err_fx <error-body> <gh-stderr>: the rules read fails
  rm -f "$FIX/rules.json"
  printf '%s' "$1" > "$FIX/rules-error.json"
  printf '%s\n' "$2" > "$FIX/gh-stderr"
}
# GitHub's reply on a private repository whose plan lacks rulesets,
# captured from gh 2.99.0 on 2026-10-21.
PLAN_MSG='Upgrade to GitHub Pro or make this repository public to enable this feature.'
PLAN_BODY="{\"message\":\"$PLAN_MSG\",\"documentation_url\":\"https://docs.github.com/rest/repos/rules#get-rules-for-a-branch\",\"status\":\"403\"}"
plan_gated_fx() { rules_err_fx "$PLAN_BODY" "gh: $PLAN_MSG (HTTP 403)"; }
lists_empty() { echo '[]' > "$FIX/shared.json"; echo '[]' > "$FIX/stacked.json"; echo '[]' > "$FIX/fork-shared.json"; echo '{"number":83}' > "$FIX/pr-rest.json"; }
native_stack_fx() { echo '{"number":83,"stack":{"number":213,"position":1,"size":3,"base":{"ref":"main"}}}' > "$FIX/pr-rest.json"; }
merged_fx() { printf '{"state":"MERGED","mergedAt":"2026-07-25T12:00:00Z"}' > "$FIX/pr-state.json"; }
# fp_json <file> [<before> <after>]...: one page of the PR's force-push
# timeline, one event per pair; "null" stands for a commit the forge lacks.
fp_json() {
  local file="$1" nodes='[]'
  shift
  while [ $# -ge 2 ]; do
    nodes=$(jq -c --arg b "$1" --arg a "$2" \
      '. + [{beforeCommit: (if $b == "null" then null else {oid: $b} end),
             afterCommit: (if $a == "null" then null else {oid: $a} end)}]' <<< "$nodes")
    shift 2
  done
  jq -n --argjson n "$nodes" \
    '{data: {repository: {pullRequest: {timelineItems:
      {pageInfo: {hasNextPage: false, endCursor: null}, nodes: $n}}}}}' > "$file"
}
force_pushes_fx() { fp_json "$FIX/force-pushes.json" "$@"; }

# Scratch layout: a bare "forge" remote holding main (base) and feat
# (head), with feat merged into main remotely via a real merge commit,
# and a work clone whose local main is still at the pre-merge tip.
G() { git -C "$1" "${@:2}" >/dev/null 2>&1; }
std_setup() { # std_setup [headbranch] [basebranch]
  HB="${1:-feat}"; BB="${2:-main}"
  BARE="$SCEN/remote.git"; WORK="$SCEN/work"
  git init --bare -q -b "$BB" "$BARE"
  SRC="$SCEN/src"
  git init -q -b "$BB" "$SRC"
  G "$SRC" config user.email t@t; G "$SRC" config user.name t
  echo base > "$SRC/base.txt"; G "$SRC" add .; G "$SRC" commit -m A
  G "$SRC" checkout -b "$HB"
  echo feat > "$SRC/feat.txt"; G "$SRC" add .; G "$SRC" commit -m B
  G "$SRC" remote add origin "$BARE"
  G "$SRC" push origin "$BB" "refs/heads/$HB"
  FEAT_OID=$(git -C "$SRC" rev-parse "refs/heads/$HB")
  BASE_PRE=$(git -C "$SRC" rev-parse "refs/heads/$BB")
  # merge on the "forge": a real merge commit on the remote base
  MRG="$SCEN/mrg"
  git clone -q "$BARE" "$MRG"
  G "$MRG" config user.email t@t; G "$MRG" config user.name t
  G "$MRG" checkout "$BB"
  G "$MRG" merge --no-ff -m "merge $HB" "origin/$HB"
  G "$MRG" push origin "$BB"
  # the work clone: local base at the pre-merge tip, local head branch
  git clone -q "$BARE" "$WORK"
  G "$WORK" config user.email t@t; G "$WORK" config user.name t
  G "$WORK" branch "$HB" "origin/$HB"
  G "$WORK" checkout "$BB"
  G "$WORK" reset --hard "$BASE_PRE"
}
std_fixtures() { # std_fixtures [state]: fixtures matching std_setup
  pr_full "${1:-OPEN}" "$HB" "$BB" "$FEAT_OID" false owner name
  repo_fx "$BB"
  rules_fx '[]'
  lists_empty
  merged_fx
  force_pushes_fx
}
CHECK=(check --pr 83 --repo owner/name)

# ---- check phase ----

scenario "clean check passes and reports the verified head"
std_setup; std_fixtures
run_sm "${CHECK[@]}"
want_rc 0
want_out "OK check {\"head_oid\":\"$FEAT_OID\""

scenario "closed PR stops check"
std_setup; std_fixtures MERGED
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP pr-not-open'

scenario "local branch moved past the forge head stops check"
std_setup; std_fixtures
G "$WORK" checkout "$HB"
echo more > "$WORK/more.txt"; G "$WORK" add .; G "$WORK" commit -m C
G "$WORK" checkout "$BB"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP oid-mismatch'

scenario "case-folded name collision stops on an ignorecase checkout"
std_setup Main main   # head Main onto base main: one ref file on APFS/NTFS
std_fixtures
G "$WORK" config core.ignorecase true
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP name-collision'

scenario "head matching the default branch stops"
std_setup release main
pr_full OPEN release main "$FEAT_OID" false owner name
repo_fx release   # default branch shares the head's name
rules_fx '[]'; lists_empty
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP name-collision'

scenario "leading-hyphen head branch is refused outright"
std_setup; std_fixtures
pr_full OPEN '-r' main "$FEAT_OID" false owner name
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP bad-name'

scenario "dirty tree stops check"
std_setup; std_fixtures
echo stray > "$WORK/stray.txt"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP dirty-tree'

scenario "showUntrackedFiles=no cannot hide the dirty tree"
std_setup; std_fixtures
G "$WORK" config status.showUntrackedFiles no
echo stray > "$WORK/stray.txt"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP dirty-tree'

scenario "paused merge stops check"
std_setup; std_fixtures
git -C "$WORK" rev-parse HEAD > "$WORK/.git/MERGE_HEAD"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP op-in-progress'

scenario "operation pseudoref names can be ordinary branches"
std_setup; std_fixtures
for p in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD; do
  git -C "$WORK" branch "$p" >/dev/null 2>&1 || bad "could not create branch $p"
done
run_sm "${CHECK[@]}"
want_rc 0
want_out 'OK check'

scenario "a dangling operation-marker symlink still stops"
std_setup; std_fixtures
ln -s missing "$WORK/.git/MERGE_HEAD"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP op-in-progress'

scenario "a corrupt operation-marker file still stops"
std_setup; std_fixtures
printf 'not-an-object\n' > "$WORK/.git/MERGE_HEAD"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP op-in-progress'

scenario "active bisect stops check"
std_setup; std_fixtures
echo main > "$WORK/.git/BISECT_START"   # holds a branch name, not an OID
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP op-in-progress'

scenario "interrupted rebase or am stops check"
std_setup; std_fixtures
mkdir "$WORK/.git/rebase-apply"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP op-in-progress'

scenario "base held by another worktree stops with its path"
std_setup; std_fixtures
G "$WORK" checkout "$HB"
G "$WORK" worktree add "$SCEN/basewt" "$BB"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP wrong-checkout'

scenario "an open PR sharing the head branch stops check"
std_setup; std_fixtures
echo '[{"number":90}]' > "$FIX/shared.json"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP shared-head'

scenario "a failed shared-head listing is unknown, not absence"
std_setup; std_fixtures
rm "$FIX/shared.json"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED shared-head'

scenario "check reports open PRs stacked on the branch and passes"
std_setup; std_fixtures
echo '[{"number":91},{"number":92}]' > "$FIX/stacked.json"
run_sm "${CHECK[@]}"
want_rc 0
want_out '"stacked_prs":[91,92]}'
want_err 'open PR(s) 91,92 are based on feat; they move onto main'

scenario "check reports an empty stacked list when nothing stacks"
std_setup; std_fixtures
run_sm "${CHECK[@]}"
want_rc 0
want_out '"stacked_prs":[]}'
if grep -qF 'are based on' "$FIX/stderr"; then bad "stderr reported a stack that is not there"; else ok; fi

scenario "a failed stacked-PR listing is unknown, not absence"
std_setup; std_fixtures
rm "$FIX/stacked.json"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED stacked-prs'

scenario "an unparseable stacked-PR listing is unknown, not absence"
std_setup; std_fixtures
echo '[{"number":"x"}]' > "$FIX/stacked.json"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED stacked-prs'

scenario "a PR in a native GitHub stack stops check"
std_setup; std_fixtures
native_stack_fx
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP native-stack'
want_out 'native GitHub stack 213'

scenario "a failed native-stack read is unknown, not absence"
std_setup; std_fixtures
rm "$FIX/pr-rest.json"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED native-stack'

scenario "a response without this PR's number never reads as unstacked"
std_setup; std_fixtures
echo '{}' > "$FIX/pr-rest.json"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED native-stack'

scenario "merge-commit queue passes and is reported"
std_setup; std_fixtures
rules_fx '[{"type":"merge_queue","parameters":{"merge_method":"MERGE"}}]'
run_sm "${CHECK[@]}"
want_rc 0
want_out '"queue":"merge"'

scenario "a merge queue with non-title subject settings stops"
std_setup; std_fixtures
rules_fx '[{"type":"merge_queue","parameters":{"merge_method":"MERGE"}}]'
jq '.merge_commit_title = "MERGE_MESSAGE"' "$FIX/repo.json" > "$FIX/repo.new"
mv "$FIX/repo.new" "$FIX/repo.json"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP queue-message'

scenario "a merge queue with a nonblank body setting stops"
std_setup; std_fixtures
rules_fx '[{"type":"merge_queue","parameters":{"merge_method":"MERGE"}}]'
jq '.merge_commit_message = "PR_BODY"' "$FIX/repo.json" > "$FIX/repo.new"
mv "$FIX/repo.new" "$FIX/repo.json"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP queue-message'

scenario "non-title merge settings do not block a branch without a queue"
std_setup; std_fixtures
jq '.merge_commit_title = "MERGE_MESSAGE" | .merge_commit_message = "PR_BODY"' \
  "$FIX/repo.json" > "$FIX/repo.new"
mv "$FIX/repo.new" "$FIX/repo.json"
run_sm "${CHECK[@]}"
want_rc 0
want_out '"queue":"absent"'

scenario "squash queue stops before anything is enqueued"
std_setup; std_fixtures
rules_fx '[{"type":"merge_queue","parameters":{"merge_method":"SQUASH"}}]'
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP queue-method'

scenario "a squash queue on a later rules page still stops"
std_setup; std_fixtures
rules_fx '[{"type":"required_status_checks"}]'
printf '[{"type":"merge_queue","parameters":{"merge_method":"SQUASH"}}]' \
  > "$FIX/rules-page2.json"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP queue-method'
want_call '--paginate'

scenario "duplicate queue rules across pages stop as ambiguous"
std_setup; std_fixtures
rules_fx '[{"type":"merge_queue","parameters":{"merge_method":"MERGE"}}]'
printf '[{"type":"merge_queue","parameters":{"merge_method":"MERGE"}}]' \
  > "$FIX/rules-page2.json"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP queue-method'

scenario "a later branch-rules page failure is unknown, not queue-free"
std_setup; std_fixtures
rules_fx '[]'
: > "$FIX/rules-page2-fail"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED queue-rules'

# A retried paginated read must not repeat the failed attempt's first page:
# two copies of one queue rule would read as ambiguous.
scenario "a retried rules read keeps only the attempt that worked"
std_setup; std_fixtures
rules_fx '[{"type":"merge_queue","parameters":{"merge_method":"SQUASH"}}]'
echo 1 > "$FIX/rules-page2-fail"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'integrates by SQUASH'
want_calls 2 '/rules/branches/'

scenario "unidentifiable queue shape stops rather than guessing"
std_setup; std_fixtures
rules_fx '[{"type":"merge_queue","parameters":{"strategy":"who-knows"}}]'
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP queue-method'

scenario "unreadable branch rules are unknown, not queue-free"
std_setup; std_fixtures
rm "$FIX/rules.json"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED queue-rules'

scenario "a plan-gated rules read on a private repository means no queue"
std_setup; std_fixtures
plan_gated_fx
run_sm "${CHECK[@]}"
want_rc 0
want_out '"queue":"absent"'
want_calls 1 '/rules/branches/'

scenario "a 403 with another message is unknown, not queue-free"
std_setup; std_fixtures
rules_err_fx '{"message":"Resource not accessible by personal access token","status":"403"}' \
  'gh: Resource not accessible by personal access token (HTTP 403)'
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED queue-rules'
want_out '"stderr":"gh: Resource not accessible by personal access token (HTTP 403)'

scenario "the plan-limit message with more stderr is unknown, not queue-free"
std_setup; std_fixtures
rules_err_fx "$PLAN_BODY" "gh: $PLAN_MSG (HTTP 403)
gh: This API operation needs the \"admin:org\" scope."
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED queue-rules'

scenario "a 404 rules read is unknown, not queue-free"
std_setup; std_fixtures
rules_err_fx '{"message":"Not Found","status":"404"}' 'gh: Not Found (HTTP 404)'
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED queue-rules'
want_out '"stderr":"gh: Not Found (HTTP 404)'

scenario "a 5xx rules read is unknown, not queue-free"
std_setup; std_fixtures
rules_err_fx '{"message":"Server Error","status":"500"}' 'gh: Server Error (HTTP 500)'
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED queue-rules'
want_out '"stderr":"gh: Server Error (HTTP 500)'

scenario "a hash-bearing base branch is percent-encoded in the rules path"
std_setup feat 'release#1'
std_fixtures
run_sm "${CHECK[@]}"
want_rc 0
want_call 'rules/branches/release%231'

scenario "a multibyte base branch encodes as UTF-8 bytes, not sign-extended garbage"
std_setup feat 'relé'
std_fixtures
run_sm "${CHECK[@]}"
want_rc 0
want_call 'rules/branches/rel%C3%A9'

scenario "an alternate ignorecase spelling still folds the collision"
std_setup Main main
std_fixtures
G "$WORK" config core.ignorecase yes
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP name-collision'

filesystem_alias_case() { # filesystem_alias_case <head> <base> <core.ignorecase>
  local head="$1" base="$2" ignorecase="$3"
  local common refs_dir probe probe_head probe_base
  std_setup "$head" "$base"; std_fixtures
  common=$(git -C "$WORK" rev-parse --git-common-dir)
  case "$common" in /*) ;; *) common="$WORK/$common" ;; esac
  refs_dir="$common/refs/heads"
  if [ "${head%/*}" = "${base%/*}" ] && [ "$head" != "${head%/*}" ] \
      && [ -d "$refs_dir/${head%/*}" ]; then
    probe="$refs_dir/${head%/*}/.test-ref-alias"
    probe_head="${head##*/}"
    probe_base="${base##*/}"
  else
    probe="$refs_dir/.test-ref-alias"
    probe_head="$head"
    probe_base="$base"
  fi
  mkdir -p "$probe"
  case "$probe_head" in */*) mkdir -p "$probe/${probe_head%/*}" ;; esac
  case "$probe_base" in */*) mkdir -p "$probe/${probe_base%/*}" ;; esac
  printf x > "$probe/$probe_head"
  printf y > "$probe/$probe_base"
  if [ "$probe/$probe_head" -ef "$probe/$probe_base" ]; then
    aliases=1
  else
    aliases=0
  fi
  rm -rf "$probe"
  G "$WORK" config core.ignorecase "$ignorecase"
  run_sm "${CHECK[@]}"
  if [ "$aliases" -eq 1 ]; then
    want_rc 2
    want_out 'STOP name-collision'
  else
    want_rc 0
    want_out 'OK check'
  fi
}

scenario "Unicode case collision follows the checkout filesystem"
filesystem_alias_case "team/$(printf '\303\211')" "team/$(printf '\303\251')" true

scenario "Unicode normalization collision follows the checkout filesystem"
filesystem_alias_case "$(printf '\303\251')" "$(printf 'e\314\201')" true

scenario "a false ignorecase setting does not override the checkout filesystem"
filesystem_alias_case Feature feature false

scenario "a newline-ending common-directory path is preserved in the alias probe"
head_name=$(printf '\303\211')
base_name=$(printf '\303\251')
std_setup "$head_name" "$base_name"; std_fixtures
# If the script strips the trailing newline, refs_dir lands under this
# non-directory sibling and the scenario must fail rather than passing
# against equivalent filesystem semantics at the wrong path.
printf obstruction > "$SCEN/common"
COMMON_NL="$SCEN/common"$'\n'
mkdir -p "$COMMON_NL/refs/heads"
probe="$COMMON_NL/refs/heads/.test-ref-alias"
mkdir -p "$probe"
printf x > "$probe/$head_name"
printf y > "$probe/$base_name"
if [ "$probe/$head_name" -ef "$probe/$base_name" ]; then
  aliases=1
else
  aliases=0
fi
rm -rf "$probe"
G "$WORK" config core.ignorecase true
COMMON_GIT_SHIM="$SCEN/common-git-shim"
mkdir -p "$COMMON_GIT_SHIM"
REAL_GIT=$(command -v git)
{
  echo '#!/bin/bash'
  printf 'COMMON_DIR=%q\n' "$COMMON_NL"
  printf 'REAL_GIT=%q\n' "$REAL_GIT"
  echo 'if [ "$#" -eq 2 ] && [ "$1" = rev-parse ] && [ "$2" = --git-common-dir ]; then'
  echo '  printf "%s\n" "$COMMON_DIR"'
  echo '  exit 0'
  echo 'fi'
  echo 'exec "$REAL_GIT" "$@"'
} > "$COMMON_GIT_SHIM/git"
chmod +x "$COMMON_GIT_SHIM/git"
run_sm_with_git_shim "$COMMON_GIT_SHIM" "${CHECK[@]}"
if [ "$aliases" -eq 1 ]; then
  want_rc 2
  want_out 'STOP name-collision'
else
  want_rc 0
  want_out 'OK check'
fi

scenario "check passes from the base checkout of a worktree layout"
std_setup; std_fixtures
G "$WORK" worktree add "$SCEN/featwt" "$HB"   # head in a linked worktree
run_sm "${CHECK[@]}"
want_rc 0
want_out 'OK check'

scenario "duplicate base worktrees stop at check"
std_setup; std_fixtures
G "$WORK" worktree add --force "$SCEN/basewt" "$BB"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP duplicate-worktree'

scenario "duplicate head worktrees stop at check"
std_setup; std_fixtures
G "$WORK" worktree add "$SCEN/featwt" "$HB"
G "$WORK" worktree add --force "$SCEN/featwt2" "$HB"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP duplicate-worktree'

scenario "check refuses when the session holds no local head branch"
std_setup; std_fixtures
G "$WORK" branch -D "$HB"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP no-local-branch'

# check --head: the pinned head the readiness list verified. A branch
# rebased and pushed from elsewhere leaves this clone's copy at the old
# commits; check moves it only when that loses no local work.
CHECK_PIN=(check --pr 83 --repo owner/name --base-remote origin)
rebase_elsewhere() { # rewrite the remote head with the same patch; sets NEW_OID
  local c="$SCEN/elsewhere"
  git clone -q "$BARE" "$c"
  G "$c" config user.email t@t; G "$c" config user.name t
  G "$c" checkout "$HB"
  G "$c" commit --amend -m "B, rebased elsewhere"
  G "$c" push -f origin "$HB"
  NEW_OID=$(git -C "$c" rev-parse HEAD)
  pr_full OPEN "$HB" "$BB" "$NEW_OID" false owner name
}
want_local_head() { # want_local_head <oid>
  local got
  got=$(git -C "$WORK" rev-parse "refs/heads/$HB")
  [ "$got" = "$1" ] && ok || bad "local $HB is $got, want $1"
}
pause_head_rebase() { # pause_head_rebase <--merge|--apply>: pauses a rebase of $HB in rebasewt
  local wt="$SCEN/rebasewt" gd
  G "$WORK" worktree add -b rebase-onto "$wt" "$FEAT_OID^"
  echo conflicting > "$wt/feat.txt"; G "$wt" add .; G "$wt" commit -m conflicting
  G "$wt" checkout "$HB"
  G "$wt" rebase "$1" rebase-onto
  gd=$(git -C "$wt" rev-parse --absolute-git-dir)
  [ "$(cat "$gd"/rebase-merge/head-name "$gd"/rebase-apply/head-name 2>/dev/null)" = "refs/heads/$HB" ] \
    && ok || bad "no rebase of $HB is paused in $wt"
}

scenario "check --head moves a stale clean head worktree to the pinned head"
std_setup; std_fixtures; rebase_elsewhere
G "$WORK" worktree add "$SCEN/featwt" "$HB"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 0
want_no_call 'graphql'
want_no_out 'backup_ref'
want_out "OK check {\"head_oid\":\"$NEW_OID\""
want_out "\"synced_from\":\"$FEAT_OID\""
want_local_head "$NEW_OID"
[ "$(git -C "$SCEN/featwt" rev-parse HEAD)" = "$NEW_OID" ] \
  && [ -z "$(git -C "$SCEN/featwt" status --porcelain)" ] && ok \
  || bad "the head worktree was not moved cleanly to $NEW_OID"

scenario "check --head moves a stale branch that no worktree holds"
std_setup; std_fixtures; rebase_elsewhere
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 0
want_out "\"synced_from\":\"$FEAT_OID\""
want_local_head "$NEW_OID"

scenario "check --head keeps a local commit the pinned head lacks"
std_setup; std_fixtures; rebase_elsewhere
G "$WORK" checkout "$HB"
echo mine > "$WORK/mine.txt"; G "$WORK" add .; G "$WORK" commit -m C
LOCAL_OID=$(git -C "$WORK" rev-parse HEAD)
G "$WORK" checkout "$BB"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 2
want_out 'STOP oid-mismatch'
want_out 'holds changes the pinned head lacks'
want_local_head "$LOCAL_OID"

scenario "check --head keeps a local commit that differs from the pinned head only by spaces"
std_setup; std_fixtures
c="$SCEN/elsewhere"
git clone -q "$BARE" "$c"
G "$c" config user.email t@t; G "$c" config user.name t
G "$c" checkout "$HB"
echo 'say("helloworld")' > "$c/x.txt"; G "$c" add .; G "$c" commit --amend -m "B, rebased elsewhere"
G "$c" push -f origin "$HB"
PIN_OID=$(git -C "$c" rev-parse HEAD)
pr_full OPEN "$HB" "$BB" "$PIN_OID" false owner name
G "$WORK" checkout "$HB"
echo 'say("hello world")' > "$WORK/x.txt"; G "$WORK" add .; G "$WORK" commit --amend -m "B, local"
LOCAL_OID=$(git -C "$WORK" rev-parse HEAD)
G "$WORK" checkout "$BB"
run_sm "${CHECK_PIN[@]}" --head "$PIN_OID"
want_rc 2
want_out 'STOP oid-mismatch'
want_local_head "$LOCAL_OID"

scenario "check --head keeps a local merge commit with content the pinned head lacks"
std_setup; std_fixtures
c="$SCEN/ahead"
git clone -q "$BARE" "$c"
G "$c" config user.email t@t; G "$c" config user.name t
G "$c" checkout "$HB"
echo more > "$c/more.txt"; G "$c" add .; G "$c" commit -m E
G "$c" push origin "$HB"
PIN_OID=$(git -C "$c" rev-parse HEAD)
pr_full OPEN "$HB" "$BB" "$PIN_OID" false owner name
G "$WORK" checkout "$HB"
echo resolution > "$WORK/merge-only.txt"; G "$WORK" add .
MERGE_TREE=$(git -C "$WORK" write-tree)
MERGE_OID=$(git -C "$WORK" commit-tree "$MERGE_TREE" -p "$FEAT_OID" -p "$BASE_PRE" -m M)
G "$WORK" reset --hard "$MERGE_OID"
G "$WORK" checkout "$BB"
run_sm "${CHECK_PIN[@]}" --head "$PIN_OID"
want_rc 2
want_out 'STOP oid-mismatch'
want_out 'holds changes the pinned head lacks'
want_local_head "$MERGE_OID"

scenario "check --head leaves a head worktree with untracked files"
std_setup; std_fixtures; rebase_elsewhere
G "$WORK" worktree add "$SCEN/featwt" "$HB"
echo scratch > "$SCEN/featwt/notes.txt"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 2
want_out 'STOP dirty-tree'
want_local_head "$FEAT_OID"
[ -f "$SCEN/featwt/notes.txt" ] && ok || bad "the untracked file in the head worktree is gone"

for backend in --merge --apply; do
  scenario "check --head leaves a branch that another worktree is rebasing with $backend"
  std_setup; std_fixtures; rebase_elsewhere
  pause_head_rebase "$backend"
  run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
  want_rc 2
  want_out 'STOP op-in-progress'
  want_out "an unfinished rebase of $HB is in the head worktree at"
  want_out 'rebasewt'
  want_local_head "$FEAT_OID"
done

scenario "a worktree missing from disk doesn't stop check --head"
std_setup; std_fixtures; rebase_elsewhere
G "$WORK" worktree add --detach "$SCEN/gonewt" "$FEAT_OID"
rm -rf -- "$SCEN/gonewt"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 0
want_local_head "$NEW_OID"

scenario "check --head moves nothing when a worktree's rebase state can't be read"
std_setup; std_fixtures; rebase_elsewhere
pause_head_rebase --merge
HEAD_NAME="$(git -C "$SCEN/rebasewt" rev-parse --absolute-git-dir)/rebase-merge/head-name"
rm -f -- "$HEAD_NAME"; mkdir "$HEAD_NAME"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 4
want_out 'LOOKUP_FAILED op-probe'
want_local_head "$FEAT_OID"

scenario "check --head moves nothing when the forge head is not the pinned head"
std_setup; std_fixtures; rebase_elsewhere
run_sm "${CHECK_PIN[@]}" --head 9999999999999999999999999999999999999999
want_rc 2
want_out 'STOP oid-mismatch'
want_local_head "$FEAT_OID"

scenario "check --head moves nothing when the fetched branch is not the pinned head"
std_setup; std_fixtures; rebase_elsewhere
G "$SCEN/elsewhere" commit --amend -m "B, pushed again"
G "$SCEN/elsewhere" push -f origin "$HB"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 2
want_out 'STOP oid-mismatch'
want_out 'the local branch was not moved'
want_local_head "$FEAT_OID"

scenario "check --head creates a missing local branch at the pinned head"
std_setup; std_fixtures
G "$WORK" branch -D "$HB"
run_sm "${CHECK_PIN[@]}" --head "$FEAT_OID"
want_rc 0
want_out '"created_branch":true'
want_local_head "$FEAT_OID"

# check --head on a former head: the PR was amended elsewhere, so the local
# tip holds content the pinned head replaced. It moves only when the
# forge's force-push timeline names that exact tip, after a backup ref.
BACKUP="refs/land/superseded/83"
amend_elsewhere() { # amend the remote head with overlapping edits; sets NEW_OID
  local c="$SCEN/elsewhere"
  git clone -q "$BARE" "$c"
  G "$c" config user.email t@t; G "$c" config user.name t
  G "$c" checkout "$HB"
  echo "feat, reviewed" > "$c/feat.txt"; echo added > "$c/added.txt"
  G "$c" add .; G "$c" commit --amend -m "B, amended elsewhere"
  G "$c" push -f origin "$HB"
  NEW_OID=$(git -C "$c" rev-parse HEAD)
  pr_full OPEN "$HB" "$BB" "$NEW_OID" false owner name
  force_pushes_fx "$FEAT_OID" "$NEW_OID"
}
want_backup() { # want_backup <oid>
  local got
  got=$(git -C "$WORK" rev-parse --verify --quiet "$BACKUP/$1")
  [ "$got" = "$1" ] && ok || bad "$BACKUP/$1 is ${got:-missing}, want $1"
}
want_no_backup() {
  local refs
  refs=$(git -C "$WORK" for-each-ref --format='%(refname)' refs/land/superseded/)
  [ -z "$refs" ] && ok || bad "backup refs were written: $refs"
}

scenario "check --head moves a clean head worktree off a former head with overlapping edits"
std_setup; std_fixtures; amend_elsewhere
G "$WORK" worktree add "$SCEN/featwt" "$HB"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 0
want_out "OK check {\"head_oid\":\"$NEW_OID\""
want_out "\"synced_from\":\"$FEAT_OID\""
want_out "\"backup_ref\":\"$BACKUP/$FEAT_OID\""
want_call 'api graphql --paginate'
want_err "a former head of PR 83"
want_local_head "$NEW_OID"
want_backup "$FEAT_OID"
[ "$(git -C "$SCEN/featwt" rev-parse HEAD)" = "$NEW_OID" ] \
  && [ -z "$(git -C "$SCEN/featwt" status -uall --porcelain)" ] && ok \
  || bad "the head worktree was not moved cleanly to $NEW_OID"

scenario "check --head moves a former head that no worktree holds"
std_setup; std_fixtures; amend_elsewhere
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 0
want_out "\"synced_from\":\"$FEAT_OID\""
want_out "\"backup_ref\":\"$BACKUP/$FEAT_OID\""
want_local_head "$NEW_OID"
want_backup "$FEAT_OID"

scenario "check --head finds a former head on a later timeline page"
std_setup; std_fixtures; amend_elsewhere
force_pushes_fx 1111111111111111111111111111111111111111 2222222222222222222222222222222222222222
fp_json "$FIX/force-pushes-page2.json" "$FEAT_OID" "$NEW_OID"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 0
want_local_head "$NEW_OID"
want_backup "$FEAT_OID"

scenario "check --head moves a former head the timeline names as an after-commit"
std_setup; std_fixtures; amend_elsewhere
force_pushes_fx 1111111111111111111111111111111111111111 "$FEAT_OID" null "$NEW_OID"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 0
want_local_head "$NEW_OID"
want_backup "$FEAT_OID"

scenario "check --head accepts an existing backup ref at the old tip"
std_setup; std_fixtures; amend_elsewhere
G "$WORK" update-ref "$BACKUP/$FEAT_OID" "$FEAT_OID"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 0
want_local_head "$NEW_OID"
want_backup "$FEAT_OID"

for timeline in none null-before unrelated; do
  scenario "check --head keeps a tip the force-push timeline doesn't list: $timeline"
  std_setup; std_fixtures; amend_elsewhere
  case "$timeline" in
    none) force_pushes_fx ;;
    null-before) force_pushes_fx null "$NEW_OID" ;;
    unrelated) force_pushes_fx 1111111111111111111111111111111111111111 "$NEW_OID" ;;
  esac
  G "$WORK" worktree add "$SCEN/featwt" "$HB"
  run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
  want_rc 2
  want_out 'STOP oid-mismatch'
  want_out 'holds changes the pinned head lacks'
  want_no_out 'backup_ref'
  want_local_head "$FEAT_OID"
  want_no_backup
done

scenario "check --head keeps a local commit on top of a former head"
std_setup; std_fixtures; amend_elsewhere
G "$WORK" checkout "$HB"
echo mine > "$WORK/mine.txt"; G "$WORK" add .; G "$WORK" commit -m C
LOCAL_OID=$(git -C "$WORK" rev-parse HEAD)
G "$WORK" checkout "$BB"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 2
want_out 'STOP oid-mismatch'
want_local_head "$LOCAL_OID"
want_no_backup

for busy in untracked merge lock index-lock rebase; do
  scenario "check --head leaves a former head whose worktree is busy: $busy"
  std_setup; std_fixtures; amend_elsewhere
  if [ "$busy" = rebase ]; then
    pause_head_rebase --merge
  else
    G "$WORK" worktree add "$SCEN/featwt" "$HB"
  fi
  case "$busy" in
    untracked) echo scratch > "$SCEN/featwt/notes.txt"; want="STOP dirty-tree" ;;
    merge)
      p=$(git -C "$SCEN/featwt" rev-parse --git-path MERGE_HEAD)
      (cd "$SCEN/featwt" && echo "$FEAT_OID" > "$p"); want="STOP op-in-progress" ;;
    lock) G "$WORK" worktree lock "$SCEN/featwt"; want="STOP worktree-busy" ;;
    index-lock)
      p=$(git -C "$SCEN/featwt" rev-parse --git-path index.lock)
      (cd "$SCEN/featwt" && : > "$p"); want="STOP worktree-busy" ;;
    rebase) want="STOP op-in-progress" ;;
  esac
  run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
  want_rc 2
  want_out "$want"
  want_no_out 'backup_ref'
  want_local_head "$FEAT_OID"
  want_no_backup
done

scenario "an ignored file in the way stops the former-head move after the backup"
std_setup; std_fixtures; amend_elsewhere
G "$WORK" worktree add "$SCEN/featwt" "$HB"
echo added.txt >> "$WORK/.git/info/exclude"
echo mine > "$SCEN/featwt/added.txt"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 2
want_out 'STOP ignored-clobber'
want_out "\"backup_ref\":\"$BACKUP/$FEAT_OID\""
want_local_head "$FEAT_OID"
[ "$(cat "$SCEN/featwt/added.txt")" = mine ] && ok || bad "the ignored file was overwritten"
[ "$(git -C "$SCEN/featwt" rev-parse HEAD)" = "$FEAT_OID" ] && ok || bad "the head worktree moved"

scenario "a backup ref that can't be written stops the former-head move"
std_setup; std_fixtures; amend_elsewhere
G "$WORK" update-ref "$BACKUP" "$FEAT_OID"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 2
want_out 'STOP backup-failed'
want_out "$BACKUP/$FEAT_OID"
want_no_out 'backup_ref'
want_local_head "$FEAT_OID"

scenario "a backup ref at another commit stops the former-head move"
std_setup; std_fixtures; amend_elsewhere
G "$WORK" update-ref "$BACKUP/$FEAT_OID" "$BASE_PRE"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 2
want_out 'STOP backup-failed'
want_local_head "$FEAT_OID"
[ "$(git -C "$WORK" rev-parse "$BACKUP/$FEAT_OID")" = "$BASE_PRE" ] && ok || bad "the existing backup ref changed"

scenario "a failed force-push timeline read moves nothing"
std_setup; std_fixtures; amend_elsewhere
echo 'api graphql' > "$FIX/fail-graphql"
echo 'GraphQL: Could not resolve to a PullRequest with the number of 83. (repository.pullRequest)' > "$FIX/gh-stderr"
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 4
want_out 'LOOKUP_FAILED force-pushes'
want_local_head "$FEAT_OID"
want_no_backup

scenario "an unparseable force-push commit moves nothing"
std_setup; std_fixtures; amend_elsewhere
force_pushes_fx "$FEAT_OID" not-an-oid
run_sm "${CHECK_PIN[@]}" --head "$NEW_OID"
want_rc 4
want_out 'LOOKUP_FAILED force-pushes'
want_local_head "$FEAT_OID"
want_no_backup

# The race after the first checks: a commit lands in the head worktree
# while the backup is written. The recheck must see it.
RACE_SHIM="$TMP/race-shim"
mkdir -p "$RACE_SHIM"
{
  echo '#!/bin/bash'
  printf 'REAL_GIT=%q\n' "$(command -v git)"
  printf 'FIX=%q\n' "$FIX"
  cat <<'RACEEOF'
"$REAL_GIT" "$@"
rc=$?
if [ "${1:-}" = update-ref ] && [[ "${2:-}" == refs/land/superseded/* ]] && [ -f "$FIX/race-wt" ]; then
  wt=$(cat "$FIX/race-wt")
  echo raced > "$wt/raced.txt"
  "$REAL_GIT" -C "$wt" add raced.txt && "$REAL_GIT" -C "$wt" commit -qm raced
fi
exit "$rc"
RACEEOF
} > "$RACE_SHIM/git"
chmod +x "$RACE_SHIM/git"

scenario "a branch that moves after the first checks stops the former-head move"
std_setup; std_fixtures; amend_elsewhere
G "$WORK" worktree add "$SCEN/featwt" "$HB"
printf '%s' "$SCEN/featwt" > "$FIX/race-wt"
run_sm_with_git_shim "$RACE_SHIM" "${CHECK_PIN[@]}" --head "$NEW_OID"
rm -f "$FIX/race-wt"
RACED=$(git -C "$SCEN/featwt" rev-parse HEAD)
[ "$RACED" != "$FEAT_OID" ] && ok || bad "the race shim made no commit"
want_rc 2
want_out 'STOP oid-mismatch'
want_out 'during check'
want_out "\"backup_ref\":\"$BACKUP/$FEAT_OID\""
want_local_head "$RACED"
want_backup "$FEAT_OID"
[ "$(git -C "$SCEN/featwt" log -1 --format=%s)" = raced ] && ok || bad "the head worktree was switched"

scenario "a branch in a fork-owned repository can head an upstream PR: stop"
std_setup; std_fixtures
repo_fx "$BB" upstream/name
echo '[{"number":83}]' > "$FIX/fork-shared.json"   # same number, other repo, still counts
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP shared-head'

scenario "fork consumer lookups use the owner-qualified encoded form"
std_setup 'feat#2' main
pr_full OPEN 'feat#2' main "$FEAT_OID" true forker name
repo_fx main; rules_fx '[]'; lists_empty
run_sm "${CHECK[@]}"
want_rc 0
want_call 'pulls?state=open&head=forker:feat%232'

scenario "a PR stacked on a cross-repository head still stops check"
std_setup
pr_full OPEN feat main "$FEAT_OID" true forker name
repo_fx main; rules_fx '[]'; lists_empty
echo '[{"number":91}]' > "$FIX/stacked.json"
run_sm "${CHECK[@]}"
want_rc 2
want_out 'STOP stacked-prs'

# ---- merge phase ----

scenario "merge pins the head, passes a title-only message, and waits for MERGED"
std_setup; std_fixtures
printf '{"title":"Fix the thing"}' > "$FIX/title.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 0
want_out 'OK merge'
want_call "--match-head-commit=$FEAT_OID"
want_call "--subject=Fix the thing (#83)"

scenario "merge reports a stacked PR and still merges"
std_setup; std_fixtures
printf '{"title":"Fix the thing"}' > "$FIX/title.json"
echo '[{"number":90}]' > "$FIX/stacked.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 0
want_out 'OK merge'
want_call 'pr merge'
want_err 'open PR(s) 90 are based on feat'

scenario "merge polling caps a long interval at the remaining deadline"
std_setup; std_fixtures
printf '{"title":"Fix the thing"}' > "$FIX/title.json"
printf '{"state":"OPEN","mergedAt":null}' > "$FIX/pr-state.json"
printf '{"state":"MERGED","mergedAt":"2026-07-25T12:00:00Z"}' \
  > "$FIX/pr-state-next.json"
SLEEP_SHIM="$SCEN/sleep-shim"
mkdir -p "$SLEEP_SHIM"
{
  echo '#!/bin/sh'
  printf 'printf "%%s\\n" "$1" > %q\n' "$FIX/sleep-arg"
  printf 'cp %q %q\n' "$FIX/pr-state-next.json" "$FIX/pr-state.json"
} > "$SLEEP_SHIM/sleep"
chmod +x "$SLEEP_SHIM/sleep"
run_sm_with_git_shim "$SLEEP_SHIM" merge --pr 83 --repo owner/name --base-remote origin \
  --head "$FEAT_OID" --cap-minutes 1 --interval 999
want_rc 0
want_out 'OK merge'
sleep_arg=$(cat "$FIX/sleep-arg" 2>/dev/null)
case "$sleep_arg" in
  ''|*[!0-9]*) bad "sleep received a non-integer duration: $sleep_arg" ;;
  *)
    if [ "$sleep_arg" -le 0 ] || [ "$sleep_arg" -gt 60 ]; then
      bad "sleep $sleep_arg exceeded the one-minute cap"
    else
      ok
    fi
    ;;
esac

scenario "a null title never reaches the merge message"
std_setup; std_fixtures
printf '{"title":null}' > "$FIX/title.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED title'

scenario "a push since check fails the merge's head pin"
std_setup; std_fixtures
run_sm merge --pr 83 --repo owner/name --base-remote origin --head 9999999999999999999999999999999999999999
want_rc 2
want_out 'STOP oid-mismatch'

scenario "a refused merge is reported, not tidied around"
std_setup; std_fixtures
printf '{"title":"T"}' > "$FIX/title.json"
echo 1 > "$FIX/merge-rc"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 2
want_out 'STOP merge-refused'
want_calls 1 'pr merge'

# A merge that fails on the forge's side is retried; NOSLEEP records each
# backoff instead of waiting it out.
NOSLEEP="$TMP/nosleep"
mkdir -p "$NOSLEEP"
printf '#!/bin/sh\necho "$1" >> %q\n' "$FIX/sleeps" > "$NOSLEEP/sleep"
chmod +x "$NOSLEEP/sleep"
GRAPHQL_500='GraphQL: Something went wrong while executing your query. Please include `CC0D:86D40` when reporting this issue.'
merge_open_fx() {
  printf '{"title":"T"}' > "$FIX/title.json"
  printf '{"state":"OPEN","mergedAt":null}' > "$FIX/pr-state.json"
  printf '{"state":"MERGED","mergedAt":"2026-12-10T17:30:00Z"}' > "$FIX/pr-state-after-merge.json"
  rm -f "$FIX/sleeps"
}

scenario "a merge that fails with a server error is retried and lands"
std_setup; std_fixtures; merge_open_fx
echo 1 > "$FIX/merge-fails"
printf '%s\n' "$GRAPHQL_500" > "$FIX/merge-stderr"
run_sm_with_git_shim "$NOSLEEP" merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --interval 1
want_rc 0
want_out 'OK merge'
want_calls 2 'pr merge'
want_err 'gh pr merge failed with a forge server error (attempt 1 of 3)'
[ "$(cat "$FIX/sleeps" 2>/dev/null | head -n 1)" = 2 ] && ok || bad "the first backoff was not 2 s"

scenario "a merge a server error hid is not merged again"
std_setup; std_fixtures
printf '{"title":"T"}' > "$FIX/title.json"
echo 1 > "$FIX/merge-fails"
echo 'HTTP 502: Bad Gateway (https://api.github.invalid/graphql)' > "$FIX/merge-stderr"
run_sm_with_git_shim "$NOSLEEP" merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --interval 1
want_rc 0
want_out 'OK merge'
want_calls 1 'pr merge'

scenario "three server errors in a row stop merge-refused"
std_setup; std_fixtures; merge_open_fx
echo 5 > "$FIX/merge-fails"
printf '%s\n' "$GRAPHQL_500" > "$FIX/merge-stderr"
run_sm_with_git_shim "$NOSLEEP" merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --interval 1
want_rc 2
want_out 'STOP merge-refused'
want_out 'all 3 attempts'
want_calls 3 'pr merge'

scenario "a refusal that is not a server error is never retried"
std_setup; std_fixtures; merge_open_fx
echo 1 > "$FIX/merge-fails"
echo 'GraphQL: Pull Request is not mergeable (mergePullRequest)' > "$FIX/merge-stderr"
run_sm_with_git_shim "$NOSLEEP" merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --interval 1
want_rc 2
want_out 'STOP merge-refused'
want_out 'not mergeable'
want_calls 1 'pr merge'

scenario "a retry refused because the first merge completed reads MERGED"
std_setup; std_fixtures; merge_open_fx
SETTLE="$TMP/settle"
mkdir -p "$SETTLE"
{
  printf '#!/bin/sh\n'
  printf 'echo "Pull Request is not mergeable" > %q\n' "$FIX/merge-stderr"
  printf 'cp %q %q\n' "$FIX/pr-state-after-merge.json" "$FIX/pr-state-after-refusal.json"
} > "$SETTLE/sleep"
chmod +x "$SETTLE/sleep"
echo 2 > "$FIX/merge-fails"
printf '%s\n' "$GRAPHQL_500" > "$FIX/merge-stderr"
run_sm_with_git_shim "$SETTLE" merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --interval 1
want_rc 0
want_out 'OK merge'
want_calls 2 'pr merge'

scenario "a PR closed after a server error is not merged again"
std_setup; std_fixtures; merge_open_fx
printf '{"state":"CLOSED","mergedAt":null}' > "$FIX/pr-state.json"
echo 1 > "$FIX/merge-fails"
printf '%s\n' "$GRAPHQL_500" > "$FIX/merge-stderr"
run_sm_with_git_shim "$NOSLEEP" merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --interval 1
want_rc 2
want_out 'STOP pr-closed'
want_calls 1 'pr merge'

# STOP merge-refused quotes gh pr merge's stderr tail, so it gets the
# same debug suppression as gh_read and phase_rerun across every debug
# variable form gh and Go honor, while preserving unrelated GODEBUG flags.
for debug in GH_DEBUG=api DEBUG=api GODEBUG=netdns=go,http2debug=2 \
  'GODEBUG=netdns=go, http2debug=1' GODEBUG=x=http2debug=2; do
  scenario "a refused merge under $debug puts no request header in STOP merge-refused"
  std_setup; std_fixtures
  printf '{"title":"T"}' > "$FIX/title.json"
  echo 1 > "$FIX/merge-rc"
  unset GH_DEBUG DEBUG GODEBUG
  export "$debug"
  run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
  unset "${debug%%=*}"
  want_rc 2
  want_out 'STOP merge-refused'
  want_out 'merge refused by fixture'
  want_no_out 'SECRET-313'
  case "$debug" in
    GODEBUG=netdns=go*) want_env='GH_DEBUG= GODEBUG=netdns=go' ;;
    *) want_env='GH_DEBUG= GODEBUG=' ;;
  esac
  grep -qxF "$want_env" "$FIX/merge-env.log" && ok \
    || bad "merge ran with unexpected debug env ($(cat "$FIX/merge-env.log" 2>/dev/null), want '$want_env')"
done

scenario "a succeeding merge under debug settings also strips http2debug and keeps netdns"
std_setup; std_fixtures
printf '{"title":"T"}' > "$FIX/title.json"
unset GH_DEBUG DEBUG GODEBUG
GH_DEBUG=api DEBUG=api GODEBUG=netdns=go,http2debug=2 \
  run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 0
want_out 'OK merge'
grep -qxF 'GH_DEBUG= GODEBUG=netdns=go' "$FIX/merge-env.log" && ok \
  || bad "succeeding merge ran with unexpected debug env ($(cat "$FIX/merge-env.log" 2>/dev/null))"

scenario "a PR sharing the head after check still stops the merge"
std_setup; std_fixtures
printf '{"title":"T"}' > "$FIX/title.json"
echo '[{"number":90}]' > "$FIX/shared.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 2
want_out 'STOP shared-head'
if grep -q 'pr merge' "$FIX/calls.log" 2>/dev/null; then
  bad "the merge command ran despite the shared head"
else ok; fi

scenario "a root repository with forks and auto-delete merges"
std_setup; std_fixtures
repo_fx "$BB" "" true 1
printf '{"title":"T"}' > "$FIX/title.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 0
want_out 'OK merge'

scenario "a fork base with auto-delete merges"
std_setup; std_fixtures
repo_fx "$BB" upstream/name true
printf '{"title":"T"}' > "$FIX/title.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 0
want_out 'OK merge'

scenario "a cross-repository head on a fork base with auto-delete merges"
std_setup; std_fixtures
pr_full OPEN "$HB" "$BB" "$FEAT_OID" true forker name
repo_fx "$BB" upstream/name true
printf '{"title":"T"}' > "$FIX/title.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 0
want_out 'OK merge'

scenario "merge proceeds with no queue on a plan-gated private repository"
std_setup; std_fixtures
printf '{"title":"T"}' > "$FIX/title.json"
plan_gated_fx
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 0
want_out 'OK merge'
want_call "--match-head-commit=$FEAT_OID"

scenario "a retarget onto a squash queue after check still stops the merge"
std_setup; std_fixtures
printf '{"title":"T"}' > "$FIX/title.json"
rules_fx '[{"type":"merge_queue","parameters":{"merge_method":"SQUASH"}}]'
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 2
want_out 'STOP queue-method'

scenario "a last-moment queue message setting change stops the merge"
std_setup; std_fixtures
rules_fx '[{"type":"merge_queue","parameters":{"merge_method":"MERGE"}}]'
jq '.merge_commit_message = "PR_BODY"' "$FIX/repo.json" > "$FIX/repo-next.json"
printf '{"title":"T"}' > "$FIX/title.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 2
want_out 'STOP queue-message'
if grep -q 'pr merge' "$FIX/calls.log" 2>/dev/null; then
  bad "the merge ran after queued merge-message settings changed"
else ok; fi

scenario "enqueued is not merged: the wait caps out as pending"
std_setup; std_fixtures
printf '{"title":"T"}' > "$FIX/title.json"
printf '{"state":"OPEN","mergedAt":null}' > "$FIX/pr-state.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --cap-minutes 0 --interval 1
want_rc 4
want_out 'LOOKUP_FAILED merge-pending'
want_no_out '"stderr"'

# A poll failure is tolerated and retried, so a cap reached right after one
# reports that poll's error: the latest word from the forge.
scenario "a merge wait that caps out after a failed poll quotes its error"
std_setup; std_fixtures
printf '{"title":"T"}' > "$FIX/title.json"
rm -f "$FIX/pr-state.json"
echo 'gh: Bad Gateway (HTTP 502)' > "$FIX/gh-stderr"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --cap-minutes 0 --interval 1
want_rc 4
want_out 'LOOKUP_FAILED merge-pending'
want_out '"stderr":"gh: Bad Gateway (HTTP 502)"}'
want_calls 1 'state,mergedAt'
want_no_err 'forge read failed'

# ---- land phase ----

# Scratch layout for land: a bare "forge" remote holding main (A) and feat
# (B on A), unmerged. "behind" adds C to the remote main after the branch
# point; "conflict" makes C change feat.txt too. The work clone has main
# checked out and a local feat at B.
land_setup() { # land_setup [behind|conflict]
  HB=feat; BB=main
  BARE="$SCEN/remote.git"; WORK="$SCEN/work"; SRC="$SCEN/src"
  git init --bare -q -b main "$BARE"
  git init -q -b main "$SRC"
  G "$SRC" config user.email t@t; G "$SRC" config user.name t
  echo base > "$SRC/base.txt"; G "$SRC" add .; G "$SRC" commit -m A
  G "$SRC" checkout -b feat
  echo feat > "$SRC/feat.txt"; G "$SRC" add .; G "$SRC" commit -m B
  G "$SRC" remote add origin "$BARE"
  G "$SRC" push origin main feat
  FEAT_OID=$(git -C "$SRC" rev-parse feat)
  case "${1:-}" in
    behind|conflict)
      G "$SRC" checkout main
      if [ "$1" = conflict ]; then echo other > "$SRC/feat.txt"
      else echo more > "$SRC/more.txt"; fi
      G "$SRC" add .; G "$SRC" commit -m C
      G "$SRC" push origin main
      ;;
  esac
  BASE_TIP=$(git -C "$SRC" rev-parse main)
  git clone -q "$BARE" "$WORK"
  G "$WORK" config user.email t@t; G "$WORK" config user.name t
  G "$WORK" branch feat origin/feat
}
checks_fx() { # checks_fx <status> <conclusion-json>
  jq -n --arg s "$1" --argjson c "$2" \
    '{total_count:1, check_runs:[{name:"ci", status:$s, conclusion:$c}]}' \
    > "$FIX/checks.json"
}
# actions_check <conclusion-json> <run-id> <job-id> [name] [status]: one
# check run as GitHub Actions reports it, its details URL naming the run.
actions_check() {
  jq -n --argjson c "$1" --argjson r "$2" --argjson j "$3" \
        --arg n "${4:-test}" --arg s "${5:-completed}" \
    '{id:$j, name:$n, status:$s, conclusion:$c, app:{slug:"github-actions"},
      details_url:"https://github.invalid/owner/name/actions/runs/\($r)/job/\($j)"}'
}
checks_list_fx() { # checks_list_fx <file> <check-run-json>...
  local f="$1"; shift
  printf '%s\n' "$@" | jq -s '{total_count:length, check_runs:.}' > "$f"
}
runs_fx() { # runs_fx <file> <id:status:conclusion:attempt>...
  local f="$1"; shift
  printf '%s\n' "$@" \
    | jq -R 'split(":") | {id:(.[0] | tonumber), status:.[1],
        conclusion:(if .[2] == "null" then null else .[2] end),
        run_attempt:(.[3] | tonumber)}' \
    | jq -s '{total_count:length, workflow_runs:.}' > "$f"
}
# want_json <jq-test>: the result line's JSON, after its two leading words,
# passes the test. gh's jq sorts object keys and jq keeps them, so compare
# values, not text.
want_json() {
  local json="${OUT##*$'\n'}"
  json="${json#* }"; json="${json#* }"
  if printf '%s' "$json" | jq -e "$1" >/dev/null 2>&1; then ok
  else bad "result JSON fails $1 (got: $json)"; fi
}
status_fx() { # status_fx <state> <count>
  jq -n --arg s "$1" --argjson n "$2" '{state:$s, total_count:$n}' > "$FIX/status.json"
}
base_ref_fx() { jq -n --arg o "$1" '{object:{sha:$o, type:"commit"}}' > "$FIX/base-ref.json"; }
land_fixtures() { # green CI, an unmoved base, and a live forge head
  pr_full OPEN feat main "$FEAT_OID" false owner name
  repo_fx main; rules_fx '[]'; lists_empty; merged_fx
  printf '{"title":"T"}' > "$FIX/title.json"
  checks_fx completed '"success"'
  status_fx pending 0
  base_ref_fx "$BASE_TIP"
  echo "$BARE" > "$FIX/live-remote"
}
LAND=(land --pr 83 --repo owner/name --base-remote origin --head-remote origin --interval 1)
remote_feat() { git -C "$BARE" rev-parse refs/heads/feat; }
local_feat() { git -C "$WORK" rev-parse refs/heads/feat; }
worktree_count() { git -C "$WORK" worktree list --porcelain | grep -c '^worktree '; }
# A stop before the rebase must leave both copies of the head where check
# saw them; a push proves the guard ran too late.
want_land_untouched() { # want_land_untouched <message>
  if [ "$(remote_feat)" = "$FEAT_OID" ] && [ "$(local_feat)" = "$FEAT_OID" ]; then
    ok
  else bad "$1"; fi
}
want_land_pushed() { # the rebased head reached the forge
  if [ "$(remote_feat)" != "$FEAT_OID" ] && [ "$(local_feat)" = "$(remote_feat)" ]; then
    ok
  else bad "the rebased head was not pushed (remote $(remote_feat), local $(local_feat))"; fi
}

scenario "land merges a head already on the tip once CI is green"
land_setup; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 0
want_out "OK land {\"head_oid\":\"$FEAT_OID\",\"merged_at\":"
want_call "commits/$FEAT_OID/check-runs"
want_call "commits/$FEAT_OID/status"
want_call "git/ref/heads/main"
want_call "--match-head-commit=$FEAT_OID"
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "an on-tip land rewrote the remote branch"
want_no_err 'ignored null byte'

scenario "land merges with no queue on a plan-gated private repository"
land_setup; land_fixtures
plan_gated_fx
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 0
want_out "OK land {\"head_oid\":\"$FEAT_OID\",\"merged_at\":"
want_call "--match-head-commit=$FEAT_OID"

scenario "a plan-gated rules read lends no stderr to a later git failure"
land_setup behind; land_fixtures
plan_gated_fx
G "$WORK" remote set-url origin deploy@github.invalid:owner/name.git
G "$WORK" remote add forge git@github.invalid:owner/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
# The excerpt is git's own SSH error now; its wording differs by platform,
# so check only that it is there and that the gh error is not.
want_out '"stderr":'
want_no_out "$PLAN_MSG"

scenario "a failed base fetch quotes no credential from the remote URL"
land_setup; land_fixtures
G "$WORK" remote set-url origin 'https://x:TESTTOKEN@github.invalid/owner/name.git'
GIT_TRACE=1 GIT_TRACE_CURL=1 GIT_TRACE_REDACT=0 GIT_CURL_VERBOSE=1 \
  run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
want_out '"stderr":"fatal: unable to access'
want_no_out 'TESTTOKEN'
want_no_err 'TESTTOKEN'

scenario "land rebases a behind head, lease-pushes it, and stops for its range-diff"
land_setup behind; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
NEW_OID=$(remote_feat)
[ "$NEW_OID" != "$FEAT_OID" ] && ok || bad "the remote branch was not rewritten"
git -C "$BARE" merge-base --is-ancestor "$BASE_TIP" "$NEW_OID" && ok \
  || bad "the pushed head does not contain the fetched tip"
[ "$(local_feat)" = "$NEW_OID" ] && ok || bad "local feat is not the pushed head"
want_out "STOP rebased {\"head_oid\":\"$NEW_OID\",\"old_head_oid\":\"$FEAT_OID\",\"base_tip\":\"$BASE_TIP\","
want_no_call "commits/$NEW_OID/check-runs"
want_no_call 'pr merge'
[ "$(worktree_count)" -eq 1 ] && ok || bad "the temporary worktree was left behind"
grep -qF 'git range-diff' "$FIX/stderr" && ok || bad "stderr lacks the range-diff"
# The rerun with the new head finds it on the tip, waits for CI, and merges.
run_sm "${LAND[@]}" --head "$NEW_OID"
want_rc 0
want_out "OK land {\"head_oid\":\"$NEW_OID\",\"merged_at\":"
want_call "commits/$NEW_OID/check-runs"
want_call "--match-head-commit=$NEW_OID"
[ "$(remote_feat)" = "$NEW_OID" ] && ok || bad "the rerun rewrote the remote branch"

scenario "land stops a native-stack PR before it rebases"
land_setup behind; land_fixtures
native_stack_fx
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP native-stack'
want_land_untouched "land rewrote a native-stack PR's head"

scenario "land moves the worktree that holds the head to the rebased head"
land_setup behind; land_fixtures
G "$WORK" worktree add "$SCEN/feat-wt" feat
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebased'
NEW_OID=$(remote_feat)
[ "$(git -C "$SCEN/feat-wt" rev-parse HEAD)" = "$NEW_OID" ] && ok \
  || bad "the head worktree is not at the rebased head"
[ "$(git -C "$SCEN/feat-wt" symbolic-ref HEAD)" = refs/heads/feat ] && ok \
  || bad "the head worktree no longer has feat checked out"
[ -z "$(git -C "$SCEN/feat-wt" status --porcelain)" ] && ok || bad "the head worktree was left dirty"
[ "$(worktree_count)" -eq 2 ] && ok || bad "the temporary worktree was left behind"

scenario "files a hook writes in the temporary worktree do not leak it"
land_setup behind; land_fixtures
printf '#!/bin/sh\necho hook > hook-artifact.txt\npwd > "%s/hook-pwd"\n' "$SCEN" \
  > "$WORK/.git/hooks/post-checkout"
chmod +x "$WORK/.git/hooks/post-checkout"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebased'
[ "$(worktree_count)" -eq 1 ] && ok || bad "the temporary worktree was left behind"
# merge-cleanup's worktree sweep recognizes a dead lander's worktree only by
# this template, so the path is a contract, not a detail.
case "$(cat "$SCEN/hook-pwd" 2>/dev/null)" in
  */land-wt.*/wt) ok ;;
  *) bad "the temporary worktree is not under the land-wt template: $(cat "$SCEN/hook-pwd" 2>/dev/null)" ;;
esac

scenario "land refuses to rebase a dirty head worktree"
land_setup behind; land_fixtures
G "$WORK" worktree add "$SCEN/feat-wt" feat
echo wip > "$SCEN/feat-wt/wip.txt"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP dirty-tree'
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "the remote branch moved"

scenario "land leaves a branch that another worktree is rebasing"
land_setup behind; land_fixtures
pause_head_rebase --merge
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP op-in-progress'
want_out "an unfinished rebase of $HB is in the head worktree at"
want_out 'rebasewt'
want_land_untouched "land moved or pushed a branch that another worktree is rebasing"

scenario "a conflicting rebase is aborted and leaves both branches untouched"
land_setup conflict; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebase-conflict'
want_out 'feat.txt'
[ "$(local_feat)" = "$FEAT_OID" ] && ok || bad "local feat moved"
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "the remote branch moved"
[ "$(worktree_count)" -eq 1 ] && ok || bad "the temporary worktree was left behind"
want_no_call 'pr merge'

scenario "a push since check fails the rebase lease and restores the local branch"
land_setup behind; land_fixtures
rm -f "$FIX/live-remote"   # the forge read still shows the reviewed head
G "$SRC" checkout feat
echo late > "$SRC/late.txt"; G "$SRC" add .; G "$SRC" commit -m late
G "$SRC" push origin feat
LATE_OID=$(git -C "$SRC" rev-parse feat)
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP lease-failed'
[ "$(remote_feat)" = "$LATE_OID" ] && ok || bad "the lease did not protect the later push"
[ "$(local_feat)" = "$FEAT_OID" ] && ok || bad "local feat was not restored"
want_no_call 'pr merge'

scenario "a failed check stops land"
land_setup; land_fixtures
checks_fx completed '"failure"'
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_no_call 'pr merge'

scenario "a failed commit status stops land even with green check runs"
land_setup; land_fixtures
status_fx failure 1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_no_call 'pr merge'

# job_log_fx <job-id>: the job's log, from stdin, as the forge serves it.
job_log_fx() { cat > "$FIX/job-$1.txt"; }
# A -v log as GitHub serves it: a BOM, a timestamp on every line, and ANSI
# colour. Each failure line streams under its test's === RUN or === CONT
# before its --- FAIL, and parallel tests interleave. TestOK passes in one
# package and fails in the next, so its passing log line must not stick.
verbose_go_log() {
  printf '\357\273\277'
  sed 's/^/2026-11-20T10:00:01.1234567Z /' <<'LOG'
##[group]Run go test -v ./...
=== RUN   TestFoo
=== PAUSE TestFoo
=== RUN   TestBar
=== PAUSE TestBar
=== CONT  TestFoo
=== CONT  TestBar
    bar_test.go:30: bar went wrong
=== CONT  TestFoo
    foo_test.go:12: expected 1, got 2
--- FAIL: TestBar (0.00s)
--- FAIL: TestFoo (0.00s)
=== RUN   TestOK
    ok_test.go:5: just logging
--- PASS: TestOK (0.00s)
FAIL
FAIL	example.com/pkg	0.012s
=== RUN   TestOK
    ok_test.go:9: failed in the other package
--- FAIL: TestOK (0.00s)
FAIL
FAIL	example.com/other	0.003s
##[error]Process completed with exit code 1.
LOG
}

scenario "checks-failed names each failed Actions job by run and job"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)" \
  "$(actions_check '"success"' 102 502 lint)"
verbose_go_log | sed $'s/expected 1/\033[31mexpected 1/' | job_log_fx 501
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_json '.failed == [{name:"test", run_id:101, job_id:501,
  url:"https://github.invalid/owner/name/actions/runs/101/job/501",
  failing_tests:[{name:"TestBar", line:"bar_test.go:30: bar went wrong"},
                 {name:"TestFoo", line:"foo_test.go:12: expected 1, got 2"},
                 {name:"TestOK", line:"ok_test.go:9: failed in the other package"}]}]'
want_call 'api --allow-escape-sequences repos/owner/name/actions/jobs/501/logs'
want_calls 1 'actions/jobs/'
want_no_call 'pr merge'

scenario "checks-failed reads a plain log's failure lines after --- FAIL"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)"
long=$(printf 'x%.0s' $(seq 1 400))
job_log_fx 501 <<LOG
2026-11-20T10:00:01.0000000Z --- FAIL: TestA (0.00s)
2026-11-20T10:00:01.0000000Z     --- FAIL: TestA/sub_case (0.00s)
2026-11-20T10:00:01.0000000Z         a_test.go:10: sub failed
2026-11-20T10:00:01.0000000Z --- FAIL: TestLong (0.01s)
2026-11-20T10:00:01.0000000Z     long_test.go:3: $long
2026-11-20T10:00:01.0000000Z     long_test.go:4: second line
2026-11-20T10:00:01.0000000Z FAIL
2026-11-20T10:00:01.0000000Z FAIL	example.com/pkg	0.01s
LOG
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_json '.failed[0].failing_tests | map(.name) == ["TestA", "TestA/sub_case", "TestLong"]'
want_json '.failed[0].failing_tests[0] | has("line") | not'
want_json '.failed[0].failing_tests[1].line == "a_test.go:10: sub failed"'
want_json '.failed[0].failing_tests[2].line | (length == 300 and startswith("long_test.go:3: xxx"))'
want_json '.failed[0] | (has("log_error") or has("failing_tests_omitted")) | not'

scenario "checks-failed reads go test -json events and skips package fails"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)"
job_log_fx 501 <<'LOG'
2026-11-20T10:00:01.0000000Z {"Time":"t","Action":"run","Package":"example.com/a","Test":"TestJ"}
2026-11-20T10:00:01.0000000Z {"Time":"t","Action":"output","Package":"example.com/a","Test":"TestJ","Output":"=== RUN   TestJ\n"}
2026-11-20T10:00:01.0000000Z {"Time":"t","Action":"output","Package":"example.com/b","Test":"TestJ","Output":"    b_test.go:1: other package\n"}
2026-11-20T10:00:01.0000000Z {"Time":"t","Action":"output","Package":"example.com/a","Test":"TestJ","Output":"    j_test.go:7: got <nil>, want \u001b[31mred\u001b[0m\n"}
2026-11-20T10:00:01.0000000Z {"Time":"t","Action":"output","Package":"example.com/a","Test":"TestJ","Output":"--- FAIL: TestJ (0.00s)\n"}
2026-11-20T10:00:01.0000000Z {"Time":"t","Action":"fail","Package":"example.com/a","Test":"TestJ","Elapsed":0}
2026-11-20T10:00:01.0000000Z {"Time":"t","Action":"fail","Package":"example.com/a","Elapsed":0.01}
2026-11-20T10:00:01.0000000Z {"Time":"t","Action":"pass","Package":"example.com/b","Test":"TestJ","Elapsed":0}
2026-11-20T10:00:01.0000000Z ##[error]Process completed with exit code 1.
LOG
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_json '.failed[0].failing_tests == [{name:"TestJ", line:"j_test.go:7: got <nil>, want red"}]'

scenario "checks-failed reports log_error when the log names no Go test failure"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)"
printf '2026-11-20T10:00:01.0000000Z npm ERR! lint failed\n' | job_log_fx 501
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_json '.failed[0].log_error == "no Go test failure found in the log"'
want_json '.failed[0] | has("failing_tests") | not'

scenario "a failed log fetch keeps checks-failed and reports log_error"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)"
echo 'actions/jobs/501/logs' > "$FIX/fail-log"
echo 'gh: Not Found (HTTP 404)' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_no_out 'LOOKUP_FAILED'
want_json '.failed[0].log_error == "could not fetch the job log: gh: Not Found (HTTP 404)"'
want_json '.failed[0] | has("failing_tests") | not'
want_calls 1 'actions/jobs/501/logs'

# job_json <id> <status> <conclusion-json> <runner-name-json> <steps>
#   <created_at> [name]: one job as the forge's jobs API reports it.
job_json() {
  jq -n --argjson i "$1" --arg s "$2" --argjson c "$3" --argjson r "$4" \
        --argjson n "$5" --arg t "$6" --arg name "${7:-test}" \
    '{id:$i, name:$name, status:$s, conclusion:$c, runner_name:$r,
      steps:[range($n) | {number:(. + 1)}], created_at:$t}'
}
run_jobs_fx() { # run_jobs_fx <run-id> <job-json>...
  local r="$1"; shift
  printf '%s\n' "$@" | jq -s '{total_count:length, jobs:.}' > "$FIX/run-$r-jobs.json"
}
NOT_ACQUIRED='The job was not acquired by Runner of type hosted even after multiple attempts'
# no_runner_fx <job-id> [annotation...]: a job no runner took, with
# GitHub's annotation unless others are given.
no_runner_fx() {
  local j="$1"; shift
  [ $# -gt 0 ] || set -- "$NOT_ACQUIRED"
  job_json "$j" completed '"failure"' null 0 2020-01-01T00:00:00Z > "$FIX/job-$j.json"
  printf '%s\n' "$@" | jq -R '{message:.}' | jq -s . > "$FIX/annotations-$j.json"
}

scenario "checks-failed says a cancelled job never got a runner"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"cancelled"' 101 501)"
printf '2026-11-20T10:00:01.0000000Z waiting for a runner\n' | job_log_fx 501
long=$(printf 'y%.0s' $(seq 1 400))
no_runner_fx 501 "$NOT_ACQUIRED" "$long" three four five six
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_json '.failed[0].runner_acquired == false'
want_json ".failed[0].annotations | length == 5 and .[0] == \"$NOT_ACQUIRED\""
want_json '.failed[0].annotations[1] | length == 300'

scenario "a failed annotations read keeps checks-failed and leaves annotations out"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"cancelled"' 101 501)"
printf '2026-11-20T10:00:01.0000000Z waiting for a runner\n' | job_log_fx 501
no_runner_fx 501
echo 'check-runs/501/annotations' > "$FIX/fail-annotations"
echo 'gh: Not Found (HTTP 404)' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'
want_no_out 'LOOKUP_FAILED'
want_json '.failed[0].runner_acquired == false'
want_json '.failed[0] | has("annotations") | not'

scenario "checks-failed lists at most 20 failing tests and counts the rest"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)"
for i in $(seq 1 21); do
  printf -- '--- FAIL: Test%02d (0.00s)\n    t_test.go:%d: failed\n' "$i" "$i"
done | job_log_fx 501
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_json '.failed[0].failing_tests | (length == 20 and .[0].name == "Test01" and .[19].name == "Test20")'
want_json '.failed[0].failing_tests_omitted == 1'

scenario "a failing test's odd name and line stay escaped in the result"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)"
job_log_fx 501 <<'LOG'
{"Action":"output","Package":"p","Test":"TestQ/say_\"hi\"_\\_\tnow","Output":"    q_test.go:2: got \"a\\b\"\tthen \u0001 \u00e9\n"}
{"Action":"fail","Package":"p","Test":"TestQ/say_\"hi\"_\\_\tnow","Elapsed":0}
LOG
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
got=$(printf '%s' "${OUT##*STOP checks-failed }" | jq -j '.failed[0].failing_tests[0].name' 2>/dev/null)
[ "$got" = $'TestQ/say_"hi"_\\_\tnow' ] && ok || bad "the test name did not survive (got: $got)"
got=$(printf '%s' "${OUT##*STOP checks-failed }" | jq -j '.failed[0].failing_tests[0].line' 2>/dev/null)
[ "$got" = $'q_test.go:2: got "a\\b"\tthen \001 \\u00e9' ] && ok || bad "the failure line did not survive (got: $got)"

scenario "the fetched job log is removed on exit"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)"
verbose_go_log | job_log_fx 501
mkdir -p "$SCEN/tmpdir"
OUT=$(cd "$WORK" && TMPDIR="$SCEN/tmpdir" PATH="$SHIMD:$PATH" bash "$SCRIPT" "${LAND[@]}" --head "$FEAT_OID" 2>"$FIX/stderr")
RC=$?
want_rc 2
want_json '.failed[0].failing_tests | length == 3'
[ -z "$(ls -A "$SCEN/tmpdir")" ] && ok || bad "temp files left behind: $(ls -A "$SCEN/tmpdir")"

scenario "a failed check's name stays escaped in the failed array"
land_setup; land_fixtures
odd_name=$'say "hi" \\ \tnow'
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501 "$odd_name")"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
got=$(printf '%s' "${OUT#*STOP checks-failed }" | jq -j '.failed[0].name' 2>/dev/null)
[ "$got" = "$odd_name" ] && ok || bad "the failed check's name did not survive (got: $got)"

scenario "a dry run's checks-failed gives null ids to other apps and statuses"
land_setup; land_fixtures
checks_list_fx "$FIX/checks.json" \
  '{"id":777,"name":"external","status":"completed","conclusion":"failure","app":{"slug":"circleci"},"details_url":"https://ci.invalid/build/9"}'
echo '{"state":"failure","total_count":2,"statuses":[{"context":"deploy/preview","state":"error","target_url":"https://ci.invalid/9"},{"context":"docs","state":"success","target_url":null}]}' \
  > "$FIX/status.json"
run_sm "${LAND[@]}" --head "$FEAT_OID" --dry-run
want_rc 2
want_out 'STOP checks-failed'
want_out 'dry run'
want_json '.failed == [
  {name:"external", run_id:null, job_id:null, url:"https://ci.invalid/build/9"},
  {name:"deploy/preview", run_id:null, job_id:null, url:"https://ci.invalid/9"}]'
want_no_call 'actions/jobs'

scenario "a green read waits for a second read before it passes"
land_setup; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 0
[ "$(grep -c "commits/$FEAT_OID/check-runs" "$FIX/calls.log")" -ge 2 ] && ok \
  || bad "land passed CI on a single read"

scenario "a single green read at the cap is pending, not passed"
land_setup; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP checks-pending'
want_no_call 'pr merge'

scenario "a check still running at the cap stops land"
land_setup; land_fixtures
checks_fx in_progress null
run_sm "${LAND[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP checks-pending'
want_no_call 'pr merge'

scenario "a commit with no CI at the cap is missing, not green"
land_setup; land_fixtures
echo '{"total_count":0,"check_runs":[]}' > "$FIX/checks.json"
run_sm "${LAND[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP checks-missing'
want_no_call 'pr merge'

scenario "an unreadable check list is unknown, not green"
land_setup; land_fixtures
rm -f "$FIX/checks.json"
echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
GH_DEBUG=api run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED check-runs'
want_out '"stderr":"gh: Service Unavailable (HTTP 503)"}'
want_no_out 'SECRET-313'
want_no_call 'pr merge'

scenario "the legacy DEBUG variable cannot put headers in the excerpt"
land_setup; land_fixtures
rm -f "$FIX/checks.json"
echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
unset GH_DEBUG
DEBUG=api run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out '"stderr":"gh: Service Unavailable (HTTP 503)"}'
want_no_out 'SECRET-313'

scenario "a GODEBUG http2 trace cannot put headers in the excerpt"
land_setup; land_fixtures
rm -f "$FIX/checks.json"
echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
GODEBUG=netdns=go,http2debug=2 run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out '"stderr":"gh: Service Unavailable (HTTP 503)"}'
want_no_out 'SECRET-313'

scenario "the excerpt is JSON-escaped and cut to 300 bytes"
land_setup; land_fixtures
rm -f "$FIX/checks.json"
printf 'gh: "quoted" failure\nline two %0400d\n' 0 > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out '"stderr":"gh: \"quoted\" failure\nline two 000'
got=$(printf '%s' "${OUT#*LOOKUP_FAILED check-runs }" | jq -j .stderr 2>/dev/null)
if [ "$got" = "$(head -c 300 "$FIX/gh-stderr")" ]; then ok
else bad "stderr is not the first 300 bytes of gh's error output (got ${#got} chars)"; fi

# ---- transient read retries ----

# Every forge read retries a transient failure up to three attempts; the
# first PR read stands in for them all.
PR_READ=headRepositoryOwner

scenario "a forge read that fails twice with a 503 then works"
std_setup; std_fixtures
printf '%s\n2\n' "$PR_READ" > "$FIX/fail-pr"
echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
run_sm "${CHECK[@]}"
want_rc 0
want_out 'OK check'
want_calls 3 "$PR_READ"
want_err 'land.sh: forge read failed (attempt 1 of 3): gh: Service Unavailable (HTTP 503); retrying in 1s'
want_err 'land.sh: forge read failed (attempt 2 of 3): gh: Service Unavailable (HTTP 503); retrying in 2s'

scenario "a forge read that keeps failing with a 503 stops after three attempts"
std_setup; std_fixtures
echo "$PR_READ" > "$FIX/fail-pr"
echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED pr-view'
want_out '"stderr":"gh: Service Unavailable (HTTP 503)"}'
want_calls 3 "$PR_READ"

# gh api, gh pr, and a GraphQL lookup each word a permanent failure their
# own way; captured from gh 2.99.0 on 2026-10-23.
for answer in 'gh: Not Found (HTTP 404)' 'gh: Bad credentials (HTTP 401)' \
  'gh: Validation Failed (HTTP 422)' \
  'HTTP 401: Bad credentials (https://api.github.com/graphql)' \
  'GraphQL: Could not resolve to a PullRequest with the number of 83. (repository.pullRequest)'; do
  scenario "a forge read answered with '$answer' fails without a retry"
  std_setup; std_fixtures
  echo "$PR_READ" > "$FIX/fail-pr"
  echo "$answer" > "$FIX/gh-stderr"
  run_sm "${CHECK[@]}"
  want_rc 4
  want_out 'LOOKUP_FAILED pr-view'
  want_calls 1 "$PR_READ"
  want_no_err 'forge read failed'
done

scenario "a 403 that names a rate limit is retried"
std_setup; std_fixtures
echo "$PR_READ" > "$FIX/fail-pr"
echo 'gh: API rate limit exceeded for user ID 1. (HTTP 403)' > "$FIX/gh-stderr"
run_sm "${CHECK[@]}"
want_rc 4
want_out 'LOOKUP_FAILED pr-view'
want_calls 3 "$PR_READ"

# The retry line quotes gh's stderr, so it gets the excerpt's guarantee:
# with debug output asked for every way gh and Go read it, no header.
for debug in GH_DEBUG=api DEBUG=api GODEBUG=netdns=go,http2debug=2 \
  'GODEBUG=netdns=go, http2debug=1' GODEBUG=x=http2debug=2; do
  scenario "a retried read under $debug logs no request header"
  std_setup; std_fixtures
  printf '%s\n1\n' "$PR_READ" > "$FIX/fail-pr"
  echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
  unset GH_DEBUG DEBUG
  export "$debug"
  run_sm "${CHECK[@]}"
  unset "${debug%%=*}"
  want_rc 0
  want_err 'forge read failed (attempt 1 of 3): gh: Service Unavailable (HTTP 503)'
  want_no_err 'SECRET-313'
done

# A failed CI poll is no read: the poll loop retries it on --interval.
scenario "a check-runs read that fails between green reads resets the green count"
land_setup; land_fixtures
printf 'check-runs\n1\n1\n' > "$FIX/fail-checks"
echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 0
want_out 'OK land'
want_calls 4 "commits/$FEAT_OID/check-runs"
want_err 'land.sh: CI poll failed (1 of 3 in a row)'

scenario "land never retries a merge after the base moved during the backoff"
land_setup; land_fixtures; merge_open_fx
echo 1 > "$FIX/merge-fails"
printf '%s\n' "$GRAPHQL_500" > "$FIX/merge-stderr"
MOVING="$SCEN/moving-base"
mkdir -p "$MOVING"
{
  echo '#!/bin/sh'
  printf '[ "$1" != 2 ] || printf %q > %q\n' \
    '{"object":{"sha":"9999999999999999999999999999999999999999","type":"commit"}}' \
    "$FIX/base-ref.json"
} > "$MOVING/sleep"
chmod +x "$MOVING/sleep"
run_sm_with_git_shim "$MOVING" "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP base-moved'
want_out 'while the merge was retried'
want_calls 1 'pr merge'

scenario "a commit-status read that fails once is polled again"
land_setup; land_fixtures
printf 'commits/%s/status\n1\n' "$FEAT_OID" > "$FIX/fail-status"
echo 'gh: unexpected end of JSON input' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 0
want_out 'OK land'
want_calls 3 "commits/$FEAT_OID/check-runs"

scenario "three failed CI polls in a row end the wait"
land_setup; land_fixtures
rm -f "$FIX/checks.json"
echo 'error connecting to api.github.com' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED check-runs'
want_out '3 CI polls in a row failed'
want_out '"stderr":"error connecting to api.github.com'
want_calls 3 "commits/$FEAT_OID/check-runs"
want_no_err 'forge read failed'
want_no_call 'pr merge'

scenario "a 404 in the CI wait ends it at once"
land_setup; land_fixtures
rm -f "$FIX/checks.json"
echo 'gh: Not Found (HTTP 404)' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED check-runs'
want_calls 1 "commits/$FEAT_OID/check-runs"
want_no_call 'pr merge'

scenario "a failed CI poll at the cap is a lookup failure, not pending"
land_setup; land_fixtures
rm -f "$FIX/checks.json"
echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 4
want_out 'LOOKUP_FAILED check-runs'
want_out 'the last CI poll before the 0-minute cap failed'
want_calls 1 "commits/$FEAT_OID/check-runs"

scenario "a dry run retries its CI read, then reports it unread"
land_setup; land_fixtures
rm -f "$FIX/checks.json"
echo 'gh: Service Unavailable (HTTP 503)' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID" --dry-run
want_rc 4
want_out 'LOOKUP_FAILED check-runs'
want_out 'could not read check runs for'
want_calls 3 "commits/$FEAT_OID/check-runs"

scenario "a base that moved after the fetch stops land before the merge"
land_setup; land_fixtures
base_ref_fx 9999999999999999999999999999999999999999
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP base-moved'
want_no_call 'pr merge'

delegate_fx() { # delegate_fx <landing> [branch]: a new record at the remote's branch
  G "$SRC" checkout "${2:-main}"
  printf 'format 1\ngeneration 3\nlanding %s\ncleanup standalone\n' "$1" > "$SRC/.landing-delegation"
  G "$SRC" add .landing-delegation; G "$SRC" commit -m delegate
  G "$SRC" push origin "${2:-main}"
  BASE_TIP=$(git -C "$SRC" rev-parse main)
}

scenario "a delegated landing stops land before it rebases or pushes"
land_setup behind; delegate_fx 'delegated freeside'; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP landing-delegated'
want_out "assigns landing to 'freeside'"
want_land_untouched "a delegated landing rewrote the head"
want_no_call 'pr merge'

scenario "a landing the record keeps standalone rebases as before"
land_setup behind; delegate_fx standalone; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_out 'STOP rebased'
want_land_pushed

scenario "a malformed delegation record stops land before it pushes"
land_setup behind; delegate_fx 'delegated'; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP bad-delegation'
want_land_untouched "a malformed record let land rewrite the head"

scenario "a landing delegated during the CI wait stops before the merge"
land_setup; land_fixtures
G "$SRC" checkout main
printf 'format 1\ngeneration 3\nlanding delegated freeside\ncleanup standalone\n' > "$SRC/.landing-delegation"
G "$SRC" add .landing-delegation; G "$SRC" commit -m delegate
checks_fx in_progress null
DELEGATING="$SCEN/delegating"
mkdir -p "$DELEGATING"
{
  echo '#!/bin/sh'
  printf 'git -C %q push -q origin main 2>/dev/null\n' "$SRC"
  printf 'cp %q %q\n' "$SCEN/green.json" "$FIX/checks.json"
} > "$DELEGATING/sleep"
chmod +x "$DELEGATING/sleep"
jq '.check_runs[0].status = "completed" | .check_runs[0].conclusion = "success"' "$FIX/checks.json" > "$SCEN/green.json"
run_sm_with_git_shim "$DELEGATING" "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP landing-delegated'
want_no_call 'pr merge'

scenario "a default branch switched to a delegated one during the CI wait stops before the merge"
land_setup; land_fixtures
G "$SRC" checkout -b trunk main
printf 'format 1\ngeneration 3\nlanding delegated freeside\ncleanup standalone\n' > "$SRC/.landing-delegation"
G "$SRC" add .landing-delegation; G "$SRC" commit -m delegate
G "$SRC" push origin trunk
checks_fx in_progress null
DELEGATING="$SCEN/delegating"
mkdir -p "$DELEGATING"
jq '.check_runs[0].status = "completed" | .check_runs[0].conclusion = "success"' "$FIX/checks.json" > "$SCEN/green.json"
jq '.default_branch = "trunk"' "$FIX/repo.json" > "$SCEN/trunk.json"
{
  echo '#!/bin/sh'
  printf 'cp %q %q\n' "$SCEN/trunk.json" "$FIX/repo.json"
  printf 'cp %q %q\n' "$SCEN/green.json" "$FIX/checks.json"
} > "$DELEGATING/sleep"
chmod +x "$DELEGATING/sleep"
run_sm_with_git_shim "$DELEGATING" "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP landing-delegated'
want_no_call 'pr merge'

scenario "a landing delegated during a merge retry's backoff is not merged again"
std_setup; std_fixtures; merge_open_fx
echo 1 > "$FIX/merge-fails"
printf '%s\n' "$GRAPHQL_500" > "$FIX/merge-stderr"
G "$SRC" fetch origin main; G "$SRC" checkout main; G "$SRC" merge --ff-only FETCH_HEAD
printf 'format 1\ngeneration 3\nlanding delegated freeside\ncleanup standalone\n' > "$SRC/.landing-delegation"
G "$SRC" add .landing-delegation; G "$SRC" commit -m delegate
DELEGATING="$SCEN/delegating"
mkdir -p "$DELEGATING"
printf '#!/bin/sh\ngit -C %q push -q origin main 2>/dev/null\n' "$SRC" > "$DELEGATING/sleep"
chmod +x "$DELEGATING/sleep"
run_sm_with_git_shim "$DELEGATING" merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID" --interval 1
want_rc 2
want_out 'STOP landing-delegated'
want_calls 1 'pr merge'

scenario "a delegation record land can't read is a failed lookup, not a standalone one"
land_setup behind; land_fixtures
fetch_fail_fx '--no-tags' '' "fatal: couldn't find remote ref refs/heads/main"
run_sm_with_git_shim "$FETCH_SHIM" "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED delegation'
want_land_untouched "an unread record let land rewrite the head"

scenario "an ignored file the base starts tracking stops the worktree move"
land_setup behind; land_fixtures
G "$WORK" worktree add "$SCEN/feat-wt" feat
echo more.txt >> "$WORK/.git/info/exclude"
echo mine > "$SCEN/feat-wt/more.txt"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP ignored-clobber'
[ "$(cat "$SCEN/feat-wt/more.txt")" = mine ] && ok || bad "the ignored file was overwritten"
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "the remote branch moved"
[ "$(local_feat)" = "$FEAT_OID" ] && ok || bad "local feat moved"

# Git's refusal names every blocking file; a long list must still classify.
scenario "many ignored files in the way still stop ignored-clobber"
land_setup
G "$SRC" checkout main
for i in $(seq 1 40); do echo "$i" > "$SRC/generated-file-with-a-long-name-$i.out"; done
G "$SRC" add .; G "$SRC" commit -m many; G "$SRC" push origin main
BASE_TIP=$(git -C "$SRC" rev-parse main)
G "$WORK" worktree add "$SCEN/feat-wt" feat
echo '*.out' >> "$WORK/.git/info/exclude"
for i in $(seq 1 40); do echo mine > "$SCEN/feat-wt/generated-file-with-a-long-name-$i.out"; done
land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP ignored-clobber'
[ "$(cat "$SCEN/feat-wt/generated-file-with-a-long-name-40.out")" = mine ] && ok || bad "an ignored file was overwritten"
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "the remote branch moved"

# The base replaces a tracked directory with a file, or adds a path under an
# ignored file. A rebase or reset deletes the ignored file in both shapes.
for shape in dir-to-file file-to-dir; do
  scenario "an ignored file in the way of a $shape change stops the worktree move"
  land_setup
  G "$SRC" checkout main
  if [ "$shape" = dir-to-file ]; then
    mkdir "$SRC/d"; echo x > "$SRC/d/x"; G "$SRC" add d; G "$SRC" commit -m M1
    G "$SRC" checkout feat; G "$SRC" rebase main; G "$SRC" push -f origin feat
    G "$SRC" checkout main
    G "$SRC" rm -r d; echo file > "$SRC/d"; G "$SRC" add d; G "$SRC" commit -m M2
    keep=d/keep.log; echo '*.log' >> "$WORK/.git/info/exclude"
  else
    mkdir "$SRC/d"; echo x > "$SRC/d/x"; G "$SRC" add d; G "$SRC" commit -m M1
    keep=d; echo /d >> "$WORK/.git/info/exclude"
  fi
  G "$SRC" push origin main
  BASE_TIP=$(git -C "$SRC" rev-parse main); FEAT_OID=$(git -C "$SRC" rev-parse feat)
  G "$WORK" fetch origin; G "$WORK" branch -f feat origin/feat
  G "$WORK" worktree add "$SCEN/feat-wt" feat
  mkdir -p "$(dirname "$SCEN/feat-wt/$keep")"; echo mine > "$SCEN/feat-wt/$keep"
  land_fixtures
  run_sm "${LAND[@]}" --head "$FEAT_OID"
  want_rc 2
  want_out 'STOP ignored-clobber'
  [ "$(cat "$SCEN/feat-wt/$keep" 2>/dev/null)" = mine ] && ok || bad "the ignored file was overwritten or removed"
  [ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "the remote branch moved"
  [ "$(local_feat)" = "$FEAT_OID" ] && ok || bad "local feat moved"
done

# The head stops tracking base.txt and keeps it as an ignored local file. An
# in-place rebase would check out the base tip over it and then delete it.
# Rebased elsewhere, an unchanged base lands with the file intact, and a
# modify/delete conflict stops with it intact.
for base_edit in unchanged modified; do
  scenario "an ignored file the head untracked survives land (base $base_edit)"
  land_setup behind
  if [ "$base_edit" = modified ]; then
    G "$SRC" checkout main
    echo changed > "$SRC/base.txt"; G "$SRC" commit -am D
    G "$SRC" push origin main
    BASE_TIP=$(git -C "$SRC" rev-parse main)
  fi
  G "$WORK" worktree add "$SCEN/feat-wt" feat
  G "$SCEN/feat-wt" rm --cached base.txt
  echo base.txt > "$SCEN/feat-wt/.gitignore"
  G "$SCEN/feat-wt" add .gitignore; G "$SCEN/feat-wt" commit -m untrack
  G "$SCEN/feat-wt" push origin feat
  FEAT_OID=$(git -C "$SCEN/feat-wt" rev-parse HEAD)
  echo mine > "$SCEN/feat-wt/base.txt"
  land_fixtures
  run_sm "${LAND[@]}" --head "$FEAT_OID"
  if [ "$base_edit" = modified ]; then
    want_rc 2
    want_out 'STOP rebase-conflict'
    [ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "the remote branch moved"
  else
    want_rc 2
    want_out 'STOP rebased'
    [ "$(git -C "$SCEN/feat-wt" rev-parse HEAD)" = "$(remote_feat)" ] && ok \
      || bad "the head worktree is not at the rebased head"
  fi
  [ "$(cat "$SCEN/feat-wt/base.txt" 2>/dev/null)" = mine ] && ok || bad "the ignored file was overwritten or removed"
done

scenario "a push since check restores the branch in its own worktree"
land_setup behind; land_fixtures
rm -f "$FIX/live-remote"
G "$WORK" worktree add "$SCEN/feat-wt" feat
G "$SRC" checkout feat
echo late > "$SRC/late.txt"; G "$SRC" add .; G "$SRC" commit -m late
G "$SRC" push origin feat
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP lease-failed'
[ "$(git -C "$SCEN/feat-wt" rev-parse HEAD)" = "$FEAT_OID" ] && ok \
  || bad "the head worktree was not reset to the reviewed head"
[ -z "$(git -C "$SCEN/feat-wt" status --porcelain)" ] && ok || bad "the head worktree was left dirty"

scenario "a rebase that leaves nothing to land never pushes the base tip"
land_setup behind; land_fixtures
G "$SRC" checkout main
G "$SRC" cherry-pick "$FEAT_OID"
G "$SRC" push origin main
BASE_TIP=$(git -C "$SRC" rev-parse main); base_ref_fx "$BASE_TIP"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebase-failed'
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "the base tip was pushed as the head"
[ "$(local_feat)" = "$FEAT_OID" ] && ok || bad "local feat was not restored"

scenario "land rebases a behind head under a stacked PR and reports it"
land_setup behind; land_fixtures
echo '[{"number":90}]' > "$FIX/stacked.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebased'
want_land_pushed
want_err 'open PR(s) 90 are based on feat'

scenario "a base force-pushed to a non-descendant still lands against its new tip"
land_setup behind
G "$SRC" checkout main
G "$SRC" commit --amend -m C-rewritten
G "$SRC" push -f origin main
BASE_TIP=$(git -C "$SRC" rev-parse main)
land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebased'
want_out "\"base_tip\":\"$BASE_TIP\""
git -C "$BARE" merge-base --is-ancestor "$BASE_TIP" "$(remote_feat)" && ok \
  || bad "the pushed head does not contain the rewritten tip"

scenario "a lagging base remote stops before the rebase"
land_setup behind; land_fixtures
base_ref_fx 9999999999999999999999999999999999999999
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP base-moved'
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "land rebased against a stale base"

scenario "neutral and skipped checks pass, a cancelled one fails"
land_setup; land_fixtures
echo '{"total_count":2,"check_runs":[{"name":"a","status":"completed","conclusion":"neutral"},{"name":"b","status":"completed","conclusion":"skipped"}]}' > "$FIX/checks.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 0
scenario "a cancelled check fails land"
land_setup; land_fixtures
checks_fx completed '"cancelled"'
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP checks-failed'

scenario "a pending commit status holds land at the cap"
land_setup; land_fixtures
status_fx pending 1
run_sm "${LAND[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP checks-pending'

scenario "a third head after the push stops land"
land_setup behind; land_fixtures
rm -f "$FIX/live-remote"
pr_full OPEN feat main "$FEAT_OID" false owner name
# The forge reports neither the reviewed head nor the pushed one after the
# push: the shim serves this fixture to every read after the first.
jq '.headRefOid = "8888888888888888888888888888888888888888"' "$FIX/pr-full.json" > "$FIX/pr-next.json"
: > "$FIX/pr-next-armed"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP oid-mismatch'
want_no_call 'pr merge'

scenario "a retarget during the CI wait stops land"
land_setup; land_fixtures
: > "$FIX/pr-next-armed"
jq '.baseRefName = "release"' "$FIX/pr-full.json" > "$FIX/pr-next.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP base-moved'
want_no_call 'pr merge'

scenario "land reads the PR title in its post-CI reread and preserves it verbatim"
land_setup; land_fixtures
: > "$FIX/pr-next-armed"
jq --arg t 'Fix C:\tmp "x"  now' '.title = $t' "$FIX/pr-full.json" > "$FIX/pr-next.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 0
want_out 'OK land'
want_call '--subject=Fix C:\tmp "x"  now (#83) --body='
want_calls 1 '--json state,headRefOid,baseRefName,title '
want_no_call '--json title '

scenario "an empty title in land's post-CI reread fails closed without a second read"
land_setup; land_fixtures
: > "$FIX/pr-next-armed"
jq '.title = ""' "$FIX/pr-full.json" > "$FIX/pr-next.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED title'
want_no_call 'pr merge'
want_no_call '--json title '

scenario "a null title in land's post-CI reread fails closed without a second read"
land_setup; land_fixtures
: > "$FIX/pr-next-armed"
jq '.title = null' "$FIX/pr-full.json" > "$FIX/pr-next.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED title'
want_no_call 'pr merge'
want_no_call '--json title '

scenario "a newline-only title in land's post-CI reread fails closed"
land_setup; land_fixtures
: > "$FIX/pr-next-armed"
jq --arg t $'\n\n' '.title = $t' "$FIX/pr-full.json" > "$FIX/pr-next.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED title'
want_no_call 'pr merge'
want_no_call '--json title '

scenario "a null-with-newline title in land's post-CI reread fails closed"
land_setup; land_fixtures
: > "$FIX/pr-next-armed"
jq --arg t $'null\n' '.title = $t' "$FIX/pr-full.json" > "$FIX/pr-next.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED title'
want_no_call 'pr merge'
want_no_call '--json title '

scenario "a PR that closed during the CI wait with a null title still stops pr-not-open"
land_setup; land_fixtures
: > "$FIX/pr-next-armed"
jq '.state = "CLOSED" | .title = null' "$FIX/pr-full.json" > "$FIX/pr-next.json"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pr-not-open'
want_no_call 'pr merge'
want_no_call '--json title '

scenario "a failed post-CI reread ends LOOKUP_FAILED pr-view"
land_setup; land_fixtures
echo 'state,headRefOid,baseRefName,title' > "$FIX/fail-reread"
echo 'gh: Not Found (HTTP 404)' > "$FIX/gh-stderr"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED pr-view'
want_no_call 'pr merge'

scenario "a dry run on a behind head reports not-on-tip and changes nothing"
land_setup behind; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID" --dry-run
want_rc 2
want_out 'STOP not-on-tip'
want_out 'dry run'
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "a dry run pushed"
[ "$(local_feat)" = "$FEAT_OID" ] && ok || bad "a dry run rebased"
grep -qF 'checks:' "$FIX/stderr" && grep -qF 'base:' "$FIX/stderr" && ok \
  || bad "the dry run did not report every check"
want_no_call 'pr merge'

scenario "a dry run on a ready head reports the merge it would make"
land_setup; land_fixtures
run_sm "${LAND[@]}" --head "$FEAT_OID" --dry-run
want_rc 0
want_out "OK land {\"dry_run\":true,\"head_oid\":\"$FEAT_OID\""
want_no_call 'pr merge'

scenario "a cross-repository head behind the tip is the author's to rebase"
land_setup behind; land_fixtures
pr_full OPEN feat main "$FEAT_OID" true someone fork
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP not-on-tip'
[ "$(remote_feat)" = "$FEAT_OID" ] && ok || bad "land pushed a fork's branch"

# ---- rerun phase ----

RERUN=(rerun --pr 83 --repo owner/name --interval 1)
# A failed job 501 in run 101 beside a green run 102, as land's
# checks-failed leaves them, and the rerun job 601 that replaces 501 once
# the rerun is requested.
rerun_fixtures() {
  land_fixtures
  checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)" \
    "$(actions_check '"success"' 102 502 lint)"
  runs_fx "$FIX/runs.json" 101:completed:failure:1 102:completed:success:1
  checks_list_fx "$FIX/checks-after-rerun.json" \
    "$(actions_check null 101 601 test in_progress)" \
    "$(actions_check '"success"' 102 502 lint)"
}

scenario "rerun waits for a running workflow run, then reruns only the failed one"
land_setup; rerun_fixtures
runs_fx "$FIX/runs.json" 101:in_progress:null:1 102:completed:success:1
runs_fx "$FIX/runs-next.json" 101:completed:failure:1 102:completed:success:1
GH_DEBUG=api GODEBUG=netdns=go,http2debug=2 run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 0
want_out "OK rerun {\"head_oid\":\"$FEAT_OID\",\"runs\":[{\"run_id\":101,\"failed_jobs\":[501]}]}"
want_calls 2 "actions/runs?head_sha=$FEAT_OID"
want_calls 1 'run rerun'
want_call 'run rerun 101 --failed --repo=owner/name'
grep -qxF 'GH_DEBUG= GODEBUG=netdns=go' "$FIX/rerun-env.log" && ok \
  || bad "the rerun request ran with debug output on ($(cat "$FIX/rerun-env.log" 2>/dev/null))"
want_no_call 'pr merge'

scenario "rerun stops checks-pending at the cap and reruns nothing"
land_setup; rerun_fixtures
runs_fx "$FIX/runs.json" 101:in_progress:null:1 102:completed:success:1
run_sm "${RERUN[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP checks-pending'
want_out 'run 101 (in_progress)'
want_no_call 'run rerun'

scenario "a failed run already rerun stops rerun-spent"
land_setup; rerun_fixtures
runs_fx "$FIX/runs.json" 101:completed:failure:2 102:completed:success:1
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rerun-spent'
want_out 'run 101 (attempt 2)'
want_no_call 'run rerun'

scenario "a failed check from another app stops rerun-unsupported"
land_setup; rerun_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)" \
  '{"id":777,"name":"external","status":"completed","conclusion":"failure","app":{"slug":"circleci"},"details_url":"https://ci.invalid/build/9"}'
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rerun-unsupported'
want_out 'external (failure)'
want_no_call 'run rerun'

scenario "a failing commit status stops rerun-unsupported"
land_setup; rerun_fixtures
echo '{"state":"failure","total_count":1,"statuses":[{"context":"deploy/preview","state":"failure","target_url":"https://ci.invalid/9"}]}' \
  > "$FIX/status.json"
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rerun-unsupported'
want_out 'commit statuses (failure)'
want_no_call 'run rerun'

scenario "a head with no failing Actions job stops nothing-to-rerun"
land_setup; land_fixtures
# Run 103 failed earlier on the same commit, but no latest check run is
# its, so it no longer decides CI.
runs_fx "$FIX/runs.json" 101:completed:success:2 103:completed:failure:1
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP nothing-to-rerun'
want_no_call 'run rerun'

scenario "an older failed run on the same commit is neither rerun nor spent"
land_setup; rerun_fixtures
runs_fx "$FIX/runs.json" 101:completed:failure:1 102:completed:success:1 \
  103:completed:failure:2
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 0
want_out '"runs":[{"run_id":101,"failed_jobs":[501]}]}'
want_calls 1 'run rerun'
want_no_call 'run rerun 103'

scenario "a failing job whose run did not fail stops rerun-unsupported"
land_setup; rerun_fixtures
runs_fx "$FIX/runs.json" 101:completed:success:1 102:completed:success:1
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rerun-unsupported'
want_out 'workflow run(s) 101, which did not fail'
want_no_call 'run rerun'

scenario "rerun maps each failed job to its own run"
land_setup; rerun_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)" \
  "$(actions_check '"timed_out"' 101 503 build)" \
  "$(actions_check '"failure"' 102 502 lint)"
runs_fx "$FIX/runs.json" 101:completed:failure:1 102:completed:failure:1
checks_list_fx "$FIX/checks-after-rerun.json" \
  "$(actions_check null 101 601 test in_progress)" \
  "$(actions_check null 101 603 build in_progress)" \
  "$(actions_check null 102 602 lint in_progress)"
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 0
want_out '"runs":[{"run_id":101,"failed_jobs":[501,503]},{"run_id":102,"failed_jobs":[502]}]}'
want_call 'run rerun 101 --failed'
want_call 'run rerun 102 --failed'

scenario "rerun waits for rerun jobs that register late"
land_setup; rerun_fixtures
: > "$FIX/rerun-registers-late"
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 0
want_out 'OK rerun'
# One read to decide, one that still lists job 501, one that does not.
want_calls 3 "commits/$FEAT_OID/check-runs"

scenario "a refused rerun quotes gh's error without debug output"
land_setup; rerun_fixtures
checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)" \
  "$(actions_check '"failure"' 102 502 lint)"
runs_fx "$FIX/runs.json" 101:completed:failure:1 102:completed:failure:1
echo 'run rerun 102' > "$FIX/fail-rerun"
echo 'HTTP 403: Must have admin rights to Repository.' > "$FIX/gh-stderr"
GH_DEBUG=api GODEBUG=http2debug=1 run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rerun-refused'
want_out 'Must have admin rights to Repository.'
want_out 'already rerun: 101'
want_no_out 'SECRET-313'
want_call 'run rerun 101'

scenario "a rerun whose jobs never register stops rerun-unconfirmed"
land_setup; rerun_fixtures
rm -f "$FIX/checks-after-rerun.json"
run_sm "${RERUN[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP rerun-unconfirmed'
want_out 'check run(s) 501 are still the latest'
want_call 'run rerun 101'

INFRA=("${RERUN[@]}" --infra-retry)
# Run 101's job 501 got no runner, as the forge records it.
no_runner_rerun_fixtures() { # no_runner_rerun_fixtures <attempt> [annotation]
  rerun_fixtures
  checks_list_fx "$FIX/checks.json" "$(actions_check '"cancelled"' 101 501)" \
    "$(actions_check '"success"' 102 502 lint)"
  runs_fx "$FIX/runs.json" "101:completed:failure:$1" 102:completed:success:1
  run_jobs_fx 101 "$(job_json 501 completed '"cancelled"' null 0 2020-01-01T00:00:00Z)"
  shift
  no_runner_fx 501 "$@"
}

scenario "infra retry reruns a second attempt when a job never got a runner"
land_setup; no_runner_rerun_fixtures 2
run_sm "${INFRA[@]}" --head "$FEAT_OID"
want_rc 0
want_out "OK rerun {\"head_oid\":\"$FEAT_OID\",\"runs\":[{\"run_id\":101,\"failed_jobs\":[501]}],\"acquired_failures\":[]}"
want_call 'run rerun 101 --failed --repo=owner/name'
want_call 'check-runs/501/annotations'

scenario "infra retry without the forge's annotation stops rerun-spent"
land_setup; no_runner_rerun_fixtures 2 'The operation was canceled.'
run_sm "${INFRA[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rerun-spent'
want_out 'run 101 (attempt 2, and no job the forge proves never got a runner)'
want_no_call 'run rerun'

scenario "infra retry never makes a third rerun"
land_setup; no_runner_rerun_fixtures 3
run_sm "${INFRA[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rerun-spent'
want_out 'run 101 (attempt 3)'
want_no_call 'run rerun'

scenario "a failed proof read under infra retry is LOOKUP_FAILED"
land_setup; no_runner_rerun_fixtures 2
echo 'check-runs/501/annotations' > "$FIX/fail-annotations"
echo 'gh: Not Found (HTTP 404)' > "$FIX/gh-stderr"
run_sm "${INFRA[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED job-runner'
want_no_call 'run rerun'

scenario "infra retry reruns a gate job beside a no-runner job and names it"
land_setup; no_runner_rerun_fixtures 2
checks_list_fx "$FIX/checks.json" "$(actions_check '"cancelled"' 101 501)" \
  "$(actions_check '"failure"' 101 503 'required "gate"')" \
  "$(actions_check '"success"' 102 502 lint)"
run_jobs_fx 101 "$(job_json 501 completed '"cancelled"' null 0 2020-01-01T00:00:00Z)" \
  "$(job_json 503 completed '"failure"' '"GitHub Actions 7"' 3 2020-01-01T00:00:00Z 'required "gate"')"
run_sm "${INFRA[@]}" --head "$FEAT_OID"
want_rc 0
want_json '.runs == [{run_id:101, failed_jobs:[501,503]}]'
want_json '.acquired_failures == [{job_id:503, name:"required \"gate\""}]'
want_call 'run rerun 101 --failed'

# Run 101 is still going: job 501 never got a runner, and job 503 has sat
# queued without one since 2020. Cancelling it finishes the run.
wedged_fixtures() {
  rerun_fixtures
  runs_fx "$FIX/runs.json" 101:in_progress:null:1 102:completed:success:1
  runs_fx "$FIX/runs-after-cancel.json" 101:completed:cancelled:1 102:completed:success:1
  checks_list_fx "$FIX/checks.json" "$(actions_check '"failure"' 101 501)" \
    "$(actions_check '"cancelled"' 101 503 macos)" \
    "$(actions_check '"success"' 102 502 lint)"
  run_jobs_fx 101 "$(job_json 501 completed '"failure"' null 0 2020-01-01T00:00:00Z)" \
    "$(job_json 503 queued null null 0 2020-01-01T00:00:00Z macos)"
  no_runner_fx 501
}

scenario "infra retry cancels a wedged run, then reruns it"
land_setup; wedged_fixtures
GH_DEBUG=api GODEBUG=http2debug=1 run_sm "${INFRA[@]}" --head "$FEAT_OID"
want_rc 0
want_calls 1 'run cancel'
want_call 'run cancel 101 --repo=owner/name'
want_call 'run rerun 101 --failed'
want_json '.cancelled_runs == [101]'
want_json '.runs == [{run_id:101, failed_jobs:[501,503]}]'
grep -qvxF 'GH_DEBUG= GODEBUG=' "$FIX/rerun-env.log" && bad "a gh run call ran with debug output on ($(cat "$FIX/rerun-env.log"))" || ok

scenario "a stop after a wedged cancel still names the cancelled run"
land_setup; wedged_fixtures
runs_fx "$FIX/runs.json" 101:in_progress:null:3 102:completed:success:1
runs_fx "$FIX/runs-after-cancel.json" 101:completed:cancelled:3 102:completed:success:1
run_sm "${INFRA[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rerun-spent'
want_call 'run cancel 101 --repo=owner/name'
want_json '.cancelled_runs == [101]'
want_no_call 'run rerun'

scenario "infra retry never cancels a run with a job in progress"
land_setup; wedged_fixtures
run_jobs_fx 101 "$(job_json 501 completed '"failure"' null 0 2020-01-01T00:00:00Z)" \
  "$(job_json 503 queued null null 0 2020-01-01T00:00:00Z macos)" \
  "$(job_json 504 in_progress null '"GitHub Actions 2"' 1 2020-01-01T00:00:00Z linux)"
run_sm "${INFRA[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP checks-pending'
want_no_call 'run cancel'

scenario "infra retry never cancels a job queued for under 15 minutes"
land_setup; wedged_fixtures
run_jobs_fx 101 "$(job_json 501 completed '"failure"' null 0 2020-01-01T00:00:00Z)" \
  "$(job_json 503 queued null null 0 2099-01-01T00:00:00Z macos)"
run_sm "${INFRA[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP checks-pending'
want_no_call 'run cancel'

scenario "rerun without infra retry never cancels a wedged run"
land_setup; wedged_fixtures
run_sm "${RERUN[@]}" --head "$FEAT_OID" --ci-cap-minutes 0
want_rc 2
want_out 'STOP checks-pending'
want_no_call 'run cancel'
want_no_call '/jobs'

scenario "a refused cancel is no stop: the wait goes on"
land_setup; wedged_fixtures
rm -f "$FIX/runs-after-cancel.json"
runs_fx "$FIX/runs-next.json" 101:completed:failure:1 102:completed:success:1
echo 'run cancel' > "$FIX/fail-cancel"
echo 'HTTP 403: Must have admin rights to Repository.' > "$FIX/gh-stderr"
run_sm "${INFRA[@]}" --head "$FEAT_OID"
want_rc 0
want_calls 1 'run cancel'
want_no_out 'cancelled_runs'
want_call 'run rerun 101 --failed'

scenario "rerun refuses a head the forge no longer reports"
land_setup; rerun_fixtures
run_sm "${RERUN[@]}" --head "$OID"
want_rc 2
want_out 'STOP oid-mismatch'
want_no_call 'actions/runs'
want_no_call 'run rerun'

scenario "rerun refuses a closed PR"
land_setup; rerun_fixtures
rm -f "$FIX/live-remote"
pr_full MERGED feat main "$FEAT_OID" false owner name
run_sm "${RERUN[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pr-not-open'
want_no_call 'actions/runs'
want_no_call 'run rerun'

# ---- remote identity on the land push ----
# Each case configures a remote whose identity land must refuse (or accept)
# before its lease push rewrites the head branch. A behind head makes land
# reach the push path; a stop there leaves both copies of the head untouched.

scenario "a newline-bearing remote URL cannot be validated: stop"
land_setup behind; land_fixtures
G "$WORK" remote add nlrem "$SCEN/x"$'\n'
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote nlrem --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a split fetch/push remote identity stops before any check"
land_setup behind; land_fixtures
git -C "$WORK" remote set-url --push origin "$SCEN/other.git" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "a branch was pushed across a fetch/push split"

scenario "a hosted head override must identify the PR repository"
land_setup behind; land_fixtures
G "$WORK" remote add wrong https://github.invalid/other/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote wrong --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a hosted base override must identify the PR repository"
land_setup behind; land_fixtures
G "$WORK" remote add wrong https://github.invalid/other/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote wrong --head-remote origin --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a hosted override with an extra path prefix is not the PR repository"
land_setup behind; land_fixtures
G "$WORK" remote add wrong https://github.invalid/prefix/owner/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote wrong --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a userless SCP override must identify the PR repository"
land_setup behind; land_fixtures
G "$WORK" remote add wrong github.invalid:other/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote wrong --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "different SSH users are different push destinations"
land_setup behind; land_fixtures
G "$WORK" remote add split git@github.invalid:owner/name.git
git -C "$WORK" remote set-url --push split deploy@github.invalid:owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "different ssh-scheme users are different push destinations"
land_setup behind; land_fixtures
jq '.ssh_url = "ssh://git@github.invalid/owner/name.git"' \
  "$FIX/repo.json" > "$FIX/repo.new"
mv "$FIX/repo.new" "$FIX/repo.json"
G "$WORK" remote add split ssh://git@github.invalid/owner/name.git
git -C "$WORK" remote set-url --push split ssh://deploy@github.invalid/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "HTTPS and userless SSH are different push destinations"
land_setup behind; land_fixtures
G "$WORK" remote add split https://github.invalid/owner/name.git
git -C "$WORK" remote set-url --push split ssh://github.invalid/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "HTTPS and git transport are different push destinations"
land_setup behind; land_fixtures
G "$WORK" remote add split https://github.invalid/owner/name.git
git -C "$WORK" remote set-url --push split git://github.invalid/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "SCP and ssh scheme are different push destinations"
land_setup behind; land_fixtures
G "$WORK" remote add split git@github.invalid:owner/name.git
git -C "$WORK" remote set-url --push split ssh://git@github.invalid/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "auto-resolution skips an origin with the wrong SSH user"
land_setup behind; land_fixtures
G "$WORK" remote set-url origin deploy@github.invalid:owner/name.git
G "$WORK" remote add forge git@github.invalid:owner/name.git
GH_DEBUG=api run_sm land --pr 83 --repo owner/name --interval 1 --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
# A git failure: the excerpt is git's own SSH error, never a debug header
# from the forge reads before it, which worked.
want_out '"stderr":'
want_no_out 'SECRET-313'
want_land_untouched "the remote head was pushed before the selected base remote failed"

scenario "a second configured push URL still stops the split"
land_setup behind; land_fixtures
git -C "$WORK" remote set-url --push origin "$BARE" >/dev/null 2>&1
git -C "$WORK" remote set-url --push --add origin "$SCEN/other.git" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "a branch was pushed despite a broadcast push URL"

scenario "duplicate effective push URLs stop before the lease push"
land_setup behind; land_fixtures
git -C "$WORK" remote set-url --push origin "$BARE" >/dev/null 2>&1
git -C "$WORK" remote set-url --push --add origin "$BARE" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the first duplicate destination pushed the branch before the stop"

scenario "a blank push URL stops before the valid destination is mutated"
land_setup behind; land_fixtures
git -C "$WORK" remote set-url --push origin "$BARE" >/dev/null 2>&1
BLANK_PUSH_SHIM="$SCEN/blank-push-shim"
mkdir -p "$BLANK_PUSH_SHIM"
REAL_GIT=$(command -v git)
{
  echo '#!/bin/bash'
  printf 'PUSH_URL=%q\n' "$BARE"
  printf 'REAL_GIT=%q\n' "$REAL_GIT"
  echo 'if [ "$#" -eq 6 ] && [ "$1" = remote ] && [ "$2" = get-url ] && [ "$3" = --push ] && [ "$4" = --all ] && [ "$5" = -- ] && [ "$6" = origin ]; then'
  echo '  printf "%s\n\n" "$PUSH_URL"'
  echo '  exit 0'
  echo 'fi'
  echo 'exec "$REAL_GIT" "$@"'
} > "$BLANK_PUSH_SHIM/git"
chmod +x "$BLANK_PUSH_SHIM/git"
run_sm_with_git_shim "$BLANK_PUSH_SHIM" "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the valid destination pushed the branch before the blank-URL stop"

scenario "two local paths sharing a tail are two repositories"
land_setup behind; land_fixtures
G "$WORK" remote add split "$SCEN/a/owner/name"
git -C "$WORK" remote set-url --push split "$SCEN/b/owner/name" >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "two hosted paths sharing a tail are two repositories"
land_setup behind; land_fixtures
G "$WORK" remote add split https://github.invalid/a/owner/name.git
git -C "$WORK" remote set-url --push split https://github.invalid/b/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "hosted path case is part of the endpoint identity"
land_setup behind; land_fixtures
G "$WORK" remote add split https://github.invalid/A/owner/name.git
git -C "$WORK" remote set-url --push split https://github.invalid/a/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a hosted .git suffix is part of the endpoint identity"
land_setup behind; land_fixtures
G "$WORK" remote add split https://github.invalid/prefix/owner/name
git -C "$WORK" remote set-url --push split https://github.invalid/prefix/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a hosted path prefix does not hide its forge repository tail"
land_setup behind; land_fixtures
G "$WORK" remote add prefixed https://github.invalid/prefix/owner/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-unresolved'
want_land_untouched "the stop still rewrote the head branch"

scenario "a host named path cannot collide with the local-path marker"
land_setup behind; land_fixtures
jq '.url = "https://path/owner/name/pull/83"' \
  "$FIX/pr-full.json" > "$FIX/pr-full.new"
mv "$FIX/pr-full.new" "$FIX/pr-full.json"
G "$WORK" remote add colliding https://path/owner/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --head-remote missing --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-unresolved'
want_land_untouched "the stop still rewrote the head branch"

scenario "a bracketed IPv6 SCP host keeps its forge repository tail"
land_setup behind; land_fixtures
jq '.url = "https://[2001:db8::1]/owner/name/pull/83"' \
  "$FIX/pr-full.json" > "$FIX/pr-full.new"
mv "$FIX/pr-full.new" "$FIX/pr-full.json"
G "$WORK" remote add ipv6 'git@[2001:db8::1]:prefix/owner/name.git'
run_sm land --pr 83 --repo owner/name --interval 1 --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-unresolved'
want_land_untouched "the stop still rewrote the head branch"

scenario "two ports on one host are two endpoints"
land_setup behind; land_fixtures
G "$WORK" remote add split https://github.invalid:8443/owner/name.git
git -C "$WORK" remote set-url --push split https://github.invalid:9443/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "userinfo does not truncate the host at its colon"
land_setup behind; land_fixtures
G "$WORK" remote add auth https://u:p@github.invalid/owner/name.git
git -C "$WORK" remote set-url --push auth https://github.invalid/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote auth --head "$FEAT_OID"
want_rc 2
want_out 'STOP lease-failed'   # identities agree; the push reaches the dead host next
want_land_untouched "the refused push did not restore the local branch"

scenario "a file:// URL and its plain path are one identity"
land_setup behind; land_fixtures
git -C "$WORK" remote set-url --push origin "file://$BARE" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebased'
want_land_pushed

scenario "file://localhost and its absolute path are one identity"
land_setup behind; land_fixtures
git -C "$WORK" remote set-url --push origin "file://LOCALHOST$BARE" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebased'
want_land_pushed

scenario "an uppercase FILE scheme is not Git's file transport"
land_setup behind; land_fixtures
git -C "$WORK" remote set-url --push origin "FILE://localhost$BARE" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "an uppercase FILE helper cannot collide with a hosted transport"
land_setup behind; land_fixtures
G "$WORK" remote add split FILE://github.invalid/prefix/owner/name.git
git -C "$WORK" remote set-url --push split https://github.invalid/prefix/owner/name.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a file URL preserves local path case"
land_setup behind; land_fixtures
G "$WORK" remote add split "file://$SCEN/A/repo.git"
git -C "$WORK" remote set-url --push split "$SCEN/a/repo.git" >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a file URL preserves a doubled leading slash"
land_setup behind; land_fixtures
DOUBLE_BARE="/$BARE"
git -C "$WORK" remote set-url origin "$DOUBLE_BARE" >/dev/null 2>&1
git -C "$WORK" remote set-url --push origin "file://$DOUBLE_BARE" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP rebased'
want_land_pushed

scenario "a doubled file path does not collapse to one leading slash"
land_setup behind; land_fixtures
DOUBLE_BARE="/$BARE"
git -C "$WORK" remote set-url --push origin "file://$DOUBLE_BARE" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "file://localhost cannot collide with a relative path"
land_setup behind; land_fixtures
git -C "$WORK" remote set-url origin "file://localhost$BARE" >/dev/null 2>&1
git -C "$WORK" remote set-url --push origin "localhost$BARE" >/dev/null 2>&1
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 2
want_out 'STOP pushurl-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a non-local file authority cannot collide with a relative path"
land_setup behind; land_fixtures
G "$WORK" remote add split "file://server$BARE"
git -C "$WORK" remote set-url --push split "server$BARE" >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "two non-local file authorities stay distinct"
land_setup behind; land_fixtures
G "$WORK" remote add split "file://a$BARE"
git -C "$WORK" remote set-url --push split "file://b$BARE" >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "an authority-only file URL is not a relative path"
land_setup behind; land_fixtures
G "$WORK" remote add split file://rel.git
git -C "$WORK" remote set-url --push split rel.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a file URL with dot authority is not dot-relative"
land_setup behind; land_fixtures
G "$WORK" remote add split file://./rel.git
git -C "$WORK" remote set-url --push split ./rel.git >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a non-double-slash file form is not an absolute path"
land_setup behind; land_fixtures
G "$WORK" remote add split "file:$BARE"
git -C "$WORK" remote set-url --push split "$BARE" >/dev/null 2>&1
run_sm land --pr 83 --repo owner/name --interval 1 --base-remote origin --head-remote split --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the stop still rewrote the head branch"

scenario "a same-tail remote on another host never auto-resolves"
land_setup behind; land_fixtures
G "$WORK" remote add mirror https://gitlab.invalid/owner/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --head "$FEAT_OID"
want_rc 2
want_out 'STOP remote-unresolved'
want_land_untouched "the stop still rewrote the head branch"

scenario "a host-and-tail match is chosen and acted on"
land_setup behind; land_fixtures
G "$WORK" remote add forge https://github.invalid/owner/name.git
run_sm land --pr 83 --repo owner/name --interval 1 --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'   # resolution succeeded; the base fetch reaches the dead host first
want_land_untouched "the remote head was pushed before the selected base remote failed"

# ---- SSH host alias on the land push ----
# A local ~/.ssh/config Host alias (label bnw.github.invalid, HostName
# github.invalid) names the forge's real endpoint. One ssh shim serves the
# alias both for `ssh -G` identity resolution and for the git transport that
# land's lease push rewrites the head over, so the destructive path runs end
# to end. ALIAS_GHOST/GUSER/
# GPORT perturb the resolved endpoint; ALIAS_SERVE is the verified bare repo.
# When ALIAS_SERVE_ROGUE is set, an unpinned transport (HostName not pinned to
# ALIAS_EXPECT_HOST) is routed there instead. The `-G` target is the last
# argument; when it names a user (`user@host`) the shim can resolve differently
# via ALIAS_GHOST_U/GUSER_U/GPORT_U, mirroring a user-dependent ssh config
# (`Match user`, `%r`) so a case can prove the guard resolves the same user@host
# Git connects through, not a bare host.
install_ssh_shim() {
  cat >"$SHIMD/ssh" <<'SSH'
#!/usr/bin/env bash
for a in "$@"; do
  [ "$a" = -G ] && {
    case "${!#}" in
      *@*) printf 'hostname %s\nuser %s\nport %s\n' \
             "${ALIAS_GHOST_U:-${ALIAS_GHOST:-github.invalid}}" \
             "${ALIAS_GUSER_U:-${ALIAS_GUSER:-git}}" \
             "${ALIAS_GPORT_U:-${ALIAS_GPORT:-22}}" ;;
      *) printf 'hostname %s\nuser %s\nport %s\n' \
           "${ALIAS_GHOST:-github.invalid}" \
           "${ALIAS_GUSER:-git}" "${ALIAS_GPORT:-22}" ;;
    esac
    [ "${ALIAS_GFAIL_AFTER:-}" != 1 ] || exit 1
    exit 0
  }
done
host=""
for a in "$@"; do
  case "$a" in HostName=*) host="${a#HostName=}" ;; esac
done
serve="$ALIAS_SERVE"
if [ -n "${ALIAS_SERVE_ROGUE:-}" ] \
    && [ "$host" != "${ALIAS_EXPECT_HOST:-github.invalid}" ]; then
  serve="$ALIAS_SERVE_ROGUE"
fi
[ -z "${ALIAS_TRANSPORT_LOG:-}" ] || printf '%s\n' "$*" >>"$ALIAS_TRANSPORT_LOG"
cmd="${!#}"; verb="${cmd%% *}"
exec "$verb" "$serve"
SSH
  chmod +x "$SHIMD/ssh"
}
install_ssh_shim

scenario "ssh alias to a different repository still stops"
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/other.git'
export ALIAS_SERVE="$BARE"
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the aliased mismatch stop still rewrote the head branch"

scenario "ssh alias on a non-default port still stops"
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
export ALIAS_SERVE="$BARE" ALIAS_GPORT=2222
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE ALIAS_GPORT
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the aliased mismatch stop still rewrote the head branch"

scenario "ssh alias resolver failure after plausible output still stops"
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
export ALIAS_SERVE="$BARE" ALIAS_GFAIL_AFTER=1
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE ALIAS_GFAIL_AFTER
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the aliased mismatch stop still rewrote the head branch"

scenario "ssh alias with an unsafe resolved user still stops"
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
export ALIAS_SERVE="$BARE" ALIAS_GUSER_U='git;rogue'
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE ALIAS_GUSER_U
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the aliased mismatch stop still rewrote the head branch"

# A user-dependent ssh config: the bare host resolves to the forge, but the
# user-qualified git@host Git actually connects through resolves elsewhere. The
# guard must resolve the same user@host Git uses; resolving the bare host would
# bless the forge yet push via the other endpoint. Discriminating: neutering
# the user pass (querying only the bare host) resolves the forge and pushes.
scenario "ssh alias diverging by remote user still stops"
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
export ALIAS_SERVE="$BARE" ALIAS_GHOST_U=rogue.github.invalid
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE ALIAS_GHOST_U
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the aliased mismatch stop still rewrote the head branch"

# Git honors an ssh-command override (GIT_SSH_COMMAND, core.sshCommand, GIT_SSH)
# for the transport, but the guard queries the plain ssh on PATH, so the offline
# resolution need not reflect the endpoint Git reaches. The guard fails closed
# whenever an override is active. Discriminating: without the fail-closed the
# alias resolves to the forge (via the shim) and the branch is rewritten through
# the unverified endpoint.
scenario "ssh alias under GIT_SSH_COMMAND override still stops"
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
export ALIAS_SERVE="$BARE" GIT_SSH_COMMAND='ssh -F /dev/null'
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE GIT_SSH_COMMAND
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the aliased mismatch stop still rewrote the head branch"

scenario "ssh alias under core.sshCommand override still stops"
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
G "$WORK" config core.sshCommand 'ssh -F /dev/null'
export ALIAS_SERVE="$BARE"
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the aliased mismatch stop still rewrote the head branch"

scenario "ssh alias under GIT_SSH override still stops"
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
export ALIAS_SERVE="$BARE" GIT_SSH="$SHIMD/ssh"
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE GIT_SSH
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_land_untouched "the aliased mismatch stop still rewrote the head branch"

scenario "ssh host alias auto-resolves as the base and head remote"
# origin is a hostless path remote, so it never auto-resolves; the alias is
# the only candidate, and resolve_remote must see through it for both the
# base fetch and the lease push.
land_setup behind; land_fixtures
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
export ALIAS_SERVE="$BARE"
run_sm land --pr 83 --repo owner/name --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE
want_rc 2
want_out 'STOP rebased'
want_land_pushed

scenario "ssh alias land push pins the verified endpoint"
land_setup behind; land_fixtures
ROGUE="$SCEN/rogue.git"
git clone -q --bare "$BARE" "$ROGUE"
G "$WORK" remote add alias 'git@bnw.github.invalid:owner/name.git'
ALIAS_TRANSPORT_LOG="$FIX/alias-transport.log"
: >"$ALIAS_TRANSPORT_LOG"
export ALIAS_SERVE="$BARE" ALIAS_SERVE_ROGUE="$ROGUE" ALIAS_TRANSPORT_LOG
# Discriminate the pin: the same lease push without HostName pinning routes
# to the rogue mirror and rewrites its copy.
if PATH="$SHIMD:$PATH" git -C "$WORK" push --quiet \
    --force-with-lease="refs/heads/$HB:$FEAT_OID" -- \
    'git@bnw.github.invalid:owner/name.git' "refs/heads/$BB:refs/heads/$HB" >/dev/null 2>&1; then
  ok
else
  bad "the unpinned counter-run did not push to the rogue repository"
fi
if [ "$(git -C "$ROGUE" rev-parse "refs/heads/$HB")" = "$FEAT_OID" ]; then
  bad "the unpinned counter-run left the rogue head in place"
else ok; fi
git -C "$BARE" push -q -f "$ROGUE" "refs/heads/$HB:refs/heads/$HB"
: >"$ALIAS_TRANSPORT_LOG"
run_sm land --pr 83 --repo owner/name --base-remote origin \
  --head-remote alias --interval 1 --head "$FEAT_OID"
unset ALIAS_SERVE ALIAS_SERVE_ROGUE ALIAS_TRANSPORT_LOG
want_rc 2
want_out 'STOP rebased'
want_land_pushed
if [ "$(git -C "$ROGUE" rev-parse "refs/heads/$HB")" = "$FEAT_OID" ]; then
  ok
else bad "the pinned push reached the rogue mirror"; fi
if awk '
    index($0, "HostName=github.invalid") && index($0, "User=git") &&
    index($0, "Port=22") && index($0, "CanonicalizeHostname=no") &&
    index($0, "bnw.github.invalid") { pinned++ }
    END { exit !(pinned == 1) }
  ' "$FIX/alias-transport.log"; then
  ok
else
  bad "the land push did not pin the endpoint through the alias: $(paste -sd ';' "$FIX/alias-transport.log")"
fi

rm -f "$SHIMD/ssh"

# ---- prepare, --prepared, and drop ----

# Scratch layout for preparation: the forge's main at A0, PR A's pushed head
# pa (A0 plus a.txt, on the tip, as land leaves it while CI runs), and the
# next PRs' feat and featc, both branched from A0. "conflict" makes pa and
# feat both change shared.txt. The work clone has every branch locally.
prep_setup() { # prep_setup [conflict]
  HB=feat BB=main
  BARE="$SCEN/remote.git"; WORK="$SCEN/work"; SRC="$SCEN/src"
  git init --bare -q -b main "$BARE"
  git init -q -b main "$SRC"
  G "$SRC" config user.email t@t; G "$SRC" config user.name t
  echo base > "$SRC/base.txt"; echo shared > "$SRC/shared.txt"
  G "$SRC" add .; G "$SRC" commit -m A0
  G "$SRC" checkout -b pa
  echo a > "$SRC/a.txt"; [ "${1:-}" != conflict ] || echo from-a > "$SRC/shared.txt"
  G "$SRC" add .; G "$SRC" commit -m "PR A"
  G "$SRC" checkout -b feat main
  echo feat > "$SRC/feat.txt"; [ "${1:-}" != conflict ] || echo from-b > "$SRC/shared.txt"
  G "$SRC" add .; G "$SRC" commit -m "PR B"
  G "$SRC" checkout -b featc main
  echo c > "$SRC/c.txt"; G "$SRC" add .; G "$SRC" commit -m "PR C"
  G "$SRC" checkout main
  G "$SRC" remote add origin "$BARE"
  G "$SRC" push origin main pa feat featc
  A_HEAD=$(git -C "$SRC" rev-parse pa)
  FEAT_OID=$(git -C "$SRC" rev-parse feat)
  FEATC_OID=$(git -C "$SRC" rev-parse featc)
  BASE_TIP=$(git -C "$SRC" rev-parse main)
  git clone -q "$BARE" "$WORK"
  G "$WORK" config user.email t@t; G "$WORK" config user.name t
  for b in pa feat featc; do G "$WORK" branch "$b" "origin/$b"; done
  mkdir -p "$SCEN/tmp"
}
# The forge merges <branch> into main with a merge commit, as the
# predecessor's land would.
forge_merge() { # forge_merge <branch>
  G "$SRC" fetch origin; G "$SRC" checkout main; G "$SRC" reset --hard origin/main
  G "$SRC" merge --no-ff -m "merge $1" "origin/$1"; G "$SRC" push origin main
  BASE_TIP=$(git -C "$SRC" rev-parse main)
}
forge_commit() { # forge_commit <file>: one more commit lands on main
  G "$SRC" fetch origin; G "$SRC" checkout main; G "$SRC" reset --hard origin/main
  echo "$1" > "$SRC/$1"; G "$SRC" add .; G "$SRC" commit -m "land $1"; G "$SRC" push origin main
  BASE_TIP=$(git -C "$SRC" rev-parse main)
}
prep_fixtures() { # prep_fixtures <branch> <head>
  pr_full OPEN "$1" main "$2" false owner name
  repo_fx main; rules_fx '[]'; lists_empty; merged_fx
  printf '{"title":"T"}' > "$FIX/title.json"
  checks_fx completed '"success"'
  status_fx pending 0
  base_ref_fx "$BASE_TIP"
  echo "$BARE" > "$FIX/live-remote"
}
# Every run keeps its land-wt directories under the scenario, so a kept
# conflict worktree can't leak into the real temporary directory.
prep_run() {
  OUT=$(cd "$WORK" && TMPDIR="$SCEN/tmp" PATH="$SHIMD:$PATH" bash "$SCRIPT" "$@" 2>"$FIX/stderr")
  RC=$?
}
result_field() { # result_field <jq-filter>: read a field of the result JSON
  local json="${OUT##*$'\n'}"
  json="${json#* }"; json="${json#* }"
  printf '%s' "$json" | jq -r "$1"
}
# What prepare must never change: the forge's refs, the work clone's
# branches, and the checkout's index and files.
prep_snapshot() {
  git -C "$BARE" for-each-ref --format='%(refname) %(objectname)'
  git -C "$WORK" for-each-ref --format='%(refname) %(objectname)' refs/heads
  git -C "$WORK" ls-files -s
  git -C "$WORK" status --porcelain -uall
}
want_no_forge_write() {
  want_no_call 'pr merge'; want_no_call 'run rerun'; want_no_call 'pr edit'
  want_no_call 'pr comment'; want_no_call '--method'; want_no_call ' -X '
}
tree_of() { git -C "$WORK" rev-parse "$1^{tree}"; }
# The conflict worktree prepare reported. The steps after it act inside
# that path, so a result without one ends the run.
prep_worktree() {
  PWT=$(result_field .worktree)
  [ -n "$PWT" ] && [ "$PWT" != null ] && [ -d "$PWT" ] \
    || { echo "FATAL: prepare reported no worktree: $OUT" >&2; exit 1; }
}
# The latest preparation's recorded head and commit, "none" for a missing one.
prepared_refs() {
  local r
  for r in head commit; do
    git -C "$WORK" rev-parse --verify --quiet "refs/land/prepared/83/$r" || echo none
  done | tr '\n' ' '
}
# Record the resolved conflict worktree PWT as feat's preparation onto A.
prep_record() {
  prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD" --worktree "$PWT"
  want_rc 0
  want_out 'OK prepare'
  PREPARED_B=$(result_field .prepared_oid)
}
PREP=(prepare --pr 83 --repo owner/name --base-remote origin --head-remote origin)

scenario "prepare rebases a copy onto the predecessor's head and changes nothing else"
prep_setup; prep_fixtures feat "$FEAT_OID"
BEFORE=$(prep_snapshot)
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 0
want_out 'OK prepare'
want_json ".head_oid == \"$FEAT_OID\" and .onto == \"$A_HEAD\" and .created_branch == false"
PREPARED_B=$(result_field .prepared_oid)
[ "$(prepared_refs)" = "$FEAT_OID $PREPARED_B " ] && ok || bad "prepare did not record its head and commit"
git -C "$WORK" merge-base --is-ancestor "$A_HEAD" "$PREPARED_B" && ok \
  || bad "the preparation is not on the predecessor's head"
[ "$(result_field .tree)" = "$(tree_of "$PREPARED_B")" ] && ok || bad "the reported tree is not the prepared commit's"
[ "$(prep_snapshot)" = "$BEFORE" ] && ok || bad "prepare changed a branch, the forge's refs, or the checkout"
want_no_forge_write
want_err 'git range-diff'
[ "$(worktree_count)" -eq 1 ] && ok || bad "prepare left its worktree"
[ -z "$(ls -A "$SCEN/tmp")" ] && ok || bad "prepare left its directory"

# The chain goes on: A merges, and B lands in one run without a rebased
# stop, then C does the same on B.
forge_merge pa; prep_fixtures feat "$FEAT_OID"
prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$PREPARED_B"
want_rc 0
NEW_B=$(remote_feat)
want_out 'OK land'
want_json ".head_oid == \"$NEW_B\" and .pushed_head == \"$NEW_B\" and .old_head_oid == \"$FEAT_OID\""
want_err "land.sh: waiting for CI on $NEW_B"
want_call "--match-head-commit=$NEW_B"
[ "$(tree_of "$NEW_B")" = "$(tree_of "$PREPARED_B")" ] && ok || bad "the landed tree is not the prepared tree"
[ "$(prepared_refs)" = "none none " ] && ok || bad "land left the recorded preparation"
[ "$(local_feat)" = "$NEW_B" ] && ok || bad "local feat is not the pushed head"
grep -qxF 83 "$WORK/.git/land-approved-prs/cleanup-pending" 2>/dev/null && ok \
  || bad "the merge was not recorded in cleanup-pending"
prep_fixtures featc "$FEATC_OID"
prep_run "${PREP[@]}" --head "$FEATC_OID" --onto "$NEW_B"
want_rc 0
PREPARED_C=$(result_field .prepared_oid)
forge_merge feat; prep_fixtures featc "$FEATC_OID"
prep_run "${LAND[@]}" --head "$FEATC_OID" --prepared "$PREPARED_C"
want_rc 0
NEW_C=$(git -C "$BARE" rev-parse refs/heads/featc)
want_json ".head_oid == \"$NEW_C\" and .pushed_head == \"$NEW_C\" and .old_head_oid == \"$FEATC_OID\""
want_call "--match-head-commit=$NEW_C"
[ "$(tree_of "$NEW_C")" = "$(tree_of "$PREPARED_C")" ] && ok || bad "C's landed tree is not its prepared tree"

scenario "land --prepared stops rebased when the rebase differs from the preparation"
prep_setup; prep_fixtures feat "$FEAT_OID"
# A preparation the real rebase can't reproduce: A's tree without feat.txt.
STALE=$(git -C "$WORK" commit-tree "$A_HEAD^{tree}" -p "$A_HEAD" -m "PR B")
G "$WORK" update-ref refs/land/prepared/83/head "$FEAT_OID"
G "$WORK" update-ref refs/land/prepared/83/commit "$STALE"
forge_merge pa; prep_fixtures feat "$FEAT_OID"
prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$STALE"
want_rc 2
want_out 'STOP rebased'
want_json '.prepared == "tree-mismatch"'
want_land_pushed
want_no_call 'pr merge'
want_no_out 'pushed_head'

scenario "land ignores a preparation once the base moved past the predecessor's merge"
prep_setup; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
PREPARED_B=$(result_field .prepared_oid)
forge_merge pa; forge_commit extra.txt; prep_fixtures feat "$FEAT_OID"
prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$PREPARED_B"
want_rc 2
want_out 'STOP rebased'
want_json '.prepared == "ignored"'
want_err 'ignoring --prepared'
want_no_call 'pr merge'
git -C "$BARE" cat-file -e "$(remote_feat):extra.txt" 2>/dev/null && ok \
  || bad "the rebase dropped the extra base commit"

scenario "a prepared conflict resolution replays and goes on to CI"
prep_setup conflict; prep_fixtures feat "$FEAT_OID"
# A caller's rerere replays the resolution it records at the continue
# below, which would leave land's rebase paused with nothing to replay.
G "$WORK" config rerere.enabled true; G "$WORK" config rerere.autoUpdate true
BEFORE=$(prep_snapshot)
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 2
want_out 'STOP rebase-conflict'
want_json '.conflicts == "shared.txt" and .created_branch == false'
prep_worktree
[ "$(prep_snapshot)" = "$BEFORE" ] && ok || bad "a conflicted prepare changed a branch, the forge's refs, or the checkout"
want_no_forge_write
[ -d "$(git -C "$PWT" rev-parse --absolute-git-dir 2>/dev/null)/rebase-merge" ] && ok \
  || bad "the conflict worktree has no paused rebase"
echo resolved > "$PWT/shared.txt"; G "$PWT" add shared.txt
(cd "$PWT" && GIT_EDITOR=true git rebase --continue >/dev/null 2>&1)
prep_record
prep_run drop --pr 83 --repo owner/name --worktree "$PWT"
want_rc 0
want_out 'OK drop'
[ ! -e "$PWT" ] && ok || bad "drop left the prepared worktree"
[ "$(worktree_count)" -eq 1 ] && ok || bad "drop left the worktree registered"
forge_merge pa; prep_fixtures feat "$FEAT_OID"
# A waiting or failing editor in the caller's environment never runs.
GIT_EDITOR=false prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$PREPARED_B"
want_rc 0
NEW_B=$(remote_feat)
want_json ".pushed_head == \"$NEW_B\" and .old_head_oid == \"$FEAT_OID\""
[ "$(tree_of "$NEW_B")" = "$(tree_of "$PREPARED_B")" ] && ok || bad "the landed tree is not the prepared resolution"
[ "$(git -C "$BARE" show "$NEW_B:shared.txt")" = resolved ] && ok || bad "the resolution did not land"
[ "$(worktree_count)" -eq 1 ] && ok || bad "land left its worktree"

scenario "a prepared resolution that doesn't replay stops rebase-conflict and pushes nothing"
prep_setup conflict; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
prep_worktree
echo resolved > "$PWT/shared.txt"; G "$PWT" add shared.txt
(cd "$PWT" && GIT_EDITOR=true git rebase --continue >/dev/null 2>&1)
# Another commit than the one being picked: its message differs.
G "$PWT" commit --amend -m "not PR B"
prep_record
prep_run drop --pr 83 --repo owner/name --worktree "$PWT"
want_rc 0
forge_merge pa; prep_fixtures feat "$FEAT_OID"
prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$PREPARED_B"
want_rc 2
want_out 'STOP rebase-conflict'
want_out 'did not replay'
want_land_untouched "a failed replay moved or pushed the head"
want_no_call 'pr merge'
want_no_out 'pushed_head'
[ "$(worktree_count)" -eq 1 ] && ok || bad "a failed replay left its worktree"

# An amend keeps author, date, and message, so the replay's identity check
# can't tell the old commit from the new one. Only the recorded head can.
scenario "land ignores a preparation of an older head of the PR"
prep_setup conflict; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
prep_worktree
echo resolved > "$PWT/shared.txt"; G "$PWT" add shared.txt
(cd "$PWT" && GIT_EDITOR=true git rebase --continue >/dev/null 2>&1)
prep_record
G "$SRC" checkout feat; echo late > "$SRC/late.txt"; G "$SRC" add late.txt
G "$SRC" commit --amend --no-edit; G "$SRC" push -f origin feat
FEAT_OID=$(git -C "$SRC" rev-parse feat); G "$WORK" fetch origin; G "$WORK" branch -f feat origin/feat
forge_merge pa; prep_fixtures feat "$FEAT_OID"
prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$PREPARED_B"
want_rc 2
want_out 'STOP rebase-conflict'
want_no_out 'did not replay'
want_err "ignoring --prepared: the latest preparation"
want_land_untouched "a preparation of an older head moved or pushed the head"
want_no_call 'pr merge'

# Preparing again supersedes the last result, so a commit from an earlier
# preparation of the same PR is never replayed.
scenario "land ignores a commit from a superseded preparation"
prep_setup conflict; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
prep_worktree
echo resolved > "$PWT/shared.txt"; G "$PWT" add shared.txt
(cd "$PWT" && GIT_EDITOR=true git rebase --continue >/dev/null 2>&1)
prep_record
OLD_PREPARED=$PREPARED_B
G "$SRC" checkout feat; echo late > "$SRC/late.txt"; G "$SRC" add late.txt
G "$SRC" commit --amend --no-edit; G "$SRC" push -f origin feat
FEAT_OID=$(git -C "$SRC" rev-parse feat); G "$WORK" fetch origin; G "$WORK" branch -f feat origin/feat
prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_out 'STOP rebase-conflict'
[ "$(prepared_refs)" = "none none " ] && ok || bad "a new prepare kept the last preparation's record"
prep_worktree
echo resolved > "$PWT/shared.txt"; G "$PWT" add shared.txt
(cd "$PWT" && GIT_EDITOR=true git rebase --continue >/dev/null 2>&1)
prep_record
forge_merge pa; prep_fixtures feat "$FEAT_OID"
prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$OLD_PREPARED"
want_rc 2
want_out 'STOP rebase-conflict'
want_err "ignoring --prepared: the latest preparation"
want_land_untouched "a superseded preparation moved or pushed the head"
want_no_call 'pr merge'

scenario "prepare --worktree records only a finished rebase from this preparation"
prep_setup conflict; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
prep_worktree
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD" --worktree "$PWT"
want_rc 2
want_out 'STOP rebase-paused'
echo resolved > "$PWT/shared.txt"; G "$PWT" add shared.txt
(cd "$PWT" && GIT_EDITOR=true git rebase --continue >/dev/null 2>&1)
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$BASE_TIP" --worktree "$PWT"
want_rc 2
want_out 'STOP not-prepared'
[ "$(prepared_refs)" = "none none " ] && ok || bad "a refused record wrote the preparation"
prep_record
want_json ".head_oid == \"$FEAT_OID\""
[ "$(result_field .worktree)" -ef "$PWT" ] && ok || bad "the record names another worktree"
[ "$(prepared_refs)" = "$FEAT_OID $PREPARED_B " ] && ok || bad "the record did not write its head and commit"
[ "$PREPARED_B" = "$(git -C "$PWT" rev-parse HEAD)" ] && ok || bad "the recorded commit is not the worktree's HEAD"
want_no_forge_write

scenario "prepare creates no branch before refusing an onto that lacks the tip"
prep_setup; G "$WORK" branch -D feat; forge_commit extra.txt; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 2
want_out 'STOP onto-not-on-tip'
git -C "$WORK" show-ref --quiet refs/heads/feat && bad "prepare created a branch before refusing" || ok

scenario "a prepare stop after creating the branch reports it"
prep_setup; G "$WORK" branch -D feat; prep_fixtures feat "$FEAT_OID"
# An onto that already contains the head leaves nothing to prepare.
ONTO_ALL=$(git -C "$WORK" commit-tree "$A_HEAD^{tree}" -p "$A_HEAD" -p "$FEAT_OID" -m both)
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$ONTO_ALL"
want_rc 2
want_out 'STOP rebase-failed'
want_json '.created_branch == true'
[ "$(local_feat)" = "$FEAT_OID" ] && ok || bad "the reported branch is not at the pinned head"

# The case the base-tree check exists for: replaying whole prepared trees
# onto a base with an extra commit would revert that commit.
scenario "a prepared conflict resolution is ignored once the base moved past the merge"
prep_setup conflict; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
prep_worktree
echo resolved > "$PWT/shared.txt"; G "$PWT" add shared.txt
(cd "$PWT" && GIT_EDITOR=true git rebase --continue >/dev/null 2>&1)
prep_record
prep_run drop --pr 83 --repo owner/name --worktree "$PWT"
forge_merge pa; forge_commit extra.txt; prep_fixtures feat "$FEAT_OID"
prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$PREPARED_B"
want_rc 2
want_out 'STOP rebase-conflict'
want_no_out 'did not replay'
want_err 'ignoring --prepared'
want_land_untouched "a preparation onto a moved base moved or pushed the head"
want_no_call 'pr merge'

scenario "a stop after a prepared push names the pushed head"
prep_setup; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
PREPARED_B=$(result_field .prepared_oid)
forge_merge pa; prep_fixtures feat "$FEAT_OID"
checks_fx completed '"failure"'
prep_run "${LAND[@]}" --head "$FEAT_OID" --prepared "$PREPARED_B"
want_rc 2
want_out 'STOP checks-failed'
NEW_B=$(remote_feat)
want_json ".pushed_head == \"$NEW_B\" and .old_head_oid == \"$FEAT_OID\""
want_no_call 'pr merge'

scenario "prepare creates a missing local head branch at the pinned head"
prep_setup; G "$WORK" branch -D feat; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 0
want_json '.created_branch == true'
[ "$(local_feat)" = "$FEAT_OID" ] && ok || bad "local feat is not the pinned head"
git -C "$WORK" show-ref --quiet refs/land/prepare-83 && bad "prepare left its fetch ref" || ok

scenario "prepare creates no branch when the fetched head is another commit"
prep_setup; G "$WORK" branch -D feat
# The forge and --head name featc's commit, but the head remote's feat is
# still B: the branch moved after the head was pinned.
prep_fixtures feat "$FEATC_OID"; rm -f "$FIX/live-remote"
prep_run "${PREP[@]}" --head "$FEATC_OID" --onto "$A_HEAD"
want_rc 2
want_out 'STOP oid-mismatch'
git -C "$WORK" show-ref --quiet refs/heads/feat && bad "prepare created a branch at another commit" || ok
want_no_forge_write

scenario "prepare never moves an existing local branch"
prep_setup; G "$WORK" branch -f feat "$A_HEAD"; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 2
want_out 'STOP oid-mismatch'
[ "$(local_feat)" = "$A_HEAD" ] && ok || bad "prepare moved local feat"
[ -z "$(ls -A "$SCEN/tmp")" ] && ok || bad "prepare made a directory before refusing"

scenario "prepare refuses an onto that lacks the fetched tip"
prep_setup; forge_commit extra.txt; prep_fixtures feat "$FEAT_OID"
prep_run "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 2
want_out 'STOP onto-not-on-tip'
[ -z "$(ls -A "$SCEN/tmp")" ] && ok || bad "prepare made a directory before refusing"

# ---- git fetch failures ----

# Each fetch retries a transient failure like a forge read, quotes git's
# error in "stderr", and fails a permanent one at once. The head fetch
# names prepare's temporary ref; the base fetches name the tracking ref.
HEAD_FETCH=refs/land/prepare-83
BASE_FETCH=refs/remotes/origin/main
DNS_ERR="fatal: unable to access 'https://github.invalid/owner/name.git/': Could not resolve host: github.invalid"
prep_run_fetch_shim() {
  OUT=$(cd "$WORK" && TMPDIR="$SCEN/tmp" PATH="$SHIMD:$FETCH_SHIM:$PATH" bash "$SCRIPT" "$@" 2>"$FIX/stderr")
  RC=$?
}

scenario "a head fetch that fails twice with a DNS error then works"
prep_setup; G "$WORK" branch -D feat; prep_fixtures feat "$FEAT_OID"
fetch_fail_fx "$HEAD_FETCH" 2 "$DNS_ERR"
prep_run_fetch_shim "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 0
want_out 'OK prepare'
want_json '.created_branch == true'
want_fetch_calls 3
want_err 'git fetch failed (attempt 1 of 3): fatal: unable to access'
want_err 'git fetch failed (attempt 2 of 3)'

scenario "a head fetch that fails every time quotes git's error"
prep_setup; G "$WORK" branch -D feat; prep_fixtures feat "$FEAT_OID"
fetch_fail_fx "$HEAD_FETCH" "" "$DNS_ERR"
prep_run_fetch_shim "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 4
want_out 'LOOKUP_FAILED head-fetch'
want_out '"stderr":"fatal: unable to access'
want_fetch_calls 3

scenario "a head fetch of a missing branch fails at once"
prep_setup; G "$WORK" branch -D feat; prep_fixtures feat "$FEAT_OID"
fetch_fail_fx "$HEAD_FETCH" "" "fatal: couldn't find remote ref feat"
prep_run_fetch_shim "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 4
want_out 'LOOKUP_FAILED head-fetch'
want_out "\"stderr\":\"fatal: couldn't find remote ref feat"
want_fetch_calls 1
want_no_err 'git fetch failed'

scenario "a fetch of a repository the remote doesn't know fails at once"
prep_setup; G "$WORK" branch -D feat; prep_fixtures feat "$FEAT_OID"
fetch_fail_fx "$HEAD_FETCH" "" "fatal: repository 'https://github.invalid/owner/name.git/' not found"
prep_run_fetch_shim "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 4
want_out 'LOOKUP_FAILED head-fetch'
want_fetch_calls 1

scenario "a fetch error that prints a URL's credentials quotes none"
prep_setup; G "$WORK" branch -D feat; prep_fixtures feat "$FEAT_OID"
# Git's redirect error prints the asked-for URL with its userinfo, and the
# retry line quotes the first line, so the token is on both. A URL git
# can't parse is printed whole too, and its password may hold a raw slash
# or quote.
fetch_fail_fx "$HEAD_FETCH" "" "error: Unable to find abc under https://x:TESTTOKEN@github.invalid/owner/name.git
fatal: unable to access 'https://x:TESTTOKEN/a'b@github.invalid/owner/name.git/'
fatal: unable to update url base from redirection:
  asked for: https://x:TESTTOKEN@github.invalid/owner/name.git/info/refs?service=git-upload-pack
   redirect: https://x:TESTTOKEN@github.invalid/login"
prep_run_fetch_shim "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 4
want_out 'LOOKUP_FAILED head-fetch'
want_out 'asked for: https://github.invalid/owner/name.git/info/refs'
want_out "unable to access 'https://github.invalid/owner/name.git/'"
want_err 'git fetch failed (attempt 1 of 3): error: Unable to find abc under https://github.invalid/'
want_no_out 'TESTTOKEN'
want_no_err 'TESTTOKEN'

scenario "a prepare base fetch that fails every time quotes git's error"
prep_setup; prep_fixtures feat "$FEAT_OID"
fetch_fail_fx "$BASE_FETCH" "" "$DNS_ERR"
prep_run_fetch_shim "${PREP[@]}" --head "$FEAT_OID" --onto "$A_HEAD"
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
want_out '"stderr":"fatal: unable to access'
want_fetch_calls 3

scenario "a land base fetch that fails every time quotes git's error"
land_setup; land_fixtures
fetch_fail_fx "$BASE_FETCH" "" "$DNS_ERR"
run_sm_with_git_shim "$FETCH_SHIM" "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
want_out '"stderr":"fatal: unable to access'
want_fetch_calls 3
want_land_untouched "a failed base fetch still rewrote the head branch"

scenario "a base remote that is not a repository fails at once"
land_setup; land_fixtures
G "$WORK" remote set-url origin "$SCEN/nowhere.git"
run_sm "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
want_out 'does not appear to be a git repository'
want_no_err 'git fetch failed'

scenario "a fetch's excerpt is cut to git's first 300 bytes"
land_setup; land_fixtures
# A permanent error, so the case runs one attempt, not three.
fetch_fail_fx "$BASE_FETCH" "" "fatal: couldn't find remote ref \"quoted\"
line two $(printf '%0400d' 0)"
run_sm_with_git_shim "$FETCH_SHIM" "${LAND[@]}" --head "$FEAT_OID"
got=$(printf '%s' "${OUT#*LOOKUP_FAILED base-fetch }" | jq -j .stderr 2>/dev/null)
want_rc 4
if [ "$got" = "$(head -c 300 "$FIX/git-fetch-stderr")" ]; then ok
else bad "stderr is not the first 300 bytes of git's error output (got ${#got} chars)"; fi

scenario "a successful fetch's output never reaches a later failure"
land_setup; land_fixtures
# The fake fetch writes git's progress lines and succeeds without
# updating the tracking ref, so the tip lookup after it fails.
G "$WORK" update-ref -d "$BASE_FETCH"
fetch_fail_fx "$BASE_FETCH" 0 "From $BARE
 * branch            main       -> origin/main"
touch "$FIX/git-fetch-fake-ok"
run_sm_with_git_shim "$FETCH_SHIM" "${LAND[@]}" --head "$FEAT_OID"
want_rc 4
want_out 'LOOKUP_FAILED base-fetch {"detail":"the fetched main did not resolve to a commit"'
want_no_out '"stderr"'

scenario "drop removes only a worktree prepare made for this PR"
prep_setup
DROP=(drop --pr 83 --repo owner/name)
# A land run's own scratch worktree: the template, detached, no marker.
LW=$(mktemp -d "$SCEN/tmp/land-wt.XXXXXX"); G "$WORK" worktree add --detach "$LW/wt" "$FEAT_OID"
prep_run "${DROP[@]}" --worktree "$LW/wt"
want_rc 2; want_out 'STOP not-prepared'
[ -d "$LW/wt" ] && ok || bad "drop removed a land run's worktree"
printf 'pr: 84\n' > "$LW/prepare"
prep_run "${DROP[@]}" --worktree "$LW/wt"
want_rc 2; want_out 'STOP not-prepared'
[ -d "$LW/wt" ] && ok || bad "drop removed another PR's preparation"
# A branch worktree, even under the template with this PR's marker.
BW=$(mktemp -d "$SCEN/tmp/land-wt.XXXXXX"); printf 'pr: 83\n' > "$BW/prepare"
G "$WORK" worktree add "$BW/wt" featc
prep_run "${DROP[@]}" --worktree "$BW/wt"
want_rc 2; want_out 'STOP not-prepared'
[ -d "$BW/wt" ] && ok || bad "drop removed a branch worktree"
# Detached and marked, but outside the template.
OW="$SCEN/tmp/other"; mkdir -p "$OW"; printf 'pr: 83\n' > "$OW/prepare"
G "$WORK" worktree add --detach "$OW/wt" "$FEAT_OID"
prep_run "${DROP[@]}" --worktree "$OW/wt"
want_rc 2; want_out 'STOP not-prepared'
[ -d "$OW/wt" ] && ok || bad "drop removed a worktree outside the template"
# Marked and under the template, but not a registered worktree.
UW=$(mktemp -d "$SCEN/tmp/land-wt.XXXXXX"); mkdir "$UW/wt"; printf 'pr: 83\n' > "$UW/prepare"
prep_run "${DROP[@]}" --worktree "$UW/wt"
want_rc 2; want_out 'STOP not-prepared'
[ -d "$UW/wt" ] && ok || bad "drop removed an unregistered directory"
# This PR's preparation.
printf 'pr: 83\n' > "$LW/prepare"
prep_run "${DROP[@]}" --worktree "$LW/wt"
want_rc 0; want_out 'OK drop'
[ ! -e "$LW" ] && ok || bad "drop left this PR's preparation"
[ "$(worktree_count)" -eq 3 ] && ok || bad "drop unregistered the wrong worktrees"
[ ! -s "$FIX/calls.log" ] && ok || bad "drop read the forge"

# ---- handoff to merge-cleanup ----
# After `merge`, the land-approved-prs skill hands the merged PR to merge-cleanup.
# std_setup already leaves the scratch forge in the state merge-cleanup
# requires (a real merge commit on the bare's base, the work clone's base at
# the pre-merge tip), so one scenario runs both scripts in sequence against
# their own gh shims. The second shim mirrors scripts/test-merge-cleanup.sh's
# routing so merge-cleanup.sh's own --jq filters run against the fixtures.

MC_SCRIPT="$ROOT/skills/merge-cleanup/merge-cleanup.sh"
if ! [ -f "$MC_SCRIPT" ]; then
  skip=$((skip + 1))
  echo "SKIP: handoff case needs $MC_SCRIPT" >&2
else
MCSHIM="$TMP/mc-shim"; MCFIX="$TMP/mc-fix"
mkdir -p "$MCSHIM" "$MCFIX"
{
  echo '#!/bin/bash'
  echo "FIX=\"$MCFIX\""
  cat <<'MCEOF'
echo "$*" >> "$FIX/calls.log"
sub="" verb="" api="" json="" jqf="" head=false base=false slurp=false prev=""
for arg in "$@"; do
  case "$prev" in --json) json="$arg" ;; --jq) jqf="$arg" ;; esac
  case "$arg" in
    pr|api) [ -n "$sub" ] || sub="$arg" ;;
    view|list|edit) [ "$sub" != pr ] || [ -n "$verb" ] || verb="$arg" ;;
    graphql|repos/*) api="$arg" ;;
    --json=*) json="${arg#--json=}" ;;
    --jq=*) jqf="${arg#--jq=}" ;;
    --head=*) head=true ;;
    --base=*) base=true ;;
    --slurp) slurp=true ;;
  esac
  prev="$arg"
done
fixture=""
if [ "$sub" = api ]; then
  case "$api" in
    graphql) fixture="$FIX/associated.json" ;;
    *"/pulls?"*"head="*) fixture="$FIX/shared.json" ;;
    *"/pulls?"*"base="*) fixture="$FIX/stacked.json" ;;
    repos/*)
      case "$jqf" in *default_branch*) fixture="$FIX/repo-base.json" ;; *)
        fixture="$FIX/repo-head.json" ;; esac ;;
  esac
elif [ "$sub" = pr ] && [ "$verb" = view ]; then
  case "$json" in *headRefName*) fixture="$FIX/pr.json" ;; *)
    fixture="$FIX/stacked-view.json" ;; esac
elif [ "$sub" = pr ] && [ "$verb" = list ]; then
  [ "$head" = false ] || fixture="$FIX/shared.json"
  [ "$base" = false ] || fixture="$FIX/stacked.json"
elif [ "$sub" = pr ] && [ "$verb" = edit ]; then
  exit 0
fi
[ -n "$fixture" ] && [ -f "$fixture" ] || exit 1
if [ -n "$jqf" ]; then
  [ "$slurp" = false ] && exec jq -r "$jqf" "$fixture"
  exec jq -s -r "$jqf" "$fixture"
fi
[ "$slurp" = false ] || exec jq -s '.' "$fixture"
exec cat "$fixture"
MCEOF
} > "$MCSHIM/gh"
chmod +x "$MCSHIM/gh"

scenario "merge-cleanup tidies the PR land.sh just merged"
std_setup; std_fixtures
printf '{"title":"Fix the thing"}' > "$FIX/title.json"
run_sm merge --pr 83 --repo owner/name --base-remote origin --head "$FEAT_OID"
want_rc 0
want_out 'OK merge {"merged_at":'
# merge-cleanup reads the merged head from the forge, not from OK merge.
jq -n --arg b "$HB" --arg o "$FEAT_OID" \
  '{state:"MERGED",mergedAt:"2026-07-25T12:00:00Z",headRefName:$b,
    baseRefName:"main",headRefOid:$o,isCrossRepository:false,
    headRepositoryOwner:{login:"owner"},headRepository:{name:"name"},
    url:"https://github.invalid/owner/name/pull/83",
    closingIssuesReferences:[]}' > "$MCFIX/pr.json"
jq -n '{default_branch:"main",fork:false,forks_count:0,
    delete_branch_on_merge:false,parent:null,source:null,
    clone_url:"https://github.invalid/owner/name.git",
    ssh_url:"git@github.invalid:owner/name.git",
    merge_commit_title:"PR_TITLE",merge_commit_message:"BLANK"}' \
  | tee "$MCFIX/repo-base.json" > "$MCFIX/repo-head.json"
printf '[]\n' > "$MCFIX/shared.json"
printf '[]\n' > "$MCFIX/stacked.json"
printf '{"baseRefName":"main"}\n' > "$MCFIX/stacked-view.json"
jq -n --arg oid "$FEAT_OID" \
  '{data:{repository:{object:{associatedPullRequests:{
    pageInfo:{hasNextPage:false,endCursor:"cursor"},
    nodes:[{number:83,state:"MERGED",headRefName:"feat",headRefOid:$oid,
      baseRepository:{nameWithOwner:"owner/name"},
      headRepository:{nameWithOwner:"owner/name"}}]}}}}}' \
  > "$MCFIX/associated.json"
OUT=$(cd "$WORK" && PATH="$MCSHIM:$PATH" bash "$MC_SCRIPT" \
  --repo github.invalid/owner/name --pr 83 --checkout "$WORK" \
  --base-remote origin --head-remote origin 2>"$FIX/stderr")
RC=$?
want_rc 0
want_out 'OK cleanup'
want_out '"remote_branch":"deleted"'
want_out '"base_resync":"resynced"'
if git -C "$BARE" show-ref --verify --quiet "refs/heads/$HB"; then
  bad "the remote head survived merge-cleanup"
else ok; fi
if git -C "$WORK" show-ref --verify --quiet "refs/heads/$HB"; then
  bad "the local head survived merge-cleanup"
else ok; fi
[ "$(git -C "$WORK" symbolic-ref --short HEAD)" = "$BB" ] && ok || bad "HEAD left $BB"
[ "$(git -C "$WORK" rev-parse HEAD)" = "$(git -C "$BARE" rev-parse "refs/heads/$BB")" ] \
  && ok || bad "local $BB was not resynced to the merged base"
fi

fi

note=""
[ "$skip" -eq 0 ] || note=", $skip skipped (see SKIP above)"
echo "land matrix: $pass passed, $fail failed$note"
[ "$fail" -eq 0 ]
