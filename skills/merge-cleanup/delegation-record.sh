# shellcheck shell=bash
# delegation-record.sh: the shared, fail-closed reader for the two records in
# references/delegation.md: the repository's delegation record
# (refs/land/delegation on the base remote) and one PR's transfer record
# (refs/land/transfer/<role>/<pr> on the remote). Sourced, never run, by
# merge-cleanup, land-approved-prs, and fix-handed-back-prs. It writes nothing
# to the forge or the remote.
#
# The caller defines stop <guard> <detail> and lookup_failed <what> <detail>,
# each of which exits. A record this reader can't classify stops
# bad-delegation; a failed read is LOOKUP_FAILED delegation. Only a confirmed
# absence means both roles default to standalone.
#
# Exports:
#   read_delegation_record <owner/name> <forge API command and arguments>
#     Set DELEGATION_LANDING and DELEGATION_CLEANUP, their _TO names,
#     and DELEGATION_GENERATION (empty for an absent ref).
#   delegation_fields
#     Prints the four JSON fields callers add to a result.
#   delegation_summary
#     Prints one line for people, naming each delegate.
#   read_transfer_record <remote> <landing|cleanup> <pr> <live-head>
#     Judges that PR's transfer record against the delegation record already
#     read. Needs REPO, gh_read, and git_fetch, a git fetch wrapper that
#     leaves git's error text in the file GH_ERR names. Sets TRANSFER_STATE to
#     missing, stale, or current, TRANSFER_OID to the commit read, and
#     TRANSFER_DETAIL to the reason a record is stale. The caller still checks
#     that the PR of a cleanup record is merged.

DELEGATION_REF=refs/land/delegation
DELEGATION_FORMAT=1

delegation_defaults() {
  DELEGATION_LANDING=standalone DELEGATION_LANDING_TO=""
  DELEGATION_CLEANUP=standalone DELEGATION_CLEANUP_TO=""
  DELEGATION_GENERATION=""
}

delegation_oid() {
  case "$1" in ''|*[!0-9a-f]*) return 1 ;; esac
  [ "${#1}" -eq 40 ] || [ "${#1}" -eq 64 ]
}

read_forge_ref() {
  local repo="$1" ref="$2" entry filter
  shift 2
  filter='
    if type != "array" or any(.[]; (.ref | startswith("REF_NAME") | not)) then "invalid"
    else map(select(.ref == "REF_NAME")) |
      if length == 0 then "absent"
      elif length == 1 then .[0].object | "\(.type) \(.sha)"
      else "invalid" end
    end'
  entry=$("$@" "repos/$repo/git/matching-refs/${ref#refs/}" --jq "${filter//REF_NAME/$ref}" </dev/null) \
    || lookup_failed delegation "could not list $ref in $repo"
  RECORD_TYPE="" RECORD_OID=""
  [ "$entry" != absent ] || return 0
  RECORD_OID="${entry#* }"
  RECORD_TYPE="${entry%% *}"
  delegation_oid "$RECORD_OID" || lookup_failed delegation "could not resolve $ref in $repo"
  case "$RECORD_TYPE" in
    blob|commit|tree|tag) ;;
    *) lookup_failed delegation "could not identify $ref in $repo" ;;
  esac
}

read_delegation_record() {
  local repo="$1" tmp rc
  shift
  delegation_defaults
  read_forge_ref "$repo" "$DELEGATION_REF" "$@"
  [ -n "$RECORD_OID" ] || return 0
  [ "$RECORD_TYPE" = blob ] || stop bad-delegation "$DELEGATION_REF must point directly to a blob"
  tmp=$(mktemp) || lookup_failed tmp "mktemp failed"
  "$@" -H 'Accept: application/vnd.github.raw' "repos/$repo/git/blobs/$RECORD_OID" </dev/null > "$tmp" \
    && parse_delegation_lines "$tmp"
  rc=$?
  rm -f -- "$tmp"
  [ "$rc" -eq 0 ] || lookup_failed delegation "could not read $DELEGATION_REF at $RECORD_OID"
  [ -z "$DELEGATION_WHY" ] || stop bad-delegation "$DELEGATION_REF at $RECORD_OID $DELEGATION_WHY"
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
  [ -n "$DELEGATION_GENERATION" ] || printf 'no %s' "$DELEGATION_REF"
  printf '\n'
}

read_transfer_record() {
  local remote="$1" role="$2" pr="$3" head="$4" to=standalone
  local ref="refs/land/transfer/$2/$3" raw size kept
  TRANSFER_STATE=missing TRANSFER_OID="" TRANSFER_DETAIL=""
  [ "$role" = landing ] || to="$DELEGATION_CLEANUP_TO"
  read_forge_ref "$REPO" "$ref" gh_read api
  [ -n "$RECORD_OID" ] || return 0
  TRANSFER_OID="$RECORD_OID"
  [ "$RECORD_TYPE" = commit ] \
    || { TRANSFER_STATE=stale TRANSFER_DETAIL="$ref does not point at a commit"; return 0; }
  git_fetch -q --no-tags --no-prune --no-write-fetch-head --no-recurse-submodules --refmap= -- "$remote" "$TRANSFER_OID" \
    || lookup_failed delegation "could not fetch $ref at $TRANSFER_OID from $remote"
  TRANSFER_STATE=stale
  [ "$(git --no-replace-objects cat-file -t "$TRANSFER_OID" 2>/dev/null)" = commit ] \
    || { TRANSFER_DETAIL="$ref does not point at a commit"; return 0; }
  raw=$(git --no-replace-objects cat-file commit "$TRANSFER_OID" 2>/dev/null) \
    && size=$(git --no-replace-objects cat-file -s "$TRANSFER_OID" 2>/dev/null) \
    && kept=$(git --no-replace-objects cat-file commit "$TRANSFER_OID" 2>/dev/null | LC_ALL=C tr -d '\000' | wc -c) \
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
  [ -n "$DELEGATION_GENERATION" ] || { echo "has no $DELEGATION_REF generation to match"; return; }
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
