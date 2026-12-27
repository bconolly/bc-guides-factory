#!/usr/bin/env bash
set -u
shard=''; count=1
if [ -n "${ARMATURE_SHARD+set}" ]; then
  [[ $ARMATURE_SHARD =~ ^([1-9][0-9]{0,2})/([1-9][0-9]{0,2})$ ]] && [ "${BASH_REMATCH[1]}" -le "${BASH_REMATCH[2]}" ] ||
    { echo "ARMATURE_SHARD must be <i>/<n> with 1 <= i <= n, got '$ARMATURE_SHARD'" >&2; exit 2; }
  shard=${BASH_REMATCH[1]}; count=${BASH_REMATCH[2]}
fi
split=' install:3 root_upgrade:2 '
part_var() { echo "ARMATURE_$(tr a-z A-Z <<<"$1")_PART"; }
unset ARMATURE_SHARD
for s in $split; do unset "$(part_var "${s%:*}")"; done
cd "$(dirname "$0")/.."
tests=(install install_parity template hooks ci security_checks rag_install capabilities active_security active_security_pentest
  comment_ratchet autonomous autonomous_settings autonomous_check benchmark_evals benchmark_hidden benchmark_prepare
  benchmark_bookkeeping benchmark_pilot benchmark_guide harness_guard dup_blocks replay spend ask cap_setup mine_tasks split hillclimb_state check_patterns pr_check
  parallel_items
  doctor
  fsm cloud_check root_upgrade sre close_feature two_features overlap merge_main)
skip_note() {
  local var job
  case $1 in
    fsm) var=ARMATURE_SKIP_FSM; job=fsm ;;
    harness_guard) var=ARMATURE_SKIP_GUARD; job=bash ;;
    *) return 1 ;;
  esac
  [ "${!var:-}" = 1 ] && echo "skip $1: $var=1, so it must be run on its own (CI: the $job job in .github/workflows/test.yml)"
}
weight() {
  case $1 in
    install:3) echo 247 ;; replay) echo 237 ;; install:2) echo 224 ;; root_upgrade:2) echo 215 ;; active_security) echo 211 ;;
    install:1) echo 183 ;; fsm) echo 132 ;; ci) echo 112 ;; root_upgrade:1) echo 110 ;; harness_guard) echo 87 ;;
    pr_check) echo 79 ;; sre) echo 65 ;; cap_setup) echo 63 ;; overlap) echo 62 ;; merge_main) echo 52 ;; template) echo 46 ;; autonomous|hooks) echo 45 ;;
    close_feature) echo 31 ;; rag_install|doctor) echo 28 ;; hillclimb_state) echo 26 ;; capabilities|check_patterns) echo 25 ;;
    spend) echo 24 ;; benchmark_pilot) echo 17 ;; split) echo 15 ;; cloud_check) echo 13 ;; mine_tasks|dup_blocks) echo 11 ;;
    autonomous_check|security_checks) echo 8 ;; install_parity|benchmark_prepare|autonomous_settings) echo 5 ;; *) echo 3 ;;
  esac
}
units=()
for t in "${tests[@]}"; do
  if [ -n "$shard" ] && [[ $split =~ " $t:"([2-9])" " ]]; then
    for ((p = 1; p <= BASH_REMATCH[1]; p++)); do units+=("$t:$p"); done
  else units+=("$t"); fi
done
mine=' '
if [ -n "$shard" ]; then
  mine+=$(for u in "${units[@]}"; do skip_note "$u" >/dev/null || echo "$(weight "$u") $u"; done | sort -s -k1,1nr |
    awk -v n="$count" -v i="$shard" '{ m = 1; for (k = 2; k <= n; k++) if (load[k] + 0 < load[m] + 0) m = k; load[m] += $1; if (m == i) printf "%s ", $2 }')
  [ "$mine" != ' ' ] || { echo "shard $shard/$count has no suite to run: use fewer shards" >&2; exit 2; }
fi
failed=()
for u in "${units[@]}"; do
  if note=$(skip_note "$u"); then echo "$note"; continue; fi
  [ -z "$shard" ] || [[ $mine == *" $u "* ]] || continue
  t=${u%:*}; part=${u#"$t"}; part=${part#:}
  if out=$(${part:+env "$(part_var "$t")=$part"} bash "tests/${t}_test.sh" 2>&1); then echo "ok   $u: $(tail -1 <<<"$out")"
  else
    echo "FAIL $u"
    LC_ALL=C grep -a '^FAIL' <<<"$out" | LC_ALL=C tr -cd '\n\t -~'
    tail -20 <<<"$out"; failed+=("$u")
  fi
done
if [ -z "$shard" ] || [ "$shard" = 1 ]; then
  if bash scripts/comment-ratchet.sh >/dev/null 2>&1; then echo "ok   comment ratchet"; else echo "FAIL comment ratchet"; failed+=(comment-ratchet); fi
fi
[ "${#failed[@]}" -eq 0 ] || { echo "failed: ${failed[*]}"; exit 1; }
