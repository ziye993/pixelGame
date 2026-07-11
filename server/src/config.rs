use std::path::PathBuf;
use std::sync::{Arc, RwLock};

use crate::map::MapState;
use crate::room::{RoomConfig, RoomManager};
use crate::settings::{load_server_config, GameplaySettings, ServerConfigFile};

#[derive(Clone)]
pub struct AppState {
    pub map_state: Arc<RwLock<Arc<MapState>>>,
    pub room_manager: Arc<RoomManager>,
    pub assets_root: PathBuf,
    pub gameplay: Arc<GameplaySettings>,
    pub game_client_config: Arc<serde_json::Value>,
    pub editor_config: Arc<serde_json::Value>,
}

pub struct AppConfig {
    pub port: u16,
    pub assets_root: PathBuf,
    pub tick_rate_hz: u32,
    pub room_ttl_sec: u64,
    pub max_players_per_room: usize,
}

impl AppConfig {
    pub fn from_env() -> Self {
        let assets_root = std::env::var("ASSETS_ROOT")
            .map(PathBuf::from)
            .unwrap_or_else(|_| PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../assets"));

        let server_cfg = load_server_config(&assets_root.join("config/server.json")).unwrap_or_else(
            |e| {
                tracing::warn!("Failed to load server.json: {}, using defaults", e);
                ServerConfigFile::default()
            },
        );

        let port = env_u16("PORT", server_cfg.deployment.port);
        let tick_rate_hz = env_u32("TICK_RATE_HZ", server_cfg.deployment.tick_rate_hz);
        let room_ttl_sec = env_u64("ROOM_TTL_SEC", server_cfg.deployment.room_ttl_sec);
        let max_players_per_room =
            env_usize("MAX_PLAYERS_PER_ROOM", server_cfg.deployment.max_players_per_room);

        Self {
            port,
            assets_root,
            tick_rate_hz,
            room_ttl_sec,
            max_players_per_room,
        }
    }

    pub fn room_config(&self) -> RoomConfig {
        RoomConfig {
            tick_rate_hz: self.tick_rate_hz,
            room_ttl_sec: self.room_ttl_sec,
            max_players: self.max_players_per_room,
        }
    }
}

fn env_u16(key: &str, default: u16) -> u16 {
    std::env::var(key)
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(default)
}

fn env_u32(key: &str, default: u32) -> u32 {
    std::env::var(key)
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(default)
}

fn env_u64(key: &str, default: u64) -> u64 {
    std::env::var(key)
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(default)
}

fn env_usize(key: &str, default: usize) -> usize {
    std::env::var(key)
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(default)
}
