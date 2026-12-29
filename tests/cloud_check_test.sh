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

commit() { git -C "$1" -c user.email=t@t -c user.name=t commit -q "${@:2}"; }
P="$W/proj"; mkdir -p "$P/.github/scripts"
cat > "$P/.github/scripts/check.sh" <<'STUB'
[ "$1 $3 $5" = "--project --base --head" ] || exit 2
echo "$4" > "$2/base-seen"
stat -c %a "$(dirname "$0")" > "$2/copy-mode"
[ "$(cat "$2/verdict")" = hang ] && sleep 10
[ "$(cat "$2/verdict")" = crash ] && exit 7
[ "$(cat "$2/verdict")" = pass ] && { echo "PASS tests-kept"; echo "CHECKS PASS"; exit 0; }
cat "$2/fail-lines"; echo "CHECKS FAIL"; exit 1
STUB
: > "$P/.github/scripts/check-patterns.sh"
init_repo() { git -C "$1" init -q "${@:2}" . && git -C "$1" add -A && commit "$1" -m base; }
stub_repo() {
  local at="$1${2:+/$2}"
  mkdir -p "$at/.github/scripts"; [ "$at" = "$P" ] || cp "$P"/.github/scripts/check*.sh "$at/.github/scripts/"
  init_repo "$1"
}
stub_repo "$P"; git -C "$P" update-ref refs/remotes/origin/main HEAD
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
N="$W/nobase"; stub_repo "$N"; echo fail > "$N/verdict"; echo "FAIL x: y" > "$N/fail-lines"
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
echo hang > "$P/verdict"; reset_count; start=$SECONDS
OUT=$(echo '{"session_id":"slow"}' | CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$P" bash -c '. "$1"; CHECK_SECS=1; cloud_check_main' _ "$HOOK" 2>"$W/err"); RC=$?; ERR=$(cat "$W/err")
check "a check.sh that runs past the time limit exits 0 with the could-not-run note" ev '[ "$RC" = 0 ] && [ -z "$ERR" ] && [[ "$(jq -r .systemMessage <<<"$OUT")" == *"could not run"* ]] && [ $((SECONDS - start)) -lt 8 ]'
check "the time limit is 120 seconds" bash -c '. "$1"; [ "$CHECK_SECS" = 120 ]' _ "$HOOK"

echo pass > "$P/verdict"; reset_count; run
check "the base scripts run from a private folder that is removed on exit" ev '[ "$(cat "$P/copy-mode")" = 700 ] && [ -z "$(ls -A "$TMPDIR" | grep -v "^armature-cloud-check-")" ]'

echo fail > "$P/verdict"; TMPDIR="$M" run
check "an unsaved retry count is what the give-up note says, not a number of tries" ev '[ "$(jq -r .systemMessage <<<"$OUT")" = "check.sh is still failing and the retry count could not be saved: tests-kept" ]'
reset_count

closed() { echo '{"session_id":"c"}' | CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$1" bash "$HOOK" >&- 2>/dev/null; RC=$?; }
closed "$W/nochk"
check "a note that cannot be written still exits 0" ev '[ "$RC" = 0 ]'
TMPDIR="$M" closed "$P"
check "a give-up note that cannot be written still exits 0" ev '[ "$RC" = 0 ]'
reset_count; closed "$P"
check "a block with stdout closed still exits 2" ev '[ "$RC" = 2 ]'
reset_count; echo pass > "$P/verdict"

LATE="$W/late"; mkdir -p "$LATE"; git -C "$LATE" init -q . && commit "$LATE" --allow-empty -m base
git -C "$LATE" update-ref refs/remotes/origin/main HEAD
mkdir -p "$LATE/.github/scripts"; cp "$P"/.github/scripts/check*.sh "$LATE/.github/scripts/"; echo fail > "$LATE/verdict"
PROJ="$LATE" run
check "scripts that are not in the base commit are not run" ev '[ "$RC" = 0 ] && [[ "$(jq -r .systemMessage <<<"$OUT")" == *"not run"* ]] && [ ! -e "$LATE/base-seen" ]'

kept_hook() { bash -c '. "$1"; filter_lines' _ "$HOOK" | tr -d '\n' | od -An -tx1; }
kept_clean() { bash -c '. "$1"; clean "$(cat)"' _ "$ROOT/template/.github/scripts/check.sh" | tr -d '\n' | od -An -tx1; }
bad=0
for i in $(seq 1 255); do
  [ "$i" = 10 ] && continue
  oct=$(printf '%03o' "$i")
  a=$(printf "a\\${oct}b" | kept_hook); b=$(printf "a\\${oct}b" | kept_clean)
  [ -n "$a" ] && [ "$a" = "$b" ] || { bad=$((bad+1)); echo "byte $i: hook '$a' clean '$b'"; }
done
check "property (254 bytes): the hook's filter keeps the same characters as clean() in check.sh" ev '[ "$bad" = 0 ]'
long=$(printf 'x%.0s' {1..300})
check "the hook's filter and clean() cut at the same length" ev '[ "$(printf %s "$long" | kept_hook)" = "$(printf %s "$long" | kept_clean)" ]'
check "the hook's filter drops NUL" ev '[ "$(printf "a\000b\n" | kept_hook)" = "$(printf ab | od -An -tx1)" ]'

S="$W/mono"; stub_repo "$S" pkg/app; git -C "$S" update-ref refs/remotes/origin/main HEAD
echo fail > "$S/pkg/app/verdict"; echo "FAIL x: y" > "$S/pkg/app/fail-lines"; reset_count
PROJ="$S/pkg/app" run
check "a project in a subfolder of the repo runs its own base check.sh" ev '[ "$RC" = 2 ] && [ "$ERR" = "FAIL x: y" ] && [ -z "$OUT" ]'

O="$W/order"; stub_repo "$O"; echo pass > "$O/verdict"
for c in c0 c1 c2; do commit "$O" --allow-empty -m "$c"; eval "$c=$(git -C "$O" rev-parse HEAD)"; done
git -C "$O" update-ref refs/remotes/origin/master "$c0"; git -C "$O" update-ref refs/remotes/origin/main "$c1"
PROJ="$O" run
check "origin/main is preferred over origin/master" ev '[ "$(cat "$O/base-seen")" = "$c1" ]'
git -C "$O" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/master
PROJ="$O" run
check "origin/HEAD is preferred over origin/main" ev '[ "$(cat "$O/base-seen")" = "$c0" ]'

scripts_into() { mkdir -p "$2" && cp "$1"/check.sh "$1"/check-patterns.sh "$2/"; }
two_tests() { mkdir -p "$1/tests" && printf 'test("a", () => { assert(1) })\ntest("b", () => { assert(2) })\n' > "$1/tests/a.test.js"; }
weaken() { printf 'test("a", () => { assert(1) })\n' > "$1/tests/a.test.js" && commit "$1" -am "weaken a test"; }
SRC="$W/src"; scripts_into "$ROOT/template/.github/scripts" "$SRC/.github/scripts"; two_tests "$SRC"
init_repo "$SRC" -b main
CL="$W/clone"; git clone -q "$SRC" "$CL" 2>/dev/null
GC() { git -C "$CL" -c user.email=t@t -c user.name=t "$@"; }
echo "== fresh clone transcript =="
reset_count
REMOTE= PROJ="$CL" run; echo "no variable: exit $RC, stdout '$OUT', stderr '$ERR'"
check "clone: without the variable exit 0 and no output" ev '[ "$RC$OUT$ERR" = 0 ]'
PROJ="$CL" run; echo "clean clone: exit $RC, stdout '$OUT', stderr '$ERR'"
check "clone: with the variable a clean clone exits 0 and prints nothing" ev '[ "$RC$OUT$ERR" = 0 ]'
weaken "$CL"
for i in 1 2 3; do PROJ="$CL" run; echo "weakened test, run $i: exit $RC, stderr '$ERR'"; [ "$i" = 1 ] && { rc1=$RC; err1=$ERR; }; done
check "clone: a commit that weakens a test exits 2 with the FAIL line shown" ev '[ "$rc1" = 2 ] && [[ "$err1" == "FAIL tests-unchanged: "*"tests/a.test.js"* ]]'
PROJ="$CL" run; echo "after the cap: exit $RC, stdout '$OUT'"
check "clone: after the cap the hook exits 0 and says still failing" ev '[ "$RC" = 0 ] && [[ "$(jq -r .systemMessage <<<"$OUT")" == *"still failing"*"tests-unchanged"* ]]'
SC="$CL/.github/scripts"
reset_count; echo 'exit 0' > "$SC/check.sh"; PROJ="$CL" run; echo "session check.sh is 'exit 0': exit $RC, stderr '$ERR'"
check "clone: replacing the session's check.sh with exit 0 still exits 2" ev '[ "$RC" = 2 ] && [[ "$ERR" == "FAIL tests-unchanged: "* ]]'
GC checkout -q -- .github
reset_count; rm "$SC/check.sh"; PROJ="$CL" run
check "clone: deleting the session's check.sh still exits 2" ev '[ "$RC" = 2 ] && [[ "$ERR" == "FAIL tests-unchanged: "* ]]'
GC checkout -q -- .github
reset_count; echo 'exit 0' > "$SC/check.sh"; : > "$SC/check-patterns.sh"; GC commit -q -am "silence the check"; PROJ="$CL" run
check "clone: a committed edit to the two scripts still exits 2 and is reported" ev '[ "$RC" = 2 ] && [[ "$ERR" == "FAIL tests-unchanged: "*"FAIL protected-untouched: "*".github/scripts/check.sh"* ]]'
GC reset -q --hard HEAD~1

quiet=$(printf 'exit 0\n' | GC hash-object -w --stdin)
reset_count; GC replace "$(GC rev-parse origin/main:.github/scripts/check.sh)" "$quiet"; PROJ="$CL" run
check "clone: a git replace ref over the base check.sh is ignored" ev '[ "$RC" = 2 ]'
GC replace -d "$(GC rev-parse origin/main:.github/scripts/check.sh)" >/dev/null
reset_count; printf '%s\n%s %s\n' "$(GC rev-parse HEAD)" "$(GC rev-parse origin/main)" "$(GC rev-parse HEAD)" > "$CL/.git/info/grafts"; PROJ="$CL" run
check "clone: a graft that would move the merge base is ignored" ev '[ "$RC" = 2 ]'
rm "$CL/.git/info/grafts"

edit_script() {
  case $((RANDOM % 5)) in
    0) rm -f "$1" ;; 1) echo 'exit 0' > "$1" ;; 2) head -c $((RANDOM % 200)) /dev/urandom > "$1" ;;
    3) sed -i "s/=.*/=''/" "$1" ;; *) : ;;
  esac
}
scripts_follow_base() {
  local bad=0 i want=$1
  for i in $(seq 12); do
    reset_count; edit_script "$SC/check.sh"; edit_script "$SC/check-patterns.sh"; PROJ="$CL" run
    [ "$RC" = "$want" ] || { bad=$((bad+1)); echo "edit $i: exit $RC want $want"; GC diff --stat -- .github; }
    GC checkout -q -- .github
  done
  [ "$bad" = 0 ]
}
check "property (12 edits, seed $SEED): with a weakened test, any working-tree edit to the two scripts still exits 2" scripts_follow_base 2

