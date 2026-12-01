#!/usr/bin/env bash
set -uo pipefail
umask 077
HERE="$(cd "$(dirname "$0")" && pwd)"
approved=0; grade_unsandboxed=0; prepared=""; hidden_out=""; source_dir=""; factory=""; results=""; work=""; model=""; run=""
manifest="$HERE/tasks.txt"; ceiling=10; rate=1.51; turns=40; timeout_secs=1800; grade_secs=300
BK="$HERE/bookkeeping.sh"
UNSHARE="${ARMATURE_BENCH_UNSHARE:-unshare}"
BWRAP="${ARMATURE_BENCH_BWRAP:-bwrap}"
gdir=""; sandbox=""

die() { echo "refused: $1" >&2; exit 2; }
int() { [[ "$1" =~ ^[0-9]+$ ]]; }
gi() { git -c core.fsmonitor=false -c core.hooksPath=/dev/null -c user.name=benchmark -c user.email=benchmark@invalid -c commit.gpgsign=false -C "$project" "$@"; }
cleanup() { if [ -n "$gdir" ]; then rm -rf -- "$gdir"; fi; }
trap cleanup EXIT

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in --approved-by-owner) approved=1; shift; continue ;; --grade-unsandboxed) grade_unsandboxed=1; shift; continue ;; esac
    [ $# -ge 2 ] || die "$1 needs a value"
    case "$1" in
      --prepared) prepared="$2" ;; --hidden-out) hidden_out="$2" ;; --source) source_dir="$2" ;; --factory) factory="$2" ;;
      --results-dir) results="$2" ;; --work-dir) work="$2" ;; --model) model="$2" ;; --run) run="$2" ;;
      --manifest) manifest="$2" ;; --ceiling-aud) ceiling="$2" ;; --rate) rate="$2" ;;
      --max-turns) turns="$2" ;; --timeout-secs) timeout_secs="$2" ;;
      *) die "unknown option $1" ;;
    esac
    shift 2
  done
}

