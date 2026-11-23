# Snippet RAG prototype (Rust + React/shadcn)

Local library of vetted templates, snippets, test patterns and conventions that
Claude Code can search through an MCP tool, plus the evaluation and the 3-arm
experiment from the spec (22/11/2026) to test whether it actually cuts cost.

## What was and was not run (22/11/2026, in a cloud sandbox)

| Part | Status |
|---|---|
| Seed library: 24 entries (10 Rust, 14 React) | **23 pass their own tests** (`cargo test`, `vitest`); `cargo clippy -D warnings` and `tsc --noEmit` clean. `react-component-conventions` has no test, so it is not marked verified. |
| Schema, ingest, hybrid search, MCP server | Run against Postgres 16 + pgvector 0.6 (not the Postgres 17 / pgvector image in `docker-compose.yml`). MCP server answered `search_snippets` over stdio. |
| Embeddings with `nomic-embed-text` | **Not run.** Ollama's model registry was blocked here. Tests used `RAG_EMBEDDER=hash`, a non-semantic stand-in. |
| Retrieval hit rate / Giskard | Scripts run end to end, but only with the hash embedder, so **the numbers mean nothing** and are not reported. The Giskard LLM judge was not run (no API key). |
| `docker compose` | Not run (no Docker daemon). |
| Experiment harness | Mechanics tested with a fake `claude` binary only. **No real Claude Code runs, so no cost or savings figures exist.** |
| shadcn components | The shadcn registry was blocked, so `verify/react/src/components/ui/` holds small stand-ins with the same exports (see the README there). Entries import `@/components/ui/*` as a real shadcn project does. |

## Layout

```
scripts/                  one-command wrappers (setup, verify, ingest, search, eval, experiment, down, run-all)
docker-compose.yml        Postgres 17 + pgvector, Ollama
sql/001_schema.sql        entries + chunks, HNSW (cosine) + GIN full-text
rag/                      chunking (tree-sitter), embed (Ollama), ingest, search (RRF), mcp_server
library/rust, library/react   seed entries; YAML header in // comments, then code
library/verified.json     entry id -> date its tests last passed (written by verify/ only)
verify/rust, verify/react     harnesses that test every entry and update verified.json
eval/retrieval_eval.jsonl 60 labelled queries (33 Rust, 27 React) -> expected entry ids
eval/hit_rate.py          primary metric: hit@1, hit@3, MRR@10, per language, misses
eval/giskard_eval.py      Giskard v3 checks: deterministic top-3 check + optional LLM judge
experiment/               tasks.csv, task template, arms A/B/C, run.py, analyse.py
```

## Quick start (scripts)

