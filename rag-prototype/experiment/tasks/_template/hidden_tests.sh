#!/usr/bin/env bash
# Acceptance check, run AFTER the agent finishes. The agent never sees this folder.
# $1 = path to the work tree. Exit 0 = pass. Print one line "lint_ok=true|false".
set -uo pipefail
WORK="$1"; HERE="$(cd "$(dirname "$0")" && pwd)"
# Copy hidden tests into the tree, e.g. an integration test file:
cp "$HERE/hidden/projects_get.rs" "$WORK/crates/api/tests/" 2>/dev/null || true
cd "$WORK"
if cargo clippy -q --all-targets -- -D warnings >/dev/null 2>&1; then echo "lint_ok=true"; else echo "lint_ok=false"; fi
cargo test -q --test projects_get
# React example instead:
#   cp "$HERE/hidden/ProjectForm.hidden.test.tsx" "$WORK/src/components/"
#   (npx tsc --noEmit && npx eslint .) >/dev/null 2>&1 && echo lint_ok=true || echo lint_ok=false
#   npx vitest run src/components/ProjectForm.hidden.test.tsx
