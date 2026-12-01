#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREP="$ROOT/capabilities/benchmark/prepare.sh"
CH="$ROOT/capabilities/benchmark/check-hidden.sh"
REAL="$ROOT/capabilities/benchmark/tasks.txt"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }
said() { grep -qF -- "$1" "$W/out" || { echo "output lacks: $1"; cat "$W/out"; return 1; }; }
g() { git -C "$S" -c user.name=t -c user.email=t@t "$@"; }

W=$(mktemp -d); W=$(cd "$W" && pwd -P); trap 'rm -rf "$W"' EXIT
S="$W/clone"; O="$W/out_dir"; HO="$W/hid_dir"
mkex() {
  local d="$S/exercises/practice/$1"
  mkdir -p "$d/src" "$d/tests" "$d/.docs" "$d/.meta"
  printf '[package]\nname = "%s"\nversion = "1.0.0"\n' "$1" > "$d/Cargo.toml"
  echo "pub fn $1() { todo!() }" > "$d/src/lib.rs"
  echo "instructions for $1" > "$d/.docs/instructions.md"
  echo "pub fn reference_solution_$1() {}" > "$d/.meta/example.rs"
  echo "assertions for $1 $RANDOM$RANDOM" > "$d/tests/$1.rs"
}
mkclone() { rm -rf "$S"; mkdir -p "$S"; git init -q "$S"; mkex alpha; mkex beta; g add -A; g commit -q -m init; HEAD40=$(git -C "$S" rev-parse HEAD); }
mkmanifest() { printf 'source_repo=https://example.invalid/fake\nlicence=test fixture\ncommit=%s\npractice_dir=exercises/practice\ntask=alpha\ntask=beta\n' "$1" > "$W/m.txt"; }
run() { rm -rf "$O" "$HO"; bash "$PREP" --manifest "$W/m.txt" --source "$S" --out "$O" --hidden-out "$HO" "$@"; }
nothing_left() { [ ! -e "$O" ] && [ ! -e "$HO" ]; }
refused() { rc_is 2 run && said "$1" && nothing_left; }
manifest_with() { printf 'commit=%s\npractice_dir=exercises/practice\n%s\n' "$HEAD40" "$1" > "$W/m.txt"; }

mkclone; mkmanifest "$HEAD40"
check "no arguments is refused with rc 2" rc_is 2 bash "$PREP"
check "a missing --hidden-out is refused with rc 2" rc_is 2 bash "$PREP" --manifest "$W/m.txt" --source "$S" --out "$O"
check "a good clone prepares both tasks" rc_is 0 run
check "prepare runs the leak check at the end" said "check-hidden: ok"
check "builder folder has the stub, Cargo.toml and instructions" test -f "$O/builder/alpha/src/lib.rs" -a -f "$O/builder/alpha/Cargo.toml" -a -f "$O/builder/alpha/.docs/instructions.md"
check "builder folder has no tests directory" test ! -e "$O/builder/alpha/tests"
check "builder folder has no reference solution" bash -c '! grep -rq reference_solution "$1"' _ "$O"
check "hidden tests sit in --hidden-out, outside the out folder" test -f "$HO/alpha/tests/alpha.rs" -a -f "$HO/beta/tests/beta.rs" -a ! -e "$O/hidden"
check "the hidden folder is mode 700" test "$(stat -c %a "$HO" 2>/dev/null || stat -f %Lp "$HO")" = 700
check "the builder folder is a git repo on a branch that is not main" test "$(git -C "$O/builder/alpha" symbolic-ref --short HEAD)" = benchmark
check "the builder repo is clean" test -z "$(git -C "$O/builder/alpha" status --porcelain)"
check "a leak check run on the output passes independently" rc_is 0 bash "$CH" --builder "$O/builder" --hidden "$HO"

