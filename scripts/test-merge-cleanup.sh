#!/usr/bin/env bash
# Offline regression matrix for merge-cleanup.sh. Git runs against scratch
# repositories while a gh shim serves deterministic PR and repository facts.
#
# To run it under macOS /bin/bash 3.2, put a `bash` symlink to /bin/bash
# first on PATH; the shebang and every `bash` call that runs the script
# resolve `bash` from PATH, so the suite and the script both run under 3.2:
#   d=$(mktemp -d) && ln -s /bin/bash "$d/bash" &&
#     PATH="$d:$PATH" ./scripts/test-merge-cleanup.sh
# Most behavior cases pass --base-remote and --head-remote, so this run
# covers the explicit-remote path.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="${MERGE_CLEANUP_SCRIPT:-$ROOT/skills/merge-cleanup/merge-cleanup.sh}"
[ -x "$SCRIPT" ] || { echo "not executable: $SCRIPT" >&2; exit 1; }
REAL_GIT=$(command -v git)
export REAL_GIT

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
SHIMD="$TMP/shim"; FIX="$TMP/fix"
mkdir -p "$SHIMD" "$FIX"
pass=0; fail=0; skip=0; scenario_id=0

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $SCENARIO: $1" >&2; }
want_rc() {
  if [ "$RC" -eq "$1" ]; then ok
  else bad "exit $RC, want $1; out=$OUT; err=$(tail -c 240 "$FIX/stderr" 2>/dev/null)"; fi
}
want_out() { case "$OUT" in *"$1"*) ok ;; *) bad "stdout lacks $1: $OUT" ;; esac; }
want_ref() {
  if git --git-dir="$1" show-ref --verify --quiet "$2"; then ok
  else bad "missing ref $2 in $1"; fi
}
want_no_ref() {
  if git --git-dir="$1" show-ref --verify --quiet "$2"; then bad "unexpected ref $2 in $1"
  else ok; fi
}
want_no_record() { # no removal record left in $WORK
  local left
  left=$(find "$WORK/.git/merge-cleanup" -type f 2>/dev/null || :)
  [ -z "$left" ] && ok || bad "removal record left behind: $left"
}

# Validation uses a real checkout and a dead forge. Valid input reaches the
# forge lookup and exits 4; malformed input exits 64 first.
VALID="$TMP/valid"
git init -q "$VALID"
git -C "$VALID" config user.name Test
git -C "$VALID" config user.email test@example.invalid
touch "$VALID/a"
git -C "$VALID" add a
git -C "$VALID" commit -qm init
printf '#!/bin/sh\nexit 1\n' >"$SHIMD/gh"
chmod +x "$SHIMD/gh"

v() {
  expected="$1"; desc="$2"; shift 2
  if PATH="$SHIMD:$PATH" bash "$SCRIPT" "$@" >/dev/null 2>&1; then
    got=0
  else
    got=$?
  fi
  if [ "$got" -eq "$expected" ]; then ok
  else SCENARIO=validation; bad "$desc: exit $got, want $expected"; fi
}
SCENARIO=validation
v 4 "valid invocation" --repo github.invalid/acme/repo --pr 7 --checkout "$VALID"
v 64 "missing checkout" --repo github.invalid/acme/repo --pr 7
v 64 "missing repo" --pr 7 --checkout "$VALID"
v 64 "missing PR" --repo github.invalid/acme/repo --checkout "$VALID"
v 64 "zero PR" --repo github.invalid/acme/repo --pr 0 --checkout "$VALID"
v 64 "leading-zero PR" --repo github.invalid/acme/repo --pr 07 --checkout "$VALID"
v 64 "hostless repo" --repo acme/repo --pr 7 --checkout "$VALID"
v 64 "invalid repo" --repo github.invalid/acme/repo/extra --pr 7 --checkout "$VALID"
v 64 "invalid host" --repo .invalid/acme/repo --pr 7 --checkout "$VALID"
v 64 "invalid host character" --repo github_invalid/acme/repo --pr 7 --checkout "$VALID"
v 64 "unknown option" --repo github.invalid/acme/repo --pr 7 --checkout "$VALID" --bogus x
v 64 "keep-worktree takes no value" --repo github.invalid/acme/repo --pr 7 --checkout "$VALID" --keep-worktree=yes
v 64 "remote option shape" --repo github.invalid/acme/repo --pr 7 --checkout "$VALID" --base-remote -x
if PATH="$SHIMD:$PATH" bash "$SCRIPT" --help >/dev/null 2>&1; then ok
else bad "--help failed"; fi

if ! command -v jq >/dev/null 2>&1; then
  skip=1
  echo "SKIP: behavior cases require jq; validation only" >&2
else
cat >"$SHIMD/gh" <<'GH'
#!/usr/bin/env bash
set -u
echo "$*" >>"$FIX/calls.log"
[ "${GH_FAIL_PR:-}" != 1 ] || {
  case " $* " in *" pr view "*"headRefName"*) exit 1 ;; esac
}
sub="" verb="" api="" json="" jqf="" head=false base=false slurp=false
prev=""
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
    repos/acme/fork) fixture="$FIX/repo-head.json" ;;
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
  exit "${GH_EDIT_RC:-0}"
fi
[ -n "$fixture" ] && [ -f "$fixture" ] || exit 1
if [ -n "$jqf" ]; then
  [ "$slurp" = false ] && exec jq -r "$jqf" "$fixture"
  exec jq -s -r "$jqf" "$fixture"
fi
[ "$slurp" = false ] || exec jq -s '.' "$fixture"
exec cat "$fixture"
GH
chmod +x "$SHIMD/gh"

