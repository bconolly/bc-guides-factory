#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK="${CLOUD_CHECK_SH:-$ROOT/template/.claude/hooks/cloud-check.sh}"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT

check "sourcing the hook runs nothing and prints nothing" bash -c '[ -z "$(. "$1" 2>&1 </dev/null)" ]' _ "$HOOK"
. "$HOOK" 2>/dev/null || { echo "cannot source $HOOK"; fail=$((fail+1)); }
eq() { [ "$(next_tries "$1" "$2" "$3")" = "$4" ]; }

check "a pass resets to 0 with pass" eq 2 pass 3 "0 pass"
check "the first fail counts 1 and retries" eq 0 fail 3 "1 retry"
check "the third fail still retries" eq 2 fail 3 "3 retry"
check "the fourth fail gives up" eq 3 fail 3 "4 gave-up"
check "a fail after giving up stays given up and the count stays bounded" eq 4 fail 3 "4 gave-up"
check "garbage prev counts as 0" eq "x;rm -rf" fail 3 "1 retry"
check "an empty prev counts as 0" eq "" fail 3 "1 retry"
check "a huge prev is bounded" eq 99999999999999999999 fail 3 "4 gave-up"
check "a negative prev counts as 0" eq -5 fail 3 "1 retry"
check "an unknown result is treated as a fail, never a pass" eq 0 whatever 3 "1 retry"
check "an empty result is treated as a fail" eq 0 "" 3 "1 retry"
check "a garbage cap falls back to 3" eq 3 fail abc "4 gave-up"

