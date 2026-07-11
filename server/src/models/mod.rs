use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ColorDef {
    pub color_key: String,
    pub name: String,
    pub destructible: bool,
    pub max_hp: u32,
    pub drop_type: String,
    pub drop_amount: u32,
    pub blocks_movement: bool,
    pub blocks_projectile: bool,
    #[serde(default = "default_opacity")]
    pub opacity: f32,
}

fn default_opacity() -> f32 {
    1.0
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlayerColors {
    #[serde(default = "default_local_color")]
    pub local: String,
    #[serde(default = "default_remote_color")]
    pub remote: String,
}

fn default_local_color() -> String {
    "#00FF00".to_string()
}

fn default_remote_color() -> String {
    "#FF0000".to_string()
}

impl Default for PlayerColors {
    fn default() -> Self {
        Self {
            local: default_local_color(),
            remote: default_remote_color(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ColorsConfig {
    #[serde(default)]
    pub players: PlayerColors,
    pub tiles: Vec<ColorDef>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopItem {
    pub id: String,
    pub name: String,
    pub description: String,
    pub price_gold: u32,
    pub effect_type: String,
    pub effect_value: u32,
    #[serde(default)]
    pub weapon_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopZone {
    pub id: String,
    pub region_index: u8,
    pub label: String,
    pub items: Vec<ShopItem>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopCatalog {
    #[serde(default)]
    pub zones: Vec<ShopZone>,
}

impl Default for ShopCatalog {
    fn default() -> Self {
        Self { zones: Vec::new() }
    }
}

#[allow(dead_code)] // M2: server-side cell typing
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CellType {
    Unknown,
    Ground,
    Wall,
    Brick,
    Grass,
    Custom(u8),
}

impl CellType {
    pub fn from_color_def(def: &ColorDef) -> Self {
        match def.name.as_str() {
            "空地" => Self::Ground,
            "墙" => Self::Wall,
            "砖块" => Self::Brick,
            "草" => Self::Grass,
            _ if !def.destructible && def.blocks_movement => Self::Wall,
            _ if def.destructible => Self::Custom(0),
            _ => Self::Ground,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MapInfo {
    pub width: u32,
    pub height: u32,
    pub tile_count: u64,
    pub map_url: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub map_id: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

/// maps.json 中的一条已发布地图
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MapCatalogEntry {
    pub id: String,
    pub name: String,
    pub width: u32,
    pub height: u32,
    pub filename: String,
    pub created_at: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MapsCatalogFile {
    #[serde(default)]
    pub maps: Vec<MapCatalogEntry>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MapListItem {
    pub id: String,
    pub name: String,
    pub width: u32,
    pub height: u32,
    pub filename: String,
    pub created_at: String,
    pub thumbnail_url: String,
    pub map_url: String,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MapListResponse {
    pub maps: Vec<MapListItem>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CreateMapRequest {
    #[serde(default)]
    pub id: Option<String>,
    #[serde(default)]
    pub name: Option<String>,
    pub width: u32,
    pub height: u32,
    /// PNG 文件的 base64（可带 data:image/png;base64, 前缀）
    pub png_base64: String,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct CreateMapResponse {
    pub ok: bool,
    pub map: MapListItem,
}

#[derive(Debug, Clone, Serialize)]
pub struct HealthResponse {
    pub ok: bool,
}

#[allow(dead_code)] // M2: structured API errors
#[derive(Debug, Clone, Serialize)]
pub struct ErrorResponse {
    pub error: String,
}
