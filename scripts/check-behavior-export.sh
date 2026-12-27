#!/usr/bin/env bash
# Check behavior exports against docs/behavior-export.md.
#
# Checks each skills/<skill>/export/ and the synthetic sample in
# scripts/fixtures/behavior-export/sample/: manifest records, paths, digests,
# guidance files, views, and evaluator programs. When an export has no other
# finding, it replays that export's vectors. It never rewrites a file.
#
# The program lint reads text, not AWK syntax, so it rejects some harmless
# programs. Reword those; a missed construct could read a file or start a
# process.
#
# Usage: check-behavior-export.sh [root]
#   Defaults to this repository. Reads skills/ and the sample under root.
#
# Exit codes: 0 clean, 1 findings, 2 usage/environment error.
set -euo pipefail
export LC_ALL=C

if [ "$#" -gt 1 ]; then
  echo "usage: check-behavior-export.sh [root]" >&2
  exit 2
fi
case "${1:-}" in
  -*) echo "usage: check-behavior-export.sh [root]" >&2; exit 2 ;;
esac
cd "${1:-$(dirname "$0")/..}" || exit 2
sample=scripts/fixtures/behavior-export/sample
if [ ! -d skills ] || [ ! -d "$sample" ]; then
  echo "check-behavior-export.sh: skills/ and $sample/ are required" >&2
  exit 2
fi
if command -v shasum >/dev/null 2>&1; then sha256() { shasum -a 256; }
elif command -v sha256sum >/dev/null 2>&1; then sha256() { sha256sum; }
else
  echo "check-behavior-export.sh: shasum or sha256sum is required" >&2
  exit 2
fi

max_bytes=1048576
max_lines=1000
max_cpu_seconds=10
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

findings=0
finding() { echo "$1: $2"; findings=$((findings + 1)); }
lint() { # lint <path> <command...>: each line the command prints is a finding
  local path=$1 line
  shift
  if ! "$@" >"$work/lint"; then
    echo "check-behavior-export.sh: could not check $path" >&2
    exit 2
  fi
  while IFS= read -r line; do finding "$path" "$line"; done <"$work/lint"
}

lint_bytes() { # lint_bytes <file> <allowed bytes, as a tr set> <finding>
  local others
  others=$(tr -d "$2" <"$1" | wc -c) || return 1
  [ "$others" -eq 0 ] || echo "$3"
}
ascii='\11\12\40-\176'
text=$ascii'\200-\377'

has_symlink() { # has_symlink <relative path>
  local at='' part rest=$1/
  while [ -n "$rest" ]; do
    part=${rest%%/*}
    rest=${rest#*/}
    at=$at$part
    [ ! -L "$at" ] || return 0
    at=$at/
  done
  return 1
}

exists_exactly() { # exists_exactly <folder> <file>: also compares letter case
  [ -f "$2" ] && [ -n "$(find "$1" -path "$2")" ]
}

over_bounds() {
  [ "$(wc -c <"$1")" -gt "$max_bytes" ] || [ "$(wc -l <"$1")" -gt "$max_lines" ]
}