SEED=${CLOUD_CHECK_SEED:-$RANDOM$RANDOM}; RANDOM=$SEED; cases=0; bad=0
garbage=("" "x" "-1" "1.5" "0x10" "99999999999999999999" "3;echo" "$(printf 'a%.0s' {1..300})" " 2" "2 " "007")
rand_prev() { if [ $((RANDOM % 3)) = 0 ]; then printf '%s' "${garbage[RANDOM % ${#garbage[@]}]}"; else printf '%s' $((RANDOM % 8)); fi; }
rand_result() { case $((RANDOM % 4)) in 0) echo pass;; 1) echo fail;; 2) echo "${garbage[RANDOM % ${#garbage[@]}]}";; *) echo fail;; esac; }
for _ in $(seq 150); do
  cap=$((1 + RANDOM % 5)); prev=$(rand_prev); res=$(rand_result); cases=$((cases+1))
  out=$(next_tries "$prev" "$res" "$cap"); n=${out%% *}; v=${out#* }
  [[ "$out" =~ ^[0-9]+\ (pass|retry|gave-up)$ ]] || { bad=$((bad+1)); echo "illegal output '$out' for prev='$prev' result='$res' cap=$cap"; continue; }
  [ "$n" -le $((cap + 1)) ] || { bad=$((bad+1)); echo "count above cap+1: '$out' ($prev $res $cap)"; }
  if [ "$res" = pass ]; then [ "$out" = "0 pass" ] || { bad=$((bad+1)); echo "pass did not reset: '$out' ($prev)"; }
  else
    [ "$v" != pass ] || { bad=$((bad+1)); echo "a fail yielded pass: '$out' ($prev '$res')"; }
    if [ "$n" -le "$cap" ]; then [ "$v" = retry ] || { bad=$((bad+1)); echo "count $n not over cap: '$out'"; }
    else [ "$v" = gave-up ] || { bad=$((bad+1)); echo "count $n over cap: '$out'"; }; fi
    case "$prev" in ''|*[!0-9]*) want=1;; *) want=$((10#$prev + 1)); [ ${#prev} -le 9 ] || want=$((cap + 1));; esac
    [ "$want" -le $((cap + 1)) ] || want=$((cap + 1))
    [ "$n" = "$want" ] || { bad=$((bad+1)); echo "fail from '$prev' gave $n, want $want (cap $cap)"; }
  fi
done
echo "property seed: $SEED (replay with CLOUD_CHECK_SEED=$SEED)"
check "property ($cases cases, seed $SEED): any input ends in a legal state, a pass resets, a fail adds one up to cap+1 and never yields pass" [ "$bad" = 0 ]

bad=0; runs=0
for _ in $(seq 60); do
  cap=$((1 + RANDOM % 4)); n=0; model=0; runs=$((runs+1))
  for _ in $(seq $((1 + RANDOM % 12))); do
    if [ $((RANDOM % 4)) = 0 ]; then r=pass; model=0; else r=fail; [ "$model" -gt "$cap" ] || model=$((model + 1)); fi
    out=$(next_tries "$n" "$r" "$cap"); n=${out%% *}
    [ "$n" = "$model" ] || { bad=$((bad+1)); echo "sequence drift: got $n want $model after $r (cap $cap)"; break; }
  done
done
check "property ($runs sequences, seed $SEED): folding results through the counter matches the model" [ "$bad" = 0 ]

export TMPDIR="$W/tmp"; mkdir -p "$TMPDIR"
d=$(tries_dir) || d=""
check "the store makes a private folder under TMPDIR" bash -c '[ -d "$1" ] && [ "$(stat -c %a "$1")" = 700 ] && [[ "$1" == "$2"/* ]]' _ "$d" "$TMPDIR"
check "a count written for a session reads back" bash -c '. "$1"; tries_write s-1.a 2 && [ "$(tries_read s-1.a)" = 2 ]' _ "$HOOK"
check "an unknown session reads as 0" bash -c '. "$1"; [ "$(tries_read nope)" = 0 ]' _ "$HOOK"
check "a write leaves no temp file behind" bash -c '. "$1"; tries_write s-2 1; [ "$(ls -A "$(tries_dir)" | grep -vc "^s-")" = 0 ]' _ "$HOOK"
check "a session id is reduced to safe characters" bash -c '. "$1"; [ "$(clean_sid "../a b/c;d")" = "..abcd" ]' _ "$HOOK"
check "an empty or dots-only session id is refused" bash -c '. "$1"; ! clean_sid "" >/dev/null && ! clean_sid ".." >/dev/null && ! clean_sid "///" >/dev/null' _ "$HOOK"
check "a path-like session id cannot write outside the folder" bash -c '. "$1"; tries_write "../../evil" 1; [ ! -e "$TMPDIR/../evil" ] && [ ! -e "$TMPDIR/evil" ]' _ "$HOOK"

L="$W/linked"; mkdir -p "$L/real"; chmod 700 "$L/real"; ln -s "$L/real" "$L/armature-cloud-check-$(id -u)"
check "a linked counter folder is refused" bash -c 'TMPDIR="$2"; . "$1"; ! tries_dir >/dev/null 2>&1 && ! tries_write s 1 2>/dev/null' _ "$HOOK" "$L"
M="$W/loose"; mkdir -p "$M/armature-cloud-check-$(id -u)"; chmod 755 "$M/armature-cloud-check-$(id -u)"
check "a counter folder with loose permissions is refused" bash -c 'TMPDIR="$2"; . "$1"; ! tries_dir >/dev/null 2>&1' _ "$HOOK" "$M"
F="$W/flink"; mkdir -p "$F"; d2=$(TMPDIR="$F" bash -c '. "$1"; tries_dir' _ "$HOOK"); ln -s "$W/secret" "$d2/s-link"; echo 3 > "$W/secret"
check "a linked counter file reads as 0 and is not followed" bash -c 'TMPDIR="$2"; . "$1"; [ "$(tries_read s-link)" = 0 ]' _ "$HOOK" "$F"
check "a write over a linked counter file does not touch the link target" bash -c 'TMPDIR="$2"; . "$1"; tries_write s-link 1; [ "$(cat "$3")" = 3 ]' _ "$HOOK" "$F" "$W/secret"
check "a counter file with garbage reads as 0" bash -c '. "$1"; echo "junk;rm" > "$(tries_dir)/g"; [ "$(tries_read g)" = 0 ]' _ "$HOOK"

dirsid="$W/dsid"; mkdir -p "$dirsid"
check "a write is refused when the counter name is a directory, and nothing moves into it" bash -c 'TMPDIR="$2"; . "$1"; d=$(tries_dir); mkdir "$d/s-dir"; ! tries_write s-dir 1 2>/dev/null && [ -z "$(ls -A "$d/s-dir")" ]' _ "$HOOK" "$dirsid"

P="$W/proj"; mkdir -p "$P/.github/scripts"
git -C "$P" init -q . && git -C "$P" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base
git -C "$P" update-ref refs/remotes/origin/main HEAD
cat > "$P/.github/scripts/check.sh" <<'STUB'
[ "$1 $3 $5" = "--project --base --head" ] || exit 2
echo "$4" > "$2/base-seen"
[ "$(cat "$2/verdict")" = crash ] && exit 7
[ "$(cat "$2/verdict")" = pass ] && { echo "PASS tests-kept"; echo "CHECKS PASS"; exit 0; }
cat "$2/fail-lines"; echo "CHECKS FAIL"; exit 1
STUB
echo "pass" > "$P/verdict"; echo "FAIL tests-kept: a test was weakened" > "$P/fail-lines"
export TMPDIR="$W/hooktmp"; mkdir -p "$TMPDIR"
ev() { eval "$1"; }
run() { OUT=$(printf '{"session_id":"%s"}' "${SID:-sess-1}" | CLAUDE_CODE_REMOTE="${REMOTE-true}" CLAUDE_PROJECT_DIR="${PROJ:-$P}" bash "$HOOK" 2>"$W/err"); RC=$?; ERR=$(cat "$W/err"); }
reset_count() { rm -rf "$TMPDIR"/armature-cloud-check-*; }

REMOTE=false run
check "outside a cloud session the hook exits 0 and prints nothing" ev '[ "$RC$OUT$ERR" = 0 ]'
REMOTE= run
check "an empty CLAUDE_CODE_REMOTE counts as not cloud" ev '[ "$RC$OUT$ERR" = 0 ]'
run
check "passing checks exit 0 and print nothing, never a success message" ev '[ "$RC$OUT$ERR" = 0 ]'
echo fail > "$P/verdict"; reset_count
run
check "a failing check exits 2 with the FAIL line on stderr and nothing on stdout" ev '[ "$RC" = 2 ] && [ "$ERR" = "FAIL tests-kept: a test was weakened" ] && [ -z "$OUT" ]'
run; run; rc3=$RC; run
check "three failures block, the fourth gives up with exit 0" ev '[ "$rc3" = 2 ] && [ "$RC" = 0 ]'
check "giving up says systemMessage with the failing check name" ev '[ "$(jq -r .systemMessage <<<"$OUT")" = "check.sh is still failing after 3 tries: tests-kept" ]'
run
check "after giving up it stays given up" ev '[ "$RC" = 0 ] && jq -e .systemMessage >/dev/null <<<"$OUT"'
echo pass > "$P/verdict"; run; echo fail > "$P/verdict"; run
check "a pass resets the count so the next fail blocks again" ev '[ "$RC" = 2 ]'
reset_count
printf 'FAIL a: %0300d\nFAIL b-é: x\n' 0 > "$P/fail-lines"; run
check "stderr lines are plain characters, at most 200 each" bash -c '! LC_ALL=C grep -qP "[^\x20-\x7e]" <<<"$1" && ! grep -qE ".{201}" <<<"$1"' _ "$ERR"
echo "FAIL tests-kept: a test was weakened" > "$P/fail-lines"

reset_count; mkdir -p "$TMPDIR"; : > "$TMPDIR/armature-cloud-check-$(id -u)"
run
check "a squatted counter folder ends in give-up, not endless retry" ev '[ "$RC" = 0 ] && jq -e .systemMessage >/dev/null <<<"$OUT"'
rm -f "$TMPDIR/armature-cloud-check-$(id -u)"; reset_count; mkdir -p "$TMPDIR/armature-cloud-check-$(id -u)"; chmod 755 "$TMPDIR/armature-cloud-check-$(id -u)"
run
check "a loose-permission counter folder ends in give-up, not endless retry" ev '[ "$RC" = 0 ] && jq -e .systemMessage >/dev/null <<<"$OUT"'
reset_count; mkdir -p "$TMPDIR"; d=$(. "$HOOK"; tries_dir); mkdir "$d/sess-1"
run
check "a counter name squatted by a directory ends in give-up" ev '[ "$RC" = 0 ] && jq -e .systemMessage >/dev/null <<<"$OUT"'
reset_count
SID="///" run
check "a missing session id gives up instead of looping" ev '[ "$RC" = 0 ] && jq -e .systemMessage >/dev/null <<<"$OUT"'

PROJ="$W/nochk" run; mkdir -p "$W/nochk"; PROJ="$W/nochk" run
check "no check.sh exits 0 with a note that the check did not run" ev '[ "$RC" = 0 ] && [[ "$(jq -r .systemMessage <<<"$OUT")" == *"not run"* ]]'
N="$W/nobase"; mkdir -p "$N/.github/scripts"; cp "$P/.github/scripts/check.sh" "$N/.github/scripts/"; echo fail > "$N/verdict"
git -C "$N" init -q . && git -C "$N" -c user.email=t@t -c user.name=t commit -q --allow-empty -m b
PROJ="$N" run
check "no base ref exits 0 with a note that the check did not run" ev '[ "$RC" = 0 ] && [[ "$(jq -r .systemMessage <<<"$OUT")" == *"not run"* ]]'
git -C "$N" update-ref refs/remotes/origin/master HEAD; reset_count; PROJ="$N" run
check "origin/master is the last fallback base" ev '[ "$RC" = 2 ]'

bad=0; runs=0; reset_count
for _ in $(seq 25); do
  reset_count; model=0; runs=$((runs+1))
  for _ in $(seq $((1 + RANDOM % 7))); do
    if [ $((RANDOM % 3)) = 0 ]; then v=pass; model=0; want=0; else v=fail; model=$((model + 1)); [ "$model" -le 3 ] && want=2 || want=0; fi
    echo "$v" > "$P/verdict"; run
    [ "$RC" = "$want" ] || { bad=$((bad+1)); echo "sequence: $v at count $model gave $RC want $want"; break; }
    { [ "$v" != pass ] || [ -z "$OUT$ERR" ]; } || { bad=$((bad+1)); echo "a pass printed output"; break; }
  done
done
check "property ($runs sequences, seed $SEED): the exit code follows the counter model and a pass prints nothing" ev '[ "$bad" = 0 ]'

echo crash > "$P/verdict"; reset_count; run
check "a check.sh exit other than 0 or 1 exits 0 with a note that the check could not run" ev '[ "$RC" = 0 ] && [ -z "$ERR" ] && [[ "$(jq -r .systemMessage <<<"$OUT")" == *"could not run"* ]]'
echo pass > "$P/verdict"

O="$W/order"; mkdir -p "$O/.github/scripts"; cp "$P/.github/scripts/check.sh" "$O/.github/scripts/"; echo pass > "$O/verdict"
git -C "$O" init -q .
for c in c0 c1 c2; do git -C "$O" -c user.email=t@t -c user.name=t commit -q --allow-empty -m "$c"; eval "$c=$(git -C "$O" rev-parse HEAD)"; done
git -C "$O" update-ref refs/remotes/origin/master "$c0"; git -C "$O" update-ref refs/remotes/origin/main "$c1"
PROJ="$O" run
check "origin/main is preferred over origin/master" ev '[ "$(cat "$O/base-seen")" = "$c1" ]'
git -C "$O" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/master
PROJ="$O" run
check "origin/HEAD is preferred over origin/main" ev '[ "$(cat "$O/base-seen")" = "$c0" ]'

SRC="$W/src"; mkdir -p "$SRC/.github/scripts" "$SRC/tests"
cp "$ROOT"/template/.github/scripts/check.sh "$ROOT"/template/.github/scripts/check-patterns.sh "$SRC/.github/scripts/"
printf 'test("a", () => { assert(1) })\ntest("b", () => { assert(2) })\n' > "$SRC/tests/a.test.js"
git -C "$SRC" init -q -b main .; git -C "$SRC" add -A; git -C "$SRC" -c user.email=t@t -c user.name=t commit -q -m base
CL="$W/clone"; git clone -q "$SRC" "$CL" 2>/dev/null
GC() { git -C "$CL" -c user.email=t@t -c user.name=t "$@"; }
echo "== fresh clone transcript =="
reset_count
REMOTE= PROJ="$CL" run; echo "no variable: exit $RC, stdout '$OUT', stderr '$ERR'"
check "clone: without the variable exit 0 and no output" ev '[ "$RC$OUT$ERR" = 0 ]'
PROJ="$CL" run; echo "clean clone: exit $RC, stdout '$OUT', stderr '$ERR'"
check "clone: with the variable a clean clone exits 0 and prints nothing" ev '[ "$RC$OUT$ERR" = 0 ]'
printf 'test("a", () => { assert(1) })\n' > "$CL/tests/a.test.js"; GC commit -q -am "weaken a test"
for i in 1 2 3; do PROJ="$CL" run; echo "weakened test, run $i: exit $RC, stderr '$ERR'"; [ "$i" = 1 ] && { rc1=$RC; err1=$ERR; }; done
check "clone: a commit that weakens a test exits 2 with the FAIL line shown" ev '[ "$rc1" = 2 ] && [[ "$err1" == "FAIL tests-unchanged: "*"tests/a.test.js"* ]]'
PROJ="$CL" run; echo "after the cap: exit $RC, stdout '$OUT'"
check "clone: after the cap the hook exits 0 and says still failing" ev '[ "$RC" = 0 ] && [[ "$(jq -r .systemMessage <<<"$OUT")" == *"still failing"*"tests-unchanged"* ]]'
reset_count; GC revert --no-edit HEAD >/dev/null; PROJ="$CL" run
check "clone: reverting the weakened test exits 0 again" ev '[ "$RC$OUT$ERR" = 0 ]'

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
