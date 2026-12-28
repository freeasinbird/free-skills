# Applies the readiness filters to one PR's facts. The facts, the output
# lines, and the command are in export/guidance/readiness-facts.md.
function same(a, b) { return (a "") == (b "") }
function before(a, b) { return (a "") < (b "") }
function unread(id) { return same(fact[id], "unread") }
function is_boolean(v) { return same(v, "true") || same(v, "false") }
function is_hex(v, low, high) {
  return v ~ /^[0-9a-f]+$/ && low <= length(v) && length(v) <= high
}
function is_time(v) {
  return v ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/
}
function is_count(v) { return v ~ /^[0-9]+$/ && (same(v, "0") || v !~ /^0/) }
function well_escaped(v) {
  gsub(/\\[\\tnr]/, "", v)
  return !index(v, "\\")
}
function rows(id, out,    v) {
  v = fact[id]
  gsub(/\\n/, "\n", v)
  gsub(/\\t/, "\t", v)
  return split(v, out, "\n")
}
function show(v,    part, total, i, out) {
  total = split(v, part, "\001")
  out = part[1]
  for (i = 2; i <= total; i++) out = out "\\\\" part[i]
  return out
}
function add_evidence(at, sha, kind) {
  evidence++
  evidence_at[evidence] = at ""
  evidence_sha[evidence] = sha ""
  evidence_kind[evidence] = kind
  evidence_row[evidence] = at "\t" sha "\t" kind
}
function read_scalars() {
  if (!is_boolean(fact["draft"]) || !is_boolean(fact["cross-repository"])) invalid = 1
  if (fact["base-branch"] == "" || fact["default-branch"] == "") invalid = 1
  if (fact["approval-label"] == "" || fact["hand-back-label"] == "") invalid = 1
  if (fact["reviewer"] == "") invalid = 1
  if (!is_hex(fact["head"], 40, 40) || !is_time(fact["created-at"])) invalid = 1
  if (rank[fact["approver-permission"]] < 2) invalid = 1
  if (!unread("open-threads") && !is_count(fact["open-threads"])) invalid = 1
}
function read_lists(    row, total, i) {
  total = rows("labels", row)
  for (i = 1; i <= total; i++) {
    if (row[i] == "" || index(row[i], "\t")) invalid = 1
    has_label[row[i] ""] = 1
  }
  total = rows("own-pushes", row)
  for (i = 1; i <= total; i++) {
    if (!is_hex(row[i], 40, 40)) invalid = 1
    own_push[row[i] ""] = 1
  }
  if (unread("completed-reviews")) return
  total = rows("completed-reviews", row)
  for (i = 1; i <= total; i++) {
    if (!is_hex(row[i], 7, 40)) invalid = 1
    if (same(substr(fact["head"], 1, length(row[i])), row[i])) reviewed = 1
  }
}
function read_roles(    row, field, total, i) {
  total = rows("roles", row)
  for (i = 1; i <= total; i++) {
    if (split(row[i], field, "\t") != 2 || field[1] == "" || field[2] == "") invalid = 1
    if ((field[1] "") in role) invalid = 1
    role[field[1] ""] = field[2] ""
  }
}
function read_timeline(    row, field, total, i) {
  if (unread("timeline")) return
  total = rows("timeline", row)
  for (i = 1; i <= total; i++) {
    if (split(row[i], field, "\t") != 5 || !is_time(field[2]) || field[3] == "" || field[4] == "" || !(same(field[5], "-") || is_hex(field[5], 40, 40))) {
      invalid = 1
    } else if (same(field[1], "head_ref_force_pushed")) {
      add_evidence(field[2], field[5], "force-push")
    } else if (same(field[1], "labeled")) {
      if (same(field[3], fact["approval-label"]) && !before(field[2], approved_at)) {
        approved_at = field[2] ""
        approver = field[4] ""
      }
    } else if (!same(field[1], "unlabeled")) {
      invalid = 1
    }
  }
}
function read_runs(    row, field, total, i) {
  if (unread("ci-runs")) return
  total = rows("ci-runs", row)
  for (i = 1; i <= total; i++) {
    if (split(row[i], field, "\t") != 2 || !is_time(field[1]) || !is_hex(field[2], 40, 40)) invalid = 1
    else if (!before(field[1], fact["created-at"])) add_evidence(field[1], field[2], "ci-run")
  }
}
function print_approver() { if (approver != "") print "approver\t" show(approver) }
function exclude(filter, reason, detail) {
  print "decision\texcluded"
  print "filter\t" filter
  print "reason\t" reason
  print "detail\t" show(detail)
  print_approver()
  if (filter == 4) print "operation\thand-back"
  exit 0
}
function need(id) {
  print "decision\tundetermined"
  print "reason\tmissing-evidence"
  print "needs\t" id
  print_approver()
  exit 0
}
function judge_approved_head(    i, foreign, approved) {
  for (i = 1; i <= evidence; i++) {
    if (before(approved_at, evidence_at[i])) {
      if (same(evidence_kind[i], "force-push") && !(evidence_sha[i] in own_push))
        if (!foreign || before(evidence_row[i], evidence_row[foreign])) foreign = i
    } else if (!approved || before(evidence_row[approved], evidence_row[i])) {
      approved = i
    }
  }
  if (foreign)
    exclude(4, "foreign-force-push", "force-push to " evidence_sha[foreign] " at " evidence_at[foreign] ", after approval at " approved_at ", was not pushed by this run")
  if (!approved)
    exclude(4, "approved-head-unknown", "no CI run or force-push at or before approval at " approved_at ", so the approved head is unknown")
  if (!same(fact["head"], evidence_sha[approved]) && !(fact["head"] in own_push))
    exclude(4, "head-not-approved", "head " fact["head"] " is neither the approved head " evidence_sha[approved] " \050seen " evidence_at[approved] ", approval " approved_at ") nor a head this run pushed")
}
function judge(    label) {
  label = fact["approval-label"]
  if (same(fact["draft"], "true")) exclude(1, "draft", "draft")
  if (!same(fact["base-branch"], fact["default-branch"]))
    exclude(2, "not-default-base", "targets " fact["base-branch"] ", not " fact["default-branch"])
  if (!(label in has_label)) exclude(3, "no-approval-label", "no " label " label")
  if (fact["hand-back-label"] in has_label) exclude(3, "handed-back", "carries " fact["hand-back-label"])
  if (same(fact["cross-repository"], "true")) exclude(7, "fork-head", "head branch is in another repository")
  if (unread("timeline")) need("timeline")
  if (approved_at == "") exclude(3, "no-approval-event", "no labeled event for " label " in the timeline")
  if (!(approver in role)) need("roles")
  if (rank[role[approver]] < rank[fact["approver-permission"]])
    exclude(3, "approver-below-permission", label " was last added by " approver ", whose repository permission is " role[approver] ", below the recorded " fact["approver-permission"])
  if (unread("ci-runs")) need("ci-runs")
  judge_approved_head()
  if (unread("open-threads")) need("open-threads")
  if (!same(fact["open-threads"], "0"))
    exclude(5, "unresolved-threads", fact["open-threads"] " unresolved review thread\050s)")
  if (!same(fact["reviewer"], "none")) {
    if (unread("completed-reviews")) need("completed-reviews")
    if (!reviewed)
      exclude(6, "review-incomplete", fact["reviewer"] " has no completed round on head " substr(fact["head"], 1, 7))
  }
  print "decision\tready"
  print "approved-at\t" approved_at
  print_approver()
  print "operation\tland"
}
BEGIN {
  total = split("draft base-branch default-branch cross-repository labels approval-label hand-back-label head created-at approver-permission reviewer timeline roles ci-runs own-pushes open-threads completed-reviews", names, " ")
  for (i = 1; i <= total; i++) known[names[i] ""] = 1
  rank["admin"] = 4
  rank["maintain"] = 3
  rank["write"] = 2
  rank["triage"] = 1
  approved_at = ""
  approver = ""
}
{
  tab = index($0, "\t")
  id = substr($0, 1, tab - 1)
  value = substr($0, tab + 1)
  if (!tab || !(id in known) || (id in fact) || value ~ /[\001-\037\177]/ || !well_escaped(value)) {
    invalid = 1
    next
  }
  gsub(/\\\\/, "\001", value)
  fact[id] = value
}
END {
  for (i = 1; i <= total; i++) if (!(names[i] in fact)) invalid = 1
  if (!invalid) {
    read_scalars()
    read_lists()
    read_roles()
    read_timeline()
    read_runs()
  }
  if (invalid) {
    print "decision\tinvalid-facts"
    exit 3
  }
  judge()
}
