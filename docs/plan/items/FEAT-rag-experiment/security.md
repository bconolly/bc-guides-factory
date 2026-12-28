# Security plan: finish and run the rag experiment (FEAT-rag-experiment)

Status: draft, waiting for the owner's approval. No sign-in, role or new dependency is added.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Runner to paid Claude runs | Denial of service: spending more than approved | Budget and turn cap on every run, the runner refuses without a run count that matches the plan, and the owner approves each stage. The budget cap can overshoot (`docs/evals.md`, 30/11/2026) | T1: AC-3; T6, T8 | open (planned) |
| Agent to the computer it runs on | Elevation of privilege: unwatched code reads or changes other files | Runs in a throwaway cloud container. On the Mac, only inside a sandbox | T6: owner's choice of place | open (planned) |
| Finished work to the agent | Information disclosure: the answer or hidden tests are readable during a run | One-commit checkout with no history or remote, and hidden tests copied in only after the run ends. The task folder must be outside the agent's reach | T1: AC-2 | open (planned) |
| Agent to the grade | Tampering: the agent changes a test or manifest to pass | Hidden tests and `Cargo.toml` files are written over the result before grading | T2: AC-4 | open (planned) |
| Results to the public repository | Information disclosure: raw run output holds local paths or secrets | Only `results.csv` and the summary are committed. Raw output stays ignored by git, as all of `runs/` is today | T7, T8: AC-7 | open (planned) |

The agent could still find the finished code on GitHub, because BladeTrack is public. The prompts do not name the project, and web tools are turned off in every arm.
