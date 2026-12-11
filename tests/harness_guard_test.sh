#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHANGES="$ROOT/docs/harness-changes.md"
GATES="$ROOT/tests/fixtures/gate-tests.txt"
SETTINGS=(template/.claude/settings.json capabilities/autonomous/settings.unattended.json)
HARNESS_PATHS=(template/.claude template/CLAUDE.md capabilities/autonomous)
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
command -v jq >/dev/null || { echo "jq is required to run these tests"; exit 1; }

baseline_of() { sed -n 's/^Baseline: \([0-9a-f]\{40\}\)$/\1/p' "$1" | head -1; }

baseline_present() {
  git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null && return 0
  echo "Baseline $2 is not in this clone: check out with full history (actions/checkout fetch-depth: 0)" >&2
  return 1
}

settings_ok() {
  jq -n -e --slurpfile b "$1" --slurpfile c "$2" '
    def l(f; p): (f | getpath(p) // []);
    def sup(p): (l($b[0]; p) - l($c[0]; p)) == [];
    def sub(p): (l($c[0]; p) - l($b[0]; p)) == [];
    def stays(k; v): ($b[0].sandbox[k] != v) or ($c[0].sandbox[k] == v);
    sup(["permissions","deny"]) and sup(["permissions","ask"]) and sup(["sandbox","filesystem","denyWrite"])
    and sub(["sandbox","network","allowedDomains"])
    and stays("enabled"; true) and stays("failIfUnavailable"; true) and stays("allowUnsandboxedCommands"; false)' >/dev/null
}

rows() {
  awk -F'|' '/^\|/ && $2 !~ /^ *(Date|-+) *$/ { for (i = 2; i <= 8; i++) { gsub(/^ +| +$/, "", $i); printf "%s%s", $i, (i < 8 ? "\t" : "\n") } }' "$1"
}

row_has() {
  rows "$1" | awk -F'\t' -v it="$2" -v kinds="${3:-}" '
    index($4, it) && (kinds == "" || (tolower($5) ~ "^(" kinds ")" && $6 != "")) { found = 1 }
    END { exit !found }'
}

gate_unmet() {
  local f n
  while IFS=$'\t' read -r f n; do
    case "$f" in ''|'#'*) continue ;; esac
    grep -qF -- "check \"$n\"" "$2/$f" 2>/dev/null || row_has "$3" "$n" 'removed|changed' || printf '%s\n' "$n"
  done < "$1"
}

paths_unrecorded() {
  local p gate_files
  gate_files=$(awk -F'\t' '!/^#/ && NF { print "tests/" $1 }' "$GATES" | sort -u)
  { git -C "$ROOT" diff --name-only --no-renames "$1" -- "${HARNESS_PATHS[@]}" $gate_files
    git -C "$ROOT" ls-files --others --exclude-standard -- "${HARNESS_PATHS[@]}"; } | sort -u \
    | while IFS= read -r p; do row_has "$2" "$p" || printf '%s\n' "$p"; done
}

BASE=$(baseline_of "$CHANGES")
check "the Baseline commit is present in this clone" baseline_present "$ROOT" "${BASE:-HEAD}"
check "harness-changes.md has a Baseline line naming a commit" sh -c "[ -n '$BASE' ] && git -C '$ROOT' cat-file -e '$BASE^{commit}'"
check "the Baseline is an ancestor of HEAD" git -C "$ROOT" merge-base --is-ancestor "${BASE:-HEAD}" HEAD
check "harness-changes.md has the table header" grep -qxF '| Date | Slice | Task | Item | Change | Reason | AC |' "$CHANGES"
check "gate-tests.txt lists checks" sh -c "grep -qv '^#' '$GATES'"

