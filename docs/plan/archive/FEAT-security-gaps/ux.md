# UX: close three security gaps (FEAT-security-gaps)

No screens. What the owner sees:

- **Secret scan:** a check named `secrets` on each pull request here. A hit shows the file, line and rule, never the value.
- **`armature-monitor`:** a new `security` job on each pull request, and the PR check for protected files. Claude Code asks before a command reaches a host that is not on the list, and before it runs one outside the sandbox.
- **Agent tools check (SG3, parked):** one line per problem, for example:

      .mcp.json: server "docs" is not in .github/agent-tools-allowlist.txt
      .mcp.json: server "docs" runs npx some-package with no exact version
      .claude/settings.json: enableAllProjectMcpServers approves every server without asking
