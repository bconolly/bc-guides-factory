# Autonomous add-on

An optional add-on for one run shape: the owner approves the plan (gate 1), the factory builds, reviews and fixes with hard stops, and the owner reads the result and merges (gate 2). Nothing between the gates asks the owner for a decision. If it needs one, it stops and says so. It is not hands-off: both gates stay.

**Status: unproven.** No real unattended run has happened yet. The first one is on a throwaway project, with the owner reading the whole diff. Mac and Linux only (WSL2 on Windows). Bash only.

## Parts

| Part | State |
|---|---|
| `unattended.md` | Rules for an unattended run (U0b, PR 71). The runner sends them in the prompt, so nothing is installed into a project and `install.sh --upgrade` never touches them. The only change under `template/` is a one-line pointer in `build-slice` |
| `run.sh` | Runner: refuses to start unless the plan is approved and unchanged, sets the three caps, writes a report on every exit (U1) |
| Sandbox settings and the `dontAsk` Bash allowlist | Not built yet (U2) |
| End-of-run checker | Not built yet (U3) |

## Run it

```
bash capabilities/autonomous/run.sh --project ../my-project --slice S1 --max-budget-usd 3
```

Defaults: 60 turns, 3600 seconds. These are guesses, not measurements, so change them after the first runs. The budget has no default and must be given.

The runner refuses (exit 2) when: `claude` or `jq` is missing, a cap is invalid, the project is dirty or on `main`/`master`, this factory checkout is missing `check-owners.sh` or `unattended.md`, there is no `docs/plan/APPROVED`, `plan.md` differs from the hash on its line 2, "Plan approved" is not ticked, or a criterion has no owner.

| Exit | Meaning |
|---|---|
| 0 | The agent ended with `UNATTENDED DONE`. Gate 2 is next |
| 2 | Refused, nothing ran |
| 3 | The agent stopped with an `UNATTENDED STOP: <CODE>` line (see `unattended.md`) |
| 4 | Time cap hit, claude was killed |
| 5 | claude failed, hit its own turn or budget cap, or ended with no DONE or STOP line. Never counted as done |
| 6 | The runner was interrupted (Ctrl-C, closed terminal). The claude process group is killed |

## Caps

- **Budget:** `--max-budget-usd`, at most US$5 (the runner's ceiling). The first-run limit is A$10, and US$5 sits under that whenever one A$ buys more than US$0.50. **The budget flag can overshoot**, and subagent spend counts toward it, so treat it as a brake and not a guarantee.
- **Turns:** `--max-turns`, 1 to 200.
- **Time:** `--timeout-secs`, 1 to 14400. Claude Code has no time cap, so the runner owns it.

## Run report

`report.md` is written under `~/.armature-autonomous/runs/<project>-<time>-<pid>/` (override with `--report-dir`), outside the project so the agent cannot edit it. It holds the outcome, caps, estimated cost and turns, the claude exit status, the agent's last line (reduced to plain characters), and the base and head commits. Cost and turn figures come from the `total_cost_usd` and `num_turns` fields of the JSON output. Those field names are not yet confirmed on a real run, and the report says `unknown` when they are missing.

## Checks the runner makes on itself

- The owner check and the rules come from this factory checkout, never from the project, so a project script cannot skip them.
- Every git call ignores the project's own `core.fsmonitor` and hook settings, and hashes the plan with `--no-filters`.
- The plan is hashed again after the run. If it changed, the run is never DONE (exit 5, `PLAN-CHANGED`).
- claude does not inherit `AUTONOMOUS_REPORT_DIR`. The runner is stopped cleanly by Ctrl-C, SIGTERM or SIGHUP, which kill the whole claude process group.
- Not covered until U2: other environment variables are still inherited, and `.git/` and `.gitattributes` are not protected from the agent.

## Gate 2

Branch rules requiring one approval before merge are recommended, not required. For a solo owner, without them gate 2 is a convention and not a control.
