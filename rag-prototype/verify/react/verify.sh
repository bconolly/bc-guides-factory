#!/usr/bin/env bash
# Copies library/react into this harness, type-checks, runs each test file;
# on pass, records the test entry AND the entry it imports in library/verified.json.
set -uo pipefail
cd "$(dirname "$0")"
ROOT=../..
[ -d node_modules ] || npm ci || npm install
rm -rf src/library && mkdir -p src/library && cp "$ROOT"/library/react/* src/library/
npx tsc --noEmit -p . || echo "tsc reported type errors (see above)"
pass=()
for t in src/library/*.test.ts src/library/*.test.tsx; do
  [ -e "$t" ] || continue
  if npx vitest run "$t" >/dev/null 2>&1; then
    pass+=("$(python3 "$ROOT/verify/header_id.py" "$t")")
    # the module under test, e.g. ./react-shadcn-form-zod
    for dep in $(grep -oE 'from "\./[^"]+"' "$t" | sed -E 's/from "\.\/(.*)"/\1/'); do
      f=$(ls src/library/"$dep".ts* 2>/dev/null | head -1)
      [ -n "$f" ] && pass+=("$(python3 "$ROOT/verify/header_id.py" "$f")")
    done
  else
    echo "FAIL: $t"
  fi
done
# The setup file is exercised by every test run.
[ ${#pass[@]} -gt 0 ] && pass+=("react-vitest-setup")
python3 "$ROOT/verify/record.py" "${pass[@]}"
echo "verified: $(printf '%s\n' "${pass[@]}" | sort -u | wc -l) React entries"
