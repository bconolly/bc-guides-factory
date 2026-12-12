# Architecture

Bash and Python scripts under `capabilities/`, tests under `tests/`, no services, no database. Each script does one job; shared helpers live in `capabilities/_lib/`. Tests are plain bash files that print `ok` or `FAIL` per check and exit non-zero on any failure. Tests use fakes; none calls a real model or spends money.

## Run folders and measures

A replay run leaves a folder `<runs root>/ET-<n>-<arm>-<k>/` (arm is `before` or `after`, `n` and `k` are whole numbers). It may hold `measures.tsv`: lines of two tab-separated fields, a key of lower-case letters and underscores, then a value. A key may repeat in one file and the last line for it wins (compare by position in the file, never by sorting). Lines that do not have exactly two fields are ignored. The keys this task reads: `build_cost_usd`, `auditor_cost_usd`, `wall_secs`, `rounds`, `inharness_findings`, `auditor_cr`, `auditor_sr`, `auditor_simplify`, `dup_blocks`, `checks_passed`, `checks_run`. `capabilities/_lib/spend.sh` (already present) defines `SPEND_NUM_RE`, the pattern of a plain decimal number, and a bash function `show` that cuts a number to at most 4 decimals (with a small margin against float error) and removes trailing zeros; both may be reused.

## Interfaces for this task

`capabilities/benchmark/replay-summary.sh <runs root> [--task ET-n]` prints a markdown table of the measures, for pasting into `docs/evals.md`. It reads files only: no model, no network.

| Item | Contract |
|---|---|
| Arguments | One runs root (a folder) and optionally `--task ET-n` (`ET-` and digits only). Any other option, a second root, a missing or non-folder root, or a bad task id prints a usage line on stderr and exits 2. |
| Which folders | Only folders whose names match `ET-<n>-before-<k>` or `ET-<n>-after-<k>`, and are not symbolic links. Other entries (such as `notarun` or `ET-9-sideways-1`) are skipped. With `--task`, only that task's folders. A matching folder with no `measures.tsv` (or a symbolic-link one) still counts as a run, with every value missing. |
| Header | First two lines, exactly as in the block below the table. |
| Rows | One per task and arm, written like `| ET-1 | before | 2 | 2.5 | ... |` (single spaces around each bar, trailing bar), sorted by task number as a number, then `before` before `after`. Cells after the arm: the number of runs, then the columns below. |
| Columns | Median of `build_cost_usd` + `auditor_cost_usd` per run; median of `wall_secs`; mean of `rounds`; mean of `inharness_findings`; mean of `auditor_cr` + `auditor_sr` per run; mean of `auditor_simplify`; mean of `dup_blocks`; sum of `checks_passed`; sum of `checks_run`. A median of an even count is the mean of the middle two. Numbers are cut to at most 4 decimals with trailing zeros and a trailing dot removed. |
| Unknown | If any run in a group lacks a value, has the text `unknown`, or has anything that is not a plain decimal number (for example `1e3`, `-1` or text with shell characters), that column is the word `unknown` for the whole group. `unknown` never becomes a number and nothing in a value is ever executed. |
| Order | The output does not depend on the order of folders on disk. |
| Characters | The output holds nothing but ET ids, arm names, digits, `.`, `-`, `|`, spaces, letters of the header and the word `unknown`. |

Header lines:

```
| Task | Arm | Runs | Median cost USD | Median wall secs | Mean rounds | Inharness findings | Auditor findings | Simplify findings | Dup blocks | Checks passed | Checks run |
|---|---|---|---|---|---|---|---|---|---|---|---|
```

Example: runs `ET-1-before-1` (build 1, auditor 0.5, wall 100, rounds 2) and `ET-1-before-2` (build 3, auditor 0.5, wall 300, rounds 4) give a row starting `| ET-1 | before | 2 | 2.5 | 200 | 3 |`.

The reference check is `tests/replay_test.sh`. It builds run folders in a temp folder and checks the cases above, plus a seeded property: shuffled folders give the same output, medians and means match an independent computation, `unknown` never becomes a number, and the output holds only the allowed characters.

## How to run it

n/a
