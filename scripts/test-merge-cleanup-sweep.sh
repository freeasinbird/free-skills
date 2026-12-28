#!/usr/bin/env bash
# Validation matrix for skills/merge-cleanup/worktree-sweep.sh.
#
# Every fixture is real git. Each removal case asserts that both the directory
# and the `git worktree list` entry are gone; each keep case asserts that both
# remain. Cases marked "discriminating" were run against degraded copies of
# the sweep and fail against them: one that trusts git's own refusal (status
# without --ignored and no flag read; `git worktree remove` without --force
# deletes ignored and index-flagged files), one without the primary or the
# self rule, one that treats every ancestor branch as landed, one whose
# --remove-landed skips the landing-merge test, and one copy
# per guard the refute-first review added (nested worktree, submodule,
# nested repository, unreferenced detached HEAD, base branch, redirected
# worktree, inherited GIT_DIR). The disposables cases marked discriminating
# were run against copies without the clean-acceptance rule, with every
# ignored path disposable, without the nested-repository skip or its
# check-ignore, with one disposable per file, with the file read from the
# working tree, and with the pathspec and find code a review found unsafe;
# with the nested-repository probe asking about the repository's path, with
# or without its slash; skipping the check that a matched part is ignored or
# stopping at the first matching entry; reading a failed lookup as no
# entries; without --full-tree, the NUL-check reader's status, or the
# per-prefix newline guard; refusing every path with a newline; comparing
# through a pipe; matching any part named .DS_Store, or skipping that rule
# under --remove-head; reading a file under --remove-head; dropping a last
# line without a newline; stripping a carriage return; accepting a
# non-regular file; reading a comment as an entry, or skipping comments
# before the whitespace check; applying the .DS_Store rule before the
# entries; and without the NUL check. The newline case discriminates by construction, as in the
# inventory matrix. The large-listing cases were run against the sweep
# before --ignored=matching and subshell-free escaping, and the
# empty-directory case against a copy that lists every ignored dir/ record.
# The --disposables-at cases were run against the sweep at 1f6f0c5, which
# rejects the flag, and against copies that keep the reader's mode gate,
# read origin/HEAD's file instead, read the head's file, or skip the test
# that the resolved commit is the oid given.
# The own-* cases were run against copies without the own-* rule, without
# its repository test, and without its read of the file. No case separates
# its source-and-pattern check, which the file check always precedes.
# The worktree-ref and post-HEAD reflog cases were run against the sweep at
# fabd2ed, which removes worktrees holding refs/worktree/*, refs/bisect/*, or
# post-HEAD unreferenced reflog commits.
# The bare-repository and .GIT cases were run against the pre-#437 sweep at
# fabd2ed (-name .git only) and against own_star_ignored() without its bare
# and case-variant .git guards.
# The former-head forge-proof cases test --repo validation, remote inference,
# GraphQL PR and timeline pagination, OID validation, caching across pass 1
# and pass 2 rechecks, and fail-closed handling of offline/error/malformed
# responses against an offline gh shim that applies the script's own --jq.
#
# Usage: test-merge-cleanup-sweep.sh
# Exit codes: 0 all passed, 1 a case failed.
set -u
export DELEGATION_SHIM="$(cd "$(dirname "$0")" && pwd)/fixtures/delegation-api.sh"
export REPO

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SUT="$ROOT/skills/merge-cleanup/worktree-sweep.sh"
# Physical path: git reports worktrees by their resolved path, and macOS's
# temporary directory sits behind the /var -> /private/var symlink.
TMP=$(mktemp -d) && TMP=$(cd "$TMP" && pwd -P) && [ -n "$TMP" ] || exit 1
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t \
  GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
# No global excludes file: a developer's own ignore of .DS_Store would turn
# the untracked-.DS_Store case into an ignored one.
export GIT_CONFIG_GLOBAL=/dev/null XDG_CONFIG_HOME="$TMP/xdg"

PASS=0
FAIL=0
SCEN=""
NAME=""

G() { local d="$1"; shift; git -C "$d" "$@" >/dev/null 2>&1; }

# scenario <name>: a repo on main whose origin/HEAD names origin/main, with
# branch feat one commit ahead and checked out in a linked worktree at $WT.
scenario() {
  NAME="$1"
  SCEN=$(mktemp -d "$TMP/scen.XXXXXX")
  REPO="$SCEN/repo"
  WT="$SCEN/wt"
  git init -q -b main "$REPO"
  printf 'a\n' > "$REPO/a.txt"
  printf '.env\n' > "$REPO/.gitignore"
  G "$REPO" add .
  G "$REPO" commit -m seed
  sync_origin
  G "$REPO" worktree add -b feat "$WT"
  printf 'f\n' > "$WT/f.txt"
  G "$WT" add .
  G "$WT" commit -m "feat work"
}

sync_origin() { # point origin/main at main, and origin/HEAD at origin/main
  G "$REPO" update-ref refs/remotes/origin/main refs/heads/main
  G "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}

land() { # land <branch>: merge it into main with a merge commit, as a PR lands
  G "$REPO" merge --no-ff -m "Merge $1 (#1)" "$1"
  sync_origin
}

mkdir "$TMP/ownership"
cat > "$TMP/ownership/gh" <<'GH'
#!/usr/bin/env bash
. "$DELEGATION_SHIM" "$REPO" "$@"
case "$*" in
  *graphql*) echo '{"data":{"repository":{"pullRequests":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}' | jq -r "${!#}" ;;
  *) exit 1 ;;
esac
GH
chmod +x "$TMP/ownership/gh"

run() { # run <args...>: run the sweep from the primary checkout
  if [ "${1:-}" = --remove-landed ]; then
    set -- "$@" --repo github.invalid/acme/app
  fi
  OUT=$(cd "$REPO" && PATH="$TMP/ownership:$PATH" "$SUT" "$@" 2>&1)
  RC=$?
}

ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $NAME: $1"; }

want_rc() {
  if [ "$RC" -eq "$1" ]; then ok; else bad "exit $RC, wanted $1 (got: $OUT)"; fi
}
want_out() {
  case "$OUT" in
    *"$1"*) ok ;;
    *) bad "output lacks '$1' (got: $OUT)" ;;
  esac
}

listed() { # listed <path>: is <path> a `git worktree list` entry?
  local field
  while IFS= read -r -d '' field; do
    [ "$field" = "worktree $1" ] && return 0
  done < <(git -C "$REPO" worktree list --porcelain -z)
  return 1
}
want_kept() { # want_kept <path>
  if [ -d "$1" ] && listed "$1"; then ok; else bad "$1 was removed"; fi
}
want_removed() { # want_removed <path>
  if [ ! -e "$1" ] && ! listed "$1"; then ok; else bad "$1 is still there"; fi
}

# --- a merged worktree ---------------------------------------------------------

scenario "a merged clean worktree is reported, and only --remove removes it"
land feat
MERGE=$(git -C "$REPO" rev-parse main)
run
want_rc 0
want_out 'WORKTREE clean {"path":"'"$WT"'","branch":"refs/heads/feat"'
want_out "\"merge\":{\"oid\":\"$MERGE\",\"subject\":\"Merge feat (#1)\"}"
want_out '"reason":"dry run"'
want_out '"candidates":1,"clean":1,"dirty":0,"removed":0,"kept":1'
want_kept "$WT"
run --remove
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_out '"mode":"remove"'
want_out '"removed":1,"kept":0'
want_removed "$WT"
if git -C "$REPO" rev-parse --verify --quiet refs/heads/feat >/dev/null; then ok; else bad "the sweep deleted the branch"; fi

scenario "an unmerged branch is never a candidate"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE unmerged'
want_kept "$WT"

scenario "a fast-forwarded clean branch is a candidate with no landing merge"
G "$REPO" merge --ff-only feat
sync_origin
run --remove
want_rc 0
want_out '"merge":"none found"'
want_removed "$WT"

scenario "a dirty branch with no landing merge is kept even under --remove-dirty"
# A branch cut from the base tip with no commits yet looks exactly like a
# fast-forwarded one, and its uncommitted work is in progress.
G "$REPO" worktree add -b fresh "$SCEN/fresh"
printf 'wip\n' > "$SCEN/fresh/wip.txt"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$SCEN/fresh"'"'
want_out 'no landing merge was found'
want_kept "$SCEN/fresh"   # discriminating: an ancestor test alone removes it

scenario "a base given with --base is used instead of origin/HEAD"
G "$REPO" symbolic-ref -d refs/remotes/origin/HEAD
G "$REPO" branch release
G "$REPO" checkout -q release
G "$REPO" merge --no-ff -m "Merge feat into release" feat
G "$REPO" checkout -q main
run --base release
want_rc 0
want_out 'WORKTREE clean'
want_out '"base":"release"'
want_out '"subject":"Merge feat into release"'

scenario "no origin/HEAD and no --base stops before reading any worktree"
land feat
G "$REPO" symbolic-ref -d refs/remotes/origin/HEAD
run --remove
want_rc 2
want_out 'STOP no-base'
want_out '--base'
want_kept "$WT"

# --- a detached worktree -------------------------------------------------------

scenario "a detached worktree under land's template is a candidate"
G "$REPO" worktree add --detach "$SCEN/land-wt.Ab12Cd/wt" main
run --remove
want_rc 0
want_out "WORKTREE removed {\"path\":\"$SCEN/land-wt.Ab12Cd/wt\",\"branch\":\"detached\""
want_removed "$SCEN/land-wt.Ab12Cd/wt"

scenario "a dirty worktree under land's template is removed only with --remove-dirty"
G "$REPO" worktree add --detach "$SCEN/land-wt.Ab12Cd/wt" main
printf 'hook\n' > "$SCEN/land-wt.Ab12Cd/wt/hook-artifact.txt"
run --remove
want_rc 0
want_out '"untracked":["hook-artifact.txt"]'
want_kept "$SCEN/land-wt.Ab12Cd/wt"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE removed'
want_removed "$SCEN/land-wt.Ab12Cd/wt"

