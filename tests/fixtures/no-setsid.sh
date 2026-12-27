#!/usr/bin/env bash
no_setsid_bin() {
  local d f skip=" setsid ${*:2} "
  mkdir -p "$1" || return 1
  for d in ${PATH//:/ }; do
    [ -d "$d" ] && [ "$d" != "$1" ] || continue
    for f in "$d"/*; do
      [ -x "$f" ] && [ -f "$f" ] && [[ "$skip" != *" ${f##*/} "* ]] && [ ! -e "$1/${f##*/}" ] && ln -s "$f" "$1/${f##*/}"
    done
  done
  return 0
}
