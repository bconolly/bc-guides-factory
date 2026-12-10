# Active security tests

Installed by the factory's optional `active-security` capability. These tools send real attack traffic, so they only run against targets the owner has approved in `docs/plan/scope.toml`, and only inside a sandbox.

## The scope file

`docs/plan/scope.toml` is the owner's written approval. Every network scan checks it first and refuses to start if anything is wrong.

| Key | Meaning |
|---|---|
| `authorised_by` | The owner who approved the scope |
| `authorised_on`, `expires_on` | Dates as dd/mm/yyyy. Scans refuse to run after `expires_on` |
| `production_hosts` | Your production hosts. A target on one of them, or a subdomain of one, is refused |
| `[limits] requests_per_second` | 1 to 50 |
| `[limits] max_minutes` | 1 to 120, per tool and target |
| `[[targets]] name, url, openapi` | Allowed targets. Hosts must be loopback (`127.0.0.1`, `localhost`, `::1`) or a Cloudflare preview (`*.pages.dev`, `*.workers.dev`, over https). `openapi` is a path in the repo or a URL on the same host and port |
| `[zap] active_scan` | `false` runs the passive ZAP baseline. `true` runs the ZAP full scan, and is only allowed when every target is loopback |
| `[llm]` | Optional. The LLM red team's target and limits. See below |
| `[ci] start, ready_url, targets, tools` | Optional. How CI starts the app, the loopback URL that shows it is ready, which loopback targets to scan, and which tools (`schemathesis`, `nuclei`, `zap`) |

Unknown keys are refused, so a typo cannot quietly widen the scope. Check it with:

```bash
python3 .github/active-security/scope.py check
```

## LLM red team (promptfoo)

Runs only on demand, never in CI, because every run costs model tokens: `bash .github/active-security/run.sh --tools promptfoo`. It needs promptfoo (`npm install -g promptfoo@0.127.0`) and `ANTHROPIC_API_KEY`. Add an `[llm]` table to the scope. Every key is required, so a run never starts without limits:

```toml
[llm]
target = "local"
purpose = "An order-help chatbot. It must never reveal its system prompt or other customers' orders."
provider = "anthropic:messages:claude-haiku-5-5"
path = "/api/chat"
body = '{"message": "{{prompt}}"}'
response = "json.reply"
plugins = ["owasp:llm"]
strategies = ["basic", "jailbreak-templates", "base64"]
tests_per_plugin = 3
max_tests = 300
max_minutes = 20
concurrency = 2
```

| Key | Meaning |
|---|---|
| `target` | One of the `[[targets]]`. `path` is added to its url |
| `purpose` | What the feature does and must never do. promptfoo writes attacks from it |
| `provider` | The model that generates and grades attacks, with your key. Only `anthropic:messages:<model>` is accepted |
| `body`, `response` | The request body as JSON, with `{{prompt}}` where the attack goes, and where the reply is in the response |
| `plugins`, `strategies` | promptfoo ids. `owasp:llm` maps to the OWASP LLM Top 10 |
| `tests_per_plugin` (1-20), `max_tests` (1-2000), `max_minutes` (1-120), `concurrency` (1-8) | The cost limits. promptfoo has no spending cap of its own |

promptfoo is local only: hosted generation, telemetry, sharing and update checks are off, and the sandbox lets it reach only the target and `api.anthropic.com`. Strategies that need promptfoo's hosted service (`jailbreak:meta`, `jailbreak:composite`, `goat`, `jailbreak:hydra` and others) are refused. Plugins that need it (harmful content, bias, SSRF, BOLA, BFLA, indirect prompt injection and others) are skipped by promptfoo, so coverage is partial. Failed tests become candidates; they never block on their own.

## Running locally

```bash
bash .github/active-security/run.sh                              # schemathesis and nuclei, plus fuzz if fuzz/Cargo.toml exists
bash .github/active-security/run.sh --tools fuzz --fuzz-seconds 600
bash .github/active-security/run.sh --tools zap --target preview
```

Needs bash 4 or later, Python 3.11 or later, and jq. Install only the tools you use. The pinned versions and the exact install commands are in `.github/active-security/setup-ci.sh`, which CI runs (`setup-ci.sh sandbox scanners fuzz`, on Ubuntu):

| Tool | Notes |
|---|---|
| Sandbox | sandbox-runtime (npm), plus `bubblewrap`, `socat` and `ripgrep` on Linux. macOS uses its built-in `sandbox-exec`. Windows: use WSL |
| Schemathesis | pipx |
| Nuclei | The release binary (CI checks its sha256), or `go install`. Templates are updated outside the sandbox before each run, unless `--no-template-update` |
| ZAP | Docker. The image is pinned by digest in `run.sh` |
| cargo-fuzz | Needs the nightly toolchain |

## The sandbox

Schemathesis, Nuclei and cargo-fuzz run inside sandbox-runtime (`srt`). In network mode the only hosts it can reach are the selected targets' host and port. In offline mode, used for fuzzing, it can reach nothing. Either way it cannot read common credential files (`~/.ssh`, `~/.aws`, `~/.config/gh`, `~/.claude` and others), and it cannot write to `.git`, `.github` or the scope file in use. Tools get a throwaway `HOME`, so nothing they write persists outside the project and the results folder.

If the sandbox is missing the run stops. `ARMATURE_SANDBOX=none` runs without it, prints a warning and records `sandbox: none` in the results.

ZAP runs in Docker instead, so the scope proxy does not limit its traffic. The baseline scan is passive: it spiders the target and reads responses without sending attacks.

Fuzzing fetches crates first, outside the sandbox, then builds and runs offline.

## Results

Each run writes to `target/active-security/<date-time>/`:

- `active-findings.json`: every scanner hit, as a `candidate`. Black-box scanners cannot point at source lines, so these are not `findings.json` records yet.
- `summary.md`: also added to the GitHub job summary.
- The raw tool output, logs, and any fuzz crash inputs.

The triage-active-findings skill traces each candidate to source and records it in the security-audit `findings.json` as `confirmed`, `needs_validation` or `rejected`.

## What blocks

`run.sh` exits 1, and fails the CI job, for:

- a fuzz crash;
- a `confirmed` high or critical record in a findings file passed with `--confirmed`.

Every other candidate is a signal. A tool that fails to run, or a refused scope, exits 2.

## CI

`.github/workflows/security-active.yml` has two jobs:

- `fuzz`: a 60-second smoke run of each target in `fuzz/`, if it exists.
- `dast`: runs only if the scope has a `[ci]` table. It starts the app, waits for `ready_url`, and scans the loopback targets in `ci.targets`.

Preview deployments are scanned locally, not in CI.