mkmanifest ""; check "an empty pinned commit is refused" refused "commit"
mkmanifest "abc123"; check "a short commit is refused with the hex message" refused "lower-case hex"
mkmanifest "${HEAD40^^}"; check "an upper-case commit is refused with the hex message" refused "lower-case hex"
mkmanifest "0000000000000000000000000000000000000000"; check "a commit that differs from the clone HEAD is refused" refused "differs"
mkmanifest "$HEAD40"; echo dirty >> "$S/exercises/practice/alpha/src/lib.rs"; echo junk > "$S/exercises/practice/alpha/src/untracked.rs"
dirty_ok() { run >"$W/out" 2>&1 && ! grep -rq --exclude-dir=.git dirty "$O/builder" && [ ! -e "$O/builder/alpha/src/untracked.rs" ]; }
check "builder files come from the pinned commit, not the worktree" dirty_ok
git -C "$S" checkout -q -- .; rm -f "$S/exercises/practice/alpha/src/untracked.rs"
manifest_with $'task=alpha\ntask=gamma'; check "a missing exercise is refused by name" refused "gamma"
manifest_with "task=../practice/alpha"; check "a task name with path parts is refused as not a slug" refused "slug"
manifest_with $'task=alpha\ntask=alpha'; check "a duplicate task name is refused" refused "duplicate"
mkmanifest "$HEAD40"
git -C "$S" config filter.x.clean cat
check "a source with a filter config entry is refused" refused "filter"
git -C "$S" config --unset filter.x.clean
git -C "$S" config core.hooksPath /tmp/hooks
check "a source with core.hooksPath is refused" refused "hooksPath"
git -C "$S" config --unset core.hooksPath
printf '[filter "x"]\n\tsmudge = touch %s\n' "$W/marker" > "$W/inc.cfg"
git -C "$S" config include.path "$W/inc.cfg"
printf '* filter=x\n' > "$S/.gitattributes"; g add .gitattributes; g commit -q -m attrs; mkmanifest "$(git -C "$S" rev-parse HEAD)"
rm -f "$W/marker"
check "a source with include.path is refused" refused "include"
check "  ...and the included smudge filter never ran" test ! -e "$W/marker"
git -C "$S" config --unset include.path
git -C "$S" config 'includeIf.gitdir:/nowhere/.path' "$W/inc.cfg"
check "a source with an includeIf entry is refused" refused "include"
git -C "$S" config --unset 'includeIf.gitdir:/nowhere/.path'
check "a committed .gitattributes with a smudge filter never runs it" rc_is 0 run
check "  ...and the marker was never created" test ! -e "$W/marker"
git -C "$S" rm -q .gitattributes; g commit -q -m noattrs; mkmanifest "$(git -C "$S" rev-parse HEAD)"
check "after removing them the source is accepted again" rc_is 0 run
git -C "$S" config extensions.partialClone origin
check "a source with extensions.partialclone is refused" refused "filter, include"
git -C "$S" config --unset extensions.partialClone
git -C "$S" config remote.origin.promisor true
check "a source with a promisor remote is refused" refused "filter, include"
git -C "$S" config --unset remote.origin.promisor
git -C "$S" config core.sshCommand "touch $W/ssh_marker"
check "a source with core.sshCommand is refused and nothing ran" refused "filter, include"
check "  ...no marker" test ! -e "$W/ssh_marker"
git -C "$S" config --unset core.sshCommand
mkdir -p "$O"; echo x > "$O/keep"
check "an output folder that is not empty is refused" rc_is 2 bash "$PREP" --manifest "$W/m.txt" --source "$S" --out "$O" --hidden-out "$HO"
rm -rf "$O"
inside_clone() { said "inside" && test ! -e "$S/o"; }
try() { rm -rf "$W/p"; mkdir -p "$W/p"; bash "$PREP" --manifest "$W/m.txt" --source "$S" "$@"; }
check "hidden-out inside out/builder is refused" rc_is 2 try --out "$W/p/o" --hidden-out "$W/p/o/builder/h"
inside_none() { said "inside" && test ! -e "$W/p/o"; }
check "the refusal says inside and nothing was created" inside_none
check "out inside hidden-out is refused" rc_is 2 try --out "$W/p/h/o" --hidden-out "$W/p/h"
check "hidden-out as an ancestor of the source clone is refused" rc_is 2 try --out "$W/p/o" --hidden-out "$W"
check "  ...saying inside" said "inside"
check "out inside the source clone is refused" rc_is 2 try --out "$S/o" --hidden-out "$W/p/h"
check "  ...saying inside, and nothing was created in the clone" inside_clone
check "hidden-out inside the source clone is refused" rc_is 2 try --out "$W/p/o" --hidden-out "$S/h"
check "hidden-out equal to out is refused" rc_is 2 try --out "$W/p/o" --hidden-out "$W/p/o"
check "  ...saying inside" said "inside"
check "a .. in a not-yet-existing path is refused" rc_is 2 try --out "$W/p/o" --hidden-out "$W/p/x/../h"
mkdir -p "$W/q/o/builder"
check "an existing .. path that resolves into out/builder is refused" rc_is 2 bash "$PREP" --manifest "$W/m.txt" --source "$S" --out "$W/q/o" --hidden-out "$W/q/o/builder/../builder/h"
check "the refusal for the resolved path says inside" said "inside"
check "nothing was created in the resolved-path case" test ! -e "$W/q/o/builder/h"
sym() { ln -s /etc/hostname "$S/exercises/practice/alpha/src/link.rs"; g add -A; g commit -q -m link; mkmanifest "$(git -C "$S" rev-parse HEAD)"; }
sym; check "a symlink committed inside an exercise is refused" refused "symbolic link"
sub() { git -C "$S" update-index --add --cacheinfo 160000,"$HEAD40",exercises/practice/alpha/src/sub; g commit -q -m sub; mkmanifest "$(git -C "$S" rev-parse HEAD)"; }
mkclone; sub; check "a submodule entry inside an exercise is refused" refused "submodule"
mkclone; mkdir -p "$W/real/exercises"; mv "$S/exercises/practice" "$W/real/exercises/practice"; ln -s "$W/real/exercises/practice" "$S/exercises/practice"
g add -A; g commit -q -m viasym; mkmanifest "$(git -C "$S" rev-parse HEAD)"
check "an exercise reached through a symlinked parent folder is treated as missing" refused "missing"
hex2bin() { printf "$(printf '%s' "$1" | sed 's/../\\x&/g')"; }
entry() { printf '%s %s\0' "$1" "$2"; hex2bin "$3"; }
evil_clone() {
  mkclone
  local d="exercises/practice/alpha" blob tree sub
  blob=$(printf 'x\n' | git -C "$S" hash-object -w --stdin)
  tree=$({ entry 100644 "$1" "$blob"; for sub in .docs src tests; do entry 40000 "$sub" "$(git -C "$S" rev-parse "HEAD:$d/$sub")"; done; entry 100644 Cargo.toml "$(git -C "$S" rev-parse "HEAD:$d/Cargo.toml")"; } | git -C "$S" hash-object -t tree --literally -w --stdin)
  local pr ex rt c
  pr=$({ entry 40000 alpha "$tree"; entry 40000 beta "$(git -C "$S" rev-parse "HEAD:exercises/practice/beta")"; } | git -C "$S" hash-object -t tree --literally -w --stdin)
  ex=$({ entry 40000 practice "$pr"; } | git -C "$S" hash-object -t tree --literally -w --stdin)
  rt=$({ entry 40000 exercises "$ex"; } | git -C "$S" hash-object -t tree --literally -w --stdin)
  c=$(git -C "$S" -c user.name=t -c user.email=t@t commit-tree -m evil "$rt")
  git -C "$S" update-ref HEAD "$c"; mkmanifest "$c"
}
evil_clone $'a\nb'; check "a tree entry with a newline in its name is refused" refused "newline"
evil_clone $'a\rb'; check "a tree entry with a carriage return in its name is refused" refused "newline"
evil_clone '..'; check "a tree entry named .. is refused" refused "path part"
mkclone; cp "$S/exercises/practice/alpha/tests/alpha.rs" "$S/exercises/practice/alpha/src/lib.rs"; g add -A; g commit -q -m same; mkmanifest "$(git -C "$S" rev-parse HEAD)"
check "a stub identical to its hidden test fails prepare through the leak check" rc_is 1 run
check "the real manifest lists four distinct tasks, an empty commit and the source repo" test "$(grep -c '^task=' "$REAL")" = 4 -a "$(grep '^task=' "$REAL" | sort -u | wc -l | tr -d ' ')" = 4 -a "$(grep -c '^commit=$' "$REAL")" = 1 -a "$(grep -c '^source_repo=https://github.com/exercism/rust$' "$REAL")" = 1
check "the real manifest licence line is marked as read by a fetch helper" grep -q "^licence=.*read from the repos' pages 01/12/2026 by a fetch helper" "$REAL"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
