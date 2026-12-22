#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.."
tests=(install install_parity template hooks ci security_checks rag_install capabilities active_security active_security_pentest
  comment_ratchet autonomous autonomous_settings autonomous_check benchmark_evals benchmark_hidden benchmark_prepare
  benchmark_bookkeeping benchmark_pilot benchmark_guide harness_guard dup_blocks replay spend ask cap_setup mine_tasks split hillclimb_state check_patterns pr_check
  fsm cloud_check root_upgrade)
failed=()
for t in "${tests[@]}"; do
  if [ "$t" = fsm ] && [ "${ARMATURE_SKIP_FSM:-}" = 1 ]; then echo "skip fsm: ARMATURE_SKIP_FSM=1, so it must be run on its own (CI: the fsm job in .github/workflows/test.yml)"; continue; fi
  if out=$(bash "tests/${t}_test.sh" 2>&1); then echo "ok   $t: $(tail -1 <<<"$out")"
  else echo "FAIL $t"; tail -20 <<<"$out"; failed+=("$t"); fi
done
if bash scripts/comment-ratchet.sh >/dev/null 2>&1; then echo "ok   comment ratchet"; else echo "FAIL comment ratchet"; failed+=(comment-ratchet); fi
[ "${#failed[@]}" -eq 0 ] || { echo "failed: ${failed[*]}"; exit 1; }
