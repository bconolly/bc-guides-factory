//! Acceptance tests for invite tokens, the invite lifecycle and the accept decision.

use bt_domain::{
    Accepted, ClubId, DEFAULT_INVITE_TTL, EmailAddress, Invite, InviteRefusal, InviteState,
    InviteStatus, InviteToken, InviteTokenError, Role, VerifiedEmail, decide_accept,
};
use proptest::prelude::*;

use serde_json::json;
use time::{Duration, OffsetDateTime};
use uuid::Uuid;

const T0: OffsetDateTime = OffsetDateTime::UNIX_EPOCH;

fn club() -> ClubId {
    ClubId::new(Uuid::from_u128(1))
}

fn verified(e: &str) -> VerifiedEmail {
    VerifiedEmail::from_claims(Some(e), &json!(true).into()).unwrap()
}

fn invite(email: &str, expires_in: Duration) -> Invite {
    Invite::issue(club(), EmailAddress::parse(email).unwrap(), T0, expires_in).unwrap()
}

#[test]
fn default_ttl_is_72_hours() {
    let i = Invite::issue(
        club(),
        EmailAddress::parse("a@b.test").unwrap(),
        T0,
        DEFAULT_INVITE_TTL,
    )
    .unwrap();
    assert_eq!(i.expires_at, T0 + Duration::hours(72));
    assert!(
        Invite::issue(
            club(),
            EmailAddress::parse("a@b.test").unwrap(),
            OffsetDateTime::now_utc(),
            Duration::MAX
        )
        .is_none()
    );
}

#[test]
fn token_known_hash_and_strict_decode() {
    let t = InviteToken::from_bytes([0u8; 32]);
    assert_eq!(t.encode(), "A".repeat(43));
    assert_eq!(
        t.hash().as_bytes()[..4],
        [0x66, 0x68, 0x7a, 0xad],
        "SHA-256 of 32 zero bytes"
    );
    assert!(!format!("{t:?}").contains('A'));
    let ok = "A".repeat(43);
    assert!(InviteToken::decode(&ok).is_ok());
    for bad in [
        "",
        "A",
        &"A".repeat(42),
        &"A".repeat(44),
        &format!("{}=", "A".repeat(43)),
        &format!("{}B", "A".repeat(42)),
        &format!("{}+", "A".repeat(42)),
        &format!(" {}", "A".repeat(42)),
    ] {
        assert_eq!(
            InviteToken::decode(bad),
            Err(InviteTokenError::Malformed),
            "{bad:?}"
        );
    }
}

#[test]
fn accept_examples() {
    let i = invite("coach@example.test", Duration::hours(1));
    let ok = Accepted {
        club_id: club(),
        role: Role::Coach,
    };
    assert_eq!(
        decide_accept(&i, T0, Some(&verified("coach@example.test"))),
        Ok(ok)
    );
    assert_eq!(
        decide_accept(&i, T0, Some(&verified("  Coach@EXAMPLE.test\t"))),
        Ok(ok)
    );
    assert_eq!(
        decide_accept(&i, T0, Some(&verified("coach2@example.test"))),
        Err(InviteRefusal::EmailMismatch)
    );
    assert_eq!(
        decide_accept(&i, T0, Some(&verified("coach+1@example.test"))),
        Err(InviteRefusal::EmailMismatch)
    );
    assert_eq!(
        decide_accept(&i, T0, Some(&verified("not an email"))),
        Err(InviteRefusal::EmailMismatch)
    );
    assert_eq!(
        decide_accept(&i, T0, None),
        Err(InviteRefusal::EmailNotVerified)
    );
    let last = T0 + Duration::hours(1);
    assert_eq!(
        decide_accept(
            &i,
            last - Duration::NANOSECOND,
            Some(&verified("coach@example.test"))
        ),
        Ok(ok)
    );
    assert_eq!(
        decide_accept(&i, last, Some(&verified("coach@example.test"))),
        Err(InviteRefusal::Expired)
    );
    let done = Invite {
        status: InviteStatus::Accepted,
        email: None,
        ..i
    };
    assert_eq!(
        decide_accept(&done, T0, Some(&verified("coach@example.test"))),
        Err(InviteRefusal::AlreadyAccepted)
    );
}

fn mangle(s: &str, flags: &[bool], l: &str, r: &str) -> String {
    let body: String = s
        .chars()
        .zip(flags.iter().cycle())
        .map(|(c, up)| if *up { c.to_ascii_uppercase() } else { c })
        .collect();
    format!("{l}{body}{r}")
}

proptest! {
    #[test]
    fn token_round_trips(b in any::<[u8; 32]>()) {
        let t = InviteToken::from_bytes(b);
        let s = t.encode();
        prop_assert_eq!(s.len(), 43);
        prop_assert_eq!(InviteToken::decode(&s).unwrap(), t);
    }

    #[test]
    fn decode_never_panics(s in any::<String>(), s43 in "[A-Za-z0-9_=+/-]{40,46}") {
        let _ = InviteToken::decode(&s);
        let _ = InviteToken::decode(&s43);
    }

    #[test]
    fn hash_is_deterministic_and_separates(a in any::<[u8; 32]>(), b in any::<[u8; 32]>()) {
        let (ta, tb) = (InviteToken::from_bytes(a), InviteToken::from_bytes(b));
        prop_assert_eq!(ta.hash(), InviteToken::from_bytes(a).hash());
        prop_assert_eq!(ta.hash() == tb.hash(), a == b);
    }

    #[test]
    fn accept_iff_pending_unexpired_and_email_matches(
        local in "[a-z0-9._+-]{1,20}", dom in "[a-z0-9-]{1,10}\\.[a-z]{2,5}",
        flags in prop::collection::vec(any::<bool>(), 1..8),
        l in "[ \t\n]{0,3}", r in "[ \t\n]{0,3}",
        other in "[a-z0-9._+-]{1,20}",
        delta in -5i64..5, accepted in any::<bool>(), use_other in any::<bool>(),
    ) {
        let email = format!("{local}@{dom}");
        let mut i = invite(&email, Duration::seconds(delta));
        if accepted { i.status = InviteStatus::Accepted; i.email = None; }
        let caller_raw = if use_other { format!("{other}@{dom}") } else { mangle(&email, &flags, &l, &r) };
        let matches = caller_raw.trim().eq_ignore_ascii_case(&email);
        let got = decide_accept(&i, T0, Some(&verified(&caller_raw)));
        prop_assert_eq!(got.is_ok(), !accepted && delta > 0 && matches);
    }

    #[test]
    fn accepted_and_expired_are_terminal(
        delta in -100i64..100, later in 0i64..1000, accepted in any::<bool>(),
        caller in "[a-z]{1,5}@[a-z]{1,5}\\.test",
    ) {
        let mut i = invite("x@y.test", Duration::seconds(delta));
        if accepted { i.status = InviteStatus::Accepted; i.email = None; }
        let t = T0 + Duration::seconds(later);
        let (s0, s1) = (i.state(T0), i.state(t));
        if accepted { prop_assert_eq!((s0, s1), (InviteState::Accepted, InviteState::Accepted)); }
        if s0 == InviteState::Expired { prop_assert_eq!(s1, InviteState::Expired); }
        if s1 != InviteState::Pending {
            // Terminal: no caller, not even the invited address, gets in.
            prop_assert!(decide_accept(&i, t, Some(&verified("x@y.test"))).is_err());
            prop_assert!(decide_accept(&i, t, Some(&verified(&caller))).is_err());
        }
    }
}
