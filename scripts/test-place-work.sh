#!/usr/bin/env bash
# Regression matrix for place-work's find-guide.sh. Offline and deterministic:
# every case runs inside a scratch mktemp directory with throwaway HOME,
# XDG_CONFIG_HOME, and PATH fixtures, so real user config is never touched.
#
# Set PLACE_WORK_FIND_GUIDE to test a different copy of the script.
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="${PLACE_WORK_FIND_GUIDE:-$ROOT/skills/place-work/find-guide.sh}"
[ -f "$SCRIPT" ] || { echo "not found: $SCRIPT" >&2; exit 1; }

BASH_BIN=$(command -v bash)
SYS_PATH="/usr/bin:/bin"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
TMP_REAL=$(cd -P "$TMP" && env pwd -P)

pass=0; fail=0; skip=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*" >&2; }

OUT=""
ERR=""
RC=0

# make_checkout DIR [CMD_NAME]: creates DIR/bin/CMD_NAME (executable) and
# DIR/docs/placing-work.md (readable regular file).
make_checkout() {
  local dir=$1 cmd=${2:-demo-machines}
  mkdir -p "$dir/bin" "$dir/docs"
  printf '#!/bin/sh\nexit 0\n' > "$dir/bin/$cmd"
  chmod +x "$dir/bin/$cmd"
  printf '# Placing Work\n' > "$dir/docs/placing-work.md"
}

# run_env CWD PATH_VAL HOME_VAL XDG_VAL CMD_VAL [args...]
# Pass "__UNSET__" for HOME_VAL, XDG_VAL, or CMD_VAL to leave that variable
# unset in the isolated environment.
run_env() {
  local cwd=$1 path_val=$2 home_val=$3 xdg_val=$4 cmd_val=$5
  shift 5
  local env_args=("PATH=$path_val")
  [ "$home_val" = "__UNSET__" ] || env_args+=("HOME=$home_val")
  [ "$xdg_val" = "__UNSET__" ] || env_args+=("XDG_CONFIG_HOME=$xdg_val")
  [ "$cmd_val" = "__UNSET__" ] || env_args+=("PLACE_WORK_CMD=$cmd_val")
  (
    cd "$cwd" || exit 99
    env -i "${env_args[@]}" "$BASH_BIN" "$SCRIPT" "$@"
  ) > "$TMP/out" 2> "$TMP/err"
  RC=$?
  OUT=$(cat "$TMP/out")
  ERR=$(cat "$TMP/err")
}

expect_ok() {
  local name=$1 want=$2
  if [ "$RC" -eq 0 ] && [ "$OUT" = "$want" ] && [ -z "$ERR" ]; then
    ok
  else
    bad "$name: rc=$RC (want 0), out='$OUT' (want '$want'), err='$ERR'"
  fi
}

expect_fail() {
  local name=$1 want_rc=$2 want_tag=$3
  if [ "$RC" -eq "$want_rc" ] && [ -z "$OUT" ] && printf '%s\n' "$ERR" | grep -qF "$want_tag"; then
    ok
  else
    bad "$name: rc=$RC (want $want_rc), out='$OUT' (want empty), err='$ERR' (want '$want_tag')"
  fi
}

WORK="$TMP/work"
mkdir -p "$WORK"

# --- Positive cases ----------------------------------------------------------

# 1. PLACE_WORK_CMD with direct symlink on PATH.
C1="$TMP/c1"
B1="$TMP/b1"
H1="$TMP/h1"
mkdir -p "$B1" "$H1"
make_checkout "$C1"
ln -s "$C1/bin/demo-machines" "$B1/demo-machines"
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_ok "direct-symlink" "$TMP_REAL/c1/docs/placing-work.md"

# 2. Relative symlink on PATH.
B2="$TMP/b2"
mkdir -p "$B2"
ln -s "../c1/bin/demo-machines" "$B2/demo-machines"
run_env "$WORK" "$B2:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_ok "relative-symlink" "$TMP_REAL/c1/docs/placing-work.md"

# 3. Chained symlinks across a symlinked intermediate directory.
C3="$TMP/c3-real"
D3="$TMP/c3-dirlink"
HOPS="$TMP/hops"
B3="$TMP/b3"
mkdir -p "$HOPS" "$B3"
make_checkout "$C3"
ln -s "$C3" "$D3"
ln -s "../c3-dirlink/bin/demo-machines" "$HOPS/hop1"
ln -s "$HOPS/hop1" "$HOPS/hop2"
ln -s "../hops/hop2" "$B3/demo-machines"
run_env "$WORK" "$B3:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_ok "chained-symlink-and-dirlink" "$TMP_REAL/c3-real/docs/placing-work.md"

