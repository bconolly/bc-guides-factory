#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "usage: split.sh [ID ...]" >&2
  echo "  Assigns each eval task id to train, validation or test: one line per id," >&2
  echo "  id<TAB>set, sorted by id. Default ids: the ET-<n> folders under replay/." >&2
  echo "  Bucket = first 8 hex digits of sha256(id) as a number, mod 100:" >&2
  echo "  0-59 train, 60-79 validation, 80-99 test (about 60/20/20)." >&2
  echo "  A task's set depends only on its own id, so adding a task never moves another." >&2
  echo "  Under 20 tasks a NOTE line goes to stderr: too small for a holdout." >&2
  echo "  Ids match ^[A-Za-z0-9._-]+\$. Writes nothing, makes no network or model call." >&2
  exit 2
}

ids=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help|-*) usage ;;
    *) ids+=("$1"); shift ;;
  esac
done
if [ "${#ids[@]}" -eq 0 ]; then
  for d in "$HERE"/replay/ET-*/; do [ -d "$d" ] && ids+=("$(basename "$d")"); done
fi
for id in "${ids[@]}"; do
  [[ "$id" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "split.sh: bad task id: $id" >&2; exit 2; }
done

[ "${#ids[@]}" -gt 0 ] || exit 0
mapfile -t ids < <(printf '%s\n' "${ids[@]}" | LC_ALL=C sort -u)
for id in "${ids[@]}"; do
  bucket=$((16#$(printf '%s' "$id" | sha256sum | cut -c1-8) % 100))
  if [ "$bucket" -lt 60 ]; then set=train; elif [ "$bucket" -lt 80 ]; then set=validation; else set=test; fi
  printf '%s\t%s\n' "$id" "$set"
done
[ "${#ids[@]}" -ge 20 ] || echo "NOTE: fewer than 20 tasks: too small for a holdout; scores will be unsteady" >&2
