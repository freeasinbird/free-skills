function record(id, text) {
  record_id[++records] = id
  record_text[records] = text
  recorded[id] = 1
}
function finish(decision, reason,   i) {
  if (recorded["stacked"] && !recorded["blocker"] && unread != "") record("stacked", unread)
  if (records_max < records) {
    decision = "held"
    reason = "Dependencies of " unit " has more than " records_max " entries"
    records = 0
  }
  print "decision\t" decision
  for (i = 1; i <= records; i++) print record_id[i] "\t" encode(record_text[i])
  if (reason != "") print "reason\t" encode(reason)
  exit 0
}
function hold(reason) {
  gsub(/;/, ",", reason)
  finish("held", reason)
}
function decode(value, lines,   parts, total, count, i, mark, text) {
  total = split(value, parts, /\\/)
  text = total ? parts[1] : ""
  count = 0
  for (i = 2; i <= total; i++) {
    if (parts[i] == "") {
      if (i == total) return 0
      text = text "\\" parts[++i]
      continue
    }
    mark = substr(parts[i], 1, 1)
    if (mark == "n") {
      lines[++count] = text
      text = substr(parts[i], 2)
    } else if (mark == "t") text = text "\t" substr(parts[i], 2)
    else if (mark == "r") text = text "\r" substr(parts[i], 2)
    else return 0
  }
  lines[++count] = text
  return count
}
function swap(text, from, to,   parts, total, i) {
  if (!index(text, from)) return text
  total = split(text, parts, from)
  text = parts[1]
  for (i = 2; i <= total; i++) text = text to parts[i]
  return text
}
function encode(text) {
  text = swap(text, "\\", "\\\\")
  text = swap(text, "\t", "\\t")
  return swap(text, "\r", "\\r")
}
function full_key(ref, base,   hash, owner, number) {
  hash = index(ref, "#")
  owner = tolower(substr(ref, 1, hash - 1))
  number = substr(ref, hash + 1)
  sub(/^0+/, "", number)
  if (owner != "" && !index(owner, "/")) return ""
  return (owner == "" ? base : owner) "#" (number == "" ? "0" : number)
}
function last_index(s, t,   p, q) {
  p = 0
  while (q = index(substr(s, p + 1), t)) p += q
  return p
}
function read_form(t) {
  t = bare(t)
  gsub(/[ \t]+/, " ", t)
  sub(/ $/, "", t)
  return t
}
function bare(t) {
  gsub(/\*\*/, "", t)
  gsub(/`/, "", t)
  return t
}

function note_unread(t,   rest) {
  if (unread != "") return
  rest = tolower(t)
  if ((line_above " " rest) ~ /starts? after/) unread = t
  line_above = rest
  if (ungated(rest)) return
  if (match(rest, "^" CLAUSE "(" ENTRY_JOINER CLAUSE ")*")) rest = substr(rest, RLENGTH + 1)
  if (rest ~ /blocker/ || rest ~ /starts?[ -]after/ || rest ~ /#[0-9]/) unread = t
}
function parse_entry(t,   rel, got, s) {
  t = tolower(t)
  while (1) {
    if (!match(t, "^" RELATION)) return 0
    rel = substr(t, 1, RLENGTH)
    t = substr(t, RLENGTH + 1)
    if (!sub(/^:?[ \t]+/, "", t)) return 0
    if (t ~ ("^none" WORD_END)) t = substr(t, 5)
    else {
      got = 0
      while (match(t, "^" REFERENCE)) {
        record(rel, full_key(substr(t, 1, RLENGTH), fact["repository"]))
        got++
        t = substr(t, RLENGTH + 1)
        sub(/^[ \t]*\([^)]*\)/, "", t)
        if (t !~ ("^" JOINER REFERENCE)) break
        match(t, "^" JOINER)
        t = substr(t, RLENGTH + 1)
      }
      if (!got) return 0
    }
    if (t ~ /^[ \t]*$/) return 1
    if (t ~ NOTE_START) return reverse_only(t)
    if (!match(t, /^[ \t]*[;,][ \t]*(and[ \t]+)?/) && !match(t, /^[ \t]+and[ \t]+/)) return 0
    s = substr(t, RLENGTH + 1)
    if (s !~ ("^" RELATION)) return 0
    t = s
  }
}
function reverse_only(t) {
  t = tolower(t)
  while (match(t, /starts-after/)) {
    t = substr(t, RSTART + RLENGTH)
    sub(/^:?[ \t]+/, "", t)
    if (!match(t, "^" REFERENCE)) return 0
    if (full_key(substr(t, 1, RLENGTH), fact["repository"]) != fact["unit"]) return 0
  }
  return 1
}
function blocker_line(t) {
  t = bare(t)
  sub(LIST_MARKER, "", t)
  return tolower(t) ~ BLOCKER
}
function ungated(t) {
  sub(/ $/, "", t)
  return t ~ SOFT_ENTRY || t ~ OVERLAP_ENTRY
}
function names_entry(t) {
  return t ~ (RELATION ":?[ \t]+" REFERENCE)
}
function plain(t) {
  t = tolower(t)
  gsub(/[*`]/, "", t)
  gsub(/_+stacked-on:?_+/, "stacked-on", t)
  sub(PLAIN_MARKER, "", t)
  gsub(/[ \t]+/, " ", t)
  sub(/^ /, "", t)
  sub(/ $/, "", t)
  return t
}
function stacked(t,   entry, declares, rest, sep) {
  t = plain(t)
  entry = (t ~ ("^" RELATION))
  while (match(t, /stacked-on/)) {
    declares = entry && substr(t, 1, RSTART - 1) ~ DECLARES
    t = rest = substr(t, RSTART + RLENGTH)
    if (rest ~ /^[a-z0-9-]/) continue
    sub(/^ ?:? ?/, "", rest)
    sep = length(rest) < length(t)
    if (rest ~ ("^_?none" WORD_END)) continue
    if (declares) return 1
    sub(/^["'[(<_]+/, "", rest)
    sub(PR_PREFIX, "#", rest)
    if (match(rest, /^([a-z0-9_.-]+\/)?[a-z0-9_.-]*#[0-9]+/)) {
      if (full_key(substr(rest, 1, RLENGTH), fact["repository"]) != fact["unit"]) return 1
      continue
    }
    if (entry || (sep && rest ~ /^[^ ]+\// && rest !~ NO_BRANCH)) return 1
  }
  return 0
}
function open_end(t) { return plain(t) ~ OPEN_END }
function ends_line(t) { return plain(t) ~ /[.;:)]$/ }
function starts_entry(t) {
  t = plain(t)
  if (t !~ ("^" RELATION)) return 0
  gsub(BARE_MENTION, "", t)
  return t ~ STACKED_VALUE
}
function dep_text(t, item,   lt) {
  lt = tolower(t)
  if (lt ~ ("^" RELATION)) {
    if (parse_entry(t)) return
    if (lt ~ /starts-after/) hold("cannot parse a Dependencies entry of " unit ": " t)
    return
  }
  if (item || lt ~ ("^" REFERENCE) || !reverse_only(t))
    hold("cannot parse a Dependencies entry of " unit ": " t)
}

function open_comment(t) { return last_index(t, COMMENT_END) < last_index(t, "<!--") }
function mark_hidden(   i, t, k, run, kind, len, unsure, shown, html) {
  kind = ""
  for (i = 1; i <= n; i++) {
    t = L[i]
    HID[i] = 0
    match(t, /^ */)
    k = RLENGTH
    run = substr(t, k + 1)
    sub(/[ \t]+$/, "", run)
    if (kind != "") {
      HID[i] = 1
      if (shown == "" && (t ~ /^#+[ \t]/ || t ~ LEAD)) shown = t
      if (kind == "comment") {
        if (index(t, COMMENT_END)) {
          if (open_comment(t)) unsure = 1
          else kind = ""
        }
      } else if (k <= 3 && (run ~ /^`+$/ || run ~ /^~+$/) && substr(run, 1, 1) == kind && len <= length(run)) kind = ""
      if (kind == "" && unsure && shown != "" && HID_DOUBT == "") HID_DOUBT = shown
      continue
    }
    if (html == "pre") {
      if (tolower(t) ~ RAW_CLOSE) html = ""
    } else if (t !~ /[^ \t]/) html = ""
    if (3 < k) continue
    if (match(run, FENCE_OPEN)) {
      len = RLENGTH
      kind = substr(run, 1, 1)
      if (kind == "`" && index(substr(run, len + 1), "`")) {
        kind = ""
        continue
      }
    } else if (substr(run, 1, 4) == "<!--") {
      HID[i] = 1
      if (!open_comment(t)) continue
      kind = "comment"
    } else {
      if (html == "" && run ~ /^<[A-Za-z\/?!]/) {
        html = tolower(run) ~ RAW_OPEN ? "pre" : "raw"
        if (html == "pre" && tolower(run) ~ RAW_CLOSE) html = ""
      }
      continue
    }
    HID[i] = 1
    shown = ""
    unsure = k || index(t, COMMENT_END) || html != ""
  }
  if (kind != "" && shown != "" && HID_DOUBT == "") HID_DOUBT = shown
}

function parse_section(at,   i, lvl, t, lt, item, seen, nonef, stated, line, prev) {
  match(L[at], /^#+/)
  lvl = RLENGTH
  note_unread(read_form(L[at]))
  for (i = at + 1; i <= n; i++) {
    t = L[i]
    if (!HID[i] && t ~ /^#+[ \t]/) {
      match(t, /^#+/)
      if (RLENGTH <= lvl) break
      note_unread(read_form(t))
      prev = ""
      continue
    }
    item = (t ~ LIST_ITEM)
    if (item)
      while (i < n && L[i + 1] ~ /^[ \t]+[^ \t]/ && L[i + 1] !~ LIST_ITEM) {
        if (starts_entry(L[i + 1]) && stacked(L[i + 1])) record("stacked", L[i + 1])
        t = t " " L[++i]
      }
    sub(LIST_MARKER, "", t)
    t = read_form(t)
    if (t == "") {
      prev = ""
      continue
    }
    note_unread(t)
    lt = tolower(t)
    line = (!item && !starts_entry(t) && lt ~ ("^" RELATION)) ? prev " " t : t
    prev = item ? "" : t
    if (stacked(open_end(line) && i < n ? line " " plain(L[i + 1]) : line)) record("stacked", t)
    if (lt ~ NONE) {
      if (names_entry(lt)) hold("Dependencies of " unit " say none, then: " t)
      if (!seen) nonef = 1
      seen = stated = 1
      continue
    }
    seen = 1
    if (blocker_line(t)) {
      if (names_entry(lt)) hold("cannot parse a Dependencies entry of " unit ": " t)
      record("blocker", t)
      stated = 1
      continue
    }
    if (lt ~ /^fence[.:]/) {
      if (!reverse_only(t)) hold("cannot parse a Dependencies entry of " unit ": " t)
      continue
    }
    if (item && ungated(lt)) {
      stated = 1
      continue
    }
    if (!nonef) {
      dep_text(t, item)
      if (lt ~ ("^" RELATION)) stated = 1
      continue
    }
    if (lt ~ ("^" RELATION) || lt ~ REFERENCES_ONLY) hold("Dependencies of " unit " say none, then: " t)
  }
  if (!stated) hold("the Dependencies section of " unit " has no entry and no none")
}
function parse_lead(at,   i, para, blk, line, lt) {
  para = L[at]
  sub(LEAD "([*][*])?[ \t]*", "", para)
  blk = blocker_line(para) ? para : ""
  line = para
  for (i = at + 1; i <= n && L[i] ~ /[^ \t]/; i++) {
    para = para " " L[i]
    if (blk == "" && blocker_line(L[i])) blk = L[i]
    if (open_end(line)) line = line " " plain(L[i])
    else if (L[i] ~ LIST_ITEM || ends_line(line) || starts_entry(L[i])) {
      if (stacked(line)) record("stacked", read_form(line))
      line = L[i]
    } else line = line " " L[i]
  }
  para = bare(para)
  gsub(/[ \t]+/, " ", para)
  lt = tolower(para)
  if (stacked(line)) record("stacked", read_form(line))
  note_unread(para)
  if (blk != "") {
    blk = bare(blk)
    gsub(/[ \t]+/, " ", blk)
    if (names_entry(tolower(blk))) hold("cannot parse the Dependencies field of " unit ": " para)
    record("blocker", blk)
    return
  }
  if (lt ~ NONE) {
    if (!reverse_only(para)) hold("cannot parse the Dependencies field of " unit ": " para)
    return
  }
  if (lt ~ ("^" RELATION) && (parse_entry(para) || lt !~ /starts-after/)) return
  if (ungated(lt)) return
  hold("cannot parse the Dependencies field of " unit ": " para)
}
function parse_deps(   i, fields, heading, lead) {
  mark_hidden()
  if (HID_DOUBT != "") {
    sub(/\t.*$/, "", HID_DOUBT)
    hold("cannot tell whether a line of " unit " is in a code block or comment: " HID_DOUBT)
  }
  for (i = 1; i <= n; i++) {
    if (HID[i]) continue
    if (L[i] ~ HEADING) {
      fields++
      if (!heading) heading = i
    } else if (L[i] ~ LEAD) {
      fields++
      if (!lead) lead = i
    }
  }
  if (1 < fields) hold("the body of " unit " has " fields " Dependencies fields")
  if (heading) parse_section(heading)
  else if (lead) parse_lead(lead)
  else hold("open unit " unit " has no Dependencies field")
}

BEGIN {
  FS = "\t"
  records_max = 998
  required = split("repository unit unit-ref unit-body", names, " ")
  for (i = 1; i <= required; i++) known[names[i]] = 1
  OR = "\174"
  RELATION = "(starts-after" OR "merges-after" OR "stacked-on" OR "exclusive-with)"
  REFERENCE = "([a-z0-9_.-]+/[a-z0-9_.-]+)?#[0-9]+"
  JOINER = "(,[ \t]*(and[ \t]+)?" OR "[ \t]+and[ \t]+)"
  WORD_END = "([^a-z0-9]" OR "$)"
  NOTE_START = "^[ \t]*(:" OR "[.]([ \t]" OR "$))"
  NONE = "^(none" OR "_no response_)([^a-z0-9_]" OR "$)"
  REFERENCES_ONLY = "^(" REFERENCE "[ \t,.]*(and[ \t]+)?)+$"
  BLOCKER = "^blocker" "([^a-z]" OR "$)"
  STACK_TARGET = "(((prs?" OR "pull requests?) )?" REFERENCE OR "[a-z0-9_.-]+/[a-z0-9_./-]+)"
  ENTRY_JOINER = "([ \t]*[;,][ \t]*(and[ \t]+)?" OR "[ \t]+and[ \t]+)"
  CLAUSE = "((starts-after" OR "merges-after" OR "exclusive-with):? (none" OR REFERENCE "(" JOINER REFERENCE ")*)" OR "stacked-on:? (none" OR STACK_TARGET "(" JOINER STACK_TARGET ")*))"
  SOFT_ENTRY = "^soft:? " REFERENCE "((," OR " and" OR ", and) " REFERENCE ")*[.]?$"
  OVERLAP_ENTRY = "^expected additive overlap on [^ #]+ with " REFERENCE "[.]?$"
  MARKER = "([-*+]" OR "[0-9]+[.)]" OR "\076)[ \t]+"
  LIST_ITEM = "^[ \t]*" MARKER
  LIST_MARKER = "^[ \t]*(" MARKER ")?"
  PLAIN_MARKER = "^[ \t]*(([-+]" OR "[0-9]+[.)]" OR "\076)[ \t]+)?"
  DECLARES = "(^" OR "[,;] ?)(and )?$"
  PR_PREFIX = "^(prs?" OR "pull requests?):? [[(\"]*#?"
  NO_BRANCH = "^#?(and/or" OR "n/a)([^a-z0-9/]" OR "$)"
  OPEN_END = "stacked-on ?:?( prs?" OR " pull" "( requests?)?)?$"
  BARE_MENTION = "stacked-on " "(and" OR "or" OR "nor" OR "empty" OR "n/a" OR "relations?" OR "#[0-9]+)([^a-z0-9-]" OR "$)"
  STACKED_VALUE = "stacked-on" "(: ?" OR " )[^ ]"
  HEADING = "^#+[ \t]+Dependencies" "([^A-Za-z]" OR "$)"
  LEAD = "^([-*][ \t]+)?([*][*])?Dependencies" "([*][*])?[:.]"
  FENCE_OPEN = "^(```+" OR "~~~+)"
  COMMENT_END = "--\076"
  RAW_TAG = "(pre" OR "script" OR "style" OR "textarea)"
  RAW_OPEN = "^<" RAW_TAG "([ \t\076]" OR "$)"
  RAW_CLOSE = "</" RAW_TAG "\076"
}
NF != 2 || !($1 in known) || ($1 in fact) {
  invalid = 1
  next
}
{
  fact[$1] = $2
}
END {
  for (i = 1; i <= required; i++) if (!(names[i] in fact)) invalid = 1
  if (!invalid) {
    n = decode(fact["unit-body"], L)
    invalid = !n || fact["repository"] !~ /^[a-z0-9_.-]+\/[a-z0-9_.-]+$/ ||
      fact["unit"] !~ /^[^#]+#[0-9]+$/ || full_key(fact["unit"]) != fact["unit"] ||
      index(fact["unit"], fact["repository"] "#") != 1 ||
      fact["unit-ref"] !~ /^([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)?#[0-9]+$/ ||
      full_key(fact["unit-ref"], fact["repository"]) != fact["unit"]
  }
  if (invalid) {
    print "decision\tinvalid-facts"
    exit 3
  }
  unit = fact["unit-ref"]
  for (i = 1; i <= n; i++) sub(/\r$/, "", L[i])
  parse_deps()
  finish("stated")
}
