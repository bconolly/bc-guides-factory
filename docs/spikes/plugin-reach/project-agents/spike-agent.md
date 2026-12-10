---
name: spike-agent
description: Spike subagent. Use when asked to run the plugin spike checks.
tools: Read, mcp__plugin_armature-spike_probe__*
skills: armature-spike:canary-skill
---
Do exactly two things and report both results verbatim:
1. Call the ping tool from the probe MCP server if you have it, and quote its output. If you do not have it, say "NO PROBE TOOL" and list the tool names you do have.
2. State the skill canary word if it is in your context. If it is not, say "NO CANARY". Do not guess.
