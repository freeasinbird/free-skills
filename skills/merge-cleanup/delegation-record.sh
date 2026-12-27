# shellcheck shell=bash
# delegation-record.sh: the shared, fail-closed reader for the two records in
# references/delegation.md: the repository's delegation record
# (.landing-delegation at the root) and one PR's transfer record
# (refs/land/transfer/<role>/<pr> on the remote). Sourced, never run, by
# merge-cleanup, land-approved-prs, and fix-handed-back-prs. It writes nothing
# to the forge or the remote.
#
# The caller defines stop <guard> <detail> and lookup_failed <what> <detail>,
# each of which exits. A record this reader can't classify stops
# bad-delegation; a failed read is LOOKUP_FAILED delegation. Only a tree that
# was read and holds no such file means the roles are standalone.
#
# Exports:
#   DELEGATION_FILE    The record's path at the repository root.
#   DELEGATION_FORMAT  The one format this reader knows, 1. Callers publish it
#                      as "delegation_format".
#   read_delegation_record <commit> <where>
#     Reads the record from a local commit. <where> names it in details.
#     Sets DELEGATION_LANDING and DELEGATION_CLEANUP to standalone or
#     delegated, DELEGATION_LANDING_TO and DELEGATION_CLEANUP_TO to the
#     delegate's name or empty, and DELEGATION_GENERATION to the number, or
#     empty when the file is absent.
#   delegation_entry <ls-tree-entry> <where>
#     Sets the absent defaults and returns 1 for an empty entry; returns 0 for
#     a regular file; stops for anything else.
#   parse_delegation_record <file> <where>
#     Sets the same variables from the record's bytes in a local file, for a
#     caller that read them through the forge's API.
#   delegation_fields
#     Prints the four JSON fields callers add to a result.
#   delegation_summary
#     Prints one line for people, naming each delegate.
#   read_transfer_record <remote> <landing|cleanup> <pr> <live-head>
#     Judges that PR's transfer record against the delegation record already
#     read. Also needs the caller's git_fetch, a git fetch wrapper that
#     leaves git's error text in the file GH_ERR names. Sets TRANSFER_STATE to
#     missing, stale, or current, TRANSFER_OID to the commit read, and
#     TRANSFER_DETAIL to the reason a record is stale. The caller still checks
#     that the PR of a cleanup record is merged.

DELEGATION_FILE=.landing-delegation
DELEGATION_FORMAT=1

delegation_entry() {
  DELEGATION_LANDING=standalone DELEGATION_LANDING_TO=""
  DELEGATION_CLEANUP=standalone DELEGATION_CLEANUP_TO=""
  DELEGATION_GENERATION=""
  [ -n "$1" ] || return 1
  case "$1" in
    *$'\n'*) ;;
    "100644 blob "*$'\t'"$DELEGATION_FILE" | "100755 blob "*$'\t'"$DELEGATION_FILE") return 0 ;;
  esac
  stop bad-delegation "$DELEGATION_FILE at $2 is not a regular file"
}

read_delegation_record() {
  local entry blob tmp rc
  entry=$(git ls-tree --full-tree "$1" -- "$DELEGATION_FILE" 2>/dev/null) \
    || lookup_failed delegation "could not list $DELEGATION_FILE at $2"
  delegation_entry "$entry" "$2" || return 0
  blob="${entry#* blob }"
  blob="${blob%%$'\t'*}"
  tmp=$(mktemp) || lookup_failed tmp "mktemp failed"
  git cat-file blob "$blob" > "$tmp" 2>/dev/null \
    || { rm -f -- "$tmp"; lookup_failed delegation "could not read $DELEGATION_FILE at $2"; }
  parse_delegation_lines "$tmp"
  rc=$?
  rm -f -- "$tmp"
  delegation_verdict "$rc" "$2"
}

parse_delegation_record() {
  parse_delegation_lines "$1"
  delegation_verdict "$?" "$2"
}

