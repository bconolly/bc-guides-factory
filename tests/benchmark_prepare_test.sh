#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREP="$ROOT/capabilities/benchmark/prepare.sh"
REAL="$ROOT/capabilities/benchmark/tasks.txt"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }
said() { grep -qF -- "$1" "$W/out"; }
g() { git -C "$S" -c user.name=t -c user.email=t@t "$@"; }

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
S="$W/clone"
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
run() { rm -rf "$W/out_dir"; bash "$PREP" --manifest "$W/m.txt" --source "$S" --out "$W/out_dir" "$@"; }

mkclone; mkmanifest "$HEAD40"
check "no arguments is refused with rc 2" rc_is 2 bash "$PREP"
check "a good clone prepares both tasks" rc_is 0 run
check "prepare runs the leak check at the end" said "check-hidden: ok"
O="$W/out_dir"
check "builder folder has the stub, Cargo.toml and instructions" bash -c "[ -f '$O/builder/alpha/src/lib.rs' ] && [ -f '$O/builder/alpha/Cargo.toml' ] && [ -f '$O/builder/alpha/.docs/instructions.md' ]"
check "builder folder has no tests directory and no reference solution" bash -c "[ ! -e '$O/builder/alpha/tests' ] && [ ! -e '$O/builder/alpha/.meta' ] && ! grep -rq reference_solution '$O/builder'"
check "hidden tests sit in a sibling tree, not inside any builder folder" bash -c "[ -f '$O/hidden/alpha/tests/alpha.rs' ] && [ -f '$O/hidden/beta/tests/beta.rs' ] && [ -z \"\$(find '$O/builder' -name 'alpha.rs' -o -name 'beta.rs')\" ]"
check "the builder folder is a git repo on a branch that is not main, with a clean tree" bash -c "b=\$(git -C '$O/builder/alpha' symbolic-ref --short HEAD) && [ \"\$b\" != main ] && [ \"\$b\" != master ] && [ -z \"\$(git -C '$O/builder/alpha' status --porcelain)\" ]"
check "a leak check run on the output passes independently" rc_is 0 bash "$ROOT/capabilities/benchmark/check-hidden.sh" --builder "$O/builder" --hidden "$O/hidden"

mkmanifest ""; check "an empty pinned commit is refused" rc_is 2 run
check "the refusal names the commit" said "commit"
mkmanifest "abc123"; check "a short commit is refused" rc_is 2 run
mkmanifest "${HEAD40^^}"; check "an upper-case commit is refused" rc_is 2 run
mkmanifest "0000000000000000000000000000000000000000"; check "a commit that differs from the clone HEAD is refused" rc_is 2 run
check "the mismatch message says HEAD differs" said "differs"
mkmanifest "$HEAD40"; echo dirty >> "$S/exercises/practice/alpha/src/lib.rs"
check "a dirty clone is refused" rc_is 2 run
g checkout -q -- .
printf 'source_repo=x\nlicence=y\ncommit=%s\npractice_dir=exercises/practice\ntask=alpha\ntask=gamma\n' "$HEAD40" > "$W/m.txt"
check "a listed exercise missing from the clone fails" rc_is 2 run
check "the failure names the missing exercise" said "gamma"
check "a missing exercise leaves no output folder behind" bash -c "[ ! -e '$W/out_dir' ]"
printf 'commit=%s\npractice_dir=exercises/practice\ntask=../alpha\n' "$HEAD40" > "$W/m.txt"
check "a task name with a path separator is refused" rc_is 2 run
mkmanifest "$HEAD40"; mkdir -p "$W/out_dir"; echo x > "$W/out_dir/keep"
check "an output folder that is not empty is refused" rc_is 2 bash "$PREP" --manifest "$W/m.txt" --source "$S" --out "$W/out_dir"
ln -s /etc/hostname "$S/exercises/practice/alpha/src/link.rs"; g add -A; g commit -q -m link; mkmanifest "$(git -C "$S" rev-parse HEAD)"
check "a symlink inside an exercise is refused" rc_is 2 run
mkclone; mkmanifest "$HEAD40"; cp "$S/exercises/practice/alpha/tests/alpha.rs" "$S/exercises/practice/alpha/src/lib.rs"; g add -A; g commit -q -m same; mkmanifest "$(git -C "$S" rev-parse HEAD)"
check "a stub identical to its hidden test makes prepare fail through the leak check" rc_is 1 run
check "the real manifest lists four tasks, an empty commit and the source repo" bash -c "[ \$(grep -c '^task=' '$REAL') = 4 ] && grep -qx 'commit=' '$REAL' && grep -q '^source_repo=https://github.com/exercism/rust' '$REAL'"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
