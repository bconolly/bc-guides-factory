# Architecture

No change to the design. The tasks change test files only.

- D-S52-1: the owner's answers of 25/12/2026, by card. Plan: "Yes, on those terms (Recommended)": only numbers, this folder and a fresh marker are added, and S52 waits if the switch makes any other change necessary. Sign-offs in advance, S52 only: "Accept those two kinds (Recommended)": the coordinator's own tracking rows, and the changed approval stamp. Extra turn: "Yes, one extra turn (Recommended)": a fourth review turn for each task, to finish a fix. Merging: "Yes, if all of that holds (Recommended)".
- D-S52-2: S52-T4 changes `docs/plan/security.md`, which since the switch is a shared file with its own approval. The answers above do not cover that approval, so S52-T4 waits for the owner. S52-T1 to S52-T3 do not change a shared file.
- S52-T1 evidence (AC-197), old code (844c796) against new (0a14ae6) on this repository: first versions of all 60 gate checks, 274 lines of `tasks_unrecorded`, 1,202 `task_of` entries and 18 merge verdicts before the cutoff, 0 differences. The suite passes with `GUARD_SEED` 1 to 20.
- D-S52-3: the owner approved, by card on 26/12/2026, the three changed phrases in `docs/plan/security.md` line 54 and the new shared approval stamp: "Yes, correct them (Recommended)". This settles D-S52-2.
- D-S52-4: the owner approved, by card on 26/12/2026, S52-T5 (even test jobs) and the wording of S52-T4, with the AC-157 sentence in `docs/plan/ux.md`: "Yes, update the plan (Recommended)". The answers in D-S52-1 on reviews, sign-offs and merging cover S52-T5 too.