[ -n "$BASE" ] || { echo "$pass passed, $fail failed"; exit 1; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
for s in "${SETTINGS[@]}"; do
  git -C "$ROOT" show "$BASE:$s" > "$TMP/base.json" 2>/dev/null
  check "$s is no looser than the Baseline" settings_ok "$TMP/base.json" "$ROOT/$s"
done
check "gate checks named in gate-tests.txt survive or have a reasoned row" test -z "$(gate_unmet "$GATES" "$ROOT/tests" "$CHANGES")"
check "every changed harness path since the Baseline has a row" test -z "$(paths_unrecorded "$BASE" "$CHANGES")"

mkdir -p "$TMP/t"; printf 'check "kept one" true\n' > "$TMP/t/a_test.sh"
printf 'a_test.sh\tkept one\na_test.sh\tgone one\n' > "$TMP/g.txt"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | T | check: gone one | removed | moved | AC-3 |\n| 1/1 | S | T | docs/x.md | added |  | AC-3 |\n' > "$TMP/c.md"
check "gate_unmet accepts a removed check with a reason" test -z "$(gate_unmet "$TMP/g.txt" "$TMP/t" "$TMP/c.md")"
sed -i 's/| moved |/|  |/' "$TMP/c.md"
check "gate_unmet reports a removed check with no reason" test "$(gate_unmet "$TMP/g.txt" "$TMP/t" "$TMP/c.md")" = "gone one"
check "row_has needs a reason for added rows only when asked" sh -c "$(declare -f rows row_has); row_has '$TMP/c.md' docs/x.md"

gen_json() { jq -n '{permissions:{deny:($ARGS.positional)},sandbox:{enabled:true,failIfUnavailable:true,network:{allowedDomains:["a.example"]}}}' --args "$@"; }
gen_json a > "$TMP/sb.json"; jq '.sandbox.enabled=false' "$TMP/sb.json" > "$TMP/sc.json"
check "settings_ok fails when the sandbox is turned off" sh -c "$(declare -f settings_ok); ! settings_ok '$TMP/sb.json' '$TMP/sc.json'"
jq '.sandbox.network.allowedDomains+=["evil.example"]' "$TMP/sb.json" > "$TMP/sc.json"
check "settings_ok fails when allowedDomains grows" sh -c "$(declare -f settings_ok); ! settings_ok '$TMP/sb.json' '$TMP/sc.json'"

EMPTY="$TMP/empty"; git init -q "$EMPTY"
MISSING=0000000000000000000000000000000000000000
absent_gives_hint() { local out; out=$(baseline_present "$EMPTY" "$MISSING" 2>&1) && return 1; case $out in *"fetch-depth: 0"*) return 0;; esac; return 1; }
check "baseline_present fails with a fetch-depth hint when the commit is absent" absent_gives_hint

prop_superset() {
  local i n k j drop base extra
  RANDOM=20260101
  for i in $(seq 1 200); do
    n=$((RANDOM % 8 + 1)); base=(); for ((j = 0; j < n; j++)); do base+=("Read(**/r$j-$RANDOM)"); done
    gen_json "${base[@]}" > "$TMP/pb.json"
    extra=(); for ((j = 0; j < RANDOM % 4 + 1; j++)); do extra+=("Read(**/extra$j-$RANDOM)"); done
    gen_json "${extra[@]}" "${base[@]}" > "$TMP/pc.json"
    settings_ok "$TMP/pb.json" "$TMP/pc.json" || { echo "adding rules failed at case $i"; return 1; }
    gen_json $(printf '%s\n' "${base[@]}" | shuf --random-source=<(yes "$i" 2>/dev/null)) > "$TMP/pc.json"
    settings_ok "$TMP/pb.json" "$TMP/pc.json" || { echo "reordering failed at case $i"; return 1; }
    k=$((RANDOM % n)); drop=(); for ((j = 0; j < n; j++)); do [ "$j" -eq "$k" ] || drop+=("${base[$j]}"); done
    gen_json "${extra[@]}" "${drop[@]}" > "$TMP/pc.json"
    settings_ok "$TMP/pb.json" "$TMP/pc.json" && { echo "dropping a rule passed at case $i"; return 1; }
  done
  return 0
}
check "property: superset check over 200 seeded settings" prop_superset

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
