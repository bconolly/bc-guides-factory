#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FIXTURES="$HERE/replay"
EVAL_ROOT="${ARMATURE_EVAL_ROOT:-$HOME/.armature-eval}"

refuse() { echo "refusing: $1" >&2; exit 2; }
usage() { echo "usage: replay.sh plan --aud-per-usd R --runs-planned N" >&2; exit 2; }
source "$HERE/../_lib/git-safe.sh"
source "$HERE/../_lib/spend.sh"

task=""; arm=""; run=""; harness_ref=""
parse_args() {
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || usage
    case "$1" in
      --task) task="$2" ;; --arm) arm="$2" ;; --run) run="$2" ;; --harness-ref) harness_ref="$2" ;;
      *) usage ;;
    esac
    shift 2
  done
  [ -n "$task" ] && [ -n "$arm" ] && [ -n "$run" ] && [ -n "$harness_ref" ] || usage
  [[ "$task" =~ ^ET-[0-9]+$ ]] || refuse "task must look like ET-1"
  [[ "$arm" =~ ^(before|after)$ ]] || refuse "arm must be before or after"
  [[ "$run" =~ ^[1-9][0-9]{0,2}$ ]] || refuse "run must be a number from 1 to 999"
  [[ "$harness_ref" =~ ^[0-9a-f]{40}$ ]] || refuse "harness ref must be 40 lower-case hex characters"
}

base=""; head=""; check=""
read_task_env() {
  local f="$1/task.env" line k v seen=""
  [ -f "$f" ] && [ ! -L "$f" ] || refuse "no task.env in the fixture for $task"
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
    case "$(basename "$f")" in task.env|plan.md|architecture.md) [ -f "$f" ] && [ ! -L "$f" ] || refuse "fixture entry is not a plain file: $(basename "$f")" ;;
      *) refuse "fixture holds a file that is not allowed: $(basename "$f")" ;; esac
  done
  [ -f "$d/plan.md" ] && [ -f "$d/architecture.md" ] || refuse "fixture lacks plan.md or architecture.md"
}

check_arm() {
  [ "$arm" = before ] || return 0
  local baseline
  baseline=$(sed -n 's/^Baseline: \([0-9a-f]\{40\}\)$/\1/p' "$factory/docs/harness-changes.md" 2>/dev/null | head -1)
  [ -n "$baseline" ] || refuse "no Baseline line in docs/harness-changes.md"
  [ "$harness_ref" = "$baseline" ] || refuse "arm before needs the harness ref to be the Baseline commit"
}

check_commits() {
  local c
  for c in "$base" "$head" "$harness_ref"; do
    gitx -C "$factory" cat-file -e "$c^{commit}" 2>/dev/null || refuse "commit $c is not in this repository"
  done
  [ -z "$(gitx -C "$factory" diff --name-only "$base" "$head" -- "${TASK_GUARD_PATHS[@]}")" ] \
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
  mkdir -p "$EVAL_ROOT/scratch" || refuse "cannot create $EVAL_ROOT/scratch"
  [ "$(resolve "$EVAL_ROOT/scratch")" = "$EVAL_ROOT/scratch" ] && [ ! -L "$EVAL_ROOT/scratch" ] || refuse "the scratch folder is a link or resolves elsewhere"
  check_root_dir "$EVAL_ROOT/scratch" "the scratch folder"
}

ROOT_HARNESS=(.claude .github .mcp.json CLAUDE.md CLAUDE.local.md docs/plan)
WRITTEN=(docs/plan/plan.md docs/plan/architecture.md docs/plan/APPROVED)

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

build_scratch() {
  local scratch="$EVAL_ROOT/scratch/$task-$arm-$run" tmp stage p
  [ ! -e "$scratch" ] || refuse "scratch project already exists: $scratch"
  tmp=$(mktemp -d "$EVAL_ROOT/scratch/.build.XXXXXX") || refuse "cannot make a temp folder"
  trap 'rm -rf "$tmp"' EXIT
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
  cp "$FIXTURES/$task/architecture.md" "$stage/docs/plan/architecture.md"
  printf '%s\n%s\n' "$(date +%d/%m/%Y)" "$(gitx -C "$stage" hash-object docs/plan/plan.md)" > "$stage/docs/plan/APPROVED"
  gitx -C "$stage" checkout -q -b "replay/$task-$arm-$run" || refuse "cannot make the branch"
  gitx -C "$stage" add -A
  gitx -C "$stage" -c user.name=replay -c user.email=replay@invalid -c commit.gpgsign=false commit -q -m "Scratch project for $task" \
    || refuse "cannot commit the scratch project"
  mv "$stage" "$scratch" || refuse "cannot move the scratch project into place"
  echo "$scratch"
}

replay_prepare() {
  parse_args "$@"
  factory=$(gitx rev-parse --show-toplevel 2>/dev/null) || refuse "run replay.sh inside the factory repository"
  factory=$(cd "$factory" && pwd -P)
  git_config_unsafe "$factory" && refuse "the factory repository config has a filter, include, core.hooksPath, core.sshCommand, partialclone or promisor entry"
  check_fixture "$FIXTURES/$task"
  read_task_env "$FIXTURES/$task"
  check_commits
  check_arm
  check_eval_root
  build_scratch
}

replay_plan() {
  local rate="" runs="" share
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || usage
    case "$1" in --aud-per-usd) rate="$2" ;; --runs-planned) runs="$2" ;; *) usage ;; esac
    shift 2
  done
  [ -n "$rate" ] && [ -n "$runs" ] || usage
  spend_rate_ok "$rate" || refuse "--aud-per-usd must be from $SPEND_RATE_MIN to $SPEND_RATE_MAX"
  int "$runs" && [ "$runs" -gt 0 ] && [ "$runs" -le 1000 ] || refuse "--runs-planned must be a whole number from 1 to 1000"
  spend_limits "$FIXTURES/limits.env" || exit 2
  share=$(spend_share "$SPEND_TOTAL_AUD" "$SPEND_ARMS")
  echo "total_aud=$SPEND_TOTAL_AUD"; echo "arm_share_aud=$share"
  echo "arm_target_aud=$(show "$(spend_target "$share")")"
  echo "allowance_usd=$(show "$(spend_allowance "$share" "$rate" "$runs")")"
}

replay_audit_cost() {
  local c
  c=$(awk -F'\t' '$1 == "auditor_cost_usd" {v = $2} END {print v}' "$1/measures.tsv" 2>/dev/null)
  if num "$c"; then echo "$c"; else echo unknown; fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  [ "${1:-}" = plan ] || usage
  shift; replay_plan "$@"
fi
