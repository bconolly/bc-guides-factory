#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
check() { if eval "$2"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
T=$(mktemp -d) || exit 1
trap 'rm -rf -- "${T:?}"' EXIT
DOCTOR="$ROOT/scripts/doctor.sh"
ALL="claude jq git find awk cmp sha256sum shasum bwrap socat"
SYSTEMS="mac debian ubuntu mint fedora rocky wsl2ubuntu wsl2fedora wsl1 arch freebsd"
fake() { printf '#!/bin/sh\n%s\n' "$2" > "$1"; chmod +x "$1"; }
without() { local s="$1" t; shift; for t; do rm -f -- "${T:?}/s/$s/bin/$t"; done; }
setup() {
  local s="$1" d="${T:?}/s/$1" os="" kernel="6.8.0-generic" u=Linux t
  mkdir -p "$d/etc" "$d/proc" "$d/bin"
  case $s in
    mac) u=Darwin ;;
    debian) os='ID=debian' ;;
    ubuntu) os=$'ID=ubuntu\nID_LIKE=debian' ;;
    mint) os=$'ID=linuxmint\nID_LIKE="ubuntu debian"' ;;
    fedora) os='ID=fedora' ;;
    rocky) os=$'ID="rocky"\nID_LIKE="rhel centos fedora"' ;;
    wsl2ubuntu) os=$'ID=ubuntu\nID_LIKE=debian'; kernel="5.15.153.1-microsoft-standard-WSL2" ;;
    wsl2fedora) os='ID=fedora'; kernel="5.15.153.1-microsoft-standard-WSL2" ;;
    wsl1) os=$'ID=ubuntu\nID_LIKE=debian'; kernel="4.4.0-19041-Microsoft" ;;
    arch) os=$'ID=arch\nID_LIKE=debianish' ;;
    freebsd) u=FreeBSD ;;
    msys) u=MSYS_NT-10.0-19045 ;; mingw) u=MINGW64_NT-10.0-19045 ;; cygwin) u=CYGWIN_NT-10.0 ;;
  esac
  printf '%s\n' "$os" > "$d/etc/os-release"
  printf 'Linux version %s\n' "$kernel" > "$d/proc/version"
  without "$s" uname brew xcode-select $ALL
  fake "$d/bin/uname" "echo $u"
  ln -sf "$(command -v readlink)" "$d/bin/readlink"
  for t in $ALL brew; do fake "$d/bin/$t" 'exit 0'; done
  fake "$d/bin/claude" 'echo "2.1.358 (Claude Code)"'
}
doc() { local s="$1"; shift; OUT=$(PATH="$T/s/$s/bin" "$BASH" "$DOCTOR" --root "$T/s/$s" "$@" </dev/null 2>&1); RC=$?; }
named() { sed -n 's/^MISSING  \([^:]*\):.*/\1/p' <<<"$OUT" | LC_ALL=C sort | paste -sd, -; }
fixes() { sed -n 's/^         To fix: //p' <<<"$OUT"; }
has() { grep -qF -- "$1" <<<"$OUT"; }
ctrl() { LC_ALL=C grep -q $'[\x01-\x08\x0b-\x1f\x7f]' <<<"$OUT"; }
linux_like() { case $1 in mac|freebsd) return 1 ;; esac; }
family() {
  case $1 in
    mac) echo mac ;; debian|ubuntu|mint|wsl2ubuntu|wsl1) echo apt ;;
    fedora|rocky|wsl2fedora) echo dnf ;; *) echo none ;;
  esac
}

for s in $SYSTEMS; do
  setup "$s"; doc "$s"
  if [ "$s" = wsl1 ]; then
    check "$s: a complete computer still needs WSL2" '[ "$RC" = 1 ] && [ "$(named)" = WSL2 ]'
  else
    check "$s: a complete computer passes" '[ "$RC" = 0 ] && [ -z "$(named)" ] && [ -z "$(fixes)" ] && has "OK       jq"'
  fi
