#!/usr/bin/env bash
set -u
PART=${ARMATURE_ROOT_UPGRADE_PART-}
if [ -n "${ARMATURE_ROOT_UPGRADE_PART+set}" ] && [ "$PART" != 1 ] && [ "$PART" != 2 ]; then echo "ARMATURE_ROOT_UPGRADE_PART must be 1 or 2, or unset, got '$PART'" >&2; exit 2; fi
unset ARMATURE_ROOT_UPGRADE_PART
in_part() { [ -z "$PART" ] || [ "$PART" = "$1" ]; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0; skipped=0
. "$ROOT/tests/_lib.sh" || exit 1
suite_verdict() {
  if [ "$1" -eq 0 ]; then echo pass; elif [ "$2" -eq 0 ]; then echo fail; else echo skip; fi
}
verdicts=
for c in 0 1; do for r in 0 1; do verdicts+="$c$r=$(suite_verdict "$c" "$r") "; done; done
check "suite_verdict: pass only when the clone passes, skip only when both fail, otherwise fail (got: $verdicts)" test "$verdicts" = "00=pass 01=pass 10=fail 11=skip "
AFFECTED=(template ci check_patterns cloud_check harness_guard)
W=$(mktemp -d) || exit 1; trap 'rm -rf "$W"' EXIT
C="$W/clone"
git clone -q "$ROOT" "$C" || { echo "FAIL clone"; exit 1; }
up=$(cd "$C" && env -u CLAUDECODE bash install.sh --upgrade --no-commit . </dev/null 2>&1); rc=$?
check "the upgrade of a clone of this repo's HEAD exits 0 without prompts" test "$rc" = 0
for f in .github/workflows/check.yml .github/scripts/check.sh .github/scripts/check-patterns.sh .claude/hooks/cloud-check.sh; do
  check "after the upgrade the clone has $f" test -f "$C/$f"
done
check "the upgrade keeps the root's own REVIEW.md" cmp -s "$C/REVIEW.md" "$ROOT/REVIEW.md"
check "the clone still has .github/CODEOWNERS (it existed before the upgrade, so this only proves it was not lost)" test -f "$C/.github/CODEOWNERS"
deny_missing() { jq -rn --slurpfile t "$ROOT/template/.claude/settings.json" --slurpfile i "$1" '($t[0].permissions.deny - ($i[0].permissions.deny // []))[]' 2>&1; }
if grep -q "kept .claude/settings.json" <<<"$up"; then
  inc=$(ls -d "$C"/.harness-backup/*/incoming/.claude/settings.json 2>/dev/null | head -1)
  check "settings.json was kept as the root's own, and the incoming copy exists" test -n "$inc" -a -f "${inc:-/nonexistent}"
  missing=$(deny_missing "${inc:-/dev/null}")
  check "the INCOMING copy of settings.json holds every template deny entry (missing: ${missing:-none})" test -z "$missing"
else
  missing=$(deny_missing "$C/.claude/settings.json")
  check "the clone's own settings.json holds every template deny entry (missing: ${missing:-none})" test -z "$missing"
fi
echo "running only the suites that read files the upgrade writes (.claude, .github, CLAUDE.md, REVIEW.md, docs): ${AFFECTED[*]}"
echo "skipped: install, install_parity and hooks read only install.sh, install.ps1, template/, tests/, README.md and docs/installer.md, which the upgrade never writes, so a clone run repeats the root run; the full run-all takes about 35 minutes"
for t in "${AFFECTED[@]}"; do
  p=2; [ "$t" != harness_guard ] || p=1
  in_part "$p" || continue
  check "affected suite $t exists in the clone" test -f "$C/tests/${t}_test.sh"
  (cd "$C" && env -u CLAUDECODE bash "tests/${t}_test.sh" </dev/null >"$W/$t.out" 2>&1); crc=$?
  rrc=0
  [ "$crc" -eq 0 ] || { env -u CLAUDECODE bash "$ROOT/tests/${t}_test.sh" </dev/null >"$W/$t.root.out" 2>&1; rrc=$?; }
  case $(suite_verdict "$crc" "$rrc") in
    pass) check "suite $t passes in the upgraded clone" true ;;
    fail) tail -5 "$W/$t.out"; check "suite $t passes in the upgraded clone (it passes at the root, so the upgrade broke it)" false ;;
    skip) skipped=$((skipped+1))
      echo "skip suite $t: fails in the clone and also at the root in this run: an environment failure, not the upgrade, so it is not counted as passed" ;;
  esac
done
echo "$pass passed, $fail failed, $skipped skipped"
[ "$fail" -eq 0 ]
