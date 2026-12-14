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

private_dir_ok() {
  local mode uid
  read -r mode _ uid _ < <(ls -ldn -- "$1" 2>/dev/null) || return 1
  case "$mode" in drwx------|drwx------.) [ "$uid" = "$(id -u)" ] ;; *) return 1 ;; esac
}

grade_root_make() {
  local root; root="$(dirname -- "$1")/.armature-grade"
  (umask 077; mkdir -p "$root") && private_dir_ok "$root" && [ -w "$root" ] && [ -x "$root" ] || return 1
  GRADE_ROOT="$root"
}

grade_workdir() {
  grade_root_make "$1" && GRADE_WORKDIR=$(mktemp -d "$GRADE_ROOT/grade.XXXXXX")
}

grade_hide_around() {
  local root="$1" keep="$2"
  [ -d "$root" ] || return 0
  GRADE_HIDES+=(--hide "$root")
  case "$keep/" in "$root"/*) GRADE_HIDES+=(--allow-read "$keep") ;; esac
}