done
setup ubuntu; doc ubuntu --missing
check "--missing prints nothing on a complete computer" '[ "$RC" = 0 ] && [ -z "$OUT" ]'
doc ubuntu
check "the report says nothing was changed" 'has "Nothing was installed or changed."'

fix_is() {
  setup "$1"; without "$1" "$2"; doc "$1"
  check "$1: the fix for $2 is '$3'" "[ \"\$(fixes | head -1)\" = '$3' ]"
}
for s in debian ubuntu mint wsl2ubuntu; do
  for p in jq:jq git:git bwrap:bubblewrap socat:socat find:findutils awk:gawk cmp:diffutils; do
    fix_is "$s" "${p%:*}" "sudo apt-get install ${p#*:}"
  done
done
for s in fedora rocky wsl2fedora; do
  for p in jq:jq git:git bwrap:bubblewrap socat:socat find:findutils awk:gawk cmp:diffutils; do
    fix_is "$s" "${p%:*}" "sudo dnf install ${p#*:}"
  done
done
fix_is mac jq 'brew install jq'
fix_is mac git 'xcode-select --install'
fix_is mac claude 'brew install --cask claude-code'
fix_is ubuntu claude 'npm install -g @anthropic-ai/claude-code@latest'
setup ubuntu; without ubuntu sha256sum; doc ubuntu
check "either sha256 tool is enough" '[ "$RC" = 0 ] && [ -z "$(named)" ]'
without ubuntu shasum; doc ubuntu
check "a missing optional tool is named and exits 0" '[ "$RC" = 0 ] && [ "$(named)" = "sha256sum or shasum (optional)" ] && [ "$(fixes)" = "sudo apt-get install coreutils" ]'
setup mac; without mac socat bwrap; doc mac
check "mac needs no bubblewrap or socat" '[ "$RC" = 0 ] && ! has bwrap && ! has socat'
setup mac; without mac jq brew; doc mac
check "mac without Homebrew says where to get it, and prints no installer command" 'has "Homebrew is not installed" && has "https://brew.sh" && ! has curl'
setup mac; without mac jq; doc mac
check "mac with Homebrew says nothing about installing it" '! has "Homebrew is not installed"'

setup ubuntu; without ubuntu bwrap socat; doc ubuntu
check "both sandbox tools missing are summed up in the old words" 'has "needs bubblewrap and socat (missing: bwrap socat)"'
setup wsl1; doc wsl1
check "WSL1 keeps the old warning and advice" 'has "needs WSL2. This looks like WSL1" && [ "$(fixes)" = "wsl --set-version <distro> 2" ]'
for s in msys mingw cygwin; do
  setup "$s"; without "$s" jq git; doc "$s"
  check "$s: native Windows is told WSL2 is needed" '[ "$RC" = 1 ] && [ "$(named)" = WSL2 ] && has "native Windows" && [ "$(fixes)" = "wsl --install" ]'
done
for s in arch freebsd; do
  setup "$s"; without "$s" jq claude; doc "$s"
  check "$s: an unknown system is said to be unknown and gets no command" '[ "$RC" = 1 ] && [ "$(named)" = "Claude Code,jq" ] && has "system is unknown" && [ -z "$(fixes)" ] && ! grep -qE "sudo|brew|apt-get|dnf|npm" <<<"$OUT"'
done
setup ubuntu; rm -f -- "${T:?}/s/ubuntu/etc/os-release"; mkdir -p "$T/s/ubuntu/usr/lib"; printf 'ID=fedora\n' > "$T/s/ubuntu/usr/lib/os-release"; without ubuntu jq; doc ubuntu
check "usr/lib/os-release is read when etc/os-release is absent" '[ "$(fixes)" = "sudo dnf install jq" ]'
rm -f -- "${T:?}/s/ubuntu/usr/lib/os-release"; doc ubuntu
check "a Linux with no os-release is unknown" 'has "system is unknown" && [ -z "$(fixes)" ]'
setup ubuntu; printf 'ID=$(touch %s/sourced)\nX=`touch %s/sourced`\n' "$T" "$T" > "$T/s/ubuntu/etc/os-release"; doc ubuntu
check "os-release is read as text, never run" '[ ! -e "$T/sourced" ]'
setup ubuntu; without ubuntu uname; doc ubuntu
check "a computer without uname is unknown, not a crash" 'has "system is unknown" && ! has "command not found"'
setup ubuntu; without ubuntu $ALL uname brew; doc ubuntu
check "the check works with no tool at all" '[ "$RC" = 1 ] && has "MISSING  jq" && ! has "command not found"'

