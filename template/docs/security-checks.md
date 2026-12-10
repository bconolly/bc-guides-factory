# Security checks in CI

These run in the `security` job of `.github/workflows/ci.yml`, plus one step in the `rust` job. Together they defend the project, and the agents that build it, against traditional and AI-based attacks. The design is in the factory's `docs/active-security-design.md` (layer L0).

| Check | Blocks the merge? | What it catches |
|---|---|---|
| `check-hidden-unicode.sh` | Yes | Bidi controls, tag characters and variation selector supplement characters in any tracked text file. In instruction files it also catches zero-width characters, soft hyphens and invisible operators. Instruction files are `CLAUDE.md`, `AGENTS.md`, `.mcp.json`, anything under `.claude/`, `.github/` or `docs/plan/`, and any `.md`, `.mdc` or `.txt` file. These characters can hide instructions from a human reviewer while an agent still reads them (the "Rules File Backdoor"), or make code read differently from how it compiles ("Trojan Source"). |
| gitleaks | Yes | Secrets anywhere in the git history, not only in the latest commit. Output is redacted. |
| `check-new-deps.py` (pull requests only) | Yes | New direct dependencies in any `Cargo.toml` or `package.json` that the registry (crates.io or npm) does not have, or that were first published less than 30 days ago. An LLM can invent a package name, and an attacker can register it ("slopsquatting"). `npm ci` and `cargo` only check that a package exists. |
| `cargo deny check bans licenses sources` | Yes | Crates from an unknown registry or a git source, `*` version requirements, and licences outside the allowlist in `deny.toml`. Vulnerability advisories stay with `cargo audit`. |
| Semgrep CE, ruleset `p/default` | No (report only) | Common code flaws. Metrics are off. Read the step log. Make it blocking once the noise is known by removing `continue-on-error`. |

## When a check flags something

- **Hidden character.** Remove it. In code, write the character as an escape, such as `"\u{200D}"` in Rust or `"\u200D"` in TypeScript, so that it is visible. An emoji with a zero-width joiner is fine in code, but not in an instruction file. If a real case can't be written another way, change the CI step to pass the file list without that file. That is an owner-reviewed `.github/` change.
- **Secret.** Treat it as leaked: rotate it first, then remove it from the history. Deleting it in a new commit is not enough.
- **New dependency.** Check by hand that it is the package you meant: the name, the owner, the repository and the download count. Then add a line `cargo:<name>` or `npm:<name>` to `.github/new-dependency-allowlist.txt`. To change the age limit, pass `--min-age-days N` in the CI step.
- **cargo-deny licence.** Add the licence to `allow` in `deny.toml` only if you accept its terms. For a git source, add it to `[sources] allow-git`.

## Limits

- The new-dependency check covers direct dependencies only. Transitive ones come from the lock files: `cargo audit`, `npm audit` and cargo-deny's source rules cover those.
- It needs crates.io and registry.npmjs.org at CI time. If either cannot be reached, the step fails rather than passing.
- gitleaks is installed with `go install` at a pinned version, through the Go module proxy and checksum database. That needs Go on the runner. The GitHub-hosted Ubuntu image is expected to have it, and the step fails with a clear message if it doesn't. If the runner's Go is older than gitleaks needs, Go downloads the right toolchain itself.
- The Semgrep registry rules were not run in the factory's own tests, because the session that built this could not reach semgrep.dev. The first CI run is the test.
- The allowlist and these scripts live under `.github/`, so the `security-reviewer` always reports a change to them for the owner.
