---
name: add-fuzz-target
description: Add a Rust fuzz target for a parser, decoder or other function that takes untrusted input, using bolero (runs under cargo test) or cargo-fuzz (deeper runs on nightly). Use when the owner asks for fuzzing, or when a new function parses untrusted bytes or strings.
---

# Add a fuzz target

Pick the function: one that takes bytes or a string from outside (a request body, a file, a header) and returns a result. Write the plan step first, as the factory's process requires.

## bolero (default: runs in normal CI)

Add `bolero` as a dev-dependency, then a test next to the code:

```rust
#[test]
fn parse_never_panics() {
    bolero::check!().for_each(|input: &[u8]| {
        let _ = parse(input);
    });
}
```

`cargo test` runs it with random inputs. Running it under `cargo bolero test` needs `cargo-bolero`; check its install notes first. New dependencies go through the factory's new-dependency check.

## cargo-fuzz (deeper runs, nightly)

1. `cargo +nightly fuzz init` once (creates `fuzz/`), then `cargo +nightly fuzz add <name>`.
2. Write the target in `fuzz/fuzz_targets/<name>.rs`:

```rust
#![no_main]
use libfuzzer_sys::fuzz_target;

fuzz_target!(|data: &[u8]| {
    let _ = my_crate::parse(data);
});
```

3. Run it through the sandbox: `bash .github/active-security/run.sh --tools fuzz --fuzz-seconds 120`. The `security-active` workflow runs each target for 60 seconds on every pull request, and a crash fails the job.
4. When it crashes, fix the bug, and add the crash input from `fuzz/artifacts/<name>/` as a regular unit test so it stays fixed.

Assert properties where you can (for example, parse then serialise gives the same value), not only "does not panic".
