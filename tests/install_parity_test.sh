#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1

T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT

names() {
  { grep -oP '(?<=")rust-only: (?:[^"\\]|\\.)*' "$1" | sed 's/\\"/"/g'
    grep -oP "(?<=')rust-only: (?:[^']|'')*" "$1" | sed "s/''/'/g"; } | sort -u
}
not() { ! "$@"; }
same_names() {
  local a b
  a=$(names "$1"); b=$(names "$2")
  [ -n "$a" ] && [ -n "$b" ] && [ "$a" = "$b" ]
}

no_pending() { ! grep -q 'pending rust-only:' "$@"; }
check "no suite leaves a pending rust-only placeholder" no_pending "$ROOT/tests/install_test.sh" "$ROOT/tests/install.tests.ps1"
printf "'pending rust-only: x'\n" > "$T/pend"
check "a pending placeholder is caught" not no_pending "$T/pend"
check "the real suites name the same rust-only checks" same_names "$ROOT/tests/install_test.sh" "$ROOT/tests/install.tests.ps1"

printf 'check "rust-only: a"\ncheck "rust-only: b"\n' > "$T/a"
printf "Check 'rust-only: b'\nCheck 'rust-only: a'\n" > "$T/b"
check "order does not matter" same_names "$T/a" "$T/b"
printf "Check 'rust-only: b'\nCheck 'rust-only: a'\nCheck 'rust-only: c'\n" > "$T/c"
check "a name in one suite only is caught" not same_names "$T/a" "$T/c"
check "a name missing from the other suite is caught" not same_names "$T/c" "$T/a"
: > "$T/empty"
check "two empty sets never compare equal" not same_names "$T/empty" "$T/empty"

printf 'check "rust-only: it'"'"'s a"\n' > "$T/q1"; printf 'check "rust-only: it'"'"'s b"\n' > "$T/q2"
check "names differing only after an apostrophe are told apart" not same_names "$T/q1" "$T/q2"
printf "Check 'rust-only: say \"x\" a'\n" > "$T/d1"; printf "Check 'rust-only: say \"x\" b'\n" > "$T/d2"
check "names differing only after a double quote are told apart" not same_names "$T/d1" "$T/d2"
printf "Check 'rust-only: it''s a'\n" > "$T/e1"; printf 'check "rust-only: it'"'"'s a"\n' > "$T/e2"
check "a doubled single quote is read as one apostrophe" same_names "$T/e1" "$T/e2"
printf 'check "rust-only: say \\"x\\" a"\n' > "$T/f1"; printf "Check 'rust-only: say \"x\" a'\n" > "$T/f2"
check "an escaped double quote matches a plain one" same_names "$T/f1" "$T/f2"

no_literal_seed() { ! grep -qE 'System\.Random[ (]+[0-9]' "$1"; }
check "no PowerShell seeded loop uses a literal System.Random seed" no_literal_seed "$ROOT/tests/install.tests.ps1"

prop() {
  local i n j
  for i in $(seq 1 100); do
    n=$((RANDOM % 8 + 1)); : > "$T/p1"; : > "$T/p2"
    for j in $(seq 1 "$n"); do echo "check \"rust-only: n$RANDOM\"" >> "$T/p1"; done
    sort -r "$T/p1" | sed "s/check \"/Check '/; s/\"\$/'/" > "$T/p2"
    same_names "$T/p1" "$T/p2" || return 1
    echo "Check 'rust-only: extra$i'" >> "$T/p2"
    ! same_names "$T/p1" "$T/p2" || return 1
  done
}
check "property (random sets): equal sets match, one extra name never does (100 cases)" prop

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