scenario "a detached worktree outside the template is never a candidate"
G "$REPO" worktree add --detach "$SCEN/other/wt" main
G "$REPO" worktree add --detach "$SCEN/land-wt.Ab12Cd/nested/wt" main
G "$REPO" worktree add --detach "$SCEN/land-wt.personal/wt" main
G "$REPO" worktree add --detach "$SCEN/land-wt.Ab12C/wt" main
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE detached-other {"path":"'"$SCEN/other/wt"'"'
want_out 'WORKTREE detached-other {"path":"'"$SCEN/land-wt.Ab12Cd/nested/wt"'"'
want_out 'WORKTREE detached-other {"path":"'"$SCEN/land-wt.personal/wt"'"'
want_out 'WORKTREE detached-other {"path":"'"$SCEN/land-wt.Ab12C/wt"'"'
want_kept "$SCEN/other/wt"
want_kept "$SCEN/land-wt.Ab12Cd/nested/wt"
want_kept "$SCEN/land-wt.personal/wt"   # discriminating: land-wt.?* removed it
want_kept "$SCEN/land-wt.Ab12C/wt"

# --- what removal would delete -------------------------------------------------

scenario "an untracked file makes a merged worktree dirty and is listed"
land feat
printf 'scratch\n' > "$WT/scratch.txt"
run --remove
want_rc 0
want_out 'WORKTREE dirty'
want_out '"untracked":["scratch.txt"]'
want_out 'dirty; --remove-dirty would delete the files listed'
want_kept "$WT"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE removed'
want_out '"mode":"remove-dirty"'
want_removed "$WT"

scenario "a modified file is listed as modified"
land feat
printf 'EDITED\n' > "$WT/a.txt"
run
want_rc 0
want_out '"modified":["a.txt"]'

scenario "an ignored file alone makes a worktree dirty"
land feat
printf 'secret\n' > "$WT/.env"
run --remove
want_rc 0
want_out 'WORKTREE dirty'
want_out '"ignored":[".env"]'
want_kept "$WT"   # discriminating: git worktree remove deletes it with exit 0

scenario "an assume-unchanged edit makes a worktree dirty"
land feat
G "$WT" update-index --assume-unchanged a.txt
printf 'EDITED\n' > "$WT/a.txt"
run --remove
want_rc 0
want_out 'WORKTREE dirty'
want_out '"flagged":["a.txt"]'
want_kept "$WT"   # discriminating: status shows nothing, and git removes it

scenario "a paused operation makes a worktree dirty"
land feat
( cd "$WT" && git rev-parse HEAD > "$(git rev-parse --git-path CHERRY_PICK_HEAD)" )
run --remove
want_rc 0
want_out 'WORKTREE dirty'
want_out '"operation":"CHERRY_PICK_HEAD"'
want_kept "$WT"

# --- never a candidate ---------------------------------------------------------

scenario "the primary checkout is never a candidate"
land feat
# Run from the linked worktree, so the primary is not also the worktree the
# command runs in: main is merged into origin/main, so only the primary rule
# keeps it.
OUT=$(cd "$WT" && "$SUT" --remove --remove-dirty 2>&1); RC=$?
want_rc 0
want_out 'WORKTREE primary {"path":"'"$REPO"'"'
want_kept "$REPO"   # discriminating
if [ -f "$REPO/a.txt" ]; then ok; else bad "the primary checkout lost files"; fi

scenario "the worktree the command runs in is never a candidate"
land feat
OUT=$(cd "$WT" && "$SUT" --remove 2>&1); RC=$?
want_rc 0
want_out 'WORKTREE self {"path":"'"$WT"'"'
want_kept "$WT"   # discriminating

scenario "a locked worktree is never a candidate"
land feat
G "$REPO" worktree lock "$WT"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE locked'   # discriminating: without the field, git refuses and the run stops
want_kept "$WT"

scenario "a worktree whose directory is gone is reported, not pruned"
land feat
rm -rf "$WT"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE prunable'
if listed "$WT"; then ok; else bad "the sweep pruned the entry"; fi

scenario "a branch ref that no longer resolves is never a candidate"
land feat
G "$REPO" update-ref -d refs/heads/feat
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE unresolved-branch'
want_kept "$WT"

scenario "a worktree that holds another registered worktree is never a candidate"
land feat
G "$REPO" worktree add -b wip "$WT/nested"
printf 'work\n' > "$WT/nested/work.txt"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-worktree {"path":"'"$WT"'"'
want_kept "$WT"   # discriminating: --force on $WT deletes the nested work
if [ -f "$WT/nested/work.txt" ]; then ok; else bad "the nested worktree lost its files"; fi

scenario "a worktree that holds a populated submodule is never a candidate"
git -C "$SCEN" init -q -b main sub
printf 's\n' > "$SCEN/sub/s.txt"
G "$SCEN/sub" add .
G "$SCEN/sub" commit -m sub
G "$WT" -c protocol.file.allow=always submodule add "$SCEN/sub" sub
G "$WT" commit -m "add sub"
# An unpushed submodule commit, hidden from status by ignore = all.
printf 'only here\n' > "$WT/sub/new.txt"
G "$WT/sub" add .
G "$WT/sub" commit -m "only in this worktree"
G "$WT" config -f .gitmodules submodule.sub.ignore all
G "$WT" commit -am "ignore sub"
land feat
printf 'junk\n' > "$WT/junk"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-submodule'
want_kept "$WT"   # discriminating: --force deletes the submodule's repository

scenario "a deinitialized submodule's repository still keeps its worktree"
git -C "$SCEN" init -q -b main sub
printf 's\n' > "$SCEN/sub/s.txt"
G "$SCEN/sub" add .
G "$SCEN/sub" commit -m sub
G "$WT" -c protocol.file.allow=always submodule add "$SCEN/sub" sub
G "$WT" commit -m "add sub"
printf 'only here\n' > "$WT/sub/new.txt"
G "$WT/sub" add .
G "$WT/sub" commit -m "only in this worktree"
# deinit empties the checkout, so only the worktree's modules/ holds the commit.
G "$WT" submodule deinit -f sub
land feat
printf 'junk\n' > "$WT/junk"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-submodule'
want_kept "$WT"   # discriminating: --force deletes the submodule's repository

scenario "an untracked nested repository keeps its worktree"
land feat
git -C "$WT" init -q -b main nested
printf 'n\n' > "$WT/nested/n.txt"
G "$WT/nested" add .
G "$WT/nested" commit -m "only in the nested repository"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: --force deletes the nested repository

scenario "a repository nested inside an ignored directory keeps its worktree"
land feat
printf 'vendor/\n' > "$WT/.gitignore"
mkdir -p "$WT/vendor"
git -C "$WT/vendor" init -q -b main lib
printf 'l\n' > "$WT/vendor/lib/l.txt"
G "$WT/vendor/lib" add .
G "$WT/vendor/lib" commit -m "only in the ignored repository"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: status names only vendor/

scenario "an untracked bare repository keeps its worktree"
land feat
git init -q --bare "$WT/store.git"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/store.git"
want_kept "$WT"   # discriminating: -name .git missed bare repositories

scenario "a bare repository without a .git suffix keeps its worktree"
land feat
git init -q --bare "$WT/backup"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/backup"
want_kept "$WT"   # discriminating: -name .git missed bare repositories

scenario "a reftable bare repository keeps its worktree"
land feat
git init -q --bare --ref-format=reftable "$WT/reftable.git"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/reftable.git"
want_kept "$WT"   # discriminating: -name .git missed reftable bare repositories
rm -rf "$WT/reftable.git/refs"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/reftable.git"
want_kept "$WT"   # also works when only reftable/ exists without a stub refs/

scenario "a bare repository inside an undeclared ignored directory keeps its worktree"
land feat
printf 'vendor/\n' > "$WT/.gitignore"
mkdir -p "$WT/vendor"
git init -q --bare "$WT/vendor/store.git"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/vendor/store.git"
want_kept "$WT"   # discriminating: -name .git missed bare repositories

scenario "an untracked .GIT repository keeps its worktree, even with unreadable objects"
land feat
git -C "$WT" init -q -b main nested
printf 'n\n' > "$WT/nested/n.txt"
G "$WT/nested" add .
G "$WT/nested" commit -m "only in the .GIT repository"
mv "$WT/nested/.git" "$WT/nested/.tmpgit"
mv "$WT/nested/.tmpgit" "$WT/nested/.GIT"
chmod 000 "$WT/nested/.GIT/objects"
run --remove --remove-dirty
chmod 755 "$WT/nested/.GIT/objects"
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/nested/.GIT"
want_kept "$WT"   # discriminating: -name .git missed .GIT and did not prune it

scenario "a .GIT file or symlink keeps its worktree"
land feat
mkdir -p "$WT/linked"
printf 'gitdir: /nowhere\n' > "$WT/linked/.GIT"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/linked/.GIT"
want_kept "$WT"   # discriminating: -name .git missed .GIT gitfiles
rm -rf "$WT/linked"
mkdir -p "$WT/sym"
ln -s /nowhere "$WT/sym/.GiT"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/sym/.GiT"
want_kept "$WT"   # discriminating: -name .git missed case-variant .git symlinks

scenario "a .GIT repository inside an undeclared ignored directory keeps its worktree"
land feat
printf 'vendor/\n' > "$WT/.gitignore"
mkdir -p "$WT/vendor"
git -C "$WT/vendor" init -q -b main lib
mv "$WT/vendor/lib/.git" "$WT/vendor/lib/.tmpgit"
mv "$WT/vendor/lib/.tmpgit" "$WT/vendor/lib/.GIT"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/vendor/lib/.GIT"
want_kept "$WT"   # discriminating: -name .git missed .GIT inside ignored dirs

scenario "plain HEAD files do not trigger holds-repository or hide later repositories"
printf 'ref: refs/heads/main\n' > "$WT/HEAD"
mkdir -p "$WT/docs" "$WT/fake/objects" "$WT/fake/refs"
printf 'ref: refs/heads/main\n' > "$WT/docs/HEAD"
printf 'not a git head\n' > "$WT/fake/HEAD"
: > "$WT/fake/objects/keep"
: > "$WT/fake/refs/keep"
G "$WT" add HEAD docs/HEAD fake/HEAD fake/objects/keep fake/refs/keep
G "$WT" commit -m "add non-repository HEAD files"
land feat
run --remove
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"

scenario "a non-repository HEAD file does not stop finding a later nested repository"
land feat
mkdir -p "$WT/a"
printf 'plain head\n' > "$WT/a/HEAD"
git -C "$WT" init -q -b main z/nested
printf 'z\n' > "$WT/z/nested/z.txt"
G "$WT/z/nested" add .
G "$WT/z/nested" commit -m "only here"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/z/nested/.git"
want_kept "$WT"

scenario "a detached land-wt HEAD that no ref holds is dirty, not clean"
G "$REPO" worktree add --detach "$SCEN/land-wt.Ab12Cd/wt" main
printf 'x\n' > "$SCEN/land-wt.Ab12Cd/wt/x.txt"
G "$SCEN/land-wt.Ab12Cd/wt" add .
G "$SCEN/land-wt.Ab12Cd/wt" commit -m "nowhere else"
ORPHAN=$(git -C "$SCEN/land-wt.Ab12Cd/wt" rev-parse HEAD)
run --remove
want_rc 0
want_out "\"unreferenced_head\":\"$ORPHAN\""
want_kept "$SCEN/land-wt.Ab12Cd/wt"   # discriminating: plain --remove orphans it

scenario "the base branch's own worktree is never a candidate"
land feat
G "$REPO" checkout -q --detach
G "$REPO" worktree add "$SCEN/main-wt" main
run --remove
want_rc 0
want_out 'WORKTREE base-branch {"path":"'"$SCEN/main-wt"'"'
want_kept "$SCEN/main-wt"

scenario "the base branch's worktree is found under a remote whose name holds a slash"
land feat
G "$REPO" checkout -q --detach
G "$REPO" worktree add "$SCEN/main-wt" main
# One remote only: with up beside up/stream, this case failed on CI's git 2.55.
G "$REPO" remote add up/stream "$SCEN/none" || bad "git refused the remote name up/stream"
G "$REPO" update-ref refs/remotes/up/stream/main refs/heads/main
run --remove --base up/stream/main
want_rc 0
want_out 'WORKTREE base-branch {"path":"'"$SCEN/main-wt"'"'
want_kept "$SCEN/main-wt"   # discriminating: stripping up/ judged it stream/main

scenario "a worktree git resolves elsewhere is never a candidate"
land feat
mkdir "$SCEN/decoy"
G "$REPO" config extensions.worktreeConfig true
G "$WT" config --worktree core.worktree "$SCEN/decoy"
printf 'secret\n' > "$WT/.env"
run --remove
want_rc 0
want_out 'WORKTREE redirected'
want_kept "$WT"   # discriminating: the decoy reads clean and removal takes .env
if [ -f "$WT/.env" ]; then ok; else bad "the ignored file was deleted"; fi

scenario "an exported GIT_DIR does not point the reads at another index"
land feat
G "$WT" update-index --assume-unchanged a.txt
printf 'EDITED\n' > "$WT/a.txt"
OUT=$(cd "$REPO" && GIT_DIR="$REPO/.git" "$SUT" 2>&1); RC=$?
want_rc 0
want_out '"flagged":["a.txt"]'

# --- the recheck before each removal ------------------------------------------

# A git shim that, on the sweep's first removal, runs $SHIM_ACTION on whichever
# of $SHIM_A and $SHIM_B is not being removed, as a concurrent process would.
REAL_GIT=$(command -v git)
export REAL_GIT
shim() { # shim <action-body>: install the shim and the action for this scenario
  mkdir "$SCEN/bin"
  cat > "$SCEN/bin/git" <<'SHIM'
#!/usr/bin/env bash
if [ "$1" = worktree ] && [ "$2" = remove ] && [ ! -e "$SHIM_ONCE" ]; then
  : > "$SHIM_ONCE"
  case "${!#}" in "$SHIM_A") other="$SHIM_B" ;; *) other="$SHIM_A" ;; esac
  "$SHIM_ACTION" "$other"
fi
exec "$REAL_GIT" "$@"
SHIM
  printf '#!/usr/bin/env bash\n%s\n' "$1" > "$SCEN/action"
  chmod +x "$SCEN/bin/git" "$SCEN/action"
  export SHIM_ONCE="$SCEN/shim-ran" SHIM_A="$WT" SHIM_B="$SCEN/wt2" SHIM_ACTION="$SCEN/action"
}
run_shimmed() { # run_shimmed <args...>: run with the shim first on PATH
  local saved="$PATH"
  PATH="$SCEN/bin:$PATH"
  run "$@"
  PATH="$saved"
}

scenario "a candidate that turns dirty before its removal is kept and counted dirty"
G "$REPO" branch feat2 feat
land feat
G "$REPO" worktree add "$SCEN/wt2" feat2
shim 'printf "late\n" > "$1/late.txt"'
run_shimmed --remove
want_rc 0
want_out 'changed since the first pass and no longer authorized for removal'
want_out '"late.txt"'
# discriminating: the first-pass counts said clean:2, dirty:0
want_out '"candidates":2,"clean":1,"dirty":1,"removed":1,"kept":1'

scenario "a removal reports the branch the recheck found"
G "$REPO" branch feat2 feat
G "$REPO" branch spare main
land feat
G "$REPO" worktree add "$SCEN/wt2" feat2
shim '"$REAL_GIT" -C "$1" switch -q spare'
run_shimmed --remove
want_rc 0
want_out '"removed":2'
want_out '"branch":"refs/heads/spare"'   # discriminating: it reported feat or feat2

