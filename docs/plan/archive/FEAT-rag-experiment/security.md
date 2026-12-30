# Security plan: finish and run the rag experiment (FEAT-rag-experiment)

Status: plan approved 29/12/2026. Rows brought up to date on 29/12/2026, after the pilot. The full set was not run. No sign-in, role or new dependency is added.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Runner to paid Claude runs | Denial of service: spending more than approved | Budget and turn cap on every run, and the runner refuses without a run count that matches the runs to do. The owner approves each stage. The budget cap can overshoot (`docs/evals.md`, 30/11/2026) | T1: `CapsTest`, `ApprovalTest`. T6: 9 runs approved; 9 made, US$3.15 | mitigated (T1) |
| Agent to the computer it runs on | Elevation of privilege: unwatched code reads or changes other files | Runs as a separate user that is refused if it is root, can use `sudo` without a password or can read the answers, on a throwaway machine | T1: `AgentUserTest`, `RefusalTest`, `SharedTempTest`, mostly with a stand-in for the user switch; `UserSwitchTest`. T6: cloud container chosen | mitigated (T1) |
| Finished work to the agent | Information disclosure: the answer or hidden tests are readable during a run | One-commit copy with no history or remote, hidden tests copied in only after the run, and the runner refuses if the agent user can read the tasks, results or source repo | T1: `CleanStartTest`, `RefusalTest`, `OriginTest`, `AgentUserTest` | mitigated (T1) |
| Agent to the grade | Tampering: the agent changes a test or manifest to pass | Hidden tests and the finished commit's build settings are written over the result before grading | T1, T2: the manifest, hidden file and planted file tests in `test_experiment_run.py` | mitigated (T2) |
| Results to the public repository | Information disclosure: raw run output holds local paths or secrets | Only `results.csv` and the summary are committed. The rest of `runs/` is ignored by git | No test. By hand: git tracks only `results.csv` and `.gitkeep` there, and `results.csv` holds no path or key | mitigated (T7) |

## What remains

- Code the agent wrote runs during grading, so code that exits with 0 could pass. Some fakes and source files are graded as the run left them.
- No code checks that the machine is throwaway. Code in a run can read the Claude API key and use the network.
- The start tree names the source project in `CLAUDE.md`, in every arm. The prompts do not, and web tools are off. The source project is private, so its code and the 12 task folders are not kept in this repository.
- Smaller open findings are in `deferred.md`.
