// ---
// id: rust-version-checked-store-compare-and-set
// kind: template
// framework: [std, pollster, d1, sqlite]
// title: Optimistic compare-and-set store - load remembers a row version, save and mark apply only if it is unchanged
// when_to_use: A scheduled job refreshes a token or setting while the owner may change the same row at the same time. The port's load remembers an opaque version (a nonce that changes on every write); save and mark_needs_reconnect run UPDATE ... WHERE version = ?, so if the owner reconnected in between the write is skipped and still returns Ok (a lost race is harmless), while connect is unconditional. Includes the SQL for D1/SQLite and an in-memory fake that shows the semantics under test.
// deps: {pollster: "0.4"}
// ---
use std::sync::Mutex;

#[derive(Debug, PartialEq, Eq)]
pub struct PortError(pub String);

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Token {
    pub secret: String,
}

/// One store value serves ONE run. `load` remembers which stored version it read;
/// `save` and `mark_needs_reconnect` then apply only if the row is still that version.
/// If the owner reconnected meanwhile, the write is skipped and returns Ok: the
/// owner's new token and cleared mark must survive a run that started before it.
/// Called before any `load`, both return an error. `connect` is unconditional (the owner's own act).
#[allow(async_fn_in_trait)]
pub trait TokenStore {
    async fn load(&self) -> Result<Option<Token>, PortError>;
    async fn save(&self, token: &Token) -> Result<(), PortError>;
    async fn connect(&self, token: &Token) -> Result<(), PortError>;
    async fn mark_needs_reconnect(&self) -> Result<(), PortError>;
}

// The D1/SQLite statements this port maps to. The version changes on every write, so
// `WHERE version = ?` is the compare-and-set; a lost race changes 0 rows.
pub const SAVE_SQL: &str = "UPDATE tokens SET secret = ?2, version = ?3 WHERE id = ?1 AND version = ?4 RETURNING version";
pub const MARK_SQL: &str = "UPDATE tokens SET needs_reconnect = 1 WHERE id = ?1 AND version = ?2";
pub const CONNECT_SQL: &str = "INSERT INTO tokens (id, secret, version, needs_reconnect) VALUES (?1, ?2, ?3, 0) \
     ON CONFLICT(id) DO UPDATE SET secret = excluded.secret, version = excluded.version, needs_reconnect = 0";

struct Row {
    secret: String,
    version: u64,
    needs_reconnect: bool,
}

/// In-memory stand-in with the same semantics as the SQL above. Doubles as a test fake.
#[derive(Default)]
pub struct MemStore {
    row: Mutex<Option<Row>>,
    loaded: Mutex<Option<u64>>,
}

impl MemStore {
    pub fn needs_reconnect(&self) -> bool {
        self.row.lock().unwrap().as_ref().is_some_and(|r| r.needs_reconnect)
    }
    pub fn secret(&self) -> Option<String> {
        self.row.lock().unwrap().as_ref().map(|r| r.secret.clone())
    }
}

impl TokenStore for MemStore {
    async fn load(&self) -> Result<Option<Token>, PortError> {
        let row = self.row.lock().unwrap();
        *self.loaded.lock().unwrap() = row.as_ref().map(|r| r.version);
        Ok(row.as_ref().map(|r| Token { secret: r.secret.clone() }))
    }

    async fn save(&self, token: &Token) -> Result<(), PortError> {
        let loaded = self.loaded.lock().unwrap().ok_or(PortError("save before load".into()))?;
        let mut row = self.row.lock().unwrap();
        if let Some(r) = row.as_mut().filter(|r| r.version == loaded) {
            r.secret = token.secret.clone();
            r.version += 1; // does NOT clear needs_reconnect: only `connect` does
        }
        Ok(()) // zero rows changed is a harmless lost race
    }

    async fn connect(&self, token: &Token) -> Result<(), PortError> {
        let mut row = self.row.lock().unwrap();
        let version = row.as_ref().map_or(1, |r| r.version + 1);
        *row = Some(Row { secret: token.secret.clone(), version, needs_reconnect: false });
        Ok(())
    }

    async fn mark_needs_reconnect(&self) -> Result<(), PortError> {
        let loaded = self.loaded.lock().unwrap().ok_or(PortError("mark before load".into()))?;
        if let Some(r) = self.row.lock().unwrap().as_mut().filter(|r| r.version == loaded) {
            r.needs_reconnect = true;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use pollster::block_on;

    fn tok(s: &str) -> Token {
        Token { secret: s.into() }
    }

    #[test]
    fn save_applies_when_the_row_is_unchanged() {
        let s = MemStore::default();
        block_on(s.connect(&tok("old"))).unwrap();
        block_on(s.load()).unwrap();
        block_on(s.save(&tok("refreshed"))).unwrap();
        assert_eq!(s.secret().as_deref(), Some("refreshed"));
    }

    #[test]
    fn a_lost_race_is_harmless_and_the_owners_token_survives() {
        let s = MemStore::default();
        block_on(s.connect(&tok("old"))).unwrap();
        block_on(s.load()).unwrap(); // the scheduled run starts...
        block_on(s.connect(&tok("owner-new"))).unwrap(); // ...the owner reconnects...
        assert_eq!(block_on(s.save(&tok("refreshed"))), Ok(())); // ...its write is skipped
        assert_eq!(s.secret().as_deref(), Some("owner-new"));
    }

    #[test]
    fn a_stale_mark_is_skipped_after_a_reconnect() {
        let s = MemStore::default();
        block_on(s.connect(&tok("old"))).unwrap();
        block_on(s.load()).unwrap();
        block_on(s.connect(&tok("owner-new"))).unwrap();
        block_on(s.mark_needs_reconnect()).unwrap();
        assert!(!s.needs_reconnect());
    }

    #[test]
    fn mark_sticks_until_connect_and_save_does_not_clear_it() {
        let s = MemStore::default();
        block_on(s.connect(&tok("old"))).unwrap();
        block_on(s.load()).unwrap();
        block_on(s.mark_needs_reconnect()).unwrap();
        assert!(s.needs_reconnect());
        block_on(s.load()).unwrap();
        block_on(s.save(&tok("refreshed"))).unwrap();
        assert!(s.needs_reconnect(), "refresh must not clear the mark");
        block_on(s.connect(&tok("owner-new"))).unwrap();
        assert!(!s.needs_reconnect());
    }

    #[test]
    fn writes_before_load_are_errors() {
        let s = MemStore::default();
        assert!(block_on(s.save(&tok("x"))).is_err());
        assert!(block_on(s.mark_needs_reconnect()).is_err());
    }
}
