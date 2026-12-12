# Architecture

Bash and Python scripts under `capabilities/`, tests under `tests/`, no services, no database. Each script does one job; shared helpers live in `capabilities/_lib/`. Tests are plain bash files that print `ok` or `FAIL` per check and exit non-zero on any failure. Tests use fakes; none calls a real model or spends money.

## Spend ledger: concepts

- Limit: the total, in Australian dollars (A$), lives once, in `capabilities/benchmark/replay/limits.env`, as the two lines `TOTAL_AUD=50` and `ARMS=2`. Each arm (`before`, `after`) gets an equal share of the total.
- Spend target fraction: `SPEND_TARGET_FRACTION=0.7`, moved out of `capabilities/benchmark/bookkeeping.sh` into `spend.sh`. It is the 30 percent hold-back for budget overshoot.
- Allowance: the most one run (build plus audit) may be capped at, in US dollars: the arm's share, times the target fraction, divided by the rate (A$ per US$) and by the runs planned for that arm.
- Ledger: a tab-separated file, one row per measuring run, eight columns: run id, arm (`before` or `after`), state (`started` or `recorded`), build cap (US$), audit cap (US$), build cost (US$ or `unknown`), audit cost (US$ or `unknown`), rate (A$ per US$ for that run). A `started` row has `unknown` costs. Run ids match `^[A-Za-z0-9][A-Za-z0-9._-]*$`; numbers are plain decimals `^[0-9]+([.][0-9]+)?$`; both patterns are variables (`SPEND_RUN_ID_RE`, `SPEND_NUM_RE`) defined once in `spend.sh`.
- Spent: each row counts `(build + audit) x its own rate`, in A$. A cost that is `unknown`, and every cost of a `started` row, counts at its cap plus the overshoot. Overshoot is the largest amount any recorded cost passed its cap (US$, never below zero). Row order never changes any result.
- Rate: accepted from 1.2 to 2.0 inclusive.

## Interfaces for this task

All functions are in `capabilities/_lib/spend.sh`, which is sourced and never run. A refusal prints `refused: <reason>` on stderr and returns 2.

| Function | Contract |
|---|---|
| `show <number>` | Prints the number cut (not rounded) to at most 4 decimals, trailing zeros and a trailing dot removed. |
| `spend_allowance <limit A$> <rate> <runs>` | Prints the allowance in US$ (10 decimals). `show` of A$25, 1.5, 6 is `1.9444`. Refuses non-positive input. |
| `spend_check <spent A$> <reserve US$> <limit A$> <rate>` | Returns 0 only when `spent < limit` and `spent + reserve x rate <= limit x SPEND_TARGET_FRACTION`, both with a tolerance of 1e-7 (so exactly at the target passes). Otherwise refuses with a reason that contains the word `refused`. Refuses anything that is not a number. |
| `spend_limits <file>` | Reads the limits file as data, never sources it. Blank lines and `#` lines are skipped; every other line must be `TOTAL_AUD=<whole number>` or `ARMS=<whole number>`. Sets `SPEND_TOTAL_AUD` and `SPEND_ARMS`. Refuses a file with any other line (code in it is never run), a missing file, a symbolic link, or a missing or zero value. |
| `spend_share <total> <arms>` | Prints total divided by arms. |
| `spend_rate_ok <value>` | Returns 0 when the value is a number from 1.2 to 2.0. |
| `spend_init <ledger>` | Creates an empty ledger of mode 0600 when absent; leaves an existing regular file's rows alone; refuses a symbolic link and any non-regular file. |
| `spend_row_in <ledger> <run id> <arm> [state]` | Returns 0 when a row has that run id and arm (and state, when given). Refuses a missing or symbolic-link ledger. |
| `spend_summary <ledger> <arm>` | Prints one line, `<arm spent A$> <all-arms spent A$> <overshoot US$>`, each with 6 decimals. Refuses an arm other than `before` or `after`, a missing or symbolic-link ledger, and a ledger with a row that has fewer or more than 8 fields, an odd run id, an unknown arm or state, a cap or rate that is not a number (the rate must be above zero), a cost that is neither a number nor `unknown`, or a run id used twice in one arm. |
| `spend_gate <ledger> <limits file> <arm> <build cap US$> <audit cap US$> <rate> <runs planned>` | Returns 0 only when all hold, else refuses: the arm is `before` or `after`; both caps are above zero; the rate is in range; the build cap is at most US$5 (`SPEND_RUN_CAP_USD=5`); neither cap passes the allowance (the reason names the word `allowance`); the arm passes `spend_check` and so does the total, each with reserve = build cap + audit cap + overshoot, spent from `spend_summary`, the arm's limit being its share and the total's limit being `TOTAL_AUD`. So no run is allowed past the arm's share x 0.7, nor once the total is reached, whichever arm spent it. |
| `spend_start <ledger> <run id> <arm> <build cap> <audit cap> <rate>` | Appends a `started` row with `unknown` costs, through a temp file and `mv`. Refuses a missing ledger, a run id with odd characters, a bad arm, cap or rate, and a run id already present for that arm. |
| `spend_record <ledger> <run id> <arm> <build cost> <audit cost>` | Turns that run's `started` row into a `recorded` row in place, through a temp file and `mv`. Costs are a number or `unknown`. Refuses a bad cost or a run with no `started` row. The ledger stays mode 0600 and no temp file is left. |
| `spend_lock <ledger>` / `spend_unlock <ledger>` | The lock is the directory `<ledger>.lock`. A second `spend_lock` fails (refusing, return 2) until `spend_unlock` removes it. |

Every function that needs a ledger that does not exist refuses with a reason that names `spend_init`.

Other files:

- `capabilities/benchmark/bookkeeping.sh`: `check-budget` calls `spend_check` and uses `SPEND_TARGET_FRACTION` from `spend.sh` instead of its own arithmetic. `tests/benchmark_bookkeeping_test.sh` passes unchanged.
- `capabilities/benchmark/replay.sh plan --aud-per-usd R --runs-planned N`: reads `limits.env` and prints four lines, `total_aud=50`, `arm_share_aud=25`, `arm_target_aud=17.5` and `allowance_usd=1.9444` (for R=1.5, N=6; values through `show`). Exit 2 for a missing option, zero runs, or a rate outside 1.2 to 2.
- `tests/run-all.sh` lists the new `spend` suite.

## How to run it

n/a
