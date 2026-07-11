use axum::extract::State;
use axum::routing::get;
use axum::{Json, Router};

use crate::config::AppState;
use crate::settings::WeaponDef;

async fn game_config(State(state): State<AppState>) -> Json<serde_json::Value> {
    Json((*state.game_client_config).clone())
}

async fn editor_config(State(state): State<AppState>) -> Json<serde_json::Value> {
    Json((*state.editor_config).clone())
}

async fn weapons_list(State(state): State<AppState>) -> Json<Vec<WeaponDef>> {
    Json(state.gameplay.weapons.values().cloned().collect())
}

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/api/config/game", get(game_config))
        .route("/api/config/editor", get(editor_config))
        .route("/api/weapons", get(weapons_list))
}
