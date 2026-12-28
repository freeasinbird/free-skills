function finish(decision, reason) {
  print "decision\t" decision
  if (reason != "") print "reason\t" encode(reason)
  exit 0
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
  return (owner == "" ? base : owner) "#" (number == "" ? "0" : number)
}
function last_index(s, t,   p, q) {
  p = 0
  while (q = index(substr(s, p + 1), t)) p += q
  return p
}
function join(list, item, mark) { return list == "" ? item : list mark item }

function count_node_declarations(a, b,   s, i, len, p, c, d, e, q, w, stmt, stmt_was) {
  if (L[a] ~ /^[ \t]*---[ \t]*$/)
    for (i = a + 1; i <= b; i++)
      if (L[i] ~ /^[ \t]*---[ \t]*$/) {
        a = i + 1
        break
      }
  s = ""
  for (i = a; i <= b; i++) s = s L[i] "\n"
  len = length(s)
  p = 1
  stmt = 1
  while (p <= len) {
    c = substr(s, p, 1)
    d = substr(s, p, 2)
    if (c == "\n" || c == ";") {
      stmt = 1
      p++
      continue
    }
    if (c == " " || c == "\t") {
      p++
      continue
    }
    if (d == "%%") {
      p = line_end(s, p)
      continue
    }
    stmt_was = stmt
    stmt = 0
    if (stmt_was && match(substr(s, p, 12), /^[A-Za-z]+/)) {
      w = substr(s, p, RLENGTH)
      e = substr(s, p + RLENGTH, 1)
      if ((w == "accTitle" || w == "accDescr") && e ~ /[ \t:{]/) {
        p += RLENGTH
        while (substr(s, p, 1) ~ /[ \t]/) p++
        if (substr(s, p, 1) != "{") {
          p = line_end(s, p)
          continue
        }
        q = index(substr(s, p), "}")
        p = q ? p + q : len + 1
        continue
      }
      if (w in KEYWORD && (e == "" || e ~ /[ \t\n;]/)) {
        p = statement_end(s, p + RLENGTH)
        continue
      }
    }
    if (c == "\"") {
      p = string_end(s, p)
      continue
    }
    if (d == "--" || d == "-." || d == "==") {
      p = edge_end(s, p)
      continue
    }
    for (q = p; q <= len && substr(s, q, 1) !~ ID_END && substr(s, q, 2) !~ ARROW_START; q++) ;
    if (q == p) {
      p++
      continue
    }
    w = substr(s, p, q - p)
    p = q
    c = substr(s, p, 1)
    if (c == "[" || c == "(" || c == "{" || c == "\076" || substr(s, p, 2) == "\100{") {
      NIDC[w]++
      p = shape_end(s, p + (c == "\100" ? 2 : 1))
    }
  }
}
function string_end(s, p,   q) {
  q = index(substr(s, p + 1), "\"")
  return q ? p + q + 1 : length(s) + 1
}
function line_end(s, p,   q) {
  q = index(substr(s, p), "\n")
  return q ? p + q - 1 : length(s) + 1
}
function statement_end(s, p,   c, len) {
  len = length(s)
  while (p <= len) {
    c = substr(s, p, 1)
    if (c == "\n" || c == ";" || substr(s, p, 2) == "%%") return p
    p = (c == "\"") ? string_end(s, p) : p + 1
  }
  return p
}
function shape_end(s, p,   c, len) {
  len = length(s)
  while (p <= len) {
    c = substr(s, p, 1)
    if (c == "\"") {
      p = string_end(s, p)
      continue
    }
    p++
    if (c ~ /[])}]/) {
      while (substr(s, p, 1) ~ /[])}]/) p++
      return p
    }
  }
  return p
}
function edge_end(s, p,   q, c, len, closer) {
  len = length(s)
  q = p + 2
  if (substr(s, q, 1) ~ ARROW_REST) return arrow_end(s, q)
  closer = (substr(s, p, 2) == "-.") ? ".-" : substr(s, p, 2)
  while (q <= len) {
    c = substr(s, q, 1)
    if (c == "\n") break
    if (substr(s, q, 2) == closer) return arrow_end(s, q + 2)
    q = (c == "\"") ? string_end(s, q) : q + 1
  }
  return p + 2
}
function arrow_end(s, q,   r, c, len) {
  len = length(s)
  while (substr(s, q, 1) ~ /[-.=]/) q++
  if (substr(s, q, 1) ~ ARROW_HEAD) q++
  for (r = q; substr(s, r, 1) ~ /[ \t]/; r++) ;
  if (substr(s, r, 1) != "\174") return q
  r++
  while (r <= len) {
    c = substr(s, r, 1)
    if (c == "\174") return r + 1
    if (c == "\n") return q
    r = (c == "\"") ? string_end(s, r) : r + 1
  }
  return r
}

