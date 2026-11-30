# Autonomous add-on

An optional add-on for one run shape: the owner approves the plan (gate 1), the factory builds, reviews and fixes with hard stops, and the owner reads the result and merges (gate 2). Nothing between the gates asks the owner for a decision. If it needs one, it stops and says so. It is not hands-off: both gates stay.

**Status: unproven.** No real unattended run has happened yet. The first one is on a throwaway project, with the owner reading the whole diff. Mac and Linux only (WSL2 on Windows). Bash only.

## Parts

| Part | State |
|---|---|
| `template/.claude/skills/build-slice/unattended.md` | Rules for an unattended run (U0b) |
| `run.sh` | Runner: refuses to start unless the plan is approved and unchanged, sets the three caps, writes a report on every exit (U1) |
| Sandbox settings and the `dontAsk` Bash allowlist | Not built yet (U2) |
| End-of-run checker | Not built yet (U3) |

## Run it

```
bash capabilities/autonomous/run.sh --project ../my-project --slice S1 --max-budget-usd 3
```

Defaults: 60 turns, 3600 seconds. These are guesses, not measurements, so change them after the first runs. The budget has no default and must be given.

The runner refuses (exit 2) when: `claude` or `jq` is missing, a cap is invalid, the project is dirty or on `main`/`master`, there is no `docs/plan/APPROVED`, `plan.md` differs from the hash on its line 2, "Plan approved" is not ticked, or a criterion has no owner.

| Exit | Meaning |
|---|---|
| 0 | The agent ended with `UNATTENDED DONE`. Gate 2 is next |
| 2 | Refused, nothing ran |
| 3 | The agent stopped with an `UNATTENDED STOP: <CODE>` line (see `unattended.md`) |
| 4 | Time cap hit, claude was killed |
| 5 | claude failed, or ended with no DONE or STOP line. Never counted as done |

## Caps

- **Budget:** `--max-budget-usd`, at most US$5 (the runner's ceiling). The first-run limit is A$10, and US$5 sits under that at any AUD-per-USD rate above 0.5. **The budget flag can overshoot**, and subagent spend counts toward it, so treat it as a brake and not a guarantee.
- **Turns:** `--max-turns`, 1 to 200.
- **Time:** `--timeout-secs`, 1 to 14400. Claude Code has no time cap, so the runner owns it.

## Run report

`report.md` is written under `~/.armature-autonomous/runs/<project>-<time>-<pid>/` (override with `--report-dir`), outside the project so the agent cannot edit it. It holds the outcome, caps, estimated cost and turns, the claude exit status, the agent's last line (reduced to plain characters), and the base and head commits. Cost and turn figures come from the `total_cost_usd` and `num_turns` fields of the JSON output. Those field names are not yet confirmed on a real run, and the report says `unknown` when they are missing.

## Gate 2

Branch rules requiring one approval before merge are recommended, not required. For a solo owner, without them gate 2 is a convention and not a control.
