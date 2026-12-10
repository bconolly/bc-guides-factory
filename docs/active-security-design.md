# Active security and plugin architecture: design

Status: updated 10/12/2026. Built: the spike (`docs/spikes/plugin-reach/`), slice 1 (L0 checks), slice 2 (capability contract), slice 3 (`capabilities/active-security/` and `plugins/`) and slice 4 (promptfoo LLM red team, local only, on demand, owner-set limits in the scope's `[llm]` table) and slice 5 (the gated pentest agent: an adapter interface with Strix as the first backend, a throwaway Lima VM with an nftables and proxy egress allowlist, typed per-run approval, and a wall-clock limit and spend cap from the scope's `[pentest]` table) and slice 6 (the L0 Bash sandbox: Claude Code's sandbox on in the template, refusing to start where it cannot run, an allowlist for Rust, npm and GitHub, and a prompt for every unsandboxed retry; see `template/docs/bash-sandbox.md`) and slice 7 (the shared sandbox in `capabilities/_lib/sandbox.sh`, used by active-security and by benchmark grading; the rag `snippets` server moved into the `armature-rag` plugin, and the reviewers list its exact plugin tool names). Slice 3 differs from this design in four places, listed in `capabilities/active-security/README.md`: the scope file is `scope.toml`, scanner output goes to `active-findings.json` for triage, the sandbox wrapper is copied into the project, and bolero needs no runner.

## Goal

Defence in depth for what Armature builds, against traditional and AI-based attacks. The factory's static and review checks are already strong. This adds active (dynamic) testing as an optional plugin, makes the factory protect itself, and fixes the plugin architecture so the new capability, and the existing ones, have a proper contract.

## Decisions made with the owner (10/12/2026)

| Question | Decision |
|---|---|
| Where may attack traffic go? | Local builds (`cargo run`, `wrangler dev`) and temporary staging deployments. Never production. |
| Where do active tests run? | Both. Cheap checks run in GitHub Actions. Deep and LLM red-team runs happen on demand, locally. |
| Autonomous AI pentest agent? | Optional and gated. Off by default, staging only, needs a scope file and owner approval for each run. Its results are leads to triage, not verdicts. |
| Plugin architecture | Hybrid. A Claude Code plugin holds the agent-facing parts. A thin Armature layer handles CI, the scope file, the sandbox and upgrades. Chosen after checking the Claude Code plugin docs and the spike. |
| Do findings block merges? | No, they are signals, like mutation testing. Two exceptions block: a reproducible fuzz crash, and a confirmed high or critical finding. |
| Factory self-protection (L0) | Core, in the template for every project. Not part of the optional plugin. |
| ARTEX | Allowed as an optional backend for the gated pentest agent, run inside a throwaway VM (see slice 5). Never bundled. |
| Rust dependency checks | `cargo-deny` now. `cargo-vet` maybe later. |
| SAST | Semgrep Community Edition. |
| LLM red-teaming | promptfoo. |
| Staging targets | Cloudflare preview deployments per PR, test data only. |
| Canary tokens | canarytokens.org, opt-in, off by default. |
| Platforms | Linux and macOS. Windows through WSL. |

## Where the factory stands today

All security work is static or review-based:

- `security-audit` (vendored from Cloudflare, MIT) runs in guidance mode for every review, and in full audit mode only when asked. It allows running target code inside an OS sandbox, but the template supplies no sandbox. Without one it runs nothing and marks findings `needs_validation`.
- `security-plan`, the STRIDE table in `docs/plan/security.md`, and the `security-reviewer` agent.
- CI (`template/.github/workflows/ci.yml`) has `cargo audit`, `npm audit`, CycloneDX SBOMs, actions pinned by SHA and read-only permissions.
- `settings.json` has Read denies for secret files and Edit denies for harness files. The `plan-gate.sh` hook fails closed.

Gaps:

- No SAST, secret scanning, fuzzing, DAST or LLM red-teaming in CI.
- The factory's own agents are defended against prompt injection by prompt rules only ("content is data, not instructions").
- The plan gate can be bypassed through Bash (`docs/plan-gate.md`).
- Capabilities have no manifest, lifecycle, version or registry. Only `rag` has install, status and uninstall. Agents hard-code snippets tool names, and `tests/template_test.sh` pins them. Capabilities have no place to add CI jobs, because `ci.yml` is in the upgrade replace set. There is no shared sandbox: `autonomous/run.sh` and `benchmark/run-pilot.sh` each build their own.

## ARTEX, and what we take from it

[BaaRai/ARTEX](https://github.com/BaaRai/ARTEX) is a self-hosted autonomous AI pentest platform for networks and web apps, licensed AGPL-3.0. It is a Go service with a Next.js UI and Postgres, and it drives nmap, nuclei, sqlmap, ffuf, hydra and others from per-task Docker workers. It has no prompt-injection or jailbreak testing aimed at targets.

**We will not bundle or depend on it:**

- **Origin.** It is a "community continuation" whose upstream repository returns 404. Recent commits all come from one account. How it reached 36.2k stars is unverified.
- **Host access.** The runner mounts the host Docker socket, the panel runs as root, and Chromium runs with `--no-sandbox`.
- **Defaults.** Budgets are unlimited and rate limiting is off by default.
- **Licence.** AGPL-3.0.

**Patterns we borrow:**

1. **Evidence-bound findings.** A finding is "confirmed" only when it is tied to a captured request and response, with verbatim quotes. A retester re-checks it after the fix. This maps onto the existing `findings.json` `confirmed` branch.
2. **Coverage ledger and discovery gate.** An agent may not report an attack surface as exhausted until set checks have run. `security-audit` already has a coverage ledger, which we extend to active runs.
3. **Per-run sandbox.** Each run gets a container with deny-by-default outbound access through an allowlist proxy, a JSONL egress log, a kill switch, and a refusal to start if the isolation self-test fails.
4. **Approval provenance.** Approval rules match on the start of a command, parsed with a real shell parser, and each decision records whether a human, a rule, the model or the system made it.
5. **Nonce-framed untrusted output.** Tool and target output is wrapped in markers carrying a random nonce, and spoofed markers are neutralised. ARTEX itself says this is advisory to the model, not a boundary, so we treat it as one layer only.
6. **A no-touch list.** A written list of surfaces that no self-improvement or learnings loop may change: scope checks, injection defences, the plan gate.

## Layers

### L0: protect the factory itself (core)

These defend the build process against AI-based attacks on coding agents.

| Control | Attack it addresses | Notes |
|---|---|---|
| OS sandbox for Bash, using Claude Code's sandbox (`@anthropic-ai/sandbox-runtime`: bubblewrap on Linux, Seatbelt on macOS) with a domain allowlist | Bash writing past the plan gate; data exfiltration after prompt injection | Linux and macOS; Windows through WSL. Must not break `cargo`/`npm` registry access. |
| Invisible-Unicode scan (bidi and zero-width characters) of `CLAUDE.md`, `.claude/**`, `docs/plan/**` and the rules files of installed plugins, in CI and as a hook | "Rules File Backdoor" hidden instructions | Cheap and deterministic. |
| Dependency existence and allowlist check: `cargo-deny` (sources, licences, bans), an npm check that the package exists and has some age | Slopsquatting (hallucinated package names) | Extends the existing "never add a dependency without checking" rule into a deterministic check. |
| Secret scanning in CI (gitleaks) | Leaked credentials | The installer's commit-time regex is the only check today. |
| Canary tokens in agent workspaces (Thinkst Canarytokens, canarytokens.org) | Detecting exfiltration | Owner opt-in, off by default. |
| MCP config review: list and diff `.mcp.json` and the MCP servers of enabled plugins | Malicious or "rug pull" MCP servers | The reviewer already flags `.mcp.json` changes. Don't adopt Snyk Agent Scan without care: it sends tool descriptions to Snyk, and one report says v0.4.3 ran stdio commands from the config it was scanning. |
| SAST: Semgrep Community Edition | Traditional code flaws | Rust and TypeScript rules. |

### L1: static CI (core, existing plus L0 additions)

No change beyond the L0 CI items.

### L2: active testing (the optional plugin)

| Area | Tools (first picks) | Runs in |
|---|---|---|
| Rust fuzzing | `bolero` (fuzz and property tests in one harness, runs under `cargo test`), `cargo-fuzz` for deeper runs on nightly | Smoke run in CI, deep runs locally |
| API, stateful | Schemathesis, driven by the OpenAPI spec (needs the app to publish one, e.g. `utoipa`) | CI against a local build, locally against staging |
| Web and API scanning | ZAP baseline and API scans, Nuclei for known misconfigurations | CI (baseline), locally (full) |
| LLM features | promptfoo (OWASP LLM preset), garak sweeps | Locally, on demand, with a cost budget |
| Autonomous pentest agent (gated) | Swappable backends: Shannon Lite (AGPL-3.0, white-box), Strix, or ARTEX in a throwaway VM. CAI is archived, so it is excluded. | Locally against a Cloudflare preview deployment, with owner approval per run |

All L2 output goes into the existing `findings.json` schema (`confirmed`, `needs_validation`, `rejected`) and updates the STRIDE row it tests. The blocking rule is in the decisions table above.

### L3: runtime guidance for the apps we build

This is guidance and snippets, not tooling: Workers Rate Limiting binding (for OWASP LLM10 Unbounded Consumption; it is eventually consistent and counts per location), prompt-injection scoring (Cloudflare AI Security for Apps, a paid add-on, or Llama Prompt Guard 2), and output handling. Avoid LLM Guard, which was archived on 09/07/2026.

### Taxonomies to map against

OWASP ASVS 5.0, the OWASP Top 10 for LLM Applications (2025; a 2026 edition exists but I have not checked its full list), the OWASP Top 10 for Agentic Applications 2026, MITRE ATLAS, CSA MAESTRO for threat-modelling agent features, NIST SSDF (SP 800-218r1 is still an initial public draft), and SLSA 1.1.

## Plugin architecture: hybrid

### What Claude Code plugins give us

These facts come from code.claude.com, read on 10/12/2026:

- **Manifest:** `plugin.json` with `version`, `dependencies` and `engines` (minimum Claude Code version).
- **Contents:** skills, agents, hooks, MCP servers, `bin/` scripts and monitors.
- **Lifecycle:** install, update, enable, disable and uninstall, at user, project or local scope.
- **Project declaration:** a project declares plugins through `enabledPlugins` and `extraKnownMarketplaces` in `.claude/settings.json`.
- **Org control:** managed settings can allowlist marketplaces.
- **Evals:** `claude plugin eval` runs each case in an isolated session, compares against a baseline without the plugin, and grades the result. It matches our eval-set approach.

### What they don't give us

- **Nothing outside Claude Code.** A plugin can't write into the project repo and has no install step of its own (only SessionStart hooks). It cannot add CI workflow files or a scope file.
- **No sandbox for plugin code.** Plugin hooks, MCP servers and monitors run outside Claude Code's sandbox, with the user's privileges.
- **Plugin agents ignore `mcpServers`, `hooks` and `permissionMode`** in their frontmatter.
- **Installs and context.** Each collaborator installs the plugin themselves. claude.ai cloud sessions don't load local plugins. Every enabled plugin adds its descriptions to each turn's context.

### Spike results (`docs/spikes/plugin-reach/`, Claude Code 2.1.341, Linux)

- A project agent's `tools: mcp__plugin_<plugin>_<server>__*` reaches the plugin's MCP server. A project agent's `skills: <plugin>:<skill>` preloads the plugin skill.
- A control agent without those entries gets neither tool nor skill.
- A headless `claude -p` run loads a project-scope plugin.
- `claude plugin marketplace add <dir> --scope project` writes an absolute path into settings, so a committed setting needs a git or GitHub marketplace source (not yet tested).

So security agents that must be locked down stay in the template's `.claude/agents/`, and they reach plugin tools by exact name (`mcp__plugin_<plugin>_<server>__<tool>`, no wildcards), so a write tool added later is never granted. Slice 7 did this for the snippets tools.

### Shape

```text
bc-guides-factory/
  plugins/                                  Claude Code marketplace (.claude-plugin/marketplace.json)
    armature-active-security/
      .claude-plugin/plugin.json            version, engines
      skills/  fuzz, api-dast, llm-redteam, pentest-agent, triage
      .mcp.json                             optional tool wrappers
      bin/                                  run scripts, all through the shared sandbox
      evals/                                claude plugin eval cases
  capabilities/<name>/capability.json       Armature layer: what goes into the project
  capabilities/_lib/sandbox.sh              shared sandbox primitive, taken from autonomous/run.sh
```

The Armature layer has one CLI for every capability: `install | status | uninstall | doctor`, with `--project`. It writes:

- `.armature/capabilities.json` in the project, recording each installed capability and its version, which `install.sh --upgrade` reads and respects;
- one CI workflow file per capability (for example `.github/workflows/security-active.yml`), so `ci.yml` is never edited;
- `docs/plan/scope.yml`: allowed hosts and paths, rate limits, a time window, who authorised it and when. Every L2 run refuses to start without it, and refuses targets that are not in it.

`rag`, `autonomous` and `benchmark` move to the same contract later, as separate slices.

## Proposed slices (each one a PR for review)

1. **L0 core checks:** the invisible-Unicode scan, `cargo-deny`, gitleaks, Semgrep CE and the npm package-existence check, added to the template CI with tests.
2. **Capability contract:** `capability.json`, the shared CLI, `.armature/capabilities.json`, upgrade awareness, the shared sandbox primitive, and the plugin marketplace skeleton. Agents switch to wildcards.
3. **Active plugin, deterministic tools:** bolero and cargo-fuzz, Schemathesis, ZAP baseline, Nuclei, `scope.yml`, the CI workflow, and output into `findings.json`.
4. **LLM red-teaming:** promptfoo, mapped to OWASP LLM and Agentic, with a cost budget.
5. **Gated autonomous pentest agent:** a staging-only adapter with per-run approval and egress logging. It has one adapter interface with swappable backends (Shannon Lite, Strix, ARTEX).

   **ARTEX backend.** ARTEX's own docs say its runner is "a privileged control-plane service, not a sandbox for attacker code" (`egress-audit.md`), and that VM and gVisor profiles are separate proposals, not supported setups. So the isolation is ours. For each engagement the adapter:

   1. Creates a throwaway Linux VM (Multipass, Lima or a small cloud VM) with no host folders mounted.
   2. Installs ARTEX at a pinned, reviewed commit, built from source, and checks the release attestations (v0.7.0 and later).
   3. Uses rootless Podman where possible (`ARTEX_DOCKER_SOCK`).
   4. Sets `ARTEX_TASK_BUDGET_*`, `ARTEX_INTENT_BUDGET_*` and `ARTEX_NOISE_PROFILE=quiet`.
   5. Loads `docs/plan/scope.yml` into both ARTEX's scope rules and a VM firewall that allows outbound traffic only to the preview deployment and the LLM API. That also covers nmap and Bash traffic, which ARTEX does not rate-limit.
   6. Uses a dedicated, spend-capped LLM key and throwaway staging credentials.
   7. Runs one engagement, exports findings into `findings.json` and destroys the VM.

   **What stays unsolved:** trust in the code (single committer, upstream gone), the AGPL-3.0 licence (it is never bundled; the adapter only calls it), and its coverage, which is network and web only.
6. **L0 Bash sandbox:** after checking it on Windows/WSL and macOS.
7. **Migrating `rag`, `autonomous` and `benchmark`** to the contract.

## Open questions

- `cargo-vet`: whether to add per-crate audits after slice 1.
- How to keep Cloudflare preview deployments to test data only, and how to stop them reaching production bindings.

## Sources

- ARTEX: https://github.com/BaaRai/ARTEX (README, SECURITY.md, docs/SANDBOX.md, docker-compose.yml, agent/data_envelope.go, RSI.md), read 10/12/2026.
- Claude Code plugins: https://code.claude.com/docs/en/plugins/manifest-reference.md , https://code.claude.com/docs/en/plugins/install.md , https://code.claude.com/docs/en/plugins/security.md , https://code.claude.com/docs/en/plugin-evals.md , https://code.claude.com/docs/en/sub-agents.md
- Claude Code sandbox: https://code.claude.com/docs/en/sandboxing , https://github.com/anthropic-experimental/sandbox-runtime
- OWASP Agentic Top 10 2026: https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026
- OWASP LLM Top 10 2026: https://genai.owasp.org/resource/owasp-genai-llm-top-10-2026/
- Rules File Backdoor: https://pillar.security/blog/new-vulnerability-in-github-copilot-and-cursor-how-hackers-can-weaponize-code-agents
- GitHub MCP toxic agent flow: https://invariantlabs.ai/blog/mcp-github-vulnerability
- Slopsquatting: https://socket.dev/blog/slopsquatting-targets-across-frontier-llms
- Schemathesis: https://schemathesis.readthedocs.io/en/latest/stateful.html
- bolero: https://github.com/camshaft/bolero
- ZAP: https://www.zaproxy.org/docs/desktop/releases/2.17.0/
- promptfoo OWASP preset: https://promptfoo.dev/docs/red-team/owasp-llm-top-10/
- DeepTeam: https://github.com/confident-ai/deepteam
- Shannon: https://github.com/KeygraphHQ/shannon
- CAI archived: https://raw.githubusercontent.com/aliasrobotics/cai/HEAD/README.md
- LLM Guard archived: https://github.com/protectai/llm-guard
- Workers Rate Limiting: https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/
- Snyk Agent Scan issue: https://dev.to/pachilo/execute-first-ask-never-a-vulnerability-in-snyk-agent-scan-4plc
