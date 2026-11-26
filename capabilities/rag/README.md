# Snippet RAG capability (Rust + React/shadcn)

**Install, check or remove it with `install.sh`** (see the factory README, "Optional capability: snippet RAG"). It is opt-in, config lives in `.env` (copy `.env.example`), and the MCP server is registered in Claude Code's local scope only. The steps below are what it runs. After the move from `rag-prototype/` (26/11/2026), re-run `scripts/install-hooks.sh` if you installed the git hook earlier, because the old hook points at the old path, and re-register the MCP server (`scripts/mcp-add.sh --remove`, then `scripts/mcp-add.sh`) from your project folder.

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
| `scripts/ingest.sh [--prune\|--force]` | Loads `library/` into Postgres. Unchanged entries are skipped (a re-run of the tests that only moves the verified date updates the date, with no re-embedding). |
| `scripts/install-hooks.sh [--remove]` | One-off per clone. Installs a git `post-merge` hook: after a `git pull`/merge that changes `library/`, it runs `ingest.sh --prune` in the background (log: `.ingest-hook.log`). Needs Postgres and Ollama running; if they are down it logs the error and the pull still succeeds. Refuses to overwrite a `post-merge` hook that isn't ours. |
| `scripts/auto-update.sh [--dry-run]` | No hand editing. Pulls `RAG_SOURCE_REPO` (set in `.env`); if Rust/TS source changed since the last run, asks `claude -p` (your logged-in CLI, no API key) to draft up to 3 entries, runs each through `verify.sh`, moves failures to `library/_rejected/`, and ingests the rest. Uses subscription tokens only when source changed. Log: `.auto-update.log`. |
| `scripts/install-schedule.sh [HH\|--remove]` | macOS only. Plist and `launchctl` calls tested with a fake `launchctl`; a real launchd run on a Mac has not been done. Runs `auto-update.sh` daily (default 06:00) via launchd. |
| `scripts/search.sh "<query>" [--lang rust\|ts] [--mode text] ...` | Command-line search. |
| `scripts/eval.sh` | Hit rate for text, vector and hybrid, the no-language-filter variant, and Giskard checks. The LLM judge runs only if `ANTHROPIC_API_KEY` and `RAG_JUDGE_MODEL` are set (`RAG_JUDGE_LIMIT`, default 10). Output in `eval/results/`. |
| `scripts/mcp-add.sh [--remove]` | Run it from your project folder: registers (or removes) the `snippets` MCP server with Claude Code there, in local scope. |
| `scripts/experiment.sh plan\|pilot\|full <model-id>` | The paid 3-arm experiment. `plan` and `full` refuse while any task in `tasks.csv` is `draft` (`ALLOW_PARTIAL=1` overrides); `pilot` refuses if any of its tasks is not `ready`. Checks `repos.env`, ready tasks and an ingested library first, rebuilds arm C, then runs. `pilot` is 3 tasks x 3 arms x 1 rep (`PILOT_TASKS=a,b,c` to change). |
| `scripts/experiment.sh analyse` | Summarises `experiment/runs/results.csv`. `ANALYSE_METRIC=tokens` or `fresh` ranks arms by tokens instead of `total_cost_usd` (no API key needed; `fresh` leaves out cache reads). Default is `cost`. |
| `scripts/down.sh [--wipe]` | Stops the containers. `--wipe` also deletes the database and model volumes. |

`run-all.sh` never runs the experiment, because that uses real Claude Code runs and costs money.

