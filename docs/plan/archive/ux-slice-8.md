# UX: slice 8

No screens. The owner chose on 10/12/2026 to skip the UX step. The installers are command-line tools, so the acceptance criteria come straight from the must-haves and the success measure in `docs/plan/intent.md`.

## Acceptance criteria

- AC-1: `install.sh` asks the stack question before it copies any file, and the answer decides whether `rust-toolchain.toml`, `deny.toml` and `.github/workflows/ci.yml` are copied.
- AC-2: `install.ps1` does the same as AC-1.
- AC-3: A fresh install with a non-Rust stack answer (for example "Bash, Python, jq") writes none of the three Rust-only files. With a Rust answer it writes all three.
- AC-4: On a non-Rust project, `--upgrade` (`-Upgrade`) lists the Rust-only files that are unchanged from the template and asks one question for the whole list. It removes them only after the owner answers yes. Any other answer, or no answer, keeps them all. On Windows the owner decision is "Windows keeps files": `-Upgrade` never removes Rust-only files and prints a kept line for each unchanged one.
- AC-5: On a non-Rust project, `--upgrade` keeps a Rust-only file the owner changed, and reports it by name.
- AC-6: `tests/install_test.sh` and `tests/install.tests.ps1` cover AC-1 to AC-5.
- AC-7: `README.md` and `docs/installer.md` describe the skip (all three files) and the cleanup offer correctly.
- AC-8: A fresh install into a copy of this factory, answering "Bash, Python, jq", adds none of the three Rust-only files.
