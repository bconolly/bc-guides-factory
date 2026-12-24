#!/usr/bin/env bash
# Copies library/react into this harness, type-checks (tsc), runs each test file;
# on pass, records the test entry AND the entry it imports in library/verified.json.
# A tsc failure stops the run before anything is stamped and exits non-zero. tsc covers the whole harness,
# so one type-failing entry blocks stamping for every React entry until it is fixed.
set -uo pipefail
cd "$(dirname "$0")"
ROOT=../..
[ -d node_modules ] || npm ci || npm install
rm -rf src/library && mkdir -p src/library && cp "$ROOT"/library/react/* src/library/
npx tsc --noEmit -p . || { echo "FAIL: tsc reported type errors; nothing stamped (see above)" >&2; exit 1; }
pass=()
status=0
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
    status=1
  fi
done
# The setup file is exercised by every test run.
[ ${#pass[@]} -gt 0 ] && pass+=("react-vitest-setup")
python3 "$ROOT/verify/record.py" "${pass[@]}"
echo "verified: $(printf '%s\n' "${pass[@]}" | sort -u | wc -l) React entries"
exit "$status"
