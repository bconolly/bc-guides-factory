#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ "${ROOT_UPGRADE_NESTED:-}" = 1 ] && { echo "root upgrade: skipped inside the nested run (it would recurse)"; exit 0; }
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
KNOWN_CONTAINER_ONLY=" rag_install replay "
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
C="$W/clone"
git clone -q "$ROOT" "$C" || { echo "FAIL clone"; exit 1; }
up=$(cd "$C" && env -u CLAUDECODE ROOT_UPGRADE_NESTED=1 bash install.sh --upgrade --no-commit . </dev/null 2>&1); rc=$?
check "the upgrade of a clone of this repo's HEAD exits 0 without prompts" test "$rc" = 0
for f in .github/workflows/check.yml .github/scripts/check.sh .github/scripts/check-patterns.sh .github/CODEOWNERS REVIEW.md .claude/hooks/cloud-check.sh; do
  check "after the upgrade the clone has $f" test -f "$C/$f"
done
check "the upgrade notes that it kept the root .claude/settings.json because it differs from the recorded base" \
  grep -q "kept .claude/settings.json (differs from the recorded base)" <<<"$up"
inc=$(ls -d "$C"/.harness-backup/*/incoming/.claude/settings.json 2>/dev/null | head -1)
check "the incoming copy of settings.json (not the kept file) exists" test -n "$inc" -a -f "${inc:-/nonexistent}"
missing=$(jq -rn --slurpfile t "$ROOT/template/.claude/settings.json" --slurpfile i "${inc:-/dev/null}" \
  '($t[0].permissions.deny - ($i[0].permissions.deny // []))[]' 2>&1)
check "the incoming settings.json holds every template deny entry (missing: ${missing:-none})" test -z "$missing"
nested=$(cd "$C" && env -u CLAUDECODE ROOT_UPGRADE_NESTED=1 bash tests/run-all.sh </dev/null 2>&1); nrc=$?
echo "$nested" | tail -5
unexpected=""
for t in $(sed -n 's/^failed: //p' <<<"$nested" | tail -1); do
  case "$KNOWN_CONTAINER_ONLY" in *" $t "*) echo "known container-only failure in the clone: $t" ;; *) unexpected="$unexpected $t" ;; esac
done
check "run-all in the upgraded clone has no failed suite outside the known container-only set (failed:${unexpected:- none}; exit $nrc)" \
  test -z "$unexpected" -a "$nrc" -le 1
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
