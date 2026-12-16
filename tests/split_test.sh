#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SPLIT="$ROOT/capabilities/benchmark/split.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh"
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
split() { bash "$SPLIT" "$@" 2>"$W/err"; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>"$W/err"; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/err"; return 1; }; }
set_of() { awk -F'\t' -v id="$2" '$1==id{print $2}' <<<"$1"; }

out=$(split ET-1 ET-2 ET-3 ET-4 ET-6)
check "ET-1 is validation (sha256 bucket 76)" [ "$(set_of "$out" ET-1)" = validation ]
check "ET-2 is train (bucket 27)" [ "$(set_of "$out" ET-2)" = train ]
check "ET-3 is validation (bucket 71)" [ "$(set_of "$out" ET-3)" = validation ]
check "ET-4 is test (bucket 98)" [ "$(set_of "$out" ET-4)" = test ]
check "ET-6 is train (bucket 58)" [ "$(set_of "$out" ET-6)" = train ]
check "each line is id TAB set, sorted by id" bash -c '[ "$1" = "$(printf "ET-1\tvalidation\nET-2\ttrain\nET-3\tvalidation\nET-4\ttest\nET-6\ttrain\n" | head -5)" ]' _ "$(head -5 <<<"$out")"
check "with no arguments the ids come from the replay folder" bash -c '[ "$(cut -f1 <<<"$1" | head -3 | paste -sd,)" = "ET-1,ET-2,ET-3" ]' _ "$(split)"
check "a bad id exits 2" rc_is 2 bash "$SPLIT" 'ET 1'
check "an id with a slash exits 2" rc_is 2 bash "$SPLIT" ../x
check "an unknown option exits 2" rc_is 2 bash "$SPLIT" --bogus
check "the note appears under 20 tasks, on stderr" bash -c 'split_err=$(bash "$1" ET-1 ET-2 2>&1 >/dev/null); [ "$split_err" = "NOTE: fewer than 20 tasks: too small for a holdout; scores will be unsteady" ]' _ "$SPLIT"
many=(); for ((i=1; i<=20; i++)); do many+=("ET-$i"); done
check "the note is absent at 20 tasks" bash -c '[ -z "$(bash "$1" "${@:2}" 2>&1 >/dev/null)" ]' _ "$SPLIT" "${many[@]}"
check "the script writes nothing and makes no network or model call" bash -c '! grep -Eq "curl|wget|claude|ssh|git (fetch|pull|push|clone)|mktemp| > *[^&/ ]" "$1"' _ "$SPLIT"

seed_rng 20261216
cases=40; cover_bad=0; moved=0; order_bad=0
for ((i=0; i<cases; i++)); do
  ids=(); n=$((RANDOM % 30 + 1))
  for ((j=0; j<n; j++)); do ids+=("ET-$((RANDOM % 500))"); done
  mapfile -t ids < <(printf '%s\n' "${ids[@]}" | sort -u)
  out=$(split "${ids[@]}")
  [ "$(cut -f1 <<<"$out" | grep -vc '^NOTE')" = "${#ids[@]}" ] || cover_bad=$((cover_bad+1))
  [ "$(for s in train validation test; do awk -F'\t' -v s=$s '$2==s{print $1}' <<<"$out"; done | sort | paste -sd,)" = "$(printf '%s\n' "${ids[@]}" | sort | paste -sd,)" ] || cover_bad=$((cover_bad+1))
  other="ET-$((RANDOM % 500))"
  for id in "${ids[@]}"; do
    [ "$(set_of "$(split "$id")" "$id")" = "$(set_of "$out" "$id")" ] || moved=$((moved+1))
  done
  [ "$(set_of "$(split "${ids[@]}" "$other")" "${ids[0]}")" = "$(set_of "$out" "${ids[0]}")" ] || moved=$((moved+1))
  mapfile -t shuf < <(printf '%s\n' "${ids[@]}" | awk 'BEGIN{srand('"$RANDOM"')}{print rand() "\t" $0}' | sort | cut -f2)
  [ "$(split "${shuf[@]}")" = "$out" ] || order_bad=$((order_bad+1))
done
check "property ($cases lists): the three sets are disjoint and cover every id" [ "$cover_bad" = 0 ]
check "property ($cases lists): an id's set is the same alone, with other ids added" [ "$moved" = 0 ]
check "property ($cases lists): shuffled input order gives the same lines" [ "$order_bad" = 0 ]

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
