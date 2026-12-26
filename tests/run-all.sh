#!/usr/bin/env bash
set -u
shard=''; count=1
if [ -n "${ARMATURE_SHARD+set}" ]; then
  [[ $ARMATURE_SHARD =~ ^([1-9][0-9]{0,2})/([1-9][0-9]{0,2})$ ]] && [ "${BASH_REMATCH[1]}" -le "${BASH_REMATCH[2]}" ] ||
    { echo "ARMATURE_SHARD must be <i>/<n> with 1 <= i <= n, got '$ARMATURE_SHARD'" >&2; exit 2; }
  shard=${BASH_REMATCH[1]}; count=${BASH_REMATCH[2]}
fi
split=' install root_upgrade '
part_var() { echo "ARMATURE_$(tr a-z A-Z <<<"$1")_PART"; }
unset ARMATURE_SHARD
for t in $split; do unset "$(part_var "$t")"; done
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
    install:1) echo 241 ;; install:2) echo 197 ;; root_upgrade:2) echo 179 ;; active_security) echo 171 ;;
    fsm) echo 132 ;; replay) echo 127 ;; ci) echo 99 ;; root_upgrade:1) echo 93 ;; harness_guard) echo 87 ;; pr_check) echo 73 ;; sre) echo 69 ;;
    cap_setup) echo 59 ;; template) echo 42 ;; autonomous) echo 40 ;; hooks) echo 38 ;; spend|close_feature) echo 29 ;; merge_main) echo 49 ;; rag_install) echo 28 ;;
    check_patterns|hillclimb_state) echo 27 ;; capabilities) echo 24 ;; split|cloud_check) echo 14 ;; benchmark_pilot) echo 13 ;;
    autonomous_check) echo 11 ;; dup_blocks|mine_tasks) echo 9 ;; security_checks) echo 8 ;; *) echo 5 ;;
  esac
}
units=()
for t in "${tests[@]}"; do
  if [ -n "$shard" ] && [[ $split == *" $t "* ]]; then units+=("$t:1" "$t:2"); else units+=("$t"); fi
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
  else echo "FAIL $u"; tail -20 <<<"$out"; failed+=("$u"); fi
done
if [ -z "$shard" ] || [ "$shard" = 1 ]; then
  if bash scripts/comment-ratchet.sh >/dev/null 2>&1; then echo "ok   comment ratchet"; else echo "FAIL comment ratchet"; failed+=(comment-ratchet); fi
fi
[ "${#failed[@]}" -eq 0 ] || { echo "failed: ${failed[*]}"; exit 1; }
