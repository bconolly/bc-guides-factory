# Architecture

No change to the installer or to anything a project receives.

## Measurements, 26/12/2026

- The five shared jobs together take 2,631 seconds (run 52002852886) to 2,958 seconds (run 52004904957), which is 526 to 592 seconds each if shared perfectly. Sharing alone can't reach 480.
- In a throwaway copy, installing once and copying it took the two install parts from 689 to 397 seconds and from 1,024 to 567 seconds, run side by side. The same 489 checks ran in the same order and passed.
- If GitHub gains as much, the total falls to about 2,150 to 2,480 seconds: 430 to 496 seconds in each of five jobs, or 360 to 413 in each of six. These are estimates. So the plan first had a sixth job.
- With six jobs the slowest took 459 seconds (run 52028043339), then 532 (run 52031255477), where one machine ran 36% slower than the weights and the other five from 20% faster to 6% slower. At that speed the estimate is 567 seconds with six jobs, 492 with seven and 435 with eight. So the plan now has eight.

## Design

- `base_install` and `base_repo` in `tests/install_test.sh` make one real install on first use, then copy it. A target that already holds files still gets a real install. Tests that check the installer's own behaviour still run it.
- The install suite splits into three parts and root_upgrade stays at two. `tests/run-all.sh` holds the number of parts of each suite in one place.
- `.github/workflows/test.yml` changes from five shared jobs to eight. Nothing else in it changes.

## Decision

- D-S54-1: the owner's answers of 26/12/2026, by card. Plan: "Approve the plan (Recommended)", with the sixth job in `.github/workflows/test.yml`. Terms: "Same terms, and you merge it (Recommended)": the coordinator's own tracking rows and the changed S54 approval stamp are accepted in advance; a fourth review turn may finish a fix, never skip a finding; any other finding that needs the owner stops that task. The coordinator may merge the S54 pull request only if both reviews of every task are settled, all GitHub tests pass, the slowest shared job is under 480 seconds, the judge scores every criterion met, nothing conflicts with main, and `check.sh` run by hand fails only for approved files: the plan, the stamps and `test.yml`. A closing card comes first.
- D-S54-2: the owner's answer of 27/12/2026, by card: "Eight jobs (Recommended)", in place of the six in D-S54-1. The other terms of D-S54-1 stay. After the merge the owner adds `suites (6)`, `suites (7)` and `suites (8)` to the required checks on main.
