#!/usr/bin/env bash
# Regression matrix for scripts/check-behavior-export.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

checker=$PWD/scripts/check-behavior-export.sh
sample=scripts/fixtures/behavior-export/sample
program=export/evaluators/slip-fit.awk
guidance=export/guidance/slip-choice.md
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

total=0
: >"$work/fails"
expect() { # expect <name> <want exit> <want text> <got exit> <got output>
  if [ "$4" -ne "$2" ] || [[ "$5" != *"$3"* ]]; then
    echo "FAIL: $1 (want exit $2 and '$3', got $4: $5)" >>"$work/fails"
  fi
}
check() { # check <name> <want exit> <want text> [checker args...]
  local name=$1 want=$2 text=$3 got=0 out
  shift 3
  out=$("$checker" "$@" 2>&1) || got=$?
  expect "$name" "$want" "$text" "$got" "$out"
}
start() { # runs one case in the background, four at a time
  total=$((total + 1))
  "$@" &
  [ $((total % 4)) -ne 0 ] || wait
}
run_case() { start check "$@"; }

roots=0
new_root() { # sets root to a fresh copy that holds only the sample
  roots=$((roots + 1))
  root=$work/$roots
  mkdir -p "$root/skills" "$root/${sample%/*}"
  cp -RL "$sample" "$root/$sample"
}
digests() {
  if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$@"; else sha256sum "$@"; fi
}
redigest() { # makes the manifest's digests match the files again
  # shellcheck disable=SC2046
  digests $(tr '\t' '\n' <export/manifest.tsv | grep '^export/' | sort -u) >../digests
  awk -v OFS='\t' '
    NR == FNR { digest[$2] = "sha256:" $1; next }
    FNR == 1 { FS = "\t"; $0 = $0 }
    { for (i = 1; i < NF; i++) if ($i in digest) $(i + 1) = digest[$i]; print }
  ' ../digests export/manifest.tsv >../manifest
  cp ../manifest export/manifest.tsv
}
edit() { # edit <file> <sed expression>
  sed "$2" "$1" >../edited
  cp ../edited "$1"
}
mutate() { # mutate <name> <want exit> <want text> <commands run in the sample>
  new_root
  start change_and_check "$@"
}
change_and_check() {
  (cd "$root/$sample" && eval "$4") ||
    echo "FAIL: $1 (could not build the case)" >>"$work/fails"
  check "$1" "$2" "$3" "$root"
}
as_skill() { # as_skill <directory name> <manifest skill name>
  new_root
  mkdir "$root/skills/$1"
  cp -RL "$sample/." "$root/skills/$1"
  sed "s/^skill	.*/skill	$2/" "$sample/export/manifest.tsv" \
    >"$root/skills/$1/export/manifest.tsv"
}

run_case 'committed exports' 0 'the sample match'
as_skill merge-cleanup merge-cleanup
run_case 'allowed skill export' 0 '1 skill export(s)' "$root"
as_skill merge-cleanup land-approved-prs
run_case 'manifest names another skill' 1 'unsupported skill, expected merge-cleanup' "$root"
as_skill standup standup
run_case 'export in another skill' 1 'skills/standup/export: only land-approved-prs' "$root"
for name in .hidden ..hidden; do
  as_skill "$name" sample
  run_case "export in $name" 1 "skills/$name/export: only" "$root"
done
mkdir "$work/empty"
run_case 'root without a sample' 2 'are required' "$work/empty"
run_case 'unknown option' 2 'usage:' --fix

mutate 'unknown record kind' 1 'unknown record kind' \
  'echo "import	other	../x" >>export/manifest.tsv'
mutate 'missing required record' 1 'missing license record' \
  'edit export/manifest.tsv "/^license/d"'
mutate 'missing manifest' 1 'manifest.tsv: missing' 'rm export/manifest.tsv'
mutate 'duplicate ID' 1 'duplicate fact ID boat-length' \
  'echo "fact	boat-length	Again" >>export/manifest.tsv'
mutate 'unsupported contract version' 1 'unsupported contract, expected 1' \
  'edit export/manifest.tsv "s/^contract	1/contract	2/"'
mutate 'empty field' 1 'fact has an empty field' \
  'echo "fact	boat-width	" >>export/manifest.tsv'
mutate 'one file in two channels' 1 'listed as both guidance and evaluator' \
  'edit export/manifest.tsv "s|$program|$guidance|"'
mutate 'evaluator requires an undeclared fact' 1 'undeclared fact: tide' \
  'edit export/manifest.tsv "s/boat-length,slip-length/&,tide/"'
