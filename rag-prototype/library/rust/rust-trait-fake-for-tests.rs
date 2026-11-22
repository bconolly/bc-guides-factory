// ---
// id: rust-trait-fake-for-tests
// kind: test_pattern
// framework: [std]
// title: Refactor a dependency behind a trait and test with a hand-written fake
// when_to_use: Making code that calls an external service (email, HTTP API, clock) unit-testable. Extract a trait, make the service generic over it, and in tests use a small fake that records calls in a Mutex<Vec> and can be told to fail. No mocking crate needed.
// deps: {}
// ---
pub trait Mailer {
    fn send(&self, to: &str, subject: &str) -> Result<(), String>;
}

pub struct Signup<M: Mailer> {
    mailer: M,
}

impl<M: Mailer> Signup<M> {
    pub fn new(mailer: M) -> Self {
        Self { mailer }
    }

    /// Registers a user and sends a welcome email. Mail failure is reported, not fatal.
    pub fn register(&self, email: &str) -> Result<bool, String> {
        if !email.contains('@') {
            return Err(format!("bad email {email}"));
        }
        Ok(self.mailer.send(email, "Welcome").is_ok())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;

    #[derive(Default)]
    struct FakeMailer {
        sent: Mutex<Vec<(String, String)>>,
        fail: bool,
    }

    impl Mailer for FakeMailer {
        fn send(&self, to: &str, subject: &str) -> Result<(), String> {
            self.sent.lock().unwrap().push((to.into(), subject.into()));
            if self.fail { Err("smtp down".into()) } else { Ok(()) }
        }
    }

    #[test]
    fn sends_welcome_email() {
        let svc = Signup::new(FakeMailer::default());
        assert_eq!(svc.register("a@b.co"), Ok(true));
        assert_eq!(*svc.mailer.sent.lock().unwrap(), vec![("a@b.co".into(), "Welcome".into())]);
    }

    #[test]
    fn mail_failure_is_not_fatal() {
        let svc = Signup::new(FakeMailer { fail: true, ..Default::default() });
        assert_eq!(svc.register("a@b.co"), Ok(false));
    }

    #[test]
    fn invalid_email_sends_nothing() {
        let svc = Signup::new(FakeMailer::default());
        assert!(svc.register("nope").is_err());
        assert!(svc.mailer.sent.lock().unwrap().is_empty());
    }
}
