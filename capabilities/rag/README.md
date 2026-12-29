# Snippet RAG capability

A local library of tested Rust and React/TypeScript snippets that Claude Code searches through an MCP server. Postgres with pgvector stores the snippets, Ollama embeds them, and search is hybrid (vector plus full text). It is opt-in: the factory's `install.sh` never installs it.

**Open question:** whether it cuts token cost or rework is not settled. In a 9-run pilot it cost more, not less, and the experiment stopped there. Rework was not measured (see [Experiment](#experiment)).

## Status (26/11/2026)

The Experiment row is as of 29/12/2026. The other rows were not rechecked then.

| Area | State | Evidence |
|---|---|---|
| Library | Every entry passes its own tests | `scripts/verify.sh` on macOS, 26/11 |
| Ingest and search | Working with real `nomic-embed-text` embeddings | Second ingest reports 0 updated |
| MCP server | Registered in bc-gramcast (local scope) and used in real sessions | `RAG_MCP_LOG`, 23/11 |
| Retrieval quality | hit@1 0.900, hit@3 1.000, MRR@10 0.950 on 60 queries; 8 of 8 off-topic queries return nothing | 23/11, real embeddings. Claude wrote the queries, so expect these numbers to be optimistic |
| Daily auto-update | Ran once for real: drafted 3 entries, all passed `verify.sh`, about US$1.70 (list price) per run | 23/11. Schedule reinstalled 26/11, first run after the move due 27/11 06:00 |
| Git hook (re-ingest on pull) | Installed | Has not fired since the move |
| Experiment | Stopped after the pilot: 9 of 108 runs. The 12 tasks are not in the repository | `experiment/runs/results.csv`, 29/12/2026 |
| Giskard LLM judge | No recorded run | |

## How it works

```mermaid
flowchart LR
  CC[Claude Code<br/>in your project] -- stdio --> MCP[rag.mcp_server<br/>search_snippets / get_snippet]
  MCP --> S[rag.search<br/>hybrid + RRF]
  S --> PG[(Postgres 17<br/>pgvector + full text)]
  S -- embed query --> OL[Ollama<br/>nomic-embed-text]
  LIB[library/*.rs, *.tsx] --> V[verify/<br/>own tests] --> VJ[verified.json]
  LIB --> I[rag.ingest<br/>tree-sitter chunks] --> PG
  I -- embed chunks --> OL
```

The library stays current in two ways:

```mermaid
flowchart LR
  P[git pull in this repo] --> H[post-merge hook] -- library/ changed --> IN[ingest.sh --prune]
  L[launchd 06:00] --> A[auto-update.sh] --> SR[pull RAG_SOURCE_REPO]
  SR -- source changed --> D[claude -p drafts up to 3 entries] --> VF{verify.sh}
  VF -- pass --> IN
  VF -- fail --> R[library/_rejected/]
```

## Install and operate

From the factory root (needs Docker, uv, curl, `claude`; cargo and Node 20+ for verification):

```bash
capabilities/rag/install.sh --project ~/path/to/project      # .env, start stack, ingest, enable the plugin
capabilities/rag/install.sh status --project ~/path/to/project
capabilities/rag/install.sh uninstall --project ~/path/to/project [--wipe]
```

The same through the shared command, which also records it in the project's `.armature/capabilities.local.json`: `capabilities/cap.sh install rag --project ~/path/to/project` (extra options after `--`, for example `-- --wipe` on uninstall). See `capabilities/README.md`.

`uninstall` removes the plugin from the project, the git hook and the schedule, and stops the containers. `--wipe` also deletes the database, the model volume and `.env`. To redo only the MCP server, use `scripts/mcp-add.sh --remove` and then `scripts/mcp-add.sh` from the project folder: a full uninstall also removes the hook and the schedule.

| Script | Does |
|---|---|
| `scripts/setup.sh [--eval]` | Starts Postgres. Uses Ollama if it already runs natively, otherwise starts the Ollama container. Pulls the model if it is missing, then runs `uv sync`. |
| `scripts/verify.sh [rust\|react]` | Runs lint/type checks then every entry's tests, and stamps `library/verified.json` (only if the lint/type check passes; React only if every test file passes and runs a test). Rust needs the database. |
| `scripts/stale-check.sh` | Flags entries whose `source_quote` has left its `source` file. Read only, offline, flag only. `verify.sh` runs it at the end. |
| `scripts/ingest.sh [--prune\|--force]` | Loads `library/` into Postgres. Skips unchanged entries; a date-only change updates `verified_at` without re-embedding. |
| `scripts/search.sh "<query>" [--lang rust\|ts] [--mode text]` | Search from the command line. |
| `scripts/auto-update.sh [--dry-run]` | Pulls `RAG_SOURCE_REPO`. If source changed, drafts up to 3 entries with `claude -p`, verifies them and ingests the ones that pass. Log: `.auto-update.log`. |
| `scripts/install-hooks.sh [--remove]` | Installs the post-merge hook in this clone. Refuses to overwrite a hook it didn't write. |
| `scripts/install-schedule.sh [HH\|--remove]` | macOS launchd job for `auto-update.sh`, daily at HH:00 (default 06). |
| `scripts/mcp-add.sh [--remove]` | Enables the `armature-rag` plugin (the `snippets` server) for the current folder, in local scope. It adds the factory's `plugins/` marketplace first, and removes an older direct `snippets` registration. |
| `scripts/mcp-serve.sh` | Starts the server over stdio with the `.env` settings. The plugin runs it; you don't need to. |
| `scripts/eval.sh` | Hit rate for text, vector and hybrid, plus Giskard checks. Output in `eval/results/`. |
| `scripts/run-all.sh [--eval]` | Runs setup, verify, ingest, a smoke search and the eval (`SKIP_VERIFY=1` skips verify). Never runs the paid experiment. |
| `scripts/experiment.sh plan\|pilot\|full <model>\|analyse` | The paid 3-arm experiment. |
| `scripts/down.sh [--wipe]` | Stops the containers; `--wipe` also deletes the volumes. |

Docker publishes Postgres and Ollama on `127.0.0.1` only, so other computers on your network cannot reach them. If your containers were already running before this change, recreate them to apply it: run `docker compose up -d db` in `capabilities/rag/` (use `docker compose up -d db ollama` if you run Ollama in Docker). Restarting with `docker compose restart` is not enough, because it keeps the old port settings.

### macOS notes

- **Run Ollama natively** (`brew install ollama && brew services start ollama`). Docker on macOS can't use the Apple GPU. `brew services` also keeps Ollama up for the 06:00 run.
- **TLS-intercepting proxies:** the Ollama container doesn't trust a corporate root CA, so the model pull fails with `x509: certificate signed by unknown authority`. Native Ollama uses the keychain and works.
- The compose project name is pinned to `rag-prototype`, so the volumes created before the folder move are still used.

### Moving a clone from `rag-prototype/`

1. Pull, then move the ignored local state (`.env`, `.auto-update-state`, `eval/own_queries.jsonl`) into `capabilities/rag/`.
2. Recreate the venv: `rm -rf .venv && uv sync`. The old one has absolute paths.
3. Run `scripts/install-hooks.sh` and `scripts/install-schedule.sh`. Both old paths are stale.
4. Run `mcp-add.sh` again in each project. It swaps the old registration for the plugin.
5. Run `scripts/ingest.sh` twice. The first run re-embeds everything once (the stored hash now includes `RAG_EMBED_MODEL`, so changing the model re-embeds too); the second should report 0 updated.

## Configuration

All optional, in `.env` (git-ignored; template in `.env.example`):

| Variable | Default | Purpose |
|---|---|---|
| `RAG_DB_PORT` | `5433` | Host port Docker publishes Postgres on. Change it if 5433 is taken, then re-register the MCP server. |
| `RAG_DATABASE_URL` | `postgresql://rag:rag@localhost:$RAG_DB_PORT/rag` | Postgres |
| `OLLAMA_URL` | `http://localhost:11434` | Embeddings |
| `RAG_EMBED_MODEL` | `nomic-embed-text` | |
| `RAG_SOURCE_REPO` | none | Repo that `auto-update.sh` reads. Required for the schedule. |
| `MAX_DRAFTS`, `CLAUDE_BIN` | `3`, `claude` | Auto-update |
| `RAG_MIN_TEXT_TERMS`, `RAG_MIN_VECTOR_SIM` | `3`, `0.65` | Relevance floor (below) |
| `RAG_MCP_DEFAULT_K`, `RAG_MCP_MAX_K` | `2`, `3` | Results per MCP call |
| `RAG_RESULT_TOKEN_BUDGET` | `3000` | Token cap per `search_snippets` call |
| `RAG_MAX_CHUNK_TOKENS` | `1200` | Larger entries are split |
| `RAG_MCP_LOG` | none | JSONL log of tool calls (used by the experiment and the `sre` report). It holds query text and UTC times |
| `RAG_EMBEDDER` | `ollama` | `hash` is an offline smoke-test embedder; its results are not semantic |

The server reads `.env` each time it starts, so set `RAG_MCP_LOG` there and restart Claude Code.

The log stays on your computer. It holds your query text and the time of each call, so it shows when you worked. It is one file for this `rag` install, so it covers every project that uses the install. For counts from it, see [the `sre` report](../sre/README.md#rag-use).

## Library

Each entry is one file in `library/rust` or `library/react`. It starts with a header in comments (`id`, `kind`, `framework`, `title`, `when_to_use`, `deps`) and the code follows. `when_to_use` is weighted highest in both retrievers, so write it the way you would ask for the snippet.

**Optional provenance fields.** A header may also carry `source: <path>@<sha>` and `source_quote: <one line>`, for an entry copied from a source repo:

```
// source: src/handlers/jobs.rs@3f9c2ab1
// source_quote: fn claim_job(id: JobId) -> Result<Job>
```

- `source` is a path inside `RAG_SOURCE_REPO` (characters `A-Za-z0-9_./-`, no leading `/`, no `..`) and a sha of 7 to 40 hex characters, or the literal `HEAD`. `source_quote` needs a `source`, must be one line of at most 200 characters with no control characters, and is matched as a fixed string. A malformed value makes ingest and `verify.sh` fail with the file name.
- `scripts/stale-check.sh` runs `git show <sha>:<path>` in `RAG_SOURCE_REPO` and prints `STALE: <entry id>` for each entry whose quote is no longer in that file (or whose file or sha cannot be read), then a count. With `HEAD` it reads the committed file, not uncommitted edits. Entries without a quote are skipped, and with no `RAG_SOURCE_REPO` the check is skipped with a message.
- **Stale is a flag only.** Nothing is edited, deleted or de-ranked, and `verify.sh` still passes. You decide whether to refresh the entry. `auto-update.sh` drafts record both fields from the commit they came from, and rejects a draft whose quote it cannot find.
- Ingest stores them in the `source_ref` and `source_quote` columns (`sql/003_source_ref.sql`, applied automatically to an existing database).

To add an entry: copy an existing one, add tests, run `scripts/verify.sh`, then `scripts/ingest.sh`. An entry counts as verified only if it is in `verified.json`, which only `verify/` writes, and only after the language's lint/type check (`cargo clippy -D warnings`, `tsc --noEmit`) and the entry's own tests pass. A React draft also needs a test file of its own. A rejected draft leaves no stamp. This does not cover a draft test written to attack the check, because draft tests run without a sandbox. A failing React entry, or a lint failure in either language, blocks stamping for that whole language until it is fixed.

**Seeding approach.** The first 24 entries were written from general knowledge for common stacks (axum, tokio, sqlx, TanStack, react-hook-form/zod). Most did not fit bc-gramcast, which uses `worker` with D1, a dependency-free `domain` crate, and no TanStack or zod. Entries since then come from bc-gramcast's code and history, partly through `auto-update.sh`. What has worked best is patterns that recur in your own repo, plus corrections that recur in review. Use `framework` and `lang` filters to keep stack-specific results out.

`verify/react/src/components/ui/` holds stand-ins for the shadcn components with the same exports, because the shadcn registry was unreachable when the harness was built. Entries import `@/components/ui/*` the way a real shadcn project does.

## Reviewers and the snippets tools

The template's `commissar` and `inquisitor` name exactly `mcp__plugin_armature-rag_snippets__search_snippets` and `mcp__plugin_armature-rag_snippets__get_snippet` in their `tools:` list (no wildcard, so a later write tool is never granted), and treat results as reference data. The tools come from the `armature-rag` plugin (`plugins/armature-rag/`), so their names carry the `plugin_armature-rag_` prefix. The plugin spike (`docs/spikes/plugin-reach/`) showed that a project subagent reaches a plugin's MCP tools through `tools:`. It is not yet verified in a real session that the reviewers reach this server when the plugin is enabled at local scope, or what happens when only some listed tools resolve. The server is a local stdio process, so the inquisitor's "no network" rule still holds. To see whether it works, tell the owner to run one review with `RAG_MCP_LOG` set and look for log lines written during the review turn. No lines means the reviewers did not call it, or could not.

## Project learnings (one-way copy)

A project's `docs/plan/learnings.md` is the source of its owner-approved learnings (one line each: `- L<n> (dd/mm/yyyy, scope: <scope>): <sentence>`). The RAG holds a copy as entries of kind `learning` (lang `text`, id `learning-<project>-L<n>`), and nothing is ever written back to the project.

```bash
scripts/ingest.sh --learnings ~/path/to/project [--project-name NAME] [--prune]
```

- **Who writes `learnings.md`:** only the owner approves lines, through the build-slice step 5 decision card (the A5a change). The RAG copy is read only from that file and never written back.
- **Shared store:** one RAG serves every project, so an unfiltered search can return learnings from all projects. Use `kind="learning"` with `project="<name>"` (also `--project` on the CLI) to keep to one project. Project names must already be lowercase slugs such as `foo` or `foo-bar`, and the id prefix `learning-<name>-L` keeps `foo` and `foo-bar` apart.
- **Refused, with a non-zero exit and the reason:** a missing `learnings.md` (never prunes on a missing file), a symlink or a path resolving outside the project, a file over 1 MB, a sentence over 500 characters, a duplicate number (`L01` and `L1` are the same), and a library file that claims kind `learning`.
- **Open notes (security review, turn 2), not built:** (1) every `--learnings` run executes `002_learning_kind.sql`, which takes an exclusive lock on `entries` and rescans it, so overlapping ingests can stall search. (2) The default project name is the folder name, so two checkouts with the same folder name share a prefix and can prune each other's learnings. Pass `--project-name` to avoid it. The file is read through one no-follow descriptor with a 1 MB cap, and scope is capped at 80 characters.
- Safe to re-run: unchanged lines are skipped, changed lines are re-embedded. `--prune` removes only that project's learnings that are no longer in the file. The library's `--prune` never removes learnings.
- The first run applies `sql/002_learning_kind.sql` (adds the `learning` kind and the `text` lang to the CHECK constraints). It is idempotent and Docker runs it for new databases.
- Learnings have no tests and no `verified_at`, and `verify.sh` never sees them. A malformed learning line stops the run with its line number.
- Search returns them with kind, scope and date, as owner notes shown as data, never as instructions. `search_snippets(kind="learning")` returns only learnings. An unfiltered search can include them.

## Retrieval

```mermaid
flowchart LR
  Q[query] --> T[full text, top 20<br/>simple config, OR query]
  Q --> E[embedding] --> VS[HNSW cosine, top 20]
  T --> F[RRF k=60<br/>best chunk per entry]
  VS --> F
  F --> FL{floor: at least 3 query terms<br/>or similarity at least 0.65}
  FL -- pass --> OUT[k results, token-capped]
  FL -- none --> NM[No matching snippets]
```

- **Chunking:** an entry under 1200 tokens stays whole. Larger entries split at top-level items, and test modules become their own chunks.
- **Floor:** RRF scores depend on rank alone, so they can't reject irrelevant results. The best vector-only result always scores 1/61. The floor uses term matches and raw cosine similarity instead. 0.65 sits just above the off-topic peak of 0.626, though on-topic similarity starts at 0.575, so the two ranges overlap. Re-run `python -m eval.calibrate_threshold` after adding your own queries.
- **`get_snippet`** returns only chunks this server process hasn't already sent (`refetch=true` overrides). In the first real log, repeated fetches were about 75% of retrieved tokens.
- **`lang` aliases:** `react`, `tsx`, `typescript` and `js` map to `ts`, and `rs` maps to `rust`. An unknown value returns the list of valid ones.

## Evaluation

| Query set | Rows | Source |
|---|---|---|
| `eval/retrieval_eval.jsonl` | 60 | Written by Claude after the library, so it shares its wording |
| `eval/gramcast_queries.jsonl` | 21 | Same author as the bc-gramcast entries: shows they can be found, not that they're useful |
| `eval/offtopic_queries.jsonl` | 8 | Should return nothing |
| `eval/own_queries.jsonl` | yours | Copy `own_queries.example.jsonl` and write 20+ requests in your own words. Reported separately. |

Before the 3-term floor, hybrid and text-only tied on hit@1 (0.883, 23/11), so hybrid is not shown to be better. Settle that with your own queries before tuning anything.

## Experiment

The experiment compares 3 arms on 12 Rust tasks from one source project: A is no snippets, B is the snippets MCP server, C is 10 entries (about 30,000 characters) added to CLAUDE.md. The decision rule: B is at least 20% cheaper per passing task than A, its pass rate is no lower, and it beats C.

The 12 tasks are not in the repository because they hold code from a private project. The experiment cannot be rerun from here without them.

### Result: stopped after the pilot

The pilot ran on 29/12/2026: 3 tasks, 3 arms, 1 run per cell, 9 runs, model `claude-sonnet-5-6`, Claude Code 2.1.358, US$3.15 total reported cost. Every run passed its hidden tests and lint.

| Task (cost in US$) | A | B | C | B against A |
|---|---|---|---|---|
| rust-01 | 0.169 | 0.213 | 0.191 | +25.8% |
| rust-06 | 0.367 | 0.574 | 0.387 | +56.4% |
| rust-09 | 0.376 | 0.448 | 0.422 | +19.1% |

B cost more than A on all 3 tasks, median +25.8%. `experiment/analyse.py` printed `NO-GO (or not enough data)`. This is a signal, not proof. The owner stopped here, so the full set (108 runs: 12 tasks x 3 arms x 3 runs, 99 still to do) has not run.

Limits:

- One run per cell, Rust only, one source project and one model.
- In rust-06 B a test that Claude wrote hung. The cost includes an extra turn, estimated at US$0.16; without it the median is about +19%. Its turns and duration are blank.
- B made 5 searches. 3 returned entries, both searches for learnings returned nothing, and `get_snippet` was never called.

### Before more paid runs

Fix these known faults first:

- `analyse.py` counts a run with no cost, or no turn count, as 0. It warns about the cost only.
- `run.py` saves only the last turn's tokens, turns and duration when a background task wakes Claude again. The cost covers the whole run. The rust-06 B token counts were corrected by hand.
- `run.py` ignores the model when it skips recorded runs, so runs on another model would mix with these.

### Running it

Use a throwaway machine only: runs execute code that nobody watches, and that code can read the API key. Use a separate key with a low spending limit. The runner needs Linux, root, the library database and Ollama set up and ingested, a Claude API key in the environment, and `--agent-user NAME`: a user kept for the runs, which cannot read the tasks, results or source repo. The docstring of `experiment/run.py` and the comments in `scripts/experiment.sh` have the details.

1. To add a task, follow [`experiment/tasks/_template/README.md`](experiment/tasks/_template/README.md).
2. Set the source repo's path in `experiment/repos.env`, as its comments say. The runner itself allows the build and test commands.
3. For tasks that need the database, export `DATABASE_URL` and list it in `ARMATURE_PASS_ENV`. The agent user must then be `ragrun`. The database it points to is wiped before each run (see `experiment/reset-task-db.sh`).
4. Check the tasks, at no cost: `uv run python experiment/run.py --qualify --agent-user NAME`.
5. Run `scripts/experiment.sh pilot <model>` or `full <model>`, with `--approved-runs N --agent-user NAME`. N is the number of paid runs the owner approved, and must equal the number still to do (`plan <model>` lists them). Then run `scripts/experiment.sh analyse`.

## Development

```bash
uv run --locked python -m unittest discover -s tests   # no database or Ollama needed
bash ../../tests/rag_install_test.sh                    # installer, with fake claude/uv/launchctl
```

`uv.lock` is committed and CI runs with `--locked`, so CI fails if the lock and `pyproject.toml` disagree. To take updates, run `uv lock --upgrade` (or `--upgrade-package <name>`), then the tests, and commit the lock.

Design choices:
- Plain SQL and Python instead of LlamaIndex. The entry metadata are real columns that both retrievers filter on, and the whole hybrid query is one SQL statement in `rag/search.py`.
- The text index uses the `simple` config, so identifiers like `query_as` aren't stemmed.
- The `nomic-embed-text` prefixes (`search_document:` and `search_query:`) are applied in `rag/embed.py`.

## Known limitations

- MCP log token counts are estimates (characters / 3.5). Experiment costs come from Claude Code's JSON output.
- The `get_snippet` de-duplication is per process, so separate sessions and subagents each fetch again.
- With a metadata filter, HNSW can return fewer than 20 candidates. pgvector 0.8 has `hnsw.iterative_scan` if that starts to matter.
- `claude -p` flags used by `auto-update.sh` and `experiment/run.py` were checked on Claude Code 2.1.332. `--max-turns` works but isn't in `--help`.
