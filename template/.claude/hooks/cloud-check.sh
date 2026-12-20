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
  tmp=$(mktemp "$d/.tmp.XXXXXX") || return 1
  printf '%s\n' "$2" >"$tmp" && mv -f "$tmp" "$d/$sid" || { rm -f "$tmp"; return 1; }
}

[ "${BASH_SOURCE[0]}" = "$0" ] || return 0
exit 0