Needs Docker, [uv](https://docs.astral.sh/uv/), Python 3.12+, curl, and for verification
cargo and Node 20+. The scripts are bash (macOS, Linux, or WSL/Git Bash on Windows). Each
one checks what it needs first and stops with a message saying what to do. All are safe to
re-run. Settings can go in an optional `.env` file here (git-ignored).

```bash
scripts/run-all.sh                 # setup + verify + ingest + smoke search + eval (all free)
SKIP_VERIFY=1 scripts/run-all.sh   # same, without the cargo/npm library tests
scripts/run-all.sh --eval          # also installs Giskard
```

| Script | What it does |
|---|---|
| `scripts/setup.sh [--eval]` | Starts Postgres (and Ollama in Docker unless it already runs natively), waits for both, pulls `nomic-embed-text` if missing, runs `uv sync`. |
| `scripts/verify.sh [rust\|react]` | Runs each library entry's own tests and updates `library/verified.json`. |
| `scripts/ingest.sh [--prune\|--force]` | Loads `library/` into Postgres. Unchanged files are skipped. |
| `scripts/search.sh "<query>" [--lang rust\|ts] [--mode text] ...` | Command-line search. |
| `scripts/eval.sh` | Hit rate for text, vector and hybrid, the no-language-filter variant, and Giskard checks. The LLM judge runs only if `ANTHROPIC_API_KEY` and `RAG_JUDGE_MODEL` are set (`RAG_JUDGE_LIMIT`, default 10). Output in `eval/results/`. |
| `scripts/mcp-add.sh` | Run it from your project folder: registers the `snippets` MCP server with Claude Code there. |
| `scripts/experiment.sh plan\|pilot\|full <model-id>` | The paid 3-arm experiment. Checks `repos.env`, ready tasks and an ingested library first, rebuilds arm C, then runs. `pilot` is 3 tasks x 3 arms x 1 rep (`PILOT_TASKS=a,b,c` to change). |
| `scripts/experiment.sh analyse` | Summarises `experiment/runs/results.csv`. |
| `scripts/down.sh [--wipe]` | Stops the containers. `--wipe` also deletes the database and model volumes. |

`run-all.sh` never runs the experiment, because that uses real Claude Code runs and costs money.

**What was tested (22/11/2026, cloud sandbox):** `ingest`, `search`, `eval` (with Giskard
deterministic checks), `verify` (10 Rust, 13 React entries passed), `mcp-add` (server showed
as connected in `claude mcp get`) and `experiment.sh plan` ran against Postgres 16 +
pgvector with `RAG_EMBEDDER=hash`, plus every error path for missing prerequisites.
**Not tested:** `setup.sh` and `down.sh` end to end (Docker Hub rate-limited the pgvector
image and the Ollama model registry was blocked), real `nomic-embed-text` embeddings,
`experiment.sh pilot`/`full` with real Claude Code, and the Giskard LLM judge.

The manual steps below are what the scripts run.

## Run it (manual steps)

Needs Docker, [uv](https://docs.astral.sh/uv/), Python 3.12+, and for verification
cargo and Node 20+.

```bash
# 1. Stack (Postgres on host port 5433, Ollama on 11434). Schema loads on first start.
docker compose up -d
docker compose exec ollama ollama pull nomic-embed-text   # or `ollama pull` if Ollama runs natively

# 2. Python env
uv sync                 # add --extra eval for Giskard

# 3. (Optional) re-verify the library on your machine; updates library/verified.json
DATABASE_URL=postgres://rag:rag@localhost:5433/rag verify/rust/verify.sh
verify/react/verify.sh

# 4. Ingest and search
uv run python -m rag.ingest
uv run python -m rag.search "axum handler that returns JSON 404" --lang rust
uv run python -m rag.search "zod form" --mode text      # text-only, no embeddings

# 5. Retrieval evaluation (Phase 3) - compare retrievers before any coding runs
for m in text vector hybrid; do uv run python -m eval.hit_rate --mode $m --out eval/results/$m.json; done
uv run python -m eval.hit_rate --no-lang-filter        # harder variant
uv run python -m eval.giskard_eval                      # deterministic checks only
ANTHROPIC_API_KEY=... uv run python -m eval.giskard_eval --judge anthropic/<model-id> --limit 10

# 6. Use it from Claude Code (in the repo you are working on)
claude mcp add snippets -- uv run --directory /abs/path/to/rag-prototype python -m rag.mcp_server
```

Settings are environment variables (see `rag/config.py`): `RAG_DATABASE_URL`,
`OLLAMA_URL`, `RAG_EMBED_MODEL`, `RAG_MAX_CHUNK_TOKENS` (1200), `RAG_RESULT_TOKEN_BUDGET`
(3000 tokens per tool call), `RAG_MCP_LOG` (JSONL log of tool calls, used by the experiment).

### Adding entries

Copy any file in `library/` and edit the header (`id`, `kind`, `framework`, `title`,
`when_to_use`, `deps`). Write `when_to_use` the way you would ask for it; it is weighted
highest in both retrievers. Add a test, run the verify script, then `rag.ingest`
(unchanged files are skipped; `--prune` removes deleted ones). The spec target is 100 to
200 entries from your own code.

## Experiment (Phases 1 and 4)

1. Write the tasks **before** adding more entries, from real work. `experiment/tasks.csv`
   has 24 slots; 6 per stack carry the spec's categories, the other 12 are yours. Copy
   `experiment/tasks/_template/` to `experiment/tasks/<task_id>/` and fill in
   `prompt.md`, `task.env` (repo + base commit) and `hidden_tests.sh` + `hidden/`.
   Set `status` to `ready`.
2. Put your repo paths in `experiment/repos.env`. In each repo, allow the build and
   test commands in `.claude/settings.json` so `--permission-mode acceptEdits` can run them.
3. Arm C: edit `experiment/arms/static_ids.txt`, then
   `uv run python experiment/arms/build_static_claude_md.py`. Note the 10 default
   entries add about 27 KB (roughly 7 to 8k tokens) to CLAUDE.md.
4. Check the CLI flags in `run.py` against `claude --help`, then pilot (spec: 3 tasks
   x 3 arms) to estimate cost before the full 216 runs:
   ```bash
   uv run python experiment/run.py --model <model-id> --tasks rust-01,rust-02,react-01 --reps 1
   uv run python experiment/run.py --model <model-id>            # full run, resumable
   uv run python experiment/analyse.py
   ```
   `analyse.py` prints per-task cost per passing run, pass rate and turns per arm, then
   applies the spec's decision rule (B at least 20% cheaper per passing task than A,
   paired per task; pass rate not lower; B beats C).

## Design notes

- **LlamaIndex: switched to plain SQL + Python for now.** Reasons: the spec's entry
  fields (`kind`, `lang`, `framework`, `verified_at`, `deps`) work best as real columns
  that both retrievers filter on, and the whole hybrid query plus RRF is one SQL
  statement in `rag/search.py`. LlamaIndex's Postgres store manages its own table
  layout, and its code splitter would replace the item-boundary chunker here. Fewer
  dependencies also means less to keep current. Adding LlamaIndex later is a contained
  change if you want its rerankers or query engines.
- **Chunking:** entries under 1200 estimated tokens stay whole (most are). Larger ones
  split at top-level items with attributes and doc comments kept attached; `mod tests`
  and `describe` blocks become their own chunk; short imports are repeated in each chunk.
- **Hybrid search:** top 20 by cosine distance (HNSW) and top 20 by `ts_rank_cd` over an
  OR query, fused with reciprocal rank fusion (k = 60), one best chunk per entry. The text
  index uses the `simple` config so identifiers like `query_as` and `useForm` are not stemmed.
- **nomic-embed-text** prefixes (`search_document:` / `search_query:`) are applied in `rag/embed.py`.

## Tests

```bash
uv run python -m unittest discover -s tests    # header parsing and k limits; no database or Ollama needed
```

Free-text header fields (`title`, `when_to_use`) are read as written. Quotes are optional, so
`#[cfg(test)]` and `a: b` are safe in them.

## Known limitations

- Search ranks but does not filter: it always returns the top-ranked entries, even when none is
  relevant. The MCP tool therefore defaults to `k=2` and caps at 3 (`RAG_MCP_DEFAULT_K`,
  `RAG_MCP_MAX_K`). A real similarity cutoff needs measured distances for relevant and unrelated
  queries first, so it is not added yet.
- The eval queries were written by Claude after the library, so they share its wording.
  Expect them to overstate hit rate. Add 20+ queries in your own words before tuning.
- Token counts in the MCP log are estimates (characters / 3.5), not tokenizer counts.
  The experiment's cost figures come from Claude Code's own JSON output instead.
- With a metadata filter, pgvector's HNSW scan can return fewer than 20 candidates;
  fine at this size. pgvector 0.8 (in the Docker image) has `hnsw.iterative_scan` if needed.
- Versions verified: axum 0.8.9, tokio 1.54, sqlx 0.8.6, clap 4.6, thiserror 2.0,
  serde 1.0; React 19.3, react-hook-form 7.92, zod 4.6, @hookform/resolvers 7.0,
  TanStack Query 5.108, TanStack Table 8.21 (v9 exists; the DataTable entry targets v8),
  Vitest 5.1, TypeScript 7.0.