# --- path handling -------------------------------------------------------------

scenario "a worktree path ending in a newline is not confused with its sibling"
NL="$SCEN/wt"$'\n'
G "$REPO" worktree add -b nl "$NL"
land nl
printf 'unmerged\n' > "$WT/u.txt"
G "$WT" add .
G "$WT" commit -m "more feat work"
run --remove
want_rc 0
want_out 'WORKTREE removed {"path":"'"$SCEN"'/wt\n"'
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
# Discriminating: a line-wise read of the list strips the newline, so the
# sweep would judge or remove the sibling at $WT instead.
want_removed "$NL"
want_kept "$WT"

scenario "a quote, a backslash, a tab, and UTF-8 in a listed path are escaped"
printf '*.log\n' >> "$REPO/.git/info/exclude"
land feat
for p in 'a"b.log' 'c\d.log' "e"$'\t'"f.log" 'é.log'; do : > "$WT/$p"; done
run --remove
want_rc 0
want_out '"ignored":["a\"b.log","c\\d.log","e\tf.log","é.log"],"flagged":[]'
want_kept "$WT"

# --- the end-of-batch sweep (--remove-landed) ---------------------------------

scenario "a local mirror cannot prove absence of upstream delegation"
land feat
G "$REPO" remote add origin "$REPO"
OUT=$(cd "$REPO" && "$SUT" --remove-landed --base origin/main 2>&1)
RC=$?
want_rc 4
want_out 'LOOKUP_FAILED delegation'
want_kept "$WT"

scenario "an implicit origin could be a fork without the upstream assignment"
land feat
G "$REPO" remote add origin "$REPO"
OUT=$(cd "$REPO" && "$SUT" --remove-landed 2>&1)
RC=$?
want_rc 4
want_out 'LOOKUP_FAILED delegation'
want_kept "$WT"

scenario "--remove-landed removes a landed clean branch"
land feat
run --remove-landed
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_out '"mode":"remove-landed"'
want_out '"removed":1,"kept":0'
want_removed "$WT"

scenario "delegated cleanup stops --remove-landed and nothing else"
oid=$(printf 'format 1\ngeneration 3\nlanding standalone\ncleanup delegated freeside\n' | git -C "$REPO" hash-object -w --stdin)
G "$REPO" update-ref refs/land/delegation "$oid"
land feat
run --remove-landed
want_rc 2
want_out 'STOP cleanup-delegated {'
want_out '"removed":0'
want_kept "$WT"
run --remove
want_rc 0
want_removed "$WT"

scenario "--remove-landed keeps a fast-forwarded clean branch"
G "$REPO" merge --ff-only feat
sync_origin
run --remove-landed
want_rc 0
want_out 'WORKTREE clean {"path":"'"$WT"'"'
want_out '"merge":"none found"'
want_out 'clean, but no landing merge was found'
want_out '"mode":"remove-landed"'
want_kept "$WT"   # discriminating: a sweep that skips the landing-merge test removes it

scenario "--remove-landed keeps a clean branch cut from the base tip"
# A session that has created its worktree but not yet edited a file.
G "$REPO" worktree add -b fresh "$SCEN/fresh"
run --remove-landed
want_rc 0
want_out 'WORKTREE clean {"path":"'"$SCEN/fresh"'"'
want_out 'a session may be starting work in it'
want_kept "$SCEN/fresh"   # discriminating: a sweep that skips the landing-merge test removes it

scenario "--remove-landed keeps a landed dirty branch"
land feat
printf 'scratch\n' > "$WT/scratch.txt"
run --remove-landed
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"untracked":["scratch.txt"]'
want_out 'dirty; --remove-landed removes only clean worktrees'
want_kept "$WT"

scenario "--remove-landed keeps a clean detached land-wt worktree"
# A lander that starts after the batch's release works in one of these.
G "$REPO" worktree add --detach "$SCEN/land-wt.Ab12Cd/wt" main
run --remove-landed
want_rc 0
want_out 'WORKTREE clean {"path":"'"$SCEN/land-wt.Ab12Cd/wt"'","branch":"detached"'
want_out "left for the owner's sweep"
want_kept "$SCEN/land-wt.Ab12Cd/wt"   # discriminating: a sweep that skips the landing-merge test removes it

# --- disposables ---------------------------------------------------------------

disposables() { # disposables <line...>: commit .worktree-disposables on main and sync origin
  printf '%s\n' "$@" > "$REPO/.worktree-disposables"
  G "$REPO" add .worktree-disposables
  G "$REPO" commit -m "worktree disposables"
  sync_origin
}
commit_file() { # commit_file: commit .worktree-disposables as written, and sync origin
  G "$REPO" add .worktree-disposables
  G "$REPO" commit -m "worktree disposables"
  sync_origin
}
ignore() { # ignore <pattern...>: ignore in every worktree, without a commit
  local p
  for p in "$@"; do printf '%s\n' "$p" >> "$REPO/.git/info/exclude"; done
}

scenario "an ignored .DS_Store leaves a landed worktree clean without a file"
ignore .DS_Store
land feat
mkdir "$WT/sub"
: > "$WT/.DS_Store"
: > "$WT/sub/.DS_Store"
run
want_rc 0
want_out 'WORKTREE clean {"path":"'"$WT"'"'   # discriminating: the inventory's STOP dirty decides alone
want_out '"ignored":[],"flagged":[],"disposable":[".DS_Store","sub/.DS_Store"]'
want_out '"disposables":[]'   # the built-in rule is not listed
run --remove-landed
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"

scenario "an ignored .DS_Store directory is not built in"
ignore .DS_Store/
land feat
mkdir "$WT/.DS_Store"
printf 'mine\n' > "$WT/.DS_Store/note"
run --remove
want_rc 0
want_out 'WORKTREE dirty'
want_out '"ignored":[".DS_Store/"],"flagged":[],"disposable":[]'
want_kept "$WT"   # discriminating: matching any part named .DS_Store removes it

scenario "an untracked .DS_Store is never disposable"
land feat
: > "$WT/.DS_Store"
run --remove-landed
want_rc 0
want_out 'WORKTREE dirty'
want_out '"untracked":[".DS_Store"]'
want_kept "$WT"

scenario "an undeclared ignored file beside a .DS_Store keeps the worktree dirty"
ignore .DS_Store
land feat
: > "$WT/.DS_Store"
printf 'secret\n' > "$WT/.env"
run --remove-landed
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"ignored":[".env"],"flagged":[],"disposable":[".DS_Store"]'
want_kept "$WT"   # discriminating: a sweep that accepts any disposable removes it

scenario "without a file ignored build output keeps the worktree dirty"
ignore .build/
land feat
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
run --remove
want_rc 0
want_out 'WORKTREE dirty'
want_out '"ignored":[".build/"],"flagged":[],"disposable":[]'
want_out '"disposables":[]'
want_kept "$WT"

scenario "comments and blank lines in the file are skipped"
disposables '# SwiftPM build output' '' '.build/' '#notes/'
ignore .build/ notes/
land feat
mkdir "$WT/.build" "$WT/notes"
printf 'o\n' > "$WT/.build/obj.o"
printf 'mine\n' > "$WT/notes/todo"
run --remove
want_rc 0
want_out '"disposables":[".build/"]'
want_out '"ignored":["notes/"],"flagged":[],"disposable":[".build/"]'
want_kept "$WT"   # discriminating: reading a comment as an entry removes it

scenario "a file of comments alone declares nothing"
disposables '# Nothing here yet'
ignore .build/
land feat
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
run --remove
want_rc 0
want_out '"disposables":[]'
want_out 'WORKTREE dirty'
want_kept "$WT"

scenario "an empty file declares nothing"
: > "$REPO/.worktree-disposables"
commit_file
ignore .DS_Store .build/
land feat
mkdir "$WT/.build"
: > "$WT/.DS_Store"
printf 'o\n' > "$WT/.build/obj.o"
run --remove
want_rc 0
want_out '"disposables":[]'
want_out '"ignored":[".build/"],"flagged":[],"disposable":[".DS_Store"]'
want_kept "$WT"

scenario "a .DS_Store under a declared directory reports the directory"
disposables cache/
ignore cache/
land feat
mkdir -p "$WT/cache/sub"
printf 'a\n' > "$WT/cache/a"
: > "$WT/cache/sub/.DS_Store"
printf 'z\n' > "$WT/cache/z"
run --remove
want_rc 0
want_out '"disposable":["cache/"]'   # discriminating: the built-in rule first split the run
want_out 'WORKTREE removed'
want_removed "$WT"

scenario "a last line without a newline is read"
printf '.build/' > "$REPO/.worktree-disposables"
commit_file
ignore .build/
land feat
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
run --remove
want_rc 0
want_out '"disposables":[".build/"]'   # discriminating: read without || [ -n "$line" ] drops it
want_out 'WORKTREE removed'
want_removed "$WT"

scenario "a repository inside a declared ignored directory does not hold the worktree"
disposables .build/
ignore .build/
land feat
mkdir -p "$WT/.build/checkouts"
git -C "$WT/.build/checkouts" init -q -b main x
printf 'x\n' > "$WT/.build/checkouts/x/x.txt"
G "$WT/.build/checkouts/x" add .
G "$WT/.build/checkouts/x" commit -m "package checkout"
printf 'o\n' > "$WT/.build/obj.o"
run
want_rc 0
want_out 'WORKTREE clean {"path":"'"$WT"'"'   # discriminating: every nested .git held it
want_out '"disposable":[".build/"]'   # discriminating: one entry per prefix, not per file
want_out '"disposables":[".build/"]'
run --remove
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"   # plain git worktree remove takes the nested repository

scenario "a repository inside a declared directory that is not ignored still holds it"
disposables .build/
land feat
mkdir -p "$WT/.build/checkouts"
git -C "$WT/.build/checkouts" init -q -b main x
printf 'x\n' > "$WT/.build/checkouts/x/x.txt"
G "$WT/.build/checkouts/x" add .
G "$WT/.build/checkouts/x" commit -m "only here"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: --force deletes the untracked repository

scenario "an anchored entry matches only at the worktree root"
disposables app/.build/
ignore .build/
land feat
mkdir -p "$WT/app/.build" "$WT/other/app/.build"
printf 'o\n' > "$WT/app/.build/o"
printf 'o\n' > "$WT/other/app/.build/o"
run --remove
want_rc 0
want_out 'WORKTREE dirty'
want_out '"ignored":["other/app/.build/"],"flagged":[],"disposable":["app/.build/"]'
want_kept "$WT"

scenario "a directory-only entry does not match a file of that name"
disposables cache/
ignore cache
land feat
printf 'mine\n' > "$WT/cache"
run --remove
want_rc 0
want_out '"ignored":["cache"],"flagged":[],"disposable":[]'
want_kept "$WT"

scenario "a file only on a branch has no effect"
land feat
# The primary checkout, where the sweep runs, holds a file the base lacks.
G "$REPO" checkout -q -b record
printf '.build/\n' > "$REPO/.worktree-disposables"
G "$REPO" add .worktree-disposables
G "$REPO" commit -m "file off the base"
ignore .build/
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
run --remove
want_rc 0
want_out '"disposables":[]'
want_out 'WORKTREE dirty'
want_kept "$WT"   # discriminating: reading the working tree's file removes it

scenario "an untracked repository named like pathspec magic still holds its worktree"
disposables .build/
ignore /scratch/.build/
land feat
mkdir -p "$WT/:scratch"
git -C "$WT/:scratch" init -q -b main .build
printf 'x\n' > "$WT/:scratch/.build/x.txt"
G "$WT/:scratch/.build" add .
G "$WT/:scratch/.build" commit -m "only here"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: check-ignore read :scratch as magic and --force deleted it

# nested_repo <dir>: a repository with a commit found nowhere else, at <dir>
# in the worktree.
nested_repo() {
  mkdir -p "$WT/$1"
  git -C "$WT/$1" init -q -b main
  printf 'x\n' > "$WT/$1/x.txt"
  G "$WT/$1" add x.txt
  G "$WT/$1" commit -m "only here"
}

scenario "a repository at a declared directory whose contents alone are ignored still holds it"
disposables cache/
ignore 'cache/*'
land feat
nested_repo cache
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: check-ignore on cache/ with its slash answered ignored

scenario "a repository whose own .gitignore ignores everything still holds it"
disposables deps/
land feat
nested_repo deps/tool
printf '*\n!x.txt\n' > "$WT/deps/tool/.gitignore"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: with the slash, the nested .gitignore answered ignored

scenario "a repository at a declared directory whose own .gitignore holds * still holds it"
disposables cache/
land feat
nested_repo cache
printf '*\n' > "$WT/cache/.gitignore"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: accepting an own * without the repository test removes it

