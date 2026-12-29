# Intent: build only what is needed now (FEAT-yagni)

Status: draft, waiting for the owner's approval.

What I intend to do is remove the parts of Armature that nothing uses, and tell the agents to plan only what is needed, because unused code still has to be tested, reviewed and kept up to date.

On 29/12/2026 the owner asked "What would benefit from the yagni principle?" and answered each question from the review:

| Part | Owner's answer | Done where |
|---|---|---|
| State machine engine (`scripts/fsm`) | "it's a design philosophy and better helps guide the factory toward outcomes but happy for it to be guidance" | this item: the idea becomes guidance, the engine goes |
| Benchmark tools | "Replay only" | this item |
| YAGNI rule | "Planning only" | this item |
| Spending gateway (`FEAT-gateway`) | "Maybe later" | `docs/plan/backlog.md`, Postponed |
| YAML header on every file (S34) | "If not, happy for it to go". It is not needed for agent tracking | `docs/plan/backlog.md`, and a note in `FEAT-headers` |
| AI pentest agent | "Not yet, keep it" | no change |
| `rag` experiment | "Finish and run it" | its own item, not written yet |

This replaces the owner's choice of 25/12/2026, "Keep the full engine".

- Evidence, read in the repo on 29/12/2026: no hook or skill calls the engine, and `docs/plan/state-machines-proposal.md` says none of the 12 reviewer misses it checked was a skipped or out-of-order step. The guides for the pilot and the hill-climb say neither has had a real run.
- Affected: the owner, and every project that installs or upgrades Armature (the two guidance changes only).
- Out of scope: `replay.sh` and the eval tasks, `capabilities/autonomous`, the existing hooks, the reviewers' instructions, and the small Windows installer (`FEAT-installer`).
- Success: AC-1 to AC-9 in `plan.md`.