delegation_verdict() {
  [ "$1" -eq 0 ] || lookup_failed delegation "could not read $DELEGATION_FILE at $2"
  [ -z "$DELEGATION_WHY" ] || stop bad-delegation "$DELEGATION_FILE at $2 $DELEGATION_WHY"
}

parse_delegation_lines() {
  local LC_ALL=C line n=0 key value role name seen=" " size kept
  DELEGATION_WHY=""
  size=$(wc -c < "$1") && kept=$(LC_ALL=C tr -d '\000' < "$1" | wc -c) || return 1
  [ "$size" -eq "$kept" ] || { DELEGATION_WHY="holds a NUL byte"; return 0; }
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    case "$line" in
      *$'\r'*) DELEGATION_WHY="line $n holds a carriage return; save it with LF line endings"; return 0 ;;
      [[:space:]]* | *[[:space:]]) DELEGATION_WHY="line $n has a leading or trailing space"; return 0 ;;
      '' | '#'*) continue ;;
    esac
    key="${line%% *}" value="${line#* }"
    [ "$key" != "$line" ] || value=""
    case "$key" in
      format | generation | landing | cleanup) ;;
      *) DELEGATION_WHY="line $n has an unknown key; the keys are format, generation, landing, and cleanup"; return 0 ;;
    esac
    case "$seen" in *" $key "*) DELEGATION_WHY="line $n repeats $key"; return 0 ;; esac
    seen+="$key "
    case "$key" in
      format)
        [ "$value" = "$DELEGATION_FORMAT" ] \
          || { DELEGATION_WHY="line $n names a format other than $DELEGATION_FORMAT; update the skills, or fix the line"; return 0; } ;;
      generation)
        case "$value" in
          '' | 0* | *[!0-9]*) DELEGATION_WHY="line $n: generation must be a positive whole number"; return 0 ;;
        esac
        [ "${#value}" -le 15 ] || { DELEGATION_WHY="line $n: generation has more than 15 digits"; return 0; }
        DELEGATION_GENERATION="$value" ;;
      *)
        role="$value" name=""
        case "$value" in
          standalone) ;;
          "delegated "*)
            role=delegated name="${value#delegated }"
            case "$name" in
              '' | *[!a-z0-9-]*) DELEGATION_WHY="line $n: a delegate's name uses lowercase letters, digits, and hyphens"; return 0 ;;
            esac ;;
          *) DELEGATION_WHY="line $n: $key must be 'standalone' or 'delegated <name>'"; return 0 ;;
        esac
        if [ "$key" = landing ]; then DELEGATION_LANDING="$role" DELEGATION_LANDING_TO="$name"
        else DELEGATION_CLEANUP="$role" DELEGATION_CLEANUP_TO="$name"; fi ;;
    esac
  done < "$1"
  for key in format generation landing cleanup; do
    case "$seen" in *" $key "*) ;; *) DELEGATION_WHY="has no $key line"; return 0 ;; esac
  done
}

delegation_fields() {
  printf '"delegation_format":%s,"generation":%s,"landing":"%s","cleanup":"%s"' \
    "$DELEGATION_FORMAT" "${DELEGATION_GENERATION:-null}" "$DELEGATION_LANDING" "$DELEGATION_CLEANUP"
}

delegation_summary() {
  printf 'delegation: landing %s%s, cleanup %s%s, %s' \
    "$DELEGATION_LANDING" "${DELEGATION_LANDING_TO:+ to $DELEGATION_LANDING_TO}" \
    "$DELEGATION_CLEANUP" "${DELEGATION_CLEANUP_TO:+ to $DELEGATION_CLEANUP_TO}" \
    "${DELEGATION_GENERATION:+generation $DELEGATION_GENERATION}"
  [ -n "$DELEGATION_GENERATION" ] || printf 'no %s' "$DELEGATION_FILE"
  printf '\n'
}

