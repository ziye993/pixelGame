use std::collections::HashMap;
use std::path::Path;

use serde::{Deserialize, Serialize};

use crate::map::loader;

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DeploymentSettings {
    #[serde(default = "default_port")]
    pub port: u16,
    /// 已废弃：房间按 mapId 加载；保留字段以免旧配置反序列化失败
    #[allow(dead_code)]
    #[serde(default = "default_map_filename")]
    pub map_filename: String,
    #[serde(default = "default_tick_rate_hz")]
    pub tick_rate_hz: u32,
    #[serde(default = "default_room_ttl_sec")]
    pub room_ttl_sec: u64,
    #[serde(default = "default_max_players_per_room")]
    pub max_players_per_room: usize,
}

fn default_port() -> u16 {
    8080
}
fn default_map_filename() -> String {
    "default.png".to_string()
}
fn default_tick_rate_hz() -> u32 {
    20
}
fn default_room_ttl_sec() -> u64 {
    300
}
fn default_max_players_per_room() -> usize {
    32
}

impl Default for DeploymentSettings {
    fn default() -> Self {
        Self {
            port: default_port(),
            map_filename: default_map_filename(),
            tick_rate_hz: default_tick_rate_hz(),
            room_ttl_sec: default_room_ttl_sec(),
            max_players_per_room: default_max_players_per_room(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MapsCatalogSettings {
    #[serde(default = "default_catalog_path")]
    pub catalog_path: String,
    #[serde(default = "default_maps_dir")]
    pub maps_dir: String,
    #[serde(default = "default_allowed_sizes")]
    pub allowed_sizes: Vec<u32>,
    #[serde(default = "default_border_wall_tile_name")]
    pub border_wall_tile_name: String,
    #[serde(default = "default_max_id_length")]
    pub max_id_length: usize,
    #[serde(default = "default_max_name_length")]
    pub max_name_length: usize,
    #[serde(default = "default_auto_id_prefix")]
    pub auto_id_prefix: String,
    #[serde(default = "default_max_upload_bytes")]
    pub max_upload_bytes: usize,
}

fn default_catalog_path() -> String {
    "config/maps.json".to_string()
}
fn default_maps_dir() -> String {
    "maps".to_string()
}
fn default_allowed_sizes() -> Vec<u32> {
    vec![100, 300, 500, 1000]
}
fn default_border_wall_tile_name() -> String {
    "墙".to_string()
}
fn default_max_id_length() -> usize {
    64
}
fn default_max_name_length() -> usize {
    32
}
fn default_auto_id_prefix() -> String {
    "map_".to_string()
}
fn default_max_upload_bytes() -> usize {
    32 * 1024 * 1024
}

impl Default for MapsCatalogSettings {
    fn default() -> Self {
        Self {
            catalog_path: default_catalog_path(),
            maps_dir: default_maps_dir(),
            allowed_sizes: default_allowed_sizes(),
            border_wall_tile_name: default_border_wall_tile_name(),
            max_id_length: default_max_id_length(),
            max_name_length: default_max_name_length(),
            auto_id_prefix: default_auto_id_prefix(),
            max_upload_bytes: default_max_upload_bytes(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlayerSettings {
    #[serde(default = "default_initial_hp")]
    pub initial_hp: i32,
    #[serde(default = "default_max_hp")]
    pub max_hp: i32,
    #[serde(default)]
    pub initial_gold: u32,
    #[serde(default)]
    pub initial_food: u32,
    #[serde(default = "default_weapon_id")]
    pub default_weapon_id: String,
    #[serde(default = "default_spawn_search_max_radius")]
    pub spawn_search_max_radius: usize,
}

fn default_initial_hp() -> i32 {
    100
}
fn default_max_hp() -> i32 {
    100
}
fn default_weapon_id() -> String {
    "knife".to_string()
}
fn default_spawn_search_max_radius() -> usize {
    256
}

impl Default for PlayerSettings {
    fn default() -> Self {
        Self {
            initial_hp: default_initial_hp(),
            max_hp: default_max_hp(),
            initial_gold: 0,
            initial_food: 0,
            default_weapon_id: default_weapon_id(),
            spawn_search_max_radius: default_spawn_search_max_radius(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MovementSettings {
    #[serde(default = "default_movement_speed")]
    pub speed: f32,
    #[serde(default = "default_collision_radius")]
    pub collision_radius: f32,
    #[serde(default = "default_corner_margin")]
    pub corner_margin: f32,
}

fn default_movement_speed() -> f32 {
    5.0
}
fn default_collision_radius() -> f32 {
    0.4
}
fn default_corner_margin() -> f32 {
    0.35
}

impl Default for MovementSettings {
    fn default() -> Self {
        Self {
            speed: default_movement_speed(),
            collision_radius: default_collision_radius(),
            corner_margin: default_corner_margin(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SpawnSettings {
    #[serde(default = "default_spawn_countdown_sec")]
    pub countdown_sec: f32,
    #[serde(default = "default_spawn_invincible_ms")]
    pub invincible_ms: u64,
    #[serde(default = "default_spawn_damage_multiplier")]
    pub damage_multiplier: f32,
}

fn default_spawn_countdown_sec() -> f32 {
    3.0
}
fn default_spawn_invincible_ms() -> u64 {
    3000
}
fn default_spawn_damage_multiplier() -> f32 {
    0.3
}

impl Default for SpawnSettings {
    fn default() -> Self {
        Self {
            countdown_sec: default_spawn_countdown_sec(),
            invincible_ms: default_spawn_invincible_ms(),
            damage_multiplier: default_spawn_damage_multiplier(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CombatSettings {
    #[serde(default = "default_bullet_hit_radius")]
    pub bullet_hit_radius: f32,
    #[serde(default = "default_bullet_substeps")]
    pub bullet_substeps: u32,
    #[serde(default = "default_melee_half_angle")]
    pub melee_half_angle: f32,
}

fn default_bullet_hit_radius() -> f32 {
    0.5
}
fn default_bullet_substeps() -> u32 {
    4
}
fn default_melee_half_angle() -> f32 {
    0.9
}

impl Default for CombatSettings {
    fn default() -> Self {
        Self {
            bullet_hit_radius: default_bullet_hit_radius(),
            bullet_substeps: default_bullet_substeps(),
            melee_half_angle: default_melee_half_angle(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FoodConsumableSettings {
    #[serde(default = "default_food_heal")]
    pub heal_amount: i32,
    #[serde(default = "default_food_speed_mult")]
    pub speed_mult: f32,
    #[serde(default = "default_food_duration_ms")]
    pub duration_ms: u64,
}

fn default_food_heal() -> i32 {
    20
}
fn default_food_speed_mult() -> f32 {
    1.4
}
fn default_food_duration_ms() -> u64 {
    20_000
}

impl Default for FoodConsumableSettings {
    fn default() -> Self {
        Self {
            heal_amount: default_food_heal(),
            speed_mult: default_food_speed_mult(),
            duration_ms: default_food_duration_ms(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ConsumablesSettings {
    #[serde(default)]
    pub food: FoodConsumableSettings,
}

impl Default for ConsumablesSettings {
    fn default() -> Self {
        Self {
            food: FoodConsumableSettings::default(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PickupSettings {
    #[serde(default = "default_pickup_radius")]
    pub radius: f32,
    #[serde(default = "default_drop_offset_spread")]
    pub drop_offset_spread: f32,
    /// 掉落后多少毫秒内不可拾取（避免贴身击毁瞬间吸走、看不见掉落）
    #[serde(default = "default_pickup_grace_ms")]
    pub pickup_grace_ms: u64,
}

fn default_pickup_radius() -> f32 {
    1.5
}
fn default_drop_offset_spread() -> f32 {
    0.4
}
fn default_pickup_grace_ms() -> u64 {
    500
}

impl Default for PickupSettings {
    fn default() -> Self {
        Self {
            radius: default_pickup_radius(),
            drop_offset_spread: default_drop_offset_spread(),
            pickup_grace_ms: default_pickup_grace_ms(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MapLoadSettings {
    #[serde(default = "default_alpha_ground_threshold")]
    pub alpha_ground_threshold: u8,
    #[serde(default = "default_ground_tile_name")]
    pub ground_tile_name: String,
    #[serde(default = "default_reserved_colors")]
    pub reserved_colors: Vec<String>,
}

fn default_alpha_ground_threshold() -> u8 {
    128
}
fn default_ground_tile_name() -> String {
    "空地".to_string()
}
fn default_reserved_colors() -> Vec<String> {
    vec![
        "#00FF00".to_string(),
        "#FFFF00".to_string(),
        "#FF0000".to_string(),
        "#FF4466".to_string(),
        "#FF5566".to_string(),
    ]
}

impl Default for MapLoadSettings {
    fn default() -> Self {
        Self {
            alpha_ground_threshold: default_alpha_ground_threshold(),
            ground_tile_name: default_ground_tile_name(),
            reserved_colors: default_reserved_colors(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopCountBySide {
    pub side: u32,
    pub count: u32,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopGameplaySettings {
    #[serde(default = "default_shop_still_sec")]
    pub still_sec: f32,
    /// 静置后按 P 的引导秒数；缺省回退 channel_sec
    #[serde(default = "default_shop_still_channel_sec")]
    pub still_channel_sec: f32,
    /// 兼容旧配置
    #[serde(default = "default_shop_channel_sec")]
    pub channel_sec: f32,
    #[serde(default = "default_shop_door_channel_sec")]
    pub door_channel_sec: f32,
    #[serde(default = "default_shop_door_radius")]
    pub door_interact_radius: f32,
    #[serde(default = "default_shop_still_eps")]
    pub still_move_epsilon: f32,
    #[serde(default = "default_shop_area_ratio")]
    pub area_ratio: f32,
    #[serde(default = "default_shop_occupancy_ratio")]
    pub occupancy_ratio: f32,
    #[serde(default = "default_shop_min_side")]
    pub min_side: u32,
    #[serde(default = "default_shop_max_side")]
    pub max_side: u32,
    #[serde(default = "default_shop_count_by_side")]
    pub count_by_side: Vec<ShopCountBySide>,
}

fn default_shop_still_sec() -> f32 {
    3.0
}
fn default_shop_still_channel_sec() -> f32 {
    3.0
}
fn default_shop_channel_sec() -> f32 {
    3.0
}
fn default_shop_door_channel_sec() -> f32 {
    1.0
}
fn default_shop_door_radius() -> f32 {
    1.5
}
fn default_shop_still_eps() -> f32 {
    0.01
}
fn default_shop_area_ratio() -> f32 {
    0.05
}
fn default_shop_occupancy_ratio() -> f32 {
    0.5
}
fn default_shop_min_side() -> u32 {
    8
}
fn default_shop_max_side() -> u32 {
    256
}
fn default_shop_count_by_side() -> Vec<ShopCountBySide> {
    vec![
        ShopCountBySide { side: 100, count: 1 },
        ShopCountBySide { side: 300, count: 1 },
        ShopCountBySide { side: 500, count: 2 },
        ShopCountBySide { side: 1000, count: 2 },
    ]
}

impl ShopGameplaySettings {
    pub fn still_channel_sec_effective(&self) -> f32 {
        if self.still_channel_sec > 0.0 {
            self.still_channel_sec
        } else {
            self.channel_sec
        }
    }
}

impl Default for ShopGameplaySettings {
    fn default() -> Self {
        Self {
            still_sec: default_shop_still_sec(),
            still_channel_sec: default_shop_still_channel_sec(),
            channel_sec: default_shop_channel_sec(),
            door_channel_sec: default_shop_door_channel_sec(),
            door_interact_radius: default_shop_door_radius(),
            still_move_epsilon: default_shop_still_eps(),
            area_ratio: default_shop_area_ratio(),
            occupancy_ratio: default_shop_occupancy_ratio(),
            min_side: default_shop_min_side(),
            max_side: default_shop_max_side(),
            count_by_side: default_shop_count_by_side(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RoomExtraSettings {
    #[serde(default = "default_broadcast_channel_size")]
    pub broadcast_channel_size: usize,
}

fn default_broadcast_channel_size() -> usize {
    256
}

impl Default for RoomExtraSettings {
    fn default() -> Self {
        Self {
            broadcast_channel_size: default_broadcast_channel_size(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ServerConfigFile {
    #[serde(default)]
    pub deployment: DeploymentSettings,
    #[serde(default)]
    pub maps_catalog: MapsCatalogSettings,
    #[serde(default)]
    pub player: PlayerSettings,
    #[serde(default)]
    pub spawn: SpawnSettings,
    #[serde(default)]
    pub movement: MovementSettings,
    #[serde(default)]
    pub combat: CombatSettings,
    #[serde(default)]
    pub pickup: PickupSettings,
    #[serde(default)]
    pub consumables: ConsumablesSettings,
    #[serde(default)]
    pub shop: ShopGameplaySettings,
    #[serde(default)]
    pub map: MapLoadSettings,
    #[serde(default)]
    pub room: RoomExtraSettings,
}

impl Default for ServerConfigFile {
    fn default() -> Self {
        Self {
            deployment: DeploymentSettings::default(),
            maps_catalog: MapsCatalogSettings::default(),
            player: PlayerSettings::default(),
            spawn: SpawnSettings::default(),
            movement: MovementSettings::default(),
            combat: CombatSettings::default(),
            pickup: PickupSettings::default(),
            consumables: ConsumablesSettings::default(),
            shop: ShopGameplaySettings::default(),
            map: MapLoadSettings::default(),
            room: RoomExtraSettings::default(),
        }
    }
}

#[derive(Debug, Clone)]
pub struct GameplaySettings {
    pub player: PlayerSettings,
    pub spawn: SpawnSettings,
    pub movement: MovementSettings,
    pub combat: CombatSettings,
    pub pickup: PickupSettings,
    pub consumables: ConsumablesSettings,
    pub shop: ShopGameplaySettings,
    pub map: MapLoadSettings,
    pub room: RoomExtraSettings,
    pub maps_catalog: MapsCatalogSettings,
    pub weapons: HashMap<String, WeaponDef>,
    pub shop_catalog: crate::models::ShopCatalog,
}

impl GameplaySettings {
    pub fn from_server_file(
        server: &ServerConfigFile,
        weapons: Vec<WeaponDef>,
        shop_catalog: crate::models::ShopCatalog,
    ) -> Self {
        let weapons_map: HashMap<String, WeaponDef> =
            weapons.into_iter().map(|w| (w.id.clone(), w)).collect();
        Self {
            player: server.player.clone(),
            spawn: server.spawn.clone(),
            movement: server.movement.clone(),
            combat: server.combat.clone(),
            pickup: server.pickup.clone(),
            consumables: server.consumables.clone(),
            shop: server.shop.clone(),
            map: server.map.clone(),
            room: server.room.clone(),
            maps_catalog: server.maps_catalog.clone(),
            weapons: weapons_map,
            shop_catalog,
        }
    }

    pub fn weapon(&self, id: &str) -> Option<&WeaponDef> {
        self.weapons.get(id)
    }

    pub fn default_weapon(&self) -> Option<&WeaponDef> {
        self.weapon(&self.player.default_weapon_id)
    }
}

pub fn load_server_config(path: &Path) -> Result<ServerConfigFile, String> {
    loader::load_json(path)
}

pub fn load_weapons(path: &Path) -> Result<Vec<WeaponDef>, String> {
    loader::load_json(path)
}

pub fn load_game_client_config(path: &Path) -> Result<serde_json::Value, String> {
    let raw = loader::read_json_file(path)?;
    serde_json::from_str(&raw).map_err(|e| e.to_string())
}

#[derive(Debug, Clone, Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct WeaponDef {
    pub id: String,
    pub name: String,
    #[serde(rename = "type")]
    pub weapon_type: String,
    pub damage: i32,
    pub range: f32,
    pub fire_rate: f32,
    #[serde(default)]
    pub bullet_speed: f32,
    #[serde(default)]
    pub supports_hold: bool,
    #[serde(default)]
    pub magazine_size: u32,
    #[serde(default = "default_reload_sec")]
    pub reload_sec: f32,
    #[serde(default)]
    pub ammo_grant: u32,
    #[serde(default)]
    pub melee_range: f32,
}

fn default_reload_sec() -> f32 {
    2.0
}

impl WeaponDef {
    pub fn bullet_speed(&self) -> f32 {
        if self.bullet_speed > 0.0 {
            self.bullet_speed
        } else {
            14.0
        }
    }

    pub fn is_melee(&self) -> bool {
        self.weapon_type.eq_ignore_ascii_case("melee")
    }

    pub fn melee_range_effective(&self) -> f32 {
        if self.melee_range > 0.0 {
            self.melee_range
        } else {
            self.range
        }
    }

    pub fn magazine_size_effective(&self) -> u32 {
        if self.magazine_size > 0 {
            self.magazine_size
        } else {
            12
        }
    }
}

pub fn load_all_gameplay(assets_root: &Path) -> GameplaySettings {
    let server_path = assets_root.join("config/server.json");
    let server = load_server_config(&server_path).unwrap_or_else(|e| {
        tracing::warn!("Failed to load server.json ({}), using defaults", e);
        ServerConfigFile::default()
    });

    let weapons_path = assets_root.join("config/weapons.json");
    let weapons = load_weapons(&weapons_path).unwrap_or_else(|e| {
        tracing::warn!("Failed to load weapons.json ({}), using defaults", e);
        vec![
            WeaponDef {
                id: "knife".to_string(),
                name: "刀".to_string(),
                weapon_type: "melee".to_string(),
                damage: 1,
                range: 1.5,
                fire_rate: 4.0,
                bullet_speed: 0.0,
                supports_hold: false,
                magazine_size: 0,
                reload_sec: 0.0,
                ammo_grant: 0,
                melee_range: 1.5,
            },
            WeaponDef {
                id: "pistol".to_string(),
                name: "手枪".to_string(),
                weapon_type: "ranged".to_string(),
                damage: 10,
                range: 16.0,
                fire_rate: 6.0,
                bullet_speed: 14.0,
                supports_hold: false,
                magazine_size: 12,
                reload_sec: 2.0,
                ammo_grant: 90,
                melee_range: 0.0,
            },
        ]
    });

    let shop_path = assets_root.join("config/shop.json");
    let shop_catalog = loader::load_json::<crate::models::ShopCatalog>(&shop_path).unwrap_or_else(|e| {
        tracing::warn!("Failed to load shop.json ({}), using empty", e);
        crate::models::ShopCatalog::default()
    });

    GameplaySettings::from_server_file(&server, weapons, shop_catalog)
}