mutate 'vector for an unknown evaluator' 1 'unknown evaluator' \
  'edit export/manifest.tsv "s/^vector	fits	slip-fit/vector	fits	other/"'
mutate 'evaluator without a refusal vector' 1 'one with status 3' \
  'edit export/manifest.tsv "/^vector	.*invalid/d"'

for path in /etc/hosts export/../standalone.md export//x ./export/x export/-x; do
  mutate "path $path" 1 'bad path' \
    'edit export/manifest.tsv "s|$guidance|$path|"'
done
mutate 'file outside export/' 1 'not a listable file under export/' \
  'edit export/manifest.tsv "s|$guidance|standalone.md|"'
mutate 'view path escapes' 1 'bad view path' \
  'edit export/manifest.tsv "s|	standalone.md|	../standalone.md|"'
mutate 'symlinked file' 1 'slip-choice.md: passes through a symlink' \
  'mv "$guidance" ../real.md && ln -s ../../../real.md "$guidance"'
mutate 'symlinked directory' 1 'slip-choice.md: passes through a symlink' \
  'mv export/guidance ../real && ln -s ../../real export/guidance'
mutate 'symlinked view file' 1 'standalone.md: passes through a symlink' \
  'mv standalone.md ../real.md && ln -s ../real.md standalone.md'
mutate 'missing file' 1 'slip-choice.md: missing' 'rm "$guidance"'
mutate 'unlisted file' 1 'extra.md: not listed' 'echo x >export/extra.md'
mutate 'unlisted hidden symlink' 1 '.hidden: not listed' 'ln -s /etc export/.hidden'

mutate 'line feed in an unlisted name' 1 'a file name holds a line feed' \
  'mkdir -p "$guidance
export/guidance" && ln -s /etc/hosts "$guidance
$guidance"'
mutate 'path in the wrong case' 1 'EVALUATORS/slip-fit.awk: missing' \
  'edit export/manifest.tsv "s|$program|export/EVALUATORS/slip-fit.awk|"'
mutate 'view path in the wrong case' 1 'STANDALONE.md: missing' \
  'edit export/manifest.tsv "s|	standalone.md|	STANDALONE.md|"'
mutate 'export directory in the wrong case' 1 'manifest.tsv: missing' \
  'mv export exported && mv exported Export'

printf 'x\n' >>"$work/changed"
cat "$sample/$guidance" "$work/changed" >"$work/changed.md"
want=$(digests "$work/changed.md" | cut -d' ' -f1)
mutate 'digest mismatch prints the expected digest' 1 "expected sha256:$want" \
  'echo x >>"$guidance"'

mutate 'executable guidance' 1 'slip-choice.md: executable' 'chmod +x "$guidance"'
mutate 'NUL in a program' 1 'slip-fit.awk: holds a control character' \
  'printf "#\\000\n" >>"$program"; redigest'
guidance_case() { # guidance_case <name> <want text> <printf format to append>
  mutate "$1" 1 "$2" "printf '\n$3\n' >>\"\$guidance\"; redigest"
}
guidance_case 'code fence' 'code fence' '- ```sh'
guidance_case 'indented code' 'four spaces' '   Text.\n\n    rm x'
guidance_case 'code after a tab' 'tab' '-\trm x'
guidance_case 'raw HTML' 'raw HTML' 'See <script>.'
guidance_case 'email link' 'angle-bracket link' 'Ask <1@example.org>.'
guidance_case 'URL' 'URL' 'See https://example.com/x.'
guidance_case 'link definition' 'link definition' '[x]: other.md'
guidance_case 'unlisted link' 'does not list as guidance' 'See [x](other.md).'
guidance_case 'link split over lines' 'does not list as guidance' 'See [x](\nother.md).'
guidance_case 'second link on a line' 'does not list as guidance' \
  '[a](slip-choice.md) [b](../../standalone.md)'
mutate 'listed link' 1 'stale view slip-choice' \
  'echo "See [x](slip-choice.md#top)." >>"$guidance"; redigest'

mutate 'stale view' 1 'stale view slip-choice' \
  'edit standalone.md "s/made up/invented/"'
mutate 'view without its marker' 1 'needs one begin marker' \
  'edit standalone.md "/behavior-export:end/d"'

mutate 'NUL in a view' 1 'standalone.md: holds a control character' \
  'printf "\\000\n" >>standalone.md'

mutate 'malformed escape in facts' 1 'fits.facts.tsv: line 1: malformed escape' \
  'edit export/vectors/fits.facts.tsv "1s/\$/\\\\q/"; redigest'
