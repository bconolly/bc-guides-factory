#!/usr/bin/env bash
# Lint tests for template/. Run: bash tests/template_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$ROOT/template"
pass=0; fail=0
check() { if eval "$2"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

# TODO T2: agent checks are skipped until the agents are rewritten. Remove this and the skip in agent_check.
SKIP_AGENTS=1
agent_check() { if [ "$SKIP_AGENTS" = 1 ]; then echo "skip $1 (TODO T2)"; else check "$1" "$2"; fi; }

# Frontmatter value of a key (first block only)
fm() { awk -v k="$2" 'NR==1&&$0!="---"{exit} NR>1&&$0=="---"{exit} NR>1&&index($0,k":")==1{sub(k": *","");print;exit}' "$1"; }

check "no project names in template" "! grep -rniE 'gramcast|crates/domain' $T --exclude-dir=security-audit -q"

for f in "$T"/.claude/agents/*.md; do
  n=$(basename "$f" .md)
  for k in name description model; do
    agent_check "$n has $k" "[ -n \"\$(fm $f $k)\" ]"
  done
  case "$n" in
    developer|designer) ;;
    *) agent_check "$n has tools" "[ -n \"\$(fm $f tools)\" ]" ;;
  esac
done

for n in code-reviewer security-reviewer judge; do
  f="$T/.claude/agents/$n.md"
  agent_check "$n tools exclude Edit and Write" "! fm $f tools | grep -qwE 'Edit|Write'"
  agent_check "$n body has VERDICT:" "grep -q 'VERDICT:' $f"
done
agent_check "developer body has TASK:" "grep -q 'TASK:' $T/.claude/agents/developer.md"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
