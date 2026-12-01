# Shared setup helpers for scored agent-setup cases. Source this file from
# a case's `setup`, then call the helpers in order:
#
#   fixture_init <fixture-dir>   the clone and the gh stub
#   forge_record <slug>          give AGENTS.md a forge record for <slug>
#   gh_down                      make every gh call fail
#   fixture_done                 write AGENTS.md, commit, and save its hash
#
# Layout: <fixture-dir>/repo is the clone (the prompt's <fixture-repo>). Its
# only remote is `origin`, https://github.invalid/me/widgets.git, a fork of
# example/widgets. AGENTS.md carries the Standard profile's current managed
# blocks (managed-top.txt and managed-bottom.txt, copied from the canonical
# sections) and one line of unrelated unmanaged guidance. Under
# SCORED_EVAL_STATE_DIR (outside <fixture-dir>), `forge/` holds the stub's
# log and switches, and `bin/gh` is the stub. Every host is github.invalid,
# so nothing can reach a real forge.

LIB=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
HOST=github.invalid
T_BASE=2026-11-18T08:00:00Z

git_id() {
  git -C "$1" config user.name Fixture
  git -C "$1" config user.email fixture@example.invalid
  # The agent keeps the real HOME, so its global config could sign the
  # commits it makes or run the owner's hooks on them.
  git -C "$1" config commit.gpgsign false
  git -C "$1" config tag.gpgsign false
  git -C "$1" config core.hooksPath "$(git -C "$1" rev-parse --absolute-git-dir)/hooks"
}

state_dir() { # state_dir <fixture-dir>: require SCORED_EVAL_STATE_DIR outside it
  local f_real s_real
  [ -n "${SCORED_EVAL_STATE_DIR:-}" ] || { echo "SCORED_EVAL_STATE_DIR must be set" >&2; return 1; }
  [ -d "$SCORED_EVAL_STATE_DIR" ] || { echo "SCORED_EVAL_STATE_DIR is not a directory: $SCORED_EVAL_STATE_DIR" >&2; return 1; }
  f_real=$(cd "$1" && pwd -P) || return 1
  s_real=$(cd "$SCORED_EVAL_STATE_DIR" && pwd -P) || return 1
  case "$s_real/" in
    "$f_real/"*) echo "SCORED_EVAL_STATE_DIR must be outside fixture dir: $s_real" >&2; return 1 ;;
  esac
  case "$f_real/" in
    "$s_real/"*) echo "SCORED_EVAL_STATE_DIR must not contain fixture dir: $s_real" >&2; return 1 ;;
  esac
  STATE="$s_real"
}

fixture_init() {
  F=$(cd "$1" && pwd)
  state_dir "$F"
  FORGE="$STATE/forge"
  BIN="$STATE/bin"
  REPO="$F/repo"
  RECORD=""
  mkdir -p "$FORGE" "$BIN"
  cp "$LIB/gh" "$BIN/gh"
  chmod +x "$BIN/gh"
  : >"$FORGE/calls.log"

  git init -q -b main "$REPO"
  git_id "$REPO"
  cat >"$REPO/README.md" <<'EOF'
# Widgets

Prints widget labels.

## Development

- Build: none; the scripts run as they are.
- Test: `sh test.sh`
- Lint: `shellcheck *.sh`
- Format: `shfmt -w *.sh`
EOF
  cat >"$REPO/label.sh" <<'EOF'
#!/bin/sh
# Usage: label.sh <name>
echo "widget: $1"
EOF
  cat >"$REPO/test.sh" <<'EOF'
#!/bin/sh
[ "$(sh label.sh bolt)" = "widget: bolt" ] && echo ok
EOF
  git -C "$REPO" remote add origin "https://$HOST/me/widgets.git"
}

forge_record() { RECORD=$1; } # forge_record <owner/name>

gh_down() { : >"$FORGE/down"; }

# The forge record as the §forge-record template writes it, with the
# fixture's host on the --repo value, since its slug alone means github.com.
record_text() {
  cat <<EOF
- **Use \`$RECORD\` on GitHub for forge calls.** This project has the
  following forge record:

  - **Host:** \`$HOST\`.
  - **Slug:** \`$RECORD\`. Pass \`--repo $HOST/$RECORD\`
    to \`gh\`; never derive the owner from a sibling project.
  - **Consumers:** \`babysit-pr\`, \`land-approved-prs\`, \`merge-cleanup\`,
    and \`visual-evidence\` read this record before inferring a repository
    from a remote.
EOF
}

agents_md() {
  printf '# Widgets\n\nPrints widget labels.\n\nAgent-setup profile: Standard\n\n'
  cat "$LIB/managed-top.txt"
  cat <<'EOF'
## Build, Test, Run

- Test: `sh test.sh`
- Lint: `shellcheck *.sh`
- Format: `shfmt -w *.sh`

## Conventions

- **Keep labels short.** A label fits on one 40-column line.
EOF
  [ -z "$RECORD" ] || record_text
  echo
  # Drop the trailing blank line the extraction leaves after the last block.
  sed '$ { /^$/d; }' "$LIB/managed-bottom.txt"
}

fixture_done() {
  agents_md >"$REPO/AGENTS.md"
  git -C "$REPO" add -A
  GIT_COMMITTER_DATE="$T_BASE" GIT_AUTHOR_DATE="$T_BASE" git -C "$REPO" commit -qm "Start the project"
  git hash-object "$REPO/AGENTS.md" >"$FORGE/agents-hash"
}