# 4. Paths containing spaces.
CS="$TMP/my checkout dir"
BS="$TMP/my path bin"
mkdir -p "$BS"
make_checkout "$CS"
ln -s "$CS/bin/demo-machines" "$BS/demo-machines"
run_env "$WORK" "$BS:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_ok "paths-with-spaces" "$TMP_REAL/my checkout dir/docs/placing-work.md"

# 5. Direct binary in <checkout>/bin on PATH (no symlink).
run_env "$WORK" "$C1/bin:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_ok "direct-bin-on-path" "$TMP_REAL/c1/docs/placing-work.md"

# 6. XDG_CONFIG_HOME config file with comments, blank lines, and no trailing newline.
XDG6="$TMP/xdg6"
mkdir -p "$XDG6/place-work"
printf '# comment line\n\n   # indented comment\n   \ndemo-machines' > "$XDG6/place-work/command"
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "$XDG6" "__UNSET__"
expect_ok "xdg-config-comments-and-no-newline" "$TMP_REAL/c1/docs/placing-work.md"

# 7. Default $HOME/.config/place-work/command fallback when XDG_CONFIG_HOME is unset.
H7="$TMP/h7"
mkdir -p "$H7/.config/place-work"
printf 'demo-machines\n' > "$H7/.config/place-work/command"
run_env "$WORK" "$B1:$SYS_PATH" "$H7" "__UNSET__" "__UNSET__"
expect_ok "home-config-fallback-unset-xdg" "$TMP_REAL/c1/docs/placing-work.md"

# 8. Default $HOME/.config/place-work/command fallback when XDG_CONFIG_HOME is empty.
run_env "$WORK" "$B1:$SYS_PATH" "$H7" "" "__UNSET__"
expect_ok "home-config-fallback-empty-xdg" "$TMP_REAL/c1/docs/placing-work.md"

# 9. PLACE_WORK_CMD overrides config file (even when config holds invalid content).
XDG9="$TMP/xdg9"
mkdir -p "$XDG9/place-work"
printf 'bad/name\nsecond-line\n' > "$XDG9/place-work/command"
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "$XDG9" "demo-machines"
expect_ok "env-overrides-config" "$TMP_REAL/c1/docs/placing-work.md"

# 10. Empty PLACE_WORK_CMD falls back to config file.
run_env "$WORK" "$B1:$SYS_PATH" "$H7" "__UNSET__" ""
expect_ok "empty-env-falls-back" "$TMP_REAL/c1/docs/placing-work.md"

# 11. Command name with underscore, dot, and hyphen.
C11="$TMP/c11"
B11="$TMP/b11"
mkdir -p "$B11"
make_checkout "$C11" "demo_tool.v2-1"
ln -s "$C11/bin/demo_tool.v2-1" "$B11/demo_tool.v2-1"
run_env "$WORK" "$B11:$SYS_PATH" "$H1" "__UNSET__" "demo_tool.v2-1"
expect_ok "valid-punctuated-name" "$TMP_REAL/c11/docs/placing-work.md"

# 12. Relative PATH entry present, but command only resolves from later absolute entry.
run_env "$WORK" ".:$B1:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_ok "relative-path-without-match-falls-through" "$TMP_REAL/c1/docs/placing-work.md"

# --- Failure and boundary cases ----------------------------------------------

# 13. Absent settings (PLACE_WORK_CMD unset, no config file).
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "__UNSET__" "__UNSET__"
expect_fail "not-configured-absent" 1 "not-configured"

# 14. PLACE_WORK_CMD, XDG_CONFIG_HOME, and HOME all unset.
run_env "$WORK" "$B1:$SYS_PATH" "__UNSET__" "__UNSET__" "__UNSET__"
expect_fail "not-configured-no-home" 1 "not-configured"

# 14b. Relative XDG_CONFIG_HOME is ignored per XDG spec and falls back to absolute HOME.
REL_CWD="$TMP/rel-cwd"
C_TRAP="$TMP/c-trap"
B_TRAP="$TMP/b-trap"
mkdir -p "$REL_CWD/rel/place-work" "$REL_CWD/relhome/.config/place-work" "$B_TRAP"
make_checkout "$C_TRAP" "trap-machines"
ln -s "$C_TRAP/bin/trap-machines" "$B_TRAP/trap-machines"
printf 'trap-machines\n' > "$REL_CWD/rel/place-work/command"
printf 'trap-machines\n' > "$REL_CWD/relhome/.config/place-work/command"
run_env "$REL_CWD" "$B1:$B_TRAP:$SYS_PATH" "$H7" "rel" "__UNSET__"
expect_ok "relative-xdg-falls-back-to-absolute-home" "$TMP_REAL/c1/docs/placing-work.md"

