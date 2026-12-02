#!/usr/bin/env bash
# find-guide.sh: resolve the user's machine-state command on PATH to its
# checkout's docs/placing-work.md guide.
#
# Reads one bare command name from PLACE_WORK_CMD (when set and non-empty),
# or else from ${XDG_CONFIG_HOME:-$HOME/.config}/place-work/command.
# Prints the resolved absolute path of <checkout>/docs/placing-work.md on
# stdout (exit 0). Fails closed (exit 1) with one diagnostic line on stderr.
# Exits 2 on unexpected CLI arguments.
set -u

unset CDPATH

if [ "$#" -ne 0 ]; then
  echo "place-work: usage: find-guide.sh takes no arguments" >&2
  exit 2
fi

is_valid_cmd() {
  local name=$1
  local LC_ALL=C
  local re='^[A-Za-z0-9_][A-Za-z0-9._-]*$'
  case "$name" in
    *$'\n'* | *$'\r'*) return 1 ;;
  esac
  [[ "$name" =~ $re ]]
}

read_config_cmd() {
  local cfg=$1
  local line found="" count=0
  local blank_re='^[[:space:]]*$'
  local comment_re='^[[:space:]]*#'

  if [ ! -f "$cfg" ] || [ ! -r "$cfg" ]; then
    echo "place-work: not-configured: PLACE_WORK_CMD is unset and $cfg is not a readable file" >&2
    return 1
  fi

  while IFS= read -r line || [ -n "$line" ]; do
    if [[ "$line" =~ $blank_re ]] || [[ "$line" =~ $comment_re ]]; then
      continue
    fi
    count=$((count + 1))
    if [ "$count" -gt 1 ]; then
      echo "place-work: invalid-command: multiple entries in $cfg" >&2
      return 1
    fi
    found=$line
  done < "$cfg"

  if [ "$count" -eq 0 ]; then
    echo "place-work: not-configured: no command name in $cfg" >&2
    return 1
  fi

  printf '%s' "$found"
}

resolve_file() {
  local target=$1 hops=0 dir base link
  while :; do
    dir=$(dirname -- "$target") || return 1
    base=$(basename -- "$target") || return 1
    dir=$(cd -P -- "$dir" 2>/dev/null && env pwd -P) || return 1
    if [ "$dir" = "/" ]; then
      target="/$base"
    else
      target="$dir/$base"
    fi
    if [ -L "$target" ]; then
      hops=$((hops + 1))
      [ "$hops" -le 40 ] || return 1
      link=$(readlink -- "$target") || return 1
      case "$link" in
        /*) target=$link ;;
        *)
          if [ "$dir" = "/" ]; then
            target="/$link"
          else
            target="$dir/$link"
          fi
          ;;
      esac
    else
      printf '%s\n' "$target"
      return 0
    fi
  done
}

cmd=""
if [ -n "${PLACE_WORK_CMD:-}" ]; then
  cmd=$PLACE_WORK_CMD
else
  case "${XDG_CONFIG_HOME:-}" in
    /*)
      cfg="$XDG_CONFIG_HOME/place-work/command"
      ;;
    *)
      case "${HOME:-}" in
        /*)
          cfg="$HOME/.config/place-work/command"
          ;;
        *)
          echo "place-work: not-configured: PLACE_WORK_CMD is unset and neither XDG_CONFIG_HOME nor HOME is an absolute path" >&2
          exit 1
          ;;
      esac
      ;;
  esac
  cmd=$(read_config_cmd "$cfg") || exit 1
fi

if ! is_valid_cmd "$cmd"; then
  echo "place-work: invalid-command: command name must match ^[A-Za-z0-9_][A-Za-z0-9._-]*$" >&2
  exit 1
fi

found=$(type -P -- "$cmd" 2>/dev/null || true)
if [ -z "$found" ]; then
  echo "place-work: not-found: $cmd is not on PATH" >&2
  exit 1
fi

case "$found" in
  /*) ;;
  *)
    echo "place-work: not-found: $cmd resolved through a relative PATH entry" >&2
    exit 1
    ;;
esac

real=$(resolve_file "$found") || {
  echo "place-work: not-found: could not resolve $found" >&2
  exit 1
}

if [ ! -f "$real" ] || [ -L "$real" ]; then
  echo "place-work: not-found: resolved target $real is not a regular file" >&2
  exit 1
fi

parent_dir=$(dirname -- "$real")
parent_name=$(basename -- "$parent_dir")
if [ "$parent_name" != "bin" ]; then
  echo "place-work: not-in-bin: resolved target $real is not directly under bin/" >&2
  exit 1
fi

checkout=$(dirname -- "$parent_dir")
if [ "$checkout" = "/" ]; then
  guide="/docs/placing-work.md"
else
  guide="$checkout/docs/placing-work.md"
fi

if [ ! -f "$guide" ] || [ ! -r "$guide" ]; then
  echo "place-work: missing-guide: $guide is not a readable regular file" >&2
  exit 1
fi

printf '%s\n' "$guide"
