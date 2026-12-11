#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/template/.github/scripts/check-duplicates.py"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
command -v python3 >/dev/null || { echo "python3 is required to run these tests"; exit 1; }

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
R=$(mktemp -d) || exit 1
trap 'rm -rf "$R"' EXIT
cd "$R" || exit 1
git init -q && git config user.email t@example.com && git config user.name t && git config commit.gpgsign false

dup() { out=$(python3 "$SCRIPT" "$@" 2>&1); rc=$?; }
count() { printf '%s\n' "$out" | sed -n 's/^DUP-BLOCKS: //p'; }
lines() { local i; for ((i = $2; i <= $3; i++)); do printf '%s%s %d\n' "${4:-}" "$1" "$i"; done; }
commit() { git add -A && git commit -qm "${1:-c}" && git rev-parse HEAD; }
reset_to() { git reset -q --hard "$1"; git clean -qfdx; }

lines alpha 1 20 > old.txt
BASE=$(commit base)

lines alpha 3 10 > copy.txt
HEAD1=$(commit copy)
dup --base "$BASE" --head "$HEAD1"
check "verbatim copy of 8 lines is one block" test "$(count)" = 1 -a "$rc" -eq 0
check "report line names both places and the length" \
  grep -qxF 'DUP copy.txt:1 = old.txt:3 (8 lines)' <<<"$out"
dup --base "$BASE" --head "$HEAD1" --fail
check "--fail exits 1 when a block exists" test "$rc" -eq 1
dup --base "$BASE" --head "$BASE" --fail
check "no added lines gives 0 and --fail exits 0" test "$(count)" = 0 -a "$rc" -eq 0
dup --base "$BASE" --head "$HEAD1" --min-lines 9
check "--min-lines above the copy length gives 0" test "$(count)" = 0

reset_to "$BASE"; lines alpha 3 7 > copy.txt; H=$(commit short)
dup --base "$BASE" --head "$H"
check "a copy shorter than MIN_LINES is not a block" test "$(count)" = 0

reset_to "$BASE"; lines alpha 3 10 '        ' | sed 's/$/   /' > copy.txt; printf '\n\n' >> copy.txt; H=$(commit ws)
dup --base "$BASE" --head "$H"
check "indented copy with blank lines and trailing white space still counts" test "$(count)" = 1

reset_to "$BASE"; { lines alpha 3 5; lines other 1 3; lines alpha 6 9; } > copy.txt; H=$(commit gap)
dup --base "$BASE" --head "$H"
check "blocks broken by a different line are not joined" test "$(count)" = 0

reset_to "$BASE"; printf 'a\0b\n\377\376 bad\n' > bin.dat; lines alpha 3 10 | iconv -f utf-8 -t utf-16 > u16.txt; H=$(commit bin)
dup --base "$BASE" --head "$H"
check "binary and non-UTF-8 files never raise" test "$rc" -eq 0 -a "$(count)" = 0
check "no traceback on binary input" bash -c '! grep -q Traceback <<<"$1"' _ "$out"

reset_to "$BASE"; lines alpha 3 10 > Cargo.lock; mkdir -p .claude/skills/security-audit; lines alpha 3 10 > .claude/skills/security-audit/x.md; H=$(commit skip)
dup --base "$BASE" --head "$H"
check "lock files and the vendored security-audit skill are skipped" test "$(count)" = 0

reset_to "$BASE"; lines alpha 3 10 > copy.txt; mkdir .github
printf 'copy.txt generated fixture\n' > .github/duplicate-allowlist.txt; H=$(commit allow)
dup --base "$BASE" --head "$H"
check "an allowlisted path with a reason is skipped" test "$(count)" = 0
printf 'copy.txt\n' > .github/duplicate-allowlist.txt; H=$(commit noreason)
dup --base "$BASE" --head "$H"
check "an allowlist line without a reason is ignored" test "$(count)" = 1

dup
check "missing --base exits 2" test "$rc" -eq 2
dup --base nosuchref
check "unknown base exits 2" test "$rc" -eq 2
dup --base "$BASE" --min-lines 0
check "--min-lines 0 exits 2" test "$rc" -eq 2
dup --base --evil
check "an option-like ref exits 2" test "$rc" -eq 2

prop_fail=""
prop() {
  local seed=$1 n a b len k
  RANDOM=$seed
  reset_to "$BASE"; git rm -q -f old.txt 2>/dev/null; rm -f ./*.txt
  n=$((RANDOM % 30 + 15)); lines "s$seed-a" 1 "$n" > a.txt; lines "s$seed-b" 1 "$((RANDOM % 20 + 5))" > b.txt
  local pbase; pbase=$(commit "pb$seed")
  dup --base "$pbase" --head "$pbase"
  [ "$(count)" = 0 ] || { prop_fail="no-add seed $seed"; return 1; }
  len=$((RANDOM % 8 + 6)); a=$((RANDOM % (n - len) + 1)); b=$((a + len - 1))
  lines "s$seed-a" "$a" "$b" > c.txt
  local p1; p1=$(commit "p1$seed")
  dup --base "$pbase" --head "$p1"; k=$(count)
  [ "${k:-0}" -ge 1 ] || { prop_fail="copy seed $seed ($a-$b)"; return 1; }
  lines "s$seed-a" "$a" "$b" "$(printf '\t  ')" | sed 's/$/ \t/' > c.txt; printf '\n\n  \n' >> c.txt
  local p2; p2=$(commit "p2$seed")
  dup --base "$pbase" --head "$p2"
  [ "$(count)" = "$k" ] || { prop_fail="whitespace seed $seed"; return 1; }
  head -c $((RANDOM % 400 + 1)) /dev/urandom > blob.bin; printf '\377\n\200\n' >> blob.bin
  local p3; p3=$(commit "p3$seed")
  dup --base "$pbase" --head "$p3"
  [ "$rc" -eq 0 ] && ! grep -q Traceback <<<"$out" || { prop_fail="binary seed $seed"; return 1; }
}
props_ok() { local s; for s in $(seq 1 40); do prop "$s" || return 1; done; }
check "properties over 40 seeded generated repos (no add 0, copy >= 1, white space stable, binary safe)" props_ok
[ -z "$prop_fail" ] || echo "     $prop_fail"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
