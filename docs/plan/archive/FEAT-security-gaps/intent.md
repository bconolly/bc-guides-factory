# Intent: close three security gaps (FEAT-security-gaps)

Status: approved by the owner on 29/12/2026, without SG3.

On 29/12/2026 the owner asked for a check of a "15 AI security projects" post against Armature, then for a plan for the three fixes it suggested. Checked against `main` at 86ebb05, and `armature-monitor` at 13bcec8.

- **Gap 1, `armature-monitor`:** its harness is older than the template. Its settings have no Bash sandbox and no git or publish deny rules. Its CI has no secret, hidden character, new dependency or Semgrep check.
- **Gap 2, this repo:** it is public, and its own CI has no secret scan. The template's CI has one.
- **Gap 3, third-party agent tools:** nothing checks which MCP servers and plugins a project turns on, or that they are pinned. `docs/active-security-design.md` lists an "MCP config review" that was never built.

What the planning found:

- gitleaks 8.30.1 over every branch flags 3 strings here and 6 in `armature-monitor`. All 9 are made-up values in tests or fixtures. Without an ignore list, the scan would fail on its first run in both repos.
- The upgrade would keep `armature-monitor`'s own `ci.yml`, so its security job has to be added by hand.
- Gap 3 is smaller than it looked. A pull request that changes `.mcp.json` or `.claude/` already fails the PR check until the owner reviews it, and neither repo has a root `.mcp.json` today. The owner parked it on 29/12/2026 until a project first adds a third-party server.

- Out of scope: prompt filtering, a tamper-evident log, compliance mapping, and the root git rules here (already approved, in FEAT-close).
- Success: AC-1 to AC-7 in `plan.md`.
