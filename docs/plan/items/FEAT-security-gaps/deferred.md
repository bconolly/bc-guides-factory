# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-security-gaps-T1-sec-4 | FEAT-security-gaps-T1 | .gitleaksignore, .gitleaks.toml and deny.toml are not in the protected list, so a pull request that loosens them is not failed by check (template/.github/scripts/check-patterns.sh) | inquisitor | open |
| FEAT-security-gaps-T1-sec-5 | FEAT-security-gaps-T1 | gitleaks misses a secret added only in the conflict resolution of a merge commit (template/.github/scripts/run-gitleaks.sh:5) | inquisitor | dropped by owner, msg: "Carry 7, drop 3" |
| FEAT-security-gaps-T1-sec-6 | FEAT-security-gaps-T1 | a secret-like string on any fetched branch fails every pull request, since the scan reads all branches (template/.github/scripts/run-gitleaks.sh:5) | inquisitor | dropped by owner, msg: "Carry 7, drop 3" |
| FEAT-security-gaps-T2-sec-11 | FEAT-security-gaps-T2 | editing .git/config with the file tools has no deny rule, and it can set core.hooksPath or core.fsmonitor (template/.claude/settings.json) | inquisitor | open |
| FEAT-security-gaps-T3-code-2 | FEAT-security-gaps-T3 | the template asks for cargo-deny 0.22.3 but its pinned install-action lists only up to 0.22.0, so the download has no recorded checksum (template/.github/workflows/ci.yml:24) | commissar | open |
| FEAT-security-gaps-T2-flaky-1 | FEAT-security-gaps-T2 | armature-monitor crates/monitor-server/tests/hook_snippet.rs::it_never_connects_to_anything_but_a_bare_loopback_origin failed once in a full run with a broken pipe, then passed 3 of 3 alone on the branch and on main | main session | open |
| FEAT-security-gaps-T2-sec-12 | FEAT-security-gaps-T2 | armature-monitor .gitignore lacks the template lines for .dev.vars, *.env and docs/plan/.progress-seen; the upgrade does not touch it (.gitignore) | inquisitor | open |
| FEAT-security-gaps-T2-sec-13 | FEAT-security-gaps-T2 | github.com is an allowed sandbox host, so the sandbox does not stop data going there if a credential is reachable (template/.claude/settings.json) | inquisitor | dropped by owner, msg: "Carry 7, drop 3" |
| FEAT-security-gaps-T3-sec-4 | FEAT-security-gaps-T3 | the security job in armature-monitor blocks no merge until the owner makes it a required check (.github/workflows/ci.yml) | inquisitor | open |
| FEAT-security-gaps-SG1-fix1-code-1 | FEAT-security-gaps-SG1-fix1 | the root deny rule Read(**/secrets.yml) also matches .github/workflows/secrets.yml, so the Read tool may refuse that workflow (.claude/settings.json:52) | commissar | open |
