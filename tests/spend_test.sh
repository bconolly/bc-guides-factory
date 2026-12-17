#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPLAY="$ROOT/capabilities/benchmark/replay.sh"
LIMITS="$ROOT/capabilities/benchmark/replay/limits.env"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }
said() { grep -qF -- "$1" "$W/out" || { echo "output lacks: $1"; cat "$W/out"; return 1; }; }

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
source "$ROOT/capabilities/_lib/spend.sh"
L="$W/spend.tsv"
row() { printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$@"; }
sum() { spend_summary "$L" "$1"; }

check "limits.env holds the one limit and the arm count" bash -c 'grep -qx "TOTAL_AUD=50" "$1" && grep -qx "ARMS=2" "$1"' _ "$LIMITS"
check "the target fraction is 0.7" test "$SPEND_TARGET_FRACTION" = 0.7
check "allowance: A\$25 share, rate 1.5, 6 runs" bash -c 'source "$1"; [ "$(spend_show "$(spend_allowance 25 1.5 6)")" = 1.9444 ]' _ "$ROOT/capabilities/_lib/spend.sh"
check "spend_check passes under the target" rc_is 0 spend_check 10 2 25 1.5
check "spend_check passes exactly at the target" rc_is 0 spend_check 14.5 2 25 1.5
check "spend_check refuses past the target" rc_is 2 spend_check 14.6 2 25 1.5
check "  ...and says why" said "refused"
check "spend_check refuses once spent reaches the limit even with no reserve" rc_is 2 spend_check 25 0 25 1.5
check "spend_check refuses a non-number" rc_is 2 spend_check x 2 25 1.5

: > "$L"
check "an empty ledger has nothing spent" test "$(sum before)" = "0.000000 0.000000 0.000000"
row r1 before recorded 2 1 1.5 0.5 1.5 > "$L"
check "a recorded row counts its real cost at its own rate" test "$(sum before)" = "3.000000 3.000000 0.000000"
check "  ...and not in the other arm" test "$(sum after)" = "0.000000 3.000000 0.000000"
row r1 before recorded 2 1 2.5 0.5 1.5 > "$L"
check "overshoot is the largest cost above a cap" test "$(sum before)" = "4.500000 4.500000 0.500000"
row r2 before started 2 1 unknown unknown 2 >> "$L"
check "a started row counts its caps plus the overshoot" test "$(sum before)" = "$(awk 'BEGIN{printf "%.6f %.6f %.6f", 4.5+(3+1)*2, 4.5+(3+1)*2, 0.5}')"
row r3 after recorded 2 1 unknown 0.5 1.5 >> "$L"
check "an unknown cost counts at its cap plus the overshoot, the known part at cost" test "$(sum after)" = "$(awk 'BEGIN{printf "%.6f %.6f %.6f", (2.5+0.5)*1.5, 4.5+8+(2.5+0.5)*1.5, 0.5}')"
printf 'r9\tbefore\trecorded\t2\t1\n' > "$L"
check "a short row is refused" rc_is 2 spend_summary "$L" before
row r9 sideways recorded 2 1 1 1 1.5 > "$L"
check "an unknown arm in the ledger is refused" rc_is 2 spend_summary "$L" before
row r9 before recorded 2 1 abc 1 1.5 > "$L"
check "a cost that is neither a number nor unknown is refused" rc_is 2 spend_summary "$L" before
row r9 before recorded 2 1 1 1 1.5 > "$L"; row r9 before started 2 1 unknown unknown 1.5 >> "$L"
check "a run id twice in one arm is refused" rc_is 2 spend_summary "$L" before
check "an unknown arm argument is refused" rc_is 2 spend_summary "$L" middle

LIM="$W/limits.env"; printf 'TOTAL_AUD=50\nARMS=2\n' > "$LIM"
gate() { spend_gate "$L" "$LIM" "$@"; }
: > "$L"
check "limits are read as data" bash -c 'source "$1"; spend_limits "$2" && [ "$SPEND_TOTAL_AUD" = 50 ] && [ "$SPEND_ARMS" = 2 ]' _ "$ROOT/capabilities/_lib/spend.sh" "$LIM"
printf 'TOTAL_AUD=$(touch %s/pwn)\nARMS=2\n' "$W" > "$W/evil.env"
check "a limits file with code is refused and not run" bash -c 'source "$1"; ! spend_limits "$2" 2>/dev/null && [ ! -e "$3/pwn" ]' _ "$ROOT/capabilities/_lib/spend.sh" "$W/evil.env" "$W"
check "a run with room and caps inside the allowance passes" rc_is 0 gate before 1.5 1.5 1.5 6
check "a build cap above the allowance is refused" rc_is 2 gate before 3 0.5 1.5 6
check "  ...naming the allowance" said "allowance"
check "an audit cap above the allowance is refused" rc_is 2 gate before 0.5 3 1.5 6
check "a build cap above US\$5 is refused" rc_is 2 gate before 5.5 0.5 1.5 1
check "a zero cap is refused" rc_is 2 gate before 0 0.5 1.5 6
check "an unknown arm is refused" rc_is 2 gate middle 1 1 1.5 6
row r1 before recorded 3 1 10 1 1.5 > "$L"
check "a gate with the arm's room spent is refused" rc_is 2 gate before 3 0.5 1.5 3
check "the other arm still has its full share" rc_is 0 gate after 3 0.5 1.5 3
row r2 after recorded 3 1 3 1 1.5 >> "$L"; row r3 after started 3 1 unknown unknown 1.5 >> "$L"
check "a started row stops the next run in its arm" rc_is 2 gate after 3 0.5 1.5 3

row r4 after recorded 12 12 12 12 1.5 > "$L"
check "an arm with room is still refused once the other arm has taken the total past its target" rc_is 2 gate before 1 0.5 1.5 6
row r4 after recorded 20 20 20 20 1.5 > "$L"
check "  ...and once the total is reached" rc_is 2 gate before 1 0.5 1.5 6
check "start writes a started row with unknown costs" bash -c 'source "$1"; L="$2"; : > "$L"; spend_start "$L" r1 before 2 1 1.5 && [ "$(cat "$L")" = "$(printf "r1\tbefore\tstarted\t2\t1\tunknown\tunknown\t1.5")" ]' _ "$ROOT/capabilities/_lib/spend.sh" "$W/s1.tsv"
check "start refuses a rate outside the allowed range, as the gate does" bash -c 'source "$1"; L="$2"; : > "$L"; ! spend_start "$L" r1 before 2 1 99 2>/dev/null && ! spend_start "$L" r1 before 2 1 0.5 2>/dev/null && [ ! -s "$L" ]' _ "$ROOT/capabilities/_lib/spend.sh" "$W/s4.tsv"
check "starting the same run twice is refused" bash -c 'source "$1"; L="$2"; : > "$L"; spend_start "$L" r1 before 2 1 1.5 && ! spend_start "$L" r1 before 2 1 1.5 2>/dev/null' _ "$ROOT/capabilities/_lib/spend.sh" "$W/s2.tsv"
check "record turns the started row into a recorded one, in place" bash -c 'source "$1"; L="$2"; : > "$L"; spend_start "$L" r1 before 2 1 1.5 && spend_start "$L" r2 after 2 1 1.5 && spend_record "$L" r1 before 1.25 unknown && [ "$(sed -n 1p "$L")" = "$(printf "r1\tbefore\trecorded\t2\t1\t1.25\tunknown\t1.5")" ] && [ "$(wc -l < "$L")" = 2 ]' _ "$ROOT/capabilities/_lib/spend.sh" "$W/s3.tsv"
check "record without a started row is refused" bash -c 'source "$1"; L="$2"; : > "$L"; ! spend_record "$L" r1 before 1 1 2>/dev/null' _ "$ROOT/capabilities/_lib/spend.sh" "$W/s4.tsv"
check "record refuses a bad cost" bash -c 'source "$1"; L="$2"; : > "$L"; spend_start "$L" r1 before 2 1 1.5 && ! spend_record "$L" r1 before 1x 1 2>/dev/null' _ "$ROOT/capabilities/_lib/spend.sh" "$W/s5.tsv"
check "start refuses a run id with odd characters" bash -c 'source "$1"; L="$2"; : > "$L"; ! spend_start "$L" "r 1;x" before 2 1 1.5 2>/dev/null' _ "$ROOT/capabilities/_lib/spend.sh" "$W/s6.tsv"
MISS="$W/none.tsv"; SPENDLIB="$ROOT/capabilities/_lib/spend.sh"
check "the gate refuses a missing ledger" rc_is 2 spend_gate "$MISS" "$LIM" before 1 1 1.5 6
check "  ...naming spend_init" said "spend_init"
check "start refuses a missing ledger" rc_is 2 spend_start "$MISS" r1 before 2 1 1.5
check "  ...naming spend_init" said "spend_init"
check "the row lookup refuses a missing ledger" rc_is 2 spend_row_in "$MISS" r1 before
check "  ...naming spend_init" said "spend_init"
check "after spend_init the gate passes with nothing spent" bash -c 'source "$1"; spend_init "$2" && [ ! -s "$2" ] && spend_gate "$2" "$3" before 1 1 1.5 6' _ "$SPENDLIB" "$W/i1.tsv" "$LIM"
check "spend_init makes the ledger mode 0600" bash -c 'source "$1"; spend_init "$2" && [ "$(stat -c %a "$2")" = 600 ]' _ "$SPENDLIB" "$W/i2.tsv"
check "spend_init leaves an existing ledger's rows alone" bash -c 'source "$1"; printf "x\n" > "$2"; spend_init "$2" && [ "$(cat "$2")" = x ]' _ "$SPENDLIB" "$W/i3.tsv"
ln -s "$W/i1.tsv" "$W/link.tsv"
check "spend_init refuses a symlink" rc_is 2 spend_init "$W/link.tsv"
mkdir "$W/adir"
check "spend_init refuses a non-regular file" rc_is 2 spend_init "$W/adir"
check "a symlinked ledger is refused by the gate" rc_is 2 spend_gate "$W/link.tsv" "$LIM" before 1 1 1.5 6
check "spend_rate_ok accepts 1.2 and 2.0 and refuses 1.19 and 2.01" bash -c 'source "$1"; spend_rate_ok 1.2 && spend_rate_ok 2.0 && ! spend_rate_ok 1.19 && ! spend_rate_ok 2.01 && ! spend_rate_ok x' _ "$SPENDLIB"
: > "$L"
check "the gate refuses a rate outside the range" rc_is 2 gate before 0.5 0.5 3 6
check "spend_share divides the total by the arms" bash -c 'source "$1"; [ "$(spend_share 50 2)" = 25 ]' _ "$SPENDLIB"
check "the run id and number patterns are single constants" bash -c 'source "$1"; [[ a1.b =~ $SPEND_RUN_ID_RE ]] && ! [[ "a b" =~ $SPEND_RUN_ID_RE ]] && [[ 1.5 =~ $SPEND_NUM_RE ]] && ! [[ 1x =~ $SPEND_NUM_RE ]]' _ "$SPENDLIB"
check "set_costs leaves a private file" bash -c 'source "$1"; L="$2"; spend_init "$L"; spend_start "$L" r1 before 2 1 1.5 && spend_record "$L" r1 before 1 1 && [ "$(stat -c %a "$L")" = 600 ] && [ -z "$(ls "$2".* 2>/dev/null)" ]' _ "$SPENDLIB" "$W/i4.tsv"
check "spend_swap refuses a directory at the target and removes the temp file" bash -c 'source "$1"; mkdir "$2/tgt"; : > "$2/tmpf"; spend_swap "$2/tmpf" "$2/tgt"; rc=$?; [ "$rc" = 2 ] && [ ! -e "$2/tmpf" ] && [ -z "$(ls -A "$2/tgt")" ]' _ "$SPENDLIB" "$W"
check "spend_swap replaces a regular file" bash -c 'source "$1"; echo a > "$2/s1"; echo b > "$2/s2"; spend_swap "$2/s1" "$2/s2" && [ "$(cat "$2/s2")" = a ] && [ ! -e "$2/s1" ]' _ "$SPENDLIB" "$W"
check "the lock is taken once and released" bash -c 'source "$1"; spend_lock "$2" && ! spend_lock "$2" 2>/dev/null && spend_unlock "$2" && spend_lock "$2"' _ "$ROOT/capabilities/_lib/spend.sh" "$W/led.tsv"

check "replay.sh plan prints the allowance" rc_is 0 bash "$REPLAY" plan --aud-per-usd 1.5 --runs-planned 6
check "  ...for the arm's share of A\$25" said "arm_share_aud=25"
check "  ...at A\$17.5 spend target per arm" said "arm_target_aud=17.5"
check "  ...as US\$ per run" said "allowance_usd=1.9444"
check "plan refuses a missing rate" rc_is 2 bash "$REPLAY" plan --runs-planned 6
check "plan refuses zero runs" rc_is 2 bash "$REPLAY" plan --aud-per-usd 1.5 --runs-planned 0
check "plan refuses a rate outside 1.2 to 2" rc_is 2 bash "$REPLAY" plan --aud-per-usd 3 --runs-planned 6

SEED0="${SPEND_TEST_SEED:-$RANDOM}"; echo "SPEND_TEST_SEED=$SEED0"
gen() {
  local n=$((RANDOM % 15)) i arm st bcap acap bc ac rp b a
  : > "$L"
  for i in $(seq 1 $n); do
    arm=$([ $((RANDOM % 2)) = 0 ] && echo before || echo after)
    bcap=$((RANDOM % 370 + 30)); acap=$((RANDOM % 280 + 20)); rp=$((RANDOM % 61 + 130))
    st=recorded; [ $((RANDOM % 4)) != 0 ] || st=started
    bc=unknown; ac=unknown
    if [ $st = recorded ]; then
      [ $((RANDOM % 5)) = 0 ] || bc=$((RANDOM % (bcap + 40) + 1))
      [ $((RANDOM % 5)) = 0 ] || ac=$((RANDOM % (acap + 40) + 1))
    fi
    b=$bc; a=$ac
    [ "$bc" = unknown ] || b=$(awk -v c="$bc" 'BEGIN{printf "%.2f", c/100}')
    [ "$ac" = unknown ] || a=$(awk -v c="$ac" 'BEGIN{printf "%.2f", c/100}')
    row "r$i" "$arm" "$st" "$(awk -v c=$bcap 'BEGIN{printf "%.2f", c/100}')" "$(awk -v c=$acap 'BEGIN{printf "%.2f", c/100}')" "$b" "$a" "$(awk -v c=$rp 'BEGIN{printf "%.2f", c/100}')" >> "$L"
  done
}
oracle() {
  local arm="$1" ov=0 line r a st bcap acap bc ac rp arm_u=0 tot_u=0 b c
  while IFS=$'\t' read -r r a st bcap acap bc ac rp; do
    for c in "$bcap:$bc" "$acap:$ac"; do
      [ "${c#*:}" = unknown ] || { b=$(cents "${c#*:}"); [ $(( b - $(cents "${c%%:*}") )) -le "$ov" ] || ov=$(( b - $(cents "${c%%:*}") )); }
    done
  done < "$L"
  while IFS=$'\t' read -r r a st bcap acap bc ac rp; do
    b=$([ "$bc" = unknown ] && echo $(( $(cents "$bcap") + ov )) || cents "$bc")
    c=$([ "$ac" = unknown ] && echo $(( $(cents "$acap") + ov )) || cents "$ac")
    line=$(( (b + c) * $(cents "$rp") ))
    tot_u=$((tot_u + line)); [ "$a" != "$arm" ] || arm_u=$((arm_u + line))
  done < "$L"
  echo "$arm_u $tot_u $ov"
}
cents() { awk -v x="$1" 'BEGIN{printf "%d", x*100+0.5}'; }
prop_gate() {
  local seed="$1" arm bcap acap rp o arm_u tot_u ov res rate rc
  RANDOM=$seed; gen
  arm=$([ $((RANDOM % 2)) = 0 ] && echo before || echo after)
  bcap=$((RANDOM % 120 + 10)); acap=$((RANDOM % 80 + 10)); rp=$((RANDOM % 61 + 130))
  rate=$(awk -v c=$rp 'BEGIN{printf "%.2f", c/100}')
  read -r arm_u tot_u ov <<<"$(oracle "$arm")"
  res=$(( (bcap + acap + ov) * rp ))
  gate "$arm" "$(awk -v c=$bcap 'BEGIN{printf "%.2f", c/100}')" "$(awk -v c=$acap 'BEGIN{printf "%.2f", c/100}')" "$rate" 6 >"$W/prop.out" 2>&1; rc=$?
  if [ "$rc" = 0 ]; then
    [ $((arm_u + res)) -le 175000 ] || { echo "seed $seed: allowed past the arm's share x 0.7"; cat "$L"; return 1; }
    [ $((tot_u + res)) -lt 500000 ] || { echo "seed $seed: allowed once the total was reached"; cat "$L"; return 1; }
    echo allowed >> "$W/prop.tally"
  else
    echo refused >> "$W/prop.tally"
  fi
  [ "$tot_u" -lt 500000 ] || [ "$rc" != 0 ] || { echo "seed $seed: allowed with the total reached"; return 1; }
  [ "$(sum "$arm" | cut -d' ' -f1)" = "$(awk -v u=$arm_u 'BEGIN{printf "%.6f", u/10000}')" ] || { echo "seed $seed: summary differs from the oracle: $(sum "$arm") vs $arm_u"; cat "$L"; return 1; }
}
prop_order() {
  local seed="$1" arm before after rc1 rc2
  RANDOM=$seed; gen
  before=$(sum before; sum after; gate before 1.5 1.5 1.5 6 >/dev/null 2>&1; echo $?)
  awk -v s="$seed" 'BEGIN{srand(s)} {printf "%.9f\t%s\n", rand(), $0}' "$L" | sort -n | cut -f2- > "$L.shuf"; mv "$L.shuf" "$L"
  after=$(sum before; sum after; gate before 1.5 1.5 1.5 6 >/dev/null 2>&1; echo $?)
  [ "$before" = "$after" ] || { echo "seed $seed: row order changed the result: $before | $after"; return 1; }
}
prop_monotone() {
  local seed="$1" arm st b0 b1 t0 t1 bcap acap bc ac rate refused_before=0 refused_after=0
  RANDOM=$seed; gen
  arm=$([ $((RANDOM % 2)) = 0 ] && echo before || echo after)
  st=started; [ $((RANDOM % 2)) = 0 ] || st=recorded
  bcap=$((RANDOM % 4 + 1)); acap=$((RANDOM % 3 + 1))
  rate=$(awk -v c=$((RANDOM % 81 + 120)) 'BEGIN{printf "%.2f", c/100}')
  bc=unknown; ac=unknown
  if [ $st = recorded ]; then
    [ $((RANDOM % 3)) = 0 ] || bc="$((RANDOM % 9)).50"
    [ $((RANDOM % 3)) = 0 ] || ac="$((RANDOM % 9)).25"
  fi
  b0=$(sum "$arm" | cut -d' ' -f1); t0=$(sum after | cut -d' ' -f2)
  gate "$arm" 1 1 1.5 6 >/dev/null 2>&1 || refused_before=1
  row rX "$arm" "$st" "$bcap" "$acap" "$bc" "$ac" "$rate" >> "$L"
  b1=$(sum "$arm" | cut -d' ' -f1); t1=$(sum after | cut -d' ' -f2)
  gate "$arm" 1 1 1.5 6 >/dev/null 2>&1 || refused_after=1
  awk -v a="$b0" -v b="$b1" -v c="$t0" -v d="$t1" 'BEGIN{exit !(b >= a && d >= c)}' || { echo "seed $seed: a new row lowered the spend: $b0 -> $b1, $t0 -> $t1"; return 1; }
  [ "$refused_before" = 0 ] || [ "$refused_after" = 1 ] || { echo "seed $seed: a gate that refused now passes after a row was added"; cat "$L"; return 1; }
  if [ $st = started ]; then
    awk -v a="$b0" -v b="$b1" -v cap="$bcap" -v cap2="$acap" -v r="$rate" 'BEGIN{exit !(b - a >= (cap + cap2) * r - 0.000001)}' || { echo "seed $seed: a started row counted below its caps: $b0 -> $b1"; return 1; }
  fi
}
prop_all() {
  local k s; : > "$W/prop.tally"
  for k in $(seq 0 59); do
    s=$((SEED0 + k * 7))
    prop_gate "$s" || { echo "failing seed base: SPEND_TEST_SEED=$SEED0"; return 1; }
    prop_order "$s" || { echo "failing seed base: SPEND_TEST_SEED=$SEED0"; return 1; }
    prop_monotone "$s" || { echo "failing seed base: SPEND_TEST_SEED=$SEED0"; return 1; }
  done
  grep -q allowed "$W/prop.tally" && grep -q refused "$W/prop.tally" || { echo "generator never produced both outcomes (seed $SEED0)"; return 1; }
}
check "property: never past the arm share x 0.7 or the total; order never matters; rows never lower spend; unknown rows count at caps (60 seeds from $SEED0)" prop_all

echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
