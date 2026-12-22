#!/usr/bin/env bash
# Install, check or remove the snippet RAG capability. It is opt-in: the factory's own install.sh
# never touches it, and a project that has not run this has no MCP server, no config and no database.
#   install.sh [install] [--project DIR] [--source-repo DIR] [--no-start]
#   install.sh status    [--project DIR]
#   install.sh uninstall [--project DIR] [--wipe]
# --project DIR   the project Claude Code will use the snippets in (default: current folder)
# --source-repo   repo the daily auto-update reads; written to .env (optional)
# --no-start      only write .env and register the MCP server; do not start Docker or ingest
# --wipe          (uninstall) also delete the database and model volumes
# Needs: bash, docker, uv, curl, claude. Windows: run it in WSL or Git Bash.
. "$(dirname "$0")/scripts/_common.sh"
cmd=install; project="$CALLER_PWD"; src=""; nostart=0; wipe=0
case "${1:-}" in install|status|uninstall) cmd="$1"; shift ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --project) [ $# -ge 2 ] || die "--project needs a folder"; project="$2"; shift ;;
    --source-repo) [ $# -ge 2 ] || die "--source-repo needs a folder"; src="$2"; shift ;;
    --no-start) nostart=1 ;;
    --wipe) wipe=1 ;;
    *) die "Unknown option: $1" ;;
  esac
  shift
done
from_caller() { case "$1" in /*) printf '%s' "$1" ;; *) printf '%s' "$CALLER_PWD/$1" ;; esac; }
project="$(from_caller "$project")"
[ -d "$project" ] || die "Project folder not found: $project"
project="$(cd "$project" && pwd)"
[ "$project" != "$ROOT" ] || die "Run this for your project, not inside the capability folder. Use --project DIR."
[ -z "$src" ] || src="$(from_caller "$src")"

registered() { (cd "$project" && claude mcp get plugin:armature-rag:snippets >/dev/null 2>&1); }

do_install() {
  need claude "Install Claude Code: https://docs.claude.com/en/docs/claude-code"
  need uv "Install uv: https://docs.astral.sh/uv/"
  if [ ! -f "$ROOT/.env" ]; then cp "$ROOT/.env.example" "$ROOT/.env"; say "Wrote $ROOT/.env (git-ignored)"; fi
  if [ -n "$src" ]; then
    [ -d "$src/.git" ] || die "--source-repo must be a git repo: $src"
    src="$(cd "$src" && pwd)"
    tmp="$(mktemp)"
    { grep -v '^RAG_SOURCE_REPO=' "$ROOT/.env" || true; printf 'RAG_SOURCE_REPO=%q\n' "$src"; } > "$tmp"
    cat "$tmp" > "$ROOT/.env"; rm -f "$tmp"
    say "Set RAG_SOURCE_REPO=$src in .env"
  fi
  if [ "$nostart" = 0 ]; then
    "$ROOT/scripts/setup.sh"
    "$ROOT/scripts/ingest.sh"
  fi
  (cd "$project" && "$ROOT/scripts/mcp-add.sh")
  say "Installed for $project. Start Claude Code there and ask it to use the snippets tools."
  say "Optional: scripts/install-hooks.sh (re-ingest after git pull), scripts/install-schedule.sh (daily auto-update, macOS)."
}

do_status() {
  local bad=0
  echo "Capability folder: $ROOT"
  if [ -f "$ROOT/.env" ]; then echo "  .env:        present"; else echo "  .env:        missing (not installed)"; bad=1; fi
  if command -v uv >/dev/null 2>&1 && [ -d "$ROOT/.venv" ] && db_up; then echo "  database:    reachable at $RAG_DATABASE_URL"; else echo "  database:    not reachable"; fi
  if command -v claude >/dev/null 2>&1; then
    if registered; then echo "  MCP server:  registered in $project"; else echo "  MCP server:  not registered in $project"; bad=1; fi
  else echo "  MCP server:  claude not found"; bad=1; fi
  hook="$(git -C "$ROOT" rev-parse --path-format=absolute --git-path hooks 2>/dev/null)/post-merge"
  grep -qs "auto re-ingest" "$hook" && echo "  git hook:    installed" || echo "  git hook:    not installed"
  [ ! -f "$HOME/Library/LaunchAgents/com.bcguides.rag-auto-update.plist" ] && echo "  schedule:    not installed" || echo "  schedule:    installed (daily, launchd)"
  return "$bad"
}

do_uninstall() {
  if command -v claude >/dev/null 2>&1; then (cd "$project" && "$ROOT/scripts/mcp-add.sh" --remove); else warn "claude not found; remove the MCP server by hand"; fi
  "$ROOT/scripts/install-hooks.sh" --remove
  if [ "$(uname)" = Darwin ]; then "$ROOT/scripts/install-schedule.sh" --remove; fi
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    if [ "$wipe" = 1 ]; then "$ROOT/scripts/down.sh" --wipe; else "$ROOT/scripts/down.sh"; fi
  else warn "Docker is not running; containers and volumes were not touched"; fi
  if [ "$wipe" = 1 ]; then rm -f "$ROOT/.env" "$ROOT/.auto-update-state" "$ROOT/.auto-update.log" "$ROOT/.ingest-hook.log"; fi
  say "Uninstalled. Library files and code are untouched.$([ "$wipe" = 1 ] || echo ' The database is kept; use --wipe to delete it and .env.')"
}

case "$cmd" in install) do_install ;; status) do_status ;; uninstall) do_uninstall ;; esac
