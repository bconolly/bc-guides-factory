# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-cloud-merge-T1-sec-5 | FEAT-cloud-merge-T1 | decide on GIT_NAMESPACE, GIT_SSH_COMMAND and GIT_TRACE* before the fetch is added, because trace output can hold the remote address (template/.claude/skills/close-feature/merge-main.sh:20) | inquisitor | open |
| FEAT-cloud-merge-T1-sec-7 | FEAT-cloud-merge-T1 | a link that main brings in at a shared plan file would make check-links --root refuse --back-out; test it and decide in T3 (template/.claude/skills/close-feature/merge-main.sh:27) | inquisitor | open |
