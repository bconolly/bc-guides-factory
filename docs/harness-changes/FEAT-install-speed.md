# Harness changes: FEAT-install-speed

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 26/12 | S54 | S54-T2 | tests/run-all.sh | changed | The install suite runs in three parts and root_upgrade in two, and `split` is the one place that says so. A failing suite also prints each of its `FAIL` lines, kept to printable ASCII. New weights in weight(), from GitHub's times, for eight jobs. No suite removed, and every suite and part still runs in exactly one shard. | AC-2, AC-3, AC-4 |
| 26/12 | S54 | S54-T2 | tests/_lib.sh | changed | split_part reads a suite's number of parts from run-all.sh. It accepts 1 to that number and refuses every other set value, and every value when no number is found. | AC-2 |
| 26/12 | S54 | S54-T2 | tests/ci_test.sh | changed | The shard, part and workflow checks expect three install parts and eight jobs, parts_shape takes the number of parts, and checks are added for the printed `FAIL` lines and for where the number of parts comes from. No check is removed. | AC-2, AC-3, AC-4 |
