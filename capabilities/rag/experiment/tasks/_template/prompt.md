Add a `GET /projects/{id}` endpoint to the API in `crates/api`. Return 404 with a JSON
error body when the project does not exist. Add tests. Run `cargo test` before finishing.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.
