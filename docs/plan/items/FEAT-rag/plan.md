# Plan

## Intent

Item `FEAT-rag`. Its unfinished tasks and their criteria, ids and wording unchanged, from `docs/plan/archive/root-20261225/plan.md`.

SRE intent, confirmed on 13/12/2026: an opt-in `sre` capability that checks how the harness and deployed apps really perform. S40 is built: an on-demand report from the harness records. S41 adds how the `rag` capability is really used (owner, 24/12/2026). The first report from real use comes later, as RAG (owner, 25/12/2026). Details: `docs/plan/intent-sre.md`.

## UX and acceptance criteria

The report mockup is in the S41 section of `docs/plan/ux.md`.

- AC-195: The `rag` server creates its call log so that only its owner can read it. The guide says to keep the call log and the eval file outside any repo. The README check tells options with a hyphen apart. A test feeds a line the server really logged to the report.
- AC-174: One report from a real `rag` call log is recorded in `docs/evals.md`. It belongs to the later task RAG-2, not to S41.

## Architecture

## Security

## Cost

## CI and deployment

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder: S41-T1-code-1, S41-T1-sec-1, S41-T1-sec-2 and S41-T1-sec-3 (RAG-1). Before each task, also check that file's `open` rows that name one of the task's files.

RAG-1, then RAG-2, once the owner has a project with real `rag` use. Nothing waits for them.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| RAG-1 | Protect the call log and tighten its checks | RAG First real rag report | AC-195 | `capabilities/rag/rag/mcp_server.py`, `capabilities/rag/tests/test_call_log.py`, `capabilities/rag/README.md`, `capabilities/sre/README.md`, `tests/sre_test.sh`, `docs/harness-changes.md`. Closes S41-T1-code-1, S41-T1-sec-1, S41-T1-sec-2, S41-T1-sec-3 | 60 | n/a: a file mode, guide text and two checks |
| RAG-2 | Owner step: one report from real use **[owner]** | RAG First real rag report | AC-174 | `docs/evals.md`. The owner sets `RAG_MCP_LOG` in a project that uses `rag`, works normally, runs the report and pastes the rag part | 10 | n/a: owner step |

## Deferred acceptance criteria

## Planning gate checklist

- [ ] Intent framed through the interview
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [ ] Authentication answered, including social logins and MFA
- [ ] Authorisation and roles answered
- [ ] NIST and OWASP guidance applied
- [ ] STRIDE table filled in for each trust boundary
- [ ] SBOM kept, and trusted libraries only
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [ ] Plan approved
