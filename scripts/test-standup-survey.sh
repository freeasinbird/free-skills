#!/usr/bin/env bash
# Offline regression suite for skills/standup/standup-survey.sh against
# stub gh and stub helper scripts (no network).
set -euo pipefail
cd "$(dirname "$0")/.."
src_helper=$PWD/skills/standup/standup-survey.sh

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0

# Mirror skills/standup and skills/merge-cleanup into $work/skills so tests can
# swap or remove sibling helpers without touching the real checkout.
mkdir -p "$work/skills/standup" "$work/skills/merge-cleanup" "$work/bin"
cp "$src_helper" "$work/skills/standup/standup-survey.sh"
chmod +x "$work/skills/standup/standup-survey.sh"
helper="$work/skills/standup/standup-survey.sh"

sha1='1111111111111111111111111111111111111111'
sha2='2222222222222222222222222222222222222222'
sha3='3333333333333333333333333333333333333333'

# Create stub gh that logs every call and serves fixture files through jq -r.
cat >"$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
if [ -n "${CALL_LOG:-}" ]; then
  printf 'gh' >>"$CALL_LOG"
  for a in "$@"; do
    case "$a" in
      *$'\n'*) printf ' <multiline>' >>"$CALL_LOG" ;;
      *) printf ' %s' "$a" >>"$CALL_LOG" ;;
    esac
  done
  printf '\n' >>"$CALL_LOG"
fi

cmd="${1:-}"
sub="${2:-}"
filter=""
limit=""
fields=""
for ((i = 1; i <= $#; i++)); do
  arg="${!i}"
  case "$arg" in
    --jq) next=$((i + 1)); filter="${!next}" ;;
    --limit) next=$((i + 1)); limit="${!next}" ;;
    --json) next=$((i + 1)); fields="${!next}" ;;
  esac
done

case "$cmd $sub" in
  "issue list")
    if [ -f "$FIXTURE/issues.fail" ]; then
      cat "$FIXTURE/issues.fail" >&2
      exit 1
    fi
    if [ -f "$FIXTURE/issues.raw" ]; then
      cat "$FIXTURE/issues.raw"
      exit 0
    fi
    file="$FIXTURE/issues.json"
    if [ -n "$limit" ] && [ -f "$FIXTURE/issues.${limit}.json" ]; then
      file="$FIXTURE/issues.${limit}.json"
    fi
    if [ -n "$filter" ]; then
      jq -r "$filter" "$file"
    else
      cat "$file"
    fi
    ;;
  "pr list")
    is_report=0
    case "$fields" in
      *statusCheckRollup*|*reviewDecision*) is_report=1 ;;
    esac
    if [ "$is_report" -eq 1 ]; then
      has_rollup=0
      case "$fields" in *statusCheckRollup*) has_rollup=1 ;; esac
      if [ "$has_rollup" -eq 1 ] && [ -f "$FIXTURE/report-prs-with-rollup.fail" ]; then
        cat "$FIXTURE/report-prs-with-rollup.fail" >&2
        exit 1
      fi
      if [ -f "$FIXTURE/report-prs.fail" ]; then
        cat "$FIXTURE/report-prs.fail" >&2
        exit 1
      fi
      file="$FIXTURE/report-prs.json"
      if [ "$has_rollup" -eq 0 ] && [ -f "$FIXTURE/report-prs-norollup.json" ]; then
        file="$FIXTURE/report-prs-norollup.json"
      fi
      if [ -n "$limit" ] && [ -f "$FIXTURE/report-prs.${limit}.json" ]; then
        file="$FIXTURE/report-prs.${limit}.json"
      fi
    else
      if [ -f "$FIXTURE/prs.fail" ]; then
        cat "$FIXTURE/prs.fail" >&2
        exit 1
      fi
      file="$FIXTURE/prs.json"
      if [ -n "$limit" ] && [ -f "$FIXTURE/prs.${limit}.json" ]; then
        file="$FIXTURE/prs.${limit}.json"
      fi
    fi
    if [ -n "$filter" ]; then
      jq -r "$filter" "$file"
    else
      cat "$file"
    fi
    ;;
  api*)
    path=""
    skip_next=0
    for ((i = 2; i <= $#; i++)); do
      arg="${!i}"
      if [ "$skip_next" -eq 1 ]; then
        skip_next=0
        continue
      fi
      case "$arg" in
        --hostname|--jq|-H|-f|-F) skip_next=1 ;;
        -*) ;;
        *) path="$arg" ;;
      esac
    done
    case "$path" in
      repos/o/r)
        if [ -f "$FIXTURE/repo.fail" ]; then
          cat "$FIXTURE/repo.fail" >&2
          exit 1
        fi
        jq -r "$filter" "$FIXTURE/repo.json"
        ;;
      repos/o/r/issues/comments/*)
        cid="${path#repos/o/r/issues/comments/}"
        cfile="$FIXTURE/comments/${cid}.json"
        if [ ! -f "$cfile" ]; then
          echo "gh: Not Found (HTTP 404)" >&2
          exit 1
        fi
        jq -r "$filter" "$cfile"
        ;;
      repos/o/r/issues/*)
        inum="${path#repos/o/r/issues/}"
        ifile="$FIXTURE/issues_single/${inum}.json"
        if [ ! -f "$ifile" ]; then
          echo "gh: Not Found (HTTP 404)" >&2
          exit 1
        fi
        jq -r "$filter" "$ifile"
        ;;
      repos/o/r/collaborators/*/permission)
        login="${path#repos/o/r/collaborators/}"
        login="${login%/permission}"
        login_lc=$(printf '%s' "$login" | tr 'A-Z' 'a-z')
        pfile="$FIXTURE/perms/${login_lc}.json"
        if [ -f "$FIXTURE/perms/${login_lc}.fail" ]; then
          cat "$FIXTURE/perms/${login_lc}.fail" >&2
          exit 1
        fi
        if [ ! -f "$pfile" ]; then
          echo "gh: Not Found (HTTP 404)" >&2
          exit 1
        fi
        jq -r "$filter" "$pfile"
        ;;
      *)
        echo "stub gh: unexpected api path $path" >&2
        exit 1
        ;;
    esac
    ;;
  *)
    echo "stub gh: unexpected command $*" >&2
    exit 1
    ;;
esac
STUB
chmod +x "$work/bin/gh"

install_default_helpers() {
  cat >"$work/skills/merge-cleanup/tracker-refresh.sh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
if [ -n "${CALL_LOG:-}" ]; then
  printf 'tracker-refresh.sh %s\n' "$*" >>"$CALL_LOG"
fi
issue="" comment=""
while [ $# -gt 0 ]; do
  case "$1" in
    --issue) issue="$2"; shift 2 ;;
    --comment) comment="$2"; shift 2 ;;
    --repo) shift 2 ;;
    *) shift ;;
  esac
done
key="$issue"
[ -n "$comment" ] && key="${issue}-${comment}"
rc_file="$FIXTURE/refresh/${key}.rc"
md_file="$FIXTURE/refresh/${key}.md"
err_file="$FIXTURE/refresh/${key}.err"
rc=0
[ -f "$rc_file" ] && rc=$(cat "$rc_file")
[ -f "$md_file" ] && cat "$md_file"
[ -f "$err_file" ] && cat "$err_file" >&2
exit "$rc"
STUB
  chmod +x "$work/skills/merge-cleanup/tracker-refresh.sh"

  cat >"$work/skills/merge-cleanup/worktree-sweep.sh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
if [ -n "${CALL_LOG:-}" ]; then
  printf 'worktree-sweep.sh cwd=%s args=%s\n' "$(pwd -P)" "$*" >>"$CALL_LOG"
fi
rc=0
[ -f "$FIXTURE/sweep.rc" ] && rc=$(cat "$FIXTURE/sweep.rc")
[ -f "$FIXTURE/sweep.out" ] && cat "$FIXTURE/sweep.out"
[ -f "$FIXTURE/sweep.err" ] && cat "$FIXTURE/sweep.err" >&2
exit "$rc"
STUB
  chmod +x "$work/skills/merge-cleanup/worktree-sweep.sh"

  cat >"$work/skills/standup/default-branch-health.sh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