scenario "a bare repository at a declared directory whose own .gitignore holds * still holds it"
disposables cache/
land feat
git init -q --bare "$WT/cache"
printf '*\n' > "$WT/cache/.gitignore"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/cache"
want_kept "$WT"   # discriminating: -name .git and own_star_ignored() without is_bare_repo remove it

scenario "a .GIT repository at a declared directory whose own .gitignore holds * still holds it"
disposables cache/
land feat
nested_repo cache
mv "$WT/cache/.git" "$WT/cache/.tmpgit"
mv "$WT/cache/.tmpgit" "$WT/cache/.GIT"
printf '*\n' > "$WT/cache/.gitignore"
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/cache/.GIT"
want_kept "$WT"   # discriminating: -name .git and own_star_ignored() without has_dot_git remove it

scenario "bare and .GIT repositories inside a declared ignored directory stay disposable"
disposables .build/
ignore .build/
land feat
mkdir -p "$WT/.build/checkouts"
git init -q --bare "$WT/.build/store.git"
git -C "$WT/.build/checkouts" init -q -b main pkg
mv "$WT/.build/checkouts/pkg/.git" "$WT/.build/checkouts/pkg/.tmpgit"
mv "$WT/.build/checkouts/pkg/.tmpgit" "$WT/.build/checkouts/pkg/.GIT"
run
want_rc 0
want_out 'WORKTREE clean {"path":"'"$WT"'"'
want_out '"disposable":[".build/"]'
run --remove
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"

scenario "a repository an own * file re-includes with ! still holds it"
disposables cache/
land feat
mkdir -p "$WT/cache"
printf '*\n!sub\n' > "$WT/cache/.gitignore"
nested_repo cache/sub
run --remove --remove-dirty
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: trusting check-ignore's * without reading the file removes it

scenario "a repository inside a directory an own * ignores is disposable, as under .build/"
# A pip editable install from git checks the repository out under .venv/src/.
disposables .venv/
land feat
mkdir -p "$WT/.venv/src"
printf '*\n' > "$WT/.venv/.gitignore"
nested_repo .venv/src/pkg
run --remove --remove-dirty
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"

scenario "a declared directory ignored only by a * in its own .gitignore is disposable"
# Hypothesis writes .hypothesis/.gitignore holding *, and nothing else
# ignores the directory.
disposables .hypothesis/
land feat
mkdir -p "$WT/.hypothesis/examples/ab"
printf '*\n' > "$WT/.hypothesis/.gitignore"
printf 'x\n' > "$WT/.hypothesis/examples/ab/c"
run
want_rc 0
want_out 'WORKTREE clean {"path":"'"$WT"'"'   # discriminating: check-ignore without the slash kept it
want_out '"ignored":[],"flagged":[],"disposable":[".hypothesis/"]'
run --remove
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"

scenario "a nested uv .venv with no root rule is disposable"
disposables .venv/
land feat
mkdir -p "$WT/app/.venv/bin" "$WT/app/.venv/lib/python/site"
printf '*\n' > "$WT/app/.venv/.gitignore"
: > "$WT/app/.venv/pyvenv.cfg"
: > "$WT/app/.venv/bin/python"
: > "$WT/app/.venv/lib/python/site/mod.py"
run --remove
want_rc 0
want_out '"ignored":[],"flagged":[],"disposable":["app/.venv/"]'
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"

scenario "a path a ! line re-includes under an own * keeps the worktree dirty"
disposables .hypothesis/
land feat
mkdir -p "$WT/.hypothesis"
printf '*\n!keep\n' > "$WT/.hypothesis/.gitignore"
printf 'db\n' > "$WT/.hypothesis/db"
printf 'mine\n' > "$WT/.hypothesis/keep"
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"untracked":[".hypothesis/keep"]'
want_out '"disposable":[]'   # a ! line refuses the own-* rule
want_kept "$WT"

scenario "a pattern for a directory's contents outside it does not answer for it"
disposables cache/
ignore 'cache/*'
land feat
mkdir -p "$WT/cache"
printf 'o\n' > "$WT/cache/a.o"
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"ignored":["cache/a.o"],"flagged":[],"disposable":[]'
want_kept "$WT"   # no cache/.gitignore, so the file check refuses it

scenario "a repository in an ignored directory under a declared one that is not ignored still holds it"
disposables notes/
ignore notes/private/
land feat
nested_repo notes/private
run --remove-landed
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"   # discriminating: checking the repository's own directory removes it

scenario "ignored files under a declared directory that is not ignored keep the worktree"
disposables notes/
ignore notes/private/
land feat
mkdir -p "$WT/notes/private"
printf 'mine\n' > "$WT/notes/private/todo.md"
run --remove-landed
want_rc 0
want_out 'WORKTREE dirty'
want_out '"disposable":[]'
want_kept "$WT"   # discriminating: matching notes/ alone removed it

scenario "a bare repository under a declared directory that is not ignored holds it"
disposables notes/
ignore notes/private/
land feat
mkdir -p "$WT/notes/private"
git init -q --bare "$WT/notes/private/store.git"
run --remove-landed
want_rc 0
want_out 'WORKTREE holds-repository'
want_out "$WT/notes/private/store.git"
want_kept "$WT"   # discriminating: -name .git left it as WORKTREE dirty instead of holds-repository

scenario "a repository under the narrower of two declared directories is disposable"
disposables notes/ notes/private/
ignore notes/private/
land feat
nested_repo notes/private
run --remove
want_rc 0
want_out 'WORKTREE removed'
want_removed "$WT"   # discriminating: stopping at the first matching entry held it

scenario "a path holding a newline never reads another path's ignore answer"
disposables cache/
ignore 'aa*/' unused/cache/private/
land feat
mkdir -p "$WT/aa"$'\n'"unused/cache" "$WT/unused/cache/private"
printf 'x\n' > "$WT/aa"$'\n'"unused/cache/file"
printf 'mine\n' > "$WT/unused/cache/private/note"
run --remove-landed
want_rc 0
want_out 'WORKTREE dirty'
want_kept "$WT"   # discriminating: the newline-delimited cache matched unused/cache

scenario "a newline in a name under a declared directory leaves it disposable"
disposables build/
ignore build/
land feat
mkdir -p "$WT/build"
printf 'x\n' > "$WT/build/log"$'\n'"old"
run --remove
want_rc 0
want_out 'WORKTREE removed'
want_removed "$WT"   # discriminating: refusing any path with a newline kept it

scenario "an unreadable nested repository is still reported, not a failed read"
land feat
git -C "$WT" init -q -b main inner
chmod 000 "$WT/inner/.git/objects"
run --remove --remove-dirty
chmod 755 "$WT/inner/.git/objects"
want_rc 0
want_out 'WORKTREE holds-repository'
want_kept "$WT"

scenario "a bad file stops the run before any worktree is read"
land feat
for entry in '../x' '/abs' '.git/' 'a/.GIT' '*.pyc' 'a//b' '!keep' 'a\b' 'x/./y'; do
  NAME="a bad file stops the run: entry '$entry'"
  disposables .build/ "$entry"
  run --remove
  want_rc 2
  want_out 'STOP bad-record'
  want_out "line 2, entry"
  case "$OUT" in *WORKTREE*) bad "a worktree was judged" ;; *) ok ;; esac
  want_kept "$WT"
done
for line in ' x' 'x ' ' ' ' # note' '# note '; do
  NAME="a bad file stops the run: line '$line'"
  disposables .build/ "$line"
  run --remove
  want_rc 2
  want_out 'line 2 has a leading or trailing space'
  want_kept "$WT"   # discriminating: skipping comments first accepted '# note '
done
NAME="a bad file stops the run: a carriage return"
printf '.build/\r\n' > "$REPO/.worktree-disposables"
commit_file
run --remove
want_rc 2
want_out 'line 1 holds a carriage return'
want_kept "$WT"   # discriminating: a stripped CR read .build/ as the entry
NAME="a bad file stops the run: a carriage return on a comment line"
printf '# Build output\r\n.build/\n' > "$REPO/.worktree-disposables"
commit_file
run --remove
want_rc 2
want_out 'line 1 holds a carriage return'
want_kept "$WT"
NAME="a bad file stops the run: a symbolic link"
G "$REPO" rm -q .worktree-disposables
ln -s notes "$REPO/.worktree-disposables"
commit_file
run --remove
want_rc 2
want_out 'is not a regular file'
want_kept "$WT"   # discriminating: the link's blob, its target name, read as an entry
NAME="a bad file stops the run: a directory"
G "$REPO" rm -q .worktree-disposables
mkdir "$REPO/.worktree-disposables"
printf 'x\n' > "$REPO/.worktree-disposables/x"
commit_file
run --remove
want_rc 2
want_out 'is not a regular file'
want_kept "$WT"
G "$REPO" rm -q -r .worktree-disposables
G "$REPO" commit -m "drop the directory"
NAME="a bad file stops the run: run from a subdirectory"
disposables ../x
mkdir -p "$REPO/sub"
OUT=$(cd "$REPO/sub" && "$SUT" --remove 2>&1)
RC=$?
want_rc 2
want_out 'STOP bad-record'
want_kept "$WT"   # discriminating: ls-tree read sub/.worktree-disposables and found no file
NAME="a bad file stops the run: a file that cannot be read"
disposables .build/
blob=$(git -C "$REPO" rev-parse origin/main:.worktree-disposables)
mv "$REPO/.git/objects/${blob:0:2}/${blob:2}" "$SCEN/blob"
run --remove
mv "$SCEN/blob" "$REPO/.git/objects/${blob:0:2}/${blob:2}"
want_rc 4
want_out 'LOOKUP_FAILED record'
want_kept "$WT"   # discriminating: a failed read counted as no entries
for script in 'exit 1' 'cat; exit 1'; do
  NAME="a bad file stops the run: a NUL check whose reader runs '$script'"
  disposables ../x
  mkdir -p "$SCEN/tr"
  printf '#!/bin/sh\n%s\n' "$script" > "$SCEN/tr/tr"
  chmod +x "$SCEN/tr/tr"
  PATH="$SCEN/tr:$PATH" run --remove
  want_rc 4
  want_out 'LOOKUP_FAILED record'
  want_kept "$WT"   # discriminating: the reader's status was ignored
done
NAME="a bad file stops the run: a NUL byte before a long file"
{ printf 'zero\000\n'; head -c 1048576 /dev/zero | tr '\000' a; printf '\n'; } > "$REPO/.worktree-disposables"
commit_file
run --remove
want_rc 2
want_out 'holds a NUL byte'
want_kept "$WT"   # discriminating: cmp exited early and tr's broken pipe read as a failed read
NAME="a bad file stops the run: a NUL byte"
printf '.build/\nnotes\000x\n' > "$REPO/.worktree-disposables"
commit_file
run --remove
want_rc 2
want_out 'holds a NUL byte'
want_kept "$WT"   # discriminating: read drops the NUL or ends the line there, and accepts the entry

# --- refusals ------------------------------------------------------------------

# --- merge-cleanup's head removal (--remove-head) ----------------------------

scenario "--remove-head removes the clean worktree at the head, with no base test"
# feat is not merged into origin/main: the caller vouches for the oid.
TIP=$(git -C "$REPO" rev-parse feat)
G "$REPO" worktree add -b other "$SCEN/other"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_out '"mode":"remove-head"'
want_out '"removed":1,"kept":0'
case "$OUT" in *"$SCEN/other"* | *"WORKTREE primary"*) bad "printed a worktree on another branch" ;; *) ok ;; esac
want_removed "$WT"
want_kept "$SCEN/other"

scenario "--remove-head keeps a dirty head worktree"
TIP=$(git -C "$REPO" rev-parse feat)
printf 'secret\n' > "$WT/.env"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"ignored":[".env"]'
want_out 'not clean; --remove-head removes only a clean worktree'
want_kept "$WT"

scenario "--remove-head removes a worktree whose only ignored file is a .DS_Store"
TIP=$(git -C "$REPO" rev-parse feat)
ignore .DS_Store
: > "$WT/.DS_Store"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"   # discriminating: skipping the built-in rule under --remove-head keeps it

scenario "--remove-head reads no disposables file"
disposables .build/
ignore .build/
TIP=$(git -C "$REPO" rev-parse feat)
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out '"disposables":[]'
want_out 'WORKTREE dirty'
want_kept "$WT"   # discriminating: a copy that reads origin/main's file removes it

scenario "--remove-head applies the file at --disposables-at"
disposables .venv/
ignore .venv/
BASE=$(git -C "$REPO" rev-parse main)
TIP=$(git -C "$REPO" rev-parse feat)
mkdir "$WT/.venv"
printf 'x\n' > "$WT/.venv/pyvenv.cfg"
run --remove-head feat --head-oid "$TIP" --disposables-at "$BASE"
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_out '"disposable":[".venv/"]'
want_out "\"base_oid\":\"$BASE\",\"mode\":\"remove-head\",\"disposables\":[\".venv/\"]"
want_removed "$WT"   # discriminating: the code at 1f6f0c5 rejects the flag; a copy that keeps the reader's mode gate keeps it

