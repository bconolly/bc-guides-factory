#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1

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

no_literal_seed() { ! grep -qiE '(System\.)?Random\]?(::new)?[ (]+[0-9]|Random.*-ArgumentList[ ]+[0-9]' "$1"; }
check "no PowerShell seeded loop uses a literal System.Random seed" no_literal_seed "$ROOT/tests/install.tests.ps1"
for lit in 'New-Object System.Random 5' '$r = [System.Random]::new(5)' '$r = [Random]::new(5)' 'New-Object Random 5' '$r = [random]::New(5)' 'New-Object random 5' 'new-object system.random 5' 'New-Object -TypeName Random -ArgumentList 5' 'New-Object -TypeName System.Random -ArgumentList 5'; do
  printf '%s\n' "$lit" > "$T/lit"
  check "a literal seed is caught: $lit" not no_literal_seed "$T/lit"
done
printf '%s\n' 'SeedRng 20260113' > "$T/lit"
check "the SeedRng helper call is not flagged" no_literal_seed "$T/lit"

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

q="'"; dq='"'
quote_prop() {
  local i n j pool=(a b "$q" "$dq" x) body pre post c k m bad=0
  seed_rng 20260114
  for i in $(seq 1 100); do
    n=$((RANDOM % 5 + 1)); : > "$T/p1"; : > "$T/p2"; m=$((RANDOM % n + 1))
    for j in $(seq 1 "$n"); do
      pre=""; post=""
      for k in $(seq 1 $((RANDOM % 3))); do pre+=${pool[RANDOM % 5]}; done
      for k in $(seq 1 $((RANDOM % 3))); do post+=${pool[RANDOM % 5]}; done
      c=$q; [ $((RANDOM % 2)) -eq 0 ] && c=$dq
      body="$pre$c$post"
      printf 'check "rust-only: %s"\n' "${body//$dq/\\$dq}" >> "$T/p1"
      [ "$j" -eq "$m" ] && body="$pre${c}z$post"
      printf "Check 'rust-only: %s'\n" "${body//$q/$q$q}" >> "$T/p2.mut"
      [ "$j" -eq "$m" ] && body="$pre$c$post"
      printf "Check 'rust-only: %s'\n" "${body//$q/$q$q}" >> "$T/p2"
    done
    same_names "$T/p1" "$T/p2" || bad=1
    ! same_names "$T/p1" "$T/p2.mut" || bad=1
    rm -f "$T/p2.mut"
  done
  return $bad
}
check "property (quotes in names): bash and PowerShell forms match, a change after a quote never does (100 cases)" quote_prop

ps_rule() {
  local body v val; body=$(sed -n '/^function InReplaceSet/,/^}/p' "$1")
  grep -oP "StartsWith\('\K[^']+" <<<"$body" | sed 's/^/P /'
  for v in $(grep -oP '\(\$rel -ceq \$\K\w+' <<<"$body"); do val=$(grep -oP "^\\\$$v = '\K[^']+" "$1"); printf 'E %s\n' "$val"; done
}
ps_decides() {
  local rel="$2" kind val
  [[ "$rel" == "$PS_BASE"/* ]] && return 1
  while read -r kind val; do
    case "$kind" in P) [[ "$rel" == "$val"* ]] && return 0 ;; E) [ "$rel" = "$val" ] && return 0 ;; esac
  done <<<"$1"
  return 1
}
sh_decides() { ( eval "$(grep -E '^(CI_REL|CHECK_REL)=' "$ROOT/install.sh" | sed 's/  #.*//')"; eval "$(grep -E '^in_replace_set\(\)' "$ROOT/install.sh")"; in_replace_set "$1" ); }
replace_parity() {
  local rule rel n=0 bad=0
  PS_BASE=$(grep -oP "^\\\$baseRel = '\K[^']+" "$ROOT/install.ps1"); [ -n "$PS_BASE" ] || return 1
  rule=$(ps_rule "$ROOT/install.ps1"); [ "$(grep -c '^E ' <<<"$rule")" -ge 2 ] && [ "$(grep -c '^P ' <<<"$rule")" -ge 2 ] || return 1
  while IFS= read -r rel; do
    n=$((n+1)); a=0; b=0
    sh_decides "$rel" && a=1; ps_decides "$rule" "$rel" && b=1
    [ "$a" = "$b" ] || { echo "differs: $rel (sh $a, ps $b)" >&2; bad=1; }
  done < <({ cd "$ROOT/template" && find . -type f | sed 's,^\./,,'; printf '%s\n' .github/workflows/check.yml .github/workflows/ci.yml .github/workflows/other.yml .github/workflows/check.yml.bak .github/Workflows/check.yml .github/scripts/x/y.sh .claude/harness-base/manifest.sha256 .claude .claude/a docs/.claude/a CLAUDE.md; })
  [ "$n" -gt 30 ] && [ "$bad" = 0 ]
}
check "replace set: install.sh and install.ps1 decide the same for every template file and lookalike path" replace_parity
check "replace set: check.yml is in the replace set" sh_decides .github/workflows/check.yml

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