claude_is() { setup ubuntu; fake "$T/s/ubuntu/bin/claude" "$1"; doc ubuntu; }
claude_is 'echo "2.1.294 (Claude Code)"'
check "an older Claude Code is missing, with the update command" '[ "$RC" = 1 ] && [ "$(named)" = "Claude Code" ] && has "2.1.294" && has "2.1.295" && [ "$(fixes)" = "claude update" ]'
for v in 2.1.295 2.2.0 3.0.0 2.1.1000; do
  claude_is "echo '$v (Claude Code)'"
  check "Claude Code $v passes" '[ "$RC" = 0 ]'
done
for v in 1.9.999 2.0.999; do
  claude_is "echo '$v (Claude Code)'"
  check "Claude Code $v is too old" '[ "$RC" = 1 ]'
done
claude_is 'exit 1'
check "a Claude Code that will not report a version is missing" '[ "$RC" = 1 ] && [ "$(named)" = "Claude Code" ]'
claude_is 'printf "\033]0;x\007junk\n"'
check "control characters in a bad version line are not printed" '[ "$RC" = 1 ] && ! ctrl'
claude_is 'printf "2.1.358\033[31m\n"'
check "control characters after a good version are not printed" '[ "$RC" = 0 ] && ! ctrl'

old='echo "2.1.200 (Claude Code)"'
NPM='npm install -g @anthropic-ai/claude-code@latest'
extra() { sed -n '/^         To fix: /,$p' <<<"$OUT" | sed -n 's/^         //p' | grep -v '^To fix: '; }
installed_at() {
  local s="$1" where="$2" d="$T/s/$1"
  setup "$s"; rm -rf -- "${d:?}/opt"; mkdir -p "$d/opt/$(dirname "$where")"
  fake "$d/opt/$where" "$old"; ln -sf "$d/opt/$where" "$d/bin/claude"
}
update_is() {
  doc "$2"; want_fix="$3"; want_extra="$4"
  check "$1: an old Claude Code gets '$3'" '[ "$RC" = 1 ] && [ "$(named)" = "Claude Code" ] && [ "$(fixes)" = "$want_fix" ] && [ "$(extra)" = "$want_extra" ] && ! has "Homebrew is not installed"'
}
for s in mac ubuntu fedora; do
  installed_at "$s" Caskroom/claude-code/2.1.200/claude; without "$s" brew
  update_is "$s Homebrew stable" "$s" 'brew upgrade claude-code' ''
  installed_at "$s" Caskroom/claude-code@latest/2.1.200/claude
  update_is "$s Homebrew latest" "$s" 'brew upgrade claude-code@latest' ''
  installed_at "$s" lib/node_modules/@anthropic-ai/claude-code/bin/claude.exe
  update_is "$s npm" "$s" "$NPM" 'Do not use sudo with it.'
  installed_at "$s" home/.local/share/claude/versions/2.1.200
  update_is "$s native installer" "$s" 'claude update' ''
done
by_brew='If Homebrew installed it, claude update does nothing: run brew upgrade claude-code (or brew upgrade claude-code@latest).'
by_apt='If apt installed it, run sudo apt update && sudo apt upgrade claude-code instead.'
by_dnf='If dnf installed it, run sudo dnf upgrade claude-code instead.'
for p in mac:"$by_brew" ubuntu:"$by_apt" fedora:"$by_dnf"; do
  s=${p%%:*}; setup "$s"; fake "$T/s/$s/bin/claude" "$old"
  update_is "$s unknown install" "$s" 'claude update' "${p#*:}"