scenario "--disposables-at reads its own commit, not origin/HEAD"
disposables .build/
OLD=$(git -C "$REPO" rev-parse main)
G "$REPO" rm -q .worktree-disposables
G "$REPO" commit -m "drop the disposables"
sync_origin
NEW=$(git -C "$REPO" rev-parse main)
ignore .build/
TIP=$(git -C "$REPO" rev-parse feat)
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
run --remove-head feat --head-oid "$TIP" --disposables-at "$NEW"
want_rc 0
want_out '"disposables":[]'
want_out 'WORKTREE dirty'
want_kept "$WT"
run --remove-head feat --head-oid "$TIP" --disposables-at "$OLD"
want_rc 0
want_out '"disposables":[".build/"]'
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"   # discriminating: a copy that reads origin/HEAD keeps it

scenario "--disposables-at at a commit without the file reads none, though origin/HEAD has one"
OLD=$(git -C "$REPO" rev-parse main)
disposables .build/
ignore .build/
TIP=$(git -C "$REPO" rev-parse feat)
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
run --remove-head feat --head-oid "$TIP" --disposables-at "$OLD"
want_rc 0
want_out '"disposables":[]'
want_out 'WORKTREE dirty'
want_kept "$WT"   # discriminating: a copy that reads origin/HEAD removes it

scenario "--remove-head never reads the head branch's own file"
printf '.build/\n' > "$WT/.worktree-disposables"
G "$WT" add .worktree-disposables
G "$WT" commit -m "head's own disposables"
ignore .build/
BASE=$(git -C "$REPO" rev-parse main)
TIP=$(git -C "$REPO" rev-parse feat)
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
run --remove-head feat --head-oid "$TIP" --disposables-at "$BASE"
want_rc 0
want_out '"disposables":[]'
want_out 'WORKTREE dirty'
want_kept "$WT"   # discriminating: a copy that reads the head or the worktree removes it

scenario "--remove-head stops on a bad file at --disposables-at before any worktree is read"
disposables .build/ '*.pyc'
BASE=$(git -C "$REPO" rev-parse main)
TIP=$(git -C "$REPO" rev-parse feat)
run --remove-head feat --head-oid "$TIP" --disposables-at "$BASE"
want_rc 2
want_out "STOP bad-record"
want_out ".worktree-disposables at $BASE line 2, entry '*.pyc'"
case "$OUT" in *WORKTREE*) bad "a worktree was judged" ;; *) ok ;; esac
want_kept "$WT"

scenario "--remove-head stops no-base when --disposables-at is not a local commit"
TIP=$(git -C "$REPO" rev-parse feat)
MISSING=$(printf 'not stored\n' | git -C "$REPO" hash-object --stdin)
run --remove-head feat --head-oid "$TIP" --disposables-at "$MISSING"
want_rc 2
want_out "STOP no-base"
want_out "--disposables-at $MISSING is not a local commit"
case "$OUT" in *WORKTREE*) bad "a worktree was judged" ;; *) ok ;; esac
want_kept "$WT"
# A ref named like an oid, or an annotated tag, peels to a commit with
# another name; only the named commit itself counts.
OIDLIKE=$(printf 'a%.0s' $(seq 64))
G "$REPO" branch "$OIDLIKE" main
G "$REPO" tag -a -m tagged base-tag main
TAG=$(git -C "$REPO" rev-parse refs/tags/base-tag)
for at in "$OIDLIKE" "$TAG"; do
  run --remove-head feat --head-oid "$TIP" --disposables-at "$at"
  want_rc 2
  want_out "STOP no-base"
  want_kept "$WT"   # discriminating: without the equality test both resolve
done

scenario "--remove-head keeps a branch that moved past the head"
TIP=$(git -C "$REPO" rev-parse feat)
printf 'g\n' > "$WT/g.txt"
G "$WT" add .
G "$WT" commit -m "after the merge"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out 'WORKTREE moved {"path":"'"$WT"'"'
want_out "not the merged head $TIP"
want_kept "$WT"

scenario "--remove-head keeps the worktree that holds the caller's directory"
TIP=$(git -C "$REPO" rev-parse feat)
mkdir "$WT/sub"
run --remove-head feat --head-oid "$TIP" --caller-dir "$WT/sub"
want_rc 0
want_out 'WORKTREE self {"path":"'"$WT"'"'
want_out "the caller's directory $WT/sub is inside it"
want_kept "$WT"

scenario "--caller-dir protects a worktree in the owner's sweep too"
land feat
run --remove --caller-dir "$WT"
want_rc 0
want_out 'WORKTREE self {"path":"'"$WT"'"'
want_kept "$WT"

scenario "--remove-head usage errors"
TIP=$(git -C "$REPO" rev-parse feat)
run --remove-head feat
want_rc 64
run --head-oid "$TIP"
want_rc 64
run --remove-head feat --head-oid "$TIP" --base origin/main
want_rc 64
run --remove-head feat --head-oid "$TIP" --remove
want_rc 64
run --remove-head feat --head-oid "$TIP" --remove-landed
want_rc 64
run --remove-head feat --head-oid "${TIP:0:12}"
want_rc 64
run --remove-head feat --head-oid "$(printf '%s' "$TIP" | tr a-f A-F)"
want_rc 64
run --remove-head feat --head-oid "$TIP" --caller-dir "$SCEN/missing"
want_rc 4
BASE=$(git -C "$REPO" rev-parse main)
run --disposables-at "$BASE"
want_rc 64
run --remove --disposables-at "$BASE"
want_rc 64
run --remove-landed --disposables-at "$BASE"
want_rc 64
run --remove-head feat --head-oid "$TIP" --disposables-at
want_rc 64
run --remove-head feat --head-oid "$TIP" --disposables-at "${BASE:0:12}"
want_rc 64
run --remove-head feat --head-oid "$TIP" --disposables-at "$(printf '%s' "$BASE" | tr a-f A-F)"
want_rc 64
want_kept "$WT"

scenario "a removal git refuses stops the run and attempts nothing after it"
land feat
# `git worktree list` sorts linked worktrees by path, so zlater comes after wt.
G "$REPO" worktree add -b later "$SCEN/zlater"
land later
# A shim refuses the first removal the way git refuses one it cannot do.
mkdir "$SCEN/bin"
REAL_GIT=$(command -v git)
cat > "$SCEN/bin/git" <<SHIM
#!/bin/sh
case "\$*" in
  *"worktree remove -- $WT") echo "fatal: refused by the test shim" >&2; exit 128 ;;
esac
exec "$REAL_GIT" "\$@"
SHIM
chmod +x "$SCEN/bin/git"
OUT=$(cd "$REPO" && PATH="$SCEN/bin:$PATH" "$SUT" --remove 2>&1); RC=$?
want_rc 2
want_out 'STOP remove-failed'
want_out 'refused by the test shim'
want_out 'not attempted: an earlier removal failed'
want_kept "$WT"
want_kept "$SCEN/zlater"

scenario "--remove-dirty without --remove is a usage error"
land feat
printf 'scratch\n' > "$WT/scratch.txt"
run --remove-dirty
want_rc 64
want_out 'Usage:'
want_kept "$WT"

scenario "--remove-landed with --remove or --remove-dirty is a usage error"
land feat
run --remove-landed --remove
want_rc 64
want_out 'Usage:'
run --remove --remove-landed
want_rc 64
run --remove-landed --remove-dirty
want_rc 64
run --remove --remove-dirty --remove-landed
want_rc 64
want_kept "$WT"

scenario "an unknown argument or a missing --base value is a usage error"
run --force
want_rc 64
run --base
want_rc 64
run --base --remove
want_rc 64

scenario "--help prints the contract"
run --help
want_rc 0
want_out '--remove-dirty'
want_out '--remove-landed'
want_out '--remove-head'

# --- large listings ------------------------------------------------------------
# The bounds are generous: these finish in seconds, and the sweep they guard
# against took many minutes.

scenario "an undeclared ignored directory of 36,000 files is listed once"
ignore big/
land feat
TIP=$(git -C "$REPO" rev-parse feat)
mkdir -p "$WT/big/sub"
(cd "$WT/big/sub" && seq -f 'f%05g' 1 36000 | xargs touch)
SECONDS=0
run
if [ "$SECONDS" -lt 30 ]; then ok; else bad "the dry run took ${SECONDS}s"; fi
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"ignored":["big/"],"flagged":[]'   # discriminating: --ignored lists every file
SECONDS=0
run --remove-head feat --head-oid "$TIP"
if [ "$SECONDS" -lt 30 ]; then ok; else bad "--remove-head took ${SECONDS}s"; fi
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"ignored":["big/"],"flagged":[]'
want_kept "$WT"

scenario "a worktree of 20,000 untracked files is read in seconds"
land feat
(cd "$WT" && seq -f 'an-untracked-file-%05g.txt' 1 20000 | xargs touch)
SECONDS=0
run
# Discriminating: the old sweep forked per character and copied the list per path.
if [ "$SECONDS" -lt 30 ]; then ok; else bad "the dry run took ${SECONDS}s"; fi
want_rc 0
want_out '"untracked":["an-untracked-file-00001.txt","an-untracked-file-00002.txt",'
want_out '"an-untracked-file-20000.txt"],"modified":[]'
want_kept "$WT"

scenario "a declared disposable inside an undeclared ignored directory keeps it dirty"
# The accepted cost of listing a matched directory once: out/ hides the
# __pycache__/ inside it, so the worktree reads dirty where it once read clean.
disposables __pycache__/
ignore out/ __pycache__/
land feat
mkdir -p "$WT/out/__pycache__"
: > "$WT/out/__pycache__/x.pyc"
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"ignored":["out/"],"flagged":[],"disposable":[]'
want_kept "$WT"

scenario "an undeclared ignored directory of empty directories leaves it clean"
ignore build/
land feat
mkdir -p "$WT/build/sub"
run --remove
want_rc 0
want_out '"ignored":[],"flagged":[],"disposable":[]'   # discriminating: listing every dir/ record keeps it
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"

# --- worktree-only refs and post-HEAD reflog commits --------------------------

scenario "a refs/worktree/* ref makes a merged worktree dirty across all remove modes"
land feat
TIP=$(git -C "$REPO" rev-parse feat)
G "$WT" update-ref refs/worktree/keep "$TIP"
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"worktree_refs":["refs/worktree/keep"],"reflog_commits":[]'
want_kept "$WT"   # discriminating: fabd2ed removes it
run --remove-landed
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_kept "$WT"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"worktree_refs":["refs/worktree/keep"],"reflog_commits":[]'
want_kept "$WT"

scenario "a refs/worktree/* ref in a sibling worktree or primary checkout does not taint a clean candidate"
land feat
G "$REPO" worktree add -b sibling "$SCEN/sibling" main
G "$REPO" update-ref refs/worktree/primary-only HEAD
G "$SCEN/sibling" update-ref refs/worktree/sibling-only HEAD
run --remove-landed
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_out '"worktree_refs":[],"reflog_commits":[]'
want_removed "$WT"
want_kept "$SCEN/sibling"

scenario "a refs/bisect/* ref without BISECT_START makes a merged worktree dirty"
land feat
TIP=$(git -C "$REPO" rev-parse feat)
G "$WT" update-ref refs/bisect/bad "$TIP"
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"operation":null'
want_out '"worktree_refs":["refs/bisect/bad"],"reflog_commits":[]'
want_kept "$WT"   # discriminating: fabd2ed removes it
run --remove-landed
want_rc 0
want_kept "$WT"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_kept "$WT"

scenario "a post-HEAD reset-away commit makes a merged worktree dirty (#432 repro)"
land feat
TIP=$(git -C "$REPO" rev-parse feat)
G "$WT" commit --allow-empty -m wip
WIP=$(git -C "$WT" rev-parse HEAD)
G "$WT" reset --hard HEAD~1
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out "\"worktree_refs\":[],\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"   # discriminating: fabd2ed removes it
run --remove-landed
want_rc 0
want_kept "$WT"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out "\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"

scenario "a refs/worktree/* ref does not hide a post-HEAD reflog commit (#432 repro with ref)"
land feat
TIP=$(git -C "$REPO" rev-parse feat)
G "$WT" commit --allow-empty -m wip
WIP=$(git -C "$WT" rev-parse HEAD)
G "$WT" update-ref refs/worktree/keep "$WIP"
G "$WT" reset --hard HEAD~1
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out "\"worktree_refs\":[\"refs/worktree/keep\"],\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"   # discriminating: fabd2ed removes it; omitting --exclude hides $WIP
run --remove-landed
want_rc 0
want_kept "$WT"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out "\"worktree_refs\":[\"refs/worktree/keep\"],\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"