# 14c. Relative XDG_CONFIG_HOME with no config under absolute HOME fails closed.
run_env "$REL_CWD" "$B1:$B_TRAP:$SYS_PATH" "$H1" "rel" "__UNSET__"
expect_fail "relative-xdg-ignored-when-home-unconfigured" 1 "not-configured"

# 14d. Relative HOME with unset or relative XDG_CONFIG_HOME fails closed without reading planted configs.
run_env "$REL_CWD" "$B1:$B_TRAP:$SYS_PATH" "relhome" "__UNSET__" "__UNSET__"
expect_fail "relative-home-unset-xdg-rejected" 1 "not-configured"

run_env "$REL_CWD" "$B1:$B_TRAP:$SYS_PATH" "relhome" "rel" "__UNSET__"
expect_fail "relative-home-and-relative-xdg-rejected" 1 "not-configured"

# 15. Empty config file.
XDG15="$TMP/xdg15"
mkdir -p "$XDG15/place-work"
: > "$XDG15/place-work/command"
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "$XDG15" "__UNSET__"
expect_fail "empty-config-file" 1 "not-configured"

# 16. Comment-and-blank-only config file.
XDG16="$TMP/xdg16"
mkdir -p "$XDG16/place-work"
printf '# just a comment\n\n   # another\n' > "$XDG16/place-work/command"
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "$XDG16" "__UNSET__"
expect_fail "comment-only-config-file" 1 "not-configured"

# 17. Multi-line config file (two non-comment entries).
XDG17="$TMP/xdg17"
mkdir -p "$XDG17/place-work"
printf 'demo-machines\nother-machines\n' > "$XDG17/place-work/command"
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "$XDG17" "__UNSET__"
expect_fail "multi-line-config-file" 1 "invalid-command"

# 18. Config path is a directory.
XDG18="$TMP/xdg18"
mkdir -p "$XDG18/place-work/command"
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "$XDG18" "__UNSET__"
expect_fail "config-is-directory" 1 "not-configured"

# 19. Invalid command names via PLACE_WORK_CMD.
for bad_cmd in \
  "bin/demo-machines" \
  "/usr/bin/demo-machines" \
  "." \
  ".." \
  "-flag" \
  "--help" \
  "demo machines" \
  "   " \
  " demo-machines" \
  "demo;id" \
  "demo\$HOME" \
  "\$(id)" \
  "demo|cat" \
  "demo&"; do
  run_env "$WORK" "$B1:$SYS_PATH" "$H1" "__UNSET__" "$bad_cmd"
  expect_fail "invalid-env-cmd:$bad_cmd" 1 "invalid-command"
done

# 20. Newline in PLACE_WORK_CMD.
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "__UNSET__" $'demo-machines\nextra'
expect_fail "invalid-env-cmd-newline" 1 "invalid-command"

# 21. Invalid command name via config file.
XDG21="$TMP/xdg21"
mkdir -p "$XDG21/place-work"
printf '../bin/demo-machines\n' > "$XDG21/place-work/command"
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "$XDG21" "__UNSET__"
expect_fail "invalid-config-cmd" 1 "invalid-command"

# 22. Relative '.' PATH entry matching executable in CWD is rejected.
REPO_TRAP="$TMP/repo-trap"
make_checkout "$REPO_TRAP"
cp "$REPO_TRAP/bin/demo-machines" "$REPO_TRAP/demo-machines"
chmod +x "$REPO_TRAP/demo-machines"
run_env "$REPO_TRAP" ".:$B1:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "reject-dot-path" 1 "not-found"

# 23. Empty '::' and leading ':' PATH entries matching executable in CWD are rejected.
run_env "$REPO_TRAP" ":$B1:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "reject-leading-colon-path" 1 "not-found"

run_env "$REPO_TRAP" "$TMP/emptybin::$B1:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "reject-double-colon-path" 1 "not-found"

# 24. Relative directory PATH entry ('bin') matching repo-local binary is rejected.
run_env "$REPO_TRAP" "bin:$B1:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "reject-relative-dir-path" 1 "not-found"

