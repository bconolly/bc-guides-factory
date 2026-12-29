//! Domain crate: ports and pure logic. No web or database dependencies.

pub mod audit;
pub mod clubs;
pub mod identity;
pub mod invites;
pub mod ports;
pub mod readiness;
pub mod service;
#[cfg(test)]
mod service_model;
#[cfg(any(test, feature = "test-support"))]
pub mod testing;

pub use audit::{AuditAction, AuditEntry};
pub use clubs::{
    Action, AuthError, ClubId, ClubName, ClubNameError, EmailAddress, EmailError, Role, authorise,
};
pub use identity::{
    ClaimValue, MfaRule, MfaRuleError, PersonId, Principal, TokenRejected, TokenVerifier,
    VerifiedEmail, VerifiedToken,
};
pub use invites::{
    Accepted, DEFAULT_INVITE_TTL, Invite, InviteId, InviteRefusal, InviteState, InviteStatus,
    InviteToken, InviteTokenError, InviteTokenHash, decide_accept,
};
pub use ports::{
    Clock, ClubStore, ClubUnitOfWork, Member, PersonDirectory, SecretSource, StoreError,
    StoredInvite,
};
pub use readiness::{DependencyProbe, ProbeOutcome, ReadinessReport, ReadinessService, assess};
pub use service::{ClubService, CreatedClub, IssuedInvite, ServiceError};
