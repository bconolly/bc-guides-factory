#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
manifest="$HERE/tasks.txt"; source_dir=""; out=""; hidden_out=""
commit=""; practice_dir=""; tasks=()

usage() { echo "usage: prepare.sh --source <local clone> --out <new folder> --hidden-out <new folder> [--manifest <file>]" >&2; exit 2; }
refuse() { echo "refusing: $1" >&2; exit 2; }
gitx() { GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GIT_LITERAL_PATHSPECS=1 git -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@"; }

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --source) [ $# -ge 2 ] || usage; source_dir="$2"; shift 2 ;;
      --out) [ $# -ge 2 ] || usage; out="$2"; shift 2 ;;
      --hidden-out) [ $# -ge 2 ] || usage; hidden_out="$2"; shift 2 ;;
      --manifest) [ $# -ge 2 ] || usage; manifest="$2"; shift 2 ;;
      *) usage ;;
    esac
  done
  [ -n "$source_dir" ] && [ -n "$out" ] && [ -n "$hidden_out" ] || usage
}

parse_manifest() {
  [ -f "$manifest" ] || refuse "no manifest at $manifest"
  local line t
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
  for t in "${tasks[@]}"; do
    [[ "$t" =~ ^[a-z0-9][a-z0-9-]*$ ]] || refuse "task name is not a plain lower-case slug: $t"
  done
  [ "$(printf '%s\n' "${tasks[@]}" | sort | uniq -d | wc -l | tr -d ' ')" = 0 ] || refuse "duplicate task name in the manifest"
}

resolve() {
  local p="$1" tail="" base
  case "$p" in /*) ;; *) p="$PWD/$p" ;; esac
  while [ ! -e "$p" ]; do
    [ ! -L "$p" ] || refuse "dangling symbolic link in a path: $p"
    base=$(basename -- "$p")
    case "$base" in ..|.) refuse "a path with .. or . in a part that does not exist yet: $1" ;; esac
    tail="/$base$tail"; p=$(dirname -- "$p")
  done
  [ -d "$p" ] || refuse "not a folder: $p"
  printf '%s%s\n' "$(cd "$p" && pwd -P)" "$tail"
}

nested() {
  case "$1/" in "$2"/*) refuse "$3 is inside $4" ;; esac
  case "$2/" in "$1"/*) refuse "$4 is inside $3" ;; esac
}

check_paths() {
  [ -d "$source_dir" ] || refuse "source is not a folder: $source_dir"
  source_dir=$(resolve "$source_dir"); out=$(resolve "$out"); hidden_out=$(resolve "$hidden_out")
  nested "$out" "$hidden_out" "the output folder" "the hidden output folder"
  nested "$out" "$source_dir" "the output folder" "the source clone"
  nested "$hidden_out" "$source_dir" "the hidden output folder" "the source clone"
  local d
  for d in "$out" "$hidden_out"; do
    [ ! -e "$d" ] || [ -z "$(ls -A "$d")" ] || refuse "the output folder is not empty: $d"
  done
}

check_source() {
  [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || refuse "the manifest commit is empty or not 40 lower-case hex characters, so the source is not pinned. Fetch the clone, then record its commit in the manifest"
  local head
  head=$(gitx -C "$source_dir" rev-parse HEAD 2>/dev/null) || refuse "source is not a git clone: $source_dir"
  [ "$head" = "$commit" ] || refuse "the clone HEAD ($head) differs from the pinned commit ($commit)"
  local v
  v=$(gitx -C "$source_dir" config --local --includes --name-only --get-regexp '^(filter\.|core\.hookspath$|core\.sshcommand$|include\.|includeif\.|extensions\.partialclone$|remote\..*\.promisor$)' || true)
  [ -z "$v" ] || refuse "the source clone config has a filter, include, core.hooksPath, core.sshCommand, partialclone or promisor entry"
}

stage_task() {
  local t="$1" prefix="$practice_dir/$1" meta path mode type oid rel part n=0 f real
  local -a parts
  mkdir -p "$stage/$t"
  while IFS= read -r -d '' rec; do
    meta="${rec%%$'\t'*}"; path="${rec#*$'\t'}"
    case "$path" in *$'\n'*|*$'\r'*) refuse "exercise $t has a path with a newline or carriage return" ;; esac
    read -r mode type oid <<< "$meta"
    case "$mode" in 120000|160000) refuse "exercise $t contains a symbolic link or submodule" ;; esac
    [ "$type" = blob ] || refuse "exercise $t has an entry that is not a file: $path"
    case "$path" in "$prefix"/*) ;; *) refuse "unexpected path in exercise $t: $path" ;; esac
    rel="${path#"$prefix"/}"
    IFS=/ read -r -a parts <<< "$rel"
    for part in "${parts[@]}"; do
      case "$part" in ""|.|..) refuse "exercise $t has a path part that is empty, . or ..: $path" ;; esac
    done
    f="$stage/$t/$rel"
    if command -v realpath >/dev/null 2>&1; then
      real=$(realpath -m -- "$f" 2>/dev/null) || real="$f"
      case "$real" in "$stage/$t"/*) ;; *) refuse "exercise $t has a path that leaves its folder: $path" ;; esac
    fi
    mkdir -p "$(dirname -- "$f")"
    gitx -C "$source_dir" cat-file blob "$oid" > "$f" || refuse "cannot read a file of exercise $t from the pinned commit"
    n=$((n + 1))
  done < <(gitx -C "$source_dir" ls-tree -r -z --full-tree "$commit" -- "$prefix")
  [ "$n" -gt 0 ] || refuse "exercise missing from the clone at the pinned commit: $t. The task list was picked by name and is unverified against the Aider copy"
  local d="$stage/$t"
  [ -f "$d/Cargo.toml" ] && [ -d "$d/src" ] && [ -f "$d/.docs/instructions.md" ] || refuse "exercise $t lacks Cargo.toml, src or .docs/instructions.md"
  [ -n "$(find "$d/tests" -type f -print -quit 2>/dev/null)" ] || refuse "exercise $t has no test files"
}

build_task() {
  local d="$stage/$1" b="$out/builder/$1" h="$hidden_out/$1"
  local g=(-c core.hooksPath=/dev/null -c user.name=benchmark -c user.email=benchmark@invalid -c commit.gpgsign=false)
  mkdir -p "$b/.docs" "$h"
  cp -RP "$d/Cargo.toml" "$d/src" "$b/"
  cp -P "$d/.docs/instructions.md" "$b/.docs/"
  [ ! -f "$d/.docs/instructions.append.md" ] || cp -P "$d/.docs/instructions.append.md" "$b/.docs/"
  cp -RP "$d/tests" "$h/"
  gitx -C "$b" init -q -b benchmark
  gitx -C "$b" "${g[@]}" add -A
  gitx -C "$b" "${g[@]}" commit -q -m "stub for $1"
}

parse_args "$@"
parse_manifest
check_paths
check_source
stage=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$stage"' EXIT
for t in "${tasks[@]}"; do stage_task "$t"; done
(umask 077; mkdir -p "$hidden_out"); chmod 700 "$hidden_out"
mkdir -p "$out"
for t in "${tasks[@]}"; do build_task "$t"; done
bash "$HERE/check-hidden.sh" --builder "$out/builder" --hidden "$hidden_out"
echo "prepared ${#tasks[@]} tasks: builders under $out, hidden tests under $hidden_out"