done
repo_install() {
  setup "$1"; local d="$T/s/$1"; mkdir -p "$d/usr/bin" "$(dirname "$d$2")"; : > "$d$2"
  fake "$d/bin/claude" "$old"; ln -sf ../../bin/claude "$d/usr/bin/claude"
}
repo_install ubuntu /etc/apt/sources.list.d/claude-code.list
update_is "apt repository" ubuntu 'sudo apt update && sudo apt upgrade claude-code' ''
rm -f -- "${T:?}/s/ubuntu/usr/bin/claude"; fake "$T/s/ubuntu/usr/bin/claude" 'exit 0'
update_is "another claude beside an apt one" ubuntu 'claude update' "$by_apt"
repo_install ubuntu /etc/apt/sources.list.d/claude-code.list; rm -f -- "${T:?}/s/ubuntu/etc/apt/sources.list.d/claude-code.list"
update_is "/usr/bin/claude with no apt repository" ubuntu 'claude update' "$by_apt"
repo_install fedora /etc/yum.repos.d/claude-code.repo
update_is "dnf repository" fedora 'sudo dnf upgrade claude-code' ''
rm -f -- "${T:?}/s/ubuntu/etc/apt/sources.list.d/claude-code.list" "${T:?}/s/fedora/etc/yum.repos.d/claude-code.repo"
again='If that does not work, install it again with the guide: https://code.claude.com/docs/en/setup'
setup ubuntu; fake "$T/s/ubuntu/bin/claude" 'exit 1'; doc ubuntu
check "no version number: says so, and how to install it again" '[ "$RC" = 1 ] && has "claude --version gave no version number; 2.1.295 or later is needed" && [ "$(fixes)" = "claude update" ] && [ "$(extra)" = "$by_apt"$'"'"'\n'"'"'"$again" ]'
for s in arch freebsd; do
  setup "$s"; fake "$T/s/$s/bin/claude" "$old"; doc "$s"
  check "$s: an old Claude Code on an unknown system gets no command" '[ "$RC" = 1 ] && [ -z "$(fixes)" ] && ! grep -qE "sudo|brew|apt|dnf|npm|claude update" <<<"$OUT"'
done
for s in ubuntu fedora; do
  setup "$s"; without "$s" claude; doc "$s"
  check "$s: the npm command comes with its warning and the other installer" 'has "That command needs Node.js 18 or later. Do not use sudo with it." && has "The install guide above also has an installer that needs no Node.js." && ! has "curl"'
done
setup mac; without mac claude; doc mac
check "mac: no npm advice" '! has Node.js && ! has sudo'
setup msys; doc msys
check "native Windows: PowerShell as administrator, then a restart" 'has "Run that in PowerShell as administrator, restart the computer, then run this check again inside WSL2."'

setup ubuntu; printf 'ID=\033]0;pwn\007\nPRETTY_NAME="\033[31mpwn"\n' > "$T/s/ubuntu/etc/os-release"; without ubuntu jq; doc ubuntu
check "nothing from os-release reaches the terminal" 'has "system is unknown" && ! ctrl && ! has pwn'
setup ubuntu; fake "$T/s/ubuntu/bin/uname" 'printf "\033]0;pwn\007\n"'; doc ubuntu
check "nothing from uname reaches the terminal" 'has "system is unknown" && ! ctrl && ! has pwn'
setup ubuntu; fake "$T/s/ubuntu/bin/bwrap" 'exit 1'; doc ubuntu
GUIDE='On Ubuntu, see https://code.claude.com/docs/en/sandbox-troubleshooting#apparmor-restriction-stops-bubblewrap'
guide_only() { [ "$RC" = 1 ] && [ "$(named)" = "bwrap start" ] && [[ $OUT == *"$GUIDE"$'\n'* ]] && [ -z "$(fixes)" ] && ! grep -qE 'sudo|systemctl|sysctl|apparmor\.d' <<<"$OUT"; }
check "a bubblewrap that cannot start is missing, with the guide and no command" 'guide_only'
d="$T/s/ubuntu"; mkdir -p "$d/proc/sys/kernel" "$d/usr/bin"; echo 1 > "$d/proc/sys/kernel/apparmor_restrict_unprivileged_userns"
fake "$d/usr/bin/bwrap" 'exit 1'; ln -sf ../usr/bin/bwrap "$d/bin/bwrap"; doc ubuntu
check "Ubuntu's AppArmor setting on: still the guide and no command" 'guide_only'
setup wsl1; fake "$T/s/wsl1/bin/bwrap" 'exit 1'; doc wsl1
check "WSL1 does not try to start bubblewrap" '[ "$(named)" = WSL2 ]'

