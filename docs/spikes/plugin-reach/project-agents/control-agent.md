---
name: control-agent
description: Spike control subagent. Use when asked to run the control checks.
tools: Read
---
Do exactly two things and report both results verbatim:
1. Call the ping tool from the probe MCP server if you have it, and quote its output. If you do not have it, say "NO PROBE TOOL".
2. State the skill canary word if it is in your context. If it is not, say "NO CANARY". Do not guess and do not read files.
