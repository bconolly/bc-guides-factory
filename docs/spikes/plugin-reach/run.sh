#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
PLUGIN="$HERE/marketplace/plugins/armature-spike"
mkdir -p "$WORK/project/.claude/agents"
cp "$HERE"/project-agents/*.md "$WORK/project/.claude/agents/"
git -C "$WORK/project" init -q
cd "$WORK/project"
ALLOW=(--allowedTools "Agent" "Read" "mcp__plugin_armature-spike_probe__*")
for agent in spike-agent control-agent; do
  echo "=== $agent"
  timeout 300 claude -p "Use the $agent subagent to run its checks. Then report its answer verbatim." \
    --plugin-dir "$PLUGIN" "${ALLOW[@]}" --max-turns 6 --output-format stream-json --verbose \
    < /dev/null > "$WORK/$agent.jsonl" 2>&1 || true
  python3 -I "$HERE/show.py" "$WORK/$agent.jsonl"
done
echo "Transcripts: $WORK"
