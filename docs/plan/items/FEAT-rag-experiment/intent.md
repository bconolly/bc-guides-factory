# Intent: finish and run the rag experiment (FEAT-rag-experiment)

Status: draft, waiting for the owner's approval.

What I intend to do is find out whether the snippet library makes Claude Code cheaper without making it worse, because the library has been kept up to date since 23/11/2026 and its benefit has never been measured.

On 29/12/2026 the owner tapped "Finish and run it" for the experiment and "BladeTrack" as the source of its tasks.

- **User:** the owner, who decides whether to keep the `rag` capability.
- **Must have:** tasks taken from finished work, hidden tests, the decision rule fixed before any run, and the owner's yes to the task list and to each number of paid runs.
- **Out of scope:** changing the library, its search or the decision rule; tuning anything after seeing results.
- **Platform:** Python and Bash scripts in `capabilities/rag/experiment/`.
- **Success:** a recorded GO or NO-GO, or an early stop with the reason.

## What was found, 29/12/2026

Read in both repositories, except where a check is named. No paid run was made.

1. **BladeTrack's app does not suit the React half.** It has more than 12 finished app tasks, but it is React Native (Expo) tested with Jest. The library's React entries are for web pages: most use shadcn, TanStack, zod, Tailwind or browser elements, and the app has none of the first three. Only two entries would carry over as they are: the typed API client and the debounce hook.
2. **BladeTrack's Rust work suits the Rust half.** It uses axum, sqlx, tokio and ports with fakes, and the library has entries for each. The 12 proposed tasks are in `ux.md`.
3. **The runner would give a wrong answer today:**
   - The library arm allows tools under the plugin's name (`mcp__plugin_armature-rag_snippets__...`), but the runner starts the server directly as `snippets`, whose tools are named `mcp__snippets__...`. The library calls would not be allowed.
   - Each run gets a full clone, so the finished answer is in the git history the agent can read.
   - BladeTrack's own Armature hooks are in the checkout. They can refuse edits or ask for reviews, which has nothing to do with the library.
   - There is no spending limit per run, and a run that times out stops the whole script without being recorded.

## Open questions for the owner

1. Which tasks: Rust only (recommended), Rust and the app, or Rust and a web React project. This plan is written for Rust only.
2. Where the runs happen. Recommended: a cloud session, see `architecture.md`.
