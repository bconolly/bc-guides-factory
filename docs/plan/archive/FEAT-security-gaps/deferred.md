# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-security-gaps-T1-sec-5 | FEAT-security-gaps-T1 | gitleaks misses a secret added only in the conflict resolution of a merge commit (template/.github/scripts/run-gitleaks.sh:5) | inquisitor | dropped by owner, msg: "Carry 7, drop 3" |
| FEAT-security-gaps-T1-sec-6 | FEAT-security-gaps-T1 | a secret-like string on any fetched branch fails every pull request, since the scan reads all branches (template/.github/scripts/run-gitleaks.sh:5) | inquisitor | dropped by owner, msg: "Carry 7, drop 3" |
| FEAT-security-gaps-T2-sec-13 | FEAT-security-gaps-T2 | github.com is an allowed sandbox host, so the sandbox does not stop data going there if a credential is reachable (template/.claude/settings.json) | inquisitor | dropped by owner, msg: "Carry 7, drop 3" |
