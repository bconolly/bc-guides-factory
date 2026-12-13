#!/usr/bin/env bash

pass_env_reserved() {
  case "$1" in
    PATH|HOME|TMPDIR|CARGO_HOME|RUSTUP_HOME|RUSTUP_TOOLCHAIN|BASH_ENV|ENV|LD_*|DYLD_*|RUSTC_WRAPPER|RUSTFLAGS|CARGO_TARGET_DIR|CARGO_BUILD_*|PYTHONPATH|NODE_OPTIONS|SHELLOPTS|BASHOPTS|PS4|*_[Pp][Rr][Oo][Xx][Yy]) return 0 ;;
  esac
  return 1
}

pass_env_collect() {
  local v
  PASS_ENV_PAIRS=()
  for v in ${ARMATURE_PASS_ENV:-}; do
    [[ "$v" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    if [ "${1:-}" = refuse ] && pass_env_reserved "$v"; then
      echo "ARMATURE_PASS_ENV names a reserved variable: $v" >&2
      return 1
    fi
    [[ "$(declare -p "$v" 2>/dev/null)" =~ ^declare\ -[A-Za-z]*x ]] && [ -n "${!v-}" ] && PASS_ENV_PAIRS+=("$v=${!v}")
  done
  return 0
}
