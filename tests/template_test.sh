#!/usr/bin/env bash
# Lint tests for template/. Run: bash tests/template_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$ROOT/template"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }


# Frontmatter value of a key (first block only)
fm() { awk -v k="$2" 'NR==1&&$0!="---"{exit} NR>1&&$0=="---"{exit} NR>1&&index($0,k":")==1{sub(k": *","");print;exit}' "$1"; }
has_fm() { [ -n "$(fm "$1" "$2")" ]; }
# Allow-list: every listed tool must be one of Read, Grep, Glob, Bash.
tools_have_no_edit() { [ -f "$1" ] || return 1; ! fm "$1" tools | tr ',' '\n' | sed 's/^ *//;s/ *$//' | grep -vxE 'Read|Grep|Glob|Bash|' | grep -q .; }
# Passes only when grep ran and found nothing (exit 1). Exit 2 (error) fails.
no_project_names() { [ -d "$T" ] || return 1; grep -rniE 'gramcast|crates/domain' "$T" --exclude-dir=security-audit -q; [ $? -eq 1 ]; }

check "no project names in template" no_project_names

for f in "$T"/.claude/agents/*.md; do
  n=$(basename "$f" .md)
  for k in name description model; do
    check "$n has $k" has_fm "$f" "$k"
  done
  case "$n" in
    developer|designer) ;;
    *) check "$n has tools" has_fm "$f" tools ;;
  esac
done

for n in code-reviewer security-reviewer judge; do
  f="$T/.claude/agents/$n.md"
  check "$n exists" test -f "$f"
  check "$n tools exclude Edit and Write" tools_have_no_edit "$f"
  check "$n body has VERDICT:" grep -q 'VERDICT:' "$f"
done
check "developer body has TASK:" grep -q 'TASK:' "$T/.claude/agents/developer.md"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