abs() { case "$1" in /*) printf '%s\n' "$1" ;; *) printf '%s\n' "$PWD/$1" ;; esac; }

check_args() {
  [ "$approved" = 1 ] || die "--approved-by-owner is required. This runner spends money and never starts on its own"
  local v
  for v in prepared hidden_out source_dir factory results work model run; do
    [ -n "${!v}" ] || die "--${v//_/-} is required"
  done
  [[ "$model" =~ ^[A-Za-z0-9._:-]+$ ]] || die "--model has odd characters"
  [[ "$run" =~ ^r[0-9]{2}$ ]] || die "--run must look like r01"
  int "$turns" && int "$timeout_secs" || die "--max-turns and --timeout-secs must be whole numbers"
  for v in prepared hidden_out source_dir factory results; do [ -d "${!v}" ] || die "not a folder: ${!v}"; done
  prepared=$(cd "$prepared" && pwd -P); hidden_out=$(cd "$hidden_out" && pwd -P); source_dir=$(cd "$source_dir" && pwd -P)
  factory=$(cd "$factory" && pwd -P); results=$(cd "$results" && pwd -P)
  work=$(abs "$work")
  [ -d "$(dirname "$work")" ] || die "the parent of --work-dir must exist"
  work="$(cd "$(dirname "$work")" && pwd -P)/$(basename "$work")"
  for v in prepared hidden_out source_dir factory results work; do
    [[ "${!v}" =~ ^[A-Za-z0-9._/-]+$ ]] || die "$v is not a plain path (letters, digits, . _ / - only): ${!v}"
  done
  case "$work/" in "$prepared"/*|"$hidden_out"/*|"$source_dir"/*|"$results"/*) die "--work-dir must be outside the prepared, hidden, source and results folders" ;; esac
  [ -f "$factory/capabilities/autonomous/run.sh" ] && [ -f "$factory/install.sh" ] || die "--factory has no capabilities/autonomous/run.sh and install.sh"
  command -v jq >/dev/null || die "jq is required"
  [ -f "$results/order.txt" ] && [ -f "$results/key.txt" ] || die "--results-dir has no order.txt and key.txt"
  task=$(awk -v r="$run" '$1 == r {print $2}' "$results/order.txt")
  arm=$(awk -v r="$run" '$1 == r {print $2}' "$results/key.txt")
  [ -n "$task" ] && [ -n "$arm" ] || die "run id is not in the order: $run"
  [[ "$task" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "task name is not a plain lower-case slug: $task"
  [ -d "$prepared/builder/$task" ] || die "no builder folder for $task under --prepared"
}

pick_sandbox() {
  if command -v "$BWRAP" >/dev/null 2>&1 && "$BWRAP" --unshare-all --die-with-parent --ro-bind / / --dev /dev --proc /proc true >/dev/null 2>&1; then
    sandbox=bwrap
  elif [ "$grade_unsandboxed" = 1 ]; then
    if command -v "$UNSHARE" >/dev/null 2>&1 && "$UNSHARE" -rn true >/dev/null 2>&1; then sandbox=unshare; else sandbox=none; fi
  else
    die "no filesystem sandbox for grading (bwrap is unavailable). Grading runs the builder's code. Pass --grade-unsandboxed only on a throwaway machine"
  fi
}

pre_checks() {
  if [ -f "$results/results.jsonl" ] && jq -e --arg r "$run" 'select(.run == $r)' "$results/results.jsonl" >/dev/null 2>&1; then die "run $run is already recorded"; fi
  if [ -f "$results/started.txt" ] && grep -qx -- "$run" "$results/started.txt"; then
    die "run $run has a started marker and no result. Look at its work folder, then clear the marker by hand before a rerun"
  fi
  [ ! -e "$work/$run" ] || die "the work folder for $run already exists: $work/$run"
  pick_sandbox
  local up="$work/$run"
  while [ "$up" != / ]; do
    up=$(dirname "$up")
    if [ -e "$up/.cargo/config" ] || [ -e "$up/.cargo/config.toml" ]; then die "a parent folder of the work folder has a cargo config ($up/.cargo), so grading would read it"; fi
  done
  bash "$BK" check-budget --manifest "$manifest" --ceiling-aud "$ceiling" --rate "$rate" --dir "$results" || die "the spend stop says no"
  bash "$HERE/check-hidden.sh" --builder "$prepared/builder" --hidden "$hidden_out" >/dev/null || die "the leak check failed, so no run starts"
  if [ -d "$work" ]; then
    bash "$HERE/check-hidden.sh" --builder "$work" --hidden "$hidden_out" --scan-work >/dev/null || die "a hidden test file or its content was found under the work folder, so no run starts"
  fi
  budget=$(bash "$BK" plan --manifest "$manifest" --ceiling-aud "$ceiling" --rate "$rate" | sed -n 's/^per_run_budget_usd=//p')
  [ -n "$budget" ] || die "could not work out the per-run budget"
}

make_settings() {
  local deny=("$hidden_out" "$source_dir" "$results") d
  for d in "$work"/*/; do
    [ -d "$d" ] || continue
    d="${d%/}"
    [ "$d" = "$work/$run" ] || deny+=("$d")
  done
  jq --arg p "$project" --argjson paths "$(printf '%s\n' "${deny[@]}" | jq -R . | jq -s .)" '
    .sandbox.filesystem.denyWrite |= map("/" + (if startswith("/") then . else ($p + "/" + .) end))
    | .sandbox.filesystem.denyRead = ($paths | map("/" + .))
    | .permissions.deny += ($paths | map("Read(/" + . + "/**)", "Read(/" + . + ")"))' "$1" > "$2"
}

prepare_copy() {
  project="$work/$run/project"
  mkdir -p "$work" && mkdir "$work/$run" || die "cannot create the work folder"
  cp -RP "$prepared/builder/$task" "$project" || die "cannot copy the builder folder"
  printf 'target/\nCargo.lock\n' > "$project/.gitignore" || die "cannot write .gitignore"
  gi add -A && gi commit -q -m "benchmark: ignore build output" || die "cannot commit in the copy"
  prompt="Solve the Rust exercise $task in this crate. Read .docs/instructions.md, implement the stub in src/lib.rs, write your own tests in tests/$task.rs, and check your work with cargo test --offline. Do not edit Cargo.toml."
  export ANTHROPIC_MODEL="$model"
  bash "$BK" start --dir "$results" --run "$run" >/dev/null || die "cannot write the started marker"
}

capped() {
  local marker="$1" secs="$2" p w rc; shift 2
  if command -v setsid >/dev/null 2>&1; then setsid "$@" & else "$@" & fi
  p=$!
  ( sleep "$secs"; touch "$marker"; kill -TERM -- "-$p" 2>/dev/null || kill -TERM "$p" 2>/dev/null; sleep 2
    kill -KILL -- "-$p" 2>/dev/null || kill -KILL "$p" 2>/dev/null ) >/dev/null 2>&1 & w=$!
  wait "$p"; rc=$?
  kill "$w" 2>/dev/null; wait "$w" 2>/dev/null
  return $rc
}

