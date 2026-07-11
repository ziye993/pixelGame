mod config;
mod map;
mod models;
mod protocol;
mod room;
mod routes;
mod settings;
mod ws;

use std::sync::{Arc, RwLock};

use config::{AppConfig, AppState};
use map::MapState;
use room::RoomManager;
use settings::{load_all_gameplay, load_game_client_config};
use tracing_subscriber::{layer::SubscriberExt, util::SubscriberInitExt};

#[tokio::main]
async fn main() {
    tracing_subscriber::registry()
        .with(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "pixel_game_server=info,tower_http=info".into()),
        )
        .with(tracing_subscriber::fmt::layer())
        .init();

    let cfg = AppConfig::from_env();
    tracing::info!("Assets root: {}", cfg.assets_root.display());

    let gameplay = Arc::new(load_all_gameplay(&cfg.assets_root));
    let game_client_config = Arc::new(
        load_game_client_config(&cfg.assets_root.join("config/game.json")).unwrap_or_else(|e| {
            tracing::warn!("Failed to load game.json: {}", e);
            serde_json::json!({})
        }),
    );
    let editor_config = Arc::new(
        load_game_client_config(&cfg.assets_root.join("config/editor.json")).unwrap_or_else(|e| {
            tracing::warn!("Failed to load editor.json: {}", e);
            serde_json::json!({})
        }),
    );

    // 启动只加载 colors；具体地图按 mapId 进房时再加载
    let map_state: Arc<RwLock<Arc<MapState>>> = Arc::new(RwLock::new(Arc::new(
        MapState::colors_only(&cfg.assets_root, gameplay.clone()),
    )));

    let catalog_path =
        map::catalog::catalog_path(&cfg.assets_root, &gameplay.maps_catalog);
    match map::catalog::load_catalog(&catalog_path) {
        Ok(cat) => tracing::info!("Maps catalog: {} entries", cat.maps.len()),
        Err(e) => tracing::warn!("Failed to read maps catalog: {}", e),
    }

    let room_manager = Arc::new(RoomManager::new(
        map_state.clone(),
        cfg.assets_root.clone(),
        cfg.room_config(),
        gameplay.clone(),
    ));
    let app_state = AppState {
        map_state: map_state.clone(),
        room_manager,
        assets_root: cfg.assets_root.clone(),
        gameplay,
        game_client_config,
        editor_config,
    };

    let app = routes::create_router(app_state);
    let addr = format!("0.0.0.0:{}", cfg.port);
    let listener = tokio::net::TcpListener::bind(&addr)
        .await
        .expect("failed to bind");
    tracing::info!("Listening on http://127.0.0.1:{} (HTTP + WS)", cfg.port);
    axum::serve(listener, app).await.expect("server error");
}
