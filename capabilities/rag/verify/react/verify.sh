#!/usr/bin/env bash
# Copies library/react into this harness, type-checks (tsc), runs each test file;
# if every file passes, records each test entry AND the entry it imports in library/verified.json.
# A tsc failure stops the run before anything is stamped and exits non-zero. tsc covers the whole harness,
# so one type-failing entry blocks stamping for every React entry until it is fixed.
set -uo pipefail
cd "$(dirname "$0")"
ROOT=../..
[ -d node_modules ] || npm ci || npm install
rm -rf src/library && mkdir -p src/library && cp "$ROOT"/library/react/* src/library/ \
  || { echo "FAIL: could not copy the React entries; nothing stamped" >&2; exit 1; }
npx tsc --noEmit -p . || { echo "FAIL: tsc reported type errors; nothing stamped (see above)" >&2; exit 1; }
pass=()
status=0
report_dir="$(mktemp -d)" || exit 1
report="$report_dir/report.json"
trap 'rm -rf "$report_dir"' EXIT
a_test_passed() {
  python3 -I -c 'import json,sys
files = json.load(open(sys.argv[1]))["testResults"]
sys.exit(not any(f["name"].endswith("/" + sys.argv[2]) and any(a["status"] == "passed" for a in f["assertionResults"]) for f in files))' "$report" "$1" 2>/dev/null
}
for t in src/library/*.test.ts src/library/*.test.tsx; do
  [ -e "$t" ] || continue
  rm -f "$report"
  if ! npx vitest run "$t" --reporter=json --outputFile="$report" >/dev/null 2>&1; then
    echo "FAIL: $t"
    status=1
  elif ! a_test_passed "$t"; then
    echo "FAIL: $t (no test ran)"
    status=1
  else
    pass+=("$(python3 "$ROOT/verify/header_id.py" "$t")")
    # the module under test, e.g. ./react-shadcn-form-zod
    for dep in $(grep -oE 'from "\./[^"]+"' "$t" | sed -E 's/from "\.\/(.*)"/\1/'); do
      f=$(ls src/library/"$dep".ts* 2>/dev/null | head -1)
      [ -n "$f" ] && pass+=("$(python3 "$ROOT/verify/header_id.py" "$f")")
    done
  fi
done
[ "$status" = 0 ] || { echo "Nothing stamped." >&2; exit 1; }
[ ${#pass[@]} -gt 0 ] || { echo "FAIL: no React test file to run; nothing stamped" >&2; exit 1; }
# The setup file is exercised by every test run.
pass+=("react-vitest-setup")
python3 "$ROOT/verify/record.py" "${pass[@]}" || exit 1
echo "verified: $(printf '%s\n' "${pass[@]}" | sort -u | wc -l) React entries"
