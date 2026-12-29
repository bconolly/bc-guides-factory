//! Readiness: probes report Up or Down and `assess` folds them into a report.

use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;

/// Result of checking one dependency.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ProbeOutcome {
    Up,
    Down,
}

/// Port: something the service depends on (for example the database).
#[async_trait]
pub trait DependencyProbe: Send + Sync {
    fn name(&self) -> &'static str;
    async fn check(&self) -> ProbeOutcome;
}

/// Overall readiness plus each probe's outcome, by name.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ReadinessReport {
    pub ready: bool,
    pub probes: Vec<(&'static str, ProbeOutcome)>,
}

/// Pure: ready iff every outcome is Up. An empty list is ready (nothing to wait for).
pub fn assess(outcomes: Vec<(&'static str, ProbeOutcome)>) -> ReadinessReport {
    let ready = outcomes.iter().all(|&(_, o)| o == ProbeOutcome::Up);
    ReadinessReport {
        ready,
        probes: outcomes,
    }
}

/// Runs probes, each under a timeout; a timed-out probe is Down.
pub struct ReadinessService {
    probes: Vec<Arc<dyn DependencyProbe>>,
    timeout: Duration,
}

impl ReadinessService {
    pub const DEFAULT_TIMEOUT: Duration = Duration::from_secs(2);

    pub fn new(probes: Vec<Arc<dyn DependencyProbe>>) -> Self {
        Self {
            probes,
            timeout: Self::DEFAULT_TIMEOUT,
        }
    }

    pub fn with_timeout(mut self, timeout: Duration) -> Self {
        self.timeout = timeout;
        self
    }

    /// Probes run one after another, so worst case is probes x timeout.
    pub async fn readiness(&self) -> ReadinessReport {
        let mut outcomes = Vec::with_capacity(self.probes.len());
        for probe in &self.probes {
            let outcome = tokio::time::timeout(self.timeout, probe.check())
                .await
                .unwrap_or(ProbeOutcome::Down);
            outcomes.push((probe.name(), outcome));
        }
        assess(outcomes)
    }
}
