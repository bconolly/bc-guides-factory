# Spike: can project subagents use a Claude Code plugin's skills and MCP tools?

Throwaway spike for `docs/active-security-design.md`. Run on 10/12/2026 with Claude Code 2.1.341 on Linux.

`run.sh` loads the `armature-spike` plugin with `--plugin-dir` in a temporary project and asks two project subagents to report:

- `spike-agent` lists `mcp__plugin_armature-spike_probe__*` in `tools` and `armature-spike:canary-skill` in `skills`.
- `control-agent` lists only `Read`.

The plugin has one skill holding a canary word (`ZEBRA-4417`) and one stdio MCP server (`probe_server.py`, standard library only) whose `ping` tool returns `PROBE-OK-8812`. `show.py` prints the tool calls from the stream-json transcript, so a claimed result can be checked against a real tool call.

## Results

| Run | Loaded with | spike-agent | control-agent |
|---|---|---|---|
| T2 (`run.sh`) | `--plugin-dir` | Called the plugin MCP tool, got `PROBE-OK-8812`. Knew `ZEBRA-4417` with no Read call, so the skill was preloaded. | `NO PROBE TOOL`, `NO CANARY` |
| T3/T4 | Local marketplace, `claude plugin install --scope project`, headless with `CLAUDE_CODE_SYNC_PLUGIN_INSTALL=1` | Same as T2 | `NO PROBE TOOL`, `NO CANARY` |

Findings:

1. A project subagent's `tools` wildcard reaches a plugin's MCP server.
2. A project subagent's `skills` field preloads a plugin skill by its namespaced name.
3. Without them, the subagent gets neither, so the allowlist really limits it.
4. Headless `claude -p` loads a project-scope plugin.
5. `claude plugin marketplace add <dir> --scope project` wrote an absolute `directory` path into `.claude/settings.json`. A committed setting needs a git or GitHub source instead. Not tested here.

Not tested: Windows, macOS, claude.ai cloud sessions, plugin hooks under Claude Code's sandbox.

Run it again after a Claude Code upgrade: `bash docs/spikes/plugin-reach/run.sh` (needs `claude` signed in, `python3`, `git`). It calls the model, so it costs a few cents.