scenario "a post-HEAD detached commit left by switching back makes a merged worktree dirty"
land feat
TIP=$(git -C "$REPO" rev-parse feat)
G "$WT" checkout --detach
G "$WT" commit --allow-empty -m wip
WIP=$(git -C "$WT" rev-parse HEAD)
G "$WT" checkout feat
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out "\"worktree_refs\":[],\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"   # discriminating: fabd2ed removes it
run --remove-landed
want_rc 0
want_kept "$WT"
run --remove-head feat --head-oid "$TIP"
want_rc 0
want_out "\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"

scenario "a pre-merge git commit --amend leaves a merged worktree clean"
printf 'f2\n' > "$WT/f.txt"
G "$WT" add f.txt
G "$WT" commit --amend -m "feat work amended"
land feat
TIP=$(git -C "$REPO" rev-parse feat)
run
want_rc 0
want_out 'WORKTREE clean {"path":"'"$WT"'"'
want_out '"worktree_refs":[],"reflog_commits":[]'
run --remove-landed
want_rc 0
want_out "WORKTREE removed {\"path\":\"$WT\""
want_removed "$WT"

scenario "a pre-merge git commit --amend removes under --remove and --remove-head"
for mode in remove remove-head; do
  scenario "pre-merge amend stays clean under --$mode"
  printf 'f2\n' > "$WT/f.txt"
  G "$WT" add f.txt
  G "$WT" commit --amend -m "feat work amended"
  land feat
  TIP=$(git -C "$REPO" rev-parse feat)
  if [ "$mode" = remove ]; then
    run --remove
  else
    run --remove-head feat --head-oid "$TIP"
  fi
  want_rc 0
  want_out "WORKTREE removed {\"path\":\"$WT\""
  want_removed "$WT"
done

scenario "a pre-merge git rebase leaves a merged worktree clean across all remove modes"
for mode in remove remove-landed remove-head; do
  scenario "pre-merge rebase stays clean under --$mode"
  printf 'm2\n' > "$REPO/m2.txt"
  G "$REPO" add m2.txt
  G "$REPO" commit -m "main advances"
  G "$WT" rebase main
  land feat
  TIP=$(git -C "$REPO" rev-parse feat)
  case "$mode" in
    remove) run --remove ;;
    remove-landed) run --remove-landed ;;
    remove-head) run --remove-head feat --head-oid "$TIP" ;;
  esac
  want_rc 0
  want_out "WORKTREE removed {\"path\":\"$WT\""
  want_out '"worktree_refs":[],"reflog_commits":[]'
  want_removed "$WT"
done

scenario "a post-HEAD reflog commit reachable from a surviving ref leaves the worktree clean"
for mode in remove remove-landed remove-head; do
  scenario "post-HEAD reflog commit reachable from surviving ref under --$mode"
  land feat
  TIP=$(git -C "$REPO" rev-parse feat)
  G "$WT" commit --allow-empty -m saved
  if [ "$mode" = remove ]; then
    G "$WT" branch saved-branch HEAD
  else
    G "$WT" tag saved-tag HEAD
  fi
  G "$WT" reset --hard HEAD~1
  case "$mode" in
    remove) run --remove ;;
    remove-landed) run --remove-landed ;;
    remove-head) run --remove-head feat --head-oid "$TIP" ;;
  esac
  want_rc 0
  want_out "WORKTREE removed {\"path\":\"$WT\""
  want_out '"worktree_refs":[],"reflog_commits":[]'
  want_removed "$WT"
done

scenario "an absent HEAD reflog leaves a clean worktree clean across all remove modes"
for mode in remove remove-landed remove-head; do
  scenario "absent HEAD reflog stays clean under --$mode"
  land feat
  TIP=$(git -C "$REPO" rev-parse feat)
  # Even when the branch's shared reflog carries a reset-away commit, removing
  # the worktree's own logs/HEAD leaves no HEAD reflog to read.
  G "$WT" commit --allow-empty -m wip
  G "$WT" reset --hard HEAD~1
  WT_GIT=$(git -C "$WT" rev-parse --git-dir)
  rm -f "$WT_GIT/logs/HEAD"
  case "$mode" in
    remove) run --remove ;;
    remove-landed) run --remove-landed ;;
    remove-head) run --remove-head feat --head-oid "$TIP" ;;
  esac
  want_rc 0
  want_out "WORKTREE removed {\"path\":\"$WT\""
  want_out '"worktree_refs":[],"reflog_commits":[]'
  want_removed "$WT"
done

scenario "disposable files never override refs/worktree/* or post-HEAD reflog findings"
ignore .DS_Store .build/
disposables .build/
land feat
BASE=$(git -C "$REPO" rev-parse main)
TIP=$(git -C "$REPO" rev-parse feat)
: > "$WT/.DS_Store"
G "$WT" update-ref refs/worktree/keep "$TIP"
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"disposable":[".DS_Store"],"worktree_refs":["refs/worktree/keep"],"reflog_commits":[]'
want_kept "$WT"   # discriminating: fabd2ed removes it
run --remove-landed
want_rc 0
want_kept "$WT"
run --remove-head feat --head-oid "$TIP" --disposables-at "$BASE"
want_rc 0
want_kept "$WT"
G "$WT" update-ref -d refs/worktree/keep
rm -f "$WT/.DS_Store"
mkdir "$WT/.build"
printf 'o\n' > "$WT/.build/obj.o"
G "$WT" commit --allow-empty -m wip
WIP=$(git -C "$WT" rev-parse HEAD)
G "$WT" reset --hard HEAD~1
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out "\"disposable\":[\".build/\"],\"worktree_refs\":[],\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"   # discriminating: fabd2ed removes it
run --remove-landed
want_rc 0
want_kept "$WT"
run --remove-head feat --head-oid "$TIP" --disposables-at "$BASE"
want_rc 0
want_kept "$WT"

scenario "a candidate that gains refs/worktree/* before removal is kept by the recheck"
G "$REPO" branch feat2 feat
land feat
G "$REPO" worktree add "$SCEN/wt2" feat2
shim '"$REAL_GIT" -C "$1" update-ref refs/worktree/late HEAD'
run_shimmed --remove
want_rc 0
want_out 'changed since the first pass and no longer authorized for removal'
want_out '"worktree_refs":["refs/worktree/late"]'
want_out '"candidates":2,"clean":1,"dirty":1,"removed":1,"kept":1'

scenario "a candidate that gains a post-HEAD reflog commit before removal is kept by the recheck"
G "$REPO" branch feat2 feat
land feat
G "$REPO" worktree add "$SCEN/wt2" feat2
shim '"$REAL_GIT" -C "$1" commit --allow-empty -qm late && "$REAL_GIT" -C "$1" reset --hard -q HEAD~1'
run_shimmed --remove
want_rc 0
want_out 'changed since the first pass and no longer authorized for removal'
want_out '"candidates":2,"clean":1,"dirty":1,"removed":1,"kept":1'

scenario "a symlinked logs/HEAD still detects post-HEAD reflog commits, and an unreadable one fails loud"
land feat
G "$WT" commit --allow-empty -m wip
WIP=$(git -C "$WT" rev-parse HEAD)
G "$WT" reset --hard HEAD~1
WT_GIT=$(git -C "$WT" rev-parse --git-dir)
mv "$WT_GIT/logs/HEAD" "$SCEN/head-log"
ln -s "$SCEN/head-log" "$WT_GIT/logs/HEAD"
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out "\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"
chmod 000 "$SCEN/head-log"
run --remove
chmod 644 "$SCEN/head-log"
want_rc 4
want_out 'LOOKUP_FAILED reflog'
want_kept "$WT"

scenario "a prunable detached sibling worktree does not hide a post-HEAD reflog commit"
land feat
G "$WT" commit --allow-empty -m wip
WIP=$(git -C "$WT" rev-parse HEAD)
G "$WT" reset --hard HEAD~1
G "$REPO" worktree add --detach "$SCEN/prunable-sib" "$WIP"
rm -rf "$SCEN/prunable-sib"
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out "\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"

scenario "a worktree file named HEAD does not stop the HEAD reflog read"
printf 'h\n' > "$WT/HEAD"
G "$WT" add HEAD
G "$WT" commit -m "add a HEAD file"
land feat
run --remove-landed
want_rc 0
want_out 'WORKTREE removed {"path":"'"$WT"'"'
want_out '"state":"clean"'
want_removed "$WT"   # discriminating: 037740e exits 4 with LOOKUP_FAILED reflog

scenario "a worktree file named HEAD does not hide a post-HEAD reflog commit"
printf 'h\n' > "$WT/HEAD"
G "$WT" add HEAD
G "$WT" commit -m "add a HEAD file"
land feat
G "$WT" commit --allow-empty -m wip
WIP=$(git -C "$WT" rev-parse HEAD)
G "$WT" reset --hard HEAD~1
run --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out "\"reflog_commits\":[\"$WIP\"]"
want_kept "$WT"

if git init -q --ref-format=reftable "$TMP/reftable-probe" 2>/dev/null; then
  rm -rf "$TMP/reftable-probe"
  NAME="reftable backend detects refs/worktree/*, refs/bisect/*, and post-HEAD reflog commits"
  SCEN=$(mktemp -d "$TMP/scen.XXXXXX")
  REPO="$SCEN/repo"
  WT="$SCEN/wt"
  git init -q --ref-format=reftable -b main "$REPO"
  printf 'a\n' > "$REPO/a.txt"
  G "$REPO" add .
  G "$REPO" commit -m seed
  sync_origin
  G "$REPO" worktree add -b feat "$WT"
  printf 'f\n' > "$WT/f.txt"
  G "$WT" add .
  G "$WT" commit -m "feat work"
  land feat
  G "$REPO" update-ref refs/worktree/primary-only HEAD
  G "$WT" commit --allow-empty -m wip
  WIP=$(git -C "$WT" rev-parse HEAD)
  G "$WT" update-ref refs/worktree/keep "$WIP"
  G "$WT" update-ref refs/bisect/bad "$WIP"
  G "$WT" reset --hard HEAD~1
  run --remove-landed
  want_rc 0
  want_out 'WORKTREE dirty {"path":"'"$WT"'"'
  want_out "\"worktree_refs\":[\"refs/bisect/bad\",\"refs/worktree/keep\"],\"reflog_commits\":[\"$WIP\"]"
  want_kept "$WT"
fi

# --- former-head forge proofs --------------------------------------------------

GH_SHIMD="$TMP/gh-shim"
mkdir -p "$GH_SHIMD"
printf '#!/bin/sh\nexit 0\n' > "$GH_SHIMD/sleep"
cat > "$GH_SHIMD/gh" <<'GH_SHIM'
#!/usr/bin/env bash
set -u
case "$*" in
  *"/git/matching-refs/land/delegation "*)
    [ ! -f "$GH_FIX/ref-fails" ] || exit 1
    echo absent
    exit ;;
esac
{ printf '%s' "$*" | tr '\n' ' '; echo; } >> "$GH_FIX/calls.log"
printf 'GH_DEBUG=%s GODEBUG=%s\n' "${GH_DEBUG-UNSET}" "${GODEBUG-UNSET}" >> "$GH_FIX/env.log"
if [ -f "$GH_FIX/fail-left" ]; then
  left=$(cat "$GH_FIX/fail-left")
  if [ "$left" -gt 0 ]; then
    echo $((left - 1)) > "$GH_FIX/fail-left"
    if [ -s "$GH_FIX/fail-stderr" ]; then
      cat "$GH_FIX/fail-stderr" >&2
    else
      echo "gh: simulated error" >&2
    fi
    exit 1
  fi
fi
if [ -f "$GH_FIX/raw-out" ]; then
  cat "$GH_FIX/raw-out"
  exit 0
fi
[ "${1:-}" = api ] || { echo "unexpected gh command: $*" >&2; exit 1; }
shift
host="" jqf="" owner="" name="" head_ref="" number="" query="" paginate=false
saw_graphql=false prev=""
for arg in "$@"; do
  case "$prev" in
    --hostname) host="$arg"; prev=""; continue ;;
    --jq) jqf="$arg"; prev=""; continue ;;
    -f | -F)
      case "$arg" in
        owner=*) owner="${arg#*=}" ;;
        name=*) name="${arg#*=}" ;;
        headRefName=*) head_ref="${arg#*=}" ;;
        number=*) number="${arg#*=}" ;;
        query=*) query="${arg#*=}" ;;
      esac
      prev=""; continue
      ;;
  esac
  case "$arg" in
    --hostname | --jq | -f | -F) prev="$arg" ;;
    --paginate) paginate=true ;;
    graphql) saw_graphql=true ;;
  esac
