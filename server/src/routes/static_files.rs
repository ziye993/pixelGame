use std::path::PathBuf;

use axum::Router;
use tower_http::services::ServeDir;

use crate::config::AppState;

pub fn routes(assets_root: PathBuf) -> Router<AppState> {
    Router::new().nest_service("/assets", ServeDir::new(assets_root))
}
