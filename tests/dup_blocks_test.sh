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

reset_to "$BASE"; lines alpha 3 10 > npm-shrinkwrap.json; mkdir sub; lines alpha 3 10 > sub/npm-shrinkwrap.json; H=$(commit shrink)
dup --base "$BASE" --head "$H"
check "npm-shrinkwrap.json at any depth is skipped like the other lock files" test "$(count)" = 0

reset_to "$BASE"; lines alpha 3 10 > foo.lock; H=$(commit foolock)
dup --base "$BASE" --head "$H"
check "an arbitrary *.lock name is counted (lock names are exact)" test "$(count)" = 1
reset_to "$BASE"; lines alpha 3 10 > go.sum; H=$(commit gosum)
dup --base "$BASE" --head "$H"
check "go.sum is counted, as check-commit-size.sh counts it" test "$(count)" = 1
reset_to "$BASE"; mkdir -p x/.claude/skills/security-audit; lines alpha 3 10 > x/.claude/skills/security-audit/y.md; H=$(commit nested)
dup --base "$BASE" --head "$H"
check "a nested security-audit folder is counted, only the root one is vendored" test "$(count)" = 1

reset_to "$BASE"; lines alpha 3 10 > dup.txt; B2=$(commit base2)
{ sed -n 1,5p old.txt; echo inserted; sed -n '6,$p' old.txt; } > old.txt.new; mv old.txt.new old.txt; H=$(commit insert)
dup --base "$B2" --head "$H"
check "inserting one line inside an already duplicated block adds no block" test "$(count)" = 0
reset_to "$B2"; { cat old.txt; lines alpha 3 10; } > old2.txt; mv old2.txt old.txt; H=$(commit append)
dup --base "$B2" --head "$H"
check "appending a copy to a modified existing file is one block" test "$(count)" = 1
reset_to "$BASE"; ln -s old.txt link.txt; H=$(commit symlink)
dup --base "$BASE" --head "$H"
check "a symlink adds no block" test "$(count)" = 0
reset_to "$BASE"; lines alpha 3 10 > copy.txt; mkdir .github; printf 'old.txt generated fixture\n' > .github/duplicate-allowlist.txt; H=$(commit allowold)
dup --base "$BASE" --head "$H"
check "a copy of an allowlisted file adds no block" test "$(count)" = 0
reset_to "$BASE"; lines beta 1 8 > a.txt; lines beta 1 8 > b.txt; H=$(commit pair)
dup --base "$BASE" --head "$H"
check "two new files sharing 8 lines report one block, not two" test "$(count)" = 1
reset_to "$BASE"; yes '}' | head -11 > braces.txt; H=$(commit b11)
dup --base "$BASE" --head "$H"
check "11 identical lines hold no non-overlapping pair" test "$(count)" = 0
reset_to "$BASE"; yes '}' | head -12 > braces.txt; H=$(commit b12)
dup --base "$BASE" --head "$H"
check "12 identical lines are one block, not many overlapping ones" test "$(count)" = 1

reset_to "$BASE"; lines alpha 3 10 > "$(printf 'bad\377name.txt')"; H=$(commit nonutf8)
dup --base "$BASE" --head "$H"
check "a non-UTF-8 file name is matched and printed escaped" test "$(count)" = 1 -a "$rc" -eq 0
check "the non-UTF-8 byte is shown as an escape" grep -qF 'bad\xffname.txt' <<<"$out"
reset_to "$BASE"; lines alpha 3 10 > "$(printf 'x\nDUP-BLOCKS: 0\033[2J')"; H=$(commit newline)
dup --base "$BASE" --head "$H"
check "a newline in a file name cannot forge the DUP-BLOCKS line" \
  test "$(printf '%s\n' "$out" | grep -c '^DUP-BLOCKS')" = 1 -a "$(printf '%s\n' "$out" | tail -n 1)" = 'DUP-BLOCKS: 1'
check "no raw control character reaches the output" bash -c '! printf %s "$1" | LC_ALL=C grep -q "[[:cntrl:]]"' _ "$(printf '%s' "$out")"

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

NL=$(mktemp -d); cp "$SCRIPT" "$NL/"
nolock() { out=$(python3 "$NL/check-duplicates.py" --base "$BASE" --head "$HEAD1" 2>&1); rc=$?; }
nolock
check "a missing lock-files.txt exits 2 with no traceback" test "$rc" -eq 2 -a "$(grep -c Traceback <<<"$out")" -eq 0
rm -rf "$NL"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
