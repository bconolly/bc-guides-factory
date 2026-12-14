#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G="$ROOT/capabilities/benchmark/RUN-GUIDE.md"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
has() { grep -qF -- "$2" "$1" || { echo "$1 lacks: $2"; return 1; }; }
has_all() { local f="$1" t; shift; for t in "$@"; do has "$f" "$t" || return 1; done; }

check "the run guide exists" test -f "$G"
check "the guide says not to run until BC approves" has_all "$G" "Do not run any of this until BC approves"
check "the guide lists the prerequisites" has_all "$G" "claude" "jq" "cargo" "bwrap" "git" "throwaway machine"
check "the guide covers the clone, the pinned commit and the licence position" has_all "$G" "Aider-AI/polyglot-benchmark" "commit=" "no stated licence" "nothing is vendored" "never commit the clone"
check "the guide gives the prepare and denial-check steps" has_all "$G" "prepare.sh" "--hidden-out" "cat" "must be refused"
check "the guide gives the A\$ arithmetic" has_all "$G" 'A$10' "1.51" 'US$6.6225' 'US$4.6357' 'US$0.5794' "4 tasks x 2 arms"
check "the guide gives the runner and the blind reading steps" has_all "$G" "run-pilot.sh" "--approved-by-owner" "bookkeeping.sh shuffle" "bookkeeping.sh report" "bookkeeping.sh unblind"
check "the guide carries the result labels" has_all "$G" "pilot, not proof" "gate pre-satisfied"
check "the guide says arm B depends on the unproven autonomous add-on and to read a failure as possibly the runner's" has_all "$G" "capabilities/autonomous/" "unproven until BC's real RustTest run" "runner exit code" "possibly the runner's"
check "the guide has an unproven list" has_all "$G" "What is unproven" "denyRead" "model flag"
check "the guide's figures match what bookkeeping.sh plan prints with the defaults" bash -c 'out=$(bash "$1" plan 2>&1); for kv in total_usd=6.6225 spend_target_usd=4.6357 per_run_budget_usd=0.5794 runs=8; do case "$out" in *"$kv"*) ;; *) echo "plan lacks $kv"; exit 1;; esac; done' _ "$ROOT/capabilities/benchmark/bookkeeping.sh"
check "the benchmark README links the guide" has "$ROOT/capabilities/benchmark/README.md" "RUN-GUIDE.md"
check "the benchmark and autonomous READMEs say setsid is required and where it comes from" bash -c 'for f in benchmark autonomous; do grep -q "needs\? \`setsid\`" "$1/capabilities/$f/README.md" && grep -q "util-linux" "$1/capabilities/$f/README.md" || exit 1; done' _ "$ROOT"
check "the benchmark folder holds the guide" test -f "$ROOT/capabilities/benchmark/RUN-GUIDE.md"
check "the guide says srt 0.0.83 fails on Ubuntu 26.04, the cause is unproven, and not to bypass the sandbox" has_all "$G" "Ubuntu 26.04" "0.0.83" "setgroups" "not proven" "ubuntu-24.04" "do not bypass the sandbox" "--grade-unsandboxed" "ARMATURE_SANDBOX=none"
check "the sandbox errors point at that guide section" bash -c 'for f in _lib/sandbox.sh benchmark/run-pilot.sh benchmark/replay.sh; do grep -q "RUN-GUIDE.md, section 1" "$1/capabilities/$f" || exit 1; done' _ "$ROOT"
check "the guide uses no em dash" bash -c '! grep -q "—" "$1"' _ "$G"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
