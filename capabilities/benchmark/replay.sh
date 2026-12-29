#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FIXTURES="$HERE/replay"
EVAL_ROOT="${ARMATURE_EVAL_ROOT:-$HOME/.armature-eval}"
SANDBOX="$HERE/../_lib/sandbox.sh"
GRADE_TIMEOUT_SECS=1800
FINDING_STATS=template/.claude/skills/build-slice/finding-stats.sh

usage() {
  echo "usage: replay.sh plan --aud-per-usd R --runs-planned N" >&2
  echo "       replay.sh --qualify --task ET-n" >&2
  echo "       replay.sh --approved-by-owner --task ET-n --arm before|after --harness-ref SHA --instrument-ref SHA --run N --max-budget-usd N --audit-budget-usd N --aud-per-usd R --runs-planned N [--max-turns N] [--timeout-secs N] --out DIR" >&2
  exit 2
}
source "$HERE/../_lib/git-safe.sh"
source "$HERE/../_lib/spend.sh"
source "$HERE/../_lib/measures.sh"
source "$HERE/../_lib/grade-env.sh"
source "$HERE/../_lib/proc.sh"
plain_file() { [ -f "$1" ] && [ ! -L "$1" ]; }

task=""; arm=""; run=""; harness_ref=""; instrument_ref=""; bcap=""; acap=""; rate=""; planned=""; turns=60; timeout_secs=3600; out=""; approved=""; qualify=""
CLEANUP=(); drop_scratch=""; child=""; locked=""; ledger=""

stop_child() { proc_stop "$child"; }

on_exit() {
  [ -z "$child" ] || stop_child
  [ -z "$locked" ] || spend_unlock "$ledger"
  [ -z "$drop_scratch" ] || rm -rf -- "$drop_scratch"
  [ "${#CLEANUP[@]}" -eq 0 ] || rm -rf -- "${CLEANUP[@]}"
}
trap on_exit EXIT
trap 'exit 6' INT TERM HUP

launch() {
  proc_spawn "$@" || return 125
  child=$PROC_PID; wait "$child"; local rc=$?; child=""; return "$rc"
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in --approved-by-owner) approved=1; shift; continue ;; --qualify) qualify=1; shift; continue ;; esac
    [ $# -ge 2 ] || usage
    case "$1" in
      --task) task="$2" ;; --arm) arm="$2" ;; --run) run="$2" ;; --harness-ref) harness_ref="$2" ;; --instrument-ref) instrument_ref="$2" ;;
      --max-budget-usd) bcap="$2" ;; --audit-budget-usd) acap="$2" ;; --aud-per-usd) rate="$2" ;; --runs-planned) planned="$2" ;;
      --max-turns) turns="$2" ;; --timeout-secs) timeout_secs="$2" ;; --out) out="$2" ;;
      *) usage ;;
    esac
    shift 2
  done
}

check_ids() {
  [ -n "$task" ] && [ -n "$arm" ] && [ -n "$run" ] && [ -n "$harness_ref" ] || usage
  [[ "$task" =~ $EVAL_TASK_RE ]] || refuse "task must look like ET-1"
  [[ "$arm" =~ ^(before|after)$ ]] || refuse "arm must be before or after"
  [[ "$run" =~ ^[1-9][0-9]{0,2}$ ]] || refuse "run must be a number from 1 to 999"
  [[ "$harness_ref" =~ ^[0-9a-f]{40}$ ]] || refuse "harness ref must be 40 lower-case hex characters"
}

base=""; head=""; check=""
read_task_env() {
  local f="$1/task.env" line k v seen=""
  plain_file "$f" || refuse "no task.env in the fixture for $task"
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ""|"#"*) continue ;; esac
    [[ "$line" =~ ^(BASE|HEAD|CHECK)=(.+)$ ]] || refuse "task.env has a line that is not BASE=, HEAD= or CHECK=: ${line:0:40}"
    k="${BASH_REMATCH[1]}"; v="${BASH_REMATCH[2]}"
    case " $seen " in *" $k "*) refuse "task.env sets $k twice" ;; esac
    seen="$seen $k"
    case "$k" in BASE) base="$v" ;; HEAD) head="$v" ;; CHECK) check="$v" ;; esac
  done < "$f"
  [[ "$base" =~ ^[0-9a-f]{40}$ ]] || refuse "task.env BASE must be 40 lower-case hex characters"
  [[ "$head" =~ ^[0-9a-f]{40}$ ]] || refuse "task.env HEAD must be 40 lower-case hex characters"
  [ -n "$check" ] && ! [[ "$check" =~ [[:cntrl:]] ]] || refuse "task.env CHECK is missing or holds a control character"
}

