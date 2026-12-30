# Property tests

A supporting file for the `tdd` skill, not a skill. A property test states what must always hold. The tool generates many inputs and shrinks a failure to a small one.

## When to use
- Pure logic, parsers, serialisation round trips, state transitions, arithmetic and ordering.
- Not thin wrappers, adapters or UI layout. Use example tests there.

## Choosing a property
- Round trip: `parse(print(x)) == x`.
- Invariant after any operation: totals match, lists stay sorted, no duplicates.
- Idempotence: doing it twice equals doing it once.
- Oracle: compare against a simple, slow version.
- Never panics or throws on any input.
- State machine: try every state with every event. A move in the table gives the listed state; any other is refused and changes nothing. No sequence of events reaches an illegal state, and an end state can be reached from every state.

## Rust
- Add `proptest` as a dev-dependency of the domain crate and use the `proptest!` macro.
- Put property tests in `src` under `#[cfg(test)]`, so the regression files land in `proptest-regressions/`. A test file under `tests/` writes `<file>.proptest-regressions` beside it.
- Commit the regression files. Never set `PROPTEST_DISABLE_FAILURE_PERSISTENCE`.
- The default is 256 cases. `PROPTEST_CASES` overrides it.
- They run under cargo nextest as ordinary tests.

## TypeScript and JavaScript
- Add `fast-check` as a dev-dependency. With Vitest use `@fast-check/vitest` and `test.prop([...])`. With Jest use `@fast-check/jest`. Otherwise use `fc.assert(fc.property(...))` in any runner.
- The default is 100 runs. fast-check does not read an environment variable for the run count, so add `fc.configureGlobal({ numRuns: Number(process.env.FC_NUM_RUNS) || 100 })` to the test setup file (Vitest or Jest `setupFiles`). CI's FC_NUM_RUNS does nothing until that file exists.
- fast-check has no regression file. A failure prints its seed and path. Add the shrunk input as a plain example test.

## Rules
- Generators must cover the real domain. Use the real constructors and newtypes, not constants. To reach the cases that matter, build valid input, then change one part, mix it with plain random input, and check that the success branch was reached:
```rust
let valid = "[a-z]{1,8}=[0-9]{1,4}";
let changed = (valid, any::<char>()).prop_map(|(s, c)| s.replacen('=', &c.to_string(), 1));
let (inputs, hits) = (prop_oneof![valid, changed, any::<String>()], std::cell::Cell::new(0));
proptest::test_runner::TestRunner::new(ProptestConfig::with_source_file(file!())).run(&inputs, |s| { hits.set(hits.get() + u32::from(parse(&s).is_ok()));
    // the property: prop_assert!(..) on what parse(&s) gives
    Ok(()) }).unwrap();
assert!(hits.get() > 0, "the success branch was never reached");
```
- Keep shrinking on. No fixed seed or lowered case count in committed tests. A seed is for replaying locally.
- Avoid `prop_assume!` or `filter` that rejects most inputs. Build the value with `prop_map` or `.map`.
- The property must not restate the implementation.
- A failing property gets a plain example test of the shrunk input before the fix.
- Never put real secrets or tokens in generators.

## Checked 24/11/2026
- proptest 1.12.0 (MIT OR Apache-2.0, minimum Rust 1.88, the template pins 1.97.0).
- fast-check 4.11.0 (MIT). @fast-check/vitest 0.5.0 (MIT, peer vitest ^4.1 or ^5). @fast-check/jest 2.3.0 (MIT).
- Not verified: proptest on the wasm32 target (run the domain crate tests on the host), Windows, and running this in CI on a real project.
- The techmarine still reports each new dependency, as the rule says.
