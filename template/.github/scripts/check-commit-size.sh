#!/usr/bin/env bash
# Fails when any single commit in BASE..HEAD changes more than 400 lines, not counting lock files
# and the vendored security-audit skill (.claude/skills/security-audit, never edited here).
# Usage: check-commit-size.sh <base-sha> <head-sha>
# Lines changed are lines added plus lines deleted. Merge commits are skipped. Binary files count as 0.
set -euo pipefail
[ $# -eq 2 ] || { echo "Usage: $0 <base> <head>" >&2; exit 2; }
base="$1"; head="$2"; limit=400; bad=0

# Fail closed: a base or head that cannot be resolved (shallow clone, force-push) must not pass.
git rev-parse --verify -q "$base^{commit}" >/dev/null && git rev-parse --verify -q "$head^{commit}" >/dev/null \
  || { echo "Cannot resolve $base or $head. Is the clone shallow?" >&2; exit 2; }
commits=$(git rev-list --no-merges "$base..$head")

# A lock file renamed to a non-lock name counts in full, because its source path is excluded.
for c in $commits; do
  n=$(git show --numstat --format= "$c" -- ':(top)' \
        ':(top,exclude).claude/skills/security-audit' ':(exclude)Cargo.lock' ':(exclude)package-lock.json' ':(exclude)yarn.lock' \
        ':(exclude)pnpm-lock.yaml' ':(exclude)npm-shrinkwrap.json' ':(exclude)bun.lock' ':(exclude)bun.lockb' ':(exclude)*/npm-shrinkwrap.json' ':(exclude)*/bun.lock' ':(exclude)*/bun.lockb' ':(exclude)*/Cargo.lock' ':(exclude)*/package-lock.json' \
        ':(exclude)*/yarn.lock' ':(exclude)*/pnpm-lock.yaml' \
      | awk '$1 ~ /^[0-9]+$/ { total += $1 + $2 } END { print total + 0 }')
  if [ "$n" -gt "$limit" ]; then
    echo "Commit $(git rev-parse --short "$c") changes $n lines, over the limit of $limit (lock files and the vendored security-audit skill excluded)." >&2
    bad=1
  fi
done
exit "$bad"
