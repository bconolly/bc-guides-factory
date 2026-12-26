#!/usr/bin/env bash
set -u
export LC_ALL=C
root=""; missing_only=0; failed=0; named=0; sandbox_gone=""; brew_needed=0
usage() { echo "Usage: doctor.sh [--missing] [--root <folder holding etc/os-release and proc/version>]" >&2; exit 2; }
while [ $# -gt 0 ]; do
  case "$1" in
    --missing) missing_only=1 ;;
    --root) [ $# -ge 2 ] || usage; root="$2"; shift ;;
    *) usage ;;
  esac
  shift
done

case "$root" in ""|/*) ;; *) root="$PWD/$root" ;; esac
builtin cd / || exit 1
found() { local p; p=$(builtin type -P "$1" 2>/dev/null) && [ -x "$p" ]; }
git_is_placeholder() {
  [ "$system" = mac ] && [ "$(builtin type -P git)" -ef "$root/usr/bin/git" ] && ! command xcode-select -p >/dev/null 2>&1
}
os_ids() {
  local f line ids=""
  for f in "$root/etc/os-release" "$root/usr/lib/os-release"; do
    [ -f "$f" ] && [ -r "$f" ] || continue
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in ID=*|ID_LIKE=*) line=${line#*=}; line=${line//\"/}; line=${line//\'/}; ids="$ids $line" ;; esac
    done < "$f"
    break
  done
  printf '%s ' "$ids"
}
kernel_is_wsl1() {
  local v=""
  [ -r "$root/proc/version" ] || return 1
  IFS= read -r v < "$root/proc/version" || true
  shopt -s nocasematch
  local rc=1
  if [[ $v == *microsoft* && $v != *wsl2* && $v != *microsoft-standard* ]]; then rc=0; fi
  shopt -u nocasematch
  return "$rc"
}
system=unknown; sandbox=0; wsl1=0
case "$(command uname -s 2>/dev/null)" in
  Darwin) system=mac ;;
  MINGW*|MSYS*|CYGWIN*) system=windows ;;
  Linux)
    sandbox=1
    case "$(os_ids)" in
      *" debian "*|*" ubuntu "*) system=apt ;;
      *" fedora "*) system=dnf ;;
    esac
    ! kernel_is_wsl1 || wsl1=1 ;;
esac

ok() { [ "$missing_only" = 1 ] || echo "OK       $1"; }
miss() {
  local name="$1" level="$2" why="$3" fix=""
  case "$system" in mac) fix="$4" ;; apt) fix="$5" ;; dnf) fix="$6" ;; esac
  if [ "$level" = required ]; then failed=1; else name="$name (optional)"; fi
  named=1
  echo "MISSING  $name: $why"
  [ -z "$fix" ] || echo "         To fix: $fix"
  case "$fix" in "brew install "*) brew_needed=1 ;; esac
}
tool() {
  local name="$1" package="$2" mac="$3" why="$4"
  if found "$name" && ! { [ "$name" = git ] && git_is_placeholder; }; then ok "$name"; return 0; fi
  miss "$name" required "$why" "$mac" "sudo apt-get install $package" "sudo dnf install $package"
}
claude_update() {
  local path link
  path=$(builtin type -P claude)
  link=$(command readlink "$path" 2>/dev/null) || link=""
  update="claude update"; update_note=""
  case "$link $path" in
    */Caskroom/claude-code@latest/*) update="brew upgrade claude-code@latest" ;;
    */Caskroom/claude-code/*) update="brew upgrade claude-code" ;;
    */node_modules/@anthropic-ai/claude-code/*) update="$npm"; update_note="Do not use sudo with it." ;;
    */.local/share/claude/versions/*) ;;
    *)
      case "$system" in
        mac) update_note="If Homebrew installed it, claude update does nothing: run brew upgrade claude-code (or brew upgrade claude-code@latest)." ;;
        apt)
          if [ -f "$root/etc/apt/sources.list.d/claude-code.list" ] && [ "$path" -ef "$root/usr/bin/claude" ]; then update="sudo apt update && sudo apt upgrade claude-code"
          else update_note="If apt installed it, run sudo apt update && sudo apt upgrade claude-code instead."; fi ;;
        dnf)
          if [ -f "$root/etc/yum.repos.d/claude-code.repo" ] && [ "$path" -ef "$root/usr/bin/claude" ]; then update="sudo dnf upgrade claude-code"
          else update_note="If dnf installed it, run sudo dnf upgrade claude-code instead."; fi ;;
      esac ;;
  esac
}
claude_code() {
  local min_major=2 min_minor=1 min_patch=295 out="" version why update update_note again="" re='^([0-9]{1,6})\.([0-9]{1,6})\.([0-9]{1,6})'
  local npm="npm install -g @anthropic-ai/claude-code@latest"
  if ! found claude; then
    miss "Claude Code" required "Armature's agents, skills and hooks run in it (install guide: https://code.claude.com/docs/en/setup)" \
      "brew install --cask claude-code" "$npm" "$npm"
    case "$system" in
      apt|dnf)
        echo "         That command needs Node.js 18 or later. Do not use sudo with it."
        echo "         The install guide above also has an installer that needs no Node.js." ;;
    esac
    return 0
  fi
  out="$(command claude --version </dev/null 2>/dev/null)"
  if [[ $out =~ $re ]]; then
    version="${BASH_REMATCH[0]}"
    if [ $((10#${BASH_REMATCH[1]})) -gt "$min_major" ] || { [ $((10#${BASH_REMATCH[1]})) -eq "$min_major" ] &&
      { [ $((10#${BASH_REMATCH[2]})) -gt "$min_minor" ] || { [ $((10#${BASH_REMATCH[2]})) -eq "$min_minor" ] && [ $((10#${BASH_REMATCH[3]})) -ge "$min_patch" ]; }; }; }; then
      ok "Claude Code $version"; return 0
    fi
    why="version $version, but $min_major.$min_minor.$min_patch or later is needed: older ones ignore the setting that makes the plan gate block when its hook fails"
  else
    why="claude --version gave no version number; $min_major.$min_minor.$min_patch or later is needed"
    again="If that does not work, install it again with the guide: https://code.claude.com/docs/en/setup"
  fi
  claude_update
  miss "Claude Code" required "$why" "$update" "$update" "$update"
  [ "$system" != unknown ] || return 0
  [ -z "$update_note" ] || echo "         $update_note"
  [ -z "$again" ] || echo "         $again"
}
bwrap_starts() { command bwrap --unshare-user --unshare-pid --unshare-net --ro-bind / / --proc /proc /bin/sh -c : </dev/null >/dev/null 2>&1; }
# The documented profile attaches to /usr/bin/bwrap and tee overwrites, so any other layout gets only the guide.
apparmor_fix_applies() {
  local setting="$root/proc/sys/kernel/apparmor_restrict_unprivileged_userns" value="" bin="$root/usr/bin/bwrap" profile="$root/etc/apparmor.d/bwrap"
  case "$system" in apt|dnf) ;; *) return 1 ;; esac
  [ -f "$setting" ] && [ -r "$setting" ] || return 1
  IFS= read -r value < "$setting" || true
  [ "$value" = 1 ] && [ "$(builtin type -P bwrap)" -ef "$bin" ] && [ ! -L "$bin" ] && [ ! -e "$profile" ] && [ ! -L "$profile" ]
}
apparmor_fix() {
  printf '%s\n' \
    "         Ubuntu's AppArmor setting is on, the likely cause." \
    "         These commands change a system security setting: they let bubblewrap, and only bubblewrap, use a feature Ubuntu blocks by default." \
    "         To fix, run:" \
    "           printf '%s\\n' \\" \
    "             'abi <abi/4.0>,' \\" \
    "             'include <tunables/global>' \\" \
    "             '' \\" \
    "             'profile bwrap /usr/bin/bwrap flags=(unconfined) {' \\" \
    "             '  userns,' \\" \
    "             '  include if exists <local/bwrap>' \\" \
    "             '}' | sudo tee /etc/apparmor.d/bwrap > /dev/null" \
    "           sudo systemctl reload apparmor" \
    "         Then restart Claude Code."
}
sandbox_tool() {
  if found "$1"; then ok "$1"; return 0; fi
  sandbox_gone="$sandbox_gone $1"
  miss "$1" required "Claude Code's Bash sandbox uses it" "" "sudo apt-get install $2" "sudo dnf install $2"
}
sandbox_checks() {
  sandbox_tool bwrap bubblewrap
  sandbox_tool socat socat
  [ -z "$sandbox_gone" ] || echo "Claude Code's Bash sandbox is on in .claude/settings.json and needs bubblewrap and socat (missing:$sandbox_gone). Claude Code refuses to start without them."
  { [ "$wsl1" = 0 ] && found bwrap; } || return 0
  if bwrap_starts; then ok "bwrap starts"; return 0; fi
  miss "bwrap start" required "bubblewrap is installed but cannot start here, so Claude Code would refuse to start. Ubuntu's AppArmor can cause this, and so can running this inside a sandbox. See https://code.claude.com/docs/en/sandbox-troubleshooting" "" "" ""
  ! apparmor_fix_applies || apparmor_fix
}
computer_checks() {
  claude_code
  tool jq jq "brew install jq" "the plan gate refuses every edit without it"
  tool git git "xcode-select --install" "plan approval, reviews and upgrades use it"
  tool find findutils "" "the installer uses it to list the files it copies"
  tool awk gawk "" "the installer uses it to read CLAUDE.md"
  tool cmp diffutils "" "the installer uses it to compare your files with the template"
  if found sha256sum || found shasum; then ok "sha256sum or shasum"
  else miss "sha256sum or shasum" optional "without one, a later upgrade cannot tell your edits from old template text" \
    "" "sudo apt-get install coreutils" "sudo dnf install coreutils"; fi
  [ "$sandbox" = 0 ] || sandbox_checks
}

if [ "$system" = windows ]; then
  failed=1
  echo "MISSING  WSL2: this is a native Windows shell, where Claude Code's Bash sandbox does not run. Run Claude Code inside WSL2."
  echo "         To fix: wsl --install"
  echo "Run that in PowerShell as administrator, restart the computer, then run this check again inside WSL2."
else
  if [ "$wsl1" = 1 ]; then
    failed=1
    echo "MISSING  WSL2: Claude Code's Bash sandbox is on in .claude/settings.json and needs WSL2. This looks like WSL1, where Claude Code refuses to start. In PowerShell, find the name with wsl -l -v"
    echo "         To fix: wsl --set-version <distro> 2"
  fi
  computer_checks
  if [ "$system" = unknown ] && { [ "$missing_only" = 0 ] || [ "$named" = 1 ]; }; then
    echo "This system is unknown, so no fix command is given. Install anything named above with your system's own tools."
  fi
  if [ "$brew_needed" = 1 ] && ! found brew; then echo "Homebrew is not installed, and the brew commands above need it: see https://brew.sh"; fi
fi
[ "$missing_only" = 1 ] || echo "Nothing was installed or changed."
exit "$failed"