parse_manifest() { # prints "!<TAB>finding" lines, then the valid records
  awk -F'\t' -v skill="$2" '
    function bad(text) { print "!\tline " NR ": " text }
    function is_id(v) { return v ~ /^[a-z][a-z0-9-]*$/ }
    function is_version(v) { return v ~ /^[1-9][0-9]*$/ && length(v) < 10 }
    function is_digest(v) {
      return length(v) == 71 && v ~ /^sha256:[0-9a-f]+$/
    }
    function is_path(v) {
      return v ~ /^[A-Za-z0-9._\/-]+$/ && ("/" v "/") !~ /\/(\.\.?|-[^\/]*)?\//
    }
    function claim(id) {
      if (!is_id(id)) bad("bad " $1 " ID")
      else if (($1, id) in ids) bad("duplicate " $1 " ID " id)
      ids[$1, id] = 1
    }
    function file(role, path, digest) {
      if (!is_path(path)) { bad("bad path"); return }
      if (path !~ /^export\// || path == "export/manifest.tsv")
        bad(path " is not a listable file under export/")
      if (!is_digest(digest)) bad("bad digest for " path)
      if (path in roles && roles[path] != role)
        bad(path " is listed as both " roles[path] " and " role)
      if (path in digests && digests[path] != digest)
        bad(path " has two digests")
      roles[path] = role
      digests[path] = digest
    }
    BEGIN {
      fixed["contract"] = "1"
      fixed["skill"] = skill
      fixed["source"] = "freeasinbird/free-skills"
      fixed["license"] = "CC-BY-SA-4.0"
      fields["contract"] = fields["skill"] = fields["source"] = 2
      fields["license"] = fields["compatibility"] = 2
      fields["fact"] = fields["operation"] = 3
      fields["guidance"] = fields["view"] = 4
      fields["evaluator"] = 6
      fields["vector"] = 8
      required = "contract skill source license compatibility"
      required = required " guidance fact operation evaluator vector"
    }
    !($1 in fields) { bad("unknown record kind"); next }
    NF != fields[$1] { bad($1 " needs " fields[$1] " fields"); next }
    {
      for (i = 2; i <= NF; i++)
        if ($i == "") { bad($1 " has an empty field"); next }
      seen[$1]++
      records[++count] = $0
    }
    NF == 2 {
      if (seen[$1] == 2) bad("duplicate " $1 " record")
      if ($1 in fixed && $2 != fixed[$1])
        bad("unsupported " $1 ", expected " fixed[$1])
      if ($1 == "compatibility" && !is_version($2))
        bad("bad compatibility version")
      next
    }
    { claim($2) }
    $1 == "guidance" { file("guidance", $3, $4) }
    $1 == "evaluator" {
      if (!is_version($3)) bad("bad evaluator version")
      file("evaluator", $4, $5)
      total = split($6, names, ",")
      for (i = 1; i <= total; i++) needs[$2, names[i]] = NR
    }
    $1 == "vector" {
      if ($4 != "0" && $4 != "3") bad("vector exit status must be 0 or 3")
      file("facts", $5, $6)
      file("expected output", $7, $8)
      uses[$3] = NR
      status[$3, $4] = 1
    }
    $1 == "view" {
      if (!is_path($3) || $3 ~ /^export(\/|$)/) bad("bad view path")
      shows[$4] = NR
    }
    END {
      total = split(required, kinds, " ")
      for (i = 1; i <= total; i++)
        if (!seen[kinds[i]]) print "!\tmissing " kinds[i] " record"
      for (key in needs) {
        split(key, part, SUBSEP)
        if (!(("fact", part[2]) in ids))
          print "!\tline " needs[key] ": evaluator " part[1] \
            " requires an undeclared fact: " part[2]
      }
      for (id in uses)
        if (!(("evaluator", id) in ids))
          print "!\tline " uses[id] ": vector names an unknown evaluator"
      for (id in shows)
        if (!(("guidance", id) in ids))
          print "!\tline " shows[id] ": view names an unknown guidance ID"
      for (key in ids) {
        split(key, part, SUBSEP)
        if (part[1] == "evaluator" &&
            !((part[2], "0") in status && (part[2], "3") in status))
          print "!\tevaluator " part[2] \
            " needs a vector with status 0 and one with status 3"
      }
      for (i = 1; i <= count; i++) print records[i]
    }
  ' "$1"
}

lint_guidance() { # lint_guidance <file> <listed path> <listed guidance paths>
  awk -v self="$2" -v listed="$3" '
    BEGIN {
      total = split(listed, paths, " ")
      for (i = 1; i <= total; i++) known[paths[i]] = 1
      folder = self
      sub(/[^\/]*$/, "", folder)
    }
    /```|~~~/ { print "line " NR ": code fence" }
    /\t|    / { print "line " NR ": tab or four spaces, which can make code" }
    /</ { print "line " NR ": raw HTML or an angle-bracket link" }
    /:\/\/|@/ || tolower($0) ~ /www\./ { print "line " NR ": URL or address" }
    /\]:/ { print "line " NR ": link definition" }
    {
      rest = $0
      while (at = index(rest, "](")) {
        rest = substr(rest, at + 2)
        target = rest
        sub(/\).*$/, "", target)
        sub(/#.*$/, "", target)
        if (rest ~ /^#[^)]*\)/) continue
        if (index(rest, ")") == 0 || !((folder target) in known))
          print "line " NR ": link to a file the manifest does not list as guidance"
      }
    }
  ' "$1"
}

lint_program() {
  awk '
    BEGIN {
      total = split("system getline fflush ENVIRON ARGV ARGC SYMTAB FUNCTAB" \
        " PROCINFO rand close( @ >", banned, " ")
      split("if while for return in print printf exit length substr index" \
        " split sub gsub match sprintf int tolower toupper", names, " ")
      for (i in names) callable[names[i]] = 1
    }
    {
      lines[NR] = $0
      for (i = 1; i <= total; i++)
        if (index($0, banned[i])) print "line " NR ": banned text " banned[i]
      if ($0 ~ /\\[ \t]*$/) print "line " NR ": line continuation"
      rest = $0
      gsub(/\|\|/, "", rest)
      if (index(rest, "|")) print "line " NR ": banned text |"
      if (match($0, /^[ \t]*function[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*\(/)) {
        name = substr($0, RSTART, RLENGTH - 1)
        sub(/^[ \t]*function[ \t]+/, "", name)
        sub(/[ \t]*$/, "", name)
        callable[name] = 1
      }
    }
    END {
      for (n = 1; n <= NR; n++) {
        rest = lines[n]
        while (match(rest, /[A-Za-z_][A-Za-z0-9_]*[ \t]*\(/)) {
          name = substr(rest, RSTART, RLENGTH - 1)
          if (1 < RSTART && substr(rest, RSTART - 1, 1) ~ /[0-9.]/)
            print "line " n ": number joined to a call: " name
          rest = substr(rest, RSTART + RLENGTH)
          sub(/[ \t]*$/, "", name)
          if (!(name in callable))
            print "line " n ": call to a name outside the profile: " name
        }
      }
    }
  ' "$1"
}

lint_facts() { # a status 0 vector supplies exactly the required facts
  awk -F'\t' -v required="$2" '
    function escaped(v) { gsub(/\\[\\tnr]/, "", v); return !index(v, "\\") }
    BEGIN {
      total = split(required, names, ",")
      for (i = 1; i <= total; i++) needed[names[i]] = 1
    }
    NF != 2 { print "line " NR ": malformed fact"; next }
    !($1 in needed) { print "line " NR ": undeclared or unrequired fact"; next }
    $1 in seen { print "line " NR ": duplicate fact" }
    !escaped($2) { print "line " NR ": malformed escape" }
    { seen[$1] = 1 }
    END { for (id in needed) if (!(id in seen)) print "missing fact " id }
  ' "$1"
}

lint_output() { # lint_output <file> <exit status> <declared operation IDs>
  awk -F'\t' -v status="$2" -v operations="$3" '
    function escaped(v) { gsub(/\\[\\tnr]/, "", v); return !index(v, "\\") }
    BEGIN {
      total = split(operations, names, " ")
      for (i = 1; i <= total; i++) known[names[i]] = 1
    }
    NF != 2 || $1 !~ /^[a-z][a-z0-9-]*$/ { print "line " NR ": malformed output" }
    !escaped($2) { print "line " NR ": malformed escape" }
    ($1 == "decision") != (NR == 1) {
      print "line " NR ": the first line, and only it, is the decision"
    }
    $1 == "decision" && ($2 == "invalid-facts") != (status == 3) {
      print "line " NR ": invalid-facts goes with exit status 3"
    }
    $1 == "operation" && !($2 in known) {
      print "line " NR ": undeclared operation"
    }
    END {
      if (NR == 0) print "no decision"
      if (status == 3 && NR != 1) print "invalid-facts must be the only line"
    }
  ' "$1"
}

check_file() { # check_file <export folder> <relative path> <digest>
  local file=$1/$2 actual
  if has_symlink "$file"; then finding "$file" "passes through a symlink"; return; fi
  if ! exists_exactly "$1" "$file"; then finding "$file" "missing"; return; fi
  [ ! -x "$file" ] || finding "$file" "executable"
  lint "$file" lint_bytes "$file" "$text" 'holds a control character'
  if [ -s "$file" ] && [ -n "$(tail -c 1 "$file")" ]; then
    finding "$file" "has no final newline"
  fi
  actual=sha256:$(sha256 <"$file" | cut -d' ' -f1)
  [ "$actual" = "$3" ] || finding "$file" "digest mismatch, expected $actual"
}

check_view() { # check_view <standalone file> <view ID> <guidance file> <folder>
  local begin="<!-- behavior-export:begin $2 -->" end="<!-- behavior-export:end $2 -->"
  if has_symlink "$1"; then finding "$1" "passes through a symlink"; return; fi
  if ! exists_exactly "$4" "$1"; then finding "$1" "missing"; return; fi
  lint "$1" lint_bytes "$1" "$text" 'holds a control character'
  if [ "$(grep -cxF -- "$begin" "$1")" != 1 ] || [ "$(grep -cxF -- "$end" "$1")" != 1 ]; then
    finding "$1" "view $2 needs one begin marker and one end marker"
    return
  fi
  { echo; cat "$3"; echo; } >"$work/view-expected"
  awk -v begin="$begin" -v end="$end" '
    $0 == end { exit }
    inside { print }
    $0 == begin { inside = 1 }
  ' "$1" >"$work/view-actual"
  cmp -s "$work/view-expected" "$work/view-actual" ||
    finding "$1" "stale view $2, expected the text of $3"
}

replay() { # replay <program> <facts> <expected output> <expected status>
  local status
  {
    status=0
    (
      ulimit -t "$max_cpu_seconds"
      exec env -i PATH="$PATH" LC_ALL=C awk -f "$1" <"$2" 2>/dev/null
    ) || status=$?
    echo "$status" >"$work/status"
  } | head -c "$((max_bytes + 1))" >"$work/output"
  if over_bounds "$work/output"; then
    finding "$2" "replayed output is over the bound"
    return
  fi
  status=$(cat "$work/status")
  [ "$status" = "$4" ] || finding "$2" "replay exited $status, expected $4"
  cmp -s "$work/output" "$3" || finding "$2" "replayed output differs from $3"
}

check_export() { # check_export <export folder's parent> <skill name>
  local dir=$1 manifest=$1/export/manifest.tsv before=$findings
  local listed=$work/listed guidance='' operations='' file
  local kind id a b c d e f

  if has_symlink "$manifest"; then finding "$manifest" "passes through a symlink"; return; fi
  if ! exists_exactly "$dir" "$manifest"; then finding "$manifest" "missing"; return; fi
  lint "$manifest" lint_bytes "$manifest" "$ascii" 'holds a byte outside printable ASCII'
  [ "$findings" -eq "$before" ] || return 0
  if ! parse_manifest "$manifest" "$2" >"$work/records"; then
    echo "check-behavior-export.sh: could not check $manifest" >&2
    exit 2
  fi
  lint "$manifest" sed -n 's/^!	//p' "$work/records"
  [ "$findings" -eq "$before" ] || return 0

  echo export/manifest.tsv >"$listed"
  find "$dir/export" ! -type d -print0 >"$work/found"
  while IFS=$'\t' read -r kind id a b c d e; do
    case $kind in
      guidance)
        guidance="$guidance $a"
        printf '%s\t%s\n' "$id" "$a" >>"$work/guidance"
        check_file "$dir" "$a" "$b"; echo "$a" >>"$listed" ;;
      operation) operations="$operations $id" ;;
      evaluator)
        printf '%s\t%s\t%s\n' "$id" "$b" "$d" >>"$work/evaluators"
        check_file "$dir" "$b" "$c"; echo "$b" >>"$listed" ;;
      vector)
        check_file "$dir" "$c" "$d"; echo "$c" >>"$listed"
        f=${e#*$'\t'}; e=${e%%$'\t'*}
        check_file "$dir" "$e" "$f"; echo "$e" >>"$listed" ;;
    esac
  done <"$work/records"

  while IFS= read -r -d '' file; do
    if [[ "$file" == *$'\n'* ]]; then
      finding "$dir/export" "a file name holds a line feed"
    elif ! grep -qxF -- "${file#"$dir/"}" "$listed"; then
      finding "$file" "not listed in the manifest"
    fi
  done <"$work/found"
  [ "$findings" -eq "$before" ] || return 0

  while IFS=$'\t' read -r id a; do
    lint "$dir/$a" lint_guidance "$dir/$a" "$a" "$guidance"
  done <"$work/guidance"
  while IFS=$'\t' read -r id a b; do
    lint "$dir/$a" lint_bytes "$dir/$a" "$ascii" 'holds a byte outside printable ASCII'
    lint "$dir/$a" lint_program "$dir/$a"
  done <"$work/evaluators"
  while IFS=$'\t' read -r kind id a b c d e; do
    case $kind in
      view)
        file=$(awk -F'\t' -v id="$b" '$1 == id { print $2 }' "$work/guidance")
        check_view "$dir/$a" "$id" "$dir/$file" "$dir" ;;
      vector)
        e=${e%%$'\t'*}
        for file in "$dir/$c" "$dir/$e"; do
          ! over_bounds "$file" || finding "$file" "over the bound"
        done
        if [ "$b" = 0 ]; then
          f=$(awk -F'\t' -v id="$a" '$1 == id { print $3 }' "$work/evaluators")
          lint "$dir/$c" lint_facts "$dir/$c" "$f"
        fi
        lint "$dir/$e" lint_output "$dir/$e" "$b" "$operations" ;;
    esac
  done <"$work/records"
  [ "$findings" -eq "$before" ] || return 0

  while IFS=$'\t' read -r kind id a b c d e; do
    [ "$kind" = vector ] || continue
    file=$(awk -F'\t' -v id="$a" '$1 == id { print $2 }' "$work/evaluators")
    replay "$dir/$file" "$dir/$c" "$dir/${e%%$'\t'*}" "$b"
  done <"$work/records"
}

exports=0
for entry in skills/*/export skills/.[!.]*/export skills/..?*/export; do
  if [ ! -e "$entry" ] && [ ! -L "$entry" ]; then continue; fi
  skill=${entry#skills/}
  skill=${skill%/export}
  case $skill in
    land-approved-prs | merge-cleanup)
      : >"$work/guidance"; : >"$work/evaluators"
      check_export "skills/$skill" "$skill"
      exports=$((exports + 1)) ;;
    *) finding "$entry" "only land-approved-prs and merge-cleanup may have an export" ;;
  esac
done
: >"$work/guidance"; : >"$work/evaluators"
check_export "$sample" sample

if [ "$findings" -gt 0 ]; then
  echo "behavior export: $findings finding(s)"
  exit 1
fi
echo "behavior export: $exports skill export(s) and the sample match"
