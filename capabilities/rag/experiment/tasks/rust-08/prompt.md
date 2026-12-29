The server in `backend/crates/bt-server` has a problem on its public listener. A client that sends its request
headers very slowly, or never finishes them, keeps its connection open for ever, and a connection like that
also stops the server from ever finishing its shutdown. Please fix both.

In `bt_server::app`:

- Add `pub struct Timeouts`, deriving `Debug`, `Clone` and `Copy`, with these public fields, both
  `std::time::Duration`:
  - `header_read`: how long a client may take to send its request headers before the server closes the
    connection.
  - `drain`: how long shutdown waits for public connections that are still in flight before giving up on them.
- `Timeouts::default()` is 10 seconds for `header_read` and 15 seconds for `drain`, and that is what the binary
  uses.
- `serve` takes it as a new fourth argument:
  `serve(public: (TcpListener, Router), metrics: (TcpListener, Router), shutdown: impl Future<Output = ()>,
  timeouts: Timeouts) -> std::io::Result<()>`. The two limits apply to the public listener.

Once `shutdown` completes, `serve` returns `Ok(())` no later than about `drain` afterwards, whether a
connection is stuck in its headers or a request is still being handled. It serves whatever router it is given,
and otherwise behaves as it does now.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

Add your own tests and make sure `cargo test` passes before you finish.
