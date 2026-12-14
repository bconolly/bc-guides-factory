#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/pass-env.sh"

claude_env() {
  local project="$1" v tcname
  CLAUDE_ENV=()
  CLAUDE_ENV+=("GIT_CONFIG_COUNT=2" "GIT_CONFIG_KEY_0=gc.auto" "GIT_CONFIG_VALUE_0=0" "GIT_CONFIG_KEY_1=maintenance.auto" "GIT_CONFIG_VALUE_1=false")
  for v in PATH HOME USER LOGNAME SHELL LANG TERM TMPDIR CARGO_HOME RUSTUP_HOME XDG_CONFIG_HOME XDG_DATA_HOME; do
    [ -z "${!v-}" ] || CLAUDE_ENV+=("$v=${!v}")
  done
  while IFS= read -r v; do CLAUDE_ENV+=("$v=${!v}"); done < <(compgen -e | grep -E '^(ANTHROPIC_|CLAUDE_CODE_|LC_)')
  pass_env_collect
  CLAUDE_ENV+=(${PASS_ENV_PAIRS[@]+"${PASS_ENV_PAIRS[@]}"})
  if command -v rustup >/dev/null 2>&1; then
    tcname=$(cd "$project" && rustup show active-toolchain 2>/dev/null | awk 'NR==1{print $1}')
    [ -n "$tcname" ] || return 1
    CLAUDE_ENV+=("RUSTUP_TOOLCHAIN=$tcname")
  fi
}

claude_result_fields() {
  local out
  out=$(jq -r '[.total_cost_usd // "unknown", .num_turns // "unknown", .subtype // "n/a", .is_error // false] | map(tostring | gsub("\n"; " ")) | .[]' "$1" 2>/dev/null) || out=$'unknown\nunknown\nn/a\ntrue'
  { IFS= read -r CR_COST; IFS= read -r CR_TURNS; IFS= read -r CR_SUBTYPE; IFS= read -r CR_ISERR; } <<<"$out"
  : "${CR_ISERR:=true}"
}

claude_argv() {
  local prompt="$1" settings="$2"; shift 2
  [ -n "${CLAUDE_ENV[*]-}" ] || { echo "claude_argv: claude_env has not run, so there is no allowlisted environment" >&2; return 2; }
  CLAUDE_FLAGS=(--permission-mode dontAsk --settings "$settings" --setting-sources project --strict-mcp-config --mcp-config '{"mcpServers":{}}')
  CLAUDE_CMD=(env -i "${CLAUDE_ENV[@]}" claude -p "$prompt" "${CLAUDE_FLAGS[@]}" "$@")
}

claude_invoke() {
  local dir="$1" prompt="$2" settings="$3" secs="$4"; shift 4
  local limit=()
  claude_argv "$prompt" "$settings" "$@" || return $?
  [ -z "$secs" ] || limit=(timeout -k 5 "$secs")
  ( cd "$dir" && exec ${limit[@]+"${limit[@]}"} "${CLAUDE_CMD[@]}" )
}
