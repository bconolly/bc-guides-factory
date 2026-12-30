# Plan

## Intent

The 12 experiment task folders held code from a private project. The owner chose "Take it out before merging" and approved the plan to take them out of every commit (msg: "That’s fine", 30/12/2026). `tasks.csv` and the `rag` README still say the 12 tasks are here and ready.

- Expected: `tasks.csv` lists only tasks that are in the repository, and the README says why the 12 are not.
- Actual: `tasks.csv` lists 12 tasks whose folders are gone.

## UX and acceptance criteria

- AC-1: the regression test `test_every_listed_task_has_its_folder` passes, it fails for the reported bug before the fix, and the full suite passes.
- AC-2: `tasks.csv` keeps its header and has no rows. `scripts/experiment.sh` then refuses a run with its existing message. `results.csv`, `static_ids.txt` and the runner are unchanged.
- AC-3: the README says the 12 tasks are not in the repository because they hold code from a private project, and that the experiment cannot be rerun from here without them. It names no private code and gives no commit ids. The recorded result is unchanged.

## Architecture

One data file, one README and one test. No runner code changes.

## Security

- Risk: the text points readers to the removed code. Control: AC-3, checked by both reviewers.
- No network, secret or new dependency.

## Cost

None.

## CI and deployment

The existing `Installer tests` workflow runs the suite. Nothing is deployed.

## Slices and tasks

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FIX-10 | List only the experiment tasks that are in the repository | BUG-2 | AC-1, AC-2, AC-3 | capabilities/rag/experiment/tasks.csv, capabilities/rag/README.md, capabilities/rag/tests/test_experiment_run.py | 50 | none: a data file and text, no logic |

## Deferred acceptance criteria

## Planning gate checklist

- [x] Intent framed through the interview: the owner's choice and yes above
- [x] UX mocked up: not applicable, no screen
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-3 above
- [x] Architecture uses DDD and vertical slices: not applicable, data, text and one test
- [x] SOLID principles applied: not applicable, no logic
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [x] APIs separate the tiers, with logic in the right tier: not applicable, no API
- [x] Event driven where more than one domain is involved: not applicable, one domain
- [x] Authentication answered, including social logins and MFA: not applicable, no login
- [x] Authorisation and roles answered: not applicable, no roles
- [x] NIST and OWASP guidance applied: the shared security.md applies; no change to it
- [x] STRIDE table filled in for each trust boundary: no trust boundary changes; the risk is under Security
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: the existing checks run on the pull request
- [x] Costs considered: none
- [x] CI planned and deployment assessed: existing workflow, nothing deployed
- [x] Plan approved
