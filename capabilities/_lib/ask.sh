#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/spend.sh"

ASK_ANSWER=""
ASK_TTY=""
ASK_TRAPS=""
ASK_SIG=""
ASK_YES_RE='^([yY]|[yY][eE][sS])$'
ASK_NO_RE='^([nN]|[nN][oO])$'
ASK_YESNO_RE='^(yes|no)$'
ASK_DIR_RE='^[^-]'

ask_line() {
  printf '%s' "$1" >&2
  if ! read -r ASK_ANSWER; then
    ASK_ANSWER=""
    echo >&2
    return 1
  fi
}

ask_piped() { read -r ASK_ANSWER || [ -n "$ASK_ANSWER" ]; }

ask_confirm() { ask_line "$1 [y/N] " && [[ "$ASK_ANSWER" =~ $ASK_YES_RE ]]; }

ask_pick_ok() {
  local t words=() seen=()
  ASK_ANSWER=""
  read -ra words <<<"$2"
  [ "${#words[@]}" -gt 0 ] || return 1
  for t in "${words[@]}"; do
    [[ "$t" =~ ^[1-9][0-9]{0,3}$ ]] && [ "$t" -le "$1" ] || return 1
    seen[t]=1
  done
  ASK_ANSWER="${!seen[*]}"
}

ask_pick() {
  while ask_line "$2"; do
    if [ "$ASK_ANSWER" = q ]; then break; fi
    ask_pick_ok "$1" "$ASK_ANSWER" && return 0
    echo "Choose numbers from 1 to $1, or q to quit." >&2
  done
  ASK_ANSWER=""
  return 1
}

ask_tty_restore() {
  stty "$ASK_TTY"
  trap - INT TERM HUP
  eval "$ASK_TRAPS"
}

ask_secret() {
  local s rc=0
  ASK_TTY=""
  ASK_SIG=""
  if [ -t 0 ]; then
    ASK_TTY=$(stty -g) || return 1
    ASK_TRAPS=$(trap -p INT TERM HUP)
    for s in INT TERM HUP; do trap "ASK_SIG=$s; [ \"\${FUNCNAME[0]}\" != ask_line ] || return 1" "$s"; done
    stty -echo
  fi
  [ -n "$ASK_SIG" ] || ask_line "$1" || rc=1
  if [ -n "$ASK_TTY" ]; then
    ask_tty_restore
    echo >&2
  fi
  if [ -n "$ASK_SIG" ]; then
    ASK_ANSWER=""
    rc=1
    kill -s "$ASK_SIG" $$
  fi
  return "$rc"
}

ask_type_ok() {
  [[ "$2" != *[[:cntrl:]]* ]] || return 1
  case "$1" in
    usd) spend_num "$2" ;;
    yesno) [[ "$2" =~ $ASK_YESNO_RE ]] ;;
    dir) [[ "$2" =~ $ASK_DIR_RE ]] && [ -d "$2" ] ;;
    secret) [ -n "$2" ] ;;
    *) return 1 ;;
  esac
}

ask_hint() {
  case "$1" in
    usd) echo "Enter an amount such as 12.50." ;;
    yesno) echo "Enter yes or no." ;;
    dir) echo "Enter an existing folder whose name does not start with a dash." ;;
    secret) echo "Enter a value." ;;
  esac
}

ask_normalise() {
  [ "$1" = yesno ] || return 0
  if [[ "$ASK_ANSWER" =~ $ASK_YES_RE ]]; then ASK_ANSWER=yes; fi
  if [[ "$ASK_ANSWER" =~ $ASK_NO_RE ]]; then ASK_ANSWER=no; fi
}

ask_value() {
  local type="$1" prompt="$2" def="${3:-}" optional="${4:-}" read_with=ask_line
  [ -n "$(ask_hint "$type")" ] || { ASK_ANSWER=""; return 1; }
  if [ "$type" = secret ]; then read_with=ask_secret def=""; fi
  ask_type_ok "$type" "$def" || def=""
  [ -z "$def" ] || prompt="$prompt [$def]"
  while "$read_with" "$prompt: "; do
    [ -n "$ASK_ANSWER" ] || ASK_ANSWER="$def"
    ask_normalise "$type"
    [ -n "$ASK_ANSWER" ] || [ "$optional" != true ] || return 0
    ask_type_ok "$type" "$ASK_ANSWER" && return 0
    ask_hint "$type" >&2
  done
  return 1
}
