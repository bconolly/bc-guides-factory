// ---
// id: rust-tokio-joinset-bounded
// kind: snippet
// framework: [tokio]
// title: Bounded concurrency with tokio JoinSet and Semaphore, results in input order
// when_to_use: Running many async jobs (HTTP fetches, file processing) at most N at a time, collecting every result and error, and returning them in the original order. Uses JoinSet for task management and an Arc<Semaphore> to cap concurrency.
// deps: {tokio: "1 (rt-multi-thread, macros, sync, time)"}
// ---
use std::{future::Future, sync::Arc};

use tokio::{sync::Semaphore, task::JoinSet};

pub async fn map_bounded<T, R, F, Fut>(items: Vec<T>, limit: usize, f: F) -> Vec<R>
where
    T: Send + 'static,
    R: Send + 'static,
    F: Fn(T) -> Fut + Send + Sync + 'static,
    Fut: Future<Output = R> + Send + 'static,
{
    let sem = Arc::new(Semaphore::new(limit.max(1)));
    let f = Arc::new(f);
    let mut set = JoinSet::new();
    for (i, item) in items.into_iter().enumerate() {
        let (sem, f) = (sem.clone(), f.clone());
        set.spawn(async move {
            let _permit = sem.acquire_owned().await.expect("semaphore closed");
            (i, f(item).await)
        });
    }
    let mut out: Vec<(usize, R)> = Vec::with_capacity(set.len());
    while let Some(res) = set.join_next().await {
        out.push(res.expect("task panicked"));
    }
    out.sort_by_key(|(i, _)| *i);
    out.into_iter().map(|(_, r)| r).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::time::Duration;

    #[tokio::test]
    async fn keeps_order_and_respects_limit() {
        let running = Arc::new(AtomicUsize::new(0));
        let peak = Arc::new(AtomicUsize::new(0));
        let (r, p) = (running.clone(), peak.clone());
        let out = map_bounded((0..20).collect(), 3, move |n: u64| {
            let (r, p) = (r.clone(), p.clone());
            async move {
                let now = r.fetch_add(1, Ordering::SeqCst) + 1;
                p.fetch_max(now, Ordering::SeqCst);
                tokio::time::sleep(Duration::from_millis(5 * (20 - n))).await;
                r.fetch_sub(1, Ordering::SeqCst);
                n * 2
            }
        })
        .await;
        assert_eq!(out, (0..20).map(|n| n * 2).collect::<Vec<_>>());
        assert!(peak.load(Ordering::SeqCst) <= 3);
    }
}
