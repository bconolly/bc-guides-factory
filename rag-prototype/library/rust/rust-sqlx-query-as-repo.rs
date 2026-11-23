// ---
// id: rust-sqlx-query-as-repo
// kind: snippet
// framework: [sqlx, tokio, postgres]
// title: "sqlx Postgres repository with query_as, FromRow and a #[sqlx::test] integration test"
// when_to_use: 'Writing a small data-access layer over Postgres with sqlx - insert with RETURNING, list with a filter, update and check rows_affected - plus an integration test that gets a fresh test database per test via #[sqlx::test]. Uses runtime-checked queries, so it compiles without DATABASE_URL.'
// deps: {sqlx: "0.8 (runtime-tokio, postgres, macros, migrate)", tokio: "1"}
// ---
use sqlx::PgPool;

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct Todo {
    pub id: i64,
    pub title: String,
    pub done: bool,
}

pub struct TodoRepo {
    pool: PgPool,
}

impl TodoRepo {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }

    pub async fn create(&self, title: &str) -> sqlx::Result<Todo> {
        sqlx::query_as::<_, Todo>(
            "INSERT INTO todos (title) VALUES ($1) RETURNING id, title, done",
        )
        .bind(title)
        .fetch_one(&self.pool)
        .await
    }

    pub async fn list_open(&self) -> sqlx::Result<Vec<Todo>> {
        sqlx::query_as::<_, Todo>("SELECT id, title, done FROM todos WHERE NOT done ORDER BY id")
            .fetch_all(&self.pool)
            .await
    }

    /// Returns false if no row had that id.
    pub async fn mark_done(&self, id: i64) -> sqlx::Result<bool> {
        let res = sqlx::query("UPDATE todos SET done = true WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(res.rows_affected() == 1)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // In a real crate, put this in migrations/0001_todos.sql and use
    // #[sqlx::test] (it runs ./migrations automatically).
    const SCHEMA: &str =
        "CREATE TABLE todos (id BIGSERIAL PRIMARY KEY, title TEXT NOT NULL, done BOOLEAN NOT NULL DEFAULT false)";

    // Needs DATABASE_URL pointing at a Postgres the user can create databases on.
    #[sqlx::test(migrations = false)]
    async fn create_list_and_complete(pool: PgPool) -> sqlx::Result<()> {
        sqlx::query(SCHEMA).execute(&pool).await?;
        let repo = TodoRepo::new(pool);

        let a = repo.create("write tests").await?;
        let b = repo.create("ship").await?;
        assert_eq!(repo.list_open().await?, vec![a.clone(), b.clone()]);

        assert!(repo.mark_done(a.id).await?);
        assert!(!repo.mark_done(999).await?);
        assert_eq!(repo.list_open().await?, vec![b]);
        Ok(())
    }
}