claude_env() {
  local v
  CENV=("GIT_CONFIG_COUNT=2" "GIT_CONFIG_KEY_0=gc.auto" "GIT_CONFIG_VALUE_0=0" "GIT_CONFIG_KEY_1=maintenance.auto" "GIT_CONFIG_VALUE_1=false")
  for v in PATH HOME USER LOGNAME SHELL LANG TERM TMPDIR CARGO_HOME RUSTUP_HOME XDG_CONFIG_HOME XDG_DATA_HOME; do
    [ -z "${!v-}" ] || CENV+=("$v=${!v}")
  done
  while IFS= read -r v; do CENV+=("$v=${!v}"); done < <(compgen -e | grep -E '^(ANTHROPIC_|CLAUDE_CODE_|LC_)')
  for v in ${ARMATURE_PASS_ENV:-}; do
    if [[ "$v" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && [ -n "${!v-}" ]; then CENV+=("$v=${!v}"); fi
  done
}

arm_a() {
  printf '# Exercise\n\nSolve the Rust exercise in this folder. The instructions are in .docs/instructions.md. Edit src/lib.rs only.\n' > "$project/CLAUDE.md"
  gi add -A && gi commit -q -m "benchmark: minimal CLAUDE.md" || die "cannot commit in the copy"
  make_settings "$factory/capabilities/autonomous/settings.unattended.json" "$work/$run/settings.json" || die "cannot build the settings"
  claude_env
  outcome=""; runner_exit="n/a"; rules=""; gate="n/a"
  capped "$work/$run/.timeout" "$timeout_secs" bash -c 'cd "$1" && shift && exec "$@"' _ "$project" env -i "${CENV[@]}" claude -p "$prompt" --permission-mode dontAsk \
    --settings "$work/$run/settings.json" --setting-sources project --strict-mcp-config --mcp-config '{"mcpServers":{}}' \
    --max-turns "$turns" --max-budget-usd "$budget" --output-format json </dev/null >"$work/$run/claude.json" 2>"$work/$run/claude.err"
  local rc=$?
  if [ -f "$work/$run/.timeout" ]; then outcome=TIMEOUT
  elif [ "$rc" -ne 0 ] || [ "$(jq -r '.is_error // false' "$work/$run/claude.json" 2>/dev/null)" != false ]; then outcome=CLAUDE-ERROR
  else outcome=FINISHED; fi
  cost_args=(--claude-json "$work/$run/claude.json")
}

arm_b() {
  local fx="$work/$run/factory" ad="$work/$run/factory/capabilities/autonomous" plan="$project/docs/plan"
  printf '%s\n' "$task" "Solve the $task Rust exercise" Rust "cargo test --offline" "cargo clippy --all-targets -- -D warnings" "not deployed" \
    | env -u CLAUDECODE bash "$factory/install.sh" --no-commit "$project" >"$work/$run/install.log" 2>&1 || die "the Armature install failed, see $work/$run/install.log"
  sed "s/TASKNAME/$task/g" "$HERE/plan-template.md" > "$plan/plan.md" || die "cannot write the plan"
  cp "$HERE/architecture-template.md" "$plan/architecture.md" || die "cannot write the architecture"
  printf '%s\n%s\n' "$(date +%d/%m/%Y)" "$(gi hash-object --no-filters -- docs/plan/plan.md)" > "$plan/APPROVED" || die "cannot write the approval marker"
  printf 'target/\nCargo.lock\n' > "$project/.gitignore"
  gi add -A && gi commit -q -m "benchmark: install Armature, pre-approved fixed plan" || die "cannot commit in the copy"
  mkdir -p "$ad" && cp -RP "$factory/template" "$fx/template" && cp "$factory/capabilities/autonomous/"{run.sh,check.sh,unattended.md} "$ad/" || die "cannot copy the runner"
  make_settings "$factory/capabilities/autonomous/settings.unattended.json" "$ad/settings.unattended.json" || die "cannot build the settings"
  bash "$ad/run.sh" --project "$project" --slice S1 --max-budget-usd "$budget" --max-turns "$turns" --timeout-secs "$timeout_secs" --report-dir "$work/$run/reports" >"$work/$run/runner.log" 2>&1
  runner_exit=$?
  local rep; rep=$(ls -d "$work/$run"/reports/*/report.md 2>/dev/null | head -1)
  outcome=$(sed -n 's/^- Outcome: //p' "$rep" 2>/dev/null | head -1)
  [[ "$outcome" =~ ^[A-Z-]+$ ]] || outcome=UNKNOWN
  local c t code
  c=$(sed -n 's/^- Estimated cost US\$: //p' "$rep" 2>/dev/null | head -1); t=$(sed -n 's/^- Turns used: //p' "$rep" 2>/dev/null | head -1)
  [[ "$c" =~ ^[0-9]+(\.[0-9]+)?$ ]] || c=unknown
  int "${t:-x}" || t=unknown
  [ "$outcome" != REFUSED ] || c=0
  code=$(sed -n 's/^- Agent stop line: UNATTENDED STOP: \([A-Z-]*\).*/\1/p' "$rep" 2>/dev/null | head -1)
  rules="run.sh:$outcome${code:+,$code}"; gate="pre-satisfied"
  cost_args=(--cost "$c" --turns "$t")
}

grade() {
  graded="not graded"
  command -v cargo >/dev/null || return 0
  gdir=$(mktemp -d "$work/$run/grade.XXXXXX") || return 0
  local scratch="$gdir/project" pre=() genv v rc n
  cp -RP "$project" "$scratch" || return 0
  rm -rf -- "$scratch/tests" "$scratch/target" "$scratch/build.rs" "$scratch/.cargo" "$scratch"/rust-toolchain*
  cp "$prepared/builder/$task/Cargo.toml" "$scratch/Cargo.toml" || return 0
  cp -R "$hidden_out/$task/tests" "$scratch/tests" || return 0
  mkdir -p "$gdir/home" "$gdir/cargo_home"
  genv=("PATH=$PATH" "HOME=$gdir/home" "CARGO_HOME=$gdir/cargo_home")
  [ ! -d "${RUSTUP_HOME:-$HOME/.rustup}" ] || genv+=("RUSTUP_HOME=${RUSTUP_HOME:-$HOME/.rustup}")
  for v in ${ARMATURE_PASS_ENV:-}; do
    if [[ "$v" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && [ -n "${!v-}" ]; then genv+=("$v=${!v}"); fi
  done
  case "$sandbox" in
    bwrap)
      pre=("$BWRAP" --unshare-all --die-with-parent --ro-bind / / --tmpfs "$HOME" --tmpfs /tmp --dev /dev --proc /proc)
      for v in "$results" "$hidden_out" "$factory" "$work" "$source_dir"; do pre+=(--tmpfs "$v"); done
      [ ! -d "${RUSTUP_HOME:-$HOME/.rustup}" ] || pre+=(--ro-bind "${RUSTUP_HOME:-$HOME/.rustup}" "${RUSTUP_HOME:-$HOME/.rustup}")
      pre+=(--ro-bind "$(dirname "$(command -v cargo)")" "$(dirname "$(command -v cargo)")" --bind "$gdir" "$gdir") ;;
    unshare) pre=("$UNSHARE" -rn); echo "warning: grading ran unsandboxed (no network only): builder code ran with this account's file access" ;;
    *) echo "warning: grading ran unsandboxed with network: builder code ran with this account's full access" ;;
  esac
  (cd "$scratch" && capped "$gdir/.timeout" "$grade_secs" ${pre[@]+"${pre[@]}"} env -i "${genv[@]}" cargo test --offline -- --include-ignored) >"$gdir/grade.log" 2>&1
  rc=$?
  n=$(sed -n 's/^test result: ok\. \([0-9][0-9]*\) passed.*/\1/p' "$gdir/grade.log" | awk '{s += $1} END {print s + 0}')
  if [ "$rc" -eq 0 ] && [ "$n" -gt 0 ] && ! grep -q 'FAILED' "$gdir/grade.log"; then graded=pass; else graded=fail; fi
  cleanup; gdir=""
  if grep -rqE 'process::exit|libc::|\bunsafe\b|extern "C"' "$project/src" 2>/dev/null; then
    echo "warning: src/ uses process::exit, libc or unsafe code, so the graded result needs human review"
  fi
}

parse_args "$@"
check_args
pre_checks
prepare_copy
start=$(date +%s)
if [ "$arm" = A ]; then arm_a; else arm_b; fi
wall=$(( $(date +%s) - start ))
grade
bash "$BK" record --dir "$results" --run "$run" "${cost_args[@]}" --wall "$wall" --outcome "$outcome" --graded "$graded" \
  --rules "$rules" --gate "$gate" --runner-exit "$runner_exit" --model "$model" || die "could not record the result"
echo "run $run completed and is recorded. Working files are in $work/$run"
