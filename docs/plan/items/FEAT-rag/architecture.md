# Architecture

No shared section is written for these tasks. The nearest is `docs/plan/architecture.md`, section "S41: rag use".

## Architecture

The old plan has no line here for these tasks.

## Security

The old plan has no line here for these tasks.

## Cost

The old plan has no line here for these tasks.

## CI and deployment

The old plan has no line here for these tasks.

## Slices and tasks

RAG-1, then RAG-2, once the owner has a project with real `rag` use. Nothing waits for them.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| RAG-1 | Protect the call log and tighten its checks | RAG First real rag report | AC-195 | `capabilities/rag/rag/mcp_server.py`, `capabilities/rag/tests/test_call_log.py`, `capabilities/rag/README.md`, `capabilities/sre/README.md`, `tests/sre_test.sh`, `docs/harness-changes.md`. Closes S41-T1-code-1, S41-T1-sec-1, S41-T1-sec-2, S41-T1-sec-3 | 60 | n/a: a file mode, guide text and two checks |
| RAG-2 | Owner step: one report from real use **[owner]** | RAG First real rag report | AC-174 | `docs/evals.md`. The owner sets `RAG_MCP_LOG` in a project that uses `rag`, works normally, runs the report and pastes the rag part | 10 | n/a: owner step |

## How to run it

n/a
