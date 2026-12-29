//! Acceptance tests for club names, email addresses, roles and authorisation.

use bt_domain::{Action, AuthError, ClubName, ClubNameError, EmailAddress, Role, authorise};
use proptest::prelude::*;

fn name_char() -> impl Strategy<Value = char> {
    any::<char>().prop_filter("not control", |c| !c.is_control())
}

#[test]
fn name_limits_are_exact() {
    assert!(ClubName::parse("").is_err());
    assert!(ClubName::parse(&"a".repeat(100)).is_ok());
    assert_eq!(
        ClubName::parse(&"a".repeat(101)),
        Err(ClubNameError::TooLong)
    );
    assert!(
        ClubName::parse(&"\u{1F6A3}".repeat(100)).is_ok(),
        "counts characters, not bytes"
    );
    assert_eq!(
        ClubName::parse("a\nb"),
        Err(ClubNameError::ControlCharacter)
    );
    assert_eq!(
        ClubName::parse("Mosman Rowing").unwrap().as_str(),
        "Mosman Rowing"
    );
}

#[test]
fn email_normalisation_rule() {
    let plain = EmailAddress::parse("coach@example.test").unwrap();
    for v in [
        "Coach@Example.TEST",
        "  coach@example.test\n",
        "\u{a0}COACH@example.test\t",
    ] {
        assert_eq!(EmailAddress::parse(v).unwrap(), plain, "{v:?}");
    }
    // Not folded: other Unicode case, plus tags, dots in the local part.
    assert_ne!(
        EmailAddress::parse("coach@example.test").unwrap(),
        EmailAddress::parse("c\u{212A}@example.test").unwrap()
    );
    assert_ne!(plain, EmailAddress::parse("coach+x@example.test").unwrap());
    assert_ne!(plain, EmailAddress::parse("co.ach@example.test").unwrap());
    for bad in [
        "",
        "   ",
        "a",
        "a@",
        "@b.test",
        "a@@b.test",
        "a@b@c.test",
        "a b@c.test",
        "a@b .test",
        "a\u{0}@b.test",
        "a@b\u{7f}.test",
    ] {
        assert!(EmailAddress::parse(bad).is_err(), "{bad:?}");
    }
    assert!(EmailAddress::parse(&format!("{}@b.test", "a".repeat(65))).is_err());
    assert!(EmailAddress::parse(&format!("a@{}.test", "b".repeat(250))).is_err());
}

#[test]
fn email_debug_is_redacted() {
    let e = EmailAddress::parse("secret@example.test").unwrap();
    assert!(!format!("{e:?}").contains("secret"));
}

#[test]
fn authorise_examples() {
    use Action::*;
    assert_eq!(authorise(None, InviteCoach), Err(AuthError::NotFound));
    assert_eq!(
        authorise(Some(Role::Coach), InviteCoach),
        Err(AuthError::Forbidden)
    );
    assert_eq!(authorise(Some(Role::ClubAdmin), InviteCoach), Ok(()));
    assert_eq!(authorise(Some(Role::Coach), ViewMembers), Ok(()));
    assert_eq!(authorise(Some(Role::ClubAdmin), ViewMembers), Ok(()));
    assert_eq!(
        (Role::ClubAdmin.as_str(), Role::Coach.as_str()),
        ("club_admin", "coach")
    );
}

proptest! {
    #[test]
    fn non_member_is_always_not_found(a in prop::sample::select(Action::ALL.to_vec())) {
        prop_assert_eq!(authorise(None, a), Err(AuthError::NotFound));
    }

    #[test]
    fn invite_only_for_admin(r in prop::sample::select(Role::ALL.to_vec())) {
        prop_assert_eq!(authorise(Some(r), Action::InviteCoach).is_ok(), r == Role::ClubAdmin);
        prop_assert!(authorise(Some(r), Action::ViewMembers).is_ok());
    }

    #[test]
    fn accepted_names_hit_every_length(v in prop::collection::vec(name_char(), 1..=100)) {
        let s: String = v.iter().collect();
        let n = ClubName::parse(&s).unwrap();
        prop_assert_eq!(n.as_str(), s.as_str());
    }

    #[test]
    fn name_matches_oracle(v in prop::collection::vec(prop_oneof![
        20 => 0x20u8..0x7f, 1 => 0u8..0x20,
    ].prop_map(char::from), 0..=120)) {
        let s: String = v.iter().collect();
        let ok = (1..=100).contains(&v.len()) && v.iter().all(|c| !c.is_control());
        prop_assert_eq!(ClubName::parse(&s).is_ok(), ok);
    }

    #[test]
    fn name_and_email_parse_never_panic(s in any::<String>()) {
        let _ = ClubName::parse(&s);
        let _ = EmailAddress::parse(&s);
    }

    #[test]
    fn email_parse_is_idempotent(local in "[a-zA-Z0-9._+-]{1,20}", dom in "[a-zA-Z0-9-]{1,10}\\.[a-z]{2,5}", pad in "[ \t]{0,3}") {
        let e = EmailAddress::parse(&format!("{pad}{local}@{dom}{pad}")).unwrap();
        prop_assert_eq!(EmailAddress::parse(e.as_str()).unwrap(), e);
    }
}
