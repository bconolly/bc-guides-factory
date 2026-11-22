// ---
// id: rust-axum-handler-apperror
// kind: template
// framework: [axum, tokio, thiserror]
// title: axum JSON handler with AppError that maps to status codes
// when_to_use: Writing an axum route that takes Path/Json extractors and shared State and returns Result<Json<T>, AppError>, where AppError implements IntoResponse so errors become JSON bodies with the right HTTP status (404, 400, 500).
// deps: {axum: "0.8", tokio: "1", thiserror: "2", anyhow: "1", serde: "1"}
// ---
use std::{collections::HashMap, sync::Arc};

use axum::{
    extract::{Path, State},
    http::StatusCode,
    response::{IntoResponse, Response},
    routing::{get, post},
    Json, Router,
};
use serde::{Deserialize, Serialize};
use tokio::sync::RwLock;

#[derive(Debug, thiserror::Error)]
pub enum AppError {
    #[error("not found: {0}")]
    NotFound(String),
    #[error("invalid input: {0}")]
    BadRequest(String),
    #[error(transparent)]
    Internal(#[from] anyhow::Error),
}

#[derive(Serialize)]
struct ErrorBody {
    error: String,
}

impl IntoResponse for AppError {
    fn into_response(self) -> Response {
        let (status, message) = match &self {
            AppError::NotFound(_) => (StatusCode::NOT_FOUND, self.to_string()),
            AppError::BadRequest(_) => (StatusCode::BAD_REQUEST, self.to_string()),
            // Log the detail, never leak it to the client.
            AppError::Internal(e) => {
                eprintln!("internal error: {e:#}");
                (StatusCode::INTERNAL_SERVER_ERROR, "internal error".to_string())
            }
        };
        (status, Json(ErrorBody { error: message })).into_response()
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
pub struct User {
    pub id: u64,
    pub name: String,
}

#[derive(Deserialize)]
pub struct CreateUser {
    pub name: String,
}

#[derive(Clone, Default)]
pub struct AppState {
    users: Arc<RwLock<HashMap<u64, User>>>,
}

async fn get_user(
    State(state): State<AppState>,
    Path(id): Path<u64>,
) -> Result<Json<User>, AppError> {
    let users = state.users.read().await;
    let user = users.get(&id).cloned().ok_or_else(|| AppError::NotFound(format!("user {id}")))?;
    Ok(Json(user))
}

async fn create_user(
    State(state): State<AppState>,
    Json(body): Json<CreateUser>,
) -> Result<(StatusCode, Json<User>), AppError> {
    let name = body.name.trim();
    if name.is_empty() {
        return Err(AppError::BadRequest("name must not be empty".into()));
    }
    let mut users = state.users.write().await;
    let id = users.len() as u64 + 1;
    let user = User { id, name: name.to_string() };
    users.insert(id, user.clone());
    Ok((StatusCode::CREATED, Json(user)))
}

pub fn router(state: AppState) -> Router {
    // axum 0.8 path syntax: {id}, not :id
    Router::new()
        .route("/users", post(create_user))
        .route("/users/{id}", get(get_user))
        .with_state(state)
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::body::Body;
    use axum::http::Request;
    use http_body_util::BodyExt;
    use tower::ServiceExt; // for oneshot

    async fn send(app: Router, req: Request<Body>) -> (StatusCode, serde_json::Value) {
        let res = app.oneshot(req).await.unwrap();
        let status = res.status();
        let bytes = res.into_body().collect().await.unwrap().to_bytes();
        (status, serde_json::from_slice(&bytes).unwrap_or(serde_json::Value::Null))
    }

    fn post_json(uri: &str, body: serde_json::Value) -> Request<Body> {
        Request::post(uri)
            .header("content-type", "application/json")
            .body(Body::from(body.to_string()))
            .unwrap()
    }

    #[tokio::test]
    async fn create_then_get() {
        let app = router(AppState::default());
        let (status, body) = send(app.clone(), post_json("/users", serde_json::json!({"name": "Ada"}))).await;
        assert_eq!(status, StatusCode::CREATED);
        assert_eq!(body["id"], 1);

        let (status, body) = send(app, Request::get("/users/1").body(Body::empty()).unwrap()).await;
        assert_eq!(status, StatusCode::OK);
        assert_eq!(body["name"], "Ada");
    }

    #[tokio::test]
    async fn missing_user_is_404_json() {
        let app = router(AppState::default());
        let (status, body) = send(app, Request::get("/users/9").body(Body::empty()).unwrap()).await;
        assert_eq!(status, StatusCode::NOT_FOUND);
        assert_eq!(body["error"], "not found: user 9");
    }

    #[tokio::test]
    async fn blank_name_is_400() {
        let app = router(AppState::default());
        let (status, _) = send(app, post_json("/users", serde_json::json!({"name": "  "}))).await;
        assert_eq!(status, StatusCode::BAD_REQUEST);
    }
}
