# Mutation testing and coverage

A supporting file for the `tdd` skill, not a skill. Both are report only. Neither is a gate and neither has a target.

## Mutation testing on changed code
A mutant is a small edit to the code. A test run that still passes means the mutant survived: no test notices that behaviour.

### Rust
- `cargo mutants --in-diff <diff file> --test-tool nextest -o <dir>` tests only the changed lines. Make the diff with `git diff <base>...HEAD -- '*.rs' > <diff file>`.
- It exits 2 when mutants are MISSED and 0 when none are. CI that only reports must tolerate a non-zero exit.
- Output goes to `mutants.out` under the `-o` directory. `missed.txt` lists the survivors. Gitignore `/mutants.out/` and the `-o` directory (`/mutants-report/` in CI).

### TypeScript
- StrykerJS: `@stryker-mutator/core` and `@stryker-mutator/vitest-runner` must both be pinned devDependencies. Run it with `npx --no -- stryker run`, so CI fails fast instead of downloading a tool. It has no diff mode. Limit it with `--mutate "src/file.ts:START-END"` line ranges, or whole changed files.
- It exits 0 with survivors unless `thresholds.break` is set. Never set one.
- It writes `.stryker-tmp/` and `reports/` in the web folder. Gitignore `/web/.stryker-tmp/` and `/web/reports/`.
- Config: `{ "testRunner": "vitest", "coverageAnalysis": "perTest", "reporters": ["json", "clear-text"] }` in `stryker.config.json`.

### Reading survivors
- Add an assertion that kills the mutant, or say in the report that it is an equivalent mutant (no observable behaviour change) and why.
- Never lower test strictness, and never edit a test only to move a number.

## Coverage
- Rust: `cargo llvm-cov nextest --summary-only`. It needs `rustup component add llvm-tools-preview`.
- TypeScript: `vitest run --coverage` with `@vitest/coverage-v8`.
- Coverage is a SIGNAL ONLY. It shows code that no test runs. There is no percentage target and no gate.
- 100% line coverage can still leave mutants surviving (observed), so a high number proves little.

## Checked 26/11/2026
- cargo-mutants 27.1.0, cargo-llvm-cov 0.9.2, StrykerJS 10.1.1 with @stryker-mutator/vitest-runner 10.1.1, run on real code.
- Not verified: Windows, wasm32, a real slice. The taiki-e/install-action manifest at the pinned sha lists cargo-mutants 27.1.0 and cargo-llvm-cov 0.9.2 (checked 26/11/2026 by reading its manifest), still not run in CI.
