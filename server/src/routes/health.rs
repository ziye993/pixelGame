use axum::routing::get;
use axum::{Json, Router};

use crate::config::AppState;
use crate::models::HealthResponse;

async fn health() -> Json<HealthResponse> {
    Json(HealthResponse { ok: true })
}

pub fn routes() -> Router<AppState> {
    Router::new().route("/health", get(health))
}
