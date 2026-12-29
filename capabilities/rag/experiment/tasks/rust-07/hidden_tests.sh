#!/usr/bin/env bash
set -uo pipefail
cd "$1" || exit 2
if cargo clippy -q --locked -p bt-domain -p bt-storage-pg --features bt-domain/test-support --all-targets -- -D warnings >/dev/null 2>&1; then echo "lint_ok=true"; else echo "lint_ok=false"; fi
cargo test -q --locked -p bt-storage-pg --test zz_acceptance
