#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
H="$ROOT/template/.claude/hooks"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
command -v jq >/dev/null || { echo "jq is required to run these tests"; exit 1; }

through() {
  local out; out=$(sed -n "$1,/$2/p" "$3")
  tail -1 <<<"$out" | grep -q "$2" || { echo "no line matching $2 in $3, so the range would run the rest of that suite" >&2; return 1; }
  printf '%s\n' "$out"
}
GATE=$(through '/^gate() {$/' '^allowed()' "$ROOT/tests/hooks_test.sh") || exit 1
eval "$GATE"
eval "$(grep -E '^(shared_hash|item_marker|root_marker)\(\) ' "$ROOT/tests/hooks_test.sh")"
GUARD=$(through 1 '^TMP=\$(mktemp -d)' "$ROOT/tests/harness_guard_test.sh") || exit 1
guard() ( eval "$GUARD"; "$@" )

TMP=$(mktemp -d) || exit 1; trap 'rm -rf "$TMP"' EXIT
unset $(git rev-parse --local-env-vars) GIT_TEMPLATE_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ATTR_NOSYSTEM=1 XDG_CONFIG_HOME="$TMP/xdg"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

R="$TMP/repo"; SRC="$R/src/main.rs"; A=item/FEAT-a; B=claude/two-b
g() { git -C "$R" "$@"; }
save() { g add -A && g commit -qm "$1"; }
HEADER=$(guard eval 'printf %s "$TABLE_HEADER"')

work() {
  local d="$R/$1" rows="$R/$2"
  mkdir -p "$d" "${rows%/*}"
  printf 'plan %s\n' "$3" > "$d/plan.md"
  { item_marker "$(g hash-object --no-filters -- "$d/plan.md")" "$3"; echo "$4"; } > "$d/APPROVED"
  printf '| %s-T1 | done | 1 | base: %s |\n' "$3" "$(g rev-parse HEAD)" >> "$d/progress.md"
  printf '| %s-T1-code-1 | %s-T1 | nit | code | open |\n' "$3" "$3" >> "$d/deferred.md"
  [ -f "$rows" ] || printf '%s\n|---|---|---|---|---|---|---|\n' "$HEADER" > "$rows"
  printf '| 1/1 | S | %s-T1 | docs/%s.md | changed | r | AC-1 |\n' "$3" "$3" >> "$rows"
  save "$3"
}
fork() { g checkout -q -b "$1" "$2"; }
merge() { g merge -q --no-ff --no-edit "$1" >/dev/null 2>&1; }

git init -q --template= "$R" && g symbolic-ref HEAD refs/heads/old || exit 1
mkdir -p "$R/docs/plan"
for f in intent architecture security plan; do echo "$f v1" > "$R/docs/plan/$f.md"; done
item_marker "$(g hash-object --no-filters -- "$R/docs/plan/plan.md")" "" > "$R/docs/plan/APPROVED"
echo '| task | state | turn | verdicts |' > "$R/docs/plan/progress.md"
echo '| id | task | finding | reviewer | status |' > "$R/docs/plan/deferred.md"
printf '%s\n|---|---|---|---|---|---|---|\n' "$HEADER" > "$R/docs/harness-changes.md"
save single-plan
printf '| S0-T1 | done | 1 | base: %s |\n' "$(g rev-parse HEAD)" >> "$R/docs/plan/progress.md"
save record

fork main old
mkdir -p "$R/docs/plan/archive/root-20260101"
g mv docs/plan/plan.md docs/plan/progress.md docs/plan/archive/root-20260101/
for id in FEAT-a BUG-2; do mkdir -p "$R/docs/plan/items/$id" && echo "draft $id" > "$R/docs/plan/items/$id/plan.md"; done
root_marker "$R"
save switch
check "control: the switched base allows no code edit" denied "$R" "$SRC"

fork "$A" main; work docs/plan/items/FEAT-a docs/harness-changes/FEAT-a.md FEAT-a unused
fork "$B" main; work docs/plan/items/BUG-2 docs/harness-changes/BUG-2.md BUG-2 "$B"
tip_a=$(g rev-parse "$A"); tip_b=$(g rev-parse "$B")

picks() { [ "$(CLAUDE_PROJECT_DIR="$R" bash "$H/item-dir.sh")" = "item $1" ]; }
gate_holds() {
  g checkout -q "$1"
  check "$3: $1 picks $2" picks "$2"
  check "$3: $1 allows a code edit" allowed "$R" "$SRC"
}
gate_holds "$A" FEAT-a "before the merge"
gate_holds "$B" BUG-2 "before the merge"

g checkout -q "$A"; check "$B merges into $A with no conflict" merge "$tip_b"
g checkout -q "$B"; check "$A merges into $B with no conflict" merge "$tip_a"
check "both merge orders give the same tree" test "$(g rev-parse "$A^{tree}")" = "$(g rev-parse "$B^{tree}")"
gate_holds "$A" FEAT-a "after the merge"
gate_holds "$B" BUG-2 "after the merge"
fork merged "$A"
check "the merged tree on a branch that names no item allows no code edit" denied "$R" "$SRC"

quiet() { local out; guard declare -F "$1" >/dev/null && out=$(guard "$1" "$R") && [ -z "$out" ]; }
for reader in linked_records doubled_ids unnamed_rows linked_changes stray_changes item_faults line_faults; do
  check "merged tree: the guard's $reader reports nothing" quiet "$reader"
done
check "merged tree: the guard reads the archived task and both item tasks" test "$(guard record_bases "$R" | cut -f2 | sort | tr '\n' ' ')" = "BUG-2-T1 FEAT-a-T1 S0-T1 "
check "merged tree: the guard reads both item harness rows" test "$(guard join_changes "$R" | grep -c '^| 1/1 ')" = 2

fork stale "$tip_b"
echo 'changed after approval' >> "$R/docs/plan/items/BUG-2/plan.md"
save stale
g checkout -q "$A"; check "a plan changed after approval merges into $A" merge stale
gate_holds "$A" FEAT-a "after another item's plan changed"
g checkout -q "$B"; check "a plan changed after approval merges into $B" merge stale
check "the changed plan's own branch still picks BUG-2" picks BUG-2
check "the changed plan's own branch allows no code edit" denied "$R" "$SRC"

fork old-a old; work docs/plan docs/harness-changes.md FEAT-a old-a
fork old-b old; work docs/plan docs/harness-changes.md BUG-2 old-b
single_plan_conflicts() {
  ! merge old-a && [ "$(g diff --name-only --diff-filter=U | tr '\n' ' ')" = "docs/harness-changes.md docs/plan/APPROVED docs/plan/deferred.md docs/plan/plan.md docs/plan/progress.md " ]
}
check "control: the same work in the single-plan layout conflicts in all five records" single_plan_conflicts

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
