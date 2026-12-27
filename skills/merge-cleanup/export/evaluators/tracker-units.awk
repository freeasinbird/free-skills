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

function list_units(   i, s0, u0, u1, ref, k) {
  for (i = 1; i <= n; i++) {
    if (L[i] !~ /^## /) continue
    if (u0 && !u1) u1 = i
    if (!s0 && L[i] ~ /^## Status[ \t]*$/) s0 = i
    else if (!u0 && L[i] ~ /^## Units[ \t]*$/) u0 = i
  }
  if (!s0 || !u0) finish("stop", "not on the shared tracker format: no ## Status or ## Units section")
  if (!u1) u1 = n + 1
  for (i = u0 + 1; i < u1; i++) {
    if (L[i] !~ /^[ \t]*[-*+][ \t]+\[[ xX]\]/) continue
    if (L[i] !~ /^- \[[ xX]\] ([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)?#[0-9]+[ \t]*$/)
      finish("stop", "not on the shared tracker format: unit line is not `- [ ] #N`: " L[i])
    ref = substr(L[i], 7)
    sub(/[ \t]+$/, "", ref)
    k = full_key(ref, fact["repository"])
    if (k in listed) finish("ambiguous", "unit " ref " is listed twice under Units")
    listed[k] = 1
    UK[++nu] = k
    UD[nu] = ref
  }
  if (!nu) finish("stop", "not on the shared tracker format: no unit lines under ## Units")
}

BEGIN {
  FS = "\t"
  required = split("repository tracker-state tracker-text", names, " ")
  for (i = 1; i <= required; i++) known[names[i]] = 1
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
    n = decode(fact["tracker-text"], L)
    invalid = !n || fact["repository"] !~ /^[a-z0-9_.-]+\/[a-z0-9_.-]+$/ ||
      (fact["tracker-state"] != "open" && fact["tracker-state"] != "closed")
  }
  if (invalid) {
    print "decision\tinvalid-facts"
    exit 3
  }
  if (fact["tracker-state"] == "closed") finish("closed")
  for (i = 1; i <= n; i++) sub(/\r$/, "", L[i])
  list_units()
  print "decision\tlisted"
  print "operation\tread-issue"
  for (i = 1; i <= nu; i++) print "unit\t" UK[i] "\\t" UD[i]
}