done
[ "$saw_graphql" = true ] || { echo "expected graphql" >&2; exit 1; }
if [ -n "${GH_EXPECT_HOST:-}" ] && [ "$host" != "$GH_EXPECT_HOST" ]; then
  echo "unexpected host '$host', expected '$GH_EXPECT_HOST'" >&2; exit 1
fi
if [ -n "${GH_EXPECT_OWNER:-}" ] && [ "$owner" != "$GH_EXPECT_OWNER" ]; then
  echo "unexpected owner '$owner', expected '$GH_EXPECT_OWNER'" >&2; exit 1
fi
if [ -n "${GH_EXPECT_NAME:-}" ] && [ "$name" != "$GH_EXPECT_NAME" ]; then
  echo "unexpected name '$name', expected '$GH_EXPECT_NAME'" >&2; exit 1
fi
if [ -n "$head_ref" ]; then
  case "$query" in
    *'more: pageInfo { hasNextPage }'*) ;;
    *) echo "PR query must alias nested pageInfo as more" >&2; exit 1 ;;
  esac
  safe=$(printf '%s' "$head_ref" | tr '/' '~')
  found=false
  for page in "$GH_FIX/pr.$safe".*.json; do
    [ -f "$page" ] || continue
    found=true
    jq -r "$jqf" "$page" || exit 1
    [ "$paginate" = true ] || break
  done
  if [ "$found" = false ]; then
    printf '{"data":{"repository":{"pullRequests":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}\n' \
      | jq -r "$jqf" || exit 1
  fi
  exit 0
fi
if [ -n "$number" ]; then
  found=false
  for page in "$GH_FIX/tl.$number".*.json; do
    [ -f "$page" ] || continue
    found=true
    jq -r "$jqf" "$page" || exit 1
    [ "$paginate" = true ] || break
  done
  [ "$found" = true ] || { echo "gh: Could not resolve to a PullRequest with the number of $number." >&2; exit 1; }
  exit 0
fi
echo "unexpected graphql variables" >&2
exit 1
GH_SHIM
chmod +x "$GH_SHIMD/gh" "$GH_SHIMD/sleep"

gh_setup() {
  GH_FIX="$SCEN/gh-fix"
  mkdir -p "$GH_FIX"
  : > "$GH_FIX/calls.log"
  : > "$GH_FIX/env.log"
  export GH_FIX
  export GH_EXPECT_HOST="${1:-github.invalid}"
  export GH_EXPECT_OWNER="${2:-acme}"
  export GH_EXPECT_NAME="${3:-app}"
}

gh_run() { # gh_run <args...>: run sweep with gh shim first on PATH
  OUT=$(cd "$REPO" && PATH="$GH_SHIMD:$PATH" "$SUT" "$@" 2>&1)
  RC=$?
}

gh_calls() {
  local n
  n=$(wc -l < "$GH_FIX/calls.log" | tr -d ' ')
  if [ "$n" -eq "$1" ]; then ok; else bad "$n gh calls, wanted $1 (calls: $(cat "$GH_FIX/calls.log"))"; fi
}

# rebase_land <branch> <pr_num>: advance main, rebase a copy of <branch> onto
# main without moving <branch>'s local ref/worktree, merge the rebased commit
# into main with --no-ff, and sync origin/main. Sets OLD_TIP, REBASED_TIP, MERGE_OID.
rebase_land() {
  local br="$1" pr="$2"
  OLD_TIP=$(git -C "$REPO" rev-parse "refs/heads/$br")
  printf 'main-advance-%s\n' "$pr" > "$REPO/main-$pr.txt"
  G "$REPO" add "main-$pr.txt"
  G "$REPO" commit -m "main advances before #$pr"
  G "$REPO" checkout -q -b "_rebased_$br" "$br"
  G "$REPO" rebase main
  REBASED_TIP=$(git -C "$REPO" rev-parse HEAD)
  G "$REPO" checkout -q main
  G "$REPO" merge --no-ff -m "Merge $br (#$pr)" "_rebased_$br"
  MERGE_OID=$(git -C "$REPO" rev-parse main)
  G "$REPO" branch -D "_rebased_$br"
  sync_origin
}

# write_pr_page <branch> <page_num> <json_nodes_array> [has_next_page]
write_pr_page() {
  local safe has_next="${4:-false}"
  safe=$(printf '%s' "$1" | tr '/' '~')
  jq -n --argjson nodes "$3" --argjson next "$has_next" \
    '{data:{repository:{pullRequests:{pageInfo:{hasNextPage:$next,endCursor:(if $next then "c1" else null end)},nodes:$nodes}}}}' \
    > "$GH_FIX/pr.$safe.$2.json"
}

# write_tl_page <pr_num> <page_num> <json_nodes_array> [has_next_page]
write_tl_page() {
  local has_next="${4:-false}"
  jq -n --argjson nodes "$3" --argjson next "$has_next" \
    '{data:{repository:{pullRequest:{timelineItems:{pageInfo:{hasNextPage:$next,endCursor:(if $next then "c1" else null end)},nodes:$nodes}}}}}' \
    > "$GH_FIX/tl.$1.$2.json"
}

# pr_node <num> <head_oid> <cross_repo> <merged_at_json> <merge_oid_json> <events_json> [more_tl]
pr_node() {
  local more="${7:-false}"
  jq -cn --argjson num "$1" --arg head "$2" --argjson cross "$3" \
    --argjson merged "$4" --argjson moid "$5" --argjson evs "$6" --argjson more "$more" \
    '{number:$num, headRefOid:$head, isCrossRepository:$cross, mergedAt:$merged,
      mergeCommit:(if $moid == null then null else {oid:$moid} end),
      timelineItems:{more:{hasNextPage:$more}, nodes:$evs}}'
}

# ev_node <before_oid_or_null_json> <after_oid_or_null_json>
ev_node() {
  jq -cn --argjson b "$1" --argjson a "$2" \
    '{beforeCommit:(if $b == null then null else {oid:$b} end),
      afterCommit:(if $a == null then null else {oid:$a} end)}'
}

scenario "no landed removal on a failed ownership read"
gh_setup
land feat
touch "$GH_FIX/ref-fails"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 4
want_out 'LOOKUP_FAILED delegation'
want_kept "$WT"
G "$REPO" remote add origin https://github.invalid/acme/app.git
gh_run --remove-landed --base origin/main
want_rc 4
want_out 'LOOKUP_FAILED delegation'
want_kept "$WT"

scenario "rebased-and-merged PR worktree is recognized in dry-run, --remove, and --remove-landed"
gh_setup
rebase_land feat 42
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 42 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app
want_rc 0
want_out 'WORKTREE clean {"path":"'"$WT"'","branch":"refs/heads/feat","merge":{"oid":"'"$MERGE_OID"'","subject":"Merge feat (#42)"},"former_head_pr":42,"state":"clean"'
want_out '"reason":"dry run"'
want_kept "$WT"
gh_calls 1

: > "$GH_FIX/calls.log"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out 'WORKTREE removed {"path":"'"$WT"'","branch":"refs/heads/feat","merge":{"oid":"'"$MERGE_OID"'","subject":"Merge feat (#42)"},"former_head_pr":42,"state":"clean"'
want_removed "$WT"
# Pass 2 recheck hits the (branch, tip) cache and makes no second gh call.
gh_calls 1

scenario "rebased-and-merged PR worktree is removed under --remove and dirty former head only with --remove-dirty"
gh_setup
rebase_land feat 43
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 43 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
printf 'scratch\n' > "$WT/scratch.txt"
gh_run --repo github.invalid/acme/app --remove
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"former_head_pr":43,"state":"dirty"'
want_kept "$WT"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_kept "$WT"
gh_run --repo github.invalid/acme/app --remove --remove-dirty
want_rc 0
want_out 'WORKTREE removed {"path":"'"$WT"'"'
want_out '"former_head_pr":43'
want_removed "$WT"

scenario "rebased-and-merged clean worktree is removed under --remove"
gh_setup
rebase_land feat 44
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 44 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove
want_rc 0
want_out 'WORKTREE removed {"path":"'"$WT"'"'
want_out '"former_head_pr":44'
want_removed "$WT"

scenario "squash-merged PR worktree matching headRefOid is recognized as landed"
gh_setup
OLD_TIP=$(git -C "$REPO" rev-parse refs/heads/feat)
G "$REPO" merge --squash feat
G "$REPO" commit -m "Squash feat (#45)"
MERGE_OID=$(git -C "$REPO" rev-parse main)
sync_origin
NODE=$(pr_node 45 "$OLD_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" '[]')
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out 'WORKTREE removed {"path":"'"$WT"'"'
want_out '"former_head_pr":45'
want_removed "$WT"

scenario "--remove-head with --repo recognizes a former head of the pinned PR, and without --repo keeps moved"
gh_setup
rebase_land feat 46
G "$REPO" remote add origin "https://github.invalid/acme/app.git"
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 46 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
# Without --repo, --remove-head must NOT infer origin and must keep moved.
gh_run --remove-head feat --head-oid "$REBASED_TIP"
want_rc 0
want_out 'WORKTREE moved {"path":"'"$WT"'"'
want_kept "$WT"
gh_calls 0
# With --repo, a PR with a different headRefOid does not match.
OTHER_OID=$(printf '%040x' 999)
gh_run --remove-head feat --head-oid "$OTHER_OID" --repo github.invalid/acme/app
want_rc 0
want_out 'WORKTREE moved {"path":"'"$WT"'"'
want_kept "$WT"
# With --repo and matching headRefOid, a dirty worktree is still kept.
printf 'dirty\n' > "$WT/dirty.txt"
gh_run --remove-head feat --head-oid "$REBASED_TIP" --repo github.invalid/acme/app
want_rc 0
want_out 'WORKTREE dirty {"path":"'"$WT"'"'
want_out '"former_head_pr":46,"state":"dirty"'
want_kept "$WT"
rm -f "$WT/dirty.txt"
# Clean worktree at former head of pinned PR is removed.
: > "$GH_FIX/calls.log"
gh_run --remove-head feat --head-oid "$REBASED_TIP" --repo github.invalid/acme/app
want_rc 0
want_out 'WORKTREE removed {"path":"'"$WT"'"'
want_out '"former_head_pr":46,"state":"clean"'
want_removed "$WT"
gh_calls 1

scenario "multi-rebase chain matches both beforeCommit and afterCommit across force pushes"
gh_setup
rebase_land feat 47
MID_OID=$(printf '%040x' 101)
EV1=$(ev_node "\"$OLD_TIP\"" "\"$MID_OID\"")
EV2=$(ev_node "\"$MID_OID\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 47 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV1,$EV2]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out '"former_head_pr":47'
want_removed "$WT"

scenario "afterCommit on an intermediate force push matches when beforeCommit is different"
gh_setup
rebase_land feat 48
EARLIER_OID=$(printf '%040x' 102)
EV1=$(ev_node "\"$EARLIER_OID\"" "\"$OLD_TIP\"")
EV2=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 48 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV1,$EV2]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out '"former_head_pr":48'
want_removed "$WT"

scenario "paginated PR lists find a matching merged PR on page 2"
gh_setup
rebase_land feat 49
UNRELATED=$(printf '%040x' 201)
NODE1=$(pr_node 99 "$UNRELATED" false '"2026-12-21T00:00:00Z"' "\"$UNRELATED\"" '[]')
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE2=$(pr_node 49 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE1]" true
write_pr_page feat 2 "[$NODE2]" false
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out '"former_head_pr":49'
want_removed "$WT"

scenario "paginated force-push timeline finds a match on page 2 and validates all pages"
gh_setup
rebase_land feat 50
DUMMY1=$(printf '%040x' 301)
DUMMY2=$(printf '%040x' 302)
EV1=$(ev_node "\"$DUMMY1\"" "\"$DUMMY2\"")
EV2=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 50 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV1]" true)
write_pr_page feat 1 "[$NODE]"
write_tl_page 50 1 "[$EV1]" true
write_tl_page 50 2 "[$EV2]" false
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out '"former_head_pr":50'
want_removed "$WT"
# 1 call for PRs + 1 call for paginated timeline; pass 2 hits cache.
gh_calls 2

scenario "malformed OID on page 2 of paginated timeline fails with LOOKUP_FAILED even if page 1 matched"
gh_setup
rebase_land feat 51
EV1=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
EV_BAD=$(ev_node '"not-a-valid-oid"' 'null')
NODE=$(pr_node 51 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV1]" true)
write_pr_page feat 1 "[$NODE]"
write_tl_page 51 1 "[$EV1]" true
write_tl_page 51 2 "[$EV_BAD]" false
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 4
want_out 'LOOKUP_FAILED former-head'
want_kept "$WT"

