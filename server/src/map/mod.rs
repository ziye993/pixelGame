pub mod catalog;
pub mod loader;

use std::path::PathBuf;
use std::sync::Arc;

use crate::models::{ColorDef, ColorsConfig, MapInfo};

pub use loader::LoadedColors;

use crate::settings::GameplaySettings;

#[derive(Clone)]
pub struct MapState {
    pub info: MapInfo,
    pub colors: Arc<Vec<ColorDef>>,
    pub colors_config: Arc<ColorsConfig>,
    #[allow(dead_code)]
    pub static_grid: Arc<Vec<u8>>,
    #[allow(dead_code)]
    pub collision_grid: Arc<Vec<bool>>,
    pub map_loaded: bool,
    pub ground_tile_name: String,
}

impl MapState {
    /// 仅加载 colors，不绑定具体地图（启动时 / 无图时）
    pub fn colors_only(assets_root: &PathBuf, gameplay: Arc<GameplaySettings>) -> Self {
        let colors_path = assets_root.join("config/colors.json");
        let loaded_colors = loader::load_colors_config(&colors_path).unwrap_or_else(|e| {
            tracing::warn!("Failed to load colors.json: {}", e);
            LoadedColors {
                config: ColorsConfig {
                    players: Default::default(),
                    tiles: Vec::new(),
                },
                tiles: Vec::new(),
            }
        });
        Self {
            info: MapInfo {
                width: 0,
                height: 0,
                tile_count: 0,
                map_url: String::new(),
                map_id: None,
                error: Some("未指定地图；请从选地图页进入".to_string()),
            },
            colors: Arc::new(loaded_colors.tiles),
            colors_config: Arc::new(loaded_colors.config),
            static_grid: Arc::new(Vec::new()),
            collision_grid: Arc::new(Vec::new()),
            map_loaded: false,
            ground_tile_name: gameplay.map.ground_tile_name.clone(),
        }
    }

    pub fn empty(
        colors: Vec<ColorDef>,
        colors_config: ColorsConfig,
        map_id: &str,
        map_filename: &str,
        ground_tile_name: String,
        error: String,
    ) -> Self {
        Self {
            info: MapInfo {
                width: 0,
                height: 0,
                tile_count: 0,
                map_url: format!("/assets/maps/{}", map_filename),
                map_id: Some(map_id.to_string()),
                error: Some(error),
            },
            colors: Arc::new(colors),
            colors_config: Arc::new(colors_config),
            static_grid: Arc::new(Vec::new()),
            collision_grid: Arc::new(Vec::new()),
            map_loaded: false,
            ground_tile_name,
        }
    }
}

/// 按目录条目加载指定地图 PNG。
pub fn load_map_by_entry(
    assets_root: &PathBuf,
    entry: &crate::models::MapCatalogEntry,
    gameplay: Arc<GameplaySettings>,
    shared_colors: Option<(Arc<Vec<ColorDef>>, Arc<ColorsConfig>)>,
) -> MapState {
    let colors_path = assets_root.join("config/colors.json");
    let (colors, colors_config) = if let Some((c, cfg)) = shared_colors {
        (c, cfg)
    } else {
        let loaded = loader::load_colors_config(&colors_path).unwrap_or_else(|e| {
            tracing::warn!("Failed to load colors.json: {}", e);
            LoadedColors {
                config: ColorsConfig {
                    players: Default::default(),
                    tiles: Vec::new(),
                },
                tiles: Vec::new(),
            }
        });
        (Arc::new(loaded.tiles), Arc::new(loaded.config))
    };

    let maps_dir = catalog::maps_dir(assets_root, &gameplay.maps_catalog);
    let map_path = maps_dir.join(&entry.filename);
    if !map_path.exists() {
        tracing::warn!("Map file not found: {}", map_path.display());
        return MapState::empty(
            (*colors).clone(),
            (*colors_config).clone(),
            &entry.id,
            &entry.filename,
            gameplay.map.ground_tile_name.clone(),
            format!("地图文件不存在: {}", entry.filename),
        );
    }

    match loader::load_map(&map_path, &colors_path, &gameplay.map) {
        Ok(loaded) => {
            let tile_count = loaded.width as u64 * loaded.height as u64;
            MapState {
                info: MapInfo {
                    width: loaded.width,
                    height: loaded.height,
                    tile_count,
                    map_url: format!("/assets/maps/{}", entry.filename),
                    map_id: Some(entry.id.clone()),
                    error: None,
                },
                colors: Arc::new(loaded.colors),
                colors_config,
                static_grid: Arc::new(loaded.static_grid),
                collision_grid: Arc::new(loaded.collision_grid),
                map_loaded: true,
                ground_tile_name: gameplay.map.ground_tile_name.clone(),
            }
        }
        Err(e) => {
            tracing::error!("Failed to load map {}: {}", entry.id, e);
            MapState::empty(
                (*colors).clone(),
                (*colors_config).clone(),
                &entry.id,
                &entry.filename,
                gameplay.map.ground_tile_name.clone(),
                format!("加载地图失败: {}", e),
            )
        }
    }
}
