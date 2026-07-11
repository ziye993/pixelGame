mod config;
mod health;
mod map;
mod shop;
mod static_files;

use axum::extract::DefaultBodyLimit;
use axum::Router;
use tower_http::cors::{Any, CorsLayer};
use tower_http::trace::TraceLayer;

use crate::config::AppState;
use crate::ws;

pub fn create_router(state: AppState) -> Router {
    let assets_root = state.assets_root.clone();
    let max_upload = state.gameplay.maps_catalog.max_upload_bytes;
    Router::new()
        .merge(health::routes())
        .merge(map::routes())
        .merge(shop::routes())
        .merge(config::routes())
        .merge(ws::routes())
        .merge(static_files::routes(assets_root))
        .with_state(state)
        .layer(DefaultBodyLimit::max(max_upload))
        .layer(CorsLayer::new().allow_origin(Any).allow_methods(Any).allow_headers(Any))
        .layer(TraceLayer::new_for_http())
}
