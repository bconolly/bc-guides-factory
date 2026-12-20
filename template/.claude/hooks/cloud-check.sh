#!/usr/bin/env bash

TRIES_CAP=3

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

fail_names() {
  sed -n 's/^FAIL \([^:]*\):.*/\1/p' <<<"$1" | LC_ALL=C tr -cd 'A-Za-z0-9._\n-' | paste -sd, - | sed 's/,/, /g'
}

cloud_check_main() {
  [ "${CLAUDE_CODE_REMOTE-}" = true ] || return 0
  local proj="${CLAUDE_PROJECT_DIR:-$PWD}" checker sid base out rc prev verdict n lines
  checker="$proj/.github/scripts/check.sh"
  sid=$(jq -r '.session_id // empty' 2>/dev/null)
  [ -f "$checker" ] || { note "check.sh was not run: .github/scripts/check.sh is missing"; return 0; }
  base=$(find_base "$proj") || { note "check.sh was not run: no base branch found"; return 0; }
  out=$(bash "$checker" --project "$proj" --base "$base" --head HEAD 2>&1); rc=$?
  if [ "$rc" = 0 ]; then tries_write "$sid" 0; return 0; fi
  [ "$rc" = 1 ] || { note "check.sh was not run: it could not run here"; return 0; }
  lines=$(grep '^FAIL ' <<<"$out" | LC_ALL=C tr -cd 'A-Za-z0-9 ._:,/=\n-' | cut -c1-200)
  read -r n verdict < <(next_tries "$(tries_read "$sid")" fail "$TRIES_CAP")
  if [ "$verdict" = retry ] && tries_write "$sid" "$n"; then
    printf '%s\n' "$lines" >&2
    return 2
  fi
  tries_write "$sid" "$n" 2>/dev/null
  note "check.sh is still failing after $TRIES_CAP tries: $(fail_names "$lines")"
}

[ "${BASH_SOURCE[0]}" = "$0" ] || return 0
cloud_check_main
exit $?
