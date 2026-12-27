forge_repo=$1
shift
for endpoint in "$@"; do
  case "$endpoint" in
    repos/*/git/matching-refs/land/*)
      ref="refs/${endpoint#*/git/matching-refs/}"
      set -o pipefail
      git -C "$forge_repo" for-each-ref --format='%(refname) %(objecttype) %(objectname)' "$ref" \
        | jq -Rn '[inputs | split(" ") | {ref:.[0], object:{type:.[1],sha:.[2]}}]' \
        | jq -r "${!#}"
      exit ;;
    repos/*/git/blobs/*)
      exec git -C "$forge_repo" cat-file blob "${endpoint##*/}" ;;
  esac
done