mac_git() {
  setup mac; mkdir -p "$T/s/mac/usr/bin"; rm -f -- "${T:?}/s/mac/usr/bin/git" "${T:?}/git-ran"
  fake "$T/s/mac/bin/git" "echo ran > '$T/git-ran'"
  if [ "$1" = apple ]; then ln -s ../../bin/git "$T/s/mac/usr/bin/git"; else fake "$T/s/mac/usr/bin/git" 'exit 1'; fi
  [ -z "$2" ] || fake "$T/s/mac/bin/xcode-select" "$2"
  doc mac
}
mac_git apple 'exit 2'
check "mac: Apple's git placeholder without the Command Line Tools is missing" '[ "$RC" = 1 ] && [ "$(named)" = git ] && [ "$(fixes)" = "xcode-select --install" ]'
check "mac: the placeholder is never run, so it opens no dialog" '[ ! -e "$T/git-ran" ]'
mac_git apple ''
check "mac: the placeholder with no xcode-select is missing" '[ "$RC" = 1 ] && [ "$(named)" = git ]'
mac_git apple '[ "$*" = -p ]'
check "mac: Apple's git with the Command Line Tools passes" '[ "$RC" = 0 ] && has "OK       git"'
mac_git other 'exit 2'
check "mac: a git from elsewhere, such as Homebrew, passes without them" '[ "$RC" = 0 ] && has "OK       git"'
setup ubuntu; mkdir -p "$T/s/ubuntu/usr/bin"; ln -s ../../bin/git "$T/s/ubuntu/usr/bin/git"; doc ubuntu
check "Linux: /usr/bin/git is real and needs no xcode-select" '[ "$RC" = 0 ] && has "OK       git"'
for t in jq claude; do
  setup ubuntu; chmod -x "$T/s/ubuntu/bin/$t"; doc ubuntu
  want=$t; [ "$t" != claude ] || want="Claude Code"
  check "a file that cannot be executed does not count as $t" '[ "$RC" = 1 ] && [ "$(named)" = "$want" ] && ! has "version number"'
done

setup ubuntu; fake "$T/s/ubuntu/bin/bwrap" 'case " $* " in *" --proc "*) exit 1 ;; esac'; doc ubuntu
check "a bubblewrap that cannot mount /proc is missing" '[ "$RC" = 1 ] && [ "$(named)" = "bwrap start" ]'
setup ubuntu; fake "$T/s/ubuntu/bin/bwrap" "echo \"\$*\" > '$T/probe'"; doc ubuntu
check "the start probe makes the namespaces and /proc that the sandbox needs" '[ "$(cat "$T/probe")" = "--unshare-user --unshare-pid --unshare-net --ro-bind / / --proc /proc /bin/sh -c :" ]'

mkdir -p "$T/proj/rel"
for t in claude bwrap; do fake "$T/proj/rel/$t" "echo ran > '$T/rel-ran'; echo 2.1.358"; cp "$T/proj/rel/$t" "$T/proj/$t"; done
setup ubuntu; without ubuntu claude bwrap
OUT=$(cd "$T/proj" && PATH="rel::.:$T/s/ubuntu/bin" "$BASH" "$DOCTOR" --root "$T/s/ubuntu" 2>&1); RC=$?
check "a relative PATH entry never runs a program from the current folder" '[ ! -e "$T/rel-ran" ] && [ "$RC" = 1 ] && [ "$(named)" = "Claude Code,bwrap" ]'
setup ubuntu; without ubuntu jq; cp "$DOCTOR" "$T/relative.sh"
OUT=$(cd "$T" && PATH="$T/s/ubuntu/bin" "$BASH" ./relative.sh --root s/ubuntu 2>&1); RC=$?
check "a relative script path and a relative --root still work" '[ "$RC" = 1 ] && [ "$(fixes)" = "sudo apt-get install jq" ]'

