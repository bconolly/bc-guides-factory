gitx() { GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 GIT_LITERAL_PATHSPECS=1 git -c core.fsmonitor=false -c core.hooksPath=/dev/null -c core.attributesFile=/dev/null "$@"; }

git_config_unsafe() {
  local v
  v=$(gitx -C "$1" config --local --includes --name-only --get-regexp '^(filter\.|core\.hookspath$|core\.sshcommand$|include\.|includeif\.|extensions\.partialclone$|remote\..*\.promisor$)' || true)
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