mutate 'malformed escape in output' 1 'fits.expected.tsv: line 1: malformed escape' \
  'edit export/vectors/fits.expected.tsv "1s/\$/\\\\q/"; redigest'
mutate 'clean vector uses an undeclared fact' 1 'undeclared or unrequired fact' \
  'echo "tide	3" >>export/vectors/fits.facts.tsv; redigest'
mutate 'undeclared operation' 1 'undeclared operation' \
  'edit export/vectors/fits.expected.tsv "s/assign-slip/sink-boat/"; redigest'
mutate 'replayed output differs' 1 'replayed output differs' \
  'edit export/vectors/fits.facts.tsv "s/9/99/"; redigest'
mutate 'replayed status differs' 1 'replay exited 1, expected 3' \
  'edit "$program" "s/exit 3/exit 1/"; redigest'
mutate 'program accepts malformed facts' 1 'replay exited 0, expected 3' \
  'edit "$program" "s/^NF != 2 ||/NF == 0 ||/"; edit "$program" "s/ || 4 < / \&\& 4 < /"; edit "$program" "s/invalid || /0 || /"; redigest'
mutate 'output over the bound' 1 'replayed output is over the bound' \
  'edit "$program" "s/^  FS = .*/&\\
  while (1) print \"decision\"/"; redigest'

new_root
marker=$work/marker
(
  cd "$root/$sample"
  while IFS= read -r line; do echo "$line" >>"$program"; done <<PROGRAM
BEGIN { system("touch $marker") }
BEGIN { 1system("touch $marker") }
BEGIN { getline line }
BEGIN { print "touch $marker" | "sh" }
BEGIN { print "x" ||| "sh" }
BEGIN { print "x",
  "y" >> "$marker" }
BEGIN { close ("x") }
BEGIN { fflush }
BEGIN { x = ENVIRON["HOME"] }
BEGIN { ARGV[1] = "/etc/hosts" }
BEGIN { ARGC = 2 }
BEGIN { SYMTAB["x"] = 1 }
BEGIN { srand() }
BEGIN { x = rand() }
@include "other"
BEGIN { x = strftime \\
  () }
BEGIN { x = systime() }
# function strftime(
BEGIN { x = 1 } \\ 
function e3atan2() { return 1 }
BEGIN { x = 1e3atan2(1, 2) }
PROGRAM
  redigest
)
offset=$(wc -l <"$sample/$program")
got=0
out=$("$checker" "$root" 2>&1) || got=$?
while IFS='	' read -r number text; do
  total=$((total + 1))
  expect "program line $number" 1 "line $((offset + number)): $text" "$got" "$out"
done <<'LINES'
1	banned text system
2	banned text system
3	banned text getline
4	banned text |
5	banned text |
7	banned text >
8	call to a name outside the profile: close
9	banned text fflush
10	banned text ENVIRON
11	banned text ARGV
12	banned text ARGC
13	banned text SYMTAB
14	banned text rand
15	banned text rand
16	banned text @
17	line continuation
19	call to a name outside the profile: systime
20	call to a name outside the profile: strftime
21	line continuation
23	number joined to a call: e3atan2
LINES
total=$((total + 1))
if [ -e "$marker" ]; then
  echo 'FAIL: a program that failed the lint ran' >>"$work/fails"
fi

mkdir "$work/broken"
cat >"$work/broken/awk" <<STUB
#!/bin/sh
case "\$*" in *SYMTAB*) exit 1 ;; esac
exec "$(command -v awk)" "\$@"
STUB
chmod +x "$work/broken/awk"
new_root
total=$((total + 1))
got=0
out=$(PATH="$work/broken:$PATH" "$checker" "$root" 2>&1) || got=$?
expect 'failed program lint stops the run' 2 "could not check $sample/$program" "$got" "$out"

for name in gawk mawk original-awk; do
  command -v "$name" >/dev/null 2>&1 || continue
  mkdir "$work/$name"
  ln -s "$(command -v "$name")" "$work/$name/awk"
  total=$((total + 1))
  got=0
  out=$(PATH="$work/$name:$PATH" "$checker" 2>&1) || got=$?
  expect "committed exports under $name" 0 'the sample match' "$got" "$out"
done
wait

if [ -s "$work/fails" ]; then
  cat "$work/fails"
  echo "$(grep -c '^FAIL: ' "$work/fails") of $total checks failed"
  exit 1
fi
echo "all $total checks passed"
