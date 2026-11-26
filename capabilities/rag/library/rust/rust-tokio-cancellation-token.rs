// ---
// id: rust-tokio-cancellation-token
// kind: snippet
// framework: [tokio, tokio-util]
// title: tokio background worker with CancellationToken and graceful shutdown
// when_to_use: Spawning a long-running tokio task (poller, ticker, queue consumer) that must stop cleanly on shutdown. Uses tokio::select! on token.cancelled() and an interval, returns a JoinHandle, and is tested deterministically with tokio::time::pause.
// deps: {tokio: "1 (rt, macros, time, sync, test-util for tests)", tokio-util: "0.7"}
// ---
use std::time::Duration;

use tokio::{sync::mpsc, task::JoinHandle, time};
use tokio_util::sync::CancellationToken;

/// Sends a tick number every `period` until cancelled. Returns how many ticks were sent.
pub fn spawn_ticker(
    period: Duration,
    tx: mpsc::Sender<u64>,
    cancel: CancellationToken,
) -> JoinHandle<u64> {
    tokio::spawn(async move {
        let mut interval = time::interval(period);
        interval.set_missed_tick_behavior(time::MissedTickBehavior::Delay);
        let mut n = 0;
        loop {
            tokio::select! {
                // `biased` checks cancellation first, so shutdown wins a tie.
                biased;
                _ = cancel.cancelled() => break,
                _ = interval.tick() => {
                    n += 1;
                    if tx.send(n).await.is_err() {
                        break; // receiver dropped: nothing left to do
                    }
                }
            }
        }
        n
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test(start_paused = true)]
    async fn stops_on_cancel() {
        let (tx, mut rx) = mpsc::channel(16);
        let cancel = CancellationToken::new();
        let handle = spawn_ticker(Duration::from_secs(1), tx, cancel.clone());

        // First tick fires immediately, then one per second of (paused, auto-advanced) time.
        assert_eq!(rx.recv().await, Some(1));
        assert_eq!(rx.recv().await, Some(2));
        cancel.cancel();

        let sent = time::timeout(Duration::from_secs(5), handle).await.unwrap().unwrap();
        assert!(sent >= 2);
    }

    #[tokio::test(start_paused = true)]
    async fn stops_when_receiver_dropped() {
        let (tx, rx) = mpsc::channel(1);
        drop(rx);
        let handle = spawn_ticker(Duration::from_millis(10), tx, CancellationToken::new());
        assert_eq!(handle.await.unwrap(), 1);
    }
}