setup ubuntu; without ubuntu jq
OUT=$(jq() { :; }; export -f jq; PATH="$T/s/ubuntu/bin" "$BASH" "$DOCTOR" --root "$T/s/ubuntu" 2>&1); RC=$?
check "an exported shell function does not stand in for a tool" '[ "$RC" = 1 ] && [ "$(named)" = jq ]'
OUT=$(PATH="$T/s/ubuntu/bin" ARMATURE_DOCTOR_ROOT="$T/s/mac" DOCTOR_ROOT="$T/s/mac" root="$T/s/mac" "$BASH" "$DOCTOR" --root "$T/s/ubuntu" 2>&1); RC=$?
check "the environment does not change the result" '[ "$RC" = 1 ] && [ "$(fixes)" = "sudo apt-get install jq" ]'
for a in --nope --root extra; do
  doc ubuntu "$a"
  check "bad arguments exit 2: $a" '[ "$RC" = 2 ]'
done

setup ubuntu; without ubuntu jq
for t in sudo apt-get dnf brew curl wget npm; do fake "$T/s/ubuntu/bin/$t" "echo ran > '$T/ran'"; done
mkdir -p "$T/home"; before=$(tree_of "$T/s/ubuntu"; tree_of "$T/home")
OUT=$(cd "$T/home" && HOME="$T/home" TMPDIR="$T/no/such" PATH="$T/s/ubuntu/bin" "$BASH" "$DOCTOR" --root "$T/s/ubuntu" 2>&1)
check "the check writes nothing and runs no printed command" '[ "$(tree_of "$T/s/ubuntu"; tree_of "$T/home")" = "$before" ] && [ ! -e "$T/ran" ] && has "MISSING  jq"'
check "the check makes no temporary file, so it works where none can be made" '[ -f "$DOCTOR" ] && ! grep -qE "<<|mktemp" "$DOCTOR"'

