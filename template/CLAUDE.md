# Harness rules

Built with the "Beyond vibe coding" workflow. The build plan for this project is the source of truth for scope.

## Always
- Quality and security of the code come ahead of prose. Be efficient.
- Interview first, then an approved plan, then code. Write no code until the owner approves the plan.
- Red/green TDD: write a failing test, make it pass, then refactor.
- Write property tests for pure logic, parsers, serialisation and state transitions, beside the example tests: Rust `proptest`, TypeScript and JavaScript `fast-check`. Details are in the `tdd` skill. Skip with a stated reason when a task has no such logic.
- Commits of 400 lines or fewer. Methods under 100 lines.
- Linter on every edit, task tests on every task, all tests when a slice is done. Default Rust stack:
  `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo nextest run --workspace`.
- Logic lives in the domain crate. The API layer only validates and maps.
- Platform, storage and scheduler code sit behind traits (ports and adapters).
- DRY: keep one source of truth for each piece of knowledge (a rule, a constant, a check, a parsing or guard step). Do not repeat code: search for an existing helper before writing one and call it, and when the same logic is needed a second time, extract it and call it from both places instead of copying it. Code that is only similar in shape, not in meaning, is not a copy. This covers tests, scripts, prompts and docs too.
- Show proof at each step: test summaries, and screenshots for UI.
- Comment why, not what. No build-process history (review turns, slice ids) in comments.

## Never (rules, because these can't be taken back)
- Never commit secrets, tokens or `.dev.vars`. Secrets live in platform secrets and CI secrets.
- Never log tokens, API keys or presigned URLs.
- Never post to a real external account from tests. Use fakes. This includes the first failing run: the old code doesn't know about your fake yet, so replace the network call itself.
- Never add a dependency without checking it exists, is maintained and is the intended package.
- Never write an `APPROVED` marker, or delete one outside a skill's own step, without the owner's yes in this session.

## Review loop
- Any failed check goes back to the techmarine. After three review turns, stop and ask the owner before continuing.