**Checked 26/11/2026 (cloud sandbox, Claude Code 2.1.332):** the `claude -p` flags used by `auto-update.sh` and `experiment/run.py` (`--output-format json`, `--permission-mode`, `--allowedTools`, `--add-dir`, `--max-turns`) are accepted and the JSON carries `usage` and `total_cost_usd`. `--max-turns` is accepted but missing from `claude --help`.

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
claude mcp add snippets -- uv run --directory /abs/path/to/bc-guides-factory/capabilities/rag python -m rag.mcp_server
```

Settings are environment variables (see `rag/config.py`): `RAG_DATABASE_URL`,
`OLLAMA_URL`, `RAG_EMBED_MODEL`, `RAG_MAX_CHUNK_TOKENS` (1200), `RAG_RESULT_TOKEN_BUDGET`
(3000 tokens per tool call), `RAG_MCP_LOG` (JSONL log of tool calls, used by the experiment),
`RAG_MIN_TEXT_TERMS` (3) and `RAG_MIN_VECTOR_SIM` (0.65), explained next.

### Relevance floor ("No matching snippets")

A result is returned only if it matched at least `RAG_MIN_TEXT_TERMS` distinct query terms
in the text index, **or** its cosine similarity to the query is at least `RAG_MIN_VECTOR_SIM`.
RRF scores cannot do this job: they depend on rank alone, so the best vector-only result
always scores 1/61 (about 0.0164) whether or not it is relevant. That is why the fillers in
the 23/11/2026 test (an off-topic query with a Rust filter, text rank None, top score near
0.016) could not be removed with a score cutoff.

- **Tested** (text side, no embeddings needed): `kubernetes operator in go` with `--lang rust`
  now returns "No matching snippets". Before the change, text-only mode already returned
  nothing for it and hybrid returned 5 vector-only fillers. A single generic word such as
  "module" or "list" used to be enough to match, so the term count was added; on the 8
  off-topic queries in `eval/offtopic_queries.jsonl` the text side returns nothing for 5, and
  the default of 2 let 3 of the 8 through. On BC's machine with real embeddings (23/11/2026),
  `RAG_MIN_TEXT_TERMS=3` returned nothing for all 8 and Claude's 60 queries scored hit@1 0.900,
  hit@3 1.000, MRR@10 0.950 (hybrid with the 2-term default: 0.883 / 1.000 / 0.942), so 3 is the
  default. In the cloud sandbox with the hash embedder, 3 lost one on-topic hit@3 (0.983);
  that did not reproduce with real embeddings. A query with fewer than 3 terms needs all of them.
- **Vector floor (0.65):** set from one real run on 23/11/2026 with `nomic-embed-text`. The
  first guess, 0.55, let fillers through: for "kubernetes operator in go" with the Rust filter
  they scored 0.59, 0.57 and 0.55. `eval.calibrate_threshold` then showed the 8 off-topic
  queries peak at 0.626, while on-topic similarities run from 0.575 (min) to a median of 0.712,
  so the ranges overlap. 0.65 sits just above the off-topic peak. It costs little because a hit
  that matches 2+ query terms is kept regardless of the floor; only a hit found by meaning alone
  (similarity between 0.575 and 0.65) is lost. The script now reports how many on-topic queries
  depend on the vector floor. Only 8 off-topic samples (written by Claude, not you), so re-run it
  after adding your own queries.

### Adding entries

Copy any file in `library/` and edit the header (`id`, `kind`, `framework`, `title`,
`when_to_use`, `deps`). Write `when_to_use` the way you would ask for it; it is weighted
highest in both retrievers. Add a test, run the verify script, then `rag.ingest`
(unchanged files are skipped; `--prune` removes deleted ones). The spec target is 100 to
200 entries from your own code.

### Seeding the library (what was done, and what is still a plan)

**What actually happened (22 to 23/11/2026):**
1. **First seed, generic.** Claude wrote 24 entries for common stacks (axum, tokio, sqlx,
   TanStack, react-hook-form/zod) from general knowledge, not from BC's code. Each has its own
   tests and passed (23 of 24; one has none).
2. **Poor fit, found by testing.** On Gramcast (a `worker`/D1 Rust app with a dependency-free
   `domain` crate, and a React app with no TanStack/zod/hook-form) most of those entries did not
   apply. Retrieval scored well on queries written from the library itself (hit@1 about 0.88),
   which says nothing about fit.
3. **Second seed, from the real repo.** Claude read the Gramcast code (crates, web app) and its
   git history (Gramcast's merged PRs #10 to #13, seen as merge commits), picked patterns that recur (ports and fakes,
   use cases tested with `pollster`, DTO to domain mapping, D1 error handling, fetch client,
   list screens and their tests), and wrote 8 simplified, self-contained entries with passing
   tests (PR #9). These were found with real embeddings at hit@1 and hit@3 1.000, but the same
   author wrote entries and queries, so treat that as "findable", not "useful".
4. **First real signal.** The first real Claude Code session in Gramcast (log via `RAG_MCP_LOG`)
   used the new Rust entries and fetched them, and exposed a bug (`lang: "react"`, fixed in #10).

**What was not done:** PR conversations and review comments were *not* read (only code and git
history; reading them needs GitHub access beyond read-only clone). So "code in a repo plus PRs
and comments" describes the intended method, not what produced the current entries.

**Recommended method (a hypothesis, not yet shown to save tokens):**
- Seed from the repo you actually work in, not from general knowledge. Look for patterns that
  recur three or more times, and for dependencies you do **not** use, so entries match your stack.
- Mine merged PRs and review comments for corrections ("use X, not Y", "this needs a test for Z").
  A repeated reviewer correction is the best candidate for an entry or convention, because it is
  exactly what an agent got wrong before. Do this with `gh pr list --state merged` and
  `gh api repos/OWNER/REPO/pulls/N/comments`, and record the PR number in the entry's `source`.
- Keep entries small and self-contained, written so the example compiles and passes its own tests
  before ingest (`verify/`), with a `when_to_use` phrased the way an agent would ask.
- Test with real agent queries from `RAG_MCP_LOG`, not queries written by the entry's author.
- Re-seed as the repo changes. Retire entries whose pattern was removed.

**Why this matters, and the caveat.** The first test showed the library is only as useful as its
overlap with your code: 7 of the 10 generic Rust entries clearly did not apply to Gramcast (axum, tokio x2, sqlx, thiserror/anyhow, clap, config-from-env), and the React entries built on TanStack, hook-form/zod and dialogs did not either. Whether
the repo-derived seed actually cuts token use or rework is **not measured yet**; that needs the
3-arm experiment (`scripts/experiment.sh`) with real tasks.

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

- **Hybrid did not beat text-only in the 23/11/2026 test** (60 queries, real embeddings):
  tied overall (hit@1 0.883 for both), better on Rust (0.970 vs 0.939) and worse on React
  (0.778 vs 0.815), as reported by the tester (metric not stated for the per-language
  figures). Do not read this as hybrid being
  better. The queries were written by Claude after the library, so they share its wording
  and favour keyword matching. Settle it with your own queries (next point) before tuning.
- **Your own queries:** copy `eval/own_queries.example.jsonl` to `eval/own_queries.jsonl`
  and write 20+ requests the way you would type them to Claude Code, each with the entry id
  it should return. They load automatically and are reported separately (`by_source`) from
  Claude's 60. The example file contains placeholders only; none of its text is yours.
- **Library entries assume a stack.** Gramcast (checked 23/11/2026 against its `Cargo.toml` files,
  `web/package.json` and source) uses the `worker` crate with D1, a dependency-free `domain` crate
  with hand-written error enums, and ports with hand-written fakes. Its web app has no TanStack,
  react-hook-form or zod. So the axum, tokio, sqlx, thiserror/anyhow, clap and config-from-env
  entries, and the TanStack, hook-form/zod and dialog entries, do not apply to it. Eight entries
  derived from Gramcast's patterns were added (async port + use case with fakes, no-dependency
  error enum, worker DTO to domain mapping, D1 unique-violation classifier, fetch API client,
  list screen, and tests for them). They were written by Claude from Gramcast's code, simplified
  into self-contained snippets, and each has passing tests (the D1 entry tests only its pure
  classifier; the `worker` adapter code is shown in a comment and is not compiled). Pass
  `framework` to `search_snippets` or `--framework` to the CLI to narrow results.
  `eval/gramcast_queries.jsonl` has 15 matching queries (`by_source: gramcast`). The same author
  wrote the queries and entries, so those numbers only show the entries are findable, not that
  real agent queries will find them. Collect real ones with `RAG_MCP_LOG`.
- **`lang` values:** React/TypeScript entries are tagged `ts`. Claude Code sent `lang: "react"` in 7 queries in the first real Gramcast session (log of 23/11/2026), which matched nothing, so every React query came back empty. `react`, `tsx`, `typescript`, `js` and `rs` are now accepted as aliases, and an unknown `lang` or `kind` returns a message naming the valid values instead of an empty result.
- **`get_snippet` repeats:** in the first real Gramcast log, `get_snippet` was about 75% of the estimated retrieved tokens (about 13,000 of 17,400, chars/3.5), with the same three entries fetched three times. Note that `search_snippets` returns only the best chunk of an entry, so for a multi-chunk entry `get_snippet` can add new content; the repeats are the waste. The server now remembers what it already returned in this process, returns only unseen chunks, and says so when nothing is new (`refetch=true` overrides, e.g. after context was cleared). If the repeats came from separate sessions or subagents, each has its own server process and this does not help.
- Title truncation (YAML read ` #` as a comment, cutting `#[cfg(test)]` titles) was also fixed
  on main by auto-quoting header values; this branch adds no extra guard. Fixing it changed
  one text-only ranking (an axum router test query now ranks the sqlx entry first because
  its full `when_to_use` is now indexed). With the term floor above, text-only on Claude's 60
  queries is back to hit@1 0.883, hit@3 1.000, MRR@10 0.942 (same as the tested run).
  Checked with Postgres 16 + pgvector 0.6 and the hash embedder; the text-only figures do
  not use embeddings.

- The MCP tool still defaults to `k=2` and caps at 3 (`RAG_MCP_DEFAULT_K`, `RAG_MCP_MAX_K`),
  on top of the relevance floor above.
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
