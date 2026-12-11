#!/usr/bin/env bash
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
FIXTURES="$HERE/replay"
EVAL_ROOT="${ARMATURE_EVAL_ROOT:-$HOME/.armature-eval}"

refuse() { echo "refusing: $1" >&2; exit 2; }
usage() { echo "usage: replay.sh prepare --task ET-n --arm before|after --run N --harness-ref SHA" >&2; exit 2; }
gitx() { GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GIT_LITERAL_PATHSPECS=1 git -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@"; }

task=""; arm=""; run=""; harness_ref=""
parse_args() {
  [ "${1-}" = prepare ] || usage
  shift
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
}

check_eval_root() {
  case "$EVAL_ROOT" in /*) ;; *) refuse "the eval root must be an absolute path" ;; esac
  mkdir -p "$EVAL_ROOT/scratch" || refuse "cannot create $EVAL_ROOT/scratch"
  EVAL_ROOT=$(cd "$EVAL_ROOT" && pwd -P)
  case "$EVAL_ROOT/" in "$factory"/*) refuse "the eval root is inside the factory repository" ;; esac
  gitx -C "$EVAL_ROOT" rev-parse --git-dir >/dev/null 2>&1 && refuse "the eval root is inside a git repository"
  return 0
}

ROOT_HARNESS=(.claude .github .mcp.json CLAUDE.md CLAUDE.local.md docs/plan)

build_scratch() {
  local scratch="$EVAL_ROOT/scratch/$task-$arm-$run" tmp stage p
  [ ! -e "$scratch" ] || refuse "scratch project already exists: $scratch"
  tmp=$(mktemp -d "$EVAL_ROOT/scratch/.build.XXXXXX") || refuse "cannot make a temp folder"
  trap 'rm -rf "$tmp"' EXIT
  stage="$tmp/project"; mkdir "$stage" "$tmp/harness"
  gitx -C "$factory" archive "$base" | tar -x -C "$stage" || refuse "git archive of the task base failed"
  for p in "${ROOT_HARNESS[@]}"; do rm -rf -- "${stage:?}/$p"; done
  gitx -C "$factory" archive "$harness_ref" install.sh template | tar -x -C "$tmp/harness" || refuse "git archive of the harness ref failed"
  gitx init -q "$stage" || refuse "git init failed"
  printf '%s\n' "$task" | cat - <(printf '\n\n\n\n\n') | bash "$tmp/harness/install.sh" --no-commit "$stage" >/dev/null 2>&1 \
    || refuse "the harness install failed"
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

parse_args "$@"
factory=$(gitx rev-parse --show-toplevel 2>/dev/null) || refuse "run replay.sh inside the factory repository"
factory=$(cd "$factory" && pwd -P)
check_fixture "$FIXTURES/$task"
read_task_env "$FIXTURES/$task"
check_commits
check_arm
check_eval_root
build_scratch