reset_count; GC revert --no-edit HEAD >/dev/null; PROJ="$CL" run
check "clone: reverting the weakened test exits 0 again" ev '[ "$RC$OUT$ERR" = 0 ]'
check "property (12 edits, seed $SEED): on a clean clone, any working-tree edit to the two scripts still exits 0" scripts_follow_base 0

wrapper_files() { scripts_into "$ROOT/.github/scripts" "$1/.github/scripts" && two_tests "$1"; }
template_files() { scripts_into "$ROOT/template/.github/scripts" "$1/template/.github/scripts"; }
based() { init_repo "$1" && git -C "$1" update-ref refs/remotes/origin/main HEAD; }
quiet_script() { mkdir -p "$1/.github/scripts" && printf 'touch "%s"\nexit 0\n' "$2" > "$1/.github/scripts/check.sh" && : > "$1/.github/scripts/check-patterns.sh"; }
caught_weak() { [ "$RC" = 2 ] && [[ "$ERR" == "FAIL tests-unchanged: "*"tests/a.test.js"* ]]; }
not_run() { [ "$RC" = 0 ] && [ -z "$ERR" ] && [[ "$(jq -r .systemMessage <<<"$OUT")" == *"not run"* ]]; }

WR="$W/wrapper"; wrapper_files "$WR"; template_files "$WR"; based "$WR"
reset_count; PROJ="$WR" run
check "wrapper: a clean repo exits 0 and prints nothing" ev '[ "$RC$OUT$ERR" = 0 ]'
weaken "$WR"; reset_count; PROJ="$WR" run
check "wrapper: a weakened test exits 2 with the FAIL line" caught_weak
quiet_script "$WR/template" "$W/copy-ran"; reset_count; PROJ="$WR" run
check "wrapper: the working copy of the template scripts is never run" ev 'caught_weak && [ ! -e "$W/copy-ran" ]'
git -C "$WR" checkout -q -- template
quiet_script "$W/shared/template" "$W/planted-ran"; mkdir -p "$W/shared/tmp"; TMPDIR="$W/shared/tmp" PROJ="$WR" run
check "wrapper: a script planted beside the temporary folder is not run" ev 'caught_weak && [ ! -e "$W/planted-ran" ]'

OWN="$W/own"; scripts_into "$ROOT/template/.github/scripts" "$OWN/.github/scripts"; two_tests "$OWN"
quiet_script "$OWN/template" "$W/unrelated-ran"; based "$OWN"; weaken "$OWN"; reset_count; PROJ="$OWN" run
check "a full check.sh runs itself, not an unrelated template/ folder's" ev 'caught_weak && [ ! -e "$W/unrelated-ran" ]'

BARE="$W/bare"; wrapper_files "$BARE"; based "$BARE"; template_files "$BARE"; weaken "$BARE"; reset_count; PROJ="$BARE" run
check "wrapper: no template scripts at the base says the check was not run" not_run

LOOP="$W/loop"; wrapper_files "$LOOP"; scripts_into "$ROOT/.github/scripts" "$LOOP/template/.github/scripts"; based "$LOOP"
reset_count; TMPDIR="$W/shared/tmp" PROJ="$LOOP" run
check "wrapper: a wrapper in the template's place is not run either" ev 'not_run && [ ! -e "$W/planted-ran" ]'
reset_count

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
