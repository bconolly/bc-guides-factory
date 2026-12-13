#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/pass-env.sh"

GRADE_SANDBOX_ARGS=(--hide /tmp)

grade_env() {
  local d="$1"
  pass_env_collect refuse || return 1
  mkdir -p "$d/home" "$d/cargo_home" "$d/tmp" || return 1
  GRADE_ENV=("PATH=$PATH" "HOME=$d/home" "CARGO_HOME=$d/cargo_home" "TMPDIR=$d/tmp")
  [ ! -d "${RUSTUP_HOME:-$HOME/.rustup}" ] || GRADE_ENV+=("RUSTUP_HOME=${RUSTUP_HOME:-$HOME/.rustup}")
  GRADE_ENV+=(${PASS_ENV_PAIRS[@]+"${PASS_ENV_PAIRS[@]}"})
}

grade_workdir() {
  local root; root="$(dirname -- "$1")/.armature-grade"
  (umask 077; mkdir -p "$root") && GRADE_WORKDIR=$(mktemp -d "$root/grade.XXXXXX")
}

grade_hide_around() {
  local root="$1" keep="$2" e
  [ -d "$root" ] || return 0
  case "$keep/" in "$root"/*) ;; *) GRADE_HIDES+=(--hide "$root"); return 0 ;; esac
  for e in "$root"/* "$root"/.[!.]* "$root"/..?*; do
    [ -e "$e" ] || [ -L "$e" ] || continue
    [ "$e" != "$keep" ] || continue
    case "$keep/" in "$e"/*) grade_hide_around "$e" "$keep" ;; *) GRADE_HIDES+=(--hide "$e") ;; esac
  done
}
