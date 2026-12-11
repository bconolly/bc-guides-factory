# Intent: slice 8

Confirmed by the owner on 10/12/2026.

## Users and who is affected

- People who install Armature into a non-Rust or unrecognised codebase.
- Anyone who upgrades an installed project later, the factory itself included.

## Problem

With no `Cargo.toml`, `package.json`, `pyproject.toml` or `go.mod` at the root, the installer assumes Rust (`install.sh:71-72`). It copies the Rust-only files `ci.yml`, `deny.toml` and `rust-toolchain.toml` (`install.sh:201-203`) before it asks the stack question (`install.sh:630`). `README.md:47` describes the skip incompletely: it leaves out `deny.toml`.

## Must-haves

1. Both installers, `install.sh` and `install.ps1`, ask the stack before copying any files, and copy the Rust-only files only for a Rust stack.
2. An upgrade offers to remove an unchanged Rust-only file from a non-Rust project, and removes it only after the owner says yes. It keeps and reports any file the owner changed.
3. The README describes the behaviour correctly.

## Out of scope

Moved to the backlog (`docs/plan/backlog.md`):

- Better automatic stack detection.
- Splitting up the 812-line `install.sh`.
- Changing which files count as Rust-only.

## Platform

- `install.sh` on Linux, macOS and WSL2.
- `install.ps1` on Windows.

## Success measure

- Tests in `tests/install_test.sh` and `tests/install.tests.ps1` show that a non-Rust answer never gets the Rust-only files, and that the cleanup offer works.
- A fresh install into a copy of this factory, answering "Bash, Python, jq", adds none of `ci.yml`, `deny.toml` or `rust-toolchain.toml`.