check_fixture() {
  local d="$1" f
  [ -d "$d" ] && [ ! -L "$d" ] || refuse "no fixture folder for $task"
  for f in "$d"/* "$d"/.[!.]*; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    case "$(basename "$f")" in task.env|plan.md|architecture.md) plain_file "$f" || refuse "fixture entry is not a plain file: $(basename "$f")" ;;
      *) refuse "fixture holds a file that is not allowed: $(basename "$f")" ;; esac
  done
  [ -f "$d/plan.md" ] && [ -f "$d/architecture.md" ] || refuse "fixture lacks plan.md or architecture.md"
}

baseline_ref() { sed -n 's/^Baseline: \([0-9a-f]\{40\}\)$/\1/p' "$factory/docs/harness-changes.md" 2>/dev/null | head -1; }

need_baseline() {
  baseline=$(baseline_ref)
  [ -n "$baseline" ] || refuse "no Baseline line in docs/harness-changes.md"
}

check_arm() {
  [ "$arm" = before ] || return 0
  need_baseline
  [ "$harness_ref" = "$baseline" ] || refuse "arm before needs the harness ref to be the Baseline commit"
}

check_commits() {
  local c
  for c in "$base" "$head" "$harness_ref" $instrument_ref; do
    gitx -C "$factory" cat-file -e "$c^{commit}" 2>/dev/null || refuse "commit $c is not in this repository"
  done
  ! touches_task_guard "$factory" "$base" "$head" \
    || refuse "the task's BASE..HEAD diff touches template/ or install.sh or a root harness path that mirrors it, so the harness installed into scratch would carry the task's solution"
}

git_ancestor_repo() {
  local p="$1"
  while [ ! -d "$p" ]; do p=$(dirname -- "$p"); done
  local q="$p"
  while :; do
    [ ! -e "$q/.git" ] && [ ! -L "$q/.git" ] || return 0
    [ "$q" != / ] || break
    q=$(dirname -- "$q")
  done
  gitx -C "$p" rev-parse --git-dir >/dev/null 2>&1
}

check_root_dir() {
  local d="$1" what="$2"
  nested "$d" "$factory" "$what" "the factory repository"
  ! git_ancestor_repo "$d" || refuse "$what is inside a git repository"
}

check_eval_root() {
  case "$EVAL_ROOT" in /*) ;; *) refuse "the eval root must be an absolute path" ;; esac
  EVAL_ROOT=$(resolve "$EVAL_ROOT")
  check_root_dir "$EVAL_ROOT" "the eval root"
  local sc; sc=$(resolve "$EVAL_ROOT/scratch")
  [ "$sc" = "$EVAL_ROOT/scratch" ] || refuse "the scratch folder is a link or resolves elsewhere: $sc"
  grade_root_make "$EVAL_ROOT" || refuse "cannot make the grading folder beside the eval root: $(dirname -- "$EVAL_ROOT")/.armature-grade"
  mkdir -p "$EVAL_ROOT/scratch" || refuse "cannot create $EVAL_ROOT/scratch"
  [ "$(resolve "$EVAL_ROOT/scratch")" = "$EVAL_ROOT/scratch" ] && [ ! -L "$EVAL_ROOT/scratch" ] || refuse "the scratch folder is a link or resolves elsewhere"
  check_root_dir "$EVAL_ROOT/scratch" "the scratch folder"
}

ROOT_HARNESS=("${ROOT_MIRROR_PATHS[@]}" docs/plan)
WRITTEN=(docs/plan/plan.md docs/plan/architecture.md docs/plan/APPROVED)
SANDBOX_GIT_DIRS=(NOTES_MERGE_WORKTREE glab-cli lfs remotes worktrees)
SANDBOX_GIT_FILES=(config.worktree objects/info/alternates)

no_link_parents() {
  local is_link="$1" rel part acc dir
  local -a parts
  shift
  for rel in "$@"; do
    dir=$(dirname -- "$rel"); acc=""
    [ "$dir" != . ] || continue
    IFS=/ read -r -a parts <<< "$dir"
    for part in "${parts[@]}"; do
      acc="${acc:+$acc/}$part"
      ! "$is_link" "$acc" || refuse "a folder the replay removes or writes is a symbolic link: $acc"
    done
  done
}
base_link() { [ "$(gitx -C "$factory" ls-tree "$base" -- "$1" | cut -c1-6)" = 120000 ]; }
stage_link() { [ -L "$stage/$1" ]; }

fixture_task_ids() { sed -n 's/^| \(T[0-9][0-9]*\) |.*/\1/p' "$FIXTURES/$1/plan.md"; }
task_table_head() { sed -n '/^| Task id | Name |/{s/ Name |//p;n;s/^|---//p;q;}' "$HERE/plan-template.md"; }
stage_plan_gates() {
  local id table head_row row='| %s | %s | AC-1 | the files the task rows above name | 1 | none |'
  plain_file "$HERE/plan-template.md" || refuse "plan-template.md is not a plain file"
  table=$(task_table_head); head_row=${table%%$'\n'*}
  [[ "$head_row" == "| Task id | Slice | AC ids |"* ]] && [ "${head_row//[^|]/}" = "${row//[^|]/}" ] && [[ "$table" == *$'\n'"|---|"* ]] \
    || refuse "plan-template.md's task table header does not fit the rows replay stages"
  printf '\n## UX and acceptance criteria\n\n- AC-1: The task in this plan is done and its check passes.\n'
  printf '\n## Slices and tasks\n\n%s\n' "$table"
  for id in $(fixture_task_ids "$1"); do
    printf "$row\n" "$id" "$1"
  done
  printf '\n- [x] Plan approved\n'
}

build_scratch() {
  local tmp stage p hash
  scratch="$EVAL_ROOT/scratch/$task-$arm-$run"
  [ ! -e "$scratch" ] || refuse "scratch project already exists: $scratch"
  tmp=$(mktemp -d "$EVAL_ROOT/scratch/.build.XXXXXX") || refuse "cannot make a temp folder"
  CLEANUP+=("$tmp")
  stage="$tmp/project"; mkdir "$stage" "$tmp/harness"
  no_link_parents base_link "${ROOT_HARNESS[@]}" "${WRITTEN[@]}"
  gitx -C "$factory" archive "$base" | tar -x -C "$stage" || refuse "git archive of the task base failed"
  for p in "${ROOT_HARNESS[@]}"; do rm -rf -- "${stage:?}/$p"; done
  gitx -C "$factory" archive "$harness_ref" install.sh template | tar -x -C "$tmp/harness" || refuse "git archive of the harness ref failed"
  gitx init -q "$stage" || refuse "git init failed"
  printf '%s\n\n\n\n\n\n' "$task" > "$tmp/answers"
  if ! bash "$tmp/harness/install.sh" --no-commit "$stage" < "$tmp/answers" > "$tmp/install.log" 2>&1; then
    tail -n 20 "$tmp/install.log" >&2
    refuse "the harness install failed"
  fi
  no_link_parents stage_link "${WRITTEN[@]}"
  mkdir -p "$stage/docs/plan"
  cp "$FIXTURES/$task/plan.md" "$stage/docs/plan/plan.md"
  stage_plan_gates "$task" >> "$stage/docs/plan/plan.md"
  cp "$FIXTURES/$task/architecture.md" "$stage/docs/plan/architecture.md"
  hash=$(gitx -C "$stage" hash-object --no-filters docs/plan/plan.md) && [ "$(gitx -C "$stage" hash-object docs/plan/plan.md 2>/dev/null)" = "$hash" ] \
    || refuse "the task base's .gitattributes converts the staged plan.md: the runner would accept its hash and the Baseline harness's plan gate would block every code edit"
  printf '%s\n%s\n' "$(date +%d/%m/%Y)" "$hash" > "$stage/docs/plan/APPROVED"
  gitx -C "$stage" checkout -q -b "replay/$task-$arm-$run" || refuse "cannot make the branch"
  gitx -C "$stage" add -A
  gitx -C "$stage" -c user.name=replay -c user.email=replay@invalid -c commit.gpgsign=false commit -q -m "Scratch project for $task" \
    || refuse "cannot commit the scratch project"
  (cd "$stage/.git" && mkdir -p -- "${SANDBOX_GIT_DIRS[@]}" && touch -- "${SANDBOX_GIT_FILES[@]}") || refuse "cannot make the sandbox's .git placeholders"
  mv "$stage" "$scratch" || refuse "cannot move the scratch project into place"
  echo "$scratch"
}

find_factory() {
  factory=$(gitx rev-parse --show-toplevel 2>/dev/null) || refuse "run replay.sh inside the factory repository"
  factory=$(cd "$factory" && pwd -P)
  [ "$(cd "$HERE/../.." && pwd -P)" = "$factory" ] || refuse "this replay.sh is not in the factory repository found from the current directory"
  git_config_unsafe "$factory" && refuse "the factory repository config has a filter, include, core.hooksPath, core.sshCommand, partialclone or promisor entry"
}

replay_checks() {
  proc_native_ok || refuse "$PROC_NEEDS_SETSID"
  check_fixture "$FIXTURES/$task"
  read_task_env "$FIXTURES/$task"
  check_commits
  check_arm
  check_eval_root
  pass_env_collect refuse || exit 2
}

replay_prepare() {
  parse_args "$@"
  check_ids
  find_factory
  replay_checks
  build_scratch
}

check_rate_runs() {
  spend_rate_ok "$1" || refuse "--aud-per-usd must be from $SPEND_RATE_MIN to $SPEND_RATE_MAX"
  spend_int "$2" && [ "$2" -gt 0 ] && [ "$2" -le 1000 ] || refuse "--runs-planned must be a whole number from 1 to 1000"
}

replay_plan() {
  local rate="" runs="" share
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || usage
    case "$1" in --aud-per-usd) rate="$2" ;; --runs-planned) runs="$2" ;; *) usage ;; esac
    shift 2
  done
  [ -n "$rate" ] && [ -n "$runs" ] || usage
  check_rate_runs "$rate" "$runs"
  spend_limits "$FIXTURES/limits.env" || exit 2
  share=$(spend_share "$SPEND_TOTAL_AUD" "$SPEND_ARMS")
  echo "total_aud=$SPEND_TOTAL_AUD"; echo "arm_share_aud=$share"
  echo "arm_target_aud=$(spend_show "$(spend_target "$share")")"
  echo "allowance_usd=$(spend_show "$(spend_allowance "$share" "$rate" "$runs")")"
}