write_repo_facts() {
  jq -n --arg full "$1" \
    '{default_branch:"main",fork:false,forks_count:0,
      delete_branch_on_merge:false,parent:null,source:null,
      clone_url:("https://github.invalid/"+$full+".git"),
      ssh_url:("git@github.invalid:"+$full+".git"),
      merge_commit_title:"PR_TITLE",merge_commit_message:"BLANK"}'
}
write_pr() { # repo head-repo branch oid fork [closing-number]
  local repo="$1" head_repo="$2" branch="$3" oid="$4" fork="$5" closing="${6:-}"
  local owner="${head_repo%%/*}" name="${head_repo#*/}"
  if [ -n "$closing" ]; then
    jq -n --arg b "$branch" --arg o "$oid" --argjson f "$fork" \
      --arg ow "$owner" --arg rn "$name" --arg repo "$repo" --argjson n "$closing" \
      '{state:"MERGED",mergedAt:"2026-08-20T12:00:00Z",headRefName:$b,
        baseRefName:"main",headRefOid:$o,isCrossRepository:$f,
        headRepositoryOwner:{login:$ow},headRepository:{name:$rn},
        url:("https://github.invalid/"+$repo+"/pull/7"),
        closingIssuesReferences:[{number:$n,repository:{nameWithOwner:$repo},
          url:("https://github.invalid/"+$repo+"/issues/"+($n|tostring))}]}'
  else
    jq -n --arg b "$branch" --arg o "$oid" --argjson f "$fork" \
      --arg ow "$owner" --arg rn "$name" --arg repo "$repo" \
      '{state:"MERGED",mergedAt:"2026-08-20T12:00:00Z",headRefName:$b,
        baseRefName:"main",headRefOid:$o,isCrossRepository:$f,
        headRepositoryOwner:{login:$ow},headRepository:{name:$rn},
        url:("https://github.invalid/"+$repo+"/pull/7"),
        closingIssuesReferences:[]}'
  fi >"$FIX/pr.json"
}
reset_forge() {
  rm -f "$FIX"/*.json "$FIX"/calls.log "$FIX"/stderr
  write_repo_facts acme/repo >"$FIX/repo-base.json"
  write_repo_facts acme/repo >"$FIX/repo-head.json"
  printf '[]\n' >"$FIX/shared.json"
  jq -n --arg oid "$HEAD_OID" \
    '{data:{repository:{object:{associatedPullRequests:{
      pageInfo:{hasNextPage:false,endCursor:"cursor"},
      nodes:[{number:7,state:"OPEN",headRefName:"feature",headRefOid:$oid,
        baseRepository:{nameWithOwner:"acme/repo"},
        headRepository:{nameWithOwner:"acme/repo"}}]}}}}}' \
    >"$FIX/associated.json"
  printf '[]\n' >"$FIX/stacked.json"
  printf '{"baseRefName":"main"}\n' >"$FIX/stacked-view.json"
}
setup_same() { # merge|squash|rebase
  local shape="$1"
  scenario_id=$((scenario_id + 1))
  SCEN="$TMP/scen-$scenario_id"; ORIGIN="$SCEN/origin.git"
  SEED="$SCEN/seed"; WORK="$SCEN/work"
  mkdir -p "$SCEN"
  git init -q --bare "$ORIGIN"
  git init -q "$SEED"
  git -C "$SEED" config user.name Test
  git -C "$SEED" config user.email test@example.invalid
  echo base >"$SEED/file"
  git -C "$SEED" add file
  git -C "$SEED" commit -qm base
  git -C "$SEED" branch -M main
  git -C "$SEED" remote add origin "$ORIGIN"
  git -C "$SEED" push -q -u origin main
  git --git-dir="$ORIGIN" symbolic-ref HEAD refs/heads/main
  git -C "$SEED" switch -qc feature
  echo feature >>"$SEED/file"
  git -C "$SEED" commit -qam feature
  HEAD_OID=$(git -C "$SEED" rev-parse HEAD)
  git -C "$SEED" push -q -u origin feature
  git -C "$SEED" switch -q main
  if [ "$shape" = merge ]; then
    git -C "$SEED" merge -q --no-ff feature -m merged
  elif [ "$shape" = squash ]; then
    git -C "$SEED" merge -q --squash feature
    git -C "$SEED" commit -qm squashed
  else
    echo base-two >"$SEED/base-two"
    git -C "$SEED" add base-two
    git -C "$SEED" commit -qm base-two
    git -C "$SEED" cherry-pick "$HEAD_OID" >/dev/null
  fi
  git -C "$SEED" push -q origin main
  git clone -q "$ORIGIN" "$WORK"
  git -C "$WORK" config user.name Test
  git -C "$WORK" config user.email test@example.invalid
  git -C "$WORK" switch -qc feature --track origin/feature
  reset_forge
  write_pr acme/repo acme/repo feature "$HEAD_OID" false >"$FIX/pr.json"
}
run_cleanup() { # RUN_FROM, when set, is the caller's working directory
  if OUT=$(cd "${RUN_FROM:-.}" && FIX="$FIX" PATH="$SHIMD:$PATH" bash "$SCRIPT" \
      --repo "github.invalid/$RUN_REPO" --pr 7 --checkout "$WORK" \
      --base-remote origin ${HEAD_REMOTE_ARG:-} 2>"$FIX/stderr"); then
    RC=0
  else
    RC=$?
  fi
}

run_cleanup_without_bashpid() {
  if OUT=$(FIX="$FIX" PATH="$SHIMD:$PATH" bash -c \
      'unset BASHPID; source "$0"' "$SCRIPT" \
      --repo "github.invalid/$RUN_REPO" --pr 7 --checkout "$WORK" \
      --base-remote origin ${HEAD_REMOTE_ARG:-} 2>"$FIX/stderr"); then
    RC=0
  else
    RC=$?
  fi
}

SCENARIO="same-repository merge cleanup"
setup_same merge
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
GH_HOST=wrong.invalid run_cleanup
want_rc 0
want_out '"remote_branch":"deleted"'
want_out '"base_resync":"resynced"'
want_no_ref "$ORIGIN" refs/heads/feature
if git -C "$WORK" show-ref --verify --quiet refs/heads/feature; then bad "local feature survived"
else ok; fi
[ "$(git -C "$WORK" symbolic-ref --short HEAD)" = main ] && ok || bad "HEAD is not main"
if grep -q -- 'pr view 7 --repo=github.invalid/acme/repo' "$FIX/calls.log" \
    && awk '$1 == "api" {
        seen = 1
        if ($2 == "graphql") {
          if ($3 != "--hostname" || $4 != "github.invalid") bad = 1
        } else if ($2 != "--hostname" || $3 != "github.invalid") bad = 1
      }
      END { exit !(seen && !bad) }' "$FIX/calls.log"; then
  ok
else
  bad "forge calls did not preserve the explicitly pinned host"
fi

delegate_with() {
  setup_same merge
  RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
  printf "$1" >"$SEED/.landing-delegation"
  git -C "$SEED" add .landing-delegation
  git -C "$SEED" commit -qm delegate
  git -C "$SEED" push -q origin main
}
all_refs() { git --git-dir="$ORIGIN" show-ref; git -C "$WORK" show-ref; git -C "$WORK" symbolic-ref HEAD; }
want_untouched() {
  [ "$REFS_BEFORE" = "$(all_refs)" ] && ok || bad "a refused cleanup changed a ref"
  grep -q '^pr edit' "$FIX/calls.log" && bad "a refused cleanup retargeted a PR" || ok
}
refuses_record() {
  SCENARIO="delegation record: $1"
  delegate_with "$3"
  printf '[{"number":9}]\n' >"$FIX/stacked.json"
  REFS_BEFORE=$(all_refs)
  run_cleanup
  want_rc 2; want_out "STOP $2 "; want_untouched
}
accepts_record() {
  SCENARIO="delegation record: $1"
  delegate_with "$2"
  run_cleanup
  want_rc 0; want_no_ref "$ORIGIN" refs/heads/feature
}
accepts_record "both standalone, with a comment, a blank line, and no final newline" \
  '# rolled back\n\nformat 1\ngeneration 4\nlanding standalone\ncleanup standalone'
accepts_record "landing alone delegated" \
  'format 1\ngeneration 3\nlanding delegated freeside\ncleanup standalone\n'
refuses_record "cleanup alone delegated" cleanup-delegated \
  'format 1\ngeneration 3\nlanding standalone\ncleanup delegated freeside\n'
refuses_record "both delegated" cleanup-delegated \
  'cleanup delegated a-1\nlanding delegated a-1\ngeneration 3\nformat 1\n'
STANDALONE='generation 3\nlanding standalone\ncleanup standalone\n'
refuses_record "unknown format" bad-delegation "format 2\n$STANDALONE"
refuses_record "unknown key" bad-delegation "format 1\n${STANDALONE}sweep standalone\n"
refuses_record "unknown role" bad-delegation \
  'format 1\ngeneration 3\nlanding standalone\ncleanup paused\n'
refuses_record "unnamed delegate" bad-delegation \
  'format 1\ngeneration 3\nlanding standalone\ncleanup delegated\n'
refuses_record "uppercase delegate" bad-delegation \
  'format 1\ngeneration 3\nlanding standalone\ncleanup delegated Freeside\n'
refuses_record "generation zero" bad-delegation \
  'format 1\ngeneration 0\nlanding standalone\ncleanup standalone\n'
refuses_record "repeated line" bad-delegation "format 1\n${STANDALONE}cleanup standalone\n"
refuses_record "missing line" bad-delegation 'format 1\ngeneration 3\nlanding standalone\n'
refuses_record "empty file" bad-delegation ''
refuses_record "carriage return" bad-delegation "format 1\r\n$STANDALONE"
refuses_record "NUL byte" bad-delegation "format 1\n${STANDALONE}#\\0\n"

SCENARIO="delegation record: a symlink"
setup_same merge
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
ln -s file "$SEED/.landing-delegation"
git -C "$SEED" add .landing-delegation
git -C "$SEED" commit -qm delegate
git -C "$SEED" push -q origin main
REFS_BEFORE=$(all_refs)
run_cleanup
want_rc 2; want_out 'STOP bad-delegation '; want_untouched

SCENARIO="delegation record: unread at the default branch, not absent"
delegate_with "format 1\n$STANDALONE"
cat >"$TMP/git-shim" <<'SH'
#!/bin/sh
case " $* " in *" ls-tree "*.landing-delegation*) exit 128 ;; esac
exec "$REAL_GIT" "$@"
SH
mkdir -p "$TMP/git-fails"; mv "$TMP/git-shim" "$TMP/git-fails/git"; chmod +x "$TMP/git-fails/git"
REFS_BEFORE=$(all_refs)
PATH_SAVED="$PATH"; PATH="$TMP/git-fails:$PATH"
run_cleanup
PATH="$PATH_SAVED"
want_rc 4; want_out 'LOOKUP_FAILED delegation '; want_untouched

SCENARIO="delegation record: read at the default branch for a PR into another"
delegate_with 'format 1\ngeneration 3\nlanding standalone\ncleanup delegated freeside\n'
git -C "$SEED" branch release HEAD^
git -C "$SEED" push -q origin release
git -C "$WORK" fetch -q origin
git -C "$WORK" branch release origin/release
jq '.baseRefName = "release"' "$FIX/pr.json" >"$FIX/pr.tmp" && mv "$FIX/pr.tmp" "$FIX/pr.json"
REFS_BEFORE=$(all_refs)
run_cleanup
want_rc 2; want_out 'STOP cleanup-delegated '; want_untouched

SCENARIO="dirty preflight preserves refs"
setup_same merge
echo dirty >"$WORK/untracked"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP dirty-tree'
want_ref "$ORIGIN" refs/heads/feature
[ "$(git -C "$WORK" symbolic-ref --short HEAD)" = feature ] && ok || bad "dirty stop changed HEAD"

SCENARIO="moved remote head stops after safe resync"
setup_same merge
git -C "$SEED" switch -q feature
echo moved >>"$SEED/file"
git -C "$SEED" commit -qam moved
git -C "$SEED" push -q origin feature
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP oid-mismatch'
want_out '"base_resync":"resynced"'
want_ref "$ORIGIN" refs/heads/feature
if git -C "$WORK" show-ref --verify --quiet refs/heads/feature; then ok
else bad "moved-head stop deleted local feature"; fi

SCENARIO="auto-deleted remote still cleans local"
setup_same merge
git --git-dir="$ORIGIN" update-ref -d refs/heads/feature
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"remote_branch":"already_absent"'
want_no_ref "$ORIGIN" refs/heads/feature

SCENARIO="squash merge uses forge-verified local delete"
setup_same squash
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"local_branch":"deleted_verified_config_retained"'
want_no_ref "$ORIGIN" refs/heads/feature
if [ "$(git -C "$WORK" config branch.feature.remote)" = origin ]; then ok
else bad "compare-and-delete did not retain feature branch config"; fi

SCENARIO="rebase merge uses forge-verified local delete"
setup_same rebase
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"local_branch":"deleted_verified_config_retained"'
want_no_ref "$ORIGIN" refs/heads/feature

SCENARIO="local delete refuses a concurrently advanced branch"
setup_same squash
LOCAL_RACE_OID=$(git -C "$WORK" rev-parse refs/remotes/origin/main)
export LOCAL_RACE_OID
cat >"$SHIMD/git" <<'GIT'
#!/bin/sh
if [ "${LOCAL_DELETE_RACE:-}" = 1 ] && [ "$1" = update-ref ] \
    && [ "$2" = -d ] && [ "$3" = refs/heads/feature ] \
    && [ ! -e "$FIX/local-delete-raced" ]; then
  : >"$FIX/local-delete-raced"
  "$REAL_GIT" update-ref refs/heads/feature "$LOCAL_RACE_OID" || exit
fi
exec "$REAL_GIT" "$@"
GIT
chmod +x "$SHIMD/git"
LOCAL_DELETE_RACE=1
export LOCAL_DELETE_RACE
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
unset LOCAL_DELETE_RACE LOCAL_RACE_OID
rm "$SHIMD/git"
want_rc 2
want_out 'STOP local-delete'
[ "$(git -C "$WORK" rev-parse refs/heads/feature)" = "$(git -C "$WORK" rev-parse refs/remotes/origin/main)" ] \
  && ok || bad "compare-and-delete lost the concurrently advanced local branch"

SCENARIO="a same-named tag cannot redirect base landing"
setup_same merge
git -C "$WORK" tag main "$HEAD_OID"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"base_resync":"resynced"'
want_no_ref "$ORIGIN" refs/heads/feature

SCENARIO="absent option-shaped base requires owner creation"
setup_same merge
MERGED_OID=$(git --git-dir="$ORIGIN" rev-parse refs/heads/main)
git --git-dir="$ORIGIN" update-ref refs/heads/-x "$MERGED_OID"
jq '.baseRefName = "-x"' "$FIX/pr.json" >"$FIX/pr.base"
mv "$FIX/pr.base" "$FIX/pr.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP base-create-required'
if git -C "$WORK" show-ref --verify --quiet refs/heads/-x; then
  bad "cleanup created the absent option-shaped base"
else
  ok
fi
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="a base-creation stop removes no head worktree"
setup_same merge
MERGED_OID=$(git --git-dir="$ORIGIN" rev-parse refs/heads/main)
git --git-dir="$ORIGIN" update-ref refs/heads/-x "$MERGED_OID"
jq '.baseRefName = "-x"' "$FIX/pr.json" >"$FIX/pr.base"
mv "$FIX/pr.base" "$FIX/pr.json"
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature origin/feature
HEAD_WT="$SCEN/head-wt"
git -C "$WORK" worktree add -q "$HEAD_WT" feature
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP base-create-required'
want_out '"worktree":"owner_removal_required"'
[ -e "$HEAD_WT" ] && ok || bad "head worktree removed before the base-creation stop"

SCENARIO="failed PR lookup mutates nothing"
setup_same merge
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
GH_FAIL_PR=1
export GH_FAIL_PR
run_cleanup
unset GH_FAIL_PR
want_rc 4
want_ref "$ORIGIN" refs/heads/feature
[ "$(git -C "$WORK" symbolic-ref --short HEAD)" = feature ] && ok || bad "failed lookup changed HEAD"

SCENARIO="malformed PR evidence mutates nothing"
setup_same merge
jq '.headRefOid = "not-an-oid"' "$FIX/pr.json" >"$FIX/pr.bad"
mv "$FIX/pr.bad" "$FIX/pr.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 4
want_out 'LOOKUP_FAILED pr-view'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="mismatched forge endpoints mutate nothing"
setup_same merge
FORK="$SCEN/fork.git"
git init -q --bare "$FORK"
git -C "$SEED" push -q "$FORK" "$HEAD_OID:refs/heads/feature"
git -C "$WORK" remote add fork "$FORK"
git -C "$WORK" fetch -q fork
reset_forge
write_repo_facts acme/base >"$FIX/repo-base.json"
write_repo_facts acme/fork >"$FIX/repo-head.json"
write_pr acme/base acme/fork feature "$HEAD_OID" true >"$FIX/pr.json"
jq '.clone_url = "https://github.invalid/acme/other.git" |
    .ssh_url = "git@github.invalid:acme/other.git"' \
  "$FIX/repo-head.json" >"$FIX/repo-head.bad"
mv "$FIX/repo-head.bad" "$FIX/repo-head.json"
RUN_REPO=acme/base; HEAD_REMOTE_ARG="--head-remote fork"
run_cleanup
want_rc 4
want_out 'LOOKUP_FAILED head-repo-facts'
want_ref "$FORK" refs/heads/feature

# A local ~/.ssh/config Host alias (label bnw.github.invalid, HostName
# github.invalid) names the forge's real endpoint. An ssh shim serves the alias
# both for `ssh -G` identity resolution and for the git transport that deletes
# over it, so the whole destructive path runs end to end. ALIAS_GHOST/GUSER/
# GPORT let a case perturb the resolved endpoint; ALIAS_SERVE is the verified
# bare repo. When ALIAS_SERVE_ROGUE is set, an unpinned transport is sent to
# that repo instead. The `-G` target is the last argument (after `--`); when it
# names a user (`user@host`) the shim can resolve differently via
# ALIAS_GHOST_U/GUSER_U/GPORT_U, which default to the userless values. That
# mirrors a user-dependent ssh config (`Match user`, `%r`) so a case can prove
# the guard resolves the same user@host Git connects through, not a bare host.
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

SCENARIO="explicit ssh host alias resolves to the forge and deletes"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
export ALIAS_SERVE="$ORIGIN"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
want_rc 0
want_out '"remote_branch":"deleted"'
want_no_ref "$ORIGIN" refs/heads/feature

SCENARIO="ssh host alias auto-resolves as the head remote"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
export ALIAS_SERVE="$ORIGIN"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG=""
run_cleanup
want_rc 0
want_out '"remote_branch":"deleted"'
want_no_ref "$ORIGIN" refs/heads/feature

SCENARIO="ssh alias destructive transport pins the verified endpoint"
setup_same merge
ROGUE="$SCEN/rogue.git"
git init -q --bare "$ROGUE"
git -C "$SEED" push -q "$ROGUE" "$HEAD_OID:refs/heads/feature"
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
ALIAS_TRANSPORT_LOG="$FIX/alias-transport.log"
: >"$ALIAS_TRANSPORT_LOG"
export ALIAS_SERVE="$ORIGIN" ALIAS_SERVE_ROGUE="$ROGUE" ALIAS_TRANSPORT_LOG
# Prove the scenario distinguishes the pin: the same lease-protected delete
# without HostName pinning routes to the rogue mirror and deletes its copy.
if UNPINNED_OID=$(PATH="$SHIMD:$PATH" git -C "$WORK" ls-remote \
    --exit-code --heads -- 'git@bnw.github.invalid:acme/repo.git' \
    refs/heads/feature | awk '{print $1}') \
    && [ "$UNPINNED_OID" = "$HEAD_OID" ] \
    && PATH="$SHIMD:$PATH" git -C "$WORK" push --delete \
      --force-with-lease="refs/heads/feature:$HEAD_OID" -- \
      'git@bnw.github.invalid:acme/repo.git' refs/heads/feature >/dev/null 2>&1; then
  ok
else
  bad "the unpinned counter-run did not delete from the rogue repository"
fi
want_no_ref "$ROGUE" refs/heads/feature
git -C "$SEED" push -q "$ROGUE" "$HEAD_OID:refs/heads/feature"
: >"$ALIAS_TRANSPORT_LOG"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
unset ALIAS_SERVE_ROGUE ALIAS_TRANSPORT_LOG
want_rc 0
want_out '"remote_branch":"deleted"'
want_no_ref "$ORIGIN" refs/heads/feature
want_ref "$ROGUE" refs/heads/feature
if awk '
    index($0, "HostName=github.invalid") && index($0, "User=git") &&
    index($0, "Port=22") && index($0, "CanonicalizeHostname=no") &&
    index($0, "bnw.github.invalid") { pinned++ }
    END { exit !(pinned == 2) }
  ' "$FIX/alias-transport.log"; then
  ok
else
  TRANSPORT_DETAIL=$(paste -sd ';' "$FIX/alias-transport.log")
  bad "ls-remote and push did not both pin the endpoint through the alias URL: $TRANSPORT_DETAIL"
fi

SCENARIO="ssh alias to a different repository still stops"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/other.git'
export ALIAS_SERVE="$ORIGIN"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="ssh alias on a non-default port still stops"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
export ALIAS_SERVE="$ORIGIN" ALIAS_GPORT=2222
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
unset ALIAS_GPORT
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="ssh alias resolver failure after plausible output still stops"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
export ALIAS_SERVE="$ORIGIN" ALIAS_GFAIL_AFTER=1
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
unset ALIAS_GFAIL_AFTER
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="ssh alias with an unsafe resolved user still stops"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
export ALIAS_SERVE="$ORIGIN" ALIAS_GUSER_U='git;rogue'
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
unset ALIAS_GUSER_U
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_ref "$ORIGIN" refs/heads/feature

# A user-dependent ssh config: the bare host resolves to the forge, but the
# user-qualified `git@host` Git actually connects through resolves elsewhere.
# The guard must resolve the same user@host Git uses; resolving the bare host
# would bless the forge yet delete via the other endpoint. Discriminating:
# neutering the user pass (querying only the bare host) resolves the forge and
# deletes, so this must stop.
SCENARIO="ssh alias diverging by remote user still stops"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
export ALIAS_SERVE="$ORIGIN" ALIAS_GHOST_U=rogue.github.invalid
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
unset ALIAS_GHOST_U
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_ref "$ORIGIN" refs/heads/feature

# Git honors an ssh-command override (GIT_SSH_COMMAND, core.sshCommand, GIT_SSH)
# for the transport, but the guard queries the plain ssh on PATH, so the offline
# resolution need not reflect the endpoint Git reaches. The guard fails closed
# whenever an override is active. Discriminating: without the fail-closed the
# alias resolves to the forge (via the shim) and the branch is deleted through
# the unverified endpoint, so each override must stop.
SCENARIO="ssh alias under GIT_SSH_COMMAND override still stops"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
export ALIAS_SERVE="$ORIGIN" GIT_SSH_COMMAND='ssh -F /dev/null'
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
unset GIT_SSH_COMMAND
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="ssh alias under core.sshCommand override still stops"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
git -C "$WORK" config core.sshCommand 'ssh -F /dev/null'
export ALIAS_SERVE="$ORIGIN"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="ssh alias under GIT_SSH override still stops"
setup_same merge
git -C "$WORK" remote add alias 'git@bnw.github.invalid:acme/repo.git'
export ALIAS_SERVE="$ORIGIN" GIT_SSH="$SHIMD/ssh"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote alias"
run_cleanup
unset GIT_SSH
want_rc 2
want_out 'STOP remote-repo-mismatch'
want_ref "$ORIGIN" refs/heads/feature

rm -f "$SHIMD/ssh"
unset ALIAS_SERVE

SCENARIO="credential-bearing forge endpoints mutate nothing"
setup_same merge
jq '.clone_url = "https://user:returned-secret@github.invalid/acme/repo.git"' \
  "$FIX/repo-base.json" >"$FIX/repo-base.bad"
mv "$FIX/repo-base.bad" "$FIX/repo-base.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 4
want_out 'LOOKUP_FAILED repo-facts'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="a divergent local base stops before remote deletion"
setup_same merge
git -C "$WORK" switch -q main
git -C "$WORK" reset -q --hard HEAD^
echo local-only >"$WORK/local-only"
git -C "$WORK" add local-only
git -C "$WORK" commit -qm local-only
git -C "$WORK" switch -q feature
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP resync-failed'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="branch-conditioned remote replacement stops before deletion"
setup_same merge
WRONG="$SCEN/wrong.git"; WRONG_WORK="$SCEN/wrong-work"
git clone -q --bare "$ORIGIN" "$WRONG"
git clone -q "$WRONG" "$WRONG_WORK"
git -C "$WRONG_WORK" config user.name Test
git -C "$WRONG_WORK" config user.email test@example.invalid
echo wrong >"$WRONG_WORK/wrong"
git -C "$WRONG_WORK" add wrong
git -C "$WRONG_WORK" commit -qm wrong
git -C "$WRONG_WORK" push -q origin main
FEATURE_CONFIG="$SCEN/feature.cfg"; MAIN_CONFIG="$SCEN/main.cfg"
git -C "$WORK" config --unset-all remote.origin.url
git -C "$WORK" config --add includeIf.onbranch:feature.path "$FEATURE_CONFIG"
git -C "$WORK" config --add includeIf.onbranch:main.path "$MAIN_CONFIG"
git config --file "$FEATURE_CONFIG" remote.origin.url "$ORIGIN"
git config --file "$MAIN_CONFIG" remote.origin.url "$WRONG"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP remote-config-changed'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="closing references are ledgered"
setup_same merge
write_pr acme/repo acme/repo feature "$HEAD_OID" false 42 >"$FIX/pr.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"number":42'

SCENARIO="a clean linked head worktree is removed and cleanup completes"
setup_same merge
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature origin/feature
HEAD_WT="$SCEN/head-wt"
git -C "$WORK" worktree add -q "$HEAD_WT" feature
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"worktree":"removed_clean"'
want_out '"remote_branch":"deleted"'
want_no_ref "$ORIGIN" refs/heads/feature
want_no_ref "$WORK/.git" refs/heads/feature
[ ! -e "$HEAD_WT" ] && ok || bad "clean linked head worktree survived"
want_no_record

# A removal git can't finish deletes the registration and keeps the tree
# (references/hazards.md §worktree-partial-remove). A read-only directory
# reproduces it without a shim; root ignores the mode, so these skip there.
orphan_reruns() { # <desc>: the rerun stops, then deleting the directory clears it
  run_cleanup
  want_rc 2
  want_out 'STOP head-worktree-orphaned'
  want_out '"worktree":"owner_removal_required"'
  want_out "linked head worktree $(cd "$SCEN" && pwd -P)/head-wt failed partway"
  want_out "$1"
  want_ref "$WORK/.git" refs/heads/feature
  want_ref "$ORIGIN" refs/heads/feature
  case "$OUT" in *'"worktree":"absent"'*) bad "orphan reported absent" ;; *) ok ;; esac
  chmod -R u+w "$HEAD_WT"
  rm -rf "$HEAD_WT"
  run_cleanup
  want_rc 0
  want_out 'OK cleanup'
  want_out '"worktree":"absent"'
  want_no_ref "$WORK/.git" refs/heads/feature
  want_no_record
}
if [ "$(id -u)" -eq 0 ]; then
  skip=$((skip + 1))
  echo "SKIP: partial worktree removal cases need a non-root user" >&2
else
SCENARIO="a removal that fails partway stops orphaned until the directory is gone"
setup_same merge
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature origin/feature
HEAD_WT="$SCEN/head-wt"
git -C "$WORK" worktree add -q "$HEAD_WT" feature
chmod a-w "$HEAD_WT"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP head-worktree-orphaned'
want_out '"worktree":"owner_removal_required"'
want_out "removal of linked head worktree $(cd "$SCEN" && pwd -P)/head-wt failed partway: registration gone, directory on disk"
want_out 'STOP remove-failed'
want_ref "$WORK/.git" refs/heads/feature
[ -e "$HEAD_WT/.git" ] && ok || bad "setup: git deleted the read-only root's .git file"
orphan_reruns '.git file present'

SCENARIO="a half-removed worktree without its .git file still stops orphaned"
setup_same merge
git -C "$SEED" switch -q feature
mkdir "$SEED/sub"
echo sub >"$SEED/sub/file"
git -C "$SEED" add sub/file
git -C "$SEED" commit -qm sub
HEAD_OID=$(git -C "$SEED" rev-parse HEAD)
git -C "$SEED" push -q origin feature
git -C "$SEED" switch -q main
git -C "$SEED" merge -q --no-ff feature -m "merged again"
git -C "$SEED" push -q origin main
git -C "$WORK" fetch -q origin
reset_forge
write_pr acme/repo acme/repo feature "$HEAD_OID" false >"$FIX/pr.json"
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature origin/feature
HEAD_WT="$SCEN/head-wt"
git -C "$WORK" worktree add -q "$HEAD_WT" feature
chmod a-w "$HEAD_WT/sub"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP head-worktree-orphaned'
want_out 'registration gone, directory on disk'
# Git deletes entries in directory order, so whether .git survives the
# failure depends on the filesystem. Drop it to pin the case.
rm -f "$HEAD_WT/.git"
orphan_reruns '.git file absent'
fi

SCENARIO="--keep-worktree keeps a clean linked head worktree before mutation"
setup_same merge
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature origin/feature
HEAD_WT="$SCEN/head-wt"
git -C "$WORK" worktree add -q "$HEAD_WT" feature
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin --keep-worktree"
run_cleanup
want_rc 2
want_out 'STOP head-worktree-present'
want_out '"worktree":"owner_removal_required"'
want_out 'was kept: --keep-worktree'
want_ref "$ORIGIN" refs/heads/feature
[ -e "$HEAD_WT" ] && ok || bad "kept linked head worktree was removed"

SCENARIO="the dirty head worktree the caller stands in is kept while every other step runs"
setup_same merge
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature origin/feature
HEAD_WT="$SCEN/head-wt"
git -C "$WORK" worktree add -q "$HEAD_WT" feature
mkdir "$HEAD_WT/sub"
echo draft >"$HEAD_WT/sub/untracked.txt"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
RUN_FROM="$HEAD_WT/sub" run_cleanup
want_rc 2
want_out 'STOP head-worktree-present'
want_out '"worktree":"kept_caller"'
want_out '"base_resync":"resynced"'
want_out '"remote_branch":"deleted"'
want_out '"local_branch":"kept_caller_worktree"'
want_out '"prune":"complete"'
want_out '"incomplete_step":"local_branch"'
want_no_ref "$ORIGIN" refs/heads/feature
want_ref "$WORK/.git" refs/heads/feature
[ -e "$HEAD_WT/sub/untracked.txt" ] && ok || bad "the caller's own dirty head worktree lost a file"
want_no_record
rm "$HEAD_WT/sub/untracked.txt"
SCENARIO="a rerun from outside the kept caller worktree finishes the cleanup"
run_cleanup
want_rc 0
want_out '"worktree":"removed_clean"'
want_out '"remote_branch":"already_absent"'
want_no_ref "$WORK/.git" refs/heads/feature
[ ! -e "$HEAD_WT" ] && ok || bad "the rerun left the head worktree"

SCENARIO="a failed remote check removes no head worktree"
setup_same merge
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature origin/feature
HEAD_WT="$SCEN/head-wt"
git -C "$WORK" worktree add -q "$HEAD_WT" feature
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote nosuch"
run_cleanup
want_rc 4
want_out '"worktree":"owner_removal_required"'
want_ref "$ORIGIN" refs/heads/feature
[ -e "$HEAD_WT" ] && ok || bad "head worktree removed before the remote checks passed"

SCENARIO="dirty linked head worktree stops before mutation"
setup_same merge
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature origin/feature
HEAD_WT="$SCEN/head-wt"
git -C "$WORK" worktree add -q "$HEAD_WT" feature
echo hidden >"$HEAD_WT/untracked"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP head-worktree-present'
want_out 'dirty: not clean; --remove-head removes only a clean worktree'
want_ref "$ORIGIN" refs/heads/feature
[ -e "$HEAD_WT" ] && ok || bad "dirty linked worktree was removed"
# The kept stop leaves its removal record. The rerun finds the path
# registered again, so the record is stale, not an orphan.
rm "$HEAD_WT/untracked"
run_cleanup
want_rc 0
want_out '"worktree":"removed_clean"'
[ ! -e "$HEAD_WT" ] && ok || bad "head worktree survived once clean"
want_no_record

# The base's .worktree-disposables, read at the base tip the cleanup fetches.
base_disposables() { # base_disposables <line...>: commit it on main in $SEED and push
  printf '%s\n' "$@" >"$SEED/.worktree-disposables"
  git -C "$SEED" add .worktree-disposables
  git -C "$SEED" commit -qm disposables
  git -C "$SEED" push -q origin main
}
# A linked head worktree whose only leftover is an ignored .venv/. The
# exclude is shared by every worktree; the feature tree lacks main's files.
venv_head_worktree() {
  git -C "$WORK" switch -q main
  git -C "$WORK" branch -f feature origin/feature
  HEAD_WT="$SCEN/head-wt"
  git -C "$WORK" worktree add -q "$HEAD_WT" feature
  printf '.venv/\n' >>"$WORK/.git/info/exclude"
  mkdir "$HEAD_WT/.venv"
  echo x >"$HEAD_WT/.venv/pyvenv.cfg"
}

SCENARIO="a head worktree holding only a declared disposable is removed"
setup_same merge
base_disposables .venv/
git -C "$WORK" fetch -q origin
venv_head_worktree
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"worktree":"removed_clean"'
want_out '"remote_branch":"deleted"'
want_no_ref "$ORIGIN" refs/heads/feature
# Discriminating: the code at 1f6f0c5 stops head-worktree-present.
[ ! -e "$HEAD_WT" ] && ok || bad "head worktree with a declared disposable survived"

SCENARIO="the disposables file is read at the freshly fetched base tip"
setup_same merge
venv_head_worktree
# Pushed after $WORK last fetched, so only a fresh fetch sees the entry.
base_disposables .venv/
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"worktree":"removed_clean"'
# Discriminating: a copy that reads the stale tracking ref keeps it.
[ ! -e "$HEAD_WT" ] && ok || bad "the fresh base tip's entry was not applied"

SCENARIO="an ignored leftover the base doesn't declare keeps the head worktree"
setup_same merge
venv_head_worktree
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP head-worktree-present'
want_out '"worktree":"owner_removal_required"'
want_ref "$ORIGIN" refs/heads/feature
[ -e "$HEAD_WT" ] && ok || bad "undeclared ignored leftover was removed"

SCENARIO="the head branch's own disposables file gains nothing"
setup_same merge
git -C "$SEED" switch -q feature
printf '.venv/\n' >"$SEED/.worktree-disposables"
git -C "$SEED" add .worktree-disposables
git -C "$SEED" commit -qm "head's own disposables"
HEAD_OID=$(git -C "$SEED" rev-parse HEAD)
git -C "$SEED" push -q origin feature
git -C "$SEED" switch -q main
# Merged with the main side's version, so the base declares nothing.
git -C "$SEED" merge -q --no-ff -s ours feature -m "merged again"
git -C "$SEED" push -q origin main
git -C "$WORK" fetch -q origin
write_pr acme/repo acme/repo feature "$HEAD_OID" false >"$FIX/pr.json"
venv_head_worktree
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP head-worktree-present'
want_ref "$ORIGIN" refs/heads/feature
# Discriminating: a copy that reads the merged head's file removes it.
[ -e "$HEAD_WT" ] && ok || bad "the head's own disposables file was applied"

SCENARIO="a bad disposables file on the base stops bad-record before mutation"
setup_same merge
base_disposables .venv/ '*.pyc'
venv_head_worktree
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP bad-record'
want_out '"worktree":"owner_removal_required"'
want_out "entry '*.pyc'"
want_ref "$ORIGIN" refs/heads/feature
[ -e "$HEAD_WT" ] && ok || bad "head worktree removed despite a bad base file"

SCENARIO="ambiguous suffix ref stops the leased deletion"
setup_same merge
git --git-dir="$ORIGIN" update-ref refs/heads/refs/heads/feature "$HEAD_OID"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP ambiguous-ref'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="a suffix-only decoy is not mistaken for head absence"
setup_same merge
git --git-dir="$ORIGIN" update-ref refs/heads/refs/heads/feature "$HEAD_OID"
git --git-dir="$ORIGIN" update-ref -d refs/heads/feature
printf '[{"number":8}]\n' >"$FIX/stacked.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP ambiguous-ref'
if grep -q -- 'pr edit 8' "$FIX/calls.log"; then bad "decoy path retargeted a stack"
else ok; fi

SCENARIO="a shared head in another target repository stops deletion"
setup_same merge
jq '.data.repository.object.associatedPullRequests.pageInfo =
  {hasNextPage:true,endCursor:"first-page"}' \
  "$FIX/associated.json" >"$FIX/associated.more"
jq -n --arg oid "$HEAD_OID" \
  '{data:{repository:{object:{associatedPullRequests:{
    pageInfo:{hasNextPage:false,endCursor:"second-page"},
    nodes:[{number:7,state:"OPEN",headRefName:"feature",headRefOid:$oid,
      baseRepository:{nameWithOwner:"acme/other"},
      headRepository:{nameWithOwner:"acme/repo"}}]}}}}}' \
  >>"$FIX/associated.more"
mv "$FIX/associated.more" "$FIX/associated.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP shared-head'
want_ref "$ORIGIN" refs/heads/feature
if grep -q -- 'api graphql --hostname github.invalid --paginate' "$FIX/calls.log"; then ok
else bad "shared-head lookup was not exhaustive"; fi

SCENARIO="malformed network-wide consumer evidence stops deletion"
setup_same merge
jq '.data.repository.object.associatedPullRequests.nodes +=
  [{number:9,state:"OPEN",headRefName:"feature",headRefOid:"bad",
    baseRepository:{nameWithOwner:"acme/other"},
    headRepository:{nameWithOwner:"acme/repo"}}]' \
  "$FIX/associated.json" >"$FIX/associated.bad"
mv "$FIX/associated.bad" "$FIX/associated.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 4
want_out 'LOOKUP_FAILED shared-head'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="SCP-style inline credentials stop without trace exposure"
setup_same merge
git -C "$WORK" remote set-url origin \
  user:secret-token@github.invalid:acme/repo.git
if OUT=$(FIX="$FIX" PATH="$SHIMD:$PATH" bash -x "$SCRIPT" \
    --repo "github.invalid/acme/repo" --pr 7 --checkout "$WORK" \
    --base-remote origin --head-remote origin 2>"$FIX/stderr"); then
  RC=0
else
  RC=$?
fi
want_rc 2
want_out 'STOP credential-url'
want_ref "$ORIGIN" refs/heads/feature
if grep -q -- 'secret-token' "$FIX/stderr"; then bad "xtrace exposed inline credentials"
else ok; fi
case "$OUT" in *secret-token*) bad "the result exposed inline credentials" ;; *) ok ;; esac

SCENARIO="inline push credentials stop before remote deletion"
setup_same merge
git -C "$WORK" remote set-url --add --push origin \
  https://user:push-secret@github.invalid/acme/repo.git
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP credential-url'
want_ref "$ORIGIN" refs/heads/feature
case "$OUT" in *push-secret*) bad "the result exposed inline push credentials" ;; *) ok ;; esac
if grep -q -- 'push-secret' "$FIX/stderr"; then bad "stderr exposed inline push credentials"
else ok; fi

SCENARIO="pinned transports work without BASHPID"
setup_same merge
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup_without_bashpid
want_rc 0
want_out '"remote_branch":"deleted"'
want_no_ref "$ORIGIN" refs/heads/feature

SCENARIO="validated head fetch identity survives a remote config race"
setup_same merge
OTHER="$SCEN/other.git"
git clone -q --bare "$ORIGIN" "$OTHER"
SHIM_AUTH_URL=https://github.invalid/acme/repo.git
SHIM_OTHER_URL=https://github.invalid/acme/other.git
SHIM_ORIGIN="$ORIGIN"; SHIM_OTHER="$OTHER"
export SHIM_AUTH_URL SHIM_OTHER_URL SHIM_ORIGIN SHIM_OTHER
git -C "$WORK" remote add head "$SHIM_AUTH_URL"
git -C "$WORK" remote set-url --push head "$SHIM_AUTH_URL"
cat >"$SHIMD/git" <<'GIT'
#!/usr/bin/env bash
if [ "$1" = remote ] && [ "$2" = get-url ] && [ "$3" = -- ] \
    && [ "$4" = head ]; then
  count=0
  [ ! -f "$FIX/head-url-count" ] || count=$(cat "$FIX/head-url-count")
  count=$((count + 1))
  printf '%s\n' "$count" >"$FIX/head-url-count"
  "$REAL_GIT" "$@" || exit
  if [ "$count" -eq 2 ]; then
    "$REAL_GIT" config remote.head.url "$SHIM_OTHER_URL" || exit
    "$REAL_GIT" config --replace-all remote.head.pushurl "$SHIM_OTHER_URL" || exit
  fi
  exit 0
fi
mapped=()
for arg in "$@"; do
  case "$arg" in
    "$SHIM_AUTH_URL") mapped+=("$SHIM_ORIGIN") ;;
    "$SHIM_OTHER_URL") mapped+=("$SHIM_OTHER") ;;
    *) mapped+=("$arg") ;;
  esac
done
exec "$REAL_GIT" "${mapped[@]}"
GIT
chmod +x "$SHIMD/git"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote head"
run_cleanup
rm "$SHIMD/git"
unset SHIM_AUTH_URL SHIM_OTHER_URL SHIM_ORIGIN SHIM_OTHER
want_rc 2
want_out 'STOP pushurl-mismatch'
want_ref "$ORIGIN" refs/heads/feature
want_ref "$OTHER" refs/heads/feature

SCENARIO="validated literal URL ignores later rewrite config"
setup_same merge
OTHER="$SCEN/other.git"
git clone -q --bare "$ORIGIN" "$OTHER"
SHIM_ORIGIN="$ORIGIN"; SHIM_OTHER="$OTHER"
export SHIM_ORIGIN SHIM_OTHER
git -C "$WORK" remote add head "$SHIM_ORIGIN"
cat >"$SHIMD/git" <<'GIT'
#!/usr/bin/env bash
if [ "$1" = ls-remote ] && [ ! -e "$FIX/url-rewrite-raced" ]; then
  : >"$FIX/url-rewrite-raced"
  "$REAL_GIT" config "url.$SHIM_OTHER.insteadOf" "$SHIM_ORIGIN" || exit
  "$REAL_GIT" config "url.$SHIM_OTHER.pushInsteadOf" "$SHIM_ORIGIN" || exit
fi
exec "$REAL_GIT" "$@"
GIT
chmod +x "$SHIMD/git"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote head"
run_cleanup
rm "$SHIMD/git"
unset SHIM_ORIGIN SHIM_OTHER
want_rc 0
want_no_ref "$ORIGIN" refs/heads/feature
want_ref "$OTHER" refs/heads/feature

SCENARIO="a lease race preserves the moved remote head"
setup_same merge
MOVED_OID=$(git --git-dir="$ORIGIN" rev-parse refs/heads/main)
HOOK="$(git -C "$WORK" rev-parse --absolute-git-dir)/hooks/pre-push"
printf '#!/bin/sh\ngit --git-dir="%s" update-ref refs/heads/feature "%s"\n' \
  "$ORIGIN" "$MOVED_OID" >"$HOOK"
chmod +x "$HOOK"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP lease-failed'
want_ref "$ORIGIN" refs/heads/feature
[ "$(git --git-dir="$ORIGIN" rev-parse refs/heads/feature)" = "$MOVED_OID" ] && ok \
  || bad "lease race did not preserve the moved head"

SCENARIO="a post-merge hook cannot falsify a completed resync"
setup_same merge
git -C "$WORK" switch -q main
git -C "$WORK" reset -q --hard HEAD^
git -C "$WORK" switch -q feature
HOOK="$(git -C "$WORK" rev-parse --absolute-git-dir)/hooks/post-merge"
printf '#!/bin/sh\ngit reset -q --hard HEAD^\n' >"$HOOK"
chmod +x "$HOOK"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP resync-changed'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="prune ignores a destructive configured fetch refspec"
setup_same merge
git -C "$WORK" config --unset-all remote.origin.fetch
git -C "$WORK" config --add remote.origin.fetch '+refs/cleanup/*:refs/heads/*'
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_ref "$WORK/.git" refs/heads/main
[ "$(git -C "$WORK" symbolic-ref -q HEAD)" = refs/heads/main ] && ok \
  || bad "safe prune left HEAD dangling"

SCENARIO="overlapping remote namespaces stop before base fetch"
setup_same merge
MERGED_OID=$(git --git-dir="$ORIGIN" rev-parse refs/heads/main)
git --git-dir="$ORIGIN" update-ref refs/heads/fork/main "$MERGED_OID"
git -C "$WORK" branch fork/main "$MERGED_OID"
ON_BASE_CONFIG="$SCEN/on-base.config"
printf '[remote "origin/fork"]\n\turl = %s\n' "$ORIGIN" >"$ON_BASE_CONFIG"
git -C "$WORK" config includeIf.onbranch:fork/main.path "$ON_BASE_CONFIG"
git -C "$WORK" update-ref refs/remotes/origin/fork/main "$HEAD_OID"
jq '.baseRefName = "fork/main"' "$FIX/pr.json" >"$FIX/pr.base"
mv "$FIX/pr.base" "$FIX/pr.json"
if git -C "$WORK" remote | grep -qxF origin/fork; then
  bad "onbranch remote was visible before landing"
else
  ok
fi
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 2
want_out 'STOP remote-namespace'
want_ref "$WORK/.git" refs/remotes/origin/fork/main
want_ref "$ORIGIN" refs/heads/feature
git -C "$WORK" config --unset-all includeIf.onbranch:fork/main.path
run_cleanup
want_rc 0
want_out '"remote_branch":"deleted"'

SCENARIO="case-folding remote namespaces stop scoped prune"
setup_same merge
REF_ROOT="$(git -C "$WORK" rev-parse --absolute-git-dir)/refs/remotes"
PROBE=$(mktemp -d "$REF_ROOT/.case-probe.XXXXXX")
touch "$PROBE/origin" "$PROBE/Origin"
if [ "${FORCE_CASE_FOLD_SKIP:-}" != 1 ] \
    && [ "$PROBE/origin" -ef "$PROBE/Origin" ]; then
  rm -rf -- "$PROBE"
  git -C "$WORK" config remote.Origin.url "$ORIGIN"
  git -C "$WORK" update-ref refs/remotes/Origin/keep "$HEAD_OID"
  RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
  run_cleanup
  want_rc 2
  want_out 'STOP remote-namespace'
  want_ref "$WORK/.git" refs/remotes/Origin/keep
else
  rm -rf -- "$PROBE"
  skip=$((skip + 1))
  echo "SKIP: case-folding remote namespace fixture requires a folding filesystem" >&2
fi

SCENARIO="auto-deleted head still retargets a same-repo stack"
setup_same merge
git --git-dir="$ORIGIN" update-ref -d refs/heads/feature
printf '[{"number":8}]\n' >"$FIX/stacked.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_out '"consumers":"retargeted:1"'
if grep -qE -- 'pr edit 8 .*--base=main|pr edit 8 .*--base main' "$FIX/calls.log"; then ok
else bad "stacked PR was not retargeted"; fi

SCENARIO="failed stack retarget preserves the remote branch"
setup_same merge
printf '[{"number":8}]\n' >"$FIX/stacked.json"
GH_EDIT_RC=1
export GH_EDIT_RC
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
unset GH_EDIT_RC
want_rc 2
want_out 'STOP stacked-retarget'
want_ref "$ORIGIN" refs/heads/feature

SCENARIO="fork PR deletes the fork remote only"
setup_same merge
FORK="$SCEN/fork.git"
git init -q --bare "$FORK"
git -C "$SEED" push -q "$FORK" "$HEAD_OID:refs/heads/feature"
git -C "$WORK" remote add fork "$FORK"
git -C "$WORK" fetch -q fork
git -C "$WORK" switch -q main
git -C "$WORK" branch -f feature fork/feature
git -C "$WORK" switch -q feature
git --git-dir="$ORIGIN" update-ref -d refs/heads/feature
reset_forge
write_repo_facts acme/base >"$FIX/repo-base.json"
write_repo_facts acme/fork >"$FIX/repo-head.json"
write_pr acme/base acme/fork feature "$HEAD_OID" true >"$FIX/pr.json"
RUN_REPO=acme/base; HEAD_REMOTE_ARG="--head-remote fork"
run_cleanup
want_rc 0
want_no_ref "$FORK" refs/heads/feature
want_ref "$ORIGIN" refs/heads/main

SCENARIO="fork default branch is never a deletion target"
setup_same merge
FORK="$SCEN/fork.git"
git init -q --bare "$FORK"
git -C "$SEED" push -q "$FORK" "$HEAD_OID:refs/heads/feature"
git -C "$WORK" remote add fork "$FORK"
git -C "$WORK" fetch -q fork
reset_forge
write_repo_facts acme/base >"$FIX/repo-base.json"
write_repo_facts acme/fork | jq '.default_branch = "feature"' >"$FIX/repo-head.json"
write_pr acme/base acme/fork feature "$HEAD_OID" true >"$FIX/pr.json"
RUN_REPO=acme/base; HEAD_REMOTE_ARG="--head-remote fork"
run_cleanup
want_rc 2
want_out 'STOP name-collision'
want_ref "$FORK" refs/heads/feature

SCENARIO="an option-shaped head is cleaned without option confusion"
SCEN="$TMP/scen-option"; ORIGIN="$SCEN/origin.git"
SEED="$SCEN/seed"; WORK="$SCEN/work"
mkdir -p "$SCEN"
git init -q --bare "$ORIGIN"
git init -q "$SEED"
git -C "$SEED" config user.name Test
git -C "$SEED" config user.email test@example.invalid
echo base >"$SEED/file"
git -C "$SEED" add file
git -C "$SEED" commit -qm base
git -C "$SEED" branch -M main
git -C "$SEED" remote add origin "$ORIGIN"
git -C "$SEED" push -q -u origin main
git --git-dir="$ORIGIN" symbolic-ref HEAD refs/heads/main
git -C "$SEED" switch -q --detach main
echo option >>"$SEED/file"
git -C "$SEED" commit -qam option
HEAD_OID=$(git -C "$SEED" rev-parse HEAD)
git -C "$SEED" update-ref refs/heads/-x "$HEAD_OID"
git -C "$SEED" push -q origin refs/heads/-x:refs/heads/-x
git -C "$SEED" switch -q main
git -C "$SEED" merge -q --no-ff refs/heads/-x -m merged
git -C "$SEED" push -q origin main
git clone -q "$ORIGIN" "$WORK"
git -C "$WORK" update-ref refs/heads/-x "$HEAD_OID"
git -C "$WORK" config branch.-x.remote origin
git -C "$WORK" config branch.-x.merge refs/heads/-x
git -C "$WORK" switch -q -- -x
reset_forge
write_pr acme/repo acme/repo -x "$HEAD_OID" false >"$FIX/pr.json"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup
want_rc 0
want_no_ref "$ORIGIN" refs/heads/-x
if git -C "$WORK" show-ref --verify --quiet refs/heads/-x; then
  bad "option-shaped local branch survived"
else ok; fi

# ---- git fetch failures ----

# FETCH_SHIM fails each git fetch whose arguments contain the first line
# of $FIX/git-fetch-fail, writing $FIX/git-fetch-stderr and exiting 128 as
# git does. A second line caps how many matching calls fail (absent: all);
# with $FIX/git-fetch-fake-ok, a matching call past the cap writes the same
# stderr and exits 0 without fetching. $FIX/git-fetch-calls counts the
# matching calls, and $FIX/git-fetch-env lists any git trace variable a
# matching call saw. With $FIX/git-ls-remote-fail, every ls-remote fails.
# Every other git command runs the real git. A fetch is matched anywhere
# in the arguments because the prune fetch starts with -c.
FETCH_SHIM="$TMP/fetch-shim"
mkdir -p "$FETCH_SHIM"
{
  echo '#!/bin/bash'
  printf 'REAL_GIT=%q\n' "$REAL_GIT"
  cat <<'FETCHEOF'
case " $* " in
  *" fetch "*)
    if [ -f "$FIX/git-fetch-fail" ]; then
      { IFS= read -r match; IFS= read -r cap; } < "$FIX/git-fetch-fail"
      case " $* " in
        *"$match"*)
          n=$(( $(cat "$FIX/git-fetch-calls" 2>/dev/null || echo 0) + 1 ))
          echo "$n" > "$FIX/git-fetch-calls"
          env | grep -oE '^(GIT_TRACE[^=]*|GIT_CURL_VERBOSE)=' >> "$FIX/git-fetch-env"
          if [ -z "$cap" ] || [ "$n" -le "$cap" ]; then
            cat "$FIX/git-fetch-stderr" >&2; exit 128
          fi
          if [ -f "$FIX/git-fetch-fake-ok" ]; then
            cat "$FIX/git-fetch-stderr" >&2; exit 0
          fi
          ;;
      esac
    fi
    ;;
  *" ls-remote "*)
    [ ! -f "$FIX/git-ls-remote-fail" ] || exit 128
    ;;
esac
exec "$REAL_GIT" "$@"
FETCHEOF
} > "$FETCH_SHIM/git"
chmod +x "$FETCH_SHIM/git"
fetch_fail_fx() { # fetch_fail_fx <arg-text> <cap-or-empty> <stderr>
  rm -f "$FIX/git-fetch-calls" "$FIX/git-fetch-env" "$FIX/git-fetch-fake-ok" "$FIX/git-ls-remote-fail"
  printf '%s\n%s\n' "$1" "$2" > "$FIX/git-fetch-fail"
  printf '%s\n' "$3" > "$FIX/git-fetch-stderr"
}
fetch_fx_clear() { rm -f "$FIX"/git-fetch-* "$FIX/git-ls-remote-fail"; }
run_cleanup_fetch_shim() {
  local saved="$SHIMD"
  SHIMD="$SHIMD:$FETCH_SHIM"; run_cleanup; SHIMD="$saved"
}
want_fetch_calls() { # want_fetch_calls <count>: matching git fetch calls
  local n
  n=$(cat "$FIX/git-fetch-calls" 2>/dev/null || echo 0)
  [ "$n" -eq "$1" ] && ok || bad "$n matching git fetch calls, want $1"
}
want_no_out() { case "$OUT" in *"$1"*) bad "stdout has $1: $OUT" ;; *) ok ;; esac; }
want_err() { grep -qF -- "$1" "$FIX/stderr" && ok || bad "stderr lacks $1: $(tail -c 240 "$FIX/stderr")"; }
want_no_err() { if grep -qF -- "$1" "$FIX/stderr"; then bad "stderr has $1"; else ok; fi; }
result_json() { local l="${OUT##*$'\n'}"; l="${l#* }"; printf '%s' "${l#* }"; }
want_stderr_key() { # want_stderr_key <value>
  local got
  got=$(result_json | jq -j '.stderr // empty')
  [ "$got" = "$1" ] && ok || bad "stderr key is '$got', want '$1'"
}
BASE_FETCH="refs/heads/main:refs/remotes/origin/main"
PRUNE_FETCH='+refs/heads/*:refs/remotes/origin/*'
DNS_ERR="fatal: unable to access 'https://github.invalid/acme/repo.git/': Could not resolve host: github.invalid"
LEDGER_KEYS='["repo","pr","merge","head_branch","base_branch","head_repo","checkout","worktree","consumers","remote_branch","base_resync","local_branch","prune","closing_refs","incomplete_step","detail","stderr"]'

SCENARIO="a base resync fetch that keeps failing quotes git's error"
setup_same merge
fetch_fail_fx "$BASE_FETCH" "" "$DNS_ERR"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup_fetch_shim
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
want_stderr_key "$DNS_ERR"
want_fetch_calls 3
want_err 'merge-cleanup.sh: git fetch failed (attempt 1 of 3): fatal: unable to access'
want_err 'merge-cleanup.sh: git fetch failed (attempt 2 of 3)'
[ "$(result_json | jq -c 'keys_unsorted')" = "$LEDGER_KEYS" ] && ok \
  || bad "the ledger fields changed beyond an added stderr after detail: $OUT"
[ "$(result_json | jq -r '.incomplete_step + " " + .remote_branch')" = "base_resync not_started" ] && ok \
  || bad "the ledger dispositions changed: $OUT"
want_ref "$ORIGIN" refs/heads/feature
fetch_fx_clear

SCENARIO="a base resync fetch that fails twice then works completes"
setup_same merge
fetch_fail_fx "$BASE_FETCH" 2 "$DNS_ERR"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup_fetch_shim
want_rc 0
want_out 'OK cleanup'
want_out '"base_resync":"resynced"'
want_no_out '"stderr"'
want_fetch_calls 3
want_no_ref "$ORIGIN" refs/heads/feature
fetch_fx_clear

SCENARIO="a base fetch of a missing branch fails at once"
setup_same merge
fetch_fail_fx "$BASE_FETCH" "" "fatal: couldn't find remote ref main"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup_fetch_shim
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
want_stderr_key "fatal: couldn't find remote ref main"
want_fetch_calls 1
want_no_err 'git fetch failed'
fetch_fx_clear

SCENARIO="a failed head-worktree base fetch quotes git's error and keeps the worktree"
setup_same merge
venv_head_worktree
fetch_fail_fx "$BASE_FETCH" "" "fatal: Authentication failed for 'https://github.invalid/acme/repo.git/'"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup_fetch_shim
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
want_out '"worktree":"owner_removal_required"'
want_stderr_key "fatal: Authentication failed for 'https://github.invalid/acme/repo.git/'"
want_fetch_calls 1
[ -e "$HEAD_WT" ] && ok || bad "a failed base fetch still removed the head worktree"
want_ref "$ORIGIN" refs/heads/feature
fetch_fx_clear

SCENARIO="a failed prune fetch quotes git's error"
setup_same merge
fetch_fail_fx "$PRUNE_FETCH" "" "fatal: Authentication failed for 'https://github.invalid/acme/repo.git/'"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup_fetch_shim
want_rc 4
want_out 'LOOKUP_FAILED prune'
want_stderr_key "fatal: Authentication failed for 'https://github.invalid/acme/repo.git/'"
want_fetch_calls 1
want_no_ref "$ORIGIN" refs/heads/feature
fetch_fx_clear

SCENARIO="a fetch error that prints a URL's credentials quotes none, with tracing dropped"
setup_same merge
# Git's redirect error prints the asked-for URL with its userinfo, and the
# retry line quotes the first line, so the token is on both. A URL git
# can't parse is printed whole too, and its password may hold a raw slash
# or quote. merge-cleanup
# refuses a remote URL with credentials (STOP credential-url), so a shim
# stands in for git printing one.
fetch_fail_fx "$BASE_FETCH" "" "error: Unable to find abc under https://x:TESTTOKEN@github.invalid/acme/repo.git
fatal: unable to access 'https://x:TESTTOKEN/a'b@github.invalid/acme/repo.git/'
fatal: unable to update url base from redirection:
  asked for: https://x:TESTTOKEN@github.invalid/acme/repo.git/info/refs?service=git-upload-pack"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
GIT_TRACE=1 GIT_TRACE_CURL=1 GIT_TRACE_REDACT=0 GIT_CURL_VERBOSE=1 run_cleanup_fetch_shim
want_rc 4
want_out 'LOOKUP_FAILED base-fetch'
want_out 'asked for: https://github.invalid/acme/repo.git/info/refs'
want_out "unable to access 'https://github.invalid/acme/repo.git/'"
want_err 'git fetch failed (attempt 1 of 3): error: Unable to find abc under https://github.invalid/'
want_no_out TESTTOKEN
want_no_err TESTTOKEN
[ ! -s "$FIX/git-fetch-env" ] && ok \
  || bad "a fetch ran with git tracing on: $(tr '\n' ' ' < "$FIX/git-fetch-env")"
fetch_fx_clear

SCENARIO="a successful fetch's output never reaches a later lookup failure"
setup_same merge
# The fake fetch writes git's progress lines and succeeds; the head read
# after it fails, so its LOOKUP_FAILED must carry no excerpt.
fetch_fail_fx "$BASE_FETCH" 0 "From $ORIGIN
 * branch            main       -> origin/main"
touch "$FIX/git-fetch-fake-ok" "$FIX/git-ls-remote-fail"
RUN_REPO=acme/repo; HEAD_REMOTE_ARG="--head-remote origin"
run_cleanup_fetch_shim
want_rc 4
want_out 'LOOKUP_FAILED ls-remote'
want_out '"base_resync":"resynced"'
want_no_out '"stderr"'
fetch_fx_clear

fi

echo "merge-cleanup orchestration: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
