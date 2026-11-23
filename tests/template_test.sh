#!/usr/bin/env bash
# Lint tests for template/. Run: bash tests/template_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$ROOT/template"
pass=0; fail=0; skip=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

# TODO T2: agent checks are skipped until the agents are rewritten. Set SKIP_AGENTS=0 in T2 and delete this note.
SKIP_AGENTS=1
agent_check() { if [ "$SKIP_AGENTS" = 1 ]; then skip=$((skip+1)); echo "skip $1 (TODO T2)"; else check "$@"; fi; }

# Frontmatter value of a key (first block only)
fm() { awk -v k="$2" 'NR==1&&$0!="---"{exit} NR>1&&$0=="---"{exit} NR>1&&index($0,k":")==1{sub(k": *","");print;exit}' "$1"; }
has_fm() { [ -n "$(fm "$1" "$2")" ]; }
tools_have_no_edit() { [ -f "$1" ] && ! fm "$1" tools | grep -qwE 'Edit|Write'; }
# Passes only when grep ran and found nothing (exit 1). Exit 2 (error) fails.
no_project_names() { [ -d "$T" ] || return 1; grep -rniE 'gramcast|crates/domain' "$T" --exclude-dir=security-audit -q; [ $? -eq 1 ]; }

check "no project names in template" no_project_names

for f in "$T"/.claude/agents/*.md; do
  n=$(basename "$f" .md)
  for k in name description model; do
    agent_check "$n has $k" has_fm "$f" "$k"
  done
  case "$n" in
    developer|designer) ;;
    *) agent_check "$n has tools" has_fm "$f" tools ;;
  esac
done

for n in code-reviewer security-reviewer judge; do
  f="$T/.claude/agents/$n.md"
  agent_check "$n exists" test -f "$f"
  agent_check "$n tools exclude Edit and Write" tools_have_no_edit "$f"
  agent_check "$n body has VERDICT:" grep -q 'VERDICT:' "$f"
done
agent_check "developer body has TASK:" grep -q 'TASK:' "$T/.claude/agents/developer.md"

echo "$pass passed, $fail failed, $skip skipped"; [ "$fail" -eq 0 ]
