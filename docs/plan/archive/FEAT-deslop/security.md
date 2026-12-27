# Security plan: plainer mockups from the artificer (FEAT-deslop)

Built, 26/12/2026. No sign-in, role, secret, permission, tool, network call or dependency is added. Authentication, authorisation and roles are unchanged from the shared `security.md`.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Outside web text to an agent file | Tampering: text from the post or skill carries instructions into the agent | The rules are in our own words, the exact text is in `architecture.md` for approval, and nothing is installed | Both reviewers compare the diff with `architecture.md`; hidden character lint | met: both reviewers matched the seven lines to `architecture.md`, and the lint passes |
| Agent file to its existing guards | Elevation of privilege: an edit weakens the self-contained, stop, write-only-under-`docs/plan/` or data rule | Lines are only added | AC-2: the diff has no removed line; existing checks unchanged | met: 7 lines added, 0 removed in each copy |
| Root `.claude/` copy | Tampering: the installed copy differs from the reviewed one | Byte comparison, and the owner accepts the copy | AC-3: existing check in `tests/template_test.sh` | met: same blob, and the owner accepted FEAT-deslop-T1-sec-1 on 26/12/2026 |
