#!/usr/bin/env bash
# Run the shared default-branch read against a stub gh.
set -euo pipefail
cd "$(dirname "$0")/.."
skill=$PWD/skills/standup/references/survey.md
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0

if ! awk '
  /^ *```sh$/ { fence = 1; body = ""; next }
  /^ *```$/ {
    if (fence && index(body, "/check-runs?per_page=100")) { found++; snippet = body }
    fence = 0
    next
  }
  fence { body = body $0 "\n" }
  END { if (found != 1) exit 1; printf "%s", snippet }
' "$skill" >"$work/snippet"; then
  echo 'FAIL: absent or ambiguous default-branch read in standup/references/survey.md' >&2
  exit 1
fi
sed -e 's/<host>/forge.example/g' -e 's/<owner>/o/g' -e 's/<name>/r/g' \
  -e 's/<default-branch>/main/g' "$work/snippet" >"$work/read.sh"

mkdir "$work/bin"
cat >"$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
filter=.
for ((i = 1; i < $#; i++)); do
  if [ "${!i}" = --jq ]; then
    next=$((i + 1))
    filter=${!next}
  fi
done
case ${!#} in
  */git/ref/heads/main) file=ref ;;
  */commits/abc/check-runs*) file=check-runs ;;
  */commits/abc/check-suites*) file=check-suites ;;
  */commits/abc/status) file=status ;;
  *) echo "stub gh: unexpected path ${!#}" >&2; exit 1 ;;
esac
[ -f "$FIXTURE/$file.json" ] || { echo "stub gh: no $file" >&2; exit 1; }
jq -r "$filter" "$FIXTURE/$file.json"
STUB
chmod +x "$work/bin/gh"

cancelled_runs='{"check_suite":{"id":1},"name":"gate","conclusion":"failure"},
  {"check_suite":{"id":1},"name":"test","conclusion":"cancelled"},
  {"check_suite":{"id":1},"name":"lint","conclusion":"success"}'
failed_run='{"check_suite":{"id":2},"name":"build","conclusion":"failure"}'

fixture() { # name, check runs, check suites or nothing
  mkdir "$work/$1"
  printf '{"object":{"sha":"abc"}}\n' >"$work/$1/ref.json"
  printf '{"check_runs":[%s]}\n' "$2" >"$work/$1/check-runs.json"
  printf '{"state":"pending","total_count":0}\n' >"$work/$1/status.json"
  if [ -n "${3:-}" ]; then
    printf '{"check_suites":[%s]}\n' "$3" >"$work/$1/check-suites.json"
  fi
}

run_read() { # fixture name
  status=0
  output=$(FIXTURE="$work/$1" PATH="$work/bin:$PATH" sh "$work/read.sh" 2>&1) || status=$?
  failures=$(printf '%s\n' "$output" | grep -cx failure || :)
}

verdict() { # name, 0 when it holds
  if [ "$2" -eq 0 ]; then
    echo "ok: $1"
  else
    echo "FAIL: $1 (exit $status)"
    printf '%s\n' "$output" | sed 's/^/  /'
    fails=$((fails + 1))
  fi
}

fixture cancelled-suite "$cancelled_runs" '{"id":1,"conclusion":"cancelled"}'
run_read cancelled-suite
holds=1
[ "$status" -ne 0 ] || [ "$failures" -ne 0 ] || holds=0
verdict 'a failed gate job in a cancelled suite reads as no failure' "$holds"

fixture completed-suite "$cancelled_runs,$failed_run" \
  '{"id":1,"conclusion":"cancelled"},{"id":2,"conclusion":"failure"}'
run_read completed-suite
holds=1
[ "$status" -ne 0 ] || [ "$failures" -ne 1 ] || holds=0
verdict 'a failure in a completed suite still reads as a failure' "$holds"

fixture suites-unread "$cancelled_runs"
run_read suites-unread
holds=1
[ "$status" -eq 0 ] || holds=0
verdict 'a failed suite read fails the command' "$holds"

[ "$fails" -eq 0 ]
