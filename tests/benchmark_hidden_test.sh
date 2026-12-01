#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CH="$ROOT/capabilities/benchmark/check-hidden.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }
said() { grep -qF -- "$1" "$W/out" || { echo "output lacks: $1"; cat "$W/out"; return 1; }; }

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fresh() {
  rm -rf "$W/t"; mkdir -p "$W/t/builder/leap/src" "$W/t/hidden/leap/tests" "$W/t/hidden/bob/tests"
  echo 'pub fn is_leap_year(_: u64) -> bool { todo!() }' > "$W/t/builder/leap/src/lib.rs"
  echo 'secret leap assertions' > "$W/t/hidden/leap/tests/leap.rs"
  echo 'secret bob assertions' > "$W/t/hidden/bob/tests/bob.rs"
  B="$W/t/builder"; H="$W/t/hidden"; RB=$(cd "$B" && pwd -P)
}
run() { bash "$CH" --builder "$B" --hidden "$H"; }
caught() { local msg="$1"; shift; fresh; "$@"; rc_is 1 run && said "$msg"; }

fresh
check "a clean builder tree passes" rc_is 0 run
check "the success text claims only no copy or link" said "no copy or link under the builder tree"
check "the success text makes no claim about readability" bash -c '! grep -qi "readable" "$1"' _ "$W/out"
check "no arguments is refused with rc 2" rc_is 2 bash "$CH"
check "a missing builder folder is refused with rc 2" rc_is 2 bash "$CH" --builder "$W/none" --hidden "$H"
empty_hidden() { mkdir -p "$W/empty"; rc_is 2 bash "$CH" --builder "$B" --hidden "$W/empty"; }
check "an empty hidden tree is refused, not passed vacuously" empty_hidden
c_copy() { cp "$H/leap/tests/leap.rs" "$B/leap/src/renamed.rs"; }
check "a copy under another name: content match names the path" caught "content matches a hidden file: $RB/leap/src/renamed.rs" c_copy
c_name() { echo 'different' > "$B/leap/src/bob.rs"; }
check "same name, different content: name match names the path" caught "name matches a hidden file: $RB/leap/src/bob.rs" c_name
c_sym() { ln -s "$H/leap/tests/leap.rs" "$B/leap/src/innocent.rs"; }
check "a symlink to a hidden file: content match through the link" caught "content matches a hidden file: $RB/leap/src/innocent.rs" c_sym
c_rel() { ln -s "../../../hidden/leap/tests/leap.rs" "$B/leap/src/innocent.rs"; }
check "a relative symlink to a hidden file: content match through the link" caught "content matches a hidden file: $RB/leap/src/innocent.rs" c_rel
c_dirsym() { ln -s "$H" "$B/leap/stuff"; }
check "a symlinked folder: files reached through it are matched" caught "content matches a hidden file: $RB/leap/stuff/leap/tests/leap.rs" c_dirsym
c_hard() { ln "$H/leap/tests/leap.rs" "$B/leap/src/lib2.rs"; }
check "a hard link under another name: content match" caught "content matches a hidden file: $RB/leap/src/lib2.rs" c_hard
c_dangle() { ln -s "$W/nowhere" "$B/leap/src/dangling"; }
check "a dangling symlink is flagged as unverifiable" caught "dangling symlink, cannot be checked: $RB/leap/src/dangling" c_dangle
c_git() { git -C "$B/leap" init -q; cp "$H/bob/tests/bob.rs" "$B/leap/x.txt"; git -C "$B/leap" add x.txt; git -C "$B/leap" -c user.name=t -c user.email=t@t commit -q -m x; git -C "$B/leap" rm -q -f x.txt; }
check "hidden content left in git history is caught after the file is deleted" caught "hidden content is in a git object store" c_git
c_bare() { c_git; mv "$B/leap/.git" "$B/leap/store"; }
check "a git store that is not named .git is still found" caught "hidden content is in a git object store" c_bare
c_gitfile() { echo "gitdir: $W/elsewhere" > "$B/leap/.git"; }
check "a .git file is flagged because its target cannot be checked" caught "gitlink file, cannot be checked" c_gitfile
nostore() { fresh; mkdir -p "$B/leap/objects"; cp "$H/bob/tests/bob.rs" "$B/leap/objects/o1.txt"; rc_is 1 run && said "content matches" && ! grep -q "object store" "$W/out"; }
check "an objects folder without a HEAD sibling is not treated as a git store" nostore
c_colon() { c_git; mv "$B/leap/.git" "$B/leap/st:ore"; }
check "a git store whose path has a colon is flagged, not skipped" caught "path contains a colon" c_colon
scan() { bash "$CH" --builder "$B" --hidden "$H" --scan-work; }
skip_names() { fresh; echo different > "$B/leap/src/bob.rs"; rc_is 0 scan; }
check "--scan-work lets a same-name file with other content pass" skip_names
skip_copy() { fresh; cp "$H/leap/tests/leap.rs" "$B/leap/src/bob.rs"; rc_is 1 scan && said "content matches"; }
check "--scan-work still catches a copy by content" skip_copy
skip_target() { fresh; mkdir -p "$B/leap/target" "$B/leap/factory"; cp "$H/leap/tests/leap.rs" "$B/leap/target/x.rs"; cp "$H/leap/tests/leap.rs" "$B/leap/factory/y.rs"; rc_is 0 scan; }
check "--scan-work skips target and factory folders" skip_target
dangle_warn() { fresh; ln -s "$W/nowhere" "$B/leap/dangling"; rc_is 0 scan && said "WARN"; }
check "--scan-work turns a dangling symlink into a warning, not a leak" dangle_warn
dangle_full() { fresh; ln -s "$W/nowhere" "$B/leap/dangling"; rc_is 1 run; }
check "without --scan-work a dangling symlink is still a leak" dangle_full
inside() { fresh; mkdir -p "$B/inner/tests"; echo q > "$B/inner/tests/q.rs"; rc_is 2 bash "$CH" --builder "$B" --hidden "$B/inner"; }
check "a hidden tree inside the builder tree is refused with rc 2" inside
no_contents() { c_copy; rc_is 1 run && said LEAK && ! grep -q secret "$W/out"; }
check "the leak report names the path but never prints file contents" no_contents
loopy() { fresh; ln -s . "$B/leap/self"; rc_is 2 run && said "find failed"; }
check "a symlink loop makes find error, so the check refuses (fail closed)" loopy

plant() {
  git -C "$B/leap" init -q
  printf '[core]\n\trepositoryformatversion = 1\n\tsshCommand = touch %s\n[extensions]\n\tpartialClone = origin\n[remote "origin"]\n\turl = ssh://example.invalid/x\n\tpromisor = true\n\tpartialclonefilter = blob:none\n' "$W/marker" >> "$B/leap/.git/config"
}
promisor_clean() { fresh; rm -f "$W/marker"; plant; rc_is 0 run && [ ! -e "$W/marker" ]; }
check "a planted promisor config never runs its sshCommand and a clean tree still passes" promisor_clean
promisor_leak() { fresh; rm -f "$W/marker"; c_git; plant; rc_is 1 run && said "git object store" && [ ! -e "$W/marker" ]; }
check "with a planted promisor config a stored hidden blob is still found and nothing runs" promisor_leak
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