scenario "inferred remote URLs work for HTTPS, SSH, and SCP with dotted host"
for remote_url in \
  "https://github.invalid/acme/app.git" \
  "https://github.invalid/acme/app" \
  "ssh://git@github.invalid/acme/app.git" \
  "git@github.invalid:acme/app.git" \
  "github.invalid:acme/app.git"
do
  scenario "inferred remote $remote_url resolves host/owner/name"
  gh_setup
  G "$REPO" remote add origin "$remote_url"
  rebase_land feat 52
  EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
  NODE=$(pr_node 52 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
  write_pr_page feat 1 "[$NODE]"
  gh_run --remove-landed --base origin/main
  want_rc 0
  want_out '"former_head_pr":52'
  want_removed "$WT"
  gh_calls 1
done

scenario "extra local commits after a former head stay unmerged and are kept"
gh_setup
rebase_land feat 53
printf 'extra\n' > "$WT/extra.txt"
G "$WT" add extra.txt
G "$WT" commit -m "unmerged follow-up commit"
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 53 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove --remove-dirty
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
want_kept "$WT"

scenario "commit earlier than a former head stays unmerged and is kept"
gh_setup
printf 'f2\n' > "$WT/f2.txt"
G "$WT" add f2.txt
G "$WT" commit -m "second commit"
rebase_land feat 54
# Reset local branch back one commit (earlier than OLD_TIP, never pushed).
G "$WT" reset --hard HEAD~1
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 54 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove --remove-dirty
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
want_kept "$WT"

scenario "cross-repository fork PR stays unmerged and is kept"
gh_setup
rebase_land feat 55
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 55 "$REBASED_TIP" true '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove --remove-dirty
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
want_kept "$WT"

scenario "PR with null mergedAt stays unmerged and is kept"
gh_setup
rebase_land feat 56
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 56 "$REBASED_TIP" false 'null' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove --remove-dirty
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
want_kept "$WT"

scenario "PR merged into another branch outside BASE_OID stays unmerged and is kept"
gh_setup
OLD_TIP=$(git -C "$REPO" rev-parse refs/heads/feat)
G "$REPO" checkout -q -b other-base main
printf 'other\n' > "$REPO/other.txt"
G "$REPO" add other.txt
G "$REPO" commit -m "other base"
G "$REPO" checkout -q -b _rebased_feat feat
G "$REPO" rebase other-base
REBASED_TIP=$(git -C "$REPO" rev-parse HEAD)
G "$REPO" checkout -q other-base
G "$REPO" merge --no-ff -m "Merge feat into other-base (#57)" _rebased_feat
OTHER_MERGE=$(git -C "$REPO" rev-parse other-base)
G "$REPO" checkout -q main
G "$REPO" branch -D _rebased_feat
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 57 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$OTHER_MERGE\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove --remove-dirty
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
want_kept "$WT"

scenario "PR whose mergeCommit is unfetched locally stays unmerged without LOOKUP_FAILED"
gh_setup
OLD_TIP=$(git -C "$REPO" rev-parse refs/heads/feat)
UNFETCHED_MERGE=$(printf '%040x' 404)
REBASED_TIP=$(printf '%040x' 405)
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 58 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$UNFETCHED_MERGE\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
want_kept "$WT"

scenario "force-push event with null beforeCommit fails closed and keeps worktree"
gh_setup
rebase_land feat 59
EV=$(ev_node 'null' "\"$REBASED_TIP\"")
NODE=$(pr_node 59 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
want_kept "$WT"

scenario "locked worktree at a former head is kept under --remove-landed and --remove --remove-dirty"
gh_setup
rebase_land feat 60
G "$REPO" worktree lock "$WT"
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 60 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out 'WORKTREE locked {"path":"'"$WT"'"'
want_kept "$WT"
gh_calls 0
gh_run --repo github.invalid/acme/app --remove --remove-dirty
want_rc 0
want_out 'WORKTREE locked {"path":"'"$WT"'"'
want_kept "$WT"

scenario "concurrent commit between pass 1 and pass 2 recheck misses cache and keeps former-head worktree"
gh_setup
G "$REPO" worktree add -b feat2 "$SCEN/wt2"
printf 'f2\n' > "$SCEN/wt2/f2.txt"
G "$SCEN/wt2" add f2.txt
G "$SCEN/wt2" commit -m "feat2 work"
rebase_land feat 61
OLD1="$OLD_TIP" REB1="$REBASED_TIP" MERGE1="$MERGE_OID"
rebase_land feat2 62
OLD2="$OLD_TIP" REB2="$REBASED_TIP" MERGE2="$MERGE_OID"
EV1=$(ev_node "\"$OLD1\"" "\"$REB1\"")
NODE1=$(pr_node 61 "$REB1" false '"2026-12-20T12:00:00Z"' "\"$MERGE1\"" "[$EV1]")
write_pr_page feat 1 "[$NODE1]"
EV2=$(ev_node "\"$OLD2\"" "\"$REB2\"")
NODE2=$(pr_node 62 "$REB2" false '"2026-12-20T12:00:00Z"' "\"$MERGE2\"" "[$EV2]")
write_pr_page feat2 1 "[$NODE2]"
shim '"$REAL_GIT" -C "$1" commit --allow-empty -qm "concurrent work"'
OUT=$(cd "$REPO" && PATH="$SCEN/bin:$GH_SHIMD:$PATH" "$SUT" --repo github.invalid/acme/app --remove-landed 2>&1)
RC=$?
want_rc 0
want_out 'changed since the first pass:'
want_out 'WORKTREE unmerged {"path":"'"$SCEN/wt2"'"'
want_removed "$WT"
want_kept "$SCEN/wt2"

scenario "explicit --repo lookup failure exits 4 before removing an ancestor-merged sibling"
gh_setup
G "$REPO" worktree add -b anc "$SCEN/anc"
printf 'anc\n' > "$SCEN/anc/anc.txt"
G "$SCEN/anc" add anc.txt
G "$SCEN/anc" commit -m "anc work"
land anc
echo 10 > "$GH_FIX/fail-left"
echo "gh: Not Found (HTTP 404)" > "$GH_FIX/fail-stderr"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 4
want_out 'LOOKUP_FAILED former-head'
want_kept "$WT"
want_kept "$SCEN/anc"
# Permanent HTTP 404 is not retried.
gh_calls 1

scenario "transient gh error retries and succeeds on third attempt"
gh_setup
rebase_land feat 63
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 63 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
echo 2 > "$GH_FIX/fail-left"
echo "gh: HTTP 502 Bad Gateway" > "$GH_FIX/fail-stderr"
gh_run --repo github.invalid/acme/app --remove-landed
want_rc 0
want_out '"former_head_pr":63'
want_removed "$WT"
gh_calls 3

scenario "malformed OID exits 4 in both explicit --repo and inferred-remote modes before any removal"
for bad_oid in "not-a-sha" "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" "0123456789abcdef0123456789abcdef0123456" "-"; do
  scenario "malformed beforeCommit oid '$bad_oid' exits 4 under inferred remote"
  gh_setup
  G "$REPO" remote add origin "https://github.invalid/acme/app.git"
  G "$REPO" worktree add -b anc "$SCEN/anc"
  printf 'anc\n' > "$SCEN/anc/anc.txt"
  G "$SCEN/anc" add anc.txt
  G "$SCEN/anc" commit -m "anc work"
  land anc
  rebase_land feat 64
  EV=$(ev_node "\"$bad_oid\"" "\"$REBASED_TIP\"")
  NODE=$(pr_node 64 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
  write_pr_page feat 1 "[$NODE]"
  gh_run --remove-landed --base origin/main
  want_rc 4
  want_out 'LOOKUP_FAILED former-head'
  want_kept "$WT"
  want_kept "$SCEN/anc"
done

scenario "non-object JSON payload exits 4 under inferred remote instead of treating it as unavailable"
gh_setup
G "$REPO" remote add origin "https://github.invalid/acme/app.git"
printf '[]\n' > "$GH_FIX/pr.feat.1.json"
gh_run --remove-landed --base origin/main
want_rc 4
want_out 'LOOKUP_FAILED former-head'
want_kept "$WT"

scenario "empty stdout from successful gh exits 4"
gh_setup
: > "$GH_FIX/raw-out"
gh_run --repo github.invalid/acme/app
want_rc 4
want_out 'LOOKUP_FAILED former-head'

scenario "inferred-remote PR lookup failure after ownership was confirmed keeps non-ancestor branch unmerged while removing ancestor-merged sibling"
gh_setup
G "$REPO" remote add origin "https://github.invalid/acme/app.git"
G "$REPO" worktree add -b anc "$SCEN/anc"
printf 'anc\n' > "$SCEN/anc/anc.txt"
G "$SCEN/anc" add anc.txt
G "$SCEN/anc" commit -m "anc work"
land anc
echo 10 > "$GH_FIX/fail-left"
echo "HTTP 401: Bad credentials" > "$GH_FIX/fail-stderr"
gh_run --remove-landed --base origin/main
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
want_out 'forge check unavailable'
want_out 'WORKTREE removed {"path":"'"$SCEN/anc"'"'
want_kept "$WT"
want_removed "$SCEN/anc"
gh_calls 1

scenario "GH_DEBUG and GODEBUG http2debug are sanitized before calling gh"
gh_setup
rebase_land feat 65
EV=$(ev_node "\"$OLD_TIP\"" "\"$REBASED_TIP\"")
NODE=$(pr_node 65 "$REBASED_TIP" false '"2026-12-20T12:00:00Z"' "\"$MERGE_OID\"" "[$EV]")
write_pr_page feat 1 "[$NODE]"
OUT=$(cd "$REPO" && PATH="$GH_SHIMD:$PATH" GH_DEBUG=api GODEBUG="http2debug=2,x509sha1=1" "$SUT" --repo github.invalid/acme/app 2>&1)
RC=$?
want_rc 0
ENV_LINE=$(cat "$GH_FIX/env.log")
if [ "$ENV_LINE" = "GH_DEBUG= GODEBUG=x509sha1=1" ]; then
  ok
else
  bad "expected sanitized env 'GH_DEBUG= GODEBUG=x509sha1=1', got '$ENV_LINE'"
fi

scenario "credential-bearing, dotless-alias, local-path, and multi-URL remotes skip forge lookups silently"
for skip_url in \
  "https://ghp_secret123@github.invalid/acme/app.git" \
  "https://user:s3cr3t@github.invalid/acme/app.git" \
  "ssh://git:s3cr3t@github.invalid/acme/app.git" \
  "git@gh-work:acme/app.git" \
  "gh-work:acme/app.git" \
  "ssh://git@gh-work/acme/app.git" \
  "/tmp/local-bare.git" \
  "../local-bare.git" \
  "file:///tmp/local-bare.git" \
  "http://github.invalid/acme/app.git" \
  "https://bad-.host/acme/app.git" \
  "https://bad.host-/acme/app.git"
do
  scenario "remote '$skip_url' skips gh silently without leaking credentials"
  gh_setup
  G "$REPO" remote add origin "$skip_url"
  gh_run
  want_rc 0
  want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
  gh_calls 0
  case "$OUT" in
    *s3cr3t* | *ghp_secret123*) bad "credential leaked in output: $OUT" ;;
    *) ok ;;
  esac
done

scenario "multi-URL remote skips forge lookups silently"
gh_setup
G "$REPO" remote add origin "https://github.invalid/acme/app.git"
G "$REPO" remote set-url --add origin "https://github.invalid/acme/mirror.git"
gh_run
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'
gh_calls 0

scenario "explicit --repo rejects invalid values with exit 64 and missing gh with exit 69"
gh_setup
for bad_repo in "acme/app" "a/b/c/d" "-bad.host/acme/app" "bad..host/acme/app" ".bad/acme/app" "bad-.host/acme/app" "bad.host-/acme/app" "github.invalid/./app" "github.invalid/acme/.."; do
  gh_run --repo "$bad_repo"
  want_rc 64
done
gh_calls 0
# Build a PATH containing git and core utilities, but no gh.
NOGH="$SCEN/no-gh"
mkdir -p "$NOGH"
for tool in git bash env sed tr mktemp mkdir rm readlink tail grep find cmp sh dirname pwd wc cat; do
  tpath=$(command -v "$tool" 2>/dev/null || true)
  [ -n "$tpath" ] && ln -sf "$tpath" "$NOGH/$tool"
done
OUT=$(cd "$REPO" && PATH="$NOGH" "$SUT" --repo github.invalid/acme/app 2>&1)
RC=$?
want_rc 69
# Without --repo, missing gh skips forge lookups silently and exits 0.
G "$REPO" remote add origin "https://github.invalid/acme/app.git"
OUT=$(cd "$REPO" && PATH="$NOGH" "$SUT" 2>&1)
RC=$?
want_rc 0
want_out 'WORKTREE unmerged {"path":"'"$WT"'"'

echo "merge-cleanup sweep matrix: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
