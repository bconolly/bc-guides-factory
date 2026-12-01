#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
manifest="$HERE/tasks.txt"; source_dir=""; out=""
commit=""; practice_dir=""; tasks=()

usage() { echo "usage: prepare.sh --source <local clone> --out <new folder> [--manifest <file>]" >&2; exit 2; }
refuse() { echo "refusing: $1" >&2; exit 2; }

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --source) [ $# -ge 2 ] || usage; source_dir="$2"; shift 2 ;;
      --out) [ $# -ge 2 ] || usage; out="$2"; shift 2 ;;
      --manifest) [ $# -ge 2 ] || usage; manifest="$2"; shift 2 ;;
      *) usage ;;
    esac
  done
  [ -n "$source_dir" ] && [ -n "$out" ] || usage
}

parse_manifest() {
  [ -f "$manifest" ] || refuse "no manifest at $manifest"
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      "") ;;
      source_repo=*|licence=*) ;;
      commit=*) commit="${line#commit=}" ;;
      practice_dir=*) practice_dir="${line#practice_dir=}" ;;
      task=*) tasks+=("${line#task=}") ;;
      *) refuse "unknown line in the manifest: $line" ;;
    esac
  done < "$manifest"
  [ "${#tasks[@]}" -gt 0 ] || refuse "the manifest lists no tasks"
  case "$practice_dir" in ""|/*|*..*) refuse "practice_dir must be a relative path with no .." ;; esac
  local t
  for t in "${tasks[@]}"; do
    [[ "$t" =~ ^[a-z0-9][a-z0-9-]*$ ]] || refuse "task name is not a plain lower-case slug: $t"
  done
}

check_source() {
  [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || refuse "the manifest commit is empty or not 40 lower-case hex characters, so the source is not pinned. Fetch the clone, then record its commit in the manifest"
  [ -d "$source_dir" ] || refuse "source is not a folder: $source_dir"
  local head
  head=$(git -C "$source_dir" rev-parse HEAD 2>/dev/null) || refuse "source is not a git clone: $source_dir"
  [ "$head" = "$commit" ] || refuse "the clone HEAD ($head) differs from the pinned commit ($commit)"
  [ -z "$(git -C "$source_dir" -c core.fsmonitor=false status --porcelain)" ] || refuse "the clone has uncommitted changes, so it no longer matches the pinned commit"
}

check_out() {
  mkdir -p "$out"
  [ -z "$(ls -A "$out")" ] || refuse "the output folder is not empty: $out"
  out=$(cd "$out" && pwd -P); source_dir=$(cd "$source_dir" && pwd -P)
  case "$out/" in "$source_dir"/*) refuse "the output folder is inside the source clone" ;; esac
}

validate_task() {
  local d="$source_dir/$practice_dir/$1"
  [ -d "$d" ] || refuse "exercise missing from the clone: $1 ($d). The task list was picked by name and is unverified against the Aider copy"
  [ -z "$(find "$d" -type l -print -quit)" ] || refuse "exercise $1 contains a symbolic link"
  [ -f "$d/Cargo.toml" ] && [ -d "$d/src" ] && [ -f "$d/.docs/instructions.md" ] || refuse "exercise $1 lacks Cargo.toml, src or .docs/instructions.md"
  [ -n "$(find "$d/tests" -type f -print -quit 2>/dev/null)" ] || refuse "exercise $1 has no test files"
}

build_task() {
  local d="$source_dir/$practice_dir/$1" b="$out/builder/$1" h="$out/hidden/$1"
  mkdir -p "$b" "$h"
  cp -RP "$d/Cargo.toml" "$d/src" "$b/"
  mkdir -p "$b/.docs"; cp -P "$d/.docs/instructions.md" "$b/.docs/"
  [ ! -f "$d/.docs/instructions.append.md" ] || cp -P "$d/.docs/instructions.append.md" "$b/.docs/"
  cp -RP "$d/tests" "$h/"
  git -C "$b" init -q -b benchmark
  git -C "$b" -c core.hooksPath=/dev/null -c user.name=benchmark -c user.email=benchmark@invalid -c commit.gpgsign=false add -A
  git -C "$b" -c core.hooksPath=/dev/null -c user.name=benchmark -c user.email=benchmark@invalid -c commit.gpgsign=false commit -q -m "stub for $1"
}

parse_args "$@"
parse_manifest
check_source
for t in "${tasks[@]}"; do validate_task "$t"; done
check_out
for t in "${tasks[@]}"; do build_task "$t"; done
bash "$HERE/check-hidden.sh" --builder "$out/builder" --hidden "$out/hidden"
echo "prepared ${#tasks[@]} tasks under $out (builder and hidden are separate trees)"
