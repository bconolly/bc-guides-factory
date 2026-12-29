#!/usr/bin/env bash

TRIES_CAP=3
CHECK_SECS=120

next_tries() {
  local prev="${1-}" result="${2-}" cap="${3-}" n
  [[ "$cap" =~ ^[0-9]{1,6}$ ]] || cap=$TRIES_CAP
  cap=$((10#$cap))
  if [ "$result" = pass ]; then echo "0 pass"; return 0; fi
  if [[ "$prev" =~ ^[0-9]{1,9}$ ]]; then n=$((10#$prev)); elif [[ "$prev" =~ ^[0-9]+$ ]]; then n=$cap; else n=0; fi
  if [ "$n" -gt "$cap" ]; then n=$cap; fi
  n=$((n + 1))
  if [ "$n" -le "$cap" ]; then echo "$n retry"; else echo "$n gave-up"; fi
}

clean_sid() {
  local s
  s=$(printf '%s' "${1-}" | LC_ALL=C tr -cd 'A-Za-z0-9._-' | head -c 64)
  case "$s" in ''|*[!.]*) ;; *) return 1 ;; esac
  [ -n "$s" ] || return 1
  printf '%s' "$s"
}

tries_dir() {
  local d="${TMPDIR:-/tmp}/armature-cloud-check-$(id -u)"
  [ -L "$d" ] && return 1
  [ -e "$d" ] || (umask 077; mkdir -m 700 "$d" 2>/dev/null) || [ -d "$d" ] || return 1
  [ -d "$d" ] && [ ! -L "$d" ] || return 1
  [ -n "$(find "$d" -maxdepth 0 -user "$(id -u)" -perm 700 2>/dev/null)" ] || return 1
  printf '%s' "$d"
}

tries_read() {
  local sid d v=""
  sid=$(clean_sid "${1-}") && d=$(tries_dir) || { echo 0; return 0; }
  if [ -f "$d/$sid" ] && [ ! -L "$d/$sid" ]; then v=$(head -c 12 "$d/$sid" 2>/dev/null | tr -d '\n'); fi
  [[ "$v" =~ ^[0-9]{1,9}$ ]] && echo "$((10#$v))" || echo 0
}

tries_write() {
  local sid d tmp
  sid=$(clean_sid "${1-}") && d=$(tries_dir) || return 1
  [[ "${2-}" =~ ^[0-9]{1,9}$ ]] || return 1
  [ -d "$d/$sid" ] && return 1
  tmp=$(mktemp "$d/.tmp.XXXXXX") || return 1
  printf '%s\n' "$2" >"$tmp" && mv -f "$tmp" "$d/$sid" || { rm -f "$tmp"; return 1; }
}

note() { printf '{"systemMessage":"%s"}\n' "$1"; }

find_base() {
  local ref
  for ref in origin/HEAD origin/main origin/master; do
    git -C "$1" merge-base HEAD "$ref" 2>/dev/null && return 0
  done
  return 1
}

filter_lines() { LC_ALL=C tr -cd 'A-Za-z0-9 ._:,/=\n-' | cut -c1-200; }

copy_scripts() {
  local f
  for f in check.sh check-patterns.sh; do
    git -C "$1" cat-file blob "$2:./$4/$f" >"$3/$f" 2>/dev/null || return 1
  done
}

only_calls_template() {
  local calls=$'set -euo pipefail\nexec bash "$(dirname "$0")/../../template/.github/scripts/check.sh" "$@"'
  [ "$(grep -vE '^[[:space:]]*(#|$)' "$1")" = "$calls" ]
}

copy_base_scripts() {
  copy_scripts "$1" "$2" "$3" .github/scripts || return 1
  only_calls_template "$3/check.sh" || return 0
  copy_scripts "$1" "$2" "$3" template/.github/scripts && ! only_calls_template "$3/check.sh"
}

fail_names() {
  sed -n 's/^FAIL \([^:]*\):.*/\1/p' <<<"$1" | LC_ALL=C tr -cd 'A-Za-z0-9._\n-' | paste -sd, - | sed 's/,/, /g'
}

cloud_check_main() {
  [ "${CLAUDE_CODE_REMOTE-}" = true ] || return 0
  export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null
  local proj="${CLAUDE_PROJECT_DIR:-$PWD}" sid base out rc verdict n lines why
  local cannot="check.sh was not run: it could not run here"
  sid=$(jq -r '.session_id // empty' 2>/dev/null)
  base=$(find_base "$proj") || { note "check.sh was not run: no base branch found"; return 0; }
  COPY_DIR=$(mktemp -d) || { note "$cannot"; return 0; }
  trap 'rm -rf "$COPY_DIR"' EXIT
  copy_base_scripts "$proj" "$base" "$COPY_DIR" || { note "check.sh was not run: .github/scripts/check.sh is missing"; return 0; }
  out=$(timeout "$CHECK_SECS" bash "$COPY_DIR/check.sh" --project "$proj" --base "$base" --head HEAD 2>&1); rc=$?
  if [ "$rc" = 0 ]; then tries_write "$sid" 0; return 0; fi
  [ "$rc" = 1 ] || { note "$cannot"; return 0; }
  lines=$(grep '^FAIL ' <<<"$out" | filter_lines)
  read -r n verdict < <(next_tries "$(tries_read "$sid")" fail "$TRIES_CAP")
  why="after $TRIES_CAP tries"
  if ! tries_write "$sid" "$n" 2>/dev/null; then
    why="and the retry count could not be saved"
  elif [ "$verdict" = retry ]; then
    printf '%s\n' "$lines" >&2
    return 2
  fi
  note "check.sh is still failing $why: $(fail_names "$lines")"
}

[ "${BASH_SOURCE[0]}" = "$0" ] || return 0
cloud_check_main
[ $? = 2 ] && exit 2
exit 0