replay_audit_cost() {
  local c
  c=$(measures_last "$1/measures.tsv" | awk -F'\t' '$1 == "auditor_cost_usd" {print $2}')
  if spend_num "$c"; then echo "$c"; else echo unknown; fi
}

LIMITS="$FIXTURES/limits.env"
GRADE_RC=unknown

make_work() {
  work=$(mktemp -d "$EVAL_ROOT/scratch/.work.XXXXXX") || refuse "cannot make a temp folder"
  CLEANUP+=("$work")
}

check_sandbox() {
  local msg
  [ "${ARMATURE_SANDBOX:-srt}" = srt ] || refuse "ARMATURE_SANDBOX must be srt for a replay: grading runs the builder's code"
  msg=$(ARMATURE_SANDBOX=srt bash "$SANDBOX" offline "$EVAL_ROOT/scratch" -- true 2>&1) || refuse "the sandbox is not available: ${msg##*$'\n'} (do not bypass it; see capabilities/benchmark/README.md, \"If the sandbox will not start\")"
}

archive_tests() {
  [ $# -gt 1 ] || return 0
  local g="$1"; shift
  gitx -C "$factory" archive "$head" -- "$@" | tar -C "$g" --no-same-owner -xf -
}

check_named_files() {
  local w mode
  local -a words
  CHECK_FILES=()
  read -ra words <<< "${check//[;&|()<>\'\"\`\\\$=]/ }"
  for w in ${words[@]+"${words[@]}"}; do
    while [[ "$w" == ./* ]]; do w="${w#./}"; done
    while [[ "$w" == *//* ]]; do w="${w//\/\//\/}"; done
    while [[ "$w" == */./* ]]; do w="${w//\/.\//\/}"; done
    [[ "$w" =~ ^[A-Za-z0-9_.][A-Za-z0-9_./-]*$ ]] && [[ "$w" != *..* ]] || continue
    mode=$(gitx -C "$factory" ls-tree "$head" -- "$w" | cut -c1-6)
    [ "$mode" = 100644 ] || [ "$mode" = 100755 ] || continue
    CHECK_FILES+=("$w")
  done
}

overlay_wanted() {
  local f="$1" c
  [[ "$f" =~ $TEST_PATH_RE ]] || [[ "$f" =~ $GRADE_MANIFEST_RE ]] && return 0
  for c in ${CHECK_FILES[@]+"${CHECK_FILES[@]}"}; do [ "$f" != "$c" ] || return 0; done
  return 1
}

overlay_tests() {
  local g="$1" f
  local -a batch=()
  check_named_files
  while IFS= read -r -d '' f; do
    f="${f#./}"
    if overlay_wanted "$f"; then rm -f -- "${g:?}/$f"; fi
  done < <(cd "$g" && find . -type f -print0)
  while IFS= read -r -d '' f; do
    overlay_wanted "$f" || continue
    batch+=("$f")
    if [ "${#batch[@]}" -ge 200 ]; then archive_tests "$g" "${batch[@]}" || return 1; batch=(); fi
  done < <(gitx -C "$factory" ls-tree -r -z --name-only "$head")
  archive_tests "$g" "${batch[@]}"
}

grade_hides() {
  local common
  GRADE_HIDES=(--hide "$factory")
  common=$(gitx -C "$factory" rev-parse --git-common-dir 2>/dev/null) && [ -n "$common" ] || common=""
  case "$common" in ""|/*) ;; *) common="$factory/$common" ;; esac
  case "$common/" in ""|"$factory"/*) ;; *) GRADE_HIDES+=(--hide "$(resolve "$common")") ;; esac
  [ -z "$out" ] || grade_hide_around "$out" "$1"
  case "${HOME:-}" in /*) grade_hide_around "$(resolve "$HOME/.armature-eval")" "$1" ;; esac
  grade_hide_around "$EVAL_ROOT" "$1"
  grade_hide_around "$(dirname -- "$1")" "$1"
}

grade_exit() {
  local gw g
  GRADE_RC=unknown
  grade_workdir "$EVAL_ROOT" || return 1
  gw="$GRADE_WORKDIR"; g="$gw/project"; CLEANUP+=("$gw")
  mkdir -p "$g" && tar -C "$1" --exclude=./.git -cf - . | tar -C "$g" --no-same-owner -xf - || return 1
  find "$g" -type l -delete
  overlay_tests "$g" || return 1
  find "$g" -type l -delete
  grade_env "$gw" || return 1
  grade_hides "$gw"
  GRADE_RC=0
  launch bash -c 'cd "$1" && shift && exec "$@"' _ "$g" env ARMATURE_SANDBOX=srt bash "$SANDBOX" "${GRADE_SANDBOX_ARGS[@]}" "${GRADE_HIDES[@]}" offline "$gw" -- env -i "${GRADE_ENV[@]}" timeout -k 5 "$GRADE_TIMEOUT_SECS" bash -c "$check" >/dev/null 2>&1 </dev/null || GRADE_RC=$?
}

grade_word() {
  if [ "$GRADE_RC" = 0 ]; then echo pass; elif spend_int "$GRADE_RC"; then echo fail; else echo unknown; fi
}

replay_qualify() {
  [[ "$task" =~ $EVAL_TASK_RE ]] && [ -z "$arm$run$harness_ref$approved$out" ] || usage
  arm=before; run=qualify
  find_factory
  need_baseline
  harness_ref="$baseline"
  replay_checks
  make_work
  check_sandbox
  build_scratch >/dev/null
  drop_scratch="$scratch"
  local brc hrc
  grade_exit "$scratch" || refuse "cannot copy the base tree to grade it"
  brc="$GRADE_RC"
  mkdir "$work/head" && gitx -C "$factory" archive "$head" | tar -C "$work/head" -xf - || refuse "git archive of the task head failed"
  grade_exit "$work/head" || refuse "cannot copy the head tree to grade it"
  hrc="$GRADE_RC"
  echo "qualify $task: reference check exit status at base $brc, at head $hrc"
  if spend_int "$brc" && [ "$brc" != 0 ] && [ "$hrc" = 0 ]; then echo "qualifies"; else echo "does not qualify: it must fail at base and pass at head"; exit 1; fi
}

check_run_args() {
  [ -n "$out" ] && [ -n "$instrument_ref" ] && [ -n "$bcap" ] && [ -n "$acap" ] && [ -n "$rate" ] && [ -n "$planned" ] || usage
  [[ "$instrument_ref" =~ ^[0-9a-f]{40}$ ]] || refuse "instrument ref must be 40 lower-case hex characters"
  spend_positive "$bcap" && spend_positive "$acap" || refuse "--max-budget-usd and --audit-budget-usd must be numbers above zero"
  check_rate_runs "$rate" "$planned"
  spend_int "$turns" && [ "$turns" -ge 1 ] && spend_int "$timeout_secs" && [ "$timeout_secs" -ge 1 ] || refuse "--max-turns and --timeout-secs must be whole numbers from 1"
  case "$out" in /*) ;; *) refuse "--out must be an absolute path" ;; esac
}

check_run_paths() {
  out=$(resolve "$out")
  nested "$out" "$EVAL_ROOT/scratch" "the runs folder" "the scratch folder"
  check_root_dir "$out" "the runs folder"
  [ ! -e "$out/$task-$arm-$run" ] && [ ! -L "$out/$task-$arm-$run" ] || refuse "run folder already exists: $out/$task-$arm-$run"
  case "${HOME:-}" in /*) ;; *) refuse "HOME must be an absolute path: the spend ledger lives in it" ;; esac
  local ledger_dir; ledger_dir=$(resolve "$HOME/.armature-eval")
  check_root_dir "$ledger_dir" "the ledger folder"
  (umask 077; mkdir -p "$ledger_dir") || refuse "cannot create $ledger_dir"
  ledger="$ledger_dir/spend.tsv"
}

with_ledger_lock() {
  local tries="$1" i rc; shift
  for ((i = 1; i <= tries; i++)); do
    if [ "$i" -lt "$tries" ]; then spend_lock "$ledger" 2>/dev/null && break; sleep 0.2; else spend_lock "$ledger" || return 2; fi
  done
  locked=1; "$@"; rc=$?
  spend_unlock "$ledger"; locked=""
  return "$rc"
}

start_run() {
  spend_gate "$ledger" "$LIMITS" "$arm" "$bcap" "$acap" "$rate" "$planned" && spend_start "$ledger" "$task-$run" "$arm" "$bcap" "$acap" "$rate"
}

record_run() { spend_record "$ledger" "$task-$run" "$arm" "$1" "$2"; }

report_field() { sed -n "s/^- $1: \\(.*\\)\$/\\1/p" "$tmp/report.md" | head -1; }
report_number() { local v; v=$(report_field "$1"); if [ "$2" = int ]; then spend_int "$v" || v=unknown; else spend_num "$v" || v=unknown; fi; echo "$v"; }

progress_file() { local f="$scratch/docs/plan/progress.md"; plain_file "$f" && echo "$f"; }

progress_rounds() {
  local f; f=$(progress_file) || { echo unknown; return; }
  LC_ALL=C awk -F'|' '$4 ~ /^ *[0-9]{1,3} *$/ {t = $4 + 0; if (t > m) m = t; f = 1} END {print f ? m : "unknown"}' "$f"
}

progress_findings() {
  local f n; f=$(progress_file) || { echo unknown; return; }
  n=$(bash "$HERE/../../$FINDING_STATS" "$f" 2>/dev/null | sed -n 's/^FINDINGS: \([0-9][0-9]*\),.*/\1/p')
  echo "${n:-unknown}"
}

write_run_files() {
  local word; word=$(grade_word)
  printf '%s\n' "reference check exit status: $GRADE_RC" "grade: $word" > "$tmp/grade.txt"
  printf '%s\n' "task: $task" "arm: $arm" "run: $run" "harness ref: $harness_ref" "instrument ref: $instrument_ref" "baseline: $baseline" \
    "runner exit status: $1" "plan gate: pre-satisfied by replay.sh, which wrote docs/plan/APPROVED and added the ticked Plan approved line, the AC-1 criterion and the task rows to plan.md in the scratch project" > "$tmp/run.txt"
  append_measures build_cost_usd "$bc" wall_secs "$(report_number 'Wall seconds' int)" rounds "$(progress_rounds)" inharness_findings "$(progress_findings)" \
    checks_passed "$([ "$word" = pass ] && echo 1 || echo 0)" checks_run 1
}

append_measures() {
  { [ ! -f "$tmp/measures.tsv" ] || cat "$tmp/measures.tsv"; printf '%s\t%s\n' "$@"; } > "$tmp/measures.new" && mv -f -- "$tmp/measures.new" "$tmp/measures.tsv"
}

run_audit() {
  local rc=0
  launch bash "$HERE/audit.sh" --run-dir "$tmp" --project "$scratch" --baseline "$baseline" --max-budget-usd "$acap" >/dev/null </dev/null || rc=$?
  [ "$rc" -eq 0 ] || [ -f "$tmp/audit.txt" ] && return 0
  echo "audit: failed, exit $rc" > "$tmp/audit.txt"
  append_measures auditor_cr unknown auditor_sr unknown auditor_simplify unknown auditor_cost_usd unknown auditor_status failed
}

run_runner() {
  local rt="$work/runner" rc=0
  mkdir "$rt" "$work/report"
  gitx -C "$factory" archive "$harness_ref" capabilities/autonomous capabilities/_lib template | tar -C "$rt" -xf - || refuse "git archive of the harness ref's runner failed"
  launch bash "$rt/capabilities/autonomous/run.sh" --project "$scratch" --slice "$task" --max-budget-usd "$bcap" --max-turns "$turns" --timeout-secs "$timeout_secs" \
    --report-dir "$work/report" >"$work/runner.log" 2>&1 </dev/null || rc=$?
  RUNNER_RC="$rc"
}

check_instrument() {
  [ "$(gitx -C "$factory" rev-parse HEAD)" = "$instrument_ref" ] || refuse "the instrument ref must be the factory's checked-out HEAD"
  local -a covered=(capabilities/benchmark capabilities/_lib "${FINDING_STATS%/*}")
  [ -z "$(gitx -C "$factory" status --porcelain --untracked-files=all -- "${covered[@]}")" ] \
    || refuse "the instrument folders (${covered[*]}) have uncommitted changes, so the instrument is not the instrument ref"
}

replay_run() {
  check_ids
  check_run_args
  spend_limits "$LIMITS" || exit 2
  echo "limit: total_aud=$SPEND_TOTAL_AUD, arm_share_aud=$(spend_share "$SPEND_TOTAL_AUD" "$SPEND_ARMS"), this run: build cap US\$$bcap, audit cap US\$$acap, A\$$rate per US\$"
  [ -n "$approved" ] || refuse "this run spends money: pass --approved-by-owner once the caps and limits above are accepted"
  find_factory
  need_baseline
  check_instrument
  replay_checks
  check_run_paths
  make_work
  check_sandbox
  build_scratch >/dev/null
  drop_scratch="$scratch"
  spend_init "$ledger" || exit 2
  with_ledger_lock 1 start_run || exit 2
  drop_scratch=""
  mkdir -p "$out" && tmp=$(mktemp -d "$out/.run.XXXXXX") || refuse "cannot make a temp folder in $out"
  CLEANUP+=("$tmp")
  run_runner
  case "$RUNNER_RC" in
    0|3|4|5) ;;
    6) exit 6 ;;
    *) tail -n 5 "$work/runner.log" >&2; echo "the runner refused (exit $RUNNER_RC): the started ledger row stays and counts at its caps" >&2; exit 5 ;;
  esac
  set -- "$work"/report/*/report.md
  [ $# -eq 1 ] && plain_file "$1" && mv -- "$1" "$tmp/report.md" || { echo "the runner left no report: the started ledger row stays and counts at its caps" >&2; exit 5; }
  bc=$(report_number 'Estimated cost US[$]' num)
  grade_exit "$scratch" || echo "cannot copy the result tree to grade it" >&2
  run_audit
  ac=$(replay_audit_cost "$tmp")
  write_run_files "$RUNNER_RC"
  with_ledger_lock 50 record_run "$bc" "$ac" || { echo "cannot record the run: the started ledger row stays and counts at its caps" >&2; exit 5; }
  mv -- "$tmp" "$out/$task-$arm-$run" || { echo "cannot move the run folder into place" >&2; exit 5; }
  echo "replay $task $arm run $run: runner exit $RUNNER_RC, grade $(grade_word), build cost US\$$bc, audit cost US\$$ac, folder $out/$task-$arm-$run"
  exit "$RUNNER_RC"
}

replay_main() {
  if [ "${1:-}" = plan ]; then shift; replay_plan "$@"; return; fi
  parse_args "$@"
  if [ -n "$qualify" ]; then replay_qualify; else replay_run; fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then replay_main "$@"; fi
