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

setup ubuntu; printf 'ID=\033]0;pwn\007\nPRETTY_NAME="\033[31mpwn"\n' > "$T/s/ubuntu/etc/os-release"; without ubuntu jq; doc ubuntu
check "nothing from os-release reaches the terminal" 'has "system is unknown" && ! ctrl && ! has pwn'
setup ubuntu; fake "$T/s/ubuntu/bin/uname" 'printf "\033]0;pwn\007\n"'; doc ubuntu
check "nothing from uname reaches the terminal" 'has "system is unknown" && ! ctrl && ! has pwn'
setup ubuntu; fake "$T/s/ubuntu/bin/bwrap" 'exit 1'; doc ubuntu
check "a bubblewrap that cannot start is missing, with the guide and no command" '[ "$RC" = 1 ] && [ "$(named)" = "bwrap start" ] && has "sandbox-troubleshooting" && [ -z "$(fixes)" ]'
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
rm -f -- "${F:?}/scripts/doctor.sh"
d=$(target); inst --answers "$T/answers" "$d"
check "install without the check beside it says so and carries on" '[ "$RC" = 0 ] && has "was not checked" && has "Done."'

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
  got=$(fixes)
  case $(family "$s") in
    apt) [ -z "$got" ] || ! grep -vqE '^(sudo apt-get install [a-z]+|npm install -g .*|wsl --set-version <distro> 2)$' <<<"$got" || ok=0 ;;
    dnf) [ -z "$got" ] || ! grep -vqE '^(sudo dnf install [a-z]+|npm install -g .*)$' <<<"$got" || ok=0 ;;
    mac) ! grep -qE 'apt-get|dnf' <<<"$got" || ok=0 ;;
    none) [ -z "$got" ] || ok=0 ;;
  esac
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
