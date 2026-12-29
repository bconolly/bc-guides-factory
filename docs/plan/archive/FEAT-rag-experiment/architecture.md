# Architecture: finish and run the rag experiment (FEAT-rag-experiment)

No new component or dependency. The three arms and the decision rule stay as they are: A has no snippets, B has the library's search tool, C has 10 entries pasted into `CLAUDE.md`. GO needs B at least 20% cheaper per passing task than A, a pass rate no lower than A's, and better than C.

## Runner

- **Tool names.** The library arm allows `mcp__snippets__search_snippets` and `mcp__snippets__get_snippet`.
- **Clean start.** The checkout is made from `git archive` of the starting commit as a new repository with one commit, as `capabilities/benchmark/replay.sh` does. `.claude/` and `docs/plan/` are left out. `CLAUDE.md` stays, the same in every arm.
- **Dependencies.** The starting tree also gets the finished commit's `Cargo.toml` and `Cargo.lock` files, and an empty crate where the task adds one, so no run chooses packages.
- **Limits.** Every run has `--max-budget-usd` and the 40 turn cap. A run that hits a limit or times out is recorded as a fail with what it cost.
- **Same settings.** `--setting-sources project` keeps the owner's own plugins and settings out of all arms. One model for all runs: Sonnet, which the `techmarine` uses; the exact id is recorded.
- **Early warning.** `analyse.py` says how many library arm runs never called the library, and how many tasks were left out of the comparison because an arm never passed them.

## Tasks

- **Hidden tests** come from the finished commit. Most sit inside the source file, so they are moved to a file under `tests/`, and the prompt states the public names they need.
- **Qualify.** `run.py --qualify` runs each task's hidden tests with no Claude run. They must fail at the start and pass with the finished code. Only then can a task be `ready`.
- **Library check.** Each prompt is searched in the library, free, and the entries returned are recorded beside the expected one.
- **Arm C** gets 10 Rust entries, chosen from the task list and frozen before the pilot.

## Stages

1. Fix the runner and write the tasks. No paid run.
2. The owner approves the task list, the place and the pilot.
3. Pilot: 3 tasks, 3 arms, once each: 9 runs.
4. Stop and report if the library arm never calls the library, or if a task fails in every arm. Otherwise give the real cost per run and ask for the full set.
5. Full set: 12 tasks, 3 arms, 3 times each: 108 runs. The 9 pilot runs count if nothing has changed since, leaving 99. Two times each (72 runs) is the cheaper choice, with a less certain answer.

## Where it runs

Recommended: a cloud session. The runs let an agent execute code without a person watching, and a cloud container is thrown away afterwards.

| | Cloud session | The owner's Mac |
|---|---|---|
| Library stack | To be installed | Worked there on 26/11/2026 |
| Risk to other files | None of the owner's files are there | Needs a sandbox, which must still reach two local databases |
| Checked 29/12/2026 | Postgres 16 is installed, pgvector is available as a package, and the Ollama download and model addresses answer | Nothing |
| Not known | Whether `claude -p` can sign in there, and how its use is charged | Whether the sandbox allows the local databases |

If `claude -p` cannot sign in from the cloud, the Mac is the fallback. Results are committed after each batch, because a cloud container is not kept.

Left out, not needed yet: React tasks, running tasks in parallel, a report page.
