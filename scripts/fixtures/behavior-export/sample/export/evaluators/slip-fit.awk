BEGIN {
  FS = "\t"
}
NF != 2 || ($1 != "boat-length" && $1 != "slip-length") || ($1 in fact) {
  invalid = 1
  next
}
$2 !~ /^[1-9][0-9]*$/ || 4 < length($2) {
  invalid = 1
  next
}
{
  fact[$1] = $2 + 0
}
END {
  if (invalid || !("boat-length" in fact) || !("slip-length" in fact)) {
    print "decision\tinvalid-facts"
    exit 3
  }
  if (fact["boat-length"] <= fact["slip-length"]) {
    print "decision\tfits"
    print "operation\tassign-slip"
    exit 0
  }
  print "decision\ttoo-long"
  print "operation\toffer-mooring"
  print "reason\tThe boat is longer than the slip."
}