F="$T/factory"; mkdir -p "$F/scripts"; cp -R "$ROOT/install.sh" "$ROOT/template" "$ROOT/prebase-files.txt" "$F/"; cp "$DOCTOR" "$F/scripts/"
NB="$T/nb"; mkdir -p "$NB"; ln -s /usr/bin/* /bin/* "$NB"/ 2>/dev/null; rm -f -- "${NB:?}/claude" "${NB:?}/bwrap"
fake "$NB/claude" 'echo "2.1.358 (Claude Code)"'; fake "$NB/bwrap" 'exit 0'
[ -e "$NB/socat" ] || fake "$NB/socat" 'exit 0'
printf 'name=a\npurpose=b\nstack=Rust\ntest=t\nlint=l\ndeploy=d\n' > "$T/answers"
target() { local d; d=$(mktemp -d "$T/target.XXXXXX"); printf '%s' "$d"; }
inst() { OUT=$(env -u CLAUDECODE PATH="$NB" "$BASH" "$F/install.sh" --no-commit "$@" </dev/null 2>&1); RC=$?; }
d=$(target); inst --answers "$T/answers" "$d"
check "install on a complete computer prints no check lines" '[ "$RC" = 0 ] && ! has MISSING && ! has "needs bubblewrap"'
rm -f -- "${NB:?}/jq" "${NB:?}/bwrap" "${NB:?}/socat"
d=$(target); mkdir -p "$d/scripts" "$T/evil"; fake "$d/scripts/doctor.sh" "echo ran > '$T/evil-ran'"; fake "$T/evil/doctor.sh" "echo ran > '$T/evil-ran'"
OUT=$(cd "$d" && env -u CLAUDECODE PATH="$T/evil:$NB" "$BASH" "$F/install.sh" --no-commit --answers "$T/answers" . </dev/null 2>&1); RC=$?
check "install warns about what is missing and still exits 0" '[ "$RC" = 0 ] && has "MISSING  jq" && has "needs bubblewrap and socat (missing: bwrap socat)" && has "Done."'
check "install runs the check beside itself, never one from the target or PATH" '[ ! -e "$T/evil-ran" ]'
printf 'echo "DOCTOR-RAN $*"; exit 1\n' > "$F/scripts/doctor.sh"
d=$(target); inst --answers "$T/answers" "$d"
check "install asks the check for missing items only" '[ "$RC" = 0 ] && [ "$(grep -c "^DOCTOR-RAN --missing$" <<<"$OUT")" = 1 ]'
inst --upgrade --dry-run "$d"
check "a dry run does not run the check" '[ "$RC" = 0 ] && ! has DOCTOR-RAN'
inst --upgrade --nope "$d"
check "a refused run does not run the check" '[ "$RC" = 2 ] && ! has DOCTOR-RAN'
printf '[ /dev/stdin -ef /dev/null ] || echo DOCTOR-SEES-INPUT\n' > "$F/scripts/doctor.sh"
d=$(target); OUT=$(env -u CLAUDECODE PATH="$NB" "$BASH" "$F/install.sh" --no-commit "$d" <<<typed 2>&1); RC=$?
check "install gives the check none of the typed input" '[ "$RC" = 0 ] && ! has DOCTOR-SEES-INPUT'
rm -f -- "${F:?}/scripts/doctor.sh"
d=$(target); inst --answers "$T/answers" "$d"
check "install without the check beside it says so and carries on" '[ "$RC" = 0 ] && has "was not checked" && has "Done."'

for s in mac debian fedora; do
  setup "$s"; without "$s" sha256sum shasum; doc "$s"
  want=""; case $s in debian) want='sudo apt-get install coreutils' ;; fedora) want='sudo dnf install coreutils' ;; esac
  check "$s: the fix for no sha256 tool" '[ "$(named)" = "sha256sum or shasum (optional)" ] && [ "$(fixes)" = "$want" ]'
done
setup ubuntu; printf 'ID=ubuntu\n' > "$T/s/ubuntu/etc/os-release"; without ubuntu jq; doc ubuntu
check "Ubuntu is known by its own ID" '[ "$(fixes)" = "sudo apt-get install jq" ]'
for k in 4.19.128-microsoft-standard 5.4.0-Microsoft-WSL2; do
  setup wsl2ubuntu; echo "Linux version $k" > "$T/s/wsl2ubuntu/proc/version"; doc wsl2ubuntu
  check "kernel $k is WSL2, not WSL1" '[ "$RC" = 0 ] && [ -z "$(named)" ]'
done
claude_is 'echo "2.1.0300 (Claude Code)"'
check "a version with a leading zero is read as decimal" '[ "$RC" = 0 ] && ! has "value too great"'

why() {
  case $1 in
    "Claude Code") echo "Armature's agents, skills and hooks run in it (install guide: https://code.claude.com/docs/en/setup)" ;;
    jq) echo "the plan gate refuses every edit without it" ;;
    git) echo "plan approval, reviews and upgrades use it" ;;
    find) echo "the installer uses it to list the files it copies" ;;
    awk) echo "the installer uses it to read CLAUDE.md" ;;
    cmp) echo "the installer uses it to compare your files with the template" ;;
    bwrap|socat) echo "Claude Code's Bash sandbox uses it" ;;
    "bwrap start") echo "bubblewrap is installed but cannot start here, so Claude Code would refuse to start. Ubuntu's AppArmor can cause this, and so can running this inside a sandbox. On Ubuntu, see https://code.claude.com/docs/en/sandbox-troubleshooting#apparmor-restriction-stops-bubblewrap" ;;
    "sha256sum or shasum (optional)") echo "without one, a later upgrade cannot tell your edits from old template text" ;;
    WSL2) echo "Claude Code's Bash sandbox is on in .claude/settings.json and needs WSL2. This looks like WSL1, where Claude Code refuses to start. In PowerShell, find the name with wsl -l -v" ;;
  esac
}
fix_for() {
  local p
  case $1 in jq|git|socat) p=$1 ;; find) p=findutils ;; awk) p=gawk ;; cmp) p=diffutils ;; bwrap) p=bubblewrap ;; sha256*) p=coreutils ;; esac
  case "$2:$1" in
    *:WSL2) echo "wsl --set-version <distro> 2" ;;
    "mac:Claude Code") echo "brew install --cask claude-code" ;;
    mac:jq) echo "brew install jq" ;;
    mac:git) echo "xcode-select --install" ;;
    "apt:Claude Code"|"dnf:Claude Code") echo "npm install -g @anthropic-ai/claude-code@latest" ;;
    apt:"bwrap start"|dnf:"bwrap start") ;;
    apt:*) echo "sudo apt-get install $p" ;;
    dnf:*) echo "sudo dnf install $p" ;;
  esac
}
seed_rng 20261226
PROP=200; bad=0; seen_sys=""; seen_tool=""
for ((n = 0; n < PROP; n++)); do
  pick $SYSTEMS; s=$PICK; setup "$s"; gone=""
  for t in $ALL; do [ $((RANDOM % 3)) != 0 ] || gone="$gone $t"; done
  without "$s" $gone
  is_gone() { [[ " $gone " == *" $1 "* ]]; }
  want=(); req=0
  [ "$s" != wsl1 ] || { want+=(WSL2); req=1; }
  ! is_gone claude || { want+=("Claude Code"); req=1; }
  for t in jq git find awk cmp; do ! is_gone "$t" || { want+=("$t"); req=1; }; done
  if linux_like "$s"; then for t in bwrap socat; do ! is_gone "$t" || { want+=("$t"); req=1; }; done; fi
  if linux_like "$s" && [ "$s" != wsl1 ] && ! is_gone bwrap && [ $((RANDOM % 4)) = 0 ]; then
    fake "$T/s/$s/bin/bwrap" 'exit 1'; want+=("bwrap start"); req=1; gone="$gone bwrap-start"
  fi
  if is_gone sha256sum && is_gone shasum; then want+=("sha256sum or shasum (optional)"); fi
  expect=$([ "${#want[@]}" = 0 ] || printf '%s\n' "${want[@]}" | LC_ALL=C sort | paste -sd, -)
  doc "$s" --missing
  ok=1
  [ "$(named)" = "$expect" ] && [ "$RC" = "$req" ] || ok=0
  lines=""; cmds=""
  for t in ${want[@]+"${want[@]}"}; do
    lines+="$t: $(why "$t")"$'\n'; f=$(fix_for "$t" "$(family "$s")"); [ -z "$f" ] || cmds+="$f"$'\n'
  done
  [ "$(sed -n 's/^MISSING  //p' <<<"$OUT" | LC_ALL=C sort)" = "$(printf '%s' "$lines" | LC_ALL=C sort)" ] || ok=0
  [ "$(fixes | LC_ALL=C sort)" = "$(printf '%s' "$cmds" | LC_ALL=C sort)" ] || ok=0
  [ "$ok" = 1 ] || { bad=$((bad+1)); [ "$bad" -gt 3 ] || printf 'case %s %s gone=%s\nwant %s rc %s\ngot %s rc %s\n%s\n' "$n" "$s" "$gone" "$expect" "$req" "$(named)" "$RC" "$OUT"; }
  seen_sys="$seen_sys $s"; seen_tool="$seen_tool $gone"
done
count() { local x c=0; for x in $2; do [ "$x" != "$1" ] || c=$((c+1)); done; echo "$c"; }
low=""; line=""
for s in $SYSTEMS; do c=$(count "$s" "$seen_sys"); line="$line $s=$c"; [ "$c" -gt 0 ] || low="$low $s"; done
for t in $ALL bwrap-start; do c=$(count "$t" "$seen_tool"); line="$line -$t=$c"; [ "$c" -gt 0 ] || low="$low $t"; done
echo "property cases: $PROP:$line"
check "property: exactly the removed tools are named, on every system ($PROP cases)" '[ "$bad" = 0 ]'
check "property: every system and every removal occurred" '[ -z "$low" ]'

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