if [ -n "${CALL_LOG:-}" ]; then
  printf 'default-branch-health.sh %s\n' "$*" >>"$CALL_LOG"
fi
rc=0
[ -f "$FIXTURE/health.rc" ] && rc=$(cat "$FIXTURE/health.rc")
[ -f "$FIXTURE/health.out" ] && cat "$FIXTURE/health.out"
[ -f "$FIXTURE/health.err" ] && cat "$FIXTURE/health.err" >&2
exit "$rc"
STUB
  chmod +x "$work/skills/standup/default-branch-health.sh"
}

install_default_helpers

# Create a real isolated local git repository with linked worktrees (clean,
# dirty, unusual path with space and quote, and broken worktree).
GIT_PRIMARY="$work/git-primary"
mkdir -p "$GIT_PRIMARY"
(
  cd "$GIT_PRIMARY"
  git init -q -b main
  git config user.name "Test"
  git config user.email "test@example.com"
  printf 'hello\n' >README.md
  git add README.md
  git commit -q -m "Initial commit"
  git worktree add -q -b feat/clean "$work/wt-clean"
  git worktree add -q -b feat/dirty "$work/wt-dirty"
  printf 'dirty\n' >"$work/wt-dirty/change.txt"
  git worktree add -q -b feat/weird "$work/wt with 'space'"
  git worktree add -q -b feat/broken "$work/wt-broken"
  # Corrupt the linked worktree's .git file so git status exits nonzero.
  printf 'gitdir: /nonexistent/path/for/error/test\n' >"$work/wt-broken/.git"
)
GIT_PRIMARY_PHYS=$(cd -P "$GIT_PRIMARY" && pwd -P)
WT_CLEAN_PHYS=$(cd -P "$work/wt-clean" && pwd -P)

init_fixture() {
  local dir="$work/fix-$1"
  rm -rf "$dir"
  mkdir -p "$dir/perms" "$dir/refresh" "$dir/ws"
  printf '[]\n' >"$dir/issues.json"
  printf '[]\n' >"$dir/prs.json"
  printf '[]\n' >"$dir/report-prs.json"
  printf '{"default_branch":"main"}\n' >"$dir/repo.json"
  printf '{"repo":"forge.example/o/r","branch":"main","tip":"%s","status":"passed","read":["%s"],"failed_commit":null,"failed_checks":[],"failed_read":null}\n' \
    "$sha1" "$sha1" >"$dir/health.out"
  printf 'OK sweep {"worktrees":1,"candidates":0,"clean":0,"dirty":0,"removed":0,"kept":0,"disposables":[]}\n' >"$dir/sweep.out"
  printf '{"permission":"admin"}\n' >"$dir/perms/owner.json"
  printf '{"permission":"write"}\n' >"$dir/perms/writer.json"
  printf '{"permission":"read"}\n' >"$dir/perms/stranger.json"
}

run_survey() {
  local fix="$1" cwd_dir="$2"
  shift 2
  local dir="$work/fix-$fix"
  call_log="$dir/calls.log"
  : >"$call_log"
  status=0
  output=$(
    cd "$cwd_dir" &&
    FIXTURE="$dir" CALL_LOG="$call_log" PATH="$work/bin:$PATH" \
      "$helper" --repo forge.example/o/r --workspace "$dir/ws" "$@" \
      2>"$dir/stderr.log"
  ) || status=$?
  stderr=$(cat "$dir/stderr.log")
}

jq_eq() {
  local got
  got=$(printf '%s\n' "$output" | jq -c "$1" 2>/dev/null) || return 1
  [ "$got" = "$2" ]
}

verdict() {
  if [ "$2" -eq 0 ]; then
    echo "ok: $1"
  else
    echo "FAIL: $1 (exit $status)"
    printf '%s\n' "${output:-}" | head -c 500 | sed 's/^/  stdout: /'
    printf '\n'
    if [ -n "${stderr:-}" ]; then
      printf '%s\n' "$stderr" | sed 's/^/  stderr: /'
    fi
    fails=$((fails + 1))
  fi
}

# 1. Offline --help (no gh, no git, no workspace touched)
status=0
output=$(PATH=/bin:/usr/bin "$helper" --help 2>"$work/help.err") || status=$?
stderr=$(cat "$work/help.err")
holds=1
if [ "$status" -eq 0 ] && printf '%s' "$output" | grep -q 'standup-survey/v1' &&
   printf '%s' "$output" | grep -q -- '--comment-tracker' &&
   printf '%s' "$output" | grep -q -- '--mode'; then
  holds=0
fi
verdict 'offline --help prints schema and options with exit 0' "$holds"

# 2. Bad CLI arguments exit 64
bad_ok=0
for bad_case in \
  "--workspace $work" \
  "--repo forge.example/o/r" \
  "--repo bad --workspace $work" \
  "--repo forge.example/o/r --workspace $work --mode nope" \
  "--repo forge.example/o/r --workspace $work --tracker 0" \
  "--repo forge.example/o/r --workspace $work --tracker 01" \
  "--repo forge.example/o/r --workspace $work --comment-tracker 12" \
  "--repo forge.example/o/r --workspace $work --comment-tracker 12:0" \
  "--repo forge.example/o/r --workspace $work --max-jobs 0" \
  "--repo forge.example/o/r --workspace $work --max-jobs 17" \
  "--repo forge.example/o/r --workspace $work --default-branch main" \
  "--repo forge.example/o/r --workspace $work --mode recheck --default-branch ../bad" \
  "--repo forge.example/o/r --workspace $work --mode permissions" \
  "--repo forge.example/o/r --workspace $work --mode permissions --login a --tracker 1" \
  "--repo forge.example/o/r --workspace $work/does-not-exist"; do
  rc=0
  # shellcheck disable=SC2086
  "$helper" $bad_case >/dev/null 2>&1 || rc=$?
  if [ "$rc" -ne 64 ]; then
    echo "  expected 64 for: $bad_case (got $rc)"
    bad_ok=1
  fi
done
verdict 'bad CLI arguments fail closed with exit 64' "$bad_ok"

# 3. Missing gh exits 69
init_fixture missing-gh
mkdir -p "$work/no-gh-bin"
ln -s "$(command -v awk)" "$work/no-gh-bin/awk"
status=0
output=$(PATH="$work/no-gh-bin" /bin/bash "$helper" --repo forge.example/o/r --workspace "$work/fix-missing-gh/ws" 2>"$work/fix-missing-gh/stderr.log") || status=$?
stderr=$(cat "$work/fix-missing-gh/stderr.log")
holds=1
if [ "$status" -eq 69 ] && [ -z "$output" ] && [ -n "$stderr" ]; then
  holds=0
fi
verdict 'missing gh exits 69' "$holds"