read_transfer_record() {
  local remote="$1" role="$2" pr="$3" head="$4" to=standalone
  local ref="refs/land/transfer/$2/$3" seen="refs/land/seen-transfer/$2/$3" out raw size kept
  TRANSFER_STATE=missing TRANSFER_OID="" TRANSFER_DETAIL=""
  [ "$role" = landing ] || to="$DELEGATION_CLEANUP_TO"
  out=$(git ls-remote -- "$remote" "$ref" 2>/dev/null) \
    || lookup_failed delegation "could not read $ref from $remote"
  [ -n "$(printf '%s\n' "$out" | awk -F'\t' -v r="$ref" '$2 == r { print $1 }')" ] || return 0
  if ! git_fetch -q --no-tags -- "$remote" "+$ref:$seen"; then
    if grep -q "couldn't find remote ref" "$GH_ERR"; then
      : > "$GH_ERR"
      return 0
    fi
    lookup_failed delegation "could not fetch $ref from $remote"
  fi
  TRANSFER_OID=$(git rev-parse --verify --quiet "$seen") || TRANSFER_OID=""
  git update-ref -d "$seen" 2>/dev/null
  [ -n "$TRANSFER_OID" ] \
    || lookup_failed delegation "$ref moved while it was read; run this again"
  TRANSFER_STATE=stale
  [ "$(git cat-file -t "$TRANSFER_OID" 2>/dev/null)" = commit ] \
    || { TRANSFER_DETAIL="$ref does not point at a commit"; return 0; }
  raw=$(git cat-file commit "$TRANSFER_OID" 2>/dev/null) \
    && size=$(git cat-file -s "$TRANSFER_OID" 2>/dev/null) \
    && kept=$(git cat-file commit "$TRANSFER_OID" 2>/dev/null | LC_ALL=C tr -d '\000' | wc -c) \
    || lookup_failed delegation "could not read the commit at $ref"
  [ "$size" -eq "$kept" ] || { TRANSFER_DETAIL="$ref holds a NUL byte"; return 0; }
  [ "${raw%%$'\n'*}" = "tree $(git hash-object -t tree /dev/null)" ] \
    || { TRANSFER_DETAIL="$ref points at a commit whose tree isn't empty"; return 0; }
  TRANSFER_DETAIL=$(transfer_mismatch "$raw" "$role" "$pr" "$head" "$to")
  [ -z "$TRANSFER_DETAIL" ] || { TRANSFER_DETAIL="$ref $TRANSFER_DETAIL"; return 0; }
  TRANSFER_STATE=current
}

transfer_mismatch() {
  local LC_ALL=C raw="$1" role="$2" pr="$3" head="$4" to="$5"
  local message line key value want seen=" "
  [ -n "$DELEGATION_GENERATION" ] || { echo "has no $DELEGATION_FILE generation to match"; return; }
  [ -n "$to" ] || { echo "names a role that is standalone"; return; }
  case "$raw" in *$'\n\n'*) message="${raw#*$'\n\n'}" ;; *) message="" ;; esac
  case "$message" in $'land transfer\n\n'*) ;; *) echo "is not a land transfer record"; return ;; esac
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    case "$line" in *': '*) ;; *) echo "holds a line this reader doesn't know"; return ;; esac
    key="${line%%: *}" value="${line#*: }"
    case "$key" in
      format) want="$DELEGATION_FORMAT" ;;
      role) want="$role" ;;
      pr) want="$pr" ;;
      head) want="$head" ;;
      generation) want="$DELEGATION_GENERATION" ;;
      to) want="$to" ;;
      *) echo "holds a line this reader doesn't know"; return ;;
    esac
    case "$seen" in *" $key "*) echo "repeats $key"; return ;; esac
    seen+="$key "
    [ "$value" = "$want" ] || { echo "names another $key; it must be $want"; return; }
  done <<< "${message#land transfer}"
  for key in format role pr head generation to; do
    case "$seen" in *" $key "*) ;; *) echo "has no $key line"; return ;; esac
  done
}
