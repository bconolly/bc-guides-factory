# Writing a task

Copy this folder to `tasks/<id>/` without this file, then add the task to `tasks.csv`.

- `task.env`: `REPO` is a key in `repos.env`. A run starts from `BASE_COMMIT`; `HEAD_COMMIT` is the finished
  work. Both are full 40 character ids. `MAX_TURNS` is at most 40.
- `prompt.md`: ask as a real person would. State every public name, type, table, route, status and error text
  the hidden tests need, and nothing about how to do it. Do not mention the snippet library.
- `start/` (optional): files laid over the starting tree, at the same paths, for what a run must not have to
  choose, such as an empty `lib.rs` for a crate the finished `Cargo.toml` adds. The finished `Cargo.toml` and
  `Cargo.lock` files are already laid there. Never put any part of the answer in it.
- `hidden/`: mirrors tree paths and is laid over the tree after the run, before grading. Use a file name no run
  would write, such as `tests/zz_acceptance.rs`. The agent never sees it.
- `hidden_tests.sh`: gets the tree's path as `$1`, prints one line `lint_ok=true` or `lint_ok=false`, then runs
  only the hidden tests and exits with their code.

`python experiment/run.py --qualify --agent-user NAME --tasks <id>` must say the task qualifies before it is
marked `ready`. Read `runs/<id>-qualify-start.hidden.txt`: the start must fail because the work is missing, not
because of a missing test target, a crate download or the database.
