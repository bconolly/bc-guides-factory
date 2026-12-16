#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../_lib/git-safe.sh"

usage() {
  echo "usage: mine-tasks.sh [--repo DIR] [--max N] [REV ...]" >&2
  echo "  Lists commits that could become developer eval tasks: one line per commit," >&2
  echo "  base<TAB>head<TAB>changed test paths (comma-joined), sorted by head sha." >&2
  echo "  REV is any revision or range; default HEAD. At most N commits are examined (default 200)." >&2
  echo "  Merge commits and the root commit are skipped; commits on merged branches are judged on their own." >&2
  exit 2
}

repo="$HERE/../.."; max=200; revs=()
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) [ $# -ge 2 ] || usage; repo="$2"; shift 2 ;;
    --max) [ $# -ge 2 ] || usage; max="$2"; shift 2 ;;
    -h|--help) usage ;;
    -*) usage ;;
    *) revs+=("$1"); shift ;;
  esac
done
[[ "$max" =~ ^[1-9][0-9]{0,6}$ ]] || refuse "--max must be a positive whole number"
[ -d "$repo" ] || refuse "not a folder: $repo"
gitx -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || refuse "not a git repository: $repo"
git_config_unsafe "$repo" && refuse "the repository config holds a filter, include, hooksPath or promisor entry, or another unsafe setting"
[ "${#revs[@]}" -gt 0 ] || revs=(HEAD)
for r in "${revs[@]}"; do
  gitx -C "$repo" rev-parse --verify --quiet "${r%%..*}^{commit}" >/dev/null 2>&1 || refuse "unknown revision: $r"
done

{
  gitx -C "$repo" rev-list --no-merges --parents -n "$max" "${revs[@]}" -- | while read -r head base _; do
    [ -n "${base:-}" ] || continue
    if [ -n "$(gitx -C "$repo" diff-tree -r --no-renames --name-only "$base" "$head" -- "${TASK_GUARD_PATHS[@]}")" ]; then continue; fi
    tests=$(gitx -C "$repo" diff-tree -r --no-renames --diff-filter=AM --name-only "$base" "$head" | grep -E "$TEST_PATH_RE" | LC_ALL=C sort | paste -sd, -)
    [ -z "$tests" ] || printf '%s\t%s\t%s\n' "$base" "$head" "$tests"
  done
} | LC_ALL=C sort -t "$(printf '\t')" -k2,2