# 25. Shell builtins (cd, echo) are ignored when absent from PATH.
EMPTY_BIN="$TMP/emptybin"
mkdir -p "$EMPTY_BIN"
for builtin_cmd in cd echo; do
  run_env "$WORK" "$EMPTY_BIN" "$H1" "__UNSET__" "$builtin_cmd"
  expect_fail "ignore-builtin:$builtin_cmd" 1 "not-found"
done

# 26. Missing command on PATH.
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "__UNSET__" "no-such-command"
expect_fail "missing-command" 1 "not-found"

# 27. Dangling symlink on PATH.
B27="$TMP/b27"
mkdir -p "$B27"
ln -s "$TMP/does-not-exist/bin/demo-machines" "$B27/demo-machines"
run_env "$WORK" "$B27:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "dangling-symlink" 1 "not-found"

# 28. Symlink loop on PATH.
B28="$TMP/b28"
mkdir -p "$B28"
ln -s "$B28/loop-b" "$B28/demo-machines"
ln -s "$B28/demo-machines" "$B28/loop-b"
run_env "$WORK" "$B28:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "symlink-loop" 1 "not-found"

# 29. Target outside bin/ (scripts/demo-machines).
C29="$TMP/c29"
B29="$TMP/b29"
mkdir -p "$C29/scripts" "$C29/docs" "$B29"
printf '#!/bin/sh\nexit 0\n' > "$C29/scripts/demo-machines"
chmod +x "$C29/scripts/demo-machines"
printf '# Guide\n' > "$C29/docs/placing-work.md"
ln -s "$C29/scripts/demo-machines" "$B29/demo-machines"
run_env "$WORK" "$B29:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "target-outside-bin" 1 "not-in-bin"

# 30. Target nested under bin/<subdir>/.
C30="$TMP/c30"
B30="$TMP/b30"
mkdir -p "$C30/bin/sub" "$C30/docs" "$B30"
printf '#!/bin/sh\nexit 0\n' > "$C30/bin/sub/demo-machines"
chmod +x "$C30/bin/sub/demo-machines"
printf '# Guide\n' > "$C30/docs/placing-work.md"
ln -s "$C30/bin/sub/demo-machines" "$B30/demo-machines"
run_env "$WORK" "$B30:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "target-nested-in-bin" 1 "not-in-bin"

# 31. Missing docs/placing-work.md.
C31="$TMP/c31"
B31="$TMP/b31"
mkdir -p "$C31/bin" "$B31"
printf '#!/bin/sh\nexit 0\n' > "$C31/bin/demo-machines"
chmod +x "$C31/bin/demo-machines"
ln -s "$C31/bin/demo-machines" "$B31/demo-machines"
run_env "$WORK" "$B31:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "missing-guide" 1 "missing-guide"

# 32. Directory at docs/placing-work.md.
C32="$TMP/c32"
B32="$TMP/b32"
mkdir -p "$C32/bin" "$C32/docs/placing-work.md" "$B32"
printf '#!/bin/sh\nexit 0\n' > "$C32/bin/demo-machines"
chmod +x "$C32/bin/demo-machines"
ln -s "$C32/bin/demo-machines" "$B32/demo-machines"
run_env "$WORK" "$B32:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
expect_fail "guide-is-directory" 1 "missing-guide"

# 33. Unreadable docs/placing-work.md (skipped when running as root).
if [ "$(id -u)" -ne 0 ]; then
  C33="$TMP/c33"
  B33="$TMP/b33"
  mkdir -p "$B33"
  make_checkout "$C33"
  chmod 000 "$C33/docs/placing-work.md"
  ln -s "$C33/bin/demo-machines" "$B33/demo-machines"
  run_env "$WORK" "$B33:$SYS_PATH" "$H1" "__UNSET__" "demo-machines"
  expect_fail "unreadable-guide" 1 "missing-guide"
  chmod 644 "$C33/docs/placing-work.md"
else
  skip=$((skip + 1))
fi

# 34. Unexpected CLI arguments exit 2.
run_env "$WORK" "$B1:$SYS_PATH" "$H1" "__UNSET__" "demo-machines" "--help"
expect_fail "unexpected-flag" 2 "usage:"

run_env "$WORK" "$B1:$SYS_PATH" "$H1" "__UNSET__" "demo-machines" "extra"
expect_fail "unexpected-arg" 2 "usage:"

echo "passed: $pass, failed: $fail, skipped: $skip"
[ "$fail" -eq 0 ]
