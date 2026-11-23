// ---
// id: rust-port-trait-async-use-case
// kind: template
// framework: [std, pollster, ports-and-adapters]
// title: Use case over an async repository port, with lost-race error mapping and a fake repo in tests
// when_to_use: Domain logic that must not know its storage (D1, Postgres, R2). Define async port traits with #[allow(async_fn_in_trait)], write the use case as a generic async fn over them, map the port's error enum (SlotTaken, NotFound, Port) into one AppError, and test it with a hand-written fake repository driven by pollster::block_on. No tokio, no mocking crate.
// deps: {pollster: "0.4"}
// ---
/// Opaque storage failure from an adapter. Never put secrets in the text.
#[derive(Debug, PartialEq, Eq)]
pub struct PortError(pub String);

/// Why an insert failed. `SlotTaken` is the lost-race case: another request took
/// the slot between our check and the insert, so the repo must enforce it atomically.
#[derive(Debug, PartialEq, Eq)]
pub enum InsertError {
    SlotTaken,
    Port(PortError),
}

#[derive(Debug, PartialEq, Eq)]
pub enum AppError {
    Invalid(&'static str),
    SlotTaken { slot_at: i64 },
    Port(PortError),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Post {
    pub id: String,
    pub title: String,
    pub slot_at: i64,
}

/// Persistence port. Adapters (D1, SQL, in-memory) implement it; the use case never sees them.
#[allow(async_fn_in_trait)]
pub trait PostRepository {
    async fn all(&self) -> Result<Vec<Post>, PortError>;
    /// Must fail with `SlotTaken` if the slot is held, so two requests cannot race.
    async fn insert(&self, post: &Post) -> Result<(), InsertError>;
}

/// Validate, check the queue, insert; translate the repo's lost-race error into the domain's.
pub async fn queue_post(repo: &impl PostRepository, now: i64, post: Post) -> Result<(), AppError> {
    if post.title.trim().is_empty() {
        return Err(AppError::Invalid("title is required"));
    }
    if post.slot_at <= now {
        return Err(AppError::Invalid("slot must be in the future"));
    }
    let existing = repo.all().await.map_err(AppError::Port)?;
    if existing.iter().any(|p| p.slot_at == post.slot_at) {
        return Err(AppError::SlotTaken { slot_at: post.slot_at });
    }
    let slot_at = post.slot_at;
    repo.insert(&post).await.map_err(|e| match e {
        InsertError::SlotTaken => AppError::SlotTaken { slot_at },
        InsertError::Port(p) => AppError::Port(p),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;

    #[derive(Default)]
    struct FakeRepo {
        posts: Mutex<Vec<Post>>,
        /// Simulates a racing request: `all` shows nothing, `insert` finds the slot taken.
        race_on_insert: bool,
        fail_with: Option<PortError>,
    }

    impl PostRepository for FakeRepo {
        async fn all(&self) -> Result<Vec<Post>, PortError> {
            if let Some(e) = &self.fail_with {
                return Err(PortError(e.0.clone()));
            }
            Ok(if self.race_on_insert { vec![] } else { self.posts.lock().unwrap().clone() })
        }
        async fn insert(&self, post: &Post) -> Result<(), InsertError> {
            let mut posts = self.posts.lock().unwrap();
            if self.race_on_insert || posts.iter().any(|p| p.slot_at == post.slot_at) {
                return Err(InsertError::SlotTaken);
            }
            posts.push(post.clone());
            Ok(())
        }
    }

    fn post(id: &str, slot_at: i64) -> Post {
        Post { id: id.into(), title: "Reel".into(), slot_at }
    }

    #[test]
    fn queues_a_valid_post() {
        let repo = FakeRepo::default();
        assert_eq!(pollster::block_on(queue_post(&repo, 100, post("a", 200))), Ok(()));
        assert_eq!(repo.posts.lock().unwrap().len(), 1);
    }

    #[test]
    fn rejects_invalid_input_before_touching_storage() {
        let repo = FakeRepo { fail_with: Some(PortError("boom".into())), ..Default::default() };
        let mut p = post("a", 200);
        p.title = "  ".into();
        assert_eq!(pollster::block_on(queue_post(&repo, 100, p)), Err(AppError::Invalid("title is required")));
        assert_eq!(
            pollster::block_on(queue_post(&repo, 100, post("a", 50))),
            Err(AppError::Invalid("slot must be in the future"))
        );
    }

    #[test]
    fn taken_slot_is_reported() {
        let repo = FakeRepo::default();
        pollster::block_on(queue_post(&repo, 100, post("a", 200))).unwrap();
        assert_eq!(
            pollster::block_on(queue_post(&repo, 100, post("b", 200))),
            Err(AppError::SlotTaken { slot_at: 200 })
        );
    }

    #[test]
    fn lost_race_at_insert_maps_to_the_same_error() {
        let repo = FakeRepo { race_on_insert: true, ..Default::default() };
        assert_eq!(
            pollster::block_on(queue_post(&repo, 100, post("a", 200))),
            Err(AppError::SlotTaken { slot_at: 200 })
        );
    }

    #[test]
    fn storage_failure_is_passed_through() {
        let repo = FakeRepo { fail_with: Some(PortError("down".into())), ..Default::default() };
        assert_eq!(
            pollster::block_on(queue_post(&repo, 100, post("a", 200))),
            Err(AppError::Port(PortError("down".into())))
        );
    }
}
