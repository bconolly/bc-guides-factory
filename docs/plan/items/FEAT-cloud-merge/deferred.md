# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-cloud-merge-T1-sec-5 | FEAT-cloud-merge-T1 | decide on GIT_NAMESPACE, GIT_SSH_COMMAND and GIT_TRACE* before the fetch is added, because trace output can hold the remote address (template/.claude/skills/close-feature/merge-main.sh:20) | inquisitor | fixed in FEAT-cloud-merge-T2 |
| FEAT-cloud-merge-T1-sec-7 | FEAT-cloud-merge-T1 | a link that main brings in at a shared plan file would make check-links --root refuse --back-out; test it and decide in T3 (template/.claude/skills/close-feature/merge-main.sh:27) | inquisitor | open |
| FEAT-cloud-merge-T2-code-7 | FEAT-cloud-merge-T2 | a password helper (GIT_ASKPASS) can still open a prompt during the fetch over HTTPS, though architecture.md says no password prompt; the owner chooses between turning helpers off and correcting that wording (template/.claude/skills/close-feature/merge-main.sh:41) | commissar | open |
| FEAT-cloud-merge-T2-code-9 | FEAT-cloud-merge-T2 | not verified: macOS, a disk that ignores case, and the write test inside the local sandbox, which architecture.md lists under T2 (template/.claude/skills/close-feature/merge-main.sh:84) | commissar | open |
| FEAT-cloud-merge-T2-sec-6 | FEAT-cloud-merge-T2 | a merge driver set up in local git settings and chosen by an attribute can keep one side silently; name it in architecture.md as part of the accepted settings limit (template/.claude/skills/close-feature/merge-main.sh:27) | inquisitor | open |
| FEAT-cloud-merge-T2-sec-10 | FEAT-cloud-merge-T2 | when hook names cannot be read after the merge, APPROVED stays on disk with the merge open; a plain rm would shut the gate without running git (template/.claude/skills/close-feature/merge-main.sh:135) | inquisitor | open |