function parse_tracker(   i, s0, s1, u0, u1, lane, ref, k, ln, rest, p, dbl, lbl, nm, cnt, j, t, ids, m, cls, x, key_name, id) {
  s0 = s1 = u0 = u1 = 0
  for (i = 1; i <= n; i++) {
    if (L[i] !~ /^## /) continue
    if (s0 && !s1) s1 = i
    if (u0 && !u1) u1 = i
    if (!s0 && L[i] ~ /^## Status[ \t]*$/) s0 = i
    else if (!u0 && L[i] ~ /^## Units[ \t]*$/) u0 = i
  }
  if (!s0 || !u0) finish("stop", "not on the shared tracker format: no ## Status or ## Units section")
  if (!s1) s1 = n + 1
  if (!u1) u1 = n + 1

  lane = ""
  for (i = u0 + 1; i < u1; i++) {
    if (L[i] ~ /^### /) {
      lane = ""
      if (L[i] ~ /^### lane:[^ \t]/) {
        lane = substr(L[i], 10)
        sub(/[ \t]+$/, "", lane)
      }
      continue
    }
    if (L[i] !~ /^[ \t]*[-*+][ \t]+\[[ xX]\]/) continue
    if (L[i] !~ /^- \[[ xX]\] ([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)?#[0-9]+[ \t]*$/)
      finish("stop", "not on the shared tracker format: unit line is not `- [ ] #N`: " L[i])
    ref = substr(L[i], 7)
    sub(/[ \t]+$/, "", ref)
    k = full_key(ref, repo)
    if (k in UIDX) finish("ambiguous", "unit " ref " is listed twice under Units")
    nu++
    UK[nu] = k
    UD[nu] = ref
    UL[nu] = i
    UIDX[k] = nu
    ULANE[k] = lane
    UT[k] = (substr(L[i], 4, 1) != " ")
  }
  if (!nu) finish("stop", "not on the shared tracker format: no unit lines under ## Units")

  f0 = f1 = 0
  for (i = s0 + 1; i < s1; i++) {
    if (!f0) {
      if (L[i] ~ /^[ \t]*```[ \t]*mermaid[ \t]*$/) f0 = i
      continue
    }
    if (L[i] ~ /^[ \t]*```[ \t]*$/) {
      f1 = i
      break
    }
  }
  if (!f1) finish("stop", "not on the shared tracker format: no mermaid chart under ## Status")
  b0 = 0
  for (i = f1 + 1; i < s1; i++)
    if (L[i] ~ /^- \*\*Startable now:\*\*/) {
      b0 = i
      break
    }
  if (!b0) finish("stop", "not on the shared tracker format: no **Startable now** bullet")
  bend = b0
  while (bend + 1 < s1 && L[bend + 1] ~ /^[ \t]+[^ \t]/) bend++

  count_node_declarations(f0 + 1, f1 - 1)
  IND = ""
  for (i = f0 + 1; i < f1; i++) {
    ln = L[i]
    if (ln ~ /[^ \t]/) {
      match(ln, /^[ \t]*/)
      IND = substr(ln, 1, RLENGTH)
    }
    if (ln ~ /^[ \t]*class[ \t]+[^ \t]+[ \t]+[A-Za-z0-9_-]+[ \t]*;?[ \t]*$/) {
      t = ln
      sub(/^[ \t]*class[ \t]+/, "", t)
      sub(/[ \t]*;?[ \t]*$/, "", t)
      match(t, /[ \t]+/)
      cls = substr(t, RSTART + RLENGTH)
      m = split(substr(t, 1, RSTART - 1), ids, ",")
      for (j = 1; j <= m; j++) CLS[ids[j], cls] = 1
      if (cls == "startable") {
        SL[++nsl] = i
        if (nsl == 1) {
          match(ln, /^[ \t]*/)
          SLIND = substr(ln, 1, RLENGTH)
        }
        for (j = 1; j <= m; j++)
          if (!(ids[j] in SEEN)) {
            SEEN[ids[j]] = 1
            SO[++nso] = ids[j]
          }
      }
      continue
    }
    if (ln ~ /^[ \t]*class[ \t]/) finish("stop", "not on the shared tracker format: class line does not parse: " ln)
    if (ln !~ /^[ \t]*[A-Za-z0-9_-]+\["[^"]*"\][ \t]*;?[ \t]*$/ &&
      ln !~ /^[ \t]*[A-Za-z0-9_-]+\[\["[^"]*"\]\][ \t]*;?[ \t]*$/) continue
    match(ln, /^[ \t]*/)
    rest = substr(ln, RLENGTH + 1)
    p = index(rest, "[")
    id = substr(rest, 1, p - 1)
    dbl = (substr(rest, p, 3) == "[[\"")
    lbl = substr(rest, p + (dbl ? 3 : 2))
    lbl = substr(lbl, 1, last_index(lbl, "\"") - 1)
    if (!match(lbl, /([A-Za-z0-9_.-]+\/)?[A-Za-z0-9_.-]*#[0-9]+/)) continue
    ref = substr(lbl, RSTART, RLENGTH)
    k = full_key(ref, repo)
    if (k !~ /\//) {
      nm = k
      cnt = 0
      for (j = 1; j <= nu; j++) {
        x = UK[j]
        sub(/^.*\//, "", x)
        if (x == nm) {
          cnt++
          k = UK[j]
        }
      }
      if (1 < cnt) finish("ambiguous", "node " id " (" ref ") matches more than one unit")
      if (!cnt) continue
    }
    if (!(k in UIDX)) continue
    if (k in NODE) finish("ambiguous", "unit " UD[UIDX[k]] " has two nodes, " NODE[k] " and " id)
    NODE[k] = id
    NL[k] = i
    ND[k] = dbl
    NODE_UNIT[id] = k
  }
  for (j = 1; j <= nu; j++)
    if (UK[j] in NODE && 1 < NIDC[NODE[UK[j]]])
      finish("ambiguous", "node " NODE[UK[j]] " of unit " UD[j] " is declared more than once")
  for (j = 1; j <= nu; j++)
    if (!(UK[j] in NODE))
      finish("stop", "not on the shared tracker format: unit " UD[j] " has no node line of the form id[\"#N ...\"]")
}

function read_rows(   total, rows, i, count, cell, k, last, value) {
  total = decode(fact["issue-states"], rows)
  if (!total) return 0
  for (i = 1; i <= total && fact["issue-states"] != ""; i++) {
    count = split(rows[i], cell, "\t")
    if (count != 2 || !is_key(cell[1]) || cell[1] in STATE) return 0
    if (cell[2] != "merged" && cell[2] != "open" && cell[2] != "closed") return 0
    STATE[cell[1]] = cell[2]
  }
  total = decode(fact["stack-evidence"], rows)
  if (!total) return 0
  for (i = 1; i <= total && fact["stack-evidence"] != "none"; i++) {
    count = split(rows[i], cell, "\t")
    if (count != 3 || !is_key(cell[1]) || cell[1] in BASE) return 0
    if (cell[2] != "merged" && cell[2] != "open" && cell[2] != "closed") return 0
    if (cell[3] != "none" && cell[3] != "retargeted" && cell[3] != "pending") return 0
    BASE[cell[1]] = cell[2]
    RETARGET[cell[1]] = cell[3]
  }
  total = decode(fact["dependency-records"], rows)
  if (!total) return 0
  last = ""
  for (i = 1; i <= total && fact["dependency-records"] != ""; i++) {
    count = split(rows[i], cell, "\t")
    k = cell[1]
    if (count != 3 || !is_key(k) || decode(cell[3], value) != 1) return 0
    if ((cell[2] == "decision") != (k != last)) return 0
    if (last != "" && (k != last) && FIELD[last] == "held" && !(last in REASON)) return 0
    last = k
    if (k in REASON) return 0
    if (cell[2] == "decision") {
      if (k in FIELD || (cell[3] != "stated" && cell[3] != "held")) return 0
      FIELD[k] = cell[3]
    } else if (cell[2] == "reason") {
      if (FIELD[k] != "held" || value[1] == "") return 0
      REASON[k] = value[1]
    } else if (cell[2] == "blocker") BLOCKED[k] = 1
    else if (cell[2] == "stacked") {
      STACKED[k] = 1
      if (!only_stacks(value[1])) MIXED[k] = 1
    }
    else if (cell[2] in RELATION) {
      if (!is_key(cell[3])) return 0
      if (cell[2] == "starts-after") NEEDS[k, ++needed[k]] = cell[3]
    } else return 0
  }
  return last == "" || FIELD[last] != "held" || last in REASON
}
function is_key(text) { return text ~ /^[a-z0-9_.-]+\/[a-z0-9_.-]+#[0-9]+$/ }

function only_stacks(text,   rest) {
  text = tolower(text)
  if (!match(text, STACK_ENTRY)) return 0
  rest = substr(text, RLENGTH + 1)
  if (rest !~ /^( \([^)]*\))?([.:]( .*)?)?$/) return 0
  return rest !~ /blocker/ && rest !~ /starts?[ -]after/ && rest !~ /#[0-9]/
}
function stack_hold(k) {
  if (fact["stack-rule"] != "proven-base" || !(k in BASE)) return "stacked-on line in Dependencies"
  if (k in MIXED) return "stacked-on line in Dependencies says more than its base"
  if (BASE[k] == "closed") return "stacked-on base closed without merging"
  if (BASE[k] == "merged" && RETARGET[k] == "pending") return "stacked-on base merged but its retarget is pending"
  return ""
}
function decide(k, shown,   i, need, prefix) {
  if (!(k in FIELD)) finish("missing-evidence", "no dependency records for open unit " shown)
  R[k] = 1
  if (k in REASON) H[k] = REASON[k]
  else if (k in BLOCKED) H[k] = "Blocker line in Dependencies"
  else if (k in STACKED) H[k] = stack_hold(k)
  prefix = repo "#"
  for (i = 1; i <= needed[k]; i++) {
    need = NEEDS[k, i]
    if (!(need in STATE)) finish("missing-evidence", "no issue facts for " need ", a prerequisite of unit " shown)
    if (STATE[need] == "merged") continue
    R[k] = 0
    WAIT[k, ++waiting[k]] = index(need, prefix) == 1 ? substr(need, length(repo) + 1) : need
  }
  if (H[k] != "") R[k] = waiting[k] = 0
}

function rewrite(   status, ending, j, k, i, p, q, fen, own, ids, s, quals, out, anyopen, anyfenced, anyowner, anyheld, allmerged, waits, nwhy, w, why, ticked, bordered, left, text) {
  ticked = bordered = left = ids = out = waits = ""
  anyopen = anyfenced = anyowner = anyheld = 0
  allmerged = 1
  for (j = 1; j <= nu; j++) {
    k = UK[j]
    if (!(k in STATE)) finish("missing-evidence", "no issue facts for unit " UD[j])
    if (STATE[k] == "open") decide(k, UD[j])
  }
  for (j = 1; j <= nu; j++) {
    k = UK[j]
    i = UL[j]
    if (STATE[k] == "merged" && !UT[k]) {
      L[i] = "- [x]" substr(L[i], 6)
      ticked = join(ticked, UD[j], ", ")
    } else if (UT[k] && STATE[k] != "merged") left = join(left, UD[j] " ticked but not merged", ", ")
    i = NL[k]
    if (STATE[k] == "merged" && !ND[k]) {
      p = index(L[i], "[\"")
      q = last_index(L[i], "\"]")
      L[i] = substr(L[i], 1, p - 1) "[[\"" substr(L[i], p + 2, q - p - 2) "\"]]" substr(L[i], q + 2)
      bordered = join(bordered, NODE[k], ", ")
    } else if (ND[k] && STATE[k] != "merged") left = join(left, NODE[k] " double-bordered but not merged", ", ")
    if (STATE[k] != "merged") allmerged = 0
    if (STATE[k] != "open") continue
    anyopen = 1
    fen = (NODE[k], "fenced") in CLS
    own = (NODE[k], "owner") in CLS
    if (fen) anyfenced = 1
    if (own) anyowner = 1
    if (H[k] != "") left = join(left, UD[j] " held: " H[k], ", ")
    if (fen || own) continue
    if (H[k] != "") anyheld = 1
    for (w = 1; w <= waiting[k]; w++)
      if (!(WAIT[k, w] in WSEEN)) {
        WSEEN[WAIT[k, w]] = 1
        waits = join(waits, WAIT[k, w], ", ")
      }
    if (!R[k]) continue
    quals = ULANE[k]
    if ((NODE[k], "contract") in CLS) quals = join(quals, "contract", ", ")
    if (quals != "") quals = " (" quals ")"
    out = join(out, UD[j] quals, ", ")
    ids = join(ids, NODE[k], ",")
  }
  for (s = 1; s <= nso; s++) if (!(SO[s] in NODE_UNIT)) ids = join(ids, SO[s], ",")

  if (nsl) {
    if (ids != "") L[SL[1]] = SLIND "class " ids " startable"
    else DEL[SL[1]] = 1
    for (s = 2; s <= nsl; s++) DEL[SL[s]] = 1
  } else if (ids != "") INS = IND "class " ids " startable"

  text = out
  if (text == "" && !anyopen) text = allmerged ? "all units merged" : "no unit is open"
  else if (text == "") {
    nwhy = 0
    if (anyfenced) why[++nwhy] = "fenced"
    if (anyheld) why[++nwhy] = "held"
    if (anyowner) why[++nwhy] = "owner-run"
    if (waits != "") why[++nwhy] = "waits on " waits
    text = (nwhy == 1 && waits != "") ? "every open unit " : "every open unit is "
    text = text why[1]
    for (s = 2; s < nwhy; s++) text = text ", " why[s]
    if (nwhy == 2) text = text " or " why[2]
    if (2 < nwhy) text = text ", or " why[nwhy]
  }
  L[b0] = "- **Startable now:** " text "."
  for (i = b0 + 1; i <= bend; i++) DEL[i] = 1

  status = "unchanged"
  if (INS != "") status = "changed"
  for (i = 1; i <= n; i++) if (i in DEL || L[i] != ORIG[i]) status = "changed"
  print "decision\t" status
  if (status == "changed") print "operation\twrite-tracker"
  printf "text\t"
  for (i = 1; i <= n; i++) {
    ending = CR[i] ? "\\r" : ""
    if (i == f1 && INS != "") printf "%s%s\\n", encode(INS), ending
    if (i in DEL) continue
    if (i < n) ending = ending "\\n"
    printf "%s%s", encode(L[i]), ending
  }
  print ""
  if (ticked == "") ticked = "none"
  if (bordered == "") bordered = "none"
  if (left != "") left = "; left " left
  print "report\t" encode(status "; ticked " ticked "; double-bordered " bordered "; startable now " text left)
}

BEGIN {
  FS = "\t"
  required = split("repository tracker-state tracker-text issue-states dependency-records stack-rule stack-evidence", names, " ")
  for (i = 1; i <= required; i++) known[names[i]] = 1
  total = split("subgraph end direction class classDef style linkStyle click flowchart graph", words, " ")
  for (i = 1; i <= total; i++) KEYWORD[words[i]] = 1
  total = split("starts-after merges-after stacked-on exclusive-with", words, " ")
  for (i = 1; i <= total; i++) RELATION[words[i]] = 1
  OR = "\174"
  STACK_TARGET = "(((prs?" OR "pull requests?) )?([a-z0-9_.-]+/[a-z0-9_.-]+)?#[0-9]+" OR "[a-z0-9_.-]+/[a-z0-9_./-]+)"
  STACK_ENTRY = "^stacked-on:? " STACK_TARGET "((, ?(and )?" OR " and )" STACK_TARGET ")*"
  ID_END = "[] \t\n\";()<=\076\100[^{\174}~]"
  ARROW_START = "^-[-.\076]"
  ARROW_REST = "[-.=xo\076]"
  ARROW_HEAD = "[xo\076]"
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
    repo = fact["repository"]
    n = decode(fact["tracker-text"], L)
    invalid = !n || repo !~ /^[a-z0-9_.-]+\/[a-z0-9_.-]+$/ ||
      (fact["tracker-state"] != "open" && fact["tracker-state"] != "closed") ||
      (fact["stack-rule"] != "hold" && fact["stack-rule"] != "proven-base") || !read_rows()
  }
  if (invalid) {
    print "decision\tinvalid-facts"
    exit 3
  }
  if (fact["tracker-state"] == "closed") finish("closed")
  for (i = 1; i <= n; i++) {
    CR[i] = sub(/\r$/, "", L[i])
    ORIG[i] = L[i]
  }
  parse_tracker()
  rewrite()
}
