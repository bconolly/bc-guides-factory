#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CH="$ROOT/capabilities/benchmark/check-hidden.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fresh() {
  rm -rf "$W/t"; mkdir -p "$W/t/builder/leap/src" "$W/t/hidden/leap/tests" "$W/t/hidden/bob/tests"
  echo 'pub fn is_leap_year(_: u64) -> bool { todo!() }' > "$W/t/builder/leap/src/lib.rs"
  echo 'secret leap assertions' > "$W/t/hidden/leap/tests/leap.rs"
  echo 'secret bob assertions' > "$W/t/hidden/bob/tests/bob.rs"
  B="$W/t/builder"; H="$W/t/hidden"
}
run() { bash "$CH" --builder "$B" --hidden "$H"; }
leaks() { fresh; "$@"; rc_is 1 run && grep -q 'LEAK' "$W/out"; }

fresh
check "a clean builder tree passes" rc_is 0 run
check "no arguments is refused with rc 2" rc_is 2 bash "$CH"
check "a missing builder folder is refused with rc 2" rc_is 2 bash "$CH" --builder "$W/none" --hidden "$H"
empty_hidden() { mkdir -p "$W/empty"; bash "$CH" --builder "$B" --hidden "$W/empty" >"$W/out" 2>&1; [ $? = 2 ]; }
check "an empty hidden tree is refused, not passed vacuously" empty_hidden
c_copy() { cp "$H/leap/tests/leap.rs" "$B/leap/src/renamed.rs"; }
check "a copy under another name is caught by content hash" leaks c_copy
c_name() { echo 'different' > "$B/leap/src/bob.rs"; }
check "a file with a hidden file's name is caught by name" leaks c_name
c_sym() { ln -s "$H/leap/tests/leap.rs" "$B/leap/src/innocent.rs"; }
check "a symlink to a hidden file is caught" leaks c_sym
c_rel() { ln -s "../../../hidden/leap/tests/leap.rs" "$B/leap/src/innocent.rs"; }
check "a relative symlink to a hidden file is caught" leaks c_rel
c_dirsym() { ln -s "$H" "$B/leap/stuff"; }
check "a symlinked folder holding hidden files is caught" leaks c_dirsym
c_hard() { ln "$H/leap/tests/leap.rs" "$B/leap/src/lib2.rs"; }
check "a hard link under another name is caught" leaks c_hard
c_dangle() { ln -s "$W/nowhere" "$B/leap/src/dangling"; }
check "a dangling symlink is refused because it cannot be checked" leaks c_dangle
c_git() { git -C "$B/leap" init -q; cp "$H/bob/tests/bob.rs" "$B/leap/x.txt"; git -C "$B/leap" add x.txt; git -C "$B/leap" -c user.name=t -c user.email=t@t commit -q -m x; git -C "$B/leap" rm -q -f x.txt; }
check "hidden content left in git history is caught after the file is deleted" leaks c_git
inside() { fresh; mkdir -p "$B/inner/tests"; echo q > "$B/inner/tests/q.rs"; bash "$CH" --builder "$B" --hidden "$B/inner" >"$W/out" 2>&1; [ $? = 2 ]; }
check "a hidden tree inside the builder tree is refused with rc 2" inside
no_contents() { c_copy; run >"$W/out" 2>&1; grep -q LEAK "$W/out" && ! grep -q secret "$W/out"; }
check "the leak report names the path but never prints file contents" no_contents
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
