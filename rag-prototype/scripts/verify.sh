#!/usr/bin/env bash
# Re-run every library entry's own tests and update library/verified.json.
#   scripts/verify.sh [rust|react]     (default: both)
. "$(dirname "$0")/_common.sh"

which="${1:-both}"
status=0
if [ "$which" = both ] || [ "$which" = rust ]; then
  need cargo "Install Rust: https://rustup.rs"
  require_db   # rust-sqlx-query-as-repo needs a Postgres it can CREATE DATABASE in
  say "Verifying Rust entries"
  DATABASE_URL="${DATABASE_URL:-$RAG_DATABASE_URL}" bash verify/rust/verify.sh || status=1
fi
if [ "$which" = both ] || [ "$which" = react ]; then
  need node "Install Node 20+."
  need npm  "Install Node 20+ (npm)."
  say "Verifying React entries"
  bash verify/react/verify.sh || status=1
fi
[ "$status" = 0 ] || die "Some entries failed (see above). Fix them and re-run, or skip this step in run-all with SKIP_VERIFY=1."
say "All entries passed"
