INSTRUCTION_PATHS=(.claude .mcp.json CLAUDE.md CLAUDE.local.md)
ROOT_MIRROR_PATHS=(.github "${INSTRUCTION_PATHS[@]}")
TASK_GUARD_PATHS=(template install.sh "${ROOT_MIRROR_PATHS[@]}")
source "${BASH_SOURCE[0]%/*}/../../template/.github/scripts/check-patterns.sh" || { echo "refusing: check-patterns.sh missing" >&2; exit 2; }

GRADE_MANIFEST_RE='(^|/)(Cargo\.(toml|lock)|build\.rs|rust-toolchain(\.toml)?|\.cargo/config(\.toml)?|package(-lock)?\.json|yarn\.lock|pnpm-lock\.yaml|pyproject\.toml|setup\.(py|cfg)|tox\.ini|pytest\.ini|conftest\.py|go\.(mod|sum|work)|[Mm]akefile|GNUmakefile|jest\.config\.[^/]+|vitest\.config\.[^/]+|tsconfig\.json|\.npmrc|noxfile\.py|\.pytest\.ini|sitecustomize\.py|[^/]+\.pth)$'

refuse() { echo "refusing: $1" >&2; exit 2; }

git_safe_env() {
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_OBJECT_DIRECTORY -u GIT_COMMON_DIR -u GIT_CONFIG_PARAMETERS -u GIT_CEILING_DIRECTORIES \
    -u GIT_CONFIG_KEY_3 -u GIT_CONFIG_VALUE_3 \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GIT_LITERAL_PATHSPECS=1 \
    GIT_CONFIG_COUNT=3 GIT_CONFIG_KEY_0=core.fsmonitor GIT_CONFIG_VALUE_0=false \
    GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null \
    GIT_CONFIG_KEY_2=core.attributesFile GIT_CONFIG_VALUE_2=/dev/null "$@"
}

gitx() { git_safe_env git "$@"; }

touches_task_guard() {
  [ -n "$(gitx -C "$1" diff-tree -r --no-renames --name-only "$2" "$3" -- "${TASK_GUARD_PATHS[@]}")" ]
}

git_config_unsafe() {
  local v rc=0
  v=$(gitx -C "$1" config --local --includes --name-only --get-regexp '^(filter\.|core\.hookspath$|core\.sshcommand$|include\.|includeif\.|extensions\.partialclone$|remote\..*\.promisor$)') || rc=$?
  [ "$rc" -le 1 ] || return 0
  [ -n "$v" ]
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