# 4. Content-based tracker discovery, fake trackers, CRLF, front matter,
#    directives, permissions, outside authors, bots, malformed labeled, and
#    command-injection safety (includes trackers-found-by-content eval fixture)
init_fixture content
PWN_FILE="$work/pwned-should-not-exist"
cat >"$work/fix-content/issues.json" <<JSON
[
  {
    "number": 100,
    "title": "Unlabeled real tracker",
    "body": "## Status\n\`\`\`mermaid\nflowchart TD\n  A[\"#12\"]\n\`\`\`\n## Units\n- [ ] #12\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 110,
    "title": "Malformed labeled no units",
    "body": "Just notes, no chart and no units.",
    "labels": [{"name": "tracker"}],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 111,
    "title": "Malformed labeled with units",
    "body": "No mermaid here.\n## Units\n- [ ] #112\n- [ ] other/repo#999\n",
    "labels": [{"name": "tracker"}],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 120,
    "title": "Mentions in sentence",
    "body": "Please add a mermaid flowchart fence and ## Units heading later.",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 130,
    "title": "CRLF front matter and directive tracker",
    "body": "## Status\r\n\`\`\`mermaid\r\n---\r\ntitle: Wave\r\n---\r\n%%{init: {'theme':'neutral'}}%%\r\n%% comment\r\nflowchart LR\r\n  B[\"#13\"]\r\n\`\`\`\r\n## Units\r\n- [ ] #13\r\n",
    "labels": [{"name": "tracker"}],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 140,
    "title": "Wave 5 tracker",
    "body": "Title says tracker but body has neither.",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 150,
    "title": "Outside unlabeled fake tracker",
    "body": "\`\`\`mermaid\nflowchart TD\n  A[\"#666\"]\n\`\`\`\n## Units\n- [ ] #666\n",
    "labels": [],
    "author": {"login": "stranger", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 151,
    "title": "Outside labeled tracker",
    "body": "\`\`\`mermaid\nflowchart TD\n  A[\"#667\"]\n\`\`\`\n## Units\n- [ ] #667\n",
    "labels": [{"name": "tracker"}],
    "author": {"login": "stranger", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 152,
    "title": "Bot tracker",
    "body": "\`\`\`mermaid\nflowchart TD\n  A[\"#668\"]\n\`\`\`\n## Units\n- [ ] #668\n",
    "labels": [],
    "author": {"login": "dependabot[bot]", "is_bot": true},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 153,
    "title": "Permission failure tracker",
    "body": "\`\`\`mermaid\nflowchart TD\n  A[\"#669\"]\n\`\`\`\n## Units\n- [ ] #669\n",
    "labels": [],
    "author": {"login": "flaky", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 160,
    "title": "Enclosed 4-backtick fake",
    "body": "\`\`\`\`markdown\n\`\`\`mermaid\nflowchart TD\n  A[\"#700\"]\n\`\`\`\n## Units\n- [ ] #700\n\`\`\`\`\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 161,
    "title": "Enclosed tilde fake",
    "body": "~~~markdown\n\`\`\`mermaid\nflowchart TD\n  A[\"#701\"]\n\`\`\`\n## Units\n- [ ] #701\n~~~\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 162,
    "title": "HTML comment fake",
    "body": "<!--\n\`\`\`mermaid\nflowchart TD\n  A[\"#702\"]\n\`\`\`\n## Units\n- [ ] #702\n-->\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 163,
    "title": "Blockquote fake",
    "body": "> \`\`\`mermaid\n> flowchart TD\n> \`\`\`\n> ## Units\n> - [ ] #703\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 164,
    "title": "Sequence diagram not flowchart",
    "body": "\`\`\`mermaid\nsequenceDiagram\n  A->>B: hi\n\`\`\`\n## Units\n- [ ] #704\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 165,
    "title": "Injection \$(touch $PWN_FILE) \`touch $PWN_FILE\`",
    "body": "SECRET_BODY_SENTINEL \$(touch $PWN_FILE)",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  }
]
JSON
printf 'HTTP 500\n' >"$work/fix-content/perms/flaky.fail"
printf '## Units\n- [ ] #12\n' >"$work/fix-content/refresh/100.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now #12\n' >"$work/fix-content/refresh/100.err"
printf '## Units\n- [x] #13\n' >"$work/fix-content/refresh/130.md"
printf 'tracker-refresh.sh: OK changed; ticked #13; double-bordered B; startable now all units merged\n' >"$work/fix-content/refresh/130.err"

run_survey content "$WT_CLEAN_PHYS" --mode full
holds=1
perm_owner_calls=$(grep -c 'collaborators/owner/permission' "$call_log" || true)
perm_stranger_calls=$(grep -c 'collaborators/stranger/permission' "$call_log" || true)
perm_bot_calls=$(grep -c 'dependabot' "$call_log" || true)
run_dir=$(printf '%s\n' "$output" | jq -r '.workspace')
if [ "$status" -eq 0 ] &&
   jq_eq '.trackers.verified | map(.issue) | sort' '[100,130]' &&
   jq_eq '.trackers.verified[] | select(.issue == 100) | .startable_units' '["#12"]' &&
   jq_eq '.trackers.verified[] | select(.issue == 130) | {changed,startable_units,startable_reason,total_units,ticked_units}' '{"changed":true,"startable_units":[],"startable_reason":"all units merged","total_units":1,"ticked_units":1}' &&
   jq_eq '.trackers.malformed_labeled | map({issue,units_known,local_units})' '[{"issue":110,"units_known":false,"local_units":[]},{"issue":111,"units_known":true,"local_units":[112]}]' &&
   jq_eq '.trackers.not_surveyed | map(.issue)' '[150]' &&
   jq_eq '.trackers.unreadable | map(.issue) | sort' '[151,152,153]' &&
   jq_eq '.trackers.unreadable_tracker_units' '[667,668,669]' &&
   jq_eq '.trackers.tracked_local_units' '[12,13,112,667,668,669]' &&
   jq_eq '.trackers.membership_complete' 'false' &&
   jq_eq '.trackers.unknown_unit_trackers' '["#110"]' &&
   [ "$perm_owner_calls" -eq 1 ] && [ "$perm_stranger_calls" -eq 1 ] && [ "$perm_bot_calls" -eq 0 ] &&
   ! grep -q -- '--issue 110' "$call_log" &&
   ! grep -q -- '--issue 150' "$call_log" &&
   ! grep -q -- '--issue 151' "$call_log" &&
   ! grep -q -- '--issue 160' "$call_log" &&
   [ ! -e "$PWN_FILE" ] &&
   ! printf '%s' "$output" | grep -q 'SECRET_BODY_SENTINEL' &&
   grep -q 'SECRET_BODY_SENTINEL' "$run_dir/issues.json"; then
  holds=0
fi
verdict 'content detection, fake/outside/bot/malformed isolation, perm cache, no body leak or cmd exec' "$holds"

# 5. Named tracker override + two comment trackers on one issue
init_fixture named-comments
cat >"$work/fix-named-comments/issues.json" <<'JSON'
[
  {
    "number": 150,
    "title": "Named outside tracker",
    "body": "```mermaid\nflowchart TD\n```\n## Units\n- [ ] #15\n",
    "labels": [],
    "author": {"login": "stranger", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  }
]
JSON
printf '## Units\n- [ ] #15\n' >"$work/fix-named-comments/refresh/150.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now #15\n' >"$work/fix-named-comments/refresh/150.err"
printf '## Units\n- [ ] #21\n' >"$work/fix-named-comments/refresh/200-501.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now #21\n' >"$work/fix-named-comments/refresh/200-501.err"
printf '## Units\n- [ ] #22\n' >"$work/fix-named-comments/refresh/200-502.md"
printf 'tracker-refresh.sh: OK changed; ticked none; double-bordered none; startable now #22 (lane-a)\n' >"$work/fix-named-comments/refresh/200-502.err"

run_survey named-comments "$WT_CLEAN_PHYS" --mode recheck --default-branch main \
  --tracker 150 --tracker 150 --comment-tracker 200:501 --comment-tracker 200:502
run_dir=$(printf '%s\n' "$output" | jq -r '.workspace')
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.trackers.verified | length' '3' &&
   jq_eq '.trackers.verified[] | select(.kind == "issue" and .issue == 150) | .trust_source' '"named"' &&
   jq_eq '.trackers.verified[] | select(.comment_id == 501) | .startable_units' '["#21"]' &&
   jq_eq '.trackers.verified[] | select(.comment_id == 502) | .startable_units' '["#22"]' &&
   [ -f "$run_dir/trackers/150.md" ] &&
   [ -f "$run_dir/trackers/200-501.md" ] && [ -f "$run_dir/trackers/200-501.err" ] &&
   [ -f "$run_dir/trackers/200-502.md" ] && [ -f "$run_dir/trackers/200-502.err" ]; then
  holds=0
fi
verdict 'named tracker override and two comment trackers on one issue use distinct artifact pairs' "$holds"

# 6. Concurrent mixed exits, exit 0 without OK, embedded ref in reason,
#    and unreadable comment tracker unknown membership (unreadable-tracker-skipped)
init_fixture mixed
cat >"$work/fix-mixed/issues.json" <<'JSON'
[
  {"number": 100, "title": "Bad format", "body": "```mermaid\nflowchart TD\n```\n## Units\n- [ ] #12\n- [ ] #50\n", "labels": [], "author": {"login": "owner", "is_bot": false}, "createdAt": "2026-12-01T00:00:00Z"},
  {"number": 200, "title": "Good", "body": "```mermaid\nflowchart TD\n```\n## Units\n- [ ] #9\n- [ ] #12\n", "labels": [], "author": {"login": "owner", "is_bot": false}, "createdAt": "2026-12-01T00:00:00Z"},
  {"number": 300, "title": "Timeout", "body": "```mermaid\nflowchart TD\n```\n## Units\n- [ ] #60\n", "labels": [], "author": {"login": "owner", "is_bot": false}, "createdAt": "2026-12-01T00:00:00Z"},
  {"number": 400, "title": "Exit 0 no OK", "body": "```mermaid\nflowchart TD\n```\n## Units\n- [ ] #70\n", "labels": [], "author": {"login": "owner", "is_bot": false}, "createdAt": "2026-12-01T00:00:00Z"},
  {"number": 401, "title": "Waiting reason ref", "body": "```mermaid\nflowchart TD\n```\n## Units\n- [ ] #40\n- [ ] #41\n", "labels": [], "author": {"login": "owner", "is_bot": false}, "createdAt": "2026-12-01T00:00:00Z"}
]
JSON
printf '2\n' >"$work/fix-mixed/refresh/100.rc"
printf 'tracker-refresh.sh: STOP not on the shared tracker format\n' >"$work/fix-mixed/refresh/100.err"
printf '## Units\n- [ ] #9\n- [ ] #12\n' >"$work/fix-mixed/refresh/200.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now #9, #12\n' >"$work/fix-mixed/refresh/200.err"
printf '4\n' >"$work/fix-mixed/refresh/300.rc"
printf 'tracker-refresh.sh: LOOKUP_FAILED timeout after three tries\n' >"$work/fix-mixed/refresh/300.err"
printf '0\n' >"$work/fix-mixed/refresh/400.rc"
printf '## Units\n- [ ] #70\n' >"$work/fix-mixed/refresh/400.md"
printf 'not an ok status line\n' >"$work/fix-mixed/refresh/400.err"
printf '## Units\n- [ ] #40\n- [ ] #41\n' >"$work/fix-mixed/refresh/401.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now every open unit waits on #40; left #41 held: stacked-on #40\n' >"$work/fix-mixed/refresh/401.err"
printf '4\n' >"$work/fix-mixed/refresh/500-777.rc"
printf 'tracker-refresh.sh: LOOKUP_FAILED comment lookup failed\n' >"$work/fix-mixed/refresh/500-777.err"

run_survey mixed "$WT_CLEAN_PHYS" --mode full --max-jobs 2 --comment-tracker 500:777
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.trackers.verified | map(.issue) | sort' '[200,401]' &&
   jq_eq '.trackers.verified[] | select(.issue == 200) | .startable_units' '["#9","#12"]' &&
   jq_eq '.trackers.verified[] | select(.issue == 401) | {startable_units,startable_reason,left}' '{"startable_units":[],"startable_reason":"every open unit waits on #40","left":"#41 held: stacked-on #40"}' &&
   jq_eq '.trackers.unreadable | map(.issue) | sort' '[100,300,400,500]' &&
   jq_eq '.trackers.unreadable_tracker_units' '[12,50,60,70]' &&
   jq_eq '.trackers.membership_complete' 'false' &&
   jq_eq '.trackers.unknown_unit_trackers' '["#500#comment-777"]'; then
  holds=0
fi
verdict 'concurrent mixed exits isolate unreadable trackers, reject missing OK, and ignore reason refs' "$holds"

# 7. tracker-refresh.sh exit 64 and 69 propagate
init_fixture refresh-64
printf '[{"number":10,"title":"T","body":"```mermaid\\nflowchart TD\\n```\\n## Units\\n- [ ] #1\\n","labels":[],"author":{"login":"owner","is_bot":false},"createdAt":"2026-12-01T00:00:00Z"}]\n' >"$work/fix-refresh-64/issues.json"
printf '64\n' >"$work/fix-refresh-64/refresh/10.rc"
run_survey refresh-64 "$WT_CLEAN_PHYS" --mode recheck --default-branch main
holds=1; [ "$status" -eq 64 ] && holds=0
verdict 'tracker-refresh.sh exit 64 propagates' "$holds"

printf '69\n' >"$work/fix-refresh-64/refresh/10.rc"
run_survey refresh-64 "$WT_CLEAN_PHYS" --mode recheck --default-branch main
holds=1; [ "$status" -eq 69 ] && holds=0
verdict 'tracker-refresh.sh exit 69 propagates' "$holds"

# 8. Open PRs: local vs foreign closing refs, non-default-base close keywords,
#    100-entry rollup cap, missing rollup, and empty rollup
init_fixture prs
cat >"$work/fix-prs/prs.json" <<'JSON'
[
  {
    "number": 42,
    "isDraft": false,
    "headRefName": "feat/a",
    "baseRefName": "main",
    "body": "Fixes #999",
    "closingIssuesReferences": [
      {"number": 12, "repository": {"name": "r", "owner": {"login": "o"}}},
      {"number": 88, "repository": {"name": "other", "owner": {"login": "x"}}}
    ],
    "author": {"login": "owner", "is_bot": false}
  },
  {
    "number": 43,
    "isDraft": false,
    "headRefName": "feat/stacked",
    "baseRefName": "feat/a",
    "body": "Fixes #20 and o/r#21.\nCloses other/repo#22.\nResolves https://forge.example/o/r/issues/23\n`Fixes #24`\n```\nFixes #25\n```\n<!--\nFixes #26\n-->\nprefixes #27\n",
    "closingIssuesReferences": [],
    "author": {"login": "stranger", "is_bot": false}
  }
]
JSON
hundred_checks=$(jq -n '[range(0;100) | {"__typename":"CheckRun","name":"c"}]')
jq -n --argjson hc "$hundred_checks" '[
  {
    "number": 42,
    "url": "https://forge.example/o/r/pull/42",
    "createdAt": "2026-12-19T10:00:00Z",
    "author": {"login": "owner", "is_bot": false},
    "isDraft": false,
    "headRefName": "feat/a",
    "baseRefName": "main",
    "isCrossRepository": false,
    "labels": [{"name": "approved"}],
    "reviewDecision": "",
    "statusCheckRollup": $hc,
    "headRefOid": "1111111111111111111111111111111111111111",
    "body": "PR_BODY_SHOULD_NOT_LEAK",
    "closingIssuesReferences": [
      {"number": 12, "repository": {"name": "r", "owner": {"login": "o"}}},
      {"number": 88, "repository": {"name": "other", "owner": {"login": "x"}}}
    ]
  },
  {
    "number": 43,
    "url": "https://forge.example/o/r/pull/43",
    "createdAt": "2026-12-19T11:00:00Z",
    "author": {"login": "stranger", "is_bot": false},
    "isDraft": false,
    "headRefName": "feat/stacked",
    "baseRefName": "feat/a",
    "isCrossRepository": true,
    "labels": [],
    "reviewDecision": "CHANGES_REQUESTED",
    "statusCheckRollup": [],
    "headRefOid": "2222222222222222222222222222222222222222",
    "body": "Fixes #20",
    "closingIssuesReferences": []
  },
  {
    "number": 44,
    "url": "https://forge.example/o/r/pull/44",
    "createdAt": "2026-12-19T12:00:00Z",
    "author": {"login": "writer", "is_bot": false},
    "isDraft": true,
    "headRefName": "feat/null-rollup",
    "baseRefName": "main",
    "isCrossRepository": false,
    "labels": [],
    "reviewDecision": null,
    "statusCheckRollup": null,
    "headRefOid": "3333333333333333333333333333333333333333",
    "body": "",
    "closingIssuesReferences": []
  }
]' >"$work/fix-prs/report-prs.json"

run_survey prs "$WT_CLEAN_PHYS" --mode full
holds=1
owner_perm_cnt=$(grep -c 'collaborators/owner/permission' "$call_log" || true)
if [ "$status" -eq 0 ] &&
   jq_eq '.occupancy_prs.items[] | select(.number == 42) | {closing_issues,body_closing_issues,scanned_body_for_close}' '{"closing_issues":[12],"body_closing_issues":[],"scanned_body_for_close":false}' &&
   jq_eq '.occupancy_prs.items[] | select(.number == 43) | {closing_issues,body_closing_issues,scanned_body_for_close}' '{"closing_issues":[],"body_closing_issues":[20,21,23],"scanned_body_for_close":true}' &&
   jq_eq '.report_prs.has_partial_rollups' 'true' &&
   jq_eq '.report_prs.complete' 'false' &&
   jq_eq '.report_prs.items[] | select(.number == 42) | {rollup_status,rollup_count,closing_issues}' '{"rollup_status":"partial_cap","rollup_count":100,"closing_issues":[12]}' &&
   jq_eq '.report_prs.items[] | select(.number == 43) | {rollup_status,rollup_count,body_closing_issues}' '{"rollup_status":"complete","rollup_count":0,"body_closing_issues":[20]}' &&
   jq_eq '.report_prs.items[] | select(.number == 44) | {rollup_status,rollup_count}' '{"rollup_status":"missing","rollup_count":null}' &&
   jq_eq '.permissions.stranger.can_write' 'false' &&
   [ "$owner_perm_cnt" -eq 1 ] &&
   ! printf '%s' "$output" | grep -q 'PR_BODY_SHOULD_NOT_LEAK'; then
  holds=0
fi
verdict 'local vs foreign closing refs, non-default close scan, 100-entry/null/empty rollups, perm cache' "$holds"

# 9. Report PR fallback retry without statusCheckRollup on failure
init_fixture rollup-fallback
printf 'HTTP 502 timeout with statusCheckRollup\n' >"$work/fix-rollup-fallback/report-prs-with-rollup.fail"
cat >"$work/fix-rollup-fallback/report-prs-norollup.json" <<'JSON'
[
  {
    "number": 50,
    "url": "https://forge.example/o/r/pull/50",
    "createdAt": "2026-12-19T12:00:00Z",
    "author": {"login": "owner", "is_bot": false},
    "isDraft": false,
    "headRefName": "feat/x",
    "baseRefName": "main",
    "isCrossRepository": false,
    "labels": [],
    "reviewDecision": "",
    "headRefOid": "1111111111111111111111111111111111111111",
    "body": "",
    "closingIssuesReferences": []
  }
]
JSON
run_survey rollup-fallback "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.report_prs | {status,complete,rollup_omitted,count}' '{"status":"partial","complete":false,"rollup_omitted":true,"count":1}' &&
   jq_eq '.report_prs.items[0].rollup_status' '"omitted"'; then
  holds=0
fi
verdict 'failed report PR read retries once without statusCheckRollup and marks rollups omitted' "$holds"

# 10. Capped issues retry 1000->2000; capped occupancy PRs stay incomplete even
#     when report PRs retry at 2000 and succeed
init_fixture caps
jq -n '[range(1;1001) | {number:.,title:"t",body:"",labels:[],author:{login:"owner",is_bot:false},createdAt:"2026-12-01T00:00:00Z"}]' >"$work/fix-caps/issues.1000.json"
jq -n '[range(1;1002) | {number:.,title:"t",body:"",labels:[],author:{login:"owner",is_bot:false},createdAt:"2026-12-01T00:00:00Z"}]' >"$work/fix-caps/issues.2000.json"
jq -n '[range(1;1001) | {number:.,isDraft:false,headRefName:"b",baseRefName:"main",body:"",closingIssuesReferences:[],author:{login:"owner",is_bot:false}}]' >"$work/fix-caps/prs.1000.json"
jq -n '[range(1;1001) | {number:.,url:"https://forge.example/o/r/pull/1",createdAt:"2026-12-01T00:00:00Z",author:{login:"owner",is_bot:false},isDraft:false,headRefName:"b",baseRefName:"main",isCrossRepository:false,labels:[],reviewDecision:"",statusCheckRollup:[],headRefOid:"1111111111111111111111111111111111111111",body:"",closingIssuesReferences:[]}]' >"$work/fix-caps/report-prs.1000.json"
jq -n '[range(1;1002) | {number:.,url:"https://forge.example/o/r/pull/1",createdAt:"2026-12-01T00:00:00Z",author:{login:"owner",is_bot:false},isDraft:false,headRefName:"b",baseRefName:"main",isCrossRepository:false,labels:[],reviewDecision:"",statusCheckRollup:[],headRefOid:"1111111111111111111111111111111111111111",body:"",closingIssuesReferences:[]}]' >"$work/fix-caps/report-prs.2000.json"

run_survey caps "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.issues | {status,complete,count,limit_used}' '{"status":"ok","complete":true,"count":1001,"limit_used":2000}' &&
   jq_eq '.occupancy_prs | {status,complete,capped,count,limit_used}' '{"status":"capped","complete":false,"capped":true,"count":1000,"limit_used":1000}' &&
   jq_eq '.report_prs | {status,complete,capped,count,limit_used}' '{"status":"ok","complete":true,"capped":false,"count":1001,"limit_used":2000}'; then
  holds=0
fi
verdict 'issues and report PRs retry past 1000 while capped occupancy PRs remain incomplete' "$holds"

# 11. Fatal issues failure and malformed issues JSON stop immediately with exit 4
init_fixture issues-fail
printf 'HTTP 503 Service Unavailable\n' >"$work/fix-issues-fail/issues.fail"
run_survey issues-fail "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 4 ] &&
   jq_eq '.issues | {status,complete}' '{"status":"error","complete":false}' &&
   jq_eq '.occupancy_prs.status' '"skipped"' &&
   ! grep -q 'pr list' "$call_log"; then
  holds=0
fi
verdict 'failed issues read stops immediately with exit 4 and skips PR reads' "$holds"

init_fixture issues-malformed
printf '{"not":"an array"}\n' >"$work/fix-issues-malformed/issues.raw"
run_survey issues-malformed "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 4 ] && jq_eq '.issues.status' '"error"'; then
  holds=0
fi
verdict 'malformed issues JSON fails closed with exit 4' "$holds"

# 12. Worktrees (clean, dirty, unusual path, error distinct from clean) and
#     dry-run worktree-sweep.sh invoked from primary with only --caller-dir
init_fixture worktrees
cat >"$work/fix-worktrees/sweep.out" <<SWEEP
WORKTREE primary {"path":"$GIT_PRIMARY_PHYS","branch":"refs/heads/main","reason":"primary"}
WORKTREE clean {"path":"$WT_CLEAN_PHYS","branch":"refs/heads/feat/clean","merge":{"oid":"$sha2","subject":"Merge PR #1"},"state":"clean","reason":"dry run"}
WORKTREE dirty {"path":"$work/wt-dirty","branch":"refs/heads/feat/dirty","merge":{"oid":"$sha3","subject":"Merge PR #2"},"state":"dirty","reason":"dry run"}
WORKTREE clean {"path":"$work/wt-none","branch":"refs/heads/feat/none","merge":"none found","state":"clean","reason":"dry run"}
WORKTREE unmerged {"path":"$work/wt-unmerged","branch":"refs/heads/feat/u","reason":"unmerged"}
OK sweep {"worktrees":5,"candidates":3,"clean":2,"dirty":1,"removed":0,"kept":3,"disposables":[]}
SWEEP
run_survey worktrees "$WT_CLEAN_PHYS" --mode full
sweep_call=$(grep '^worktree-sweep.sh ' "$call_log" || true)
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.worktrees.complete' 'false' &&
   jq_eq '.worktrees.items[] | select(.branch == "refs/heads/feat/clean") | {clean_status,clean}' '{"clean_status":"clean","clean":true}' &&
   jq_eq '.worktrees.items[] | select(.branch == "refs/heads/feat/dirty") | {clean_status,clean}' '{"clean_status":"dirty","clean":false}' &&
   jq_eq '.worktrees.items[] | select(.branch == "refs/heads/feat/weird") | {clean_status,clean}' '{"clean_status":"clean","clean":true}' &&
   jq_eq '.worktrees.items[] | select(.branch == "refs/heads/feat/broken") | {clean_status,clean}' '{"clean_status":"error","clean":null}' &&
   jq_eq '.worktree_sweep.status' '"ok"' &&
   jq_eq '.worktree_sweep.candidates | length' '2' &&
   jq_eq '.worktree_sweep.candidates | map({disposition,merge_oid})' "[{\"disposition\":\"clean\",\"merge_oid\":\"$sha2\"},{\"disposition\":\"dirty\",\"merge_oid\":\"$sha3\"}]" &&
   [ "$sweep_call" = "worktree-sweep.sh cwd=$GIT_PRIMARY_PHYS args=--caller-dir $WT_CLEAN_PHYS" ]; then
  holds=0
fi
verdict 'worktree clean/dirty/unusual/error status and dry-run sweep from primary with only --caller-dir' "$holds"

# 13. Default-branch health: read-failed preserves tip while discarding checks;
#     exit 69 -> unavailable; no-answer / malformed -> unreadable; no --walk-parents
init_fixture health-read-failed
printf '4\n' >"$work/fix-health-read-failed/health.rc"
printf '{"repo":"forge.example/o/r","branch":"main","tip":"%s","status":"read-failed","read":[],"failed_commit":null,"failed_checks":[],"failed_read":"check-runs"}\n' "$sha2" >"$work/fix-health-read-failed/health.out"
run_survey health-read-failed "$WT_CLEAN_PHYS" --mode full
health_call=$(grep '^default-branch-health.sh ' "$call_log" || true)
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.default_branch | {status,branch,tip,failed_commit,failed_checks,failed_read}' "{\"status\":\"unreadable\",\"branch\":\"main\",\"tip\":\"$sha2\",\"failed_commit\":null,\"failed_checks\":[],\"failed_read\":\"check-runs\"}" &&
   [ "$health_call" = "default-branch-health.sh --repo forge.example/o/r" ]; then
  holds=0
fi
verdict 'default-branch-health exit 4 keeps resolved tip, marks unreadable, and passes no --walk-parents' "$holds"

init_fixture health-69
printf '69\n' >"$work/fix-health-69/health.rc"
printf 'gh missing\n' >"$work/fix-health-69/health.err"
run_survey health-69 "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.default_branch | {status,branch,tip}' '{"status":"unavailable","branch":null,"tip":null}'; then
  holds=0
fi
verdict 'default-branch-health exit 69 maps to unavailable' "$holds"

init_fixture health-bad
printf '{"repo":"forge.example/o/r","branch":"main","tip":"%s","status":"no-answer","read":["%s"],"failed_commit":"%s","failed_checks":["ci"],"failed_read":null}\n' "$sha1" "$sha1" "$sha2" >"$work/fix-health-bad/health.out"
run_survey health-bad "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.default_branch | {status,failed_commit,failed_checks}' '{"status":"unreadable","failed_commit":null,"failed_checks":[]}'; then
  holds=0
fi
verdict 'unexpected default-branch-health status discards partial checks and marks unreadable' "$holds"

# 14. Zero trackers still reports full snapshot (no-trackers-still-reports)
init_fixture no-trackers
run_survey no-trackers "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.trackers | {membership_complete,verified,outside_issue_numbers}' '{"membership_complete":true,"verified":[],"outside_issue_numbers":[]}' &&
   jq_eq '.default_branch.status' '"passed"' &&
   jq_eq '.report_prs.status' '"ok"' &&
   jq_eq '.worktree_sweep.status' '"ok"' &&
   ! grep -q 'tracker-refresh.sh' "$call_log"; then
  holds=0
fi
verdict 'full mode with zero trackers still gathers PRs, worktrees, sweep, and health' "$holds"

# 15. Exact read calls per mode: recheck, fixit (without merge-cleanup!), permissions
init_fixture modes
cat >"$work/fix-modes/issues.json" <<'JSON'
[
  {"number": 10, "title": "Tracker", "body": "```mermaid\nflowchart TD\n```\n## Units\n- [ ] #11\n", "labels": [], "author": {"login": "owner", "is_bot": false}, "createdAt": "2026-12-01T00:00:00Z", "reactionGroups": []},
  {"number": 11, "title": "Tracked", "body": "x", "labels": [], "author": {"login": "owner", "is_bot": false}, "createdAt": "2026-12-01T00:00:00Z", "reactionGroups": []},
  {"number": 12, "title": "Outside", "body": "y", "labels": [], "author": {"login": "owner", "is_bot": false}, "createdAt": "2026-12-01T00:00:00Z", "reactionGroups": []}
]
JSON
printf '## Units\n- [ ] #11\n' >"$work/fix-modes/refresh/10.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now #11\n' >"$work/fix-modes/refresh/10.err"

run_survey modes "$WT_CLEAN_PHYS" --mode recheck --default-branch main
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.mode' '"recheck"' &&
   jq_eq '.report_prs.status' '"skipped"' &&
   jq_eq '.worktree_sweep.status' '"skipped"' &&
   jq_eq '.default_branch.status' '"skipped"' &&
   jq_eq '.artifacts | {report_prs,worktree_sweep,default_branch_health}' '{"report_prs":null,"worktree_sweep":null,"default_branch_health":null}' &&
   grep -q 'tracker-refresh.sh' "$call_log" &&
   ! grep -q 'worktree-sweep.sh' "$call_log" &&
   ! grep -q 'default-branch-health.sh' "$call_log" &&
   ! grep -q 'statusCheckRollup' "$call_log" &&
   ! grep -q 'repos/o/r$' "$call_log"; then
  holds=0
fi
verdict 'recheck mode skips report PRs, sweep, health, and extra default-branch read' "$holds"

# Remove merge-cleanup and default-branch-health completely to verify fixit
# needs neither, while full/recheck exit 69 without tracker-refresh.sh.
rm -rf "$work/skills/merge-cleanup"
rm -f "$work/skills/standup/default-branch-health.sh"

run_survey modes "$WT_CLEAN_PHYS" --mode recheck --default-branch main
holds=1; [ "$status" -eq 69 ] && holds=0
verdict 'recheck mode exits 69 when merge-cleanup tracker-refresh.sh is missing' "$holds"

run_survey modes "$WT_CLEAN_PHYS" --mode fixit --default-branch main
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.mode' '"fixit"' &&
   jq_eq '.issues.has_reactions' 'true' &&
   jq_eq '.trackers.verified[0].refresh_status' '"skipped"' &&
   jq_eq '.trackers.verified[0].foreign_units' '[]' &&
   jq_eq '.trackers.tracked_local_units' '[11]' &&
   jq_eq '.trackers.outside_issue_numbers' '[12]' &&
   jq_eq '.report_prs.status' '"skipped"' &&
   jq_eq '.worktree_sweep.status' '"skipped"' &&
   jq_eq '.default_branch.status' '"skipped"' &&
   grep -q 'reactionGroups' "$call_log" &&
   ! grep -q 'tracker-refresh.sh' "$call_log" &&
   ! grep -q 'worktree-sweep.sh' "$call_log" &&
   ! grep -q 'default-branch-health.sh' "$call_log"; then
  holds=0
fi
verdict 'fixit mode requests reactionGroups, skips refresh/sweep/health/report, and works without merge-cleanup' "$holds"

# Reinstall tracker-refresh.sh alone (without sweep or health) to verify
# full mode reports sweep and health unavailable cleanly.
mkdir -p "$work/skills/merge-cleanup"
install_default_helpers
rm -f "$work/skills/merge-cleanup/worktree-sweep.sh" "$work/skills/standup/default-branch-health.sh"
run_survey modes "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.default_branch.status' '"unavailable"' &&
   jq_eq '.worktree_sweep.status' '"unavailable"'; then
  holds=0
fi
verdict 'full mode reports missing worktree-sweep.sh and default-branch-health.sh as unavailable' "$holds"

install_default_helpers

# 16. Permissions mode: dedup case-insensitively, bots, invalid logins, zero other calls
init_fixture perms-mode
run_survey perms-mode "$WT_CLEAN_PHYS" --mode permissions \
  --login Owner --login owner --login stranger --login "bot-x[bot]" --login "../escape"
owner_perm_cnt=$(grep -c 'collaborators/Owner/permission\|collaborators/owner/permission' "$call_log" || true)
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.mode' '"permissions"' &&
   jq_eq '.permissions.Owner.can_write' 'true' &&
   jq_eq '.permissions.owner.can_write' 'true' &&
   jq_eq '.permissions.stranger | {status,permission,can_write}' '{"status":"ok","permission":"read","can_write":false}' &&
   jq_eq '.permissions["bot-x[bot]"] | {status,is_bot,can_write}' '{"status":"bot","is_bot":true,"can_write":false}' &&
   jq_eq '.permissions["../escape"] | {status,can_write}' '{"status":"invalid_login","can_write":false}' &&
   [ "$owner_perm_cnt" -eq 1 ] &&
   ! grep -q 'issue list' "$call_log" &&
   ! grep -q 'pr list' "$call_log" &&
   ! grep -q 'escape' "$call_log"; then
  holds=0
fi
verdict 'permissions mode batches and deduplicates logins without calling gh for bots or invalid logins' "$holds"

# 17. Workspace isolation: mode 0700 and no files written outside run dir
run_dir=$(printf '%s\n' "$output" | jq -r '.workspace')
ws_entries=$(ls -A "$work/fix-perms-mode/ws" | wc -l | tr -d ' ')
perm_mode=$(ls -ld "$run_dir" | awk '{print substr($1, 1, 10)}')
holds=1
if [ "$ws_entries" -eq 1 ] && [ "$perm_mode" = "drwx------" ]; then
  holds=0
fi
verdict 'run directory is private (0700) and no extra files are written to workspace' "$holds"

# 18. Refute-first adversarial cases: dotted JSON key collision, mid-line HTML
#     comment, trailing-alnum hex refs, empty refresh stdout, traversal branch,
#     nested-list / unpaired-backtick / unclosed-comment close keywords,
#     400-digit overflow guard, EMU underscore login, flowchart-elk,
#     comment-tracker unit recovery, missing closingIssuesReferences.repository,
#     and older-git fallback without worktree list -z
init_fixture refute
big_digits=$(awk 'BEGIN { for (i = 0; i < 400; i++) printf "9" }')
printf '{"permission":"admin"}\n' >"$work/fix-refute/perms/mona_acme.json"
mkdir -p "$work/fix-refute/comments"
printf '{"body":"## Units\\n- [ ] #888\\n"}\n' >"$work/fix-refute/comments/901.json"
cat >"$work/fix-refute/issues.json" <<JSON
[
  {
    "number": 800,
    "title": "Mid-line comment fake tracker",
    "body": "intro <!--\n\`\`\`mermaid\nflowchart TD\n  A[\"#801\"]\n\`\`\`\n## Units\n- [ ] #801\n-->\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 802,
    "title": "Empty stdout refresh tracker",
    "body": "\`\`\`mermaid\nflowchart TD\n\`\`\`\n## Units\n- [ ] #803\ncolor #99abc\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 804,
    "title": "EMU login with flowchart-elk after unclosed prose comment",
    "body": "See <!-- in the parser.\n\n\`\`\`mermaid\nflowchart-elk TD\n  A[\"#805\"]\n\`\`\`\n## Units\n- [ ] #805\n",
    "labels": [],
    "author": {"login": "mona_acme", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  }
]
JSON
: >"$work/fix-refute/refresh/802.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now #803\n' >"$work/fix-refute/refresh/802.err"
printf '## Units\n- [ ] #805\n' >"$work/fix-refute/refresh/804.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now #805\n' >"$work/fix-refute/refresh/804.err"
printf '4\n' >"$work/fix-refute/refresh/900-901.rc"
printf 'tracker-refresh.sh: LOOKUP_FAILED timeout\n' >"$work/fix-refute/refresh/900-901.err"
cat >"$work/fix-refute/prs.json" <<JSON
[
  {
    "number": 810,
    "isDraft": false,
    "headRefName": "feat/refute",
    "baseRefName": "feat/base",
    "body": "Fixes #12abc\n<!-- Fixes #28 -->\n- Work\n    - Closes #12\n1. x\n\n    Fixes #14\nUse the \` key. Closes #13\nSee <!-- in the parser.\n\nCloses #15\nCloses #${big_digits}\n",
    "closingIssuesReferences": [],
    "author": {"login": "mona_acme", "is_bot": false}
  }
]
JSON
cat >"$work/fix-refute/sweep.out" <<SWEEP
WORKTREE clean {"path":"$work/wt-spoof","branch":"refs/heads/feat/spoof","merge":{},"merge.oid":"$sha2","state":"clean"}
OK sweep {"worktrees":1,"candidates":1,"clean":1,"dirty":0,"removed":0,"kept":1,"disposables":[]}
SWEEP
printf '{"repo":"forge.example/o/r","branch":"../evil","tip":"%s","status":"passed","read":["%s"],"failed_commit":null,"failed_checks":[],"failed_read":null}\n' \
  "$sha1" "$sha1" >"$work/fix-refute/health.out"

run_survey refute "$WT_CLEAN_PHYS" --mode full --comment-tracker 900:901
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.trackers.verified | map(.issue)' '[804]' &&
   jq_eq '.permissions.mona_acme.can_write' 'true' &&
   jq_eq '.trackers.unreadable | map(.issue) | sort' '[802,900]' &&
   jq_eq '.trackers.unreadable[] | select(.issue == 802) | .local_units' '[803]' &&
   jq_eq '.trackers.unreadable[] | select(.issue == 900) | {units_known,local_units}' '{"units_known":true,"local_units":[888]}' &&
   jq_eq '.occupancy_prs.items[0].body_closing_issues' '[12,14,13,15]' &&
   jq_eq '.worktree_sweep | {status,candidates}' '{"status":"ok","candidates":[]}' &&
   jq_eq '.default_branch | {status,branch,tip}' '{"status":"unreadable","branch":null,"tip":null}'; then
  holds=0
fi
verdict 'refute-first: dotted key, nested/unpaired/comment closes, 400-digit cap, EMU login, flowchart-elk, comment recovery' "$holds"

# 19. Missing closingIssuesReferences.repository fails closed
init_fixture missing-close-repo
cat >"$work/fix-missing-close-repo/prs.json" <<'JSON'
[
  {
    "number": 90,
    "isDraft": false,
    "headRefName": "feat/a",
    "baseRefName": "main",
    "body": "",
    "closingIssuesReferences": [{"number": 12}],
    "author": {"login": "owner", "is_bot": false}
  }
]
JSON
run_survey missing-close-repo "$WT_CLEAN_PHYS" --mode recheck --default-branch main
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.occupancy_prs | {status,complete}' '{"status":"error","complete":false}'; then
  holds=0
fi
verdict 'missing repository on closingIssuesReferences fails closed as occupancy error' "$holds"

# 20. Older git rejecting worktree list --porcelain -z falls back cleanly
init_fixture old-git
mkdir -p "$work/oldgit-bin"
real_git=$(command -v git)
cat >"$work/oldgit-bin/git" <<STUB
#!/usr/bin/env bash
if [ "\${1:-}" = "worktree" ] && [ "\${2:-}" = "list" ]; then
  for a in "\$@"; do
    if [ "\$a" = "-z" ]; then
      echo "error: unknown switch z" >&2
      exit 129
    fi
  done
fi
exec "$real_git" "\$@"
STUB
chmod +x "$work/oldgit-bin/git"
status=0
output=$(
  cd "$WT_CLEAN_PHYS" &&
  FIXTURE="$work/fix-old-git" CALL_LOG="$work/fix-old-git/calls.log" PATH="$work/oldgit-bin:$work/bin:$PATH" \
    "$helper" --repo forge.example/o/r --workspace "$work/fix-old-git/ws" --mode recheck --default-branch main \
    2>"$work/fix-old-git/stderr.log"
) || status=$?
stderr=$(cat "$work/fix-old-git/stderr.log")
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.worktrees.status' '"ok"' &&
   jq_eq '.worktrees.items[] | select(.branch == "refs/heads/feat/clean") | {clean_status,clean}' '{"clean_status":"clean","clean":true}'; then
  holds=0
fi
verdict 'git without worktree list -z falls back to line-delimited --porcelain' "$holds"

# 21. Round-2 regressions: visible unit before mid-line comment, GH-N and
#     formatted closes, renamed-repo closing refs, comment-tracker host issue
#     excluded from outside list, nested parens in lane name, linear comment scan
init_fixture round2
many_comments=$(awk 'BEGIN { for (i = 0; i < 2000; i++) printf "a <!--\\n" }')
mkdir -p "$work/fix-round2/comments"
printf '{"body":"## Units\\n- [ ] #951\\n"}\n' >"$work/fix-round2/comments/9501.json"
cat >"$work/fix-round2/issues.json" <<JSON
[
  {
    "number": 910,
    "title": "Unreadable tracker with inline comment on unit line",
    "body": "\`\`\`mermaid\nflowchart TD\n\`\`\`\n## Units\n- [ ] #11\n- [ ] #12 <!-- note\ncontinued -->\n- [ ] #13\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 920,
    "title": "Nested parens lane tracker",
    "body": "\`\`\`mermaid\nflowchart TD\n\`\`\`\n## Units\n- [ ] #20\n- [ ] #21\n",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 950,
    "title": "Host issue of comment tracker",
    "body": "Host body with no chart.\n${many_comments}",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  },
  {
    "number": 960,
    "title": "Truly outside issue",
    "body": "Just a bug.",
    "labels": [],
    "author": {"login": "owner", "is_bot": false},
    "createdAt": "2026-12-01T00:00:00Z"
  }
]
JSON
printf '2\n' >"$work/fix-round2/refresh/910.rc"
printf 'tracker-refresh.sh: STOP unit line not bare\n' >"$work/fix-round2/refresh/910.err"
printf '## Units\n- [ ] #20\n- [ ] #21\n' >"$work/fix-round2/refresh/920.md"
printf 'tracker-refresh.sh: OK unchanged; ticked none; double-bordered none; startable now #20 (area (ui)), #21 (x)\n' >"$work/fix-round2/refresh/920.err"
printf '4\n' >"$work/fix-round2/refresh/950-9501.rc"
printf 'tracker-refresh.sh: LOOKUP_FAILED timeout\n' >"$work/fix-round2/refresh/950-9501.err"
cat >"$work/fix-round2/prs.json" <<JSON
[
  {
    "number": 70,
    "url": "https://forge.example/neworg/newname/pull/70",
    "isDraft": false,
    "headRefName": "feat/renamed",
    "baseRefName": "main",
    "body": "",
    "closingIssuesReferences": [
      {"number": 77, "repository": {"name": "newname", "owner": {"login": "neworg"}}},
      {"number": 88, "repository": {"name": "other", "owner": {"login": "x"}}}
    ],
    "author": {"login": "owner", "is_bot": false}
  },
  {
    "number": 71,
    "url": "https://forge.example/neworg/newname/pull/71",
    "isDraft": false,
    "headRefName": "feat/stacked-gh",
    "baseRefName": "feat/renamed",
    "body": "Closes GH-13\n**Closes:** #16\nFixes **#17**\nCloses [#18](https://forge.example/neworg/newname/issues/18)\nCloses [#99](https://other.example/x/y/issues/99)\n${many_comments}",
    "closingIssuesReferences": [],
    "author": {"login": "owner", "is_bot": false}
  }
]
JSON
run_survey round2 "$WT_CLEAN_PHYS" --mode recheck --default-branch main --comment-tracker 950:9501
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.trackers.unreadable[] | select(.issue == 910) | .local_units' '[11,12,13]' &&
   jq_eq '.trackers.verified[] | select(.issue == 920) | .startable_units' '["#20","#21"]' &&
   jq_eq '.trackers.outside_issue_numbers' '[960]' &&
   jq_eq '.occupancy_prs.items[] | select(.number == 70) | .closing_issues' '[77]' &&
   jq_eq '.occupancy_prs.items[] | select(.number == 71) | .body_closing_issues' '[13,16,17,18]'; then
  holds=0
fi
verdict 'round-2: visible unit before comment, GH-N/formatted closes, renamed repo, comment host excluded, nested parens, linear scan' "$holds"

# 22. Round-3 regressions: checkbox/bracketed markdown links, numeric branch
#     names (2.1 vs 2.10), underscore emphasis and leading closed comment,
#     \f/\b control-char JSON escaping, trailing-hyphen login, and 65KB closes
init_fixture round3
printf '{"permission":"admin"}\n' >"$work/fix-round3/perms/legacy-.json"
printf '{"repo":"forge.example/o/r","branch":"2.10","tip":"%s","status":"red","read":["%s"],"failed_commit":"%s","failed_checks":["a\\fb","c\\bd"],"failed_read":null}\n' \
  "$sha1" "$sha1" "$sha1" >"$work/fix-round3/health.out"
many_closes=$(awk 'BEGIN { for (i = 0; i < 9000; i++) printf "closes " }')
pad_4085=$(awk 'BEGIN { for (i = 0; i < 4085; i++) printf "x" }')
pad_3570=$(awk 'BEGIN { for (i = 0; i < 3570; i++) printf "y" }')
url_list=$(awk 'BEGIN { for (i = 101; i <= 120; i++) printf "%shttps://forge.example/o/r/issues/%d", (i > 101 ? ", " : ""), i }')
cat >"$work/fix-round3/prs.json" <<JSON
[
  {
    "number": 80,
    "url": "https://forge.example/o/r/pull/80",
    "isDraft": false,
    "headRefName": "feat/num-branch",
    "baseRefName": "2.1",
    "body": "- [ ] Closes [#16](https://forge.example/o/r/issues/16)\n- [x] Closes #17, see [design](https://x.y)\n[Draft] Closes #21 per [design](https://x.y)\n_Closes #13_\n__Closes__ #14\n__Closes:__ #5\n_Closes:_ #6\n<!-- issue --> Closes #18\n<!-- a --> Closes #19 <!-- b\n-->\nfoo_closes #99\n${pad_4085} Closes #1234 tail\n${pad_3570} Closes ${url_list}\n${many_closes}Closes #22\n",
    "closingIssuesReferences": [],
    "author": {"login": "legacy-", "is_bot": false}
  }
]
JSON
run_survey round3 "$WT_CLEAN_PHYS" --mode full
holds=1
if [ "$status" -eq 0 ] &&
   jq_eq '.default_branch | {status,branch,failed_checks}' '{"status":"red","branch":"2.10","failed_checks":["a\fb","c\bd"]}' &&
   jq_eq '.permissions["legacy-"].can_write' 'true' &&
   jq_eq '.occupancy_prs.items[0] | {scanned_body_for_close,body_closing_issues}' '{"scanned_body_for_close":true,"body_closing_issues":[16,17,21,13,14,5,6,18,19,1234,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,22]}'; then
  holds=0
fi
verdict 'round-3: checkbox links, numeric branches 2.1 vs 2.10, _Closes_, closed comment, \f/\b JSON, legacy- login, 65KB/4KB closes' "$holds"

if [ "$fails" -gt 0 ]; then
  echo "$fails failure(s)"
  exit 1
fi
echo "all standup-survey tests passed"
