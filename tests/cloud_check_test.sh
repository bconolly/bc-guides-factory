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

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
