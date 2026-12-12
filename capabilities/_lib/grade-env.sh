#!/usr/bin/env bash

GRADE_SANDBOX_ARGS=(--hide /tmp)

grade_env() {
  local d="$1" v
  mkdir -p "$d/home" "$d/cargo_home" "$d/tmp" || return 1
  GRADE_ENV=("PATH=$PATH" "HOME=$d/home" "CARGO_HOME=$d/cargo_home" "TMPDIR=$d/tmp")
  [ ! -d "${RUSTUP_HOME:-$HOME/.rustup}" ] || GRADE_ENV+=("RUSTUP_HOME=${RUSTUP_HOME:-$HOME/.rustup}")
  for v in ${ARMATURE_PASS_ENV:-}; do
    if [[ "$v" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && [ -n "${!v-}" ]; then GRADE_ENV+=("$v=${!v}"); fi
  done
}
