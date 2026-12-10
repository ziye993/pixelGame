//! One permanent world for the vertical slice.
//!
//! Step 06 owns knife, movement, and death. Step 07's first item adds the
//! landed guns and destructible cells. Ground drops, inventory, shops, bots,
//! and map import stay out. No armor is equipped, and satiety is absent, so
//! the attacker scale is only the spawn multiplier.

use std::collections::BTreeMap;
use std::fs::{self, File};
use std::io::{self, Seek, Write};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Instant;

use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

use crate::activity::Profession;
use crate::baked_world::BakedWorld;
use crate::interest::{ActorPose, Interest};
use crate::world::{LifePhase, TICK_RATE_HZ};
use crate::ViewPacket;

pub const MAP_SIZE: i32 = 16;
/// Half-width (tiles) of the no-fog resource view on a baked world.
const NO_FOG_BAKED_REACH: f32 = 90.0;
pub const STEP_NS: u64 = 1_000_000_000 / TICK_RATE_HZ as u64;
const SPEED: f32 = 2.5;
const CORNER_MARGIN: f32 = 0.28;
const COLLISION_RADIUS: f32 = 0.32;
const KNIFE_DAMAGE: i32 = 50;
const MELEE_RANGE: f32 = 1.5;
const MELEE_HALF_ANGLE: f32 = 0.9;
const COUNTDOWN_MS: u64 = 3_000;
const INVINCIBLE_MS: u64 = 3_000;
const DOOR_RADIUS: f32 = 1.0;
const STILL_EPSILON: f32 = 0.01;
const STILL_SEC: f32 = 3.0;
const STILL_CHANNEL_MS: u64 = 3_000;
const DOOR_CHANNEL_MS: u64 = 1_000;
const MAX_STAY_MS: u64 = 2_000_000;
const DAMAGE_MULTIPLIER: f32 = 0.3;
const KILL_GOLD: i32 = 4;
const REGEN_INTERVAL_MS: u64 = 20_000;
const BOMB_WARNING_MS: u64 = 3_000;
const REGEN_BUDGET_RATIO: f32 = 0.7;
const MIN_CLUMP: u32 = 1;
const MAX_CLUMP: u32 = 2;
const BOMB_WIDTH_DIVISOR: u32 = 1000;
const BOMB_EXTRA_MAX: u32 = 1;
const CLUMP_KEEP: f32 = 0.72;
pub(crate) const PICKUP_RADIUS: f32 = 1.5;
const DEATH_BOX_RADIUS: f32 = 8.0;
const DEATH_BOX_MAX_MS: u64 = 180_000;
const DEATH_BOX_UNATTENDED_MS: u64 = 60_000;
const PICKUP_GRACE_MS: u64 = 500;
const DROP_SPREAD: f32 = 0.4;
const INITIAL_HP: i32 = 100;
const BULLET_HIT_RADIUS: f32 = 0.5;
const BULLET_SUBSTEPS: i32 = 4;
const WEAPON_SWITCH_MS: u64 = 500;
const RNG_SEED: u64 = 0x9E37_79B9_7F4A_7C15;
const FIGHT_RANGE: f32 = 3.6;
const BOTS_ENABLED: bool = true;
const SELF_PLAY_BOTS: usize = 6;
const MAX_PLAN: usize = 24;
const BOT_THINK_SEC: f32 = 0.12;
/// Highest client skin index (three soldiers and three leaders).
const MAX_SKIN: i8 = 5;
/// Largest early arrival (ms) accepted for a client-timed shot.
const FIRE_JITTER_TOLERANCE_MS: u64 = 60;

fn no_skin() -> i8 {
    -1
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Fighter {
    pub x: f32,
    pub y: f32,
    pub aim: f32,
    pub move_x: f32,
    pub move_y: f32,
    #[serde(default, skip_serializing_if = "client_pose_disabled")]
    pub client_pose: bool,
    #[serde(default, skip_serializing_if = "elevation_is_zero")]
    pub elevation: f32,
    #[serde(default, skip_serializing_if = "climb_is_zero")]
    pub climb: i8,
    #[serde(default, skip_serializing_if = "client_pose_disabled")]
    pub running: bool,
    pub hp: i32,
    pub gold: i32,
    pub phase: LifePhase,
    pub countdown_until_ms: u64,
    pub invincible_until_ms: u64,
    pub connected: bool,
    #[serde(default)]
    pub is_bot: bool,
    /// Character skin chosen at (re)spawn; -1 keeps the client default.
    #[serde(default = "no_skin")]
    pub skin: i8,
    #[serde(default)]
    pub level: u8,
    #[serde(default)]
    pub last_think_ms: u64,
    #[serde(default = "default_melee_slot")]
    pub active_slot: u8,
    #[serde(default)]
    pub primary: String,
    #[serde(default)]
    pub secondary: String,
    #[serde(default)]
    pub ammo_in_mag: u32,
    #[serde(default)]
    pub ammo_reserve: u32,
    #[serde(default)]
    pub primary_mag: u32,
    #[serde(default)]
    pub primary_reserve: u32,
    #[serde(default)]
    pub secondary_mag: u32,
    #[serde(default)]
    pub secondary_reserve: u32,
    #[serde(default)]
    pub last_attack_ms: u64,
    #[serde(default)]
    pub reloading_until_ms: u64,
    #[serde(default)]
    pub weapon_switch_until_ms: u64,
    #[serde(default)]
    pub weapon_switch_slot: u8,
    #[serde(default)]
    pub pack: Pack,
    #[serde(default)]
    pub shop_id: String,
    #[serde(default)]
    pub inside: bool,
    #[serde(default)]
    pub channel_until_ms: u64,
    #[serde(default)]
    pub entered_ms: u64,
    #[serde(default)]
    pub return_x: f32,
    #[serde(default)]
    pub return_y: f32,
    #[serde(default)]
    pub still_since_ms: Option<u64>,
    #[serde(default)]
    pub still_ready: bool,
    #[serde(default)]
    pub activity_loadout: Option<ActivityLoadout>,
}

fn default_melee_slot() -> u8 {
    3
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct Pack {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub spare: Option<Box<CrateContents>>,
    pub grass: u32,
    pub wood: u32,
    pub apple: u32,
    pub brick: u32,
    pub iron: u32,
    pub food: u32,
    pub pie: u32,
    pub wine: u32,
    pub baked_apple: u32,
    pub head: String,
    pub body: String,
    pub satiety: i32,
    pub satiety_due_ms: u64,
    pub move_lock_until_ms: u64,
    pub use_item: String,
    pub use_required_ms: u64,
    pub use_elapsed_ms: u64,
    pub use_attack_mark: u64,
    pub apple_next_ms: u64,
    pub pie_speed_left_ms: u64,
    pub pie_heal_left_ms: u64,
    pub pie_heal_acc_ms: u64,
    pub wine_speed_left_ms: u64,
    pub wine_dot_left_ms: u64,
    pub wine_dot_acc_ms: u64,
    pub wine_melee_left_ms: u64,
    pub food_speed: f32,
    #[serde(default)]
    pub dog_suppressed: bool,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ActivityLoadout {
    pub hp: i32,
    pub active_slot: u8,
    pub primary: String,
    pub secondary: String,
    pub ammo_in_mag: u32,
    pub ammo_reserve: u32,
    pub primary_mag: u32,
    pub primary_reserve: u32,
    pub secondary_mag: u32,
    pub secondary_reserve: u32,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GroundDrop {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub contents: Option<Box<CrateContents>>,
    pub id: String,
    pub drop_type: String,
    pub amount: u32,
    pub x: f32,
    pub y: f32,
    pub tile_x: i32,
    pub tile_y: i32,
    pub spawned_at_ms: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    death_box_timer: Option<DeathBoxTimer>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
struct DeathBoxTimer {
    unattended_since_ms: Option<u64>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize, Default)]
pub struct CrateContents {
    #[serde(default, skip_serializing_if = "is_zero_revision")]
    revision: u64,
    items: BTreeMap<String, u32>,
    guns: Vec<(String, u32, u32)>,
}

fn is_zero_revision(value: &u64) -> bool { *value == 0 }

impl CrateContents {
    fn gun_index(&self, key: &str) -> Option<usize> {
        if let Some(index) = key.strip_prefix('#') {
            index.parse::<usize>().ok().filter(|i| *i < self.guns.len())
        } else {
            self.guns.iter().position(|(name, _, _)| name == key)
        }
    }

    fn stow(&mut self, player: &mut Fighter, key: &str) -> Result<(), &'static str> {
        if let Some(i) = self.gun_index(key) {
            player.pack.spare.get_or_insert_with(Default::default).guns.push(self.guns.remove(i));
        } else if key.starts_with("head_") || key.starts_with("body_") {
            let count = self.items.get_mut(key).ok_or("loot_unavailable")?;
            *count -= 1;
            if *count == 0 { self.items.remove(key); }
            *player.pack.spare.get_or_insert_with(Default::default).items.entry(key.to_owned()).or_default() += 1;
        } else {
            return self.take_selected(player, key);
        }
        player.pack.spare.as_mut().unwrap().revision += 1;
        self.revision += 1;
        Ok(())
    }

    fn take_selected(&mut self, player: &mut Fighter, key: &str) -> Result<(), &'static str> {
        if let Some(index) = self.gun_index(key) {
            let definition = weapon_by_id(&self.guns[index].0).ok_or("loot_unavailable")?;
            persist_ammo(player);
            let (weapon, mag, reserve) = if definition.slot == 2 {
                (&mut player.secondary, &mut player.secondary_mag, &mut player.secondary_reserve)
            } else {
                (&mut player.primary, &mut player.primary_mag, &mut player.primary_reserve)
            };
            let entry = &mut self.guns[index];
            std::mem::swap(weapon, &mut entry.0);
            std::mem::swap(mag, &mut entry.1);
            std::mem::swap(reserve, &mut entry.2);
            if entry.0.is_empty() { self.guns.remove(index); }
            if player.active_slot == definition.slot { player.reloading_until_ms = 0; }
            sync_ammo(player);
        } else {
            let count = self.items.remove(key).ok_or("loot_unavailable")?;
            if key.starts_with("head_") || key.starts_with("body_") {
                let equipped = if key.starts_with("head_") { &mut player.pack.head } else { &mut player.pack.body };
                let previous = std::mem::replace(equipped, key.to_owned());
                if count > 1 { self.items.insert(key.to_owned(), count - 1); }
                if !previous.is_empty() { *self.items.entry(previous).or_default() += 1; }
            } else {
                match key {
                    "pie" => player.pack.pie = player.pack.pie.saturating_add(count),
                    "wine" => player.pack.wine = player.pack.wine.saturating_add(count),
                    "baked_apple" => player.pack.baked_apple = player.pack.baked_apple.saturating_add(count),
                    _ => grant_loot(player, key, count),
                }
            }
        }
        self.revision += 1;
        Ok(())
    }
}

fn drop_inventory(player: &mut Fighter, drops: &mut Vec<GroundDrop>, next: &mut u64, now_ms: u64) {
    if player.is_bot {
        return;
    }
    let mut contents = *player.pack.spare.take().unwrap_or_default();
    contents.revision = 0;
    let pack = &mut player.pack;
    for (name, slot) in [
        ("wood", &mut pack.wood),
        ("grass", &mut pack.grass),
        ("brick", &mut pack.brick),
        ("iron", &mut pack.iron),
        ("apple", &mut pack.apple),
        ("food", &mut pack.food),
        ("pie", &mut pack.pie),
        ("wine", &mut pack.wine),
        ("baked_apple", &mut pack.baked_apple),
    ] {
        if *slot > 0 {
            contents.items.insert(name.into(), std::mem::take(slot));
        }
    }
    for slot in [&mut pack.head, &mut pack.body] {
        if !slot.is_empty() {
            *contents.items.entry(std::mem::take(slot)).or_default() += 1;
        }
    }
    if player.gold > 0 {
        contents
            .items
            .insert("gold".into(), std::mem::take(&mut player.gold) as u32);
    }
    persist_ammo(player);
    for (slot, mag, reserve) in [
        (
            &mut player.primary,
            &mut player.primary_mag,
            &mut player.primary_reserve,
        ),
        (
            &mut player.secondary,
            &mut player.secondary_mag,
            &mut player.secondary_reserve,
        ),
    ] {
        if !slot.is_empty() {
            contents.guns.push((
                std::mem::take(slot),
                std::mem::take(mag),
                std::mem::take(reserve),
            ));
        }
    }
    sync_ammo(player);
    let (x, y) = if player.inside {
        (player.return_x, player.return_y)
    } else {
        (player.x, player.y)
    };
    let serial = (*next).max(1);
    *next = serial.saturating_add(1);
    drops.push(GroundDrop {
        id: format!("box-{serial}"),
        drop_type: "deathBox".into(),
        amount: 1,
        x,
        y,
        tile_x: x.floor() as i32,
        tile_y: y.floor() as i32,
        spawned_at_ms: now_ms,
        death_box_timer: Some(DeathBoxTimer { unattended_since_ms: Some(now_ms) }),
        contents: Some(Box::new(contents)),
    });
}

#[derive(Clone, Copy)]
struct Weapon {
    id: &'static str,
    slot: u8,
    damage: i32,
    range: f32,
    melee: bool,
    fire_rate: f32,
    bullet_speed: f32,
    magazine: u32,
    reload_sec: f32,
    ammo_grant: u32,
    spread_deg: f32,
    pellets: u32,
    fan_deg: f32,
}

/// Leader 03 (client skin 4) is the only character that carries a melee
/// weapon: the hammer in slot 3. Everyone else has an empty slot 3. Training
/// bots keep their melee attack.
pub const HAMMER_SKIN: i8 = 4;

pub fn melee_weapon(fighter: &Fighter) -> &'static str {
    if fighter.is_bot || fighter.skin == HAMMER_SKIN {
        "hammer"
    } else {
        ""
    }
}

/// The weapon id in the fighter's hand; empty when the active slot is empty.
pub fn held_weapon(fighter: &Fighter) -> &str {
    match fighter.active_slot {
        1 => fighter.primary.as_str(),
        2 => fighter.secondary.as_str(),
        _ => melee_weapon(fighter),
    }
}

fn slot_empty(fighter: &Fighter, slot: u8) -> bool {
    match slot {
        1 => fighter.primary.is_empty(),
        2 => fighter.secondary.is_empty(),
        _ => melee_weapon(fighter).is_empty(),
    }
}

/// Empty hands: attacks do nothing.
const UNARMED: Weapon = Weapon {
    id: "",
    slot: 3,
    damage: 0,
    range: 0.0,
    melee: true,
    fire_rate: 4.0,
    bullet_speed: 0.0,
    magazine: 0,
    reload_sec: 0.0,
    ammo_grant: 0,
    spread_deg: 0.0,
    pellets: 1,
    fan_deg: 0.0,
};

pub fn weapon_known(id: &str) -> bool {
    weapon_by_id(id).is_some_and(|weapon| !weapon.melee)
}

/// Upper bound on per-pellet directions in one clientAttack (message size check only).
const MAX_CLIENT_SHOTS: usize = 16;

fn weapon_by_id(id: &str) -> Option<Weapon> {
    const GUNS: &[Weapon] = &[
        Weapon {
            id: "hammer",
            slot: 3,
            damage: 50,
            range: 1.5,
            melee: true,
            fire_rate: 4.0,
            bullet_speed: 0.0,
            magazine: 0,
            reload_sec: 0.0,
            ammo_grant: 0,
            spread_deg: 0.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "pistol",
            slot: 2,
            damage: 10,
            range: 40.0,
            melee: false,
            fire_rate: 1.0,
            bullet_speed: 35.0,
            magazine: 10,
            reload_sec: 0.5,
            ammo_grant: 60,
            spread_deg: 0.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "rifle",
            slot: 1,
            damage: 20,
            range: 70.0,
            melee: false,
            fire_rate: 3.333,
            bullet_speed: 63.0,
            magazine: 25,
            reload_sec: 2.0,
            ammo_grant: 100,
            spread_deg: 0.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "smg",
            slot: 1,
            damage: 5,
            range: 25.0,
            melee: false,
            fire_rate: 10.0,
            bullet_speed: 25.0,
            magazine: 40,
            reload_sec: 1.0,
            ammo_grant: 160,
            spread_deg: 10.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "sniper",
            slot: 1,
            damage: 110,
            range: 300.0,
            melee: false,
            fire_rate: 0.4,
            bullet_speed: 105.0,
            magazine: 5,
            reload_sec: 5.0,
            ammo_grant: 20,
            spread_deg: 0.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "slug_shotgun",
            slot: 1,
            damage: 200,
            range: 10.0,
            melee: false,
            fire_rate: 5.0,
            bullet_speed: 63.0,
            magazine: 2,
            reload_sec: 1.0,
            ammo_grant: 10,
            spread_deg: 0.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "shotgun",
            slot: 1,
            damage: 40,
            range: 10.0,
            melee: false,
            fire_rate: 5.0,
            bullet_speed: 63.0,
            magazine: 2,
            reload_sec: 1.0,
            ammo_grant: 10,
            spread_deg: 0.0,
            pellets: 6,
            fan_deg: 60.0,
        },
        // Planet-defense loadouts stay separate from shop weapons so an
        // activity profession never silently inherits a daily-match balance.
        Weapon {
            id: "activity_medic_smg",
            slot: 1,
            damage: 2,
            range: 8.0,
            melee: false,
            fire_rate: 2.0,
            bullet_speed: 38.0,
            magazine: 20,
            reload_sec: 2.0,
            ammo_grant: 20,
            spread_deg: 2.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "activity_heavy_gatling",
            slot: 1,
            damage: 200,
            range: 10.0,
            melee: false,
            fire_rate: 4.0,
            bullet_speed: 48.0,
            magazine: 80,
            reload_sec: 4.0,
            ammo_grant: u32::MAX / 2,
            spread_deg: 2.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "activity_technician_grenade",
            slot: 1,
            damage: 250,
            range: 12.0,
            melee: false,
            fire_rate: 1.0,
            bullet_speed: 30.0,
            magazine: 6,
            reload_sec: 3.0,
            ammo_grant: 6,
            spread_deg: 0.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "activity_engineer_laser",
            slot: 1,
            damage: 20,
            range: 12.0,
            melee: false,
            fire_rate: 5.0,
            bullet_speed: 36.0,
            magazine: 40,
            reload_sec: 1.5,
            ammo_grant: 40,
            spread_deg: 2.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "activity_engineer_builder",
            slot: 2,
            damage: 0,
            range: 2.0,
            melee: true,
            fire_rate: 4.0,
            bullet_speed: 0.0,
            magazine: 0,
            reload_sec: 0.0,
            ammo_grant: 0,
            spread_deg: 0.0,
            pellets: 1,
            fan_deg: 0.0,
        },
        Weapon {
            id: "activity_medic_heal_pistol",
            slot: 2,
            damage: 2,
            range: 8.0,
            melee: false,
            fire_rate: 4.0,
            bullet_speed: 38.0,
            magazine: 20,
            reload_sec: 2.0,
            ammo_grant: 20,
            spread_deg: 1.0,
            pellets: 1,
            fan_deg: 0.0,
        },
    ];
    GUNS.iter().copied().find(|weapon| weapon.id == id)
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Cell {
    pub x: i32,
    pub y: i32,
    pub kind: String,
    pub hp: i32,
}

impl Cell {
    fn blocks_movement(&self) -> bool {
        if self.kind == "water" {
            return true;
        }
        self.destructible() && self.hp > 0
    }

    fn blocks_projectile(&self) -> bool {
        self.kind != "water" && (self.kind == "wall" || (self.destructible() && self.hp > 0))
    }

    fn destructible(&self) -> bool {
        matches!(
            self.kind.as_str(),
            "crate" | "iron" | "brick" | "grass" | "tree"
        )
    }

    fn hit_damage(&self) -> i32 {
        if self.kind == "iron" {
            1
        } else {
            0
        }
    }

    fn blocks_sight(&self) -> bool {
        self.hp > 0 && matches!(self.kind.as_str(), "brick" | "tree")
    }

    fn is_resource(&self) -> bool {
        self.hp > 0 && self.destructible()
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlannedCell {
    pub x: i32,
    pub y: i32,
    pub kind: String,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PendingBomb {
    pub id: String,
    pub ends_at_ms: u64,
    pub x: f32,
    pub y: f32,
    pub radius: f32,
    pub cells: Vec<PlannedCell>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Economy {
    pub initial_resources: u32,
    pub kill_gold_paid: u32,
    pub ammo_gold_spent: u32,
    pub last_regen_ms: u64,
    pub pending: Vec<PendingBomb>,
    pub next_bomb: u64,
}

impl Default for Economy {
    fn default() -> Self {
        Self {
            initial_resources: 0,
            kill_gold_paid: 0,
            ammo_gold_spent: 0,
            last_regen_ms: 0,
            pending: Vec::new(),
            next_bomb: 0,
        }
    }
}

fn fresh_economy(cells: &[Cell]) -> Economy {
    Economy {
        initial_resources: count_resources(cells),
        ..Economy::default()
    }
}

fn count_resources(cells: &[Cell]) -> u32 {
    cells.iter().filter(|cell| cell.is_resource()).count() as u32
}

fn regen_hp(kind: &str) -> i32 {
    match kind {
        "grass" => 1,
        "brick" => 3,
        _ => 2,
    }
}

fn bomb_circle(cells: &[PlannedCell]) -> (f32, f32, f32) {
    let mut min_x = i32::MAX;
    let mut max_x = i32::MIN;
    let mut min_y = i32::MAX;
    let mut max_y = i32::MIN;
    for cell in cells {
        min_x = min_x.min(cell.x);
        max_x = max_x.max(cell.x);
        min_y = min_y.min(cell.y);
        max_y = max_y.max(cell.y);
    }
    let center_x = (min_x + max_x) as f32 * 0.5 + 0.5;
    let center_y = (min_y + max_y) as f32 * 0.5 + 0.5;
    let mut radius = 0.0f32;
    for cell in cells {
        let dx = cell.x as f32 + 0.5 - center_x;
        let dy = cell.y as f32 + 0.5 - center_y;
        radius = radius.max((dx * dx + dy * dy).sqrt());
    }
    (center_x, center_y, radius + std::f32::consts::FRAC_1_SQRT_2)
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopDoor {
    pub x: i32,
    pub y: i32,
    pub side: u8,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopSpot {
    pub id: String,
    pub x: i32,
    pub y: i32,
    pub w: i32,
    pub h: i32,
    pub max_occupants: u32,
    pub doors: Vec<ShopDoor>,
}

fn starter_shop() -> Vec<ShopSpot> {
    vec![ShopSpot {
        id: "shop_0".into(),
        x: 7,
        y: 7,
        w: 8,
        h: 8,
        max_occupants: 32,
        doors: vec![
            ShopDoor {
                x: 11,
                y: 7,
                side: 0,
            },
            ShopDoor {
                x: 14,
                y: 11,
                side: 1,
            },
            ShopDoor {
                x: 11,
                y: 14,
                side: 2,
            },
            ShopDoor {
                x: 7,
                y: 11,
                side: 3,
            },
        ],
    }]
}

fn starter_cells() -> Vec<Cell> {
    vec![
        Cell {
            x: 5,
            y: 2,
            kind: "crate".into(),
            hp: 2,
        },
        Cell {
            x: 6,
            y: 4,
            kind: "iron".into(),
            hp: 5,
        },
        Cell {
            x: 4,
            y: 6,
            kind: "water".into(),
            hp: 0,
        },
        Cell {
            x: 5,
            y: 6,
            kind: "brick".into(),
            hp: 3,
        },
    ]
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Bullet {
    pub id: String,
    pub owner_id: String,
    pub x: f32,
    pub y: f32,
    pub vx: f32,
    pub vy: f32,
    pub range_left: f32,
    pub damage: i32,
    pub attacker_scale: f32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub client_launch: Option<[f32; 3]>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub flight: Option<[f32; 2]>, // launch height and pitch in radians
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Damage {
    pub attacker: String,
    pub target: String,
    pub amount: i32,
    pub new_hp: i32,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SliceNote {
    pub player_id: String,
    pub code: String,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GameplayState {
    pub world_id: String,
    pub tick: u64,
    pub now_ns: u64,
    pub players: BTreeMap<String, Fighter>,
    pub damages: Vec<Damage>,
    pub notes: Vec<SliceNote>,
    #[serde(default = "starter_cells")]
    pub cells: Vec<Cell>,
    #[serde(default)]
    pub bullets: Vec<Bullet>,
    #[serde(default = "default_rng")]
    pub rng: u64,
    #[serde(default)]
    pub next_bullet: u64,
    #[serde(default)]
    pub drops: Vec<GroundDrop>,
    #[serde(default = "default_serial")]
    pub next_drop: u64,
    #[serde(default = "starter_shop")]
    pub shops: Vec<ShopSpot>,
    #[serde(default)]
    pub economy: Economy,
    #[serde(default)]
    pub roster: Vec<u8>,
    #[serde(default = "default_serial")]
    pub next_bot: u64,
    #[serde(default)]
    pub self_play: bool,
    #[serde(default)]
    pub map_w: i32,
    #[serde(default)]
    pub map_h: i32,
    #[serde(default)]
    pub map_id: String,
    /// Row-major tile codes. Empty means the 16x16 stand-in used by older logs.
    #[serde(default)]
    pub terrain: Vec<u8>,
    /// Baked large world (docs/37): directory and hash. The tiles stay in the
    /// baked files and are reloaded, never copied into logs or snapshots.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub world_dir: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub world_hash: String,
    /// Activity preparation temporarily disables all combat resolution.
    #[serde(default)]
    pub ceasefire: bool,
}

fn default_serial() -> u64 {
    1
}

fn default_rng() -> u64 {
    RNG_SEED
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(tag = "op", rename_all = "camelCase")]
pub enum SliceOp {
    Join {
        id: String,
    },
    DevJoin {
        id: String,
    },
    Leave {
        id: String,
    },
    Select {
        id: String,
        x: i32,
        y: i32,
    },
    ChooseSkin {
        id: String,
        skin: i8,
    },
    Input {
        id: String,
        move_x: f32,
        move_y: f32,
        aim: f32,
    },
    ClientPose {
        id: String,
        x: f32,
        y: f32,
        aim: f32,
        moving: bool,
        inside: bool,
        #[serde(default, skip_serializing_if = "elevation_is_zero")]
        elevation: f32,
        #[serde(default, skip_serializing_if = "climb_is_zero")]
        climb: i8,
        running: bool,
    },
    Melee {
        id: String,
    },
    Attack {
        id: String,
    },
    ClientAttack {
        #[serde(default, skip_serializing_if = "Option::is_none")]
        sight: Option<[f32; 4]>,
        /// Client-computed launch direction of every pellet, [yaw, pitch] in radians
        /// (Client-Trusted Architecture: spread and pellet pattern are the client's).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        shots: Option<Vec<[f32; 2]>>,
        id: String,
        aim: f32,
        target: Option<String>,
        cell: Option<[i32; 2]>,
        damage: i32,
    },
    ClientImpact {
        id: String,
        shot: String,
        target: Option<String>,
        cell: Option<[i32; 2]>,
        damage: i32,
    },
    Reload {
        id: String,
    },
    SelectSlot {
        id: String,
        slot: u8,
    },
    Grant {
        id: String,
        weapon: String,
    },
    Use {
        id: String,
        item: String,
    },
    Equip {
        id: String,
        piece: String,
    },
    Craft {
        id: String,
        recipe: String,
    },
    ShopToggle {
        id: String,
    },
    ShopDoor {
        id: String,
        shop_id: String,
    },
    ShopBuy {
        id: String,
        item: String,
    },
    SetRoster {
        levels: Vec<u8>,
    },
    SetSelfPlay {
        on: bool,
    },
    HardLeave {
        id: String,
    },
    LoadMap {
        id: String,
        width: i32,
        height: i32,
        terrain: Vec<u8>,
    },
    /// Large baked world: only its directory and hash enter the log.
    LoadWorld {
        id: String,
        dir: String,
        hash: String,
    },
    /// Log was compacted. The matching snapshot already contains this many ops.
    Resume {
        included_ops: u64,
    },
    Tick,
}

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct SnapshotFile {
    gameplay: GameplayState,
    next_event_seq: u64,
    #[serde(default)]
    applied_ops: u64,
}

pub struct Slice {
    gameplay: GameplayState,
    interest: Interest,
    applied_ops: u64,
    last_tick_ns: u128,
    shown_shots: Vec<String>,
    shown_drops: Vec<String>,
    input_ack: BTreeMap<String, u64>,
    /// Server-owned placement that a trusted client pose must not undo.
    pose_anchor: BTreeMap<String, (f32, f32)>,
    baked: Option<Arc<BakedWorld>>,
}

impl Slice {
    pub fn new(world_id: &str) -> Self {
        Self {
            gameplay: GameplayState {
                world_id: world_id.to_string(),
                tick: 0,
                now_ns: 0,
                players: BTreeMap::new(),
                damages: Vec::new(),
                notes: Vec::new(),
                cells: starter_cells(),
                bullets: Vec::new(),
                rng: RNG_SEED,
                next_bullet: 1,
                drops: Vec::new(),
                next_drop: 1,
                shops: starter_shop(),
                economy: fresh_economy(&starter_cells()),
                roster: Vec::new(),
                next_bot: 1,
                self_play: false,
                map_w: 0,
                map_h: 0,
                map_id: String::new(),
                terrain: Vec::new(),
                world_dir: String::new(),
                world_hash: String::new(),
                ceasefire: false,
            },
            interest: Interest::new(world_id, MAP_SIZE as u32, MAP_SIZE as u32),
            applied_ops: 0,
            last_tick_ns: 0,
            shown_shots: Vec::new(),
            shown_drops: Vec::new(),
            input_ack: BTreeMap::new(),
            pose_anchor: BTreeMap::new(),
            baked: None,
        }
    }

    pub fn note_input(&mut self, id: &str, seq: u64) {
        if seq > 0 {
            self.input_ack.insert(id.to_string(), seq);
        }
    }

    pub fn ack_input(&self, id: &str) -> u64 {
        self.input_ack.get(id).copied().unwrap_or(0)
    }

    /// Room facts needed by the activity coordinator. The coordinator owns
    /// activity-only entities, while Slice remains the map/player simulation.
    pub fn activity_arena(&self) -> (i32, i32, usize) {
        let (_, _, width, height) = self.play_region();
        let active_players = self
            .gameplay
            .players
            .values()
            .filter(|fighter| !fighter.is_bot && fighter.connected)
            .count();
        (width, height, active_players)
    }

    /// Top-left tile of `activity_arena` ((0, 0) except on baked worlds).
    pub fn activity_origin(&self) -> (i32, i32) {
        let (x, y, _, _) = self.play_region();
        (x, y)
    }

    /// Where random systems (bots, regen bombs, activity) may act: the whole
    /// map, or the arena around the respawn point on a baked world.
    fn play_region(&self) -> (i32, i32, i32, i32) {
        match &self.baked {
            Some(world) => (world.arena.0, world.arena.1, world.arena.2, world.arena.2),
            None => {
                let (width, height) = self.map_span();
                (0, 0, width, height)
            }
        }
    }

    pub fn baked_world(&self) -> Option<&Arc<BakedWorld>> {
        self.baked.as_ref()
    }

    /// Alive players the activity can aim at. Guardians are included here and
    /// filtered by the activity, which owns the guardian list.
    pub fn activity_combatants(&self) -> Vec<(String, i32, i32)> {
        self.gameplay
            .players
            .iter()
            .filter(|(_, fighter)| fighter.hp > 0 && fighter.phase == LifePhase::Alive)
            .map(|(id, fighter)| {
                (
                    id.clone(),
                    fighter.x.floor() as i32,
                    fighter.y.floor() as i32,
                )
            })
            .collect()
    }

    pub fn activity_candidates(&self) -> Vec<String> {
        self.gameplay
            .players
            .iter()
            .filter(|(_, fighter)| !fighter.is_bot && fighter.connected)
            .map(|(id, _)| id.clone())
            .collect()
    }

    /// Counts exactly the players used by the 10:00 construction-zone lock:
    /// connected, currently alive human players, regardless of their role or
    /// whether they are standing inside the ship area.
    pub fn activity_alive_player_count(&self) -> usize {
        self.gameplay
            .players
            .values()
            .filter(|fighter| {
                !fighter.is_bot
                    && fighter.connected
                    && fighter.phase == LifePhase::Alive
                    && fighter.hp > 0
            })
            .count()
    }

    pub fn set_ceasefire(&mut self, active: bool) {
        self.gameplay.ceasefire = active;
        if active {
            self.gameplay.bullets.clear();
        }
    }

    pub fn activity_revive(&mut self, id: &str, x: i32, y: i32) {
        let Some(fighter) = self.gameplay.players.get_mut(id) else {
            return;
        };
        fighter.x = x as f32 + 0.5;
        fighter.y = y as f32 + 0.5;
        fighter.hp = INITIAL_HP;
        fighter.phase = LifePhase::Alive;
        fighter.countdown_until_ms = 0;
        fighter.invincible_until_ms = 0;
        fighter.ammo_in_mag = fighter.primary_mag.max(fighter.secondary_mag);
        fighter.ammo_reserve = fighter.primary_reserve.max(fighter.secondary_reserve);
    }

    pub fn mark_view_stale(&mut self, id: &str) {
        self.interest.force_full(id);
    }

    fn from_saved(gameplay: GameplayState, applied_ops: u64, next_event_seq: u64) -> Self {
        let baked = if gameplay.world_dir.is_empty() {
            None
        } else {
            BakedWorld::load(Path::new(&gameplay.world_dir))
                .ok()
                .filter(|world| world.world_hash == gameplay.world_hash)
                .map(Arc::new)
        };
        let (width, height) = if let Some(world) = &baked {
            (world.width as u32, world.height as u32)
        } else if gameplay.terrain.is_empty() {
            (MAP_SIZE as u32, MAP_SIZE as u32)
        } else {
            (gameplay.map_w.max(1) as u32, gameplay.map_h.max(1) as u32)
        };
        let world = gameplay.world_id.clone();
        let mut slice = Self {
            gameplay,
            interest: Interest::new(world, width, height),
            applied_ops,
            last_tick_ns: 0,
            shown_shots: Vec::new(),
            shown_drops: Vec::new(),
            input_ack: BTreeMap::new(),
            pose_anchor: BTreeMap::new(),
            baked,
        };
        slice.interest.set_static_walls(slice.baked.clone());
        slice.interest.restore_event_seq(next_event_seq);
        slice
    }

    pub fn map_line(&self) -> String {
        let (width, height) = self.map_span();
        if let Some(world) = &self.baked {
            // The client loads the same baked files itself (Client-Trusted
            // Architecture): 10^8 tiles are never streamed over the link.
            return json!({
                "type": "map",
                "mapId": self.gameplay.map_id,
                "width": width,
                "height": height,
                "tiles": "",
                "world": {
                    "id": world.id,
                    "hash": world.world_hash,
                    "spawn": [world.spawn.0, world.spawn.1],
                    "arena": [world.arena.0, world.arena.1, world.arena.2],
                },
                "shopCatalog": SHOP_OFFERS.iter().map(|&(id, price, effect, weapon, amount, merchant)| {
                    json!({"id": id, "price": price, "effect": effect, "weapon": weapon, "amount": amount, "merchant": merchant})
                }).collect::<Vec<_>>(),
                "temporary": true,
            })
            .to_string();
        }
        let mut tiles = String::with_capacity((width * height) as usize);
        for y in 0..height {
            for x in 0..width {
                let code = self.code_at(x, y).unwrap_or(1);
                let shown = if code <= 2 { code } else { 0 };
                tiles.push(char::from(b'0' + shown));
            }
        }
        json!({
            "type": "map",
            "mapId": self.gameplay.map_id,
            "width": width,
            "height": height,
            "tiles": tiles,
            "shopCatalog": SHOP_OFFERS.iter().map(|&(id, price, effect, weapon, amount, merchant)| {
                json!({"id": id, "price": price, "effect": effect, "weapon": weapon, "amount": amount, "merchant": merchant})
            }).collect::<Vec<_>>(),
            "temporary": true,
        })
        .to_string()
    }

    fn map_span(&self) -> (i32, i32) {
        if let Some(world) = &self.baked {
            (world.width, world.height)
        } else if self.gameplay.terrain.is_empty() {
            (MAP_SIZE, MAP_SIZE)
        } else {
            (self.gameplay.map_w, self.gameplay.map_h)
        }
    }

    fn code_at(&self, x: i32, y: i32) -> Option<u8> {
        if let Some(world) = &self.baked {
            world.code_at(x, y)
        } else if self.gameplay.terrain.is_empty() {
            if x < 0 || y < 0 || x >= MAP_SIZE || y >= MAP_SIZE {
                return None;
            }
            if tile_blocks_movement(x, y) {
                Some(1)
            } else {
                Some(0)
            }
        } else if x < 0 || y < 0 || x >= self.gameplay.map_w || y >= self.gameplay.map_h {
            None
        } else {
            self.gameplay
                .terrain
                .get((y * self.gameplay.map_w + x) as usize)
                .copied()
        }
    }

    pub fn last_tick_ns(&self) -> u128 {
        self.last_tick_ns
    }

    pub fn applied_ops(&self) -> u64 {
        self.applied_ops
    }

    pub fn gameplay(&self) -> &GameplayState {
        &self.gameplay
    }

    pub fn activity_add_gold(&mut self, id: &str, amount: i32) {
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.gold = fighter.gold.saturating_add(amount.max(0));
        }
    }

    pub fn activity_heal(&mut self, id: &str, amount: i32, max_hp: i32) -> u32 {
        if amount <= 0 {
            return 0;
        }
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            if fighter.phase == LifePhase::Alive && fighter.hp > 0 {
                let before = fighter.hp;
                fighter.hp = fighter
                    .hp
                    .saturating_add(amount)
                    .min(max_hp.max(INITIAL_HP));
                return fighter.hp.saturating_sub(before) as u32;
            }
        }
        0
    }

    pub fn activity_damage_player(&mut self, id: &str, amount: i32) -> bool {
        let now_ms = self.now_ms();
        if amount <= 0 {
            return false;
        }
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            if fighter.phase == LifePhase::Alive && fighter.hp > 0 {
                fighter.hp = fighter.hp.saturating_sub(amount).max(0);
                if fighter.hp == 0 {
                    fighter.phase = LifePhase::Selecting;
                    fighter.move_x = 0.0;
                    fighter.move_y = 0.0;
                    drop_inventory(
                        fighter,
                        &mut self.gameplay.drops,
                        &mut self.gameplay.next_drop,
                        now_ms,
                    );
                    return true;
                }
            }
        }
        false
    }

    pub fn activity_revive_guardian(&mut self, id: &str, x: i32, y: i32) {
        let anchor = {
            let Some(fighter) = self.gameplay.players.get_mut(id) else {
                return;
            };
            fighter.inside = false;
            fighter.shop_id.clear();
            fighter.elevation = 0.0;
            fighter.running = false;
            fighter.climb = 0;
            fighter.x = x as f32 + 0.5;
            fighter.y = y as f32 + 0.5;
            fighter.hp = 1_000;
            fighter.phase = LifePhase::Alive;
            fighter.countdown_until_ms = 0;
            fighter.invincible_until_ms = 0;
            (fighter.x, fighter.y)
        };
        self.pose_anchor.insert(id.to_string(), anchor);
    }

    pub fn activity_has_ammo(&self, id: &str, amount: u32) -> bool {
        self.gameplay
            .players
            .get(id)
            .is_some_and(|fighter| fighter.ammo_in_mag >= amount)
    }

    pub fn activity_spend_ammo(&mut self, id: &str, amount: u32) -> bool {
        let Some(fighter) = self.gameplay.players.get_mut(id) else {
            return false;
        };
        if fighter.ammo_in_mag < amount {
            return false;
        }
        fighter.ammo_in_mag -= amount;
        persist_ammo(fighter);
        true
    }

    /// Restores a bound activity primary weapon at the ship service point and
    /// returns the number of newly supplied rounds. This intentionally does
    /// not touch a player's saved pre-activity loadout.
    pub fn activity_refill_primary_ammo(&mut self, id: &str, magazine: u32, reserve: u32) -> u32 {
        let Some(fighter) = self.gameplay.players.get_mut(id) else {
            return 0;
        };
        let before = fighter.primary_mag.saturating_add(fighter.primary_reserve);
        let target = magazine.saturating_add(reserve);
        if target <= before {
            return 0;
        }
        fighter.primary_mag = magazine;
        fighter.primary_reserve = reserve;
        sync_ammo(fighter);
        target.saturating_sub(before)
    }

    pub fn activity_primary_ammo_missing(&self, id: &str, magazine: u32, reserve: u32) -> u32 {
        self.gameplay.players.get(id).map_or(0, |fighter| {
            magazine
                .saturating_add(reserve)
                .saturating_sub(fighter.primary_mag.saturating_add(fighter.primary_reserve))
        })
    }

    pub fn activity_player_position(&self, id: &str) -> Option<(f32, f32)> {
        self.gameplay
            .players
            .get(id)
            .map(|fighter| (fighter.x, fighter.y))
    }

    pub fn activity_is_dead(&self, id: &str) -> bool {
        self.gameplay
            .players
            .get(id)
            .is_some_and(|fighter| fighter.hp <= 0 || fighter.phase != LifePhase::Alive)
    }

    pub fn activity_dog_suppress(&mut self, id: &str) {
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.pack.dog_suppressed = true;
            fighter.move_x = 0.0;
            fighter.move_y = 0.0;
        }
    }

    pub fn activity_clear_dog_suppress(&mut self, id: &str) {
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.pack.dog_suppressed = false;
        }
    }

    pub fn activity_destroy_shops(&mut self) {
        let now_ms = self.now_ms();
        self.gameplay.shops.clear();
        for fighter in self.gameplay.players.values_mut() {
            if fighter.inside {
                drop_inventory(
                    fighter,
                    &mut self.gameplay.drops,
                    &mut self.gameplay.next_drop,
                    now_ms,
                );
                fighter.inside = false;
                fighter.shop_id.clear();
                fighter.hp = 0;
                fighter.phase = LifePhase::Selecting;
                fighter.move_x = 0.0;
                fighter.move_y = 0.0;
            }
        }
    }

    pub fn activity_restore_shops(&mut self) {
        if self.gameplay.shops.is_empty() {
            self.place_shops();
        }
    }

    pub fn activity_apply_profession(&mut self, id: &str, profession: Profession) {
        let Some(fighter) = self.gameplay.players.get_mut(id) else {
            return;
        };
        if fighter.activity_loadout.is_none() {
            fighter.activity_loadout = Some(ActivityLoadout {
                hp: fighter.hp,
                active_slot: fighter.active_slot,
                primary: fighter.primary.clone(),
                secondary: fighter.secondary.clone(),
                ammo_in_mag: fighter.ammo_in_mag,
                ammo_reserve: fighter.ammo_reserve,
                primary_mag: fighter.primary_mag,
                primary_reserve: fighter.primary_reserve,
                secondary_mag: fighter.secondary_mag,
                secondary_reserve: fighter.secondary_reserve,
            });
        }
        let (weapon, magazine, reserve, secondary, secondary_mag, secondary_reserve, hp) =
            match profession {
                Profession::Medic => (
                    "activity_medic_smg",
                    20,
                    20,
                    "activity_medic_heal_pistol",
                    20,
                    20,
                    INITIAL_HP,
                ),
                Profession::Heavy => (
                    "activity_heavy_gatling",
                    80,
                    u32::MAX / 2,
                    "",
                    0,
                    0,
                    INITIAL_HP * 2,
                ),
                Profession::Technician => {
                    ("activity_technician_grenade", 6, 6, "", 0, 0, INITIAL_HP)
                }
                Profession::Engineer => (
                    "activity_engineer_laser",
                    40,
                    40,
                    "activity_engineer_builder",
                    0,
                    0,
                    INITIAL_HP,
                ),
                Profession::Unassigned => ("", 0, 0, "", 0, 0, INITIAL_HP),
            };
        fighter.primary = weapon.to_string();
        fighter.primary_mag = magazine;
        fighter.primary_reserve = reserve;
        fighter.secondary = secondary.to_string();
        fighter.secondary_mag = secondary_mag;
        fighter.secondary_reserve = secondary_reserve;
        fighter.active_slot = if weapon.is_empty() { 3 } else { 1 };
        fighter.hp = hp;
        sync_ammo(fighter);
    }

    pub fn activity_enter_guardian(&mut self, id: &str, x: i32, y: i32) {
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            if fighter.activity_loadout.is_none() {
                fighter.activity_loadout = Some(ActivityLoadout {
                    hp: fighter.hp,
                    active_slot: fighter.active_slot,
                    primary: fighter.primary.clone(),
                    secondary: fighter.secondary.clone(),
                    ammo_in_mag: fighter.ammo_in_mag,
                    ammo_reserve: fighter.ammo_reserve,
                    primary_mag: fighter.primary_mag,
                    primary_reserve: fighter.primary_reserve,
                    secondary_mag: fighter.secondary_mag,
                    secondary_reserve: fighter.secondary_reserve,
                });
            }
            fighter.return_x = fighter.x;
            fighter.return_y = fighter.y;
            fighter.inside = false;
            fighter.shop_id.clear();
            fighter.elevation = 0.0;
            fighter.running = false;
            fighter.climb = 0;
            fighter.x = x as f32 + 0.5;
            fighter.y = y as f32 + 0.5;
            fighter.hp = 1_000;
            let anchor = (fighter.x, fighter.y);
            self.pose_anchor.insert(id.to_string(), anchor);
        }
    }

    pub fn activity_exit_guardian(&mut self, id: &str) {
        self.pose_anchor.remove(id);
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.x = fighter.return_x;
            fighter.y = fighter.return_y;
            restore_activity_loadout(fighter);
            fighter.pack.dog_suppressed = false;
        }
    }

    pub fn activity_restore_player(&mut self, id: &str) {
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            restore_activity_loadout(fighter);
            fighter.pack.dog_suppressed = false;
        }
    }

    pub fn next_event_seq(&self) -> u64 {
        self.interest.next_event_seq()
    }

    pub fn viewer_movement_scale(&self, id: &str) -> f32 {
        self.gameplay.players.get(id).map_or(1.0, |fighter| {
            if self.now_ms() < fighter.pack.move_lock_until_ms {
                0.0
            } else {
                speed_scale(fighter)
            }
        })
    }

    pub fn now_ms(&self) -> u64 {
        self.gameplay.now_ns / 1_000_000
    }

    pub fn apply(&mut self, op: SliceOp) -> Result<(), &'static str> {
        let applied = match op {
            SliceOp::Join { id } => self.join(&id, 0),
            SliceOp::DevJoin { id } => self.join(&id, 10_000),
            SliceOp::Leave { id } => self.leave(&id),
            SliceOp::Select { id, x, y } => self.select_spawn(&id, x, y),
            SliceOp::ChooseSkin { id, skin } => {
                let fighter = self.gameplay.players.get_mut(&id).ok_or("unknown_player")?;
                fighter.skin = skin.clamp(-1, MAX_SKIN);
                // A skin without a melee weapon leaves an emptied slot 3.
                if fighter.active_slot == 3 && melee_weapon(fighter).is_empty() {
                    if let Some(slot) = [1u8, 2].into_iter().find(|slot| !slot_empty(fighter, *slot)) {
                        persist_ammo(fighter);
                        fighter.active_slot = slot;
                        fighter.reloading_until_ms = 0;
                        fighter.weapon_switch_slot = 0;
                        fighter.weapon_switch_until_ms = 0;
                        sync_ammo(fighter);
                    }
                }
                self.sync_actor(&id);
                Ok(())
            }
            SliceOp::Input {
                id,
                move_x,
                move_y,
                aim,
            } => self.set_input(&id, move_x, move_y, aim),
            SliceOp::ClientPose {
                id,
                x,
                y,
                aim,
                moving,
                inside,
                elevation,
                climb,
                running,
            } => {
                if let Some(&(anchor_x, anchor_y)) = self.pose_anchor.get(&id) {
                    if (x - anchor_x).hypot(y - anchor_y) > 3.0 {
                        self.sync_actor(&id);
                        return Ok(());
                    }
                    self.pose_anchor.remove(&id);
                }
                let fighter = self.gameplay.players.get(&id).ok_or("unknown_player")?;
                if fighter.phase == LifePhase::Alive
                    && fighter.hp > 0
                    && !fighter.pack.dog_suppressed
                    && fighter.inside == inside
                {
                    self.set_input(&id, if moving { 1.0 } else { 0.0 }, 0.0, aim)?;
                    let fighter = self.gameplay.players.get_mut(&id).ok_or("unknown_player")?;
                    fighter.client_pose = true;
                    fighter.x = x;
                    fighter.y = y;
                    fighter.elevation = elevation;
                    fighter.running = moving && running && climb == 0;
                    fighter.climb = if inside { 0 } else { climb };
                }
                self.sync_actor(&id);
                Ok(())
            }
            SliceOp::Melee { id } | SliceOp::Attack { id } => self.attack(&id),
            SliceOp::ClientAttack {
                sight,
                shots,
                id,
                aim,
                target,
                cell,
                damage,
            } => {
                self.gameplay
                    .players
                    .get_mut(&id)
                    .ok_or("unknown_player")?
                    .aim = aim;
                self.attack_with_shots(&id, Some((target, cell, damage)), sight, shots)
            }
            SliceOp::ClientImpact {
                id,
                shot,
                target,
                cell,
                damage,
            } => {
                if let Some(index) = self.gameplay.bullets.iter().position(|bullet| {
                    bullet.id == shot && bullet.owner_id == id && bullet.client_launch.is_some()
                }) {
                    self.gameplay.bullets.remove(index);
                    self.apply_client_hit(&id, target, cell, damage, false);
                }
                Ok(())
            }
            SliceOp::Reload { id } => self.reload(&id),
            SliceOp::SelectSlot { id, slot } => self.select_slot(&id, slot),
            SliceOp::Grant { id, weapon } => self.grant(&id, &weapon),
            SliceOp::Use { id, item } => self.begin_use(&id, &item),
            SliceOp::Equip { id, piece } => self.equip(&id, &piece),
            SliceOp::Craft { id, recipe } => self.craft(&id, &recipe),
            SliceOp::ShopToggle { id } => self.shop_toggle(&id),
            SliceOp::ShopDoor { id, shop_id } => self.shop_door(&id, &shop_id),
            SliceOp::ShopBuy { id, item } => self.shop_buy(&id, &item),
            SliceOp::SetRoster { levels } => self.set_roster(&levels),
            SliceOp::SetSelfPlay { on } => {
                self.gameplay.self_play = on;
                Ok(())
            }
            SliceOp::HardLeave { id } => self.hard_leave(&id),
            SliceOp::LoadMap {
                id,
                width,
                height,
                terrain,
            } => self.load_map(&id, width, height, terrain),
            SliceOp::LoadWorld { id, dir, hash } => self.load_world(&id, &dir, &hash),
            SliceOp::Resume { .. } => Ok(()),
            SliceOp::Tick => {
                self.tick_once();
                Ok(())
            }
        };
        applied?;
        self.applied_ops = self.applied_ops.saturating_add(1);
        Ok(())
    }

    fn sync_actor(&mut self, id: &str) {
        let Some(fighter) = self.gameplay.players.get(id) else {
            return;
        };
        if fighter.connected {
            self.interest.connect(id);
        } else {
            self.interest.disconnect(id);
        }
        let alive = fighter.phase == LifePhase::Alive && fighter.hp > 0;
        self.interest.upsert_actor(ActorPose {
            id: id.to_string(),
            x: fighter.x,
            y: fighter.y,
            aim: fighter.aim,
            elevation: fighter.elevation,
            running: fighter.running,
            climb: fighter.climb,
            head_level: head_level(&fighter.pack.head),
            skin: fighter.skin,
            hp: fighter.hp,
            alive,
            shop_id: if fighter.inside && !fighter.shop_id.is_empty() {
                Some(fighter.shop_id.clone())
            } else {
                None
            },
        });
    }

    /// Actor, drop, and projectile positions without rebuilding the terrain.
    /// The 60 Hz tick uses this so a moving body is not held until the next
    /// full snapshot.
    pub fn publish_motion(&mut self) -> Vec<ViewPacket> {
        let live: Vec<String> = self
            .gameplay
            .bullets
            .iter()
            .map(|bullet| bullet.id.clone())
            .collect();
        for id in self.shown_shots.clone() {
            if !live.iter().any(|current| current == &id) {
                self.interest.remove_projectile(&id);
            }
        }
        self.shown_shots = live;
        let live_drops: Vec<String> = self
            .gameplay
            .drops
            .iter()
            .map(|drop| drop.id.clone())
            .collect();
        for id in self.shown_drops.clone() {
            if !live_drops.iter().any(|current| current == &id) {
                self.interest.remove_drop(&id);
            }
        }
        self.shown_drops = live_drops;
        for drop in &self.gameplay.drops {
            self.interest.upsert_drop(crate::DropPose {
                id: drop.id.clone(),
                x: drop.x,
                y: drop.y,
            });
        }
        for bullet in &self.gameplay.bullets {
            self.interest.upsert_projectile(crate::ProjectilePose {
                elevation: bullet.flight.zip(bullet.client_launch).map(|(f, launch)| {
                    f[0] + (launch[2] - bullet.range_left.max(0.0)) * f[1].sin()
                }),
                id: bullet.id.clone(),
                x: bullet.x,
                y: bullet.y,
                owner_id: bullet.owner_id.clone(),
            });
        }
        let ids: Vec<String> = self.gameplay.players.keys().cloned().collect();
        self.interest.forget_actors_except(&ids);
        for id in ids {
            self.sync_actor(&id);
        }
        self.interest.publish(self.gameplay.tick).packets
    }

    pub fn publish(&mut self) -> Vec<ViewPacket> {
        let (width, height) = if self.baked.is_some() {
            // Relief is the Interest's static wall grid; only shops and
            // resource cells are dynamic, so rebuild just those.
            self.interest.clear_blocked();
            (0, 0)
        } else {
            self.map_span()
        };
        for y in 0..height {
            for x in 0..width {
                let name = match self.code_at(x, y) {
                    Some(1) => "wall",
                    Some(2) => "water",
                    _ => "ground",
                };
                self.interest.set_tile(x, y, name, false);
            }
        }
        for shop in &self.gameplay.shops {
            for dy in 0..shop.h {
                for dx in 0..shop.w {
                    self.interest
                        .set_tile(shop.x + dx, shop.y + dy, "ground", true);
                }
            }
        }
        for cell in &self.gameplay.cells {
            let name = if cell.blocks_sight() {
                if cell.kind == "tree" {
                    "tree"
                } else {
                    "brick"
                }
            } else {
                "ground"
            };
            self.interest.set_tile(cell.x, cell.y, name, false);
        }
        let live: Vec<String> = self
            .gameplay
            .bullets
            .iter()
            .map(|bullet| bullet.id.clone())
            .collect();
        for id in self.shown_shots.clone() {
            if !live.iter().any(|current| current == &id) {
                self.interest.remove_projectile(&id);
            }
        }
        self.shown_shots = live;
        let live_drops: Vec<String> = self
            .gameplay
            .drops
            .iter()
            .map(|drop| drop.id.clone())
            .collect();
        for id in self.shown_drops.clone() {
            if !live_drops.iter().any(|current| current == &id) {
                self.interest.remove_drop(&id);
            }
        }
        self.shown_drops = live_drops;
        for drop in &self.gameplay.drops {
            self.interest.upsert_drop(crate::DropPose {
                id: drop.id.clone(),
                x: drop.x,
                y: drop.y,
            });
        }
        for bullet in &self.gameplay.bullets {
            self.interest.upsert_projectile(crate::ProjectilePose {
                elevation: bullet.flight.zip(bullet.client_launch).map(|(f, launch)| {
                    f[0] + (launch[2] - bullet.range_left.max(0.0)) * f[1].sin()
                }),
                id: bullet.id.clone(),
                x: bullet.x,
                y: bullet.y,
                owner_id: bullet.owner_id.clone(),
            });
        }
        let ids: Vec<String> = self.gameplay.players.keys().cloned().collect();
        self.interest.forget_actors_except(&ids);
        for id in ids {
            let fighter = &self.gameplay.players[&id];
            if fighter.connected {
                self.interest.connect(&id);
            } else {
                self.interest.disconnect(&id);
            }
            let alive = fighter.phase == LifePhase::Alive && fighter.hp > 0;
            self.interest.upsert_actor(ActorPose {
                id: id.clone(),
                x: fighter.x,
                y: fighter.y,
                aim: fighter.aim,
                elevation: fighter.elevation,
                running: fighter.running,
                climb: fighter.climb,
                head_level: head_level(&fighter.pack.head),
                skin: fighter.skin,
                hp: fighter.hp,
                alive,
                shop_id: if fighter.inside && !fighter.shop_id.is_empty() {
                    Some(fighter.shop_id.clone())
                } else {
                    None
                },
            });
        }
        self.interest.publish(self.gameplay.tick).packets
    }

    /// Immediate trusted-client input acknowledgement for one viewer.  Other
    /// clients receive the shared state from the paced room broadcaster.
    pub fn publish_viewer(&mut self, viewer_id: &str) -> Option<ViewPacket> {
        self.interest.publish_viewer(viewer_id, self.gameplay.tick)
    }

    fn join(&mut self, id: &str, starting_gold: i32) -> Result<(), &'static str> {
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.connected = true;
            return Ok(());
        }
        let mut fighter = fresh_fighter();
        fighter.gold = starting_gold;
        self.gameplay.players.insert(id.to_string(), fighter);
        Ok(())
    }

    fn leave(&mut self, id: &str) -> Result<(), &'static str> {
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        fighter.connected = false;
        Ok(())
    }

    fn hard_leave(&mut self, id: &str) -> Result<(), &'static str> {
        let fighter = self.gameplay.players.get(id).ok_or("unknown_player")?;
        if fighter.is_bot {
            return Err("bot_leave");
        }
        self.gameplay.players.remove(id);
        Ok(())
    }

    fn set_roster(&mut self, levels: &[u8]) -> Result<(), &'static str> {
        self.gameplay.roster = levels
            .iter()
            .copied()
            .filter(|level| (1..=10).contains(level))
            .collect();
        Ok(())
    }

    fn select_spawn(&mut self, id: &str, tile_x: i32, tile_y: i32) -> Result<(), &'static str> {
        let phase = self.gameplay.players.get(id).ok_or("unknown_player")?.phase;
        if phase == LifePhase::Alive {
            return Err("spawn_not_allowed");
        }
        if !self.spawnable(tile_x, tile_y, id) {
            return Err("invalid_spawn");
        }
        let until = self.now_ms().saturating_add(COUNTDOWN_MS);
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        fighter.x = tile_x as f32 + 0.5;
        fighter.y = tile_y as f32 + 0.5;
        fighter.phase = LifePhase::Countdown;
        fighter.elevation = 0.0;
        fighter.running = false;
        fighter.climb = 0;
        fighter.countdown_until_ms = until;
        fighter.hp = 0;
        fighter.move_x = 0.0;
        fighter.move_y = 0.0;
        Ok(())
    }

    fn set_input(
        &mut self,
        id: &str,
        move_x: f32,
        move_y: f32,
        aim: f32,
    ) -> Result<(), &'static str> {
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        if fighter.phase != LifePhase::Alive || fighter.hp <= 0 || fighter.pack.dog_suppressed {
            return Err("move_blocked");
        }
        let moving = move_x.abs() + move_y.abs() >= STILL_EPSILON;
        if moving {
            if fighter.channel_until_ms > 0 && !fighter.inside {
                fighter.channel_until_ms = 0;
                fighter.shop_id.clear();
            }
            fighter.still_since_ms = None;
            fighter.still_ready = false;
        }
        fighter.client_pose = false;
        fighter.elevation = 0.0;
        fighter.running = false;
        fighter.climb = 0;
        fighter.move_x = move_x;
        fighter.move_y = move_y;
        fighter.aim = aim;
        Ok(())
    }

    fn melee(&mut self, id: &str) -> Result<(), &'static str> {
        if self.gameplay.ceasefire {
            return Err("global_ceasefire");
        }
        let attacker = self
            .gameplay
            .players
            .get(id)
            .ok_or("unknown_player")?
            .clone();
        if attacker.pack.dog_suppressed {
            return Err("dog_suppressed");
        }
        if attacker.phase != LifePhase::Alive || attacker.hp <= 0 {
            return Err("attack_blocked");
        }
        let now_ms = self.now_ms();
        let scale = outgoing_scale(&attacker, now_ms, true);
        let amount = settle_melee(bot_melee_base(&attacker).unwrap_or(KNIFE_DAMAGE), scale);
        let mut hit: Option<String> = None;
        for (pid, target) in &self.gameplay.players {
            if pid == id || target.hp <= 0 || target.phase != LifePhase::Alive || target.inside {
                continue;
            }
            if target.invincible_until_ms > self.now_ms() {
                continue;
            }
            let dx = target.x - attacker.x;
            let dy = target.y - attacker.y;
            let dist = (dx * dx + dy * dy).sqrt();
            if dist > MELEE_RANGE || dist < 0.001 {
                continue;
            }
            if angle_diff(dy.atan2(dx), attacker.aim).abs() > MELEE_HALF_ANGLE {
                continue;
            }
            hit = Some(pid.clone());
            break;
        }
        self.chip_melee_cell(&attacker);
        let Some(target_id) = hit else {
            return Ok(());
        };
        let new_hp = {
            let target = self
                .gameplay
                .players
                .get_mut(&target_id)
                .ok_or("unknown_player")?;
            let new_hp = (target.hp - amount).max(0);
            let died = new_hp <= 0 && target.phase == LifePhase::Alive;
            target.hp = new_hp;
            if died {
                drop_inventory(
                    target,
                    &mut self.gameplay.drops,
                    &mut self.gameplay.next_drop,
                    now_ms,
                );
                target.gold = 0;
                target.phase = LifePhase::Selecting;
                target.invincible_until_ms = 0;
                target.move_x = 0.0;
                target.move_y = 0.0;
                clear_loadout(target);
            } else if target.channel_until_ms > 0 {
                target.channel_until_ms = 0;
                target.shop_id.clear();
                target.still_since_ms = None;
                target.still_ready = false;
            }
            (new_hp, died)
        };
        let (new_hp, died) = new_hp;
        self.gameplay.damages.push(Damage {
            attacker: id.to_string(),
            target: target_id,
            amount,
            new_hp,
        });
        if died && KILL_GOLD > 0 {
            if let Some(killer) = self.gameplay.players.get_mut(id) {
                killer.gold = killer.gold.saturating_add(KILL_GOLD);
                self.gameplay.economy.kill_gold_paid = self
                    .gameplay
                    .economy
                    .kill_gold_paid
                    .saturating_add(KILL_GOLD as u32);
            }
        }
        Ok(())
    }

    fn attack(&mut self, id: &str) -> Result<(), &'static str> {
        self.attack_with_result(id, None, None)
    }

    fn attack_with_result(
        &mut self,
        id: &str,
        result: Option<(Option<String>, Option<[i32; 2]>, i32)>,
        sight: Option<[f32; 4]>,
    ) -> Result<(), &'static str> {
        self.attack_with_shots(id, result, sight, None)
    }

    /// `shots`: the client's own launch direction for each pellet ([yaw, pitch], radians).
    /// When a client shot carries them they are used exactly as sent: no server spread,
    /// no server pellet fan (Client-Trusted Architecture). Without them (bots, legacy
    /// input, older clients) the server spreads around `aim` as before.
    fn attack_with_shots(
        &mut self,
        id: &str,
        result: Option<(Option<String>, Option<[i32; 2]>, i32)>,
        sight: Option<[f32; 4]>,
        shots: Option<Vec<[f32; 2]>>,
    ) -> Result<(), &'static str> {
        fire_trace(id, "recv");
        if self.gameplay.ceasefire {
            return Err("global_ceasefire");
        }
        let attacker = self
            .gameplay
            .players
            .get(id)
            .ok_or("unknown_player")?
            .clone();
        if attacker.phase != LifePhase::Alive || attacker.hp <= 0 {
            return Err("attack_blocked");
        }
        if attacker.inside {
            fire_trace(id, "drop:inside");
            return Ok(());
        }
        if attacker.channel_until_ms > self.now_ms() {
            if let Some(fighter) = self.gameplay.players.get_mut(id) {
                fighter.channel_until_ms = 0;
                fighter.shop_id.clear();
                fighter.still_since_ms = None;
                fighter.still_ready = false;
            }
        }
        let now_ms = self.now_ms();
        // Client-trust model: a shot the client reports (clientAttack) is taken
        // as fired. Reload, weapon-switch, fire-rate and magazine limits are the
        // client's job; they only gate the server's own attacks (bots, legacy input).
        let client_shot = result.is_some();
        if !client_shot && (attacker.reloading_until_ms > now_ms || attacker.weapon_switch_until_ms > now_ms) {
            fire_trace(id, &format!("drop:reloading_or_switching reload_left={} switch_left={}", attacker.reloading_until_ms.saturating_sub(now_ms), attacker.weapon_switch_until_ms.saturating_sub(now_ms)));
            return Ok(());
        }
        let weapon = self.active_weapon(&attacker);
        let interval = if weapon.fire_rate > 0.0 {
            (1000.0 / weapon.fire_rate) as u64
        } else {
            250
        };
        // Shots are timed on the client; network jitter can deliver one a few
        // milliseconds early. Accept it within a small tolerance but advance the
        // cadence by a full interval, so the average fire rate is still enforced.
        let cadence = if client_shot { Some(now_ms) } else { fire_cadence(attacker.last_attack_ms, now_ms, interval) };
        let Some(fired_at) = cadence else {
            fire_trace(id, &format!("drop:fire_interval elapsed={} interval={}", now_ms.saturating_sub(attacker.last_attack_ms), interval));
            return Ok(());
        };
        if weapon.id.is_empty() {
            fire_trace(id, "drop:unarmed");
            return Ok(());
        }
        if weapon.melee {
            if let Some(fighter) = self.gameplay.players.get_mut(id) {
                fighter.last_attack_ms = fired_at;
            }
            if let Some((target, cell, damage)) = result {
                self.apply_client_hit(id, target, cell, damage, true);
                return Ok(());
            }
            return self.melee(id);
        }
        if attacker.ammo_in_mag == 0 && !client_shot {
            fire_trace(id, "drop:empty_magazine");
            return Ok(());
        }
        let scale = outgoing_scale(&attacker, now_ms, false);
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.last_attack_ms = fired_at;
            fighter.ammo_in_mag = fighter.ammo_in_mag.saturating_sub(1);
            fire_trace(id, &format!("fired:mag={}", fighter.ammo_in_mag));
            persist_ammo(fighter);
        }
        let launches: Vec<(f32, Option<f32>)> = match shots {
            Some(list) if client_shot && !list.is_empty() => list.iter().map(|s| (s[0], Some(s[1]))).collect(),
            _ => self.shot_angles(attacker.aim, weapon).into_iter().map(|a| (a, None)).collect(),
        };
        let x = attacker.x + sight.map_or(0.0, |v| v[0]);
        let y = attacker.y + sight.map_or(0.0, |v| v[2]);
        for (angle, pitch) in launches {
            let speed = weapon.bullet_speed;
            let serial = self.gameplay.next_bullet;
            self.gameplay.next_bullet = self.gameplay.next_bullet.saturating_add(1);
            self.gameplay.bullets.push(Bullet {
                id: format!("b-{serial}"),
                owner_id: id.to_string(),
                x,
                y,
                vx: angle.cos() * speed,
                vy: angle.sin() * speed,
                range_left: weapon.range,
                damage: weapon.damage,
                attacker_scale: scale,
                client_launch: result
                    .as_ref()
                    .map(|_| [x, y, weapon.range]),
                flight: sight.map(|v| [v[1], pitch.unwrap_or(v[3])]),
            });
        }
        Ok(())
    }

    fn reload(&mut self, id: &str) -> Result<(), &'static str> {
        let now_ms = self.now_ms();
        let fighter = self
            .gameplay
            .players
            .get(id)
            .ok_or("unknown_player")?
            .clone();
        if fighter.hp <= 0 || fighter.phase != LifePhase::Alive {
            return Ok(());
        }
        if fighter.reloading_until_ms > now_ms {
            return Ok(());
        }
        let weapon = self.active_weapon(&fighter);
        if weapon.melee || fighter.ammo_in_mag >= weapon.magazine || fighter.ammo_reserve == 0 {
            return Ok(());
        }
        let reload_ms = (weapon.reload_sec.max(0.1) * 1000.0) as u64;
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.reloading_until_ms = now_ms.saturating_add(reload_ms);
        }
        Ok(())
    }

    fn select_slot(&mut self, id: &str, slot: u8) -> Result<(), &'static str> {
        let now_ms = self.now_ms();
        let fighter = self
            .gameplay
            .players
            .get(id)
            .ok_or("unknown_player")?
            .clone();
        if fighter.hp <= 0 || fighter.weapon_switch_until_ms > now_ms || fighter.active_slot == slot
        {
            return Ok(());
        }
        if !(1..=3).contains(&slot) {
            return Err("bad_weapon_slot");
        }
        let empty = slot_empty(&fighter, slot);
        if empty {
            return Err("empty_weapon_slot");
        }
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.weapon_switch_slot = slot;
            fighter.weapon_switch_until_ms = now_ms.saturating_add(WEAPON_SWITCH_MS);
        }
        Ok(())
    }

    fn grant(&mut self, id: &str, weapon_id: &str) -> Result<(), &'static str> {
        let weapon = weapon_by_id(weapon_id)
            .filter(|weapon| !weapon.melee)
            .ok_or("attack_blocked")?;
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        persist_ammo(fighter);
        if weapon.slot == 2 {
            fighter.secondary = weapon.id.to_string();
            fighter.secondary_mag = 0;
            fighter.secondary_reserve = fighter.secondary_reserve.saturating_add(weapon.ammo_grant);
        } else {
            fighter.primary = weapon.id.to_string();
            fighter.primary_mag = 0;
            fighter.primary_reserve = fighter.primary_reserve.saturating_add(weapon.ammo_grant);
        }
        fighter.active_slot = weapon.slot;
        fighter.reloading_until_ms = 0;
        sync_ammo(fighter);
        Ok(())
    }

    fn active_weapon(&self, fighter: &Fighter) -> Weapon {
        weapon_by_id(held_weapon(fighter)).unwrap_or(UNARMED)
    }

    /// Server-side spread, only for shots the server originates (bots, legacy input).
    /// The client mirrors spread_deg / pellets / fan_deg in client/prediction/local_combat.gd
    /// (SHOT_PATTERN) and computes its own pellets around the barrel.
    fn shot_angles(&mut self, aim: f32, weapon: Weapon) -> Vec<f32> {
        let count = weapon.pellets.max(1);
        if count <= 1 {
            return vec![aim + self.uniform_deg(weapon.spread_deg.abs()).to_radians()];
        }
        let half = weapon.fan_deg.abs() * 0.5;
        let sector = 2.0 * half / count as f32;
        (0..count)
            .map(|i| aim + (-half + (i as f32 + 0.5) * sector + self.uniform_deg(sector * 0.5)).to_radians())
            .collect()
    }

    fn uniform_deg(&mut self, limit: f32) -> f32 {
        if limit <= f32::EPSILON {
            return 0.0;
        }
        let bits = (self.step_rng() >> 40) & 0x00FF_FFFF;
        let unit = bits as f32 / 16777215.0;
        -limit + unit * (limit * 2.0)
    }

    fn step_rng(&mut self) -> u64 {
        let mut x = self.gameplay.rng;
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        self.gameplay.rng = x;
        x
    }

    fn chip_melee_cell(&mut self, attacker: &Fighter) {
        let range = MELEE_RANGE;
        let reach = range.ceil() as i32;
        let origin_x = attacker.x.floor() as i32;
        let origin_y = attacker.y.floor() as i32;
        let mut best: Option<(i32, i32, f32)> = None;
        for dy in -reach..=reach {
            for dx in -reach..=reach {
                let tx = origin_x + dx;
                let ty = origin_y + dy;
                let Some(cell) = self
                    .gameplay
                    .cells
                    .iter()
                    .find(|cell| cell.x == tx && cell.y == ty)
                else {
                    continue;
                };
                if !cell.destructible() || cell.hp <= 0 {
                    continue;
                }
                let cx = tx as f32 + 0.5;
                let cy = ty as f32 + 0.5;
                let ddx = cx - attacker.x;
                let ddy = cy - attacker.y;
                let dist = (ddx * ddx + ddy * ddy).sqrt();
                if dist > range || dist < 0.05 {
                    continue;
                }
                if angle_diff(ddy.atan2(ddx), attacker.aim).abs() > MELEE_HALF_ANGLE {
                    continue;
                }
                if best.is_none_or(|(_, _, best_dist)| dist < best_dist) {
                    best = Some((tx, ty, dist));
                }
            }
        }
        if let Some((tx, ty, _)) = best {
            let hp = self
                .gameplay
                .cells
                .iter()
                .find(|cell| cell.x == tx && cell.y == ty)
                .map(|cell| cell.hp)
                .unwrap_or(0);
            self.damage_cell(tx, ty, hp.max(1));
        }
    }

    fn damage_cell(&mut self, x: i32, y: i32, amount: i32) -> bool {
        let broken = {
            let Some(cell) = self
                .gameplay
                .cells
                .iter_mut()
                .find(|cell| cell.x == x && cell.y == y)
            else {
                return false;
            };
            if !cell.destructible() || cell.hp <= 0 {
                return false;
            }
            let dealt = if cell.hit_damage() > 0 {
                cell.hit_damage()
            } else {
                amount.max(0)
            };
            cell.hp -= dealt;
            if cell.hp <= 0 {
                cell.hp = 0;
                Some(cell.kind.clone())
            } else {
                None
            }
        };
        if let Some(kind) = broken {
            self.spawn_loot(x, y, &kind);
            true
        } else {
            false
        }
    }

    fn apply_client_hit(
        &mut self,
        owner: &str,
        target: Option<String>,
        cell: Option<[i32; 2]>,
        damage: i32,
        melee: bool,
    ) {
        if self.gameplay.ceasefire {
            return;
        }
        if let Some([x, y]) = cell {
            let amount = if melee {
                self.gameplay
                    .cells
                    .iter()
                    .find(|cell| cell.x == x && cell.y == y)
                    .map_or(0, |cell| cell.hp)
            } else {
                damage
            };
            self.damage_cell(x, y, amount);
        }
        if let Some(target) = target {
            if let Some(body) = self.gameplay.players.get(&target) {
                if body.phase == LifePhase::Alive {
                    let amount = if melee { damage.min(body.hp) } else { damage };
                    self.apply_ranged_hit(&target, owner, amount);
                }
            }
        }
    }

    pub fn client_combat_stats(&self, id: &str) -> Option<(i32, f32, u64)> {
        let body = self.gameplay.players.get(id)?;
        Some((
            settle_melee(KNIFE_DAMAGE, outgoing_scale(body, self.now_ms(), true)),
            armor_reduction(body),
            body.invincible_until_ms.saturating_sub(self.now_ms()),
        ))
    }

    fn step_bullets(&mut self) {
        let dt = 1.0 / TICK_RATE_HZ as f32;
        let now_ms = self.now_ms();
        let mut incoming = std::mem::take(&mut self.gameplay.bullets);
        let mut keep = Vec::new();
        for mut bullet in incoming.drain(..) {
            if bullet.client_launch.is_some() {
                let speed = bullet.vx.hypot(bullet.vy);
                let travel_dt = dt.min(bullet.range_left.max(0.0) / speed);
                let horizontal = bullet.flight.map_or(1.0, |f| f[1].cos());
                bullet.x += bullet.vx * travel_dt * horizontal;
                bullet.y += bullet.vy * travel_dt * horizontal;
                bullet.range_left -= speed * dt;
                // Allow the owner time to report its final sweep after network transit.
                if bullet.range_left > -speed * 2.0 {
                    keep.push(bullet);
                }
                continue;
            }
            let mut remove = false;
            for _ in 0..BULLET_SUBSTEPS {
                let sub_dt = dt / BULLET_SUBSTEPS as f32;
                let step_dist = (bullet.vx * bullet.vx + bullet.vy * bullet.vy).sqrt() * sub_dt;
                bullet.x += bullet.vx * sub_dt;
                bullet.y += bullet.vy * sub_dt;
                bullet.range_left -= step_dist;
                if bullet.range_left <= 0.0 {
                    remove = true;
                    break;
                }
                let tx = bullet.x.floor() as i32;
                let ty = bullet.y.floor() as i32;
                if self.solid_wall(tx, ty) || self.shop_blocks(tx, ty) {
                    remove = true;
                    break;
                }
                let mut hit_player: Option<String> = None;
                for (pid, fighter) in &self.gameplay.players {
                    if pid == &bullet.owner_id
                        || fighter.hp <= 0
                        || fighter.phase != LifePhase::Alive
                    {
                        continue;
                    }
                    if fighter.inside || fighter.invincible_until_ms > now_ms {
                        continue;
                    }
                    let dist =
                        ((bullet.x - fighter.x).powi(2) + (bullet.y - fighter.y).powi(2)).sqrt();
                    if dist < BULLET_HIT_RADIUS {
                        hit_player = Some(pid.clone());
                        break;
                    }
                }
                if let Some(target_id) = hit_player {
                    let reduction = self
                        .gameplay
                        .players
                        .get(&target_id)
                        .map(armor_reduction)
                        .unwrap_or(0.0);
                    let dealt = settle_ranged(bullet.damage, bullet.attacker_scale, reduction);
                    let owner = bullet.owner_id.clone();
                    self.apply_ranged_hit(&target_id, &owner, dealt);
                    remove = true;
                    break;
                }
                let cell_hit = self
                    .gameplay
                    .cells
                    .iter()
                    .find(|cell| cell.x == tx && cell.y == ty)
                    .map(|cell| (cell.destructible() && cell.hp > 0, cell.blocks_projectile()));
                if let Some((destructible, blocks)) = cell_hit {
                    if destructible {
                        let tile_damage = settle_ranged(bullet.damage, bullet.attacker_scale, 0.0);
                        self.damage_cell(tx, ty, tile_damage);
                        remove = true;
                        break;
                    }
                    if blocks {
                        remove = true;
                        break;
                    }
                }
            }
            if !remove {
                keep.push(bullet);
            }
        }
        self.gameplay.bullets = keep;
    }

    fn apply_ranged_hit(&mut self, target_id: &str, owner_id: &str, dealt: i32) {
        let now_ms = self.now_ms();
        if self.gameplay.ceasefire {
            return;
        }
        let Some(target) = self.gameplay.players.get_mut(target_id) else {
            return;
        };
        target.hp = target.hp.saturating_sub(dealt);
        let new_hp = target.hp;
        let died = new_hp <= 0 && target.phase == LifePhase::Alive;
        if died {
            drop_inventory(
                target,
                &mut self.gameplay.drops,
                &mut self.gameplay.next_drop,
                now_ms,
            );
            target.gold = 0;
            target.phase = LifePhase::Selecting;
            target.invincible_until_ms = 0;
            target.move_x = 0.0;
            target.move_y = 0.0;
            clear_loadout(target);
        } else if target.channel_until_ms > 0 {
            target.channel_until_ms = 0;
            target.shop_id.clear();
            target.still_since_ms = None;
            target.still_ready = false;
        }
        self.gameplay.damages.push(Damage {
            attacker: owner_id.to_string(),
            target: target_id.to_string(),
            amount: dealt,
            new_hp,
        });
        if died && owner_id != target_id && KILL_GOLD > 0 {
            if let Some(killer) = self.gameplay.players.get_mut(owner_id) {
                killer.gold = killer.gold.saturating_add(KILL_GOLD);
                self.gameplay.economy.kill_gold_paid = self
                    .gameplay
                    .economy
                    .kill_gold_paid
                    .saturating_add(KILL_GOLD as u32);
            }
        }
    }

    fn tick_regen(&mut self) {
        if self.gameplay.players.is_empty() {
            return;
        }
        let now = self.now_ms();
        self.schedule_regen(now);
        self.resolve_regen(now);
    }

    fn schedule_regen(&mut self, now: u64) {
        if !self.gameplay.economy.pending.is_empty() {
            return;
        }
        if self.gameplay.economy.last_regen_ms == 0 {
            self.gameplay.economy.last_regen_ms = now;
            return;
        }
        if now.saturating_sub(self.gameplay.economy.last_regen_ms) < REGEN_INTERVAL_MS {
            return;
        }
        self.gameplay.economy.last_regen_ms = now;
        let current = count_resources(&self.gameplay.cells);
        let deficit = self
            .gameplay
            .economy
            .initial_resources
            .saturating_sub(current) as i64;
        let desired = deficit - self.gameplay.economy.kill_gold_paid as i64
            + self.gameplay.economy.ammo_gold_spent as i64;
        self.gameplay.economy.kill_gold_paid = 0;
        self.gameplay.economy.ammo_gold_spent = 0;
        let raw = desired.clamp(0, deficit) as u32;
        let budget = ((raw as f32) * REGEN_BUDGET_RATIO).floor() as u32;
        if budget == 0 {
            return;
        }
        let choices = ["crate", "grass", "brick"];
        let warning_end = now.saturating_add(BOMB_WARNING_MS);
        let mut remaining = budget;
        let mut reserved: Vec<(i32, i32)> = Vec::new();
        let (region_x, region_y, region_w, region_h) = self.play_region();
        let base_bombs = (region_w as u32 / BOMB_WIDTH_DIVISOR).max(1);
        let max_bombs = if BOMB_EXTRA_MAX == 0 {
            base_bombs
        } else {
            self.gen_u32(base_bombs, base_bombs.saturating_add(BOMB_EXTRA_MAX))
        };
        for _ in 0..80 {
            if self.gameplay.economy.pending.len() as u32 >= max_bombs || remaining == 0 {
                break;
            }
            let upper = remaining.min(MAX_CLUMP).max(1);
            let lower = MIN_CLUMP.min(upper);
            let side = if lower == upper {
                lower
            } else {
                self.gen_u32(lower, upper)
            };
            let max_x = (region_w as u32).saturating_sub(side + 1);
            let max_y = (region_h as u32).saturating_sub(side + 1);
            if max_x < 1 || max_y < 1 {
                break;
            }
            let ox = region_x + self.gen_u32(1, max_x) as i32;
            let oy = region_y + self.gen_u32(1, max_y) as i32;
            let kind = choices[self.gen_u32(0, choices.len() as u32 - 1) as usize];
            let mut cells = Vec::new();
            for dy in 0..side {
                for dx in 0..side {
                    if remaining == 0 {
                        break;
                    }
                    let x = ox + dx as i32;
                    let y = oy + dy as i32;
                    if reserved.contains(&(x, y)) || !self.placeable_ground(x, y) {
                        continue;
                    }
                    if self.gen_bool(CLUMP_KEEP) {
                        cells.push(PlannedCell {
                            x,
                            y,
                            kind: kind.to_string(),
                        });
                        reserved.push((x, y));
                        remaining -= 1;
                    }
                }
            }
            if cells.is_empty() && self.placeable_ground(ox, oy) && !reserved.contains(&(ox, oy)) {
                cells.push(PlannedCell {
                    x: ox,
                    y: oy,
                    kind: kind.to_string(),
                });
                reserved.push((ox, oy));
                remaining -= 1;
            }
            if cells.is_empty() {
                continue;
            }
            let (x, y, radius) = bomb_circle(&cells);
            let id = self.alloc_bomb_id();
            self.gameplay.economy.pending.push(PendingBomb {
                id,
                ends_at_ms: warning_end,
                x,
                y,
                radius,
                cells,
            });
        }
    }

    fn resolve_regen(&mut self, now: u64) {
        let pending = std::mem::take(&mut self.gameplay.economy.pending);
        let mut remain = Vec::new();
        for bomb in pending {
            if now < bomb.ends_at_ms {
                remain.push(bomb);
                continue;
            }
            for cell in &bomb.cells {
                if !self.placeable_ground(cell.x, cell.y) {
                    continue;
                }
                // Regeneration must never kill a player. This matters most
                // when a client is climbing onto a destructible box: its
                // reported height can be between ground and the box top while
                // the restore timer expires. Skip that cell for this cycle
                // rather than creating an obstacle through the player.
                let occupied = self.gameplay.players.values().any(|fighter| {
                    !fighter.inside
                        && fighter.hp > 0
                        && fighter.phase == LifePhase::Alive
                        && fighter.x.floor() as i32 == cell.x
                        && fighter.y.floor() as i32 == cell.y
                });
                if occupied {
                    continue;
                }
                self.restore_cell(cell.x, cell.y, &cell.kind);
            }
        }
        self.gameplay.economy.pending = remain;
    }

    fn restore_cell(&mut self, x: i32, y: i32, kind: &str) {
        let hp = regen_hp(kind);
        if let Some(cell) = self
            .gameplay
            .cells
            .iter_mut()
            .find(|cell| cell.x == x && cell.y == y)
        {
            cell.kind = kind.to_string();
            cell.hp = hp;
            return;
        }
        self.gameplay.cells.push(Cell {
            x,
            y,
            kind: kind.to_string(),
            hp,
        });
    }

    pub(crate) fn placeable_ground(&self, x: i32, y: i32) -> bool {
        let (width, height) = self.map_span();
        if x <= 0 || y <= 0 || x + 1 >= width || y + 1 >= height {
            return false;
        }
        if self.code_at(x, y) != Some(0) || self.shop_blocks(x, y) {
            return false;
        }
        !self
            .gameplay
            .cells
            .iter()
            .any(|cell| cell.x == x && cell.y == y && cell.blocks_movement())
    }

    fn alloc_bomb_id(&mut self) -> String {
        self.gameplay.economy.next_bomb = self.gameplay.economy.next_bomb.saturating_add(1);
        format!("regen_{}", self.gameplay.economy.next_bomb)
    }

    fn gen_u32(&mut self, low: u32, high: u32) -> u32 {
        if high <= low {
            return low;
        }
        let span = (high - low + 1) as u64;
        low + (self.step_rng() % span) as u32
    }

    fn gen_bool(&mut self, chance: f32) -> bool {
        self.unit_rng() < chance
    }

    pub fn sees(&self, viewer_id: &str, x: f32, y: f32) -> bool {
        let Some(body) = self.gameplay.players.get(viewer_id) else {
            return false;
        };
        if body.inside || body.hp <= 0 || body.phase != LifePhase::Alive {
            return false;
        }
        let profile = crate::vision::vision_profile(head_level(&body.pack.head));
        crate::vision::can_see_point(body.x, body.y, body.aim, profile, x, y, &|tx, ty| {
            self.sight_block(tx, ty)
        })
    }

    pub fn set_no_fog(&mut self, enabled: bool) {
        self.interest.set_no_fog(enabled);
    }

    pub(crate) fn show_world_without_fog(&self, viewer_id: &str) -> bool {
        self.interest.no_fog()
            && self
                .gameplay
                .players
                .get(viewer_id)
                .is_some_and(|body| !body.inside)
    }

    /// No-fog removes occlusion. On a baked world it keeps a subscription
    /// radius, as actors already do: 13k map-wide cells per view are too much.
    fn no_fog_reaches(&self, viewer_id: &str, x: f32, y: f32) -> bool {
        if !self.show_world_without_fog(viewer_id) {
            return false;
        }
        if self.baked.is_none() {
            return true;
        }
        self.gameplay.players.get(viewer_id).is_some_and(|body| {
            (body.x - x).abs() <= NO_FOG_BAKED_REACH && (body.y - y).abs() <= NO_FOG_BAKED_REACH
        })
    }

    pub fn visible_cells(&self, viewer_id: &str) -> Vec<Cell> {
        self.gameplay
            .cells
            .iter()
            .filter(|cell| {
                (cell.hp > 0 || cell.kind == "water")
                    && (self.no_fog_reaches(viewer_id, cell.x as f32 + 0.5, cell.y as f32 + 0.5)
                        || self.sees(viewer_id, cell.x as f32 + 0.5, cell.y as f32 + 0.5))
            })
            .cloned()
            .collect()
    }

    pub fn visible_bombs(&self, viewer_id: &str) -> Vec<PendingBomb> {
        self.gameplay
            .economy
            .pending
            .iter()
            .filter(|bomb| {
                self.no_fog_reaches(viewer_id, bomb.x, bomb.y)
                    || self.sees(viewer_id, bomb.x, bomb.y)
                    || bomb
                        .cells
                        .iter()
                        .any(|cell| self.sees(viewer_id, cell.x as f32 + 0.5, cell.y as f32 + 0.5))
            })
            .cloned()
            .collect()
    }

    fn sight_block(&self, x: i32, y: i32) -> bool {
        let (width, height) = self.map_span();
        if x < 0 || y < 0 || x >= width || y >= height {
            return true;
        }
        if self.code_at(x, y) == Some(1) || self.shop_blocks(x, y) {
            return true;
        }
        self.gameplay
            .cells
            .iter()
            .any(|cell| cell.x == x && cell.y == y && cell.blocks_sight())
    }

    fn active_plan(&self) -> Vec<u8> {
        if !BOTS_ENABLED {
            return Vec::new();
        }
        if self.gameplay.self_play {
            return vec![10; SELF_PLAY_BOTS];
        }
        let mut plan = self.gameplay.roster.clone();
        let humans = self
            .gameplay
            .players
            .values()
            .filter(|fighter| !fighter.is_bot)
            .count();
        if humans == 0 {
            plan.clear();
        } else {
            let drop = humans.min(plan.len());
            plan.truncate(plan.len().saturating_sub(drop));
        }
        if plan.len() > MAX_PLAN {
            plan.truncate(MAX_PLAN);
        }
        plan
    }

    fn sync_bots(&mut self) {
        let plan = self.active_plan();
        let mut unmatched: Vec<(String, u8)> = self
            .gameplay
            .players
            .iter()
            .filter(|(_, fighter)| fighter.is_bot)
            .map(|(id, fighter)| (id.clone(), fighter.level))
            .collect();
        let mut needed = Vec::new();
        for level in plan {
            if let Some(index) = unmatched.iter().position(|(_, current)| *current == level) {
                unmatched.remove(index);
            } else {
                needed.push(level);
            }
        }
        for (id, _) in unmatched {
            self.gameplay.players.remove(&id);
        }
        for level in needed {
            let serial = self.gameplay.next_bot;
            self.gameplay.next_bot = self.gameplay.next_bot.saturating_add(1);
            let mut fighter = fresh_fighter();
            fighter.is_bot = true;
            fighter.level = level.clamp(1, 10);
            fighter.hp = 0;
            fighter.phase = LifePhase::Selecting;
            self.gameplay
                .players
                .insert(format!("bot-{serial:08x}"), fighter);
        }
    }

    fn respawn_bots(&mut self) {
        let now_ms = self.now_ms();
        let ids: Vec<String> = self
            .gameplay
            .players
            .iter()
            .filter(|(_, fighter)| fighter.is_bot && fighter.phase == LifePhase::Selecting)
            .map(|(id, _)| id.clone())
            .collect();
        for id in ids {
            let Some((tile_x, tile_y)) = self.pick_bot_tile(&id) else {
                continue;
            };
            let Some(fighter) = self.gameplay.players.get_mut(&id) else {
                continue;
            };
            fighter.x = tile_x as f32 + 0.5;
            fighter.y = tile_y as f32 + 0.5;
            fighter.hp = INITIAL_HP;
            fighter.gold = 0;
            fighter.phase = LifePhase::Alive;
            fighter.countdown_until_ms = 0;
            fighter.invincible_until_ms = now_ms.saturating_add(INVINCIBLE_MS);
            fighter.move_x = 0.0;
            fighter.move_y = 0.0;
            fighter.inside = false;
            fighter.channel_until_ms = 0;
            fighter.last_think_ms = 0;
            clear_loadout(fighter);
        }
    }

    fn pick_bot_tile(&mut self, id: &str) -> Option<(i32, i32)> {
        let (region_x, region_y, region_w, region_h) = self.play_region();
        for _ in 0..80 {
            let x = region_x + self.gen_u32(1, region_w as u32 - 2) as i32;
            let y = region_y + self.gen_u32(1, region_h as u32 - 2) as i32;
            if self.spawnable(x, y, id) {
                return Some((x, y));
            }
        }
        for y in region_y + 1..region_y + region_h - 1 {
            for x in region_x + 1..region_x + region_w - 1 {
                if self.spawnable(x, y, id) {
                    return Some((x, y));
                }
            }
        }
        None
    }

    fn drive_bots(&mut self) {
        let now_ms = self.now_ms();
        let ids: Vec<String> = self
            .gameplay
            .players
            .iter()
            .filter(|(_, fighter)| {
                fighter.is_bot
                    && fighter.phase == LifePhase::Alive
                    && fighter.hp > 0
                    && !fighter.inside
            })
            .map(|(id, _)| id.clone())
            .collect();
        for id in ids {
            let (level, last) = {
                let fighter = &self.gameplay.players[&id];
                (fighter.level, fighter.last_think_ms)
            };
            if last > 0 && now_ms.saturating_sub(last) < bot_think_ms(level) {
                continue;
            }
            if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                fighter.last_think_ms = now_ms;
            }
            let (move_x, move_y, aim, fire) = self.bot_choice(&id);
            let _ = self.set_input(&id, move_x, move_y, aim);
            if fire {
                let _ = self.attack(&id);
            }
        }
    }

    fn bot_choice(&self, id: &str) -> (f32, f32, f32, bool) {
        let fighter = &self.gameplay.players[id];
        let x = fighter.x;
        let y = fighter.y;
        let aim = fighter.aim;
        if let Some((tx, ty, dist)) = self.nearest_enemy(id, x, y) {
            if dist <= FIGHT_RANGE {
                return steer(x, y, tx, ty, dist, aim);
            }
        }
        if let Some((tx, ty, dist)) = self.nearest_resource(x, y) {
            return steer(x, y, tx, ty, dist, aim);
        }
        (0.0, 0.0, aim, false)
    }

    fn nearest_enemy(&self, id: &str, x: f32, y: f32) -> Option<(f32, f32, f32)> {
        let mut best: Option<(f32, f32, f32)> = None;
        for (other_id, other) in &self.gameplay.players {
            if other_id == id || other.hp <= 0 || other.phase != LifePhase::Alive || other.inside {
                continue;
            }
            let dist = ((other.x - x).powi(2) + (other.y - y).powi(2)).sqrt();
            if best.map(|(_, _, current)| dist < current).unwrap_or(true) {
                best = Some((other.x, other.y, dist));
            }
        }
        best
    }

    fn nearest_resource(&self, x: f32, y: f32) -> Option<(f32, f32, f32)> {
        let mut best: Option<(f32, f32, f32)> = None;
        for cell in &self.gameplay.cells {
            if !cell.is_resource() {
                continue;
            }
            let tx = cell.x as f32 + 0.5;
            let ty = cell.y as f32 + 0.5;
            let dist = ((tx - x).powi(2) + (ty - y).powi(2)).sqrt();
            if dist > 48.0 {
                continue;
            }
            if best.map(|(_, _, current)| dist < current).unwrap_or(true) {
                best = Some((tx, ty, dist));
            }
        }
        best
    }

    fn tick_once(&mut self) {
        let started = Instant::now();
        self.gameplay.now_ns = self.gameplay.now_ns.saturating_add(STEP_NS);
        self.gameplay.tick = self.gameplay.tick.saturating_add(1);
        let now_ms = self.now_ms();
        self.sync_bots();
        self.respawn_bots();
        let due: Vec<(String, i32, i32)> = self
            .gameplay
            .players
            .iter()
            .filter_map(|(id, fighter)| {
                if fighter.phase == LifePhase::Countdown && now_ms >= fighter.countdown_until_ms {
                    Some((
                        id.clone(),
                        fighter.x.floor() as i32,
                        fighter.y.floor() as i32,
                    ))
                } else {
                    None
                }
            })
            .collect();
        for (id, tile_x, tile_y) in due {
            if !self.spawnable(tile_x, tile_y, &id) {
                if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                    fighter.hp = 0;
                    fighter.phase = LifePhase::Selecting;
                    fighter.invincible_until_ms = 0;
                    fighter.move_x = 0.0;
                    fighter.move_y = 0.0;
                }
                self.gameplay.notes.push(SliceNote {
                    player_id: id,
                    code: "spawn_blocked".to_string(),
                });
                continue;
            }
            if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                fighter.phase = LifePhase::Alive;
                fighter.hp = INITIAL_HP;
                fighter.invincible_until_ms = now_ms.saturating_add(INVINCIBLE_MS);
            }
        }
        self.finish_switches();
        self.tick_shop();
        self.finish_reloads();
        self.tick_regen();
        let step_ms = self.clock_step_ms();
        self.tick_food(step_ms);
        self.tick_satiety();
        self.drive_bots();
        let ids: Vec<String> = self.gameplay.players.keys().cloned().collect();
        for id in ids {
            self.move_one(&id);
        }
        self.step_bullets();
        self.expire_death_boxes(now_ms);
        self.pick_up();
        self.last_tick_ns = started.elapsed().as_nanos();
    }

    fn finish_switches(&mut self) {
        let now_ms = self.now_ms();
        let ids: Vec<String> = self.gameplay.players.keys().cloned().collect();
        for id in ids {
            let Some(fighter) = self.gameplay.players.get(&id) else {
                continue;
            };
            if fighter.weapon_switch_slot == 0 || now_ms < fighter.weapon_switch_until_ms {
                continue;
            }
            let slot = fighter.weapon_switch_slot;
            let empty = slot_empty(fighter, slot);
            if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                fighter.weapon_switch_slot = 0;
                fighter.weapon_switch_until_ms = 0;
                if empty {
                    continue;
                }
                persist_ammo(fighter);
                fighter.active_slot = slot;
                fighter.reloading_until_ms = 0;
                sync_ammo(fighter);
            }
        }
    }

    fn finish_reloads(&mut self) {
        let now_ms = self.now_ms();
        let ids: Vec<String> = self.gameplay.players.keys().cloned().collect();
        for id in ids {
            let Some(fighter) = self.gameplay.players.get(&id) else {
                continue;
            };
            if fighter.reloading_until_ms == 0 || now_ms < fighter.reloading_until_ms {
                continue;
            }
            let weapon = self.active_weapon(fighter);
            if weapon.melee {
                if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                    fighter.reloading_until_ms = 0;
                }
                continue;
            }
            if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                let need = weapon.magazine.saturating_sub(fighter.ammo_in_mag);
                let take = need.min(fighter.ammo_reserve);
                fighter.ammo_in_mag += take;
                fighter.ammo_reserve -= take;
                fighter.reloading_until_ms = 0;
                persist_ammo(fighter);
            }
        }
    }

    fn move_one(&mut self, id: &str) {
        let Some(player) = self.gameplay.players.get(id) else {
            return;
        };
        if player.client_pose || player.hp <= 0 || (player.channel_until_ms > 0 && !player.inside) {
            return;
        }
        let inside = player.inside;
        let shop_w = if inside {
            self.gameplay
                .shops
                .iter()
                .find(|shop| shop.id == player.shop_id)
                .map(|shop| shop.w)
                .unwrap_or(0)
        } else {
            0
        };
        let shop_h = if inside {
            self.gameplay
                .shops
                .iter()
                .find(|shop| shop.id == player.shop_id)
                .map(|shop| shop.h)
                .unwrap_or(0)
        } else {
            0
        };
        let locked_until = player.pack.move_lock_until_ms;
        let travel = speed_scale(player);
        let move_x = player.move_x.clamp(-1.0, 1.0);
        let move_y = player.move_y.clamp(-1.0, 1.0);
        let origin_x = player.x;
        let origin_y = player.y;
        if move_x == 0.0 && move_y == 0.0 {
            return;
        }
        let len = (move_x * move_x + move_y * move_y).sqrt();
        if len == 0.0 {
            return;
        }
        if self.now_ms() < locked_until {
            return;
        }
        let nx = move_x / len;
        let ny = move_y / len;
        let dx = nx * SPEED * travel * (1.0 / TICK_RATE_HZ as f32);
        let dy = ny * SPEED * travel * (1.0 / TICK_RATE_HZ as f32);
        let dist = (dx * dx + dy * dy).sqrt();
        let steps = ((dist / 0.2).ceil() as i32).clamp(1, 16);
        let step_dx = dx / steps as f32;
        let step_dy = dy / steps as f32;
        let mut new_x = origin_x;
        let mut new_y = origin_y;
        for _ in 0..steps {
            let try_x = new_x + step_dx;
            let x_ok = if inside {
                self.can_occupy_shop(try_x, new_y, shop_w, shop_h)
            } else {
                self.can_occupy(try_x, new_y)
            };
            if x_ok && !self.collides(id, try_x, new_y) {
                new_x = try_x;
            }
            let try_y = new_y + step_dy;
            let y_ok = if inside {
                self.can_occupy_shop(new_x, try_y, shop_w, shop_h)
            } else {
                self.can_occupy(new_x, try_y)
            };
            if y_ok && !self.collides(id, new_x, try_y) {
                new_y = try_y;
            }
        }
        if let Some(player) = self.gameplay.players.get_mut(id) {
            player.x = new_x;
            player.y = new_y;
        }
    }

    fn clock_step_ms(&self) -> u64 {
        let now = self.gameplay.now_ns;
        let previous = now.saturating_sub(STEP_NS);
        (now / 1_000_000).saturating_sub(previous / 1_000_000)
    }

    fn spawn_loot(&mut self, x: i32, y: i32, kind: &str) {
        let specs = loot_specs(kind);
        let count = specs.len();
        let now = self.now_ms();
        for (index, (drop_type, amount)) in specs.into_iter().enumerate() {
            let bias = if count <= 1 {
                0.0
            } else {
                (index as f32 - (count as f32 - 1.0) / 2.0) * 0.5
            };
            let offset_x = (self.unit_rng() - 0.5) * DROP_SPREAD;
            let offset_y = (self.unit_rng() - 0.5) * DROP_SPREAD;
            let serial = self.gameplay.next_drop.max(1);
            self.gameplay.next_drop = serial.saturating_add(1);
            self.gameplay.drops.push(GroundDrop {
                contents: None,
                id: format!("d-{serial}"),
                drop_type: drop_type.to_string(),
                amount,
                x: x as f32 + 0.5 + offset_x + bias,
                y: y as f32 + 0.5 + offset_y,
                tile_x: x,
                tile_y: y,
                spawned_at_ms: now,
                death_box_timer: None,
            });
        }
    }

    fn unit_rng(&mut self) -> f32 {
        let bits = (self.step_rng() >> 40) & 0x00FF_FFFF;
        bits as f32 / 16777216.0
    }

    fn expire_death_boxes(&mut self, now_ms: u64) {
        let players = &self.gameplay.players;
        self.gameplay.drops.retain_mut(|drop| {
            if drop.contents.is_none() { return true; }
            // Older saves always recorded zero for the spawn time of death boxes.
            let timer = drop.death_box_timer.get_or_insert_with(|| {
                drop.spawned_at_ms = now_ms;
                DeathBoxTimer { unattended_since_ms: Some(now_ms) }
            });
            if now_ms.saturating_sub(drop.spawned_at_ms) >= DEATH_BOX_MAX_MS {
                return false;
            }
            let nearby = players.values().any(|p| {
                p.connected && !p.is_bot && p.hp > 0 && p.phase == LifePhase::Alive && !p.inside
                    && (p.x - drop.x).hypot(p.y - drop.y) <= DEATH_BOX_RADIUS
            });
            if nearby {
                timer.unattended_since_ms = None;
                return true;
            }
            let since = *timer.unattended_since_ms.get_or_insert(now_ms);
            now_ms.saturating_sub(since) < DEATH_BOX_UNATTENDED_MS
        });
    }

    fn pick_up(&mut self) {
        let now = self.now_ms();
        let pending: Vec<GroundDrop> = self.gameplay.drops.iter()
            .filter(|drop| drop.contents.is_none()).cloned().collect();
        let mut gone = Vec::new();
        for drop in pending {
            if now.saturating_sub(drop.spawned_at_ms) < PICKUP_GRACE_MS {
                continue;
            }
            let tile_x = drop.tile_x as f32 + 0.5;
            let tile_y = drop.tile_y as f32 + 0.5;
            let mut taken = false;
            for player in self.gameplay.players.values_mut() {
                if player.hp <= 0 || player.phase != LifePhase::Alive || player.inside {
                    continue;
                }
                let dist_drop = ((player.x - drop.x).powi(2) + (player.y - drop.y).powi(2)).sqrt();
                let dist_tile = ((player.x - tile_x).powi(2) + (player.y - tile_y).powi(2)).sqrt();
                if dist_drop <= PICKUP_RADIUS || dist_tile <= PICKUP_RADIUS {
                    grant_loot(player, &drop.drop_type, drop.amount);
                    taken = true;
                    break;
                }
            }
            if taken {
                gone.push(drop.id);
            }
        }
        if !gone.is_empty() {
            self.gameplay.drops.retain(|drop| !gone.contains(&drop.id));
        }
    }

    fn begin_use(&mut self, id: &str, item: &str) -> Result<(), &'static str> {
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        if let Some(request) = item.strip_prefix("equipSpare:") {
            if fighter.hp <= 0 || fighter.phase != LifePhase::Alive { return Err("cannot_use"); }
            let (version, key) = request.split_once(':').ok_or("loot_unavailable")?;
            let mut spare = fighter.pack.spare.take().ok_or("loot_unavailable")?;
            let result = if version.parse::<u64>().ok() == Some(spare.revision) {
                spare.take_selected(fighter, key)
            } else { Err("loot_changed") };
            fighter.pack.spare = Some(spare);
            return result;
        }
        if let Some(box_id) = item.strip_prefix("loot:") {
            let mut parts = box_id.splitn(3, ':');
            let box_id = parts.next().unwrap_or_default();
            let version = parts.next();
            if fighter.hp <= 0 || fighter.phase != LifePhase::Alive || fighter.inside {
                return Err("loot_unavailable");
            }
            let i = self
                .gameplay
                .drops
                .iter()
                .position(|d| {
                    d.id == box_id
                        && d.contents.is_some()
                        && (d.x - fighter.x).hypot(d.y - fighter.y) <= PICKUP_RADIUS
                })
                .ok_or("loot_unavailable")?;
            let contents = self.gameplay.drops[i].contents.as_mut().unwrap();
            if let Some(version) = version {
                if version.parse::<u64>().ok() != Some(contents.revision) { return Err("loot_changed"); }
                let key = parts.next().ok_or("loot_unavailable")?;
                if let Some(key) = key.strip_prefix("stow/") {
                    contents.stow(fighter, key)?;
                } else {
                    contents.take_selected(fighter, key)?;
                }
                if contents.items.is_empty() && contents.guns.is_empty() { self.gameplay.drops.remove(i); }
                return Ok(());
            }
            contents.revision += 1;
            contents.items.retain(|name, count| {
                let slot = match name.as_str() {
                    "pie" => Some(&mut fighter.pack.pie),
                    "wine" => Some(&mut fighter.pack.wine),
                    "baked_apple" => Some(&mut fighter.pack.baked_apple),
                    _ => None,
                };
                if let Some(slot) = slot {
                    *slot = slot.saturating_add(*count);
                } else if name.starts_with("head_") || name.starts_with("body_") {
                    let armor = if name.starts_with("head_") {
                        &mut fighter.pack.head
                    } else {
                        &mut fighter.pack.body
                    };
                    if !armor.is_empty() {
                        return true;
                    }
                    armor.clone_from(name);
                } else {
                    grant_loot(fighter, name, *count);
                }
                false
            });
            persist_ammo(fighter);
            contents.guns.retain(|(name, mag, reserve)| {
                let secondary = weapon_by_id(name).is_some_and(|w| w.slot == 2);
                let (slot, m, r) = if secondary {
                    (
                        &mut fighter.secondary,
                        &mut fighter.secondary_mag,
                        &mut fighter.secondary_reserve,
                    )
                } else {
                    (
                        &mut fighter.primary,
                        &mut fighter.primary_mag,
                        &mut fighter.primary_reserve,
                    )
                };
                if !slot.is_empty() {
                    return true;
                }
                slot.clone_from(name);
                *m = *mag;
                *r = *reserve;
                false
            });
            sync_ammo(fighter);
            if contents.items.is_empty() && contents.guns.is_empty() {
                self.gameplay.drops.remove(i);
            }
            return Ok(());
        }
        if fighter.hp <= 0 || fighter.phase != LifePhase::Alive {
            return Err("cannot_use");
        }
        if !fighter.pack.use_item.is_empty() {
            return Ok(());
        }
        let required = match item {
            "apple" => {
                if fighter.pack.apple == 0 {
                    return Err("no_apple");
                }
                if fighter.pack.apple_next_ms > 0 {
                    fighter.pack.apple_next_ms
                } else {
                    5000
                }
            }
            "pie" => {
                if fighter.pack.pie == 0 {
                    return Err("no_pie");
                }
                1000
            }
            "wine" => {
                if fighter.pack.wine == 0 {
                    return Err("no_wine");
                }
                1000
            }
            "bakedApple" => {
                if fighter.pack.baked_apple == 0 {
                    return Err("no_baked_apple");
                }
                1000
            }
            _ => return Err("unknown_food"),
        };
        fighter.pack.use_item = item.to_string();
        fighter.pack.use_required_ms = required.max(1);
        fighter.pack.use_elapsed_ms = 0;
        fighter.pack.use_attack_mark = fighter.last_attack_ms;
        Ok(())
    }

    fn tick_food(&mut self, step_ms: u64) {
        let now_ms = self.now_ms();
        let ids: Vec<String> = self.gameplay.players.keys().cloned().collect();
        for id in ids {
            let Some(fighter) = self.gameplay.players.get_mut(&id) else {
                continue;
            };
            if fighter.hp <= 0 || fighter.phase != LifePhase::Alive {
                continue;
            }
            advance_food(fighter, step_ms, now_ms);
            if fighter.hp <= 0 {
                drop_inventory(
                    fighter,
                    &mut self.gameplay.drops,
                    &mut self.gameplay.next_drop,
                    now_ms,
                );
                fighter.gold = 0;
                fighter.phase = LifePhase::Selecting;
                fighter.invincible_until_ms = 0;
                fighter.move_x = 0.0;
                fighter.move_y = 0.0;
                clear_loadout(fighter);
            }
        }
    }

    fn tick_satiety(&mut self) {
        let now_ms = self.now_ms();
        let ids: Vec<String> = self.gameplay.players.keys().cloned().collect();
        for id in ids {
            let Some(fighter) = self.gameplay.players.get_mut(&id) else {
                continue;
            };
            if fighter.hp <= 0 || fighter.phase != LifePhase::Alive {
                continue;
            }
            advance_satiety(fighter, now_ms);
            if fighter.hp <= 0 {
                drop_inventory(
                    fighter,
                    &mut self.gameplay.drops,
                    &mut self.gameplay.next_drop,
                    now_ms,
                );
                fighter.gold = 0;
                fighter.phase = LifePhase::Selecting;
                fighter.invincible_until_ms = 0;
                fighter.move_x = 0.0;
                fighter.move_y = 0.0;
                clear_loadout(fighter);
            }
        }
    }

    fn equip(&mut self, id: &str, piece: &str) -> Result<(), &'static str> {
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        if fighter.hp <= 0 || fighter.phase != LifePhase::Alive {
            return Err("attack_blocked");
        }
        match piece {
            "head_1" | "head_2" | "head_3" => fighter.pack.head = piece.to_string(),
            "body_1" | "body_2" | "body_3" => fighter.pack.body = piece.to_string(),
            _ => return Err("unknown_armor"),
        }
        Ok(())
    }

    fn craft(&mut self, id: &str, recipe: &str) -> Result<(), &'static str> {
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        if fighter.hp <= 0 || fighter.phase != LifePhase::Alive {
            return Err("attack_blocked");
        }
        let (grass, apple, wood, output) = match recipe {
            "pie" => (2u32, 1u32, 0u32, "pie"),
            "wine" => (0, 1, 0, "wine"),
            "bakedApple" => (0, 1, 1, "bakedApple"),
            _ => return Err("unknown_craft"),
        };
        let held = match output {
            "pie" => fighter.pack.pie,
            "wine" => fighter.pack.wine,
            _ => fighter.pack.baked_apple,
        };
        if held == u32::MAX {
            return Err("craft_full");
        }
        if fighter.gold < 1 {
            return Err("not_enough_gold");
        }
        if fighter.pack.grass < grass || fighter.pack.apple < apple || fighter.pack.wood < wood {
            return Err("not_enough_materials");
        }
        fighter.gold -= 1;
        fighter.pack.grass -= grass;
        fighter.pack.apple -= apple;
        fighter.pack.wood -= wood;
        match output {
            "pie" => fighter.pack.pie = fighter.pack.pie.saturating_add(1),
            "wine" => fighter.pack.wine = fighter.pack.wine.saturating_add(1),
            _ => fighter.pack.baked_apple = fighter.pack.baked_apple.saturating_add(1),
        }
        Ok(())
    }

    fn spawnable(&self, tile_x: i32, tile_y: i32, ignore_id: &str) -> bool {
        if self.blocks_movement_at(tile_x, tile_y) {
            return false;
        }
        let cx = tile_x as f32 + 0.5;
        let cy = tile_y as f32 + 0.5;
        let limit = COLLISION_RADIUS * 2.0;
        for (id, fighter) in &self.gameplay.players {
            if id == ignore_id || fighter.hp <= 0 || fighter.inside {
                continue;
            }
            let dist = ((fighter.x - cx).powi(2) + (fighter.y - cy).powi(2)).sqrt();
            if dist < limit {
                return false;
            }
        }
        true
    }

    fn can_occupy(&self, x: f32, y: f32) -> bool {
        let points = [
            (x - CORNER_MARGIN, y - CORNER_MARGIN),
            (x + CORNER_MARGIN, y - CORNER_MARGIN),
            (x - CORNER_MARGIN, y + CORNER_MARGIN),
            (x + CORNER_MARGIN, y + CORNER_MARGIN),
        ];
        points.iter().all(|(px, py)| {
            let tx = px.floor() as i32;
            let ty = py.floor() as i32;
            !self.blocks_movement_at(tx, ty)
        })
    }

    fn collides(&self, self_id: &str, x: f32, y: f32) -> bool {
        let limit = COLLISION_RADIUS * 2.0;
        let (me_inside, me_shop) = self
            .gameplay
            .players
            .get(self_id)
            .map(|fighter| (fighter.inside, fighter.shop_id.clone()))
            .unwrap_or((false, String::new()));
        self.gameplay.players.iter().any(|(id, fighter)| {
            if id == self_id || fighter.hp <= 0 {
                return false;
            }
            let shares = if me_inside && fighter.inside {
                me_shop == fighter.shop_id
            } else {
                !me_inside && !fighter.inside
            };
            if !shares {
                return false;
            }
            let dist = ((fighter.x - x).powi(2) + (fighter.y - y).powi(2)).sqrt();
            dist < limit
        })
    }

    fn blocks_movement_at(&self, x: i32, y: i32) -> bool {
        match self.code_at(x, y) {
            Some(0) => {}
            Some(1) | Some(2) | None => return true,
            Some(_) => {}
        }
        if self.shop_blocks(x, y) {
            return true;
        }
        self.gameplay
            .cells
            .iter()
            .any(|cell| cell.x == x && cell.y == y && cell.blocks_movement())
    }

    fn shop_blocks(&self, x: i32, y: i32) -> bool {
        self.gameplay
            .shops
            .iter()
            .any(|shop| x >= shop.x && y >= shop.y && x < shop.x + shop.w && y < shop.y + shop.h)
    }

    fn can_occupy_shop(&self, x: f32, y: f32, w: i32, h: i32) -> bool {
        if w <= 1 || h <= 1 {
            return false;
        }
        let points = [
            (x - CORNER_MARGIN, y - CORNER_MARGIN),
            (x + CORNER_MARGIN, y - CORNER_MARGIN),
            (x - CORNER_MARGIN, y + CORNER_MARGIN),
            (x + CORNER_MARGIN, y + CORNER_MARGIN),
        ];
        points.iter().all(|(px, py)| {
            if *px < 0.0 || *py < 0.0 || *px >= w as f32 || *py >= h as f32 {
                return false;
            }
            let tx = px.floor() as i32;
            let ty = py.floor() as i32;
            tx > 0 && ty > 0 && tx < w - 1 && ty < h - 1
        })
    }

    fn tick_shop(&mut self) {
        let now = self.now_ms();
        let ids: Vec<String> = self.gameplay.players.keys().cloned().collect();
        for id in &ids {
            let Some(fighter) = self.gameplay.players.get_mut(id) else {
                continue;
            };
            if fighter.hp <= 0
                || fighter.phase != LifePhase::Alive
                || fighter.inside
                || fighter.channel_until_ms > 0
            {
                continue;
            }
            let moving = fighter.move_x.abs() + fighter.move_y.abs() >= STILL_EPSILON;
            if moving {
                fighter.still_since_ms = None;
                fighter.still_ready = false;
                continue;
            }
            if fighter.still_since_ms.is_none() {
                fighter.still_since_ms = Some(now);
            }
            let since = fighter.still_since_ms.unwrap_or(now);
            if (now.saturating_sub(since) as f32) / 1000.0 >= STILL_SEC {
                fighter.still_ready = true;
            }
        }
        let due: Vec<(String, String)> = self
            .gameplay
            .players
            .iter()
            .filter_map(|(id, fighter)| {
                if !fighter.inside
                    && fighter.channel_until_ms > 0
                    && now >= fighter.channel_until_ms
                {
                    Some((id.clone(), fighter.shop_id.clone()))
                } else {
                    None
                }
            })
            .collect();
        for (id, shop_id) in due {
            let shop = self
                .gameplay
                .shops
                .iter()
                .find(|shop| shop.id == shop_id)
                .cloned();
            let Some(shop) = shop else {
                if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                    fighter.channel_until_ms = 0;
                    fighter.shop_id.clear();
                }
                continue;
            };
            let occupied = self
                .gameplay
                .players
                .values()
                .filter(|fighter| fighter.inside && fighter.shop_id == shop.id && fighter.hp > 0)
                .count() as u32;
            if occupied >= shop.max_occupants {
                if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                    fighter.channel_until_ms = 0;
                    fighter.shop_id.clear();
                    fighter.still_since_ms = None;
                    fighter.still_ready = false;
                }
                self.gameplay.notes.push(SliceNote {
                    player_id: id,
                    code: "shop_full".into(),
                });
                continue;
            }
            if let Some(fighter) = self.gameplay.players.get_mut(&id) {
                fighter.return_x = fighter.x;
                fighter.return_y = fighter.y;
                fighter.x = shop.w as f32 * 0.5;
                fighter.y = shop.h as f32 * 0.5;
                fighter.inside = true;
                fighter.elevation = 0.0;
                fighter.running = false;
                fighter.climb = 0;
                fighter.shop_id = shop.id.clone();
                fighter.channel_until_ms = 0;
                fighter.entered_ms = now;
                fighter.move_x = 0.0;
                fighter.move_y = 0.0;
                fighter.still_since_ms = None;
                fighter.still_ready = false;
            }
        }
        let overdue: Vec<String> = self
            .gameplay
            .players
            .iter()
            .filter_map(|(id, fighter)| {
                if fighter.inside && now.saturating_sub(fighter.entered_ms) >= MAX_STAY_MS {
                    Some(id.clone())
                } else {
                    None
                }
            })
            .collect();
        for id in overdue {
            self.leave_shop(&id);
            self.gameplay.notes.push(SliceNote {
                player_id: id,
                code: "shop_timeout".into(),
            });
        }
    }

    fn shop_toggle(&mut self, id: &str) -> Result<(), &'static str> {
        let now = self.now_ms();
        let fighter = self.gameplay.players.get(id).ok_or("unknown_player")?;
        if fighter.phase != LifePhase::Alive || fighter.hp <= 0 {
            return Err("shop_not_alive");
        }
        if fighter.inside {
            self.leave_shop(id);
            return Ok(());
        }
        if fighter.channel_until_ms > 0 {
            return Ok(());
        }
        let ready = fighter
            .still_since_ms
            .map(|since| (now.saturating_sub(since) as f32) / 1000.0 >= STILL_SEC)
            .unwrap_or(false);
        if !ready {
            return Err("shop_not_still");
        }
        let shop = self.open_shop().ok_or("shop_full")?;
        let shop_id = shop.id.clone();
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        fighter.shop_id = shop_id;
        fighter.channel_until_ms = now.saturating_add(STILL_CHANNEL_MS);
        fighter.move_x = 0.0;
        fighter.move_y = 0.0;
        Ok(())
    }

    fn shop_door(&mut self, id: &str, _claimed: &str) -> Result<(), &'static str> {
        let now = self.now_ms();
        let fighter = self.gameplay.players.get(id).ok_or("unknown_player")?;
        if fighter.phase != LifePhase::Alive || fighter.hp <= 0 {
            return Err("shop_not_alive");
        }
        if fighter.inside || fighter.channel_until_ms > 0 {
            return Ok(());
        }
        let near = self
            .nearest_door(fighter.x, fighter.y)
            .ok_or("not_near_door")?;
        let occupied = self
            .gameplay
            .players
            .values()
            .filter(|body| body.inside && body.shop_id == near && body.hp > 0)
            .count() as u32;
        let shop = self
            .gameplay
            .shops
            .iter()
            .find(|shop| shop.id == near)
            .ok_or("not_near_door")?;
        if occupied >= shop.max_occupants {
            return Err("shop_full");
        }
        let shop_id = shop.id.clone();
        let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
        fighter.shop_id = shop_id;
        fighter.channel_until_ms = now.saturating_add(DOOR_CHANNEL_MS);
        fighter.move_x = 0.0;
        fighter.move_y = 0.0;
        Ok(())
    }

    pub fn shop_view(&self, id: &str) -> Value {
        let Some(body) = self.gameplay.players.get(id) else {
            return Value::Null;
        };
        if !body.inside {
            return json!({
                "channelMs": body.channel_until_ms.saturating_sub(self.now_ms()),
                "stillReady": body.still_ready,
                "nearDoor": body.hp > 0 && self.nearest_door(body.x, body.y).is_some(),
            });
        }
        let Some(shop) = self
            .gameplay
            .shops
            .iter()
            .find(|shop| shop.id == body.shop_id)
        else {
            return Value::Null;
        };
        let mut near = None;
        let merchants: Vec<_> = (0..4)
            .map(|index| {
                let (x, y) = merchant_at(index, shop.w, shop.h);
                if (body.x - x).hypot(body.y - y) <= DOOR_RADIUS {
                    near = Some(index);
                }
                json!({"id": index, "x": x + shop.x as f32, "y": y + shop.y as f32})
            })
            .collect();
        json!({
            "merchants": merchants, "near": near,
            "primary": body.primary, "secondary": body.secondary,
            "apple": body.pack.apple, "grass": body.pack.grass, "wood": body.pack.wood,
        })
    }

    fn shop_buy(&mut self, id: &str, item: &str) -> Result<(), &'static str> {
        let fighter = self.gameplay.players.get(id).ok_or("unknown_player")?;
        if !fighter.inside {
            return Err("not_in_shop");
        }
        let shop = self
            .gameplay
            .shops
            .iter()
            .find(|shop| shop.id == fighter.shop_id)
            .ok_or("not_in_shop")?;
        let (width, height) = (shop.w, shop.h);
        let (px, py) = (fighter.x, fighter.y);
        let offer = shop_offer(item).ok_or("unknown_item")?;
        if let Some(kind) = offer.merchant {
            let (mx, my) = merchant_at(kind, width, height);
            let dist = ((px - mx).powi(2) + (py - my).powi(2)).sqrt();
            if dist > DOOR_RADIUS {
                return Err("not_near_merchant");
            }
        }
        if fighter.gold < offer.price {
            return Err("not_enough_gold");
        }
        let mut spent_ammo = 0u32;
        match offer.effect {
            "heal" => {
                let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
                fighter.gold -= offer.price;
                fighter.hp = (fighter.hp + offer.amount).min(INITIAL_HP);
            }
            "heal_food" => {
                let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
                fighter.gold -= offer.price;
                fighter.hp = (fighter.hp + offer.amount).min(INITIAL_HP);
                fighter.pack.food = fighter.pack.food.saturating_add(1);
            }
            "weapon" => {
                if weapon_by_id(&offer.weapon).is_some_and(|weapon| weapon.melee) {
                    return Err("knife_not_sold");
                }
                if !weapon_known(&offer.weapon) {
                    return Err("unknown_weapon");
                }
                {
                    let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
                    fighter.gold -= offer.price;
                }
                self.grant(id, &offer.weapon)?;
            }
            "armor" => {
                self.equip(id, &offer.weapon)?;
                let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
                fighter.gold -= offer.price;
            }
            "craft" => self.craft(id, &offer.weapon)?,
            "ammo" => {
                let fighter = self.gameplay.players.get_mut(id).ok_or("unknown_player")?;
                let slot = if fighter.primary == offer.weapon {
                    1
                } else if fighter.secondary == offer.weapon {
                    2
                } else {
                    return Err("need_weapon");
                };
                if offer.amount <= 0 {
                    return Err("buy_failed");
                }
                fighter.gold -= offer.price;
                spent_ammo = offer.price.max(0) as u32;
                if slot == 1 {
                    fighter.primary_reserve =
                        fighter.primary_reserve.saturating_add(offer.amount as u32);
                } else {
                    fighter.secondary_reserve = fighter
                        .secondary_reserve
                        .saturating_add(offer.amount as u32);
                }
                if fighter.active_slot == slot {
                    sync_ammo(fighter);
                }
            }
            _ => return Err("buy_failed"),
        }
        if spent_ammo > 0 {
            self.gameplay.economy.ammo_gold_spent = self
                .gameplay
                .economy
                .ammo_gold_spent
                .saturating_add(spent_ammo);
        }
        Ok(())
    }

    fn leave_shop(&mut self, id: &str) {
        let now = self.now_ms();
        let Some(fighter) = self.gameplay.players.get(id) else {
            return;
        };
        let origin_x = fighter.return_x;
        let origin_y = fighter.return_y;
        let mut x = origin_x;
        let mut y = origin_y;
        if !self.can_occupy(x, y) {
            let steps = [0.35_f32, 0.7, 1.1, 1.6];
            let dirs = [(1.0_f32, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0)];
            let mut found = false;
            for step in steps {
                for (dx, dy) in dirs {
                    let nx = origin_x + dx * step;
                    let ny = origin_y + dy * step;
                    if self.can_occupy(nx, ny) {
                        x = nx;
                        y = ny;
                        found = true;
                        break;
                    }
                }
                if found {
                    break;
                }
            }
        }
        if let Some(fighter) = self.gameplay.players.get_mut(id) {
            fighter.inside = false;
            fighter.shop_id.clear();
            fighter.channel_until_ms = 0;
            fighter.x = x;
            fighter.y = y;
            fighter.invincible_until_ms = now.saturating_add(INVINCIBLE_MS);
            fighter.move_x = 0.0;
            fighter.move_y = 0.0;
            fighter.still_since_ms = None;
            fighter.still_ready = false;
        }
    }

    fn nearest_door(&self, x: f32, y: f32) -> Option<String> {
        let mut best: Option<(String, f32)> = None;
        for shop in &self.gameplay.shops {
            for door in &shop.doors {
                let dx = x - (door.x as f32 + 0.5);
                let dy = y - (door.y as f32 + 0.5);
                let dist = (dx * dx + dy * dy).sqrt();
                if dist <= DOOR_RADIUS {
                    let replace = best
                        .as_ref()
                        .map(|(_, previous)| dist < *previous)
                        .unwrap_or(true);
                    if replace {
                        best = Some((shop.id.clone(), dist));
                    }
                }
            }
        }
        best.map(|(id, _)| id)
    }

    fn open_shop(&self) -> Option<&ShopSpot> {
        self.gameplay.shops.iter().find(|shop| {
            let occupied = self
                .gameplay
                .players
                .values()
                .filter(|fighter| fighter.inside && fighter.shop_id == shop.id && fighter.hp > 0)
                .count() as u32;
            occupied < shop.max_occupants
        })
    }

    fn solid_wall(&self, x: i32, y: i32) -> bool {
        matches!(self.code_at(x, y), Some(1) | None)
    }

    fn load_map(
        &mut self,
        id: &str,
        width: i32,
        height: i32,
        terrain: Vec<u8>,
    ) -> Result<(), &'static str> {
        if !self.gameplay.players.is_empty() || self.applied_ops > 0 {
            return Err("map_locked");
        }
        if width != height || !crate::map_import::ALLOWED_SIZES.contains(&(width as u32)) {
            return Err("size_not_allowed");
        }
        if height < 1 || terrain.len() != (width as usize) * (height as usize) {
            return Err("bad_map");
        }
        self.gameplay.map_id = id.to_string();
        self.gameplay.map_w = width;
        self.gameplay.map_h = height;
        self.gameplay.terrain = terrain;
        self.gameplay.cells = cells_from_codes(&self.gameplay.terrain, width);
        self.gameplay.shops.clear();
        self.place_shops();
        self.gameplay.economy = fresh_economy(&self.gameplay.cells);
        let world = self.gameplay.world_id.clone();
        let no_fog = self.interest.no_fog();
        self.interest = Interest::new(world, width as u32, height as u32);
        self.interest.set_no_fog(no_fog);
        Ok(())
    }

    /// Loads a baked world (docs/37). Same lock rules as `load_map`; terrain
    /// codes come from the baked tile grid and shops from its manifest.
    fn load_world(&mut self, id: &str, dir: &str, hash: &str) -> Result<(), &'static str> {
        if !self.gameplay.players.is_empty() || self.applied_ops > 0 {
            return Err("map_locked");
        }
        let world = BakedWorld::load(Path::new(dir)).map_err(|_| "bad_world")?;
        if world.id != id || world.world_hash != hash {
            return Err("world_hash_mismatch");
        }
        let world = Arc::new(world);
        self.gameplay.map_id = id.to_string();
        self.gameplay.map_w = world.width;
        self.gameplay.map_h = world.height;
        self.gameplay.terrain = Vec::new();
        self.gameplay.world_dir = dir.to_string();
        self.gameplay.world_hash = hash.to_string();
        self.gameplay.cells = cells_from_codes(&world.tiles, world.width);
        self.gameplay.shops = world
            .shops
            .iter()
            .enumerate()
            .map(|(index, &(x, y, span))| shop_spot(index, x, y, span))
            .collect();
        let shops = self.gameplay.shops.clone();
        self.gameplay.cells.retain(|cell| {
            !shops.iter().any(|shop| {
                cell.x >= shop.x && cell.y >= shop.y && cell.x < shop.x + shop.w && cell.y < shop.y + shop.h
            })
        });
        self.gameplay.economy = fresh_economy(&self.gameplay.cells);
        let no_fog = self.interest.no_fog();
        self.interest = Interest::new(
            self.gameplay.world_id.clone(),
            world.width as u32,
            world.height as u32,
        );
        self.interest.set_no_fog(no_fog);
        self.interest.set_static_walls(Some(world.clone()));
        self.baked = Some(world);
        Ok(())
    }

    /// Shop count and side follow assets/config/server.json shop.areaRatio 0.05,
    /// countBySide, minSide 8, maxSide 256, occupancyRatio 0.5.
    /// Positions use this slice's xorshift so a replay places the same shops.
    fn place_shops(&mut self) {
        let (width, height) = self.map_span();
        let side = width.min(height) as u32;
        let mut count = 1u32;
        let mut best_side = 0u32;
        for (edge, shops) in [(100u32, 1u32), (300, 1), (500, 2), (1000, 2)] {
            if edge <= side && edge >= best_side {
                best_side = edge;
                count = shops.max(1);
            }
        }
        if count == 0 || width < 6 || height < 6 {
            return;
        }
        let total = (width as f64) * (height as f64) * 0.05;
        let each = (total / count.max(1) as f64).max(1.0);
        let shop_side = (each.sqrt().floor() as u32).clamp(8, 256);
        let min_x = 2u32;
        let max_x = (width as u32).saturating_sub(shop_side + 2);
        let max_y = (height as u32).saturating_sub(shop_side + 2);
        if max_x < min_x || max_y < min_x {
            return;
        }
        let mut placed: Vec<(i32, i32)> = Vec::new();
        for index in 0..count {
            let mut chosen: Option<(i32, i32)> = None;
            for _ in 0..200 {
                let x = self.gen_u32(min_x, max_x) as i32;
                let y = self.gen_u32(min_x, max_y) as i32;
                let overlaps = placed.iter().any(|&(px, py)| {
                    x < px + shop_side as i32
                        && x + shop_side as i32 > px
                        && y < py + shop_side as i32
                        && y + shop_side as i32 > py
                });
                if !overlaps {
                    chosen = Some((x, y));
                    break;
                }
            }
            let Some((origin_x, origin_y)) = chosen else {
                continue;
            };
            placed.push((origin_x, origin_y));
            let span = shop_side as i32;
            self.gameplay.cells.retain(|cell| {
                cell.x < origin_x
                    || cell.y < origin_y
                    || cell.x >= origin_x + span
                    || cell.y >= origin_y + span
            });
            for dy in 0..span {
                for dx in 0..span {
                    let index = ((origin_y + dy) * width + origin_x + dx) as usize;
                    if let Some(code) = self.gameplay.terrain.get_mut(index) {
                        *code = 0;
                    }
                }
            }
            self.gameplay
                .shops
                .push(shop_spot(index as usize, origin_x, origin_y, span));
        }
    }
}

/// A square shop with a door in the middle of each side.
fn shop_spot(index: usize, origin_x: i32, origin_y: i32, span: i32) -> ShopSpot {
    let mid_x = origin_x + span / 2;
    let mid_y = origin_y + span / 2;
    let area = (span * span) as u32;
    let max_occupants = ((area as f32) * 0.5).floor().max(1.0) as u32;
    ShopSpot {
        id: format!("shop_{index}"),
        x: origin_x,
        y: origin_y,
        w: span,
        h: span,
        max_occupants,
        doors: vec![
            ShopDoor {
                x: mid_x,
                y: origin_y,
                side: 0,
            },
            ShopDoor {
                x: origin_x + span - 1,
                y: mid_y,
                side: 1,
            },
            ShopDoor {
                x: mid_x,
                y: origin_y + span - 1,
                side: 2,
            },
            ShopDoor {
                x: origin_x,
                y: mid_y,
                side: 3,
            },
        ],
    }
}

fn cells_from_codes(terrain: &[u8], width: i32) -> Vec<Cell> {
    let mut cells = Vec::new();
    for (index, code) in terrain.iter().copied().enumerate() {
        let (kind, hp) = match code {
            3 => ("brick", 3),
            4 => ("grass", 1),
            5 => ("tree", 5),
            6 => ("iron", 5),
            7 => ("crate", 2),
            _ => continue,
        };
        let x = (index as i32) % width;
        let y = (index as i32) / width;
        cells.push(Cell {
            x,
            y,
            kind: kind.to_string(),
            hp,
        });
    }
    cells
}

pub fn terrain_codes(grid: &crate::map_import::ImportedGrid) -> Vec<u8> {
    grid.cells
        .iter()
        .map(|cell| match crate::map_import::canonicalize_tile_name(&cell.name).as_str() {
            "wall" => 1,
            "water" => 2,
            "brick" => 3,
            "grass" => 4,
            "tree" => 5,
            "ironOre" => 6,
            "woodCrate" => 7,
            _ => 0,
        })
        .collect()
}

pub fn tile_blocks_movement(x: i32, y: i32) -> bool {
    if x < 0 || y < 0 || x >= MAP_SIZE || y >= MAP_SIZE {
        return true;
    }
    x == 0 || y == 0 || x == MAP_SIZE - 1 || y == MAP_SIZE - 1 || x == 8
}

pub fn settle_melee(base: i32, attacker_scale: f32) -> i32 {
    if base <= 0 {
        return 0;
    }
    let dealt = (base as f32) * attacker_scale.max(0.0);
    if dealt <= 0.0 {
        return 0;
    }
    dealt.round().max(1.0) as i32
}

fn client_pose_disabled(enabled: &bool) -> bool {
    !enabled
}

fn elevation_is_zero(value: &f32) -> bool {
    *value == 0.0
}

fn climb_is_zero(value: &i8) -> bool {
    *value == 0
}

fn restore_activity_loadout(fighter: &mut Fighter) {
    let Some(saved) = fighter.activity_loadout.take() else {
        return;
    };
    fighter.hp = saved.hp.max(1);
    fighter.active_slot = saved.active_slot;
    fighter.primary = saved.primary;
    fighter.secondary = saved.secondary;
    fighter.ammo_in_mag = saved.ammo_in_mag;
    fighter.ammo_reserve = saved.ammo_reserve;
    fighter.primary_mag = saved.primary_mag;
    fighter.primary_reserve = saved.primary_reserve;
    fighter.secondary_mag = saved.secondary_mag;
    fighter.secondary_reserve = saved.secondary_reserve;
}

fn fresh_fighter() -> Fighter {
    Fighter {
        skin: -1,
        x: 0.0,
        y: 0.0,
        aim: 0.0,
        move_x: 0.0,
        move_y: 0.0,
        client_pose: false,
        elevation: 0.0,
        running: false,
        climb: 0,
        hp: 0,
        gold: 0,
        phase: LifePhase::Selecting,
        countdown_until_ms: 0,
        invincible_until_ms: 0,
        connected: true,
        is_bot: false,
        level: 0,
        last_think_ms: 0,
        active_slot: 3,
        primary: String::new(),
        secondary: String::new(),
        ammo_in_mag: 0,
        ammo_reserve: 0,
        primary_mag: 0,
        primary_reserve: 0,
        secondary_mag: 0,
        secondary_reserve: 0,
        last_attack_ms: 0,
        reloading_until_ms: 0,
        weapon_switch_until_ms: 0,
        weapon_switch_slot: 0,
        pack: Pack::default(),
        shop_id: String::new(),
        inside: false,
        channel_until_ms: 0,
        entered_ms: 0,
        return_x: 0.0,
        return_y: 0.0,
        still_since_ms: None,
        still_ready: false,
        activity_loadout: None,
    }
}

fn persist_ammo(fighter: &mut Fighter) {
    match fighter.active_slot {
        1 => {
            fighter.primary_mag = fighter.ammo_in_mag;
            fighter.primary_reserve = fighter.ammo_reserve;
        }
        2 => {
            fighter.secondary_mag = fighter.ammo_in_mag;
            fighter.secondary_reserve = fighter.ammo_reserve;
        }
        _ => {}
    }
}

fn sync_ammo(fighter: &mut Fighter) {
    match fighter.active_slot {
        1 => {
            fighter.ammo_in_mag = fighter.primary_mag;
            fighter.ammo_reserve = fighter.primary_reserve;
        }
        2 => {
            fighter.ammo_in_mag = fighter.secondary_mag;
            fighter.ammo_reserve = fighter.secondary_reserve;
        }
        _ => {
            fighter.ammo_in_mag = 0;
            fighter.ammo_reserve = 0;
        }
    }
}

fn clear_loadout(fighter: &mut Fighter) {
    fighter.active_slot = 3;
    fighter.primary.clear();
    fighter.secondary.clear();
    fighter.ammo_in_mag = 0;
    fighter.ammo_reserve = 0;
    fighter.primary_mag = 0;
    fighter.primary_reserve = 0;
    fighter.secondary_mag = 0;
    fighter.secondary_reserve = 0;
    fighter.reloading_until_ms = 0;
    fighter.weapon_switch_until_ms = 0;
    fighter.weapon_switch_slot = 0;
    fighter.last_attack_ms = 0;
    fighter.pack = Pack::default();
    fighter.shop_id.clear();
    fighter.inside = false;
    fighter.channel_until_ms = 0;
    fighter.entered_ms = 0;
    fighter.still_since_ms = None;
    fighter.still_ready = false;
}

struct Offer {
    price: i32,
    effect: &'static str,
    weapon: &'static str,
    amount: i32,
    merchant: Option<u8>,
}

fn corner_inset(span: f32) -> f32 {
    let span = span.max(1.0);
    let max_inset = (span * 0.5 - 0.5).max(0.5);
    let min_inset = 1.5_f32.min(max_inset);
    (span * 0.22).clamp(min_inset, max_inset)
}

fn merchant_at(kind: u8, w: i32, h: i32) -> (f32, f32) {
    let width = w.max(1) as f32;
    let height = h.max(1) as f32;
    let ix = corner_inset(width);
    let iy = corner_inset(height);
    match kind {
        0 => (width - ix, (iy + 3.0).min(height * 0.5 - 1.0)),
        1 => (ix, (iy + 3.0).min(height * 0.5 - 1.0)),
        2 => (width - ix, height - iy),
        _ => (ix, height - iy),
    }
}

const SHOP_OFFERS: &[(&str, i32, &str, &str, i32, u8)] = &[
    ("medkit", 12, "heal", "", 30, 2),
    ("bread", 6, "heal_food", "", 20, 3),
    ("buy_pistol", 12, "weapon", "pistol", 0, 0),
    ("buy_smg", 21, "weapon", "smg", 0, 0),
    ("buy_rifle", 30, "weapon", "rifle", 0, 0),
    ("buy_slug_shotgun", 36, "weapon", "slug_shotgun", 0, 0),
    ("buy_shotgun", 36, "weapon", "shotgun", 0, 0),
    ("buy_sniper", 45, "weapon", "sniper", 0, 0),
    ("ammo_pistol", 3, "ammo", "pistol", 40, 0),
    ("ammo_smg", 3, "ammo", "smg", 40, 0),
    ("ammo_rifle", 6, "ammo", "rifle", 50, 0),
    ("ammo_sniper", 6, "ammo", "sniper", 10, 0),
    ("ammo_slug_shotgun", 6, "ammo", "slug_shotgun", 8, 0),
    ("ammo_shotgun", 6, "ammo", "shotgun", 8, 0),
    ("head_1", 50, "armor", "head_1", 0, 1),
    ("head_2", 50, "armor", "head_2", 0, 1),
    ("head_3", 50, "armor", "head_3", 0, 1),
    ("body_1", 50, "armor", "body_1", 0, 1),
    ("body_2", 50, "armor", "body_2", 0, 1),
    ("body_3", 50, "armor", "body_3", 0, 1),
    ("craft_pie", 1, "craft", "pie", 0, 3),
    ("craft_wine", 1, "craft", "wine", 0, 3),
    ("craft_baked", 1, "craft", "bakedApple", 0, 3),
];

fn shop_offer(id: &str) -> Option<Offer> {
    let (_, price, effect, weapon, amount, merchant) =
        SHOP_OFFERS.iter().copied().find(|row| row.0 == id)?;
    Some(Offer {
        price,
        effect,
        weapon,
        amount,
        merchant: Some(merchant),
    })
}

fn loot_specs(kind: &str) -> Vec<(&'static str, u32)> {
    match kind {
        "crate" => vec![("gold", 2)],
        "grass" => vec![("grass", 1)],
        "brick" => vec![("brick", 1)],
        "iron" => vec![("iron", 1)],
        "tree" => vec![("wood", 1), ("apple", 1)],
        _ => Vec::new(),
    }
}

fn grant_loot(player: &mut Fighter, kind: &str, amount: u32) {
    if amount == 0 {
        return;
    }
    match kind {
        "gold" => player.gold = player.gold.saturating_add(amount as i32),
        "food" => player.pack.food = player.pack.food.saturating_add(amount),
        "grass" => player.pack.grass = player.pack.grass.saturating_add(amount),
        "wood" => player.pack.wood = player.pack.wood.saturating_add(amount),
        "apple" => player.pack.apple = player.pack.apple.saturating_add(amount),
        "brick" => player.pack.brick = player.pack.brick.saturating_add(amount),
        "iron" => player.pack.iron = player.pack.iron.saturating_add(amount),
        _ => {}
    }
}

fn head_level(id: &str) -> u8 {
    match id {
        "head_1" => 1,
        "head_2" => 2,
        "head_3" => 3,
        _ => 0,
    }
}

fn armor_reduction(fighter: &Fighter) -> f32 {
    let head = match fighter.pack.head.as_str() {
        "head_1" => 0.10_f32,
        "head_2" => 0.20,
        "head_3" => 0.33,
        _ => 0.0,
    };
    let body = match fighter.pack.body.as_str() {
        "body_1" => 0.10,
        "body_2" => 0.20,
        "body_3" => 0.33,
        _ => 0.0,
    };
    (head + body).clamp(0.0, 0.60)
}

fn armor_speed(fighter: &Fighter) -> f32 {
    let head = match fighter.pack.head.as_str() {
        "head_1" => -0.02,
        "head_2" => -0.04,
        "head_3" => -0.07,
        _ => 0.0,
    };
    let body = match fighter.pack.body.as_str() {
        "body_1" => -0.04,
        "body_2" => -0.06,
        "body_3" => -0.09,
        _ => 0.0,
    };
    head + body
}

fn satiety_speed(satiety: i32) -> f32 {
    if satiety <= 0 {
        0.0
    } else if satiety <= 33 {
        0.10
    } else if satiety <= 66 {
        0.05
    } else if satiety <= 89 {
        -0.10
    } else {
        -0.20
    }
}

fn speed_scale(fighter: &Fighter) -> f32 {
    (1.0 + armor_speed(fighter) + satiety_speed(fighter.pack.satiety) + fighter.pack.food_speed)
        .max(0.0)
}

fn bot_think_ms(level: u8) -> u64 {
    let level = level.clamp(1, 10);
    let t = (level - 1) as f32 / 9.0;
    let sec = 1.2 + t * (BOT_THINK_SEC.min(1.2) - 1.2);
    (sec * 1000.0) as u64
}

fn bot_melee_base(fighter: &Fighter) -> Option<i32> {
    if !fighter.is_bot {
        return None;
    }
    let level = fighter.level.clamp(1, 10);
    if level >= 10 {
        return None;
    }
    let t = (level - 1) as f32 / 9.0;
    Some(((8.0 + t * 78.0).round() as i32).clamp(8, 90))
}

fn steer(x: f32, y: f32, tx: f32, ty: f32, dist: f32, aim: f32) -> (f32, f32, f32, bool) {
    let aim = if dist > 0.001 {
        (ty - y).atan2(tx - x)
    } else {
        aim
    };
    let fire = dist <= MELEE_RANGE;
    if dist <= 0.2 {
        return (0.0, 0.0, aim, fire);
    }
    ((tx - x) / dist, (ty - y) / dist, aim, fire)
}

fn outgoing_scale(fighter: &Fighter, now_ms: u64, melee: bool) -> f32 {
    let mut scale = if fighter.invincible_until_ms > now_ms {
        DAMAGE_MULTIPLIER
    } else {
        1.0
    };
    if (67..=89).contains(&fighter.pack.satiety) {
        scale *= 0.8;
    }
    if melee && fighter.pack.wine_melee_left_ms > 0 {
        scale *= 3.0;
    }
    scale
}

fn add_satiety(fighter: &mut Fighter, amount: i32, now_ms: u64) {
    if amount <= 0 || fighter.hp <= 0 {
        return;
    }
    let before = fighter.pack.satiety;
    fighter.pack.satiety = (fighter.pack.satiety.saturating_add(amount)).min(100);
    if before <= 0 && fighter.pack.satiety > 0 && fighter.pack.satiety_due_ms == 0 {
        fighter.pack.satiety_due_ms = now_ms.saturating_add(3000);
    }
}

fn advance_satiety(fighter: &mut Fighter, now_ms: u64) {
    if fighter.pack.satiety <= 0 {
        fighter.pack.satiety = 0;
        fighter.pack.satiety_due_ms = 0;
        return;
    }
    if fighter.pack.satiety_due_ms == 0 {
        fighter.pack.satiety_due_ms = now_ms.saturating_add(3000);
        return;
    }
    if now_ms < fighter.pack.satiety_due_ms {
        return;
    }
    if (34..=66).contains(&fighter.pack.satiety) {
        fighter.hp = (fighter.hp + 3).min(INITIAL_HP);
    } else if (67..=89).contains(&fighter.pack.satiety) {
        fighter.hp = (fighter.hp + 10).min(INITIAL_HP);
    } else if fighter.pack.satiety >= 90 {
        fighter.hp = (fighter.hp - 3).max(0);
        fighter.pack.move_lock_until_ms = now_ms.saturating_add(200);
    }
    let drain = if fighter.pack.body == "body_3" { 2 } else { 1 };
    fighter.pack.satiety = (fighter.pack.satiety - drain).max(0);
    if fighter.pack.satiety <= 0 {
        fighter.pack.satiety = 0;
        fighter.pack.satiety_due_ms = 0;
    } else {
        fighter.pack.satiety_due_ms = now_ms.saturating_add(3000);
    }
}

fn food_pulses(acc: &mut u64, active: bool, interval: u64, wall_ms: u64) -> u32 {
    if !active || interval == 0 {
        *acc = 0;
        return 0;
    }
    *acc = acc.saturating_add(wall_ms);
    let mut count = 0u32;
    while *acc >= interval && count < 8 {
        *acc -= interval;
        count += 1;
    }
    count
}

fn drain_left(left: &mut u64, wall_ms: u64, fast: bool) {
    let step = if fast {
        wall_ms.saturating_mul(2)
    } else {
        wall_ms
    };
    *left = left.saturating_sub(step);
}

fn sync_food_speed(fighter: &mut Fighter) {
    let mut percent = 0.0;
    if fighter.pack.pie_speed_left_ms > 0 {
        percent += 0.05;
    }
    if fighter.pack.wine_speed_left_ms > 0 {
        percent += -0.05;
    }
    fighter.pack.food_speed = percent;
}

fn finish_food(fighter: &mut Fighter, now_ms: u64) {
    let item = fighter.pack.use_item.clone();
    fighter.pack.use_item.clear();
    fighter.pack.use_required_ms = 0;
    fighter.pack.use_elapsed_ms = 0;
    match item.as_str() {
        "apple" if fighter.pack.apple > 0 => {
            fighter.pack.apple -= 1;
            fighter.pack.apple_next_ms = 0;
            add_satiety(fighter, 5, now_ms);
        }
        "pie" if fighter.pack.pie > 0 => {
            fighter.pack.pie -= 1;
            add_satiety(fighter, 40, now_ms);
            fighter.pack.pie_speed_left_ms = 50_000;
            fighter.pack.pie_heal_left_ms = 50_000;
            fighter.pack.pie_heal_acc_ms = 0;
        }
        "wine" if fighter.pack.wine > 0 => {
            fighter.pack.wine -= 1;
            fighter.pack.wine_speed_left_ms = 120_000;
            fighter.pack.wine_dot_left_ms = 120_000;
            fighter.pack.wine_dot_acc_ms = 0;
            fighter.pack.wine_melee_left_ms = 120_000;
        }
        "bakedApple" if fighter.pack.baked_apple > 0 => {
            fighter.pack.baked_apple -= 1;
            fighter.hp = (fighter.hp + 20).min(INITIAL_HP);
            add_satiety(fighter, 10, now_ms);
        }
        _ => {}
    }
    sync_food_speed(fighter);
}

fn interrupt_food(fighter: &mut Fighter) {
    let item = fighter.pack.use_item.clone();
    let required = fighter.pack.use_required_ms;
    let elapsed = fighter.pack.use_elapsed_ms;
    fighter.pack.use_item.clear();
    fighter.pack.use_required_ms = 0;
    fighter.pack.use_elapsed_ms = 0;
    if item == "apple" {
        let remaining = required.saturating_sub(elapsed);
        let next = remaining.saturating_add(500);
        fighter.pack.apple_next_ms = next.clamp(1000, 5000);
    }
}

fn advance_food(fighter: &mut Fighter, step_ms: u64, now_ms: u64) {
    if !fighter.pack.use_item.is_empty() {
        let moving = fighter.move_x.abs() > 0.01 || fighter.move_y.abs() > 0.01;
        let attacked = fighter.last_attack_ms != fighter.pack.use_attack_mark;
        if moving || attacked {
            interrupt_food(fighter);
        } else {
            fighter.pack.use_elapsed_ms = fighter.pack.use_elapsed_ms.saturating_add(step_ms);
            if fighter.pack.use_elapsed_ms >= fighter.pack.use_required_ms {
                finish_food(fighter, now_ms);
            }
        }
    }
    let fast = fighter.pack.body == "body_3";
    let heals = food_pulses(
        &mut fighter.pack.pie_heal_acc_ms,
        fighter.pack.pie_heal_left_ms > 0,
        1000,
        step_ms,
    );
    if heals > 0 && fighter.hp > 0 {
        fighter.hp = (fighter.hp + heals as i32).min(INITIAL_HP);
    }
    let dots = food_pulses(
        &mut fighter.pack.wine_dot_acc_ms,
        fighter.pack.wine_dot_left_ms > 0,
        3000,
        step_ms,
    );
    if dots > 0 && fighter.hp > 0 {
        fighter.hp = (fighter.hp - 2 * dots as i32).max(0);
    }
    drain_left(&mut fighter.pack.pie_speed_left_ms, step_ms, fast);
    drain_left(&mut fighter.pack.pie_heal_left_ms, step_ms, fast);
    drain_left(&mut fighter.pack.wine_speed_left_ms, step_ms, fast);
    drain_left(&mut fighter.pack.wine_dot_left_ms, step_ms, fast);
    drain_left(&mut fighter.pack.wine_melee_left_ms, step_ms, fast);
    if fighter.pack.pie_heal_left_ms == 0 {
        fighter.pack.pie_heal_acc_ms = 0;
    }
    if fighter.pack.wine_dot_left_ms == 0 {
        fighter.pack.wine_dot_acc_ms = 0;
    }
    sync_food_speed(fighter);
}

fn settle_ranged(base: i32, attacker_scale: f32, reduction: f32) -> i32 {
    if base <= 0 {
        return 0;
    }
    let kept = 1.0 - reduction.clamp(0.0, 0.60);
    let dealt = (base as f32) * attacker_scale.max(0.0) * kept;
    if dealt <= 0.0 {
        return 0;
    }
    dealt.round().max(1.0) as i32
}

fn angle_diff(a: f32, b: f32) -> f32 {
    let mut diff = a - b;
    while diff > std::f32::consts::PI {
        diff -= std::f32::consts::TAU;
    }
    while diff < -std::f32::consts::PI {
        diff += std::f32::consts::TAU;
    }
    diff
}

fn whole_i32(value: &Value) -> Option<i32> {
    if let Some(number) = value.as_i64() {
        return i32::try_from(number).ok();
    }
    let number = value.as_f64()?;
    if number.fract() == 0.0 {
        return Some(number as i32);
    }
    None
}

pub fn command_from_message(player_id: &str, value: &Value) -> Result<SliceOp, &'static str> {
    let kind = value.get("type").and_then(Value::as_str).unwrap_or("");
    match kind {
        "chooseSkin" => Ok(SliceOp::ChooseSkin {
            id: player_id.to_string(),
            skin: value
                .get("skin")
                .and_then(Value::as_i64)
                .filter(|skin| (0..=MAX_SKIN as i64).contains(skin))
                .ok_or("bad_message")? as i8,
        }),
        "selectSpawn" => {
            let x = value.get("x").and_then(whole_i32).ok_or("bad_message")?;
            let y = value.get("y").and_then(whole_i32).ok_or("bad_message")?;
            Ok(SliceOp::Select {
                id: player_id.to_string(),
                x,
                y,
            })
        }
        "input" => Ok(SliceOp::Input {
            id: player_id.to_string(),
            move_x: value.get("moveX").and_then(Value::as_f64).unwrap_or(0.0) as f32,
            move_y: value.get("moveY").and_then(Value::as_f64).unwrap_or(0.0) as f32,
            aim: value.get("aim").and_then(Value::as_f64).unwrap_or(0.0) as f32,
        }),
        "clientPose" => {
            let number = |key: &str| {
                value
                    .get(key)
                    .and_then(Value::as_f64)
                    .map(|value| value as f32)
                    .filter(|value| value.is_finite())
                    .ok_or("bad_message")
            };
            Ok(SliceOp::ClientPose {
                id: player_id.to_string(),
                x: number("x")?,
                y: number("y")?,
                aim: number("aim")?,
                moving: value
                    .get("moving")
                    .and_then(Value::as_bool)
                    .ok_or("bad_message")?,
                inside: value
                    .get("inside")
                    .and_then(Value::as_bool)
                    .ok_or("bad_message")?,
                elevation: if value.get("elevation").is_some() {
                    number("elevation")?
                } else {
                    0.0
                },
                running: value.get("running").and_then(Value::as_bool).unwrap_or(false),
                climb: value
                    .get("climb")
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    .signum() as i8,
            })
        }
        "clientAttack" | "clientImpact" => {
            let target = value
                .get("target")
                .and_then(Value::as_str)
                .map(str::to_string);
            let cell = value
                .get("cell")
                .and_then(Value::as_array)
                .and_then(|cell| Some([whole_i32(cell.first()?)?, whole_i32(cell.get(1)?)?]));
            let damage = value
                .get("damage")
                .and_then(whole_i32)
                .ok_or("bad_message")?;
            let id = player_id.to_string();
            if kind == "clientAttack" {
                let aim = value
                    .get("aim")
                    .and_then(Value::as_f64)
                    .ok_or("bad_message")? as f32;
                if !aim.is_finite() {
                    return Err("bad_message");
                }
                let sight = value.get("sight").map(|v| {
                    let a = v.as_array().filter(|a| a.len() == 4).ok_or("bad_message")?;
                    let mut out = [0.0_f32; 4];
                    for (i, n) in a.iter().enumerate() {
                        out[i] = n.as_f64().ok_or("bad_message")? as f32;
                    }
                    if !out.iter().all(|n| n.is_finite()) {
                        return Err("bad_message");
                    }
                    // Client-trust model: the reported muzzle offset is used as sent.
                    Ok(out)
                }).transpose()?;
                // Per-pellet launch directions. Only a format and size check (protocol
                // hygiene): at most MAX_CLIENT_SHOTS pairs of finite numbers.
                let shots = value.get("shots").map(|v| {
                    let list = v.as_array().filter(|a| !a.is_empty() && a.len() <= MAX_CLIENT_SHOTS).ok_or("bad_message")?;
                    list.iter().map(|pair| {
                        let p = pair.as_array().filter(|p| p.len() == 2).ok_or("bad_message")?;
                        let yaw = p[0].as_f64().ok_or("bad_message")? as f32;
                        let pitch = p[1].as_f64().ok_or("bad_message")? as f32;
                        if yaw.is_finite() && pitch.is_finite() { Ok([yaw, pitch]) } else { Err("bad_message") }
                    }).collect::<Result<Vec<_>, _>>()
                }).transpose()?;
                Ok(SliceOp::ClientAttack {
                    sight,
                    shots,
                    id,
                    aim,
                    target,
                    cell,
                    damage,
                })
            } else {
                let shot = value
                    .get("shot")
                    .and_then(Value::as_str)
                    .ok_or("bad_message")?
                    .to_string();
                Ok(SliceOp::ClientImpact {
                    id,
                    shot,
                    target,
                    cell,
                    damage,
                })
            }
        }
        "attack" => Ok(SliceOp::Attack {
            id: player_id.to_string(),
        }),
        "reload" => Ok(SliceOp::Reload {
            id: player_id.to_string(),
        }),
        "shopToggle" => Ok(SliceOp::ShopToggle {
            id: player_id.to_string(),
        }),
        "shopDoorEnter" => Ok(SliceOp::ShopDoor {
            id: player_id.to_string(),
            shop_id: value
                .get("shopId")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string(),
        }),
        "shopBuy" => {
            let item = value.get("itemId").and_then(Value::as_str).unwrap_or("");
            if item.is_empty() {
                return Err("bad_message");
            }
            Ok(SliceOp::ShopBuy {
                id: player_id.to_string(),
                item: item.to_string(),
            })
        }
        "useItem" => {
            let item = value.get("itemType").and_then(Value::as_str).unwrap_or("");
            if item.is_empty() {
                return Err("bad_message");
            }
            Ok(SliceOp::Use {
                id: player_id.to_string(),
                item: item.to_string(),
            })
        }
        "selectWeaponSlot" => {
            let slot = value.get("slot").and_then(whole_i32).ok_or("bad_message")?;
            Ok(SliceOp::SelectSlot {
                id: player_id.to_string(),
                slot: slot as u8,
            })
        }
        "leaveRoom" => Ok(SliceOp::HardLeave {
            id: player_id.to_string(),
        }),
        _ => Err("bad_message"),
    }
}

pub struct SliceLog {
    dir: PathBuf,
    file: File,
}

impl SliceLog {
    pub fn open(dir: &Path) -> io::Result<Self> {
        fs::create_dir_all(dir)?;
        let file = fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(dir.join("replay.log"))?;
        Ok(Self {
            dir: dir.to_path_buf(),
            file,
        })
    }

    pub fn record(&mut self, slice: &mut Slice, op: SliceOp) -> Result<(), &'static str> {
        slice.apply(op.clone())?;
        let line = serde_json::to_string(&op).map_err(|_| "bad_message")?;
        writeln!(self.file, "{line}").map_err(|_| "bad_message")?;
        self.file.sync_all().map_err(|_| "bad_message")?;
        Ok(())
    }

    pub fn save_snapshot(&self, slice: &Slice) -> io::Result<()> {
        save_snapshot_file(&self.dir, slice)
    }

    /// The live development loop keeps ticks and activity changes in memory.
    /// Its closing state is the replay base, using the existing resume marker.
    pub fn save_checkpoint(&self, slice: &Slice) -> io::Result<()> {
        let staged_log = self.dir.join("replay.checkpoint.tmp");
        write_resume_log(&staged_log, slice.applied_ops())?;
        self.save_snapshot(slice)?;
        fs::rename(&staged_log, self.dir.join("replay.log"))
    }

    pub fn queued_bytes(&self) -> u64 {
        self.file.metadata().map(|meta| meta.len()).unwrap_or(0)
    }

    /// Copy the current log aside, then keep the open file as a resume marker.
    /// The snapshot is written and checked before the live file is truncated.
    pub fn rotate(&mut self, slice: &Slice) -> io::Result<()> {
        self.file.sync_all()?;
        self.save_snapshot(slice)?;
        let current = self.dir.join("replay.log");
        let prev = self.dir.join("replay.prev.log");
        fs::copy(&current, &prev)?;
        let saved = recover(&self.dir, &slice.gameplay().world_id)?;
        if saved.gameplay() != slice.gameplay() {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "replay_mismatch",
            ));
        }
        self.file.set_len(0)?;
        self.file.seek(std::io::SeekFrom::Start(0))?;
        let line = serde_json::to_string(&SliceOp::Resume {
            included_ops: slice.applied_ops(),
        })
        .map_err(|error| io::Error::new(io::ErrorKind::InvalidData, error))?;
        writeln!(self.file, "{line}")?;
        self.file.sync_all()?;
        Ok(())
    }
}

pub fn recover(dir: &Path, world_id: &str) -> io::Result<Slice> {
    let ops = read_ops(dir)?;
    if matches!(ops.first(), Some(SliceOp::Resume { .. })) {
        return replay_ops(dir, world_id, ops);
    }
    let replayed = apply_fresh(world_id, &ops)?;
    let path = dir.join("slice.json");
    if !path.exists() {
        return Ok(replayed);
    }
    let bytes = fs::read(&path)?;
    let file: SnapshotFile = match serde_json::from_slice(&bytes) {
        Ok(file) => file,
        Err(_) => return Ok(replayed),
    };
    if file.gameplay != replayed.gameplay {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "replay_mismatch",
        ));
    }
    let mut slice = replayed;
    slice.interest.restore_event_seq(file.next_event_seq);
    Ok(slice)
}

pub fn replay_all(dir: &Path, world_id: &str) -> io::Result<Slice> {
    replay_ops(dir, world_id, read_ops(dir)?)
}

fn replay_ops(dir: &Path, world_id: &str, ops: Vec<SliceOp>) -> io::Result<Slice> {
    if let Some(SliceOp::Resume { included_ops }) = ops.first().cloned() {
        let mut slice = load_resume_slice(dir, world_id, included_ops)?;
        for op in ops.into_iter().skip(1) {
            slice
                .apply(op)
                .map_err(|code| io::Error::new(io::ErrorKind::InvalidData, code))?;
        }
        return Ok(slice);
    }
    apply_fresh(world_id, &ops)
}

fn load_resume_slice(dir: &Path, world_id: &str, included_ops: u64) -> io::Result<Slice> {
    let file = read_snapshot(dir)
        .ok_or_else(|| io::Error::new(io::ErrorKind::InvalidData, "resume_without_snapshot"))?;
    if file.applied_ops != included_ops || file.gameplay.world_id != world_id {
        return Err(io::Error::new(io::ErrorKind::InvalidData, "replay_mismatch"));
    }
    Ok(Slice::from_saved(file.gameplay, file.applied_ops, file.next_event_seq))
}

fn apply_fresh(world_id: &str, ops: &[SliceOp]) -> io::Result<Slice> {
    let mut slice = Slice::new(world_id);
    for op in ops {
        slice
            .apply(op.clone())
            .map_err(|code| io::Error::new(io::ErrorKind::InvalidData, code))?;
    }
    if slice.gameplay.world_id != world_id {
        return Err(io::Error::new(io::ErrorKind::InvalidData, "world_mismatch"));
    }
    Ok(slice)
}

fn read_snapshot(dir: &Path) -> Option<SnapshotFile> {
    let bytes = fs::read(dir.join("slice.json")).ok()?;
    serde_json::from_slice(&bytes).ok()
}

pub fn compact_verified(dir: &Path, world_id: &str) -> io::Result<Slice> {
    let slice = recover(dir, world_id)?;
    save_snapshot_file(dir, &slice)?;
    let next = dir.join("replay.next.log");
    write_resume_log(&next, slice.applied_ops())?;
    let prev = dir.join("replay.prev.log");
    let older = dir.join("replay.prev2.log");
    if prev.exists() {
        let _ = fs::rename(&prev, &older);
    }
    fs::rename(dir.join("replay.log"), &prev)?;
    fs::rename(&next, dir.join("replay.log"))?;
    let checked = recover(dir, world_id)?;
    if checked.gameplay() != slice.gameplay() {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "replay_mismatch",
        ));
    }
    let _ = fs::remove_file(&older);
    Ok(checked)
}

fn write_resume_log(path: &Path, included_ops: u64) -> io::Result<()> {
    let mut file = File::create(path)?;
    let line = serde_json::to_string(&SliceOp::Resume { included_ops })?;
    writeln!(file, "{line}")?;
    file.sync_all()
}

fn save_snapshot_file(dir: &Path, slice: &Slice) -> io::Result<()> {
    let body = serde_json::to_vec_pretty(&SnapshotFile {
        gameplay: slice.gameplay().clone(),
        next_event_seq: slice.next_event_seq(),
        applied_ops: slice.applied_ops(),
    })?;
    let tmp = dir.join("slice.json.tmp");
    let dest = dir.join("slice.json");
    {
        let mut file = File::create(&tmp)?;
        file.write_all(&body)?;
        file.sync_all()?;
    }
    let read_back = fs::read(&tmp)?;
    if read_back != body {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "snapshot mismatch",
        ));
    }
    if dest.exists() {
        fs::remove_file(&dest)?;
    }
    fs::rename(&tmp, &dest)
}

pub fn replay_prefix(dir: &Path, world_id: &str, ops: u64) -> io::Result<Slice> {
    let stored = read_ops(dir)?;
    if matches!(stored.first(), Some(SliceOp::Resume { .. })) {
        return replay_ops(
            dir,
            world_id,
            stored.into_iter().take(ops as usize).collect(),
        );
    }
    let mut slice = Slice::new(world_id);
    for op in stored.into_iter().take(ops as usize) {
        slice
            .apply(op)
            .map_err(|code| io::Error::new(io::ErrorKind::InvalidData, code))?;
    }
    Ok(slice)
}

pub fn replay_through_tick(dir: &Path, world_id: &str, tick: u64) -> io::Result<Slice> {
    let mut ops = read_ops(dir)?.into_iter().peekable();
    let mut slice = if let Some(SliceOp::Resume { included_ops }) = ops.peek() {
        let resumed = load_resume_slice(dir, world_id, *included_ops)?;
        ops.next();
        if tick < resumed.gameplay.tick {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "tick_before_checkpoint",
            ));
        }
        if tick == resumed.gameplay.tick {
            return Ok(resumed);
        }
        resumed
    } else {
        Slice::new(world_id)
    };
    for op in ops {
        let finished = matches!(op, SliceOp::Tick) && slice.gameplay.tick + 1 == tick;
        slice
            .apply(op)
            .map_err(|code| io::Error::new(io::ErrorKind::InvalidData, code))?;
        if finished {
            break;
        }
    }
    Ok(slice)
}

fn read_ops(dir: &Path) -> io::Result<Vec<SliceOp>> {
    let path = dir.join("replay.log");
    if !path.exists() {
        return Ok(Vec::new());
    }
    let text = fs::read_to_string(path)?;
    let torn = !text.is_empty() && !text.ends_with('\n');
    let mut lines: Vec<&str> = text.split('\n').collect();
    if torn {
        lines.pop();
    }
    let mut ops = Vec::new();
    for line in lines {
        let line = line.trim();
        if line.is_empty() {
            continue;
        }
        ops.push(
            serde_json::from_str(line)
                .map_err(|error| io::Error::new(io::ErrorKind::InvalidData, error.to_string()))?,
        );
    }
    Ok(ops)
}

pub fn error_line(code: &str) -> String {
    json!({ "type": "error", "code": code }).to_string()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn scratch(name: &str) -> PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("win-slice-{name}-{nanos}"));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    /// The 10 km baked flat world (docs/37) loads from its files, keeps its
    /// tiles out of the log and snapshot, and replays to the same state.
    #[test]
    fn baked_flat_world_loads_publishes_and_replays() {
        let world_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../client/worlds/flat10k");
        if !world_dir.join("manifest.json").is_file() {
            eprintln!("skip: flat world not baked");
            return;
        }
        let world = BakedWorld::load(&world_dir).unwrap();
        assert_eq!((world.width, world.height), (10_000, 10_000));
        let dir = scratch("flat-world");
        let mut log = SliceLog::open(&dir).unwrap();
        let mut slice = Slice::new("world_flat10k");
        let dir_text = world_dir.to_string_lossy().to_string();
        assert_eq!(
            slice.apply(SliceOp::LoadWorld {
                id: world.id.clone(),
                dir: dir_text.clone(),
                hash: "wrong".into(),
            }),
            Err("world_hash_mismatch")
        );
        log.record(
            &mut slice,
            SliceOp::LoadWorld {
                id: world.id.clone(),
                dir: dir_text,
                hash: world.world_hash.clone(),
            },
        )
        .unwrap();
        assert!(slice.gameplay.terrain.is_empty());
        assert_eq!(slice.map_span(), (10_000, 10_000));
        assert_eq!(slice.gameplay.shops.len(), world.shops.len());
        // Every resource kind lies within 25 m of the respawn point.
        let (sx, sy) = world.spawn;
        for kind in ["brick", "grass", "tree", "iron", "crate"] {
            assert!(
                slice.gameplay.cells.iter().any(|cell| cell.kind == kind
                    && (cell.x - sx).abs() <= 25
                    && (cell.y - sy).abs() <= 25),
                "{kind} near spawn"
            );
        }
        assert_eq!(slice.code_at(0, 0), Some(2), "ocean border");
        assert!(slice.spawnable(sx, sy, "a"));
        let line = slice.map_line();
        assert!(line.len() < 4_096, "map line must not stream tiles");
        assert!(line.contains(&world.world_hash));
        let (ax, ay, aw, ah) = slice.play_region();
        assert_eq!((ax, ay, aw, ah), (world.arena.0, world.arena.1, world.arena.2, world.arena.2));
        log.record(&mut slice, SliceOp::Join { id: "a".into() }).unwrap();
        log.record(&mut slice, SliceOp::Select { id: "a".into(), x: sx, y: sy })
            .unwrap();
        for _ in 0..240 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
        }
        let started = Instant::now();
        let packets = slice.publish();
        assert!(!packets.is_empty() || slice.gameplay.players.len() == 1);
        assert!(
            started.elapsed().as_millis() < 200,
            "publish must not walk the whole map"
        );
        // Relief blocks sight through the static wall grid.
        let wall = (0..world.width)
            .flat_map(|x| (0..world.height).map(move |y| (x, y)))
            .step_by(7919)
            .find(|&(x, y)| world.code_at(x, y) == Some(1))
            .unwrap();
        assert!(slice.sight_block(wall.0, wall.1));
        log.save_snapshot(&slice).unwrap();
        drop(log);
        let snapshot = fs::read_to_string(dir.join("slice.json")).unwrap();
        assert!(snapshot.len() < 8_000_000, "snapshot must not hold the tile grid");
        let loaded = recover(&dir, "world_flat10k").unwrap();
        assert_eq!(loaded.gameplay(), slice.gameplay());
        assert_eq!(loaded.map_span(), (10_000, 10_000));
        let replayed = replay_all(&dir, "world_flat10k").unwrap();
        assert_eq!(replayed.gameplay().cells, slice.gameplay.cells);
    }

    fn activate(slice: &mut Slice, id: &str, x: i32, y: i32) {
        slice.apply(SliceOp::Join { id: id.into() }).unwrap();
        // Test fighters play Leader 03, the one character with a melee weapon.
        slice
            .apply(SliceOp::ChooseSkin { id: id.into(), skin: HAMMER_SKIN })
            .unwrap();
        slice
            .apply(SliceOp::Select {
                id: id.into(),
                x,
                y,
            })
            .unwrap();
        for _ in 0..200 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.gameplay.players[id].phase == LifePhase::Alive {
                break;
            }
        }
        assert_eq!(slice.gameplay.players[id].phase, LifePhase::Alive);
        assert_eq!(slice.gameplay.players[id].hp, 100);
    }

    fn wait_until_vulnerable(slice: &mut Slice, id: &str) {
        for _ in 0..400 {
            if slice.gameplay.players[id].invincible_until_ms <= slice.now_ms() {
                return;
            }
            slice.apply(SliceOp::Tick).unwrap();
        }
        panic!("invulnerability did not end");
    }

    #[test]
    fn dev_guardian_squad_holds_on_open_ground_beside_the_guardian() {
        let assets = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../assets");
        let tiles = crate::load_tile_file(&assets.join("config/colors.json")).unwrap();
        let png = fs::read(assets.join("maps/map_20260731_121503.png")).unwrap();
        let grid = crate::decode_grid(&png, &tiles).unwrap();
        let mut slice = Slice::new("map_20260731_121503");
        slice.apply(SliceOp::LoadMap {
            id: "map_20260731_121503".into(),
            width: grid.width as i32,
            height: grid.height as i32,
            terrain: terrain_codes(&grid),
        }).unwrap();
        let mut activity = crate::PlanetDefenseActivity::new();
        activity.enable_developer_build_mode();
        activity.configure_ship(grid.width as i32, grid.height as i32, 1);
        activity.advance_to(crate::PREPARE_MS);
        activity.assign_guardians(vec!["dev".into()]);
        activity.developer_seed_guardian_squad("dev", |x, y| slice.placeable_ground(x, y));
        // Seeding twice does not double the squad.
        activity.developer_seed_guardian_squad("dev", |x, y| slice.placeable_ground(x, y));
        let (gx, gy) = activity.guardian_spawn("dev").unwrap();
        let monsters = activity.view().monsters;
        assert_eq!(monsters.len(), 8);
        for kind in [crate::activity::MonsterKind::Dog, crate::activity::MonsterKind::Heavy, crate::activity::MonsterKind::Flying] {
            assert!(monsters.iter().any(|monster| monster.kind == kind));
        }
        for monster in &monsters {
            assert_eq!(monster.owner_id, "dev");
            assert_eq!(monster.stance, crate::activity::MonsterStance::Hold);
            assert!(slice.placeable_ground(monster.x, monster.y));
            assert!((monster.x - gx).abs().max((monster.y - gy).abs()) < 16);
        }
    }

    #[test]
    fn dev_map_displays_each_structure_in_both_build_states() {
        let assets = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../assets");
        let tiles = crate::load_tile_file(&assets.join("config/colors.json")).unwrap();
        let png = fs::read(assets.join("maps/map_20260731_121503.png")).unwrap();
        let grid = crate::decode_grid(&png, &tiles).unwrap();
        let mut slice = Slice::new("map_20260731_121503");
        slice.apply(SliceOp::LoadMap {
            id: "map_20260731_121503".into(),
            width: grid.width as i32,
            height: grid.height as i32,
            terrain: terrain_codes(&grid),
        }).unwrap();
        let mut activity = crate::PlanetDefenseActivity::new();
        activity.enable_developer_build_mode();
        activity.configure_ship(grid.width as i32, grid.height as i32, 1);
        activity.advance_to(crate::PREPARE_MS);
        activity.developer_seed_structure_showcase(|x, y| slice.placeable_ground(x, y));
        let rows = activity.view().structures;
        assert_eq!(rows.len(), 12);
        // Check a walkable approach to each station with all twelve footprints occupied.
        let mut occupied = std::collections::HashSet::new();
        for row in &rows {
            let span = if matches!(row.kind, crate::StructureKind::ArmorPiercingCannon | crate::StructureKind::CloseDefenseGun) { 2 } else { 1 };
            for x in row.x..row.x + span {
                for y in row.y..row.y + span {
                    assert!(slice.placeable_ground(x, y) && occupied.insert((x, y)));
                }
            }
        }
        let mut reachable = std::collections::HashSet::from([(50, 50)]);
        let mut frontier = vec![(50, 50)];
        while let Some((x, y)) = frontier.pop() {
            for cell in [(x-1,y),(x+1,y),(x,y-1),(x,y+1)] {
                if !occupied.contains(&cell) && slice.placeable_ground(cell.0,cell.1) && reachable.insert(cell) {
                    frontier.push(cell);
                }
            }
        }
        for row in &rows {
            assert!([(row.x-1,row.y),(row.x,row.y-1),(row.x+1,row.y),(row.x,row.y+1)].iter().any(|p| reachable.contains(p)), "unreachable {:?}",row.kind);
            for other in rows.iter().filter(|s| s.id != row.id) {
                assert!((row.x-other.x).pow(2)+(row.y-other.y).pow(2) >= 36);
            }
        }
        for row in &rows {
            assert_eq!(rows.iter().filter(|s| s.kind == row.kind && s.complete == row.complete).count(), 1);
        }
    }

    #[test]
    fn step_matches_sixty_hz_and_knife_rounding() {
        assert_eq!(STEP_NS, 1_000_000_000 / 60);
        assert_eq!(settle_melee(50, 1.0), 50);
        assert_eq!(settle_melee(50, 0.3), 15);
        assert_eq!(settle_melee(0, 1.0), 0);
    }

    #[test]
    fn wall_and_dead_moves_do_not_change_position() {
        let mut slice = Slice::new("map_test");
        slice.apply(SliceOp::Join { id: "a".into() }).unwrap();
        let rejected = slice.apply(SliceOp::Select {
            id: "a".into(),
            x: 0,
            y: 2,
        });
        assert_eq!(rejected.unwrap_err(), "invalid_spawn");
        activate(&mut slice, "a", 7, 2);
        let origin = slice.gameplay.players["a"].x;
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 1.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        for _ in 0..400 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        let x = slice.gameplay.players["a"].x;
        assert!(x > origin);
        assert!(x + CORNER_MARGIN < 8.0);

        let stuck = slice.gameplay.players["a"].clone();
        slice.gameplay.players.get_mut("a").unwrap().hp = 0;
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 1.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap_err();
        slice.apply(SliceOp::Tick).unwrap();
        assert_eq!(slice.gameplay.players["a"].x, stuck.x);
        assert_eq!(slice.gameplay.players["a"].y, stuck.y);
    }

    #[test]
    fn leave_room_removes_only_the_sender() {
        let mut slice = Slice::new("map_test");
        slice.apply(SliceOp::Join { id: "a".into() }).unwrap();
        slice.apply(SliceOp::Join { id: "b".into() }).unwrap();
        let op = command_from_message("a", &json!({"type":"leaveRoom","playerId":"b"})).unwrap();
        slice.apply(op).unwrap();
        assert!(!slice.gameplay.players.contains_key("a"));
        assert!(slice.gameplay.players.contains_key("b"));
    }

    #[test]
    fn claimed_coordinate_and_pistol_are_not_applied() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        let before = slice.gameplay.players["a"].clone();
        let op = command_from_message(
            "a",
            &json!({"type":"input","moveX":0,"moveY":0,"aim":0,"x":99,"y":40}),
        )
        .unwrap();
        slice.apply(op).unwrap();
        assert_eq!(slice.gameplay.players["a"].x, before.x);
        assert_eq!(slice.gameplay.players["a"].y, before.y);
        let op = command_from_message("a", &json!({"type":"attack","weaponId":"pistol"})).unwrap();
        slice.apply(op).unwrap();
        assert!(slice.gameplay.players["a"].secondary.is_empty());
        assert!(slice.gameplay.bullets.is_empty());
        assert!(slice.gameplay.damages.is_empty());
    }

    #[test]
    fn only_leader_three_carries_the_hammer() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "b", 2, 3);
        wait_until_vulnerable(&mut slice, "b");
        activate(&mut slice, "a", 2, 2);
        slice.apply(SliceOp::ChooseSkin { id: "a".into(), skin: 0 }).unwrap();
        for _ in 0..20 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        slice
            .apply(SliceOp::Input { id: "a".into(), move_x: 0.0, move_y: 0.0, aim: std::f32::consts::FRAC_PI_2 })
            .unwrap();
        // A soldier has no melee weapon: slot 3 is empty and swings do nothing.
        assert_eq!(held_weapon(&slice.gameplay.players["a"]), "");
        slice.apply(SliceOp::Melee { id: "a".into() }).unwrap();
        assert!(slice.gameplay.damages.is_empty());
        assert_eq!(slice.gameplay.players["b"].hp, 100);
        // Leader 03 swings the hammer with the old knife's numbers.
        slice.apply(SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN }).unwrap();
        assert_eq!(held_weapon(&slice.gameplay.players["a"]), "hammer");
        slice.apply(SliceOp::Melee { id: "a".into() }).unwrap();
        assert_eq!(slice.gameplay.players["b"].hp, 100 - slice.gameplay.damages.last().unwrap().amount);
        // Changing to a soldier with a gun leaves the emptied slot for the gun.
        slice.gameplay.players.get_mut("a").unwrap().primary = "rifle".into();
        slice.apply(SliceOp::ChooseSkin { id: "a".into(), skin: 1 }).unwrap();
        assert_eq!(slice.gameplay.players["a"].active_slot, 1);
        assert_eq!(slice.select_slot("a", 3), Err("empty_weapon_slot"));
    }

    #[test]
    fn melee_respects_arc_range_invulnerability_and_death() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "b", 2, 3);
        wait_until_vulnerable(&mut slice, "b");
        activate(&mut slice, "a", 2, 2);
        slice.apply(SliceOp::Melee { id: "a".into() }).unwrap();
        assert!(slice.gameplay.damages.is_empty());
        assert_eq!(slice.gameplay.players["b"].hp, 100);
        for _ in 0..20 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: std::f32::consts::FRAC_PI_2,
            })
            .unwrap();
        slice.apply(SliceOp::Melee { id: "a".into() }).unwrap();
        assert_eq!(slice.gameplay.damages.last().unwrap().amount, 15);
        assert_eq!(slice.gameplay.players["b"].hp, 85);
        wait_until_vulnerable(&mut slice, "a");
        slice.apply(SliceOp::Melee { id: "a".into() }).unwrap();
        assert_eq!(slice.gameplay.damages.last().unwrap().amount, 50);
        assert_eq!(slice.gameplay.players["b"].hp, 35);
        for _ in 0..20 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        slice.apply(SliceOp::Melee { id: "a".into() }).unwrap();
        assert_eq!(slice.gameplay.players["b"].hp, 0);
        assert_eq!(slice.gameplay.players["b"].phase, LifePhase::Selecting);
        assert_eq!(slice.gameplay.players["b"].gold, 0);
        assert_eq!(slice.gameplay.players["a"].gold, 4);
        let dead = slice.apply(SliceOp::Melee { id: "b".into() });
        assert_eq!(dead.unwrap_err(), "attack_blocked");
        assert_eq!(slice.gameplay.players["a"].hp, 100);
    }

    #[test]
    fn hidden_player_is_absent_from_the_vision_json() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "west", 2, 2);
        activate(&mut slice, "north", 2, 14);
        slice
            .apply(SliceOp::Input {
                id: "west".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        let packets = slice.publish();
        let west = packets
            .iter()
            .find(|packet| packet.viewer_id == "west")
            .unwrap();
        assert!(!west.actor_ids.iter().any(|id| id == "north"));
        assert!(!west.json.contains("north"));
        assert!(!west.json.contains("14.5"));
        activate(&mut slice, "east", 9, 2);
        slice
            .apply(SliceOp::Input {
                id: "west".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        for _ in 0..80 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        let packets = slice.publish();
        let west = packets
            .iter()
            .find(|packet| packet.viewer_id == "west")
            .unwrap();
        assert!(!west.actor_ids.iter().any(|id| id == "east"));
        assert!(!west.json.contains("\"east\""));
    }

    #[test]
    fn reconnect_keeps_the_body_and_replay_matches_the_snapshot() {
        let dir = scratch("replay");
        let mut log = SliceLog::open(&dir).unwrap();
        let mut slice = Slice::new("map_test");
        log.record(&mut slice, SliceOp::Join { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN })
            .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "a".into(),
                x: 4,
                y: 4,
            },
        )
        .unwrap();
        for _ in 0..200 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].phase == LifePhase::Alive {
                break;
            }
        }
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 1.0,
                move_y: 0.0,
                aim: 0.0,
            },
        )
        .unwrap();
        log.record(&mut slice, SliceOp::Tick).unwrap();
        let moved = slice.gameplay.players["a"].clone();
        log.record(&mut slice, SliceOp::Leave { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::Join { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN })
            .unwrap();
        assert!(slice.gameplay.players["a"].connected);
        assert_eq!(slice.gameplay.players["a"].x, moved.x);
        assert_eq!(slice.gameplay.players["a"].hp, moved.hp);
        assert_eq!(slice.gameplay.players["a"].phase, LifePhase::Alive);
        let _ = slice.publish();
        log.save_snapshot(&slice).unwrap();
        let loaded = recover(&dir, "map_test").unwrap();
        assert_eq!(loaded.gameplay(), slice.gameplay());
        assert_eq!(loaded.next_event_seq(), slice.next_event_seq());
        let replayed = replay_through_tick(&dir, "map_test", slice.gameplay.tick).unwrap();
        assert_eq!(
            replayed.gameplay().players["a"].x,
            slice.gameplay.players["a"].x
        );
        assert_eq!(replayed.gameplay().players["a"].hp, 100);

        let mut bad: SnapshotFile =
            serde_json::from_slice(&fs::read(dir.join("slice.json")).unwrap()).unwrap();
        bad.gameplay.tick = 1;
        fs::write(dir.join("slice.json"), serde_json::to_vec(&bad).unwrap()).unwrap();
        match recover(&dir, "map_test") {
            Err(error) => assert_eq!(error.kind(), io::ErrorKind::InvalidData),
            Ok(_) => panic!("mismatched snapshot was accepted"),
        }
    }

    #[test]
    fn spawn_blocked_when_an_alive_body_occupies_the_tile() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 3, 3);
        slice.apply(SliceOp::Join { id: "b".into() }).unwrap();
        slice
            .apply(SliceOp::Select {
                id: "b".into(),
                x: 4,
                y: 3,
            })
            .unwrap();
        slice.gameplay.players.get_mut("a").unwrap().x = 4.5;
        slice.gameplay.players.get_mut("a").unwrap().y = 3.5;
        for _ in 0..200 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.gameplay.players["b"].phase != LifePhase::Countdown {
                break;
            }
        }
        assert_eq!(slice.gameplay.players["b"].phase, LifePhase::Selecting);
        assert_eq!(slice.gameplay.players["b"].hp, 0);
        assert!(slice
            .gameplay
            .notes
            .iter()
            .any(|note| note.code == "spawn_blocked"));
    }

    fn arm(slice: &mut Slice, id: &str, weapon: &str) {
        let holding = if weapon_by_id(weapon).unwrap().slot == 2 {
            slice.gameplay.players[id].secondary.clone()
        } else {
            slice.gameplay.players[id].primary.clone()
        };
        if holding != weapon {
            slice
                .apply(SliceOp::Grant {
                    id: id.into(),
                    weapon: weapon.into(),
                })
                .unwrap();
        }
        if slice.gameplay.players[id].ammo_in_mag == 0 {
            slice.apply(SliceOp::Reload { id: id.into() }).unwrap();
        }
        for _ in 0..400 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.gameplay.players[id].ammo_in_mag > 0 {
                break;
            }
        }
        assert!(slice.gameplay.players[id].ammo_in_mag > 0);
    }

    #[test]
    fn pistol_reload_hits_for_ten_and_an_empty_mag_does_not_fire() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        activate(&mut slice, "b", 4, 2);
        wait_until_vulnerable(&mut slice, "a");
        wait_until_vulnerable(&mut slice, "b");
        slice
            .apply(SliceOp::Grant {
                id: "a".into(),
                weapon: "pistol".into(),
            })
            .unwrap();
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        assert!(slice.gameplay.bullets.is_empty());
        assert_eq!(slice.gameplay.players["a"].ammo_reserve, 60);
        arm(&mut slice, "a", "pistol");
        assert_eq!(slice.gameplay.players["a"].ammo_in_mag, 10);
        assert_eq!(slice.gameplay.players["a"].ammo_reserve, 50);
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        for _ in 0..12 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        assert_eq!(slice.gameplay.players["b"].hp, 90);
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        assert_eq!(slice.gameplay.players["b"].hp, 90);
        for _ in 0..70 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        slice.gameplay.players.get_mut("b").unwrap().hp = 5;
        slice.gameplay.players.get_mut("b").unwrap().phase = LifePhase::Alive;
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        for _ in 0..12 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        assert_eq!(slice.gameplay.players["b"].hp, -5);
        assert_eq!(slice.gameplay.players["b"].phase, LifePhase::Selecting);
        assert!(slice.last_tick_ns() > 0);
    }

    #[test]
    fn crate_breaks_and_iron_loses_one_hit_point_per_shot() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 3, 2);
        wait_until_vulnerable(&mut slice, "a");
        arm(&mut slice, "a", "pistol");
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        for _ in 0..20 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        let crate_hp = slice
            .gameplay
            .cells
            .iter()
            .find(|cell| cell.kind == "crate")
            .unwrap()
            .hp;
        assert_eq!(crate_hp, 0);
        assert!(!slice.blocks_movement_at(5, 2));

        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 6, 3);
        wait_until_vulnerable(&mut slice, "a");
        arm(&mut slice, "a", "sniper");
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: std::f32::consts::FRAC_PI_2,
            })
            .unwrap();
        for shot in 0..5 {
            slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
            for _ in 0..30 {
                slice.apply(SliceOp::Tick).unwrap();
            }
            let hp = slice
                .gameplay
                .cells
                .iter()
                .find(|cell| cell.kind == "iron")
                .unwrap()
                .hp;
            assert_eq!(hp, 5 - (shot + 1));
            for _ in 0..160 {
                slice.apply(SliceOp::Tick).unwrap();
            }
        }
    }

    #[test]
    fn water_lets_a_bullet_through_and_a_wall_stops_it() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 4, 5);
        wait_until_vulnerable(&mut slice, "a");
        arm(&mut slice, "a", "pistol");
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: std::f32::consts::FRAC_PI_2,
            })
            .unwrap();
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        for _ in 0..8 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        assert!(slice.gameplay.bullets.iter().any(|bullet| bullet.y > 6.5));

        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 7, 2);
        wait_until_vulnerable(&mut slice, "a");
        arm(&mut slice, "a", "pistol");
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        for _ in 0..8 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        assert!(slice.gameplay.bullets.is_empty());
    }

    #[test]
    fn a_bullet_behind_the_wall_is_left_out_of_vision() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "west", 2, 2);
        slice.gameplay.bullets.push(Bullet {
            id: "b-hidden".into(),
            owner_id: "west".into(),
            x: 9.5,
            y: 2.5,
            vx: 1.0,
            vy: 0.0,
            range_left: 10.0,
            damage: 10,
            attacker_scale: 1.0,
            client_launch: None,
            flight: None,
        });
        slice
            .apply(SliceOp::Input {
                id: "west".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        let packets = slice.publish();
        let west = packets
            .iter()
            .find(|packet| packet.viewer_id == "west")
            .unwrap();
        assert!(!west.json.contains("b-hidden"));
        assert!(!west.json.contains("9.5"));
    }

    #[test]
    fn ranged_damage_can_be_negative_and_replay_matches() {
        let dir = scratch("gun");
        let mut log = SliceLog::open(&dir).unwrap();
        let mut slice = Slice::new("map_test");
        log.record(&mut slice, SliceOp::Join { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN })
            .unwrap();
        log.record(&mut slice, SliceOp::Join { id: "b".into() })
            .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "a".into(),
                x: 2,
                y: 2,
            },
        )
        .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "b".into(),
                x: 4,
                y: 2,
            },
        )
        .unwrap();
        for _ in 0..200 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].phase == LifePhase::Alive
                && slice.gameplay.players["b"].phase == LifePhase::Alive
            {
                break;
            }
        }
        for _ in 0..200 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].invincible_until_ms <= slice.now_ms() {
                break;
            }
        }
        log.record(
            &mut slice,
            SliceOp::Grant {
                id: "a".into(),
                weapon: "pistol".into(),
            },
        )
        .unwrap();
        log.record(&mut slice, SliceOp::Reload { id: "a".into() })
            .unwrap();
        for _ in 0..40 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].ammo_in_mag > 0 {
                break;
            }
        }
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            },
        )
        .unwrap();
        log.record(&mut slice, SliceOp::Attack { id: "a".into() })
            .unwrap();
        for _ in 0..12 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
        }
        assert_eq!(slice.gameplay.players["b"].hp, 90);
        log.save_snapshot(&slice).unwrap();
        let loaded = recover(&dir, "map_test").unwrap();
        assert_eq!(loaded.gameplay(), slice.gameplay());
    }

    #[test]
    fn crate_gold_waits_out_the_grace_then_replay_matches() {
        let dir = scratch("drop");
        let mut log = SliceLog::open(&dir).unwrap();
        let mut slice = Slice::new("map_test");
        log.record(&mut slice, SliceOp::Join { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN })
            .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "a".into(),
                x: 4,
                y: 2,
            },
        )
        .unwrap();
        for _ in 0..400 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].phase == LifePhase::Alive
                && slice.gameplay.players["a"].invincible_until_ms <= slice.now_ms()
            {
                break;
            }
        }
        log.record(
            &mut slice,
            SliceOp::Grant {
                id: "a".into(),
                weapon: "pistol".into(),
            },
        )
        .unwrap();
        log.record(&mut slice, SliceOp::Reload { id: "a".into() })
            .unwrap();
        for _ in 0..80 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].ammo_in_mag > 0 {
                break;
            }
        }
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            },
        )
        .unwrap();
        log.record(&mut slice, SliceOp::Attack { id: "a".into() })
            .unwrap();
        for _ in 0..20 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
        }
        assert_eq!(slice.gameplay.players["a"].gold, 0);
        assert_eq!(slice.gameplay.drops.len(), 1);
        assert_eq!(slice.gameplay.drops[0].drop_type, "gold");
        assert_eq!(slice.gameplay.drops[0].amount, 2);
        for _ in 0..80 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].gold == 2 {
                break;
            }
        }
        assert_eq!(slice.gameplay.players["a"].gold, 2);
        assert!(slice.gameplay.drops.is_empty());
        log.save_snapshot(&slice).unwrap();
        let loaded = recover(&dir, "map_test").unwrap();
        assert_eq!(loaded.gameplay(), slice.gameplay());
    }

    #[test]
    fn a_drop_behind_the_wall_is_left_out_of_vision() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "west", 2, 2);
        slice.gameplay.drops.push(GroundDrop {
            contents: None,
            id: "d-hidden".into(),
            drop_type: "gold".into(),
            amount: 2,
            x: 9.5,
            y: 2.5,
            tile_x: 9,
            tile_y: 2,
            spawned_at_ms: 0,
            death_box_timer: None,
        });
        slice
            .apply(SliceOp::Input {
                id: "west".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        let packets = slice.publish();
        let west = packets
            .iter()
            .find(|packet| packet.viewer_id == "west")
            .unwrap();
        assert!(!west.json.contains("d-hidden"));
        assert!(!west.json.contains("9.5"));
    }

    #[test]
    fn apple_interrupt_keeps_a_penalty_and_only_completion_spends_it() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        wait_until_vulnerable(&mut slice, "a");
        slice.gameplay.players.get_mut("a").unwrap().pack.apple = 1;
        slice
            .apply(SliceOp::Use {
                id: "a".into(),
                item: "apple".into(),
            })
            .unwrap();
        assert_eq!(slice.gameplay.players["a"].pack.use_required_ms, 5000);
        assert_eq!(slice.gameplay.players["a"].pack.apple, 1);
        for _ in 0..100 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        let elapsed = slice.gameplay.players["a"].pack.use_elapsed_ms;
        assert!(elapsed > 0 && elapsed < 5000);
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 1.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        slice.apply(SliceOp::Tick).unwrap();
        let expected = (5000 - elapsed + 500).clamp(1000, 5000);
        assert_eq!(slice.gameplay.players["a"].pack.apple_next_ms, expected);
        assert_eq!(slice.gameplay.players["a"].pack.apple, 1);
        assert_eq!(slice.gameplay.players["a"].pack.satiety, 0);
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        slice
            .apply(SliceOp::Use {
                id: "a".into(),
                item: "apple".into(),
            })
            .unwrap();
        assert_eq!(slice.gameplay.players["a"].pack.use_required_ms, expected);
        for _ in 0..400 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].pack.apple == 0 {
                break;
            }
        }
        assert_eq!(slice.gameplay.players["a"].pack.apple, 0);
        assert_eq!(slice.gameplay.players["a"].pack.satiety, 5);
        assert!(slice.gameplay.players["a"].pack.use_item.is_empty());
    }

    #[test]
    fn craft_spends_once_and_a_short_recipe_does_not_spend() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        let body = slice.gameplay.players.get_mut("a").unwrap();
        body.gold = 1;
        body.pack.grass = 1;
        body.pack.apple = 1;
        assert_eq!(
            slice.apply(SliceOp::Craft {
                id: "a".into(),
                recipe: "pie".into()
            }),
            Err("not_enough_materials")
        );
        assert_eq!(slice.gameplay.players["a"].gold, 1);
        assert_eq!(slice.gameplay.players["a"].pack.pie, 0);
        slice.gameplay.players.get_mut("a").unwrap().pack.grass = 2;
        slice
            .apply(SliceOp::Craft {
                id: "a".into(),
                recipe: "pie".into(),
            })
            .unwrap();
        assert_eq!(slice.gameplay.players["a"].gold, 0);
        assert_eq!(slice.gameplay.players["a"].pack.grass, 0);
        assert_eq!(slice.gameplay.players["a"].pack.apple, 0);
        assert_eq!(slice.gameplay.players["a"].pack.pie, 1);
        assert_eq!(
            slice.apply(SliceOp::Craft {
                id: "a".into(),
                recipe: "pie".into()
            }),
            Err("not_enough_gold")
        );
        assert_eq!(slice.gameplay.players["a"].pack.pie, 1);
    }

    #[test]
    fn armor_reduces_the_pistol_and_body_armor_slows_the_step() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        activate(&mut slice, "b", 4, 2);
        wait_until_vulnerable(&mut slice, "a");
        wait_until_vulnerable(&mut slice, "b");
        slice
            .apply(SliceOp::Equip {
                id: "b".into(),
                piece: "head_3".into(),
            })
            .unwrap();
        slice
            .apply(SliceOp::Equip {
                id: "b".into(),
                piece: "body_3".into(),
            })
            .unwrap();
        arm(&mut slice, "a", "pistol");
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        for _ in 0..12 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        assert_eq!(slice.gameplay.players["b"].hp, 96);

        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        wait_until_vulnerable(&mut slice, "a");
        slice
            .apply(SliceOp::Equip {
                id: "a".into(),
                piece: "body_3".into(),
            })
            .unwrap();
        let start_y = slice.gameplay.players["a"].y;
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 1.0,
                aim: 0.0,
            })
            .unwrap();
        for _ in 0..60 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        let y = slice.gameplay.players["a"].y;
        let expected = start_y + SPEED * 0.91;
        assert!((y - expected).abs() < 0.01, "y={y}, expected={expected}");
    }

    #[test]
    fn death_box_unattended_timer_restarts_when_a_player_returns() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "owner", 2, 2);
        activate(&mut slice, "visitor", 3, 2);
        slice.gameplay.players.get_mut("visitor").unwrap().x = 20.0;
        assert!(slice.activity_damage_player("owner", 999));
        let start = slice.now_ms();
        slice.expire_death_boxes(start + 59_999);
        assert_eq!(slice.gameplay.drops.len(), 1);
        slice.gameplay.players.get_mut("visitor").unwrap().x = 3.0;
        slice.expire_death_boxes(start + 60_000);
        slice.gameplay.players.get_mut("visitor").unwrap().connected = false;
        slice.expire_death_boxes(start + 61_000);
        slice.expire_death_boxes(start + 120_999);
        assert_eq!(slice.gameplay.drops.len(), 1);
        slice.expire_death_boxes(start + 121_000);
        assert!(slice.gameplay.drops.is_empty());
    }

    #[test]
    fn death_box_expires_at_three_minutes_even_with_a_looter() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "owner", 2, 2);
        activate(&mut slice, "visitor", 3, 2);
        assert!(slice.activity_damage_player("owner", 999));
        let start = slice.now_ms();
        assert_eq!(slice.gameplay.drops[0].spawned_at_ms, start);
        slice.expire_death_boxes(start + 179_999);
        assert_eq!(slice.gameplay.drops.len(), 1);
        slice.expire_death_boxes(start + 180_000);
        assert!(slice.gameplay.drops.is_empty());
    }

    #[test]
    fn shotgun_resource_hits_break_grass_and_crates_once() {
        for (kind, loot) in [("grass", "grass"), ("crate", "gold")] {
            let mut slice = Slice::new("map_test");
            activate(&mut slice, "a", 2, 2);
            arm(&mut slice, "a", "shotgun");
            slice.gameplay.cells.retain(|cell| (cell.x,cell.y) != (3,2));
            slice.gameplay.cells.push(Cell { x:3, y:2, kind:kind.into(), hp:regen_hp(kind) });
            slice.attack_with_result("a", Some((None,None,0)), None).unwrap();
            for bullet in slice.gameplay.bullets.clone() {
                let message = json!({"type":"clientImpact","shot":bullet.id,"cell":[3,2],"damage":40});
                slice.apply(command_from_message("a",&message).unwrap()).unwrap();
            }
            assert_eq!(slice.gameplay.cells.iter().find(|c| (c.x,c.y)==(3,2)).unwrap().hp, 0);
            let amount: u32 = slice.gameplay.drops.iter().filter(|d| d.drop_type == loot).map(|d| d.amount).sum();
            assert_eq!(amount, if kind == "grass" {1} else {2});
        }
    }

    #[test]
    fn aimed_shot_keeps_its_pitch_until_impact() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        arm(&mut slice,"a","shotgun");
        let msg = json!({"type":"clientAttack","aim":0,"damage":0,"sight":[0.16,1.5,0,1.2]});
        slice.apply(command_from_message("a",&msg).unwrap()).unwrap();
        assert_eq!(slice.gameplay.bullets.len(),6);
        for bullet in &slice.gameplay.bullets {
            assert_eq!(bullet.flight,Some([1.5,1.2]));
            assert!((bullet.x - slice.gameplay.players["a"].x - 0.16).abs() < 0.001);
        }
        slice.step_bullets();
        for bullet in &slice.gameplay.bullets {
            let [x,y,range] = bullet.client_launch.unwrap();
            let distance = range - bullet.range_left;
            assert!(((bullet.x-x).hypot(bullet.y-y) - distance*1.2_f32.cos()).abs() < 0.001);
        }
    }

    #[test]
    fn shotgun_trigger_spends_one_shell_and_distributes_six_pellets() {
        for (id, count) in [("shotgun", 6), ("slug_shotgun", 1)] {
            let mut slice = Slice::new("map_test");
            activate(&mut slice, "a", 2, 2);
            arm(&mut slice, "a", id);
            let before = slice.gameplay.players["a"].ammo_in_mag;
            let aim = slice.gameplay.players["a"].aim;
            slice.attack_with_result("a", Some((None, None, 0)), None).unwrap();
            assert_eq!(slice.gameplay.players["a"].ammo_in_mag, before - 1);
            assert_eq!(slice.gameplay.bullets.len(), count);
            for (i, pellet) in slice.gameplay.bullets.iter().enumerate() {
                assert!(pellet.client_launch.is_some());
                if count == 6 {
                    let angle = (pellet.vy.atan2(pellet.vx) - aim).to_degrees();
                    let start = -30.0 + 10.0 * i as f32;
                    assert!((start - 0.001..=start + 10.001).contains(&angle));
                }
            }
        }
    }

    /// Client-Trusted Architecture: a client shot that carries its own pellet directions
    /// launches exactly those (yaw and per-pellet pitch), with no server spread or fan.
    #[test]
    fn client_pellet_directions_are_used_as_sent() {
        for (id, shots) in [
            ("shotgun", vec![[0.3_f32, -0.05_f32], [0.1, 0.02], [-0.2, 0.0], [0.05, 0.04], [0.4, -0.01], [-0.35, 0.03]]),
            ("smg", vec![[1.234_f32, 0.07_f32]]),
        ] {
            let mut slice = Slice::new("map_test");
            activate(&mut slice, "a", 2, 2);
            arm(&mut slice, "a", id);
            let msg = json!({"type":"clientAttack","aim":0.1,"damage":0,"sight":[0.1,1.4,0.0,0.5],"shots":shots});
            let op = command_from_message("a", &msg).unwrap();
            slice.apply(op).unwrap();
            assert_eq!(slice.gameplay.bullets.len(), shots.len());
            for (bullet, shot) in slice.gameplay.bullets.iter().zip(&shots) {
                assert!((bullet.vy.atan2(bullet.vx) - shot[0]).abs() < 1e-5, "{id}: yaw changed by the server");
                assert_eq!(bullet.flight, Some([1.4, shot[1]]), "{id}: pitch must be the pellet's own");
            }
        }
    }

    #[test]
    fn client_shots_field_is_size_and_format_checked() {
        let ok = |shots: Value| command_from_message("a", &json!({"type":"clientAttack","aim":0.0,"damage":0,"shots":shots}));
        assert!(ok(json!([[0.0, 0.0]])).is_ok());
        assert!(ok(json!([])).is_err());
        assert!(ok(json!([[0.0]])).is_err());
        assert!(ok(json!([[0.0, "x"]])).is_err());
        assert!(ok(Value::Array(vec![json!([0.0, 0.0]); MAX_CLIENT_SHOTS + 1])).is_err());
    }

    #[test]
    fn spare_gun_survives_looting_equipping_and_death() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        activate(&mut slice, "b", 3, 2);
        let owner = slice.gameplay.players.get_mut("b").unwrap();
        owner.primary = "rifle".into();
        owner.primary_mag = 8;
        owner.primary_reserve = 18;
        owner.pack.head = "head_2".into();
        assert!(slice.activity_damage_player("b",999));
        let id = slice.gameplay.drops.last().unwrap().id.clone();
        let a = slice.gameplay.players.get_mut("a").unwrap();
        a.primary = "smg".into();
        a.primary_mag = 5;
        a.primary_reserve = 16;
        slice.begin_use("a",&format!("loot:{id}:0:stow/#0")).unwrap();
        slice.begin_use("a",&format!("loot:{id}:1:stow/head_2")).unwrap();
        assert_eq!(slice.gameplay.players["a"].primary,"smg");
        slice.begin_use("a","equipSpare:2:#0").unwrap();
        assert!(slice.begin_use("a","equipSpare:2:#0").is_err());
        assert_eq!(slice.gameplay.players["a"].primary_mag,8);
        assert!(slice.activity_damage_player("a",999));
        let contents = slice.gameplay.drops.last().unwrap().contents.as_ref().unwrap();
        assert!(contents.guns.contains(&("smg".into(),5,16)));
        assert!(contents.guns.contains(&("rifle".into(),8,18)));
        assert_eq!(contents.items["head_2"],1);
    }

    #[test]
    fn selected_loot_swaps_equipment_and_rejects_stale_clicks() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        activate(&mut slice, "b", 3, 2);
        let owner = slice.gameplay.players.get_mut("b").unwrap();
        owner.primary = "rifle".into();
        owner.primary_mag = 4;
        owner.primary_reserve = 17;
        owner.pack.apple = 2;
        owner.pack.body = "body_3".into();
        assert!(slice.activity_damage_player("b", 999));
        let id = slice.gameplay.drops.last().unwrap().id.clone();
        let player = slice.gameplay.players.get_mut("a").unwrap();
        player.pack.body = "body_1".into();
        player.primary = "smg".into();
        player.active_slot = 1;
        player.ammo_in_mag = 6;
        player.ammo_reserve = 19;
        let gun = format!("loot:{id}:0:rifle");
        slice.begin_use("a", &gun).unwrap();
        assert_eq!(slice.begin_use("a", &gun), Err("loot_changed"));
        let player = &slice.gameplay.players["a"];
        assert_eq!((&*player.primary, player.ammo_in_mag, player.ammo_reserve), ("rifle", 4, 17));
        assert_eq!(player.pack.apple, 0);
        slice.begin_use("a", &format!("loot:{id}:1:body_3")).unwrap();
        slice.begin_use("a", &format!("loot:{id}:2:apple")).unwrap();
        let player = &slice.gameplay.players["a"];
        assert_eq!((&*player.pack.body, player.pack.apple), ("body_3", 2));
        let contents = slice.gameplay.drops.last().unwrap().contents.as_ref().unwrap();
        assert_eq!(contents.guns, vec![("smg".into(), 6, 19)]);
        assert_eq!(contents.items.get("body_1"), Some(&1));
    }

    #[test]
    fn death_clears_the_pack() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        activate(&mut slice, "b", 3, 2);
        wait_until_vulnerable(&mut slice, "a");
        wait_until_vulnerable(&mut slice, "b");
        slice
            .apply(SliceOp::Equip {
                id: "b".into(),
                piece: "head_1".into(),
            })
            .unwrap();
        let owner = slice.gameplay.players.get_mut("b").unwrap();
        owner.secondary = "pistol".into();
        owner.secondary_mag = 4;
        owner.secondary_reserve = 17;
        owner.pack.apple = 3;
        slice.gameplay.players.get_mut("b").unwrap().gold = 9;
        for _ in 0..2 {
            slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
            for _ in 0..20 {
                slice.apply(SliceOp::Tick).unwrap();
            }
        }
        let victim = &slice.gameplay.players["b"];
        assert_eq!(victim.phase, LifePhase::Selecting);
        assert_eq!(victim.gold, 0);
        assert_eq!(victim.pack.apple, 0);
        assert!(victim.pack.head.is_empty());
        let loot = slice.gameplay.drops.iter().find(|d| d.contents.is_some()).unwrap();
        let action = format!("loot:{}", loot.id);
        let old_gold = slice.gameplay.players["a"].gold;
        assert_eq!(loot.contents.as_ref().unwrap().items["apple"], 3);
        assert!(slice.begin_use("b", &action).is_err());
        slice.begin_use("a", &action).unwrap();
        let looter = &slice.gameplay.players["a"];
        assert_eq!(looter.secondary, "pistol");
        assert_eq!((looter.secondary_mag, looter.secondary_reserve), (4, 17));
        assert_eq!(looter.pack.apple, 3);
        assert_eq!(looter.pack.head, "head_1");
        assert_eq!(looter.gold, old_gold + 9);
        assert!(slice.begin_use("a", &action).is_err());
    }

    #[test]
    fn door_channel_is_one_second_and_replay_returns_outside() {
        let dir = scratch("shop");
        let mut log = SliceLog::open(&dir).unwrap();
        let mut slice = Slice::new("map_test");
        log.record(&mut slice, SliceOp::Join { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN })
            .unwrap();
        log.record(&mut slice, SliceOp::Join { id: "b".into() })
            .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "a".into(),
                x: 11,
                y: 6,
            },
        )
        .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "b".into(),
                x: 2,
                y: 2,
            },
        )
        .unwrap();
        for _ in 0..500 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].phase == LifePhase::Alive
                && slice.gameplay.players["a"].invincible_until_ms <= slice.now_ms()
                && slice.gameplay.players["b"].phase == LifePhase::Alive
            {
                break;
            }
        }
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 1.0,
                move_y: 0.0,
                aim: 0.0,
            },
        )
        .unwrap();
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            },
        )
        .unwrap();
        assert_eq!(
            log.record(&mut slice, SliceOp::ShopToggle { id: "a".into() })
                .map_err(|code| code),
            Err("shop_not_still")
        );
        log.record(
            &mut slice,
            SliceOp::ShopDoor {
                id: "a".into(),
                shop_id: "shop_0".into(),
            },
        )
        .unwrap();
        assert!(!slice.gameplay.players["a"].inside);
        assert!(slice.gameplay.players["a"].channel_until_ms > slice.now_ms());
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 1.0,
                move_y: 0.0,
                aim: 0.0,
            },
        )
        .unwrap();
        assert_eq!(slice.gameplay.players["a"].channel_until_ms, 0);
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            },
        )
        .unwrap();
        log.record(
            &mut slice,
            SliceOp::ShopDoor {
                id: "a".into(),
                shop_id: "wrong".into(),
            },
        )
        .unwrap();
        for _ in 0..80 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].inside {
                break;
            }
        }
        assert!(slice.gameplay.players["a"].inside);
        assert_eq!(slice.gameplay.players["a"].x, 4.0);
        assert_eq!(slice.gameplay.players["a"].y, 4.0);
        log.record(&mut slice, SliceOp::Attack { id: "a".into() })
            .unwrap();
        assert!(slice.gameplay.bullets.is_empty());
        let packets = slice.publish();
        let outside = packets
            .iter()
            .find(|packet| packet.viewer_id == "b")
            .unwrap();
        assert!(!outside.json.contains("\"id\":\"a\""));
        log.record(&mut slice, SliceOp::ShopToggle { id: "a".into() })
            .unwrap();
        assert!(!slice.gameplay.players["a"].inside);
        assert_eq!(slice.gameplay.players["a"].x, 11.5);
        assert_eq!(slice.gameplay.players["a"].y, 6.5);
        log.save_snapshot(&slice).unwrap();
        let loaded = recover(&dir, "map_test").unwrap();
        assert_eq!(loaded.gameplay(), slice.gameplay());
    }

    #[test]
    fn pistol_purchase_uses_the_weapon_merchant_and_twelve_gold() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 11, 6);
        wait_until_vulnerable(&mut slice, "a");
        slice
            .apply(SliceOp::ShopDoor {
                id: "a".into(),
                shop_id: "shop_0".into(),
            })
            .unwrap();
        for _ in 0..80 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].inside {
                break;
            }
        }
        assert!(slice.gameplay.players["a"].inside);
        slice.gameplay.players.get_mut("a").unwrap().gold = 11;
        assert_eq!(
            slice.apply(SliceOp::ShopBuy {
                id: "a".into(),
                item: "buy_pistol".into(),
            }),
            Err("not_near_merchant")
        );
        let shop = &slice.gameplay.shops[0];
        let (merchant_x, merchant_y) = merchant_at(0, shop.w, shop.h);
        let player = &slice.gameplay.players["a"];
        let dx = merchant_x - player.x;
        let dy = merchant_y - player.y;
        let distance = dx.hypot(dy);
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: dx / distance,
                move_y: dy / distance,
                aim: 0.0,
            })
            .unwrap();
        for _ in 0..80 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.shop_view("a")["near"] == 0 {
                break;
            }
        }
        assert_eq!(slice.shop_view("a")["near"], 0);
        assert_eq!(
            slice.apply(SliceOp::ShopBuy {
                id: "a".into(),
                item: "buy_pistol".into()
            }),
            Err("not_enough_gold")
        );
        assert!(slice.gameplay.players["a"].secondary.is_empty());
        assert_eq!(slice.gameplay.players["a"].gold, 11);
        slice.gameplay.players.get_mut("a").unwrap().gold = 12;
        slice
            .apply(SliceOp::ShopBuy {
                id: "a".into(),
                item: "buy_pistol".into(),
            })
            .unwrap();
        assert_eq!(slice.gameplay.players["a"].secondary, "pistol");
        assert_eq!(slice.gameplay.players["a"].gold, 0);
        assert_eq!(slice.gameplay.players["a"].ammo_reserve, 60);
    }

    fn resources(slice: &Slice) -> u32 {
        slice
            .gameplay
            .cells
            .iter()
            .filter(|cell| cell.is_resource())
            .count() as u32
    }

    // Reach the brick at (5, 6) from the spawn tile (5, 3) before swinging.
    const REGEN_BRICK_APPROACH_TICKS: usize = 45;

    fn break_two_resources(slice: &mut Slice) {
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: -std::f32::consts::FRAC_PI_2,
            })
            .unwrap();
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        assert_eq!(
            slice
                .gameplay
                .cells
                .iter()
                .find(|cell| cell.kind == "crate")
                .unwrap()
                .hp,
            0
        );
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 1.0,
                aim: std::f32::consts::FRAC_PI_2,
            })
            .unwrap();
        for _ in 0..REGEN_BRICK_APPROACH_TICKS {
            slice.apply(SliceOp::Tick).unwrap();
        }
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        assert_eq!(
            slice
                .gameplay
                .cells
                .iter()
                .find(|cell| cell.kind == "brick")
                .unwrap()
                .hp,
            0
        );
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            })
            .unwrap();
    }

    #[test]
    fn empty_player_table_does_not_schedule_regen() {
        let mut slice = Slice::new("map_test");
        assert_eq!(slice.gameplay.economy.initial_resources, 3);
        for _ in 0..2000 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        assert_eq!(slice.gameplay.economy.last_regen_ms, 0);
        assert!(slice.gameplay.economy.pending.is_empty());
        assert_eq!(resources(&slice), 3);
    }

    #[test]
    fn kill_gold_suppresses_the_regen_budget() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 5, 3);
        activate(&mut slice, "b", 3, 2);
        break_two_resources(&mut slice);
        wait_until_vulnerable(&mut slice, "b");
        slice.gameplay.players.get_mut("a").unwrap().x = 4.5;
        slice.gameplay.players.get_mut("a").unwrap().y = 2.5;
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: std::f32::consts::PI,
            })
            .unwrap();
        for _ in 0..6 {
            slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
            if slice.gameplay.players["b"].hp <= 0 {
                break;
            }
            for _ in 0..20 {
                slice.apply(SliceOp::Tick).unwrap();
            }
        }
        assert!(slice.gameplay.players["b"].hp <= 0);
        assert_eq!(slice.gameplay.economy.kill_gold_paid, 4);
        let armed = slice.gameplay.economy.last_regen_ms;
        for _ in 0..1500 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.gameplay.economy.last_regen_ms != armed
                && slice.gameplay.economy.kill_gold_paid == 0
            {
                break;
            }
        }
        assert!(slice.gameplay.economy.pending.is_empty());
        assert_eq!(resources(&slice), 1);
        assert_eq!(slice.gameplay.economy.kill_gold_paid, 0);
    }

    #[test]
    fn warning_then_restore_replays_and_skips_occupied_world_cells() {
        let dir = scratch("regen");
        let mut slice = Slice::new("map_test");
        let mut log = SliceLog::open(&dir).unwrap();
        log.record(&mut slice, SliceOp::Join { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN })
            .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "a".into(),
                x: 5,
                y: 3,
            },
        )
        .unwrap();
        for _ in 0..200 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].phase == LifePhase::Alive {
                break;
            }
        }
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: -std::f32::consts::FRAC_PI_2,
            },
        )
        .unwrap();
        log.record(&mut slice, SliceOp::Attack { id: "a".into() })
            .unwrap();
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 1.0,
                aim: std::f32::consts::FRAC_PI_2,
            },
        )
        .unwrap();
        for _ in 0..REGEN_BRICK_APPROACH_TICKS {
            log.record(&mut slice, SliceOp::Tick).unwrap();
        }
        log.record(&mut slice, SliceOp::Attack { id: "a".into() })
            .unwrap();
        assert_eq!(resources(&slice), 1);
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: -1.0,
                move_y: -1.0,
                aim: 0.0,
            },
        )
        .unwrap();
        for _ in 0..40 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
        }
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: 0.0,
            },
        )
        .unwrap();
        let mut warned = false;
        for _ in 0..1800 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if !slice.gameplay.economy.pending.is_empty() {
                warned = true;
            }
            if warned && slice.gameplay.economy.pending.is_empty() && resources(&slice) == 2 {
                break;
            }
        }
        assert!(warned);
        assert!(slice.gameplay.economy.pending.is_empty());
        assert_eq!(resources(&slice), 2);
        let born = slice
            .gameplay
            .cells
            .iter()
            .find(|cell| cell.is_resource() && cell.kind != "iron")
            .unwrap();
        assert!(born.x > 0 && born.y > 0 && born.x < 15 && born.y < 15);
        assert!(!slice.shop_blocks(born.x, born.y));
        log.save_snapshot(&slice).unwrap();
        let loaded = recover(&dir, "map_test").unwrap();
        assert_eq!(loaded.gameplay(), slice.gameplay());

        let mut live = Slice::new("map_test");
        activate(&mut live, "a", 5, 3);
        activate(&mut live, "b", 2, 2);
        break_two_resources(&mut live);
        for _ in 0..1800 {
            live.apply(SliceOp::Tick).unwrap();
            if !live.gameplay.economy.pending.is_empty() {
                break;
            }
        }
        let bomb = live.gameplay.economy.pending.first().expect("warning");
        let (x, y) = (bomb.cells[0].x, bomb.cells[0].y);
        let end = bomb.ends_at_ms;
        let shop_player = live.gameplay.players.get_mut("b").unwrap();
        shop_player.inside = true;
        shop_player.shop_id = "shop_0".into();
        shop_player.x = x as f32 + 0.5;
        shop_player.y = y as f32 + 0.5;
        let mut shop_only = Slice::from_saved(
            live.gameplay.clone(),
            live.applied_ops(),
            live.next_event_seq(),
        );
        let field_player = live.gameplay.players.get_mut("a").unwrap();
        field_player.x = x as f32 + 0.5;
        field_player.y = y as f32 + 0.5;
        let (hp_before, gold_before) = (field_player.hp, field_player.gold);
        assert!(hp_before > 0);
        let kill_gold_before = live.gameplay.economy.kill_gold_paid;
        while live.now_ms() < end {
            live.apply(SliceOp::Tick).unwrap();
            shop_only.apply(SliceOp::Tick).unwrap();
        }
        assert!(live.gameplay.economy.pending.is_empty());
        assert!(live.placeable_ground(x, y));
        assert_eq!(live.gameplay.players["a"].phase, LifePhase::Alive);
        assert_eq!(live.gameplay.players["a"].hp, hp_before);
        assert_eq!(live.gameplay.players["a"].gold, gold_before);
        assert_eq!(live.gameplay.economy.kill_gold_paid, kill_gold_before);
        assert!(live.gameplay.players["b"].hp > 0);
        assert!(!shop_only.placeable_ground(x, y));
        assert_eq!(
            shop_only.gameplay.players["b"].hp,
            live.gameplay.players["b"].hp
        );
        live.gameplay.players.get_mut("b").unwrap().inside = false;
        live.gameplay.players.get_mut("b").unwrap().x = 3.5;
        live.gameplay.players.get_mut("b").unwrap().y = 4.5;
        live.gameplay.players.get_mut("b").unwrap().aim = 0.0;
        assert!(!live.sees("b", 12.5, 4.5));
        assert!(live.sees("b", 4.5, 4.5));
    }

    #[test]
    fn ammo_spend_puts_a_suppressed_budget_back_into_a_warning() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 5, 3);
        activate(&mut slice, "b", 3, 2);
        break_two_resources(&mut slice);
        wait_until_vulnerable(&mut slice, "b");
        slice.gameplay.players.get_mut("a").unwrap().x = 4.5;
        slice.gameplay.players.get_mut("a").unwrap().y = 2.5;
        slice
            .apply(SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim: std::f32::consts::PI,
            })
            .unwrap();
        for _ in 0..6 {
            slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
            if slice.gameplay.players["b"].hp <= 0 {
                break;
            }
            for _ in 0..20 {
                slice.apply(SliceOp::Tick).unwrap();
            }
        }
        assert_eq!(slice.gameplay.economy.kill_gold_paid, 4);
        slice.gameplay.players.get_mut("a").unwrap().x = 11.5;
        slice.gameplay.players.get_mut("a").unwrap().y = 6.5;
        slice
            .apply(SliceOp::ShopDoor {
                id: "a".into(),
                shop_id: "shop_0".into(),
            })
            .unwrap();
        for _ in 0..80 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].inside {
                break;
            }
        }
        assert!(slice.gameplay.players["a"].inside);
        let shop = &slice.gameplay.shops[0];
        let (merchant_x, merchant_y) = merchant_at(0, shop.w, shop.h);
        let fighter = slice.gameplay.players.get_mut("a").unwrap();
        fighter.x = merchant_x;
        fighter.y = merchant_y;
        slice
            .apply(SliceOp::Grant {
                id: "a".into(),
                weapon: "rifle".into(),
            })
            .unwrap();
        slice.gameplay.players.get_mut("a").unwrap().gold = 6;
        slice
            .apply(SliceOp::ShopBuy {
                id: "a".into(),
                item: "ammo_rifle".into(),
            })
            .unwrap();
        assert_eq!(slice.gameplay.economy.ammo_gold_spent, 6);
        let armed = slice.gameplay.economy.last_regen_ms;
        let mut restored = false;
        for _ in 0..1500 {
            slice.apply(SliceOp::Tick).unwrap();
            if !slice.gameplay.economy.pending.is_empty() || resources(&slice) > 1 {
                restored = true;
                break;
            }
            if slice.gameplay.economy.last_regen_ms != armed
                && slice.gameplay.economy.ammo_gold_spent == 0
                && slice.gameplay.economy.pending.is_empty()
                && resources(&slice) == 1
            {
                break;
            }
        }
        assert!(restored);
    }

    fn bring_up(slice: &mut Slice, id: &str, x: i32, y: i32) {
        slice.apply(SliceOp::Join { id: id.into() }).unwrap();
        slice
            .apply(SliceOp::Select {
                id: id.into(),
                x,
                y,
            })
            .unwrap();
        for _ in 0..250 {
            slice.apply(SliceOp::Tick).unwrap();
            if slice.gameplay.players[id].phase == LifePhase::Alive {
                break;
            }
        }
    }

    #[test]
    fn activity_professions_use_their_own_confirmed_loadouts() {
        let mut slice = Slice::new("map_test");
        bring_up(&mut slice, "a", 3, 3);
        for (profession, primary, secondary, hp) in [
            (
                Profession::Engineer,
                ("activity_engineer_laser", 40, 40),
                ("activity_engineer_builder", 0, 0),
                INITIAL_HP,
            ),
            (
                Profession::Medic,
                ("activity_medic_smg", 20, 20),
                ("activity_medic_heal_pistol", 20, 20),
                INITIAL_HP,
            ),
            (
                Profession::Heavy,
                ("activity_heavy_gatling", 80, u32::MAX / 2),
                ("", 0, 0),
                INITIAL_HP * 2,
            ),
            (
                Profession::Technician,
                ("activity_technician_grenade", 6, 6),
                ("", 0, 0),
                INITIAL_HP,
            ),
            (
                Profession::Engineer,
                ("activity_engineer_laser", 40, 40),
                ("activity_engineer_builder", 0, 0),
                INITIAL_HP,
            ),
        ] {
            slice.activity_apply_profession("a", profession);
            let fighter = &slice.gameplay.players["a"];
            assert_eq!(
                (
                    fighter.primary.as_str(),
                    fighter.primary_mag,
                    fighter.primary_reserve,
                ),
                primary
            );
            assert_eq!(
                (
                    fighter.secondary.as_str(),
                    fighter.secondary_mag,
                    fighter.secondary_reserve,
                ),
                secondary
            );
            assert_eq!(fighter.hp, hp);
        }
    }

    #[test]
    fn activity_service_refill_only_restores_missing_bound_primary_rounds() {
        let mut slice = Slice::new("map_test");
        bring_up(&mut slice, "a", 3, 3);
        slice.activity_apply_profession("a", Profession::Technician);
        assert!(slice.activity_spend_ammo("a", 4));
        assert_eq!(slice.gameplay.players["a"].primary_mag, 2);
        assert_eq!(slice.activity_primary_ammo_missing("a", 6, 6), 4);
        assert_eq!(slice.activity_refill_primary_ammo("a", 6, 6), 4);
        let fighter = &slice.gameplay.players["a"];
        assert_eq!(
            (
                fighter.primary_mag,
                fighter.primary_reserve,
                fighter.ammo_in_mag
            ),
            (6, 6, 6)
        );
    }

    #[test]
    fn an_empty_roster_does_not_grow_bots() {
        let mut slice = Slice::new("map_test");
        bring_up(&mut slice, "a", 2, 2);
        assert!(slice
            .gameplay
            .players
            .values()
            .all(|fighter| !fighter.is_bot));
    }

    #[test]
    fn roster_shrinks_by_humans_and_a_hard_leave_clears_the_bots() {
        let dir = scratch("bots");
        let mut log = SliceLog::open(&dir).unwrap();
        let mut slice = Slice::new("map_test");
        log.record(&mut slice, SliceOp::SetRoster { levels: vec![5, 5] })
            .unwrap();
        log.record(&mut slice, SliceOp::Join { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN })
            .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "a".into(),
                x: 2,
                y: 2,
            },
        )
        .unwrap();
        for _ in 0..250 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
            if slice.gameplay.players["a"].phase == LifePhase::Alive {
                break;
            }
        }
        let bots: Vec<_> = slice
            .gameplay
            .players
            .iter()
            .filter(|(_, fighter)| fighter.is_bot)
            .map(|(id, fighter)| {
                (
                    id.clone(),
                    fighter.level,
                    fighter.phase,
                    fighter.countdown_until_ms,
                    fighter.hp,
                    fighter.active_slot,
                )
            })
            .collect();
        assert_eq!(bots.len(), 1);
        assert_eq!(bots[0].0, "bot-00000001");
        assert_eq!(bots[0].1, 5);
        assert_eq!(bots[0].2, LifePhase::Alive);
        assert_eq!(bots[0].3, 0);
        assert_eq!(bots[0].4, 100);
        assert_eq!(bots[0].5, 3);
        let prefix = slice.applied_ops();
        log.record(&mut slice, SliceOp::HardLeave { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::Tick).unwrap();
        assert!(slice.gameplay.players.is_empty());
        assert_eq!(slice.gameplay.roster, vec![5, 5]);
        log.save_snapshot(&slice).unwrap();
        let loaded = recover(&dir, "map_test").unwrap();
        assert_eq!(loaded.gameplay(), slice.gameplay());
        let mid = replay_prefix(&dir, "map_test", prefix).unwrap();
        assert!(mid.gameplay().players.contains_key("bot-00000001"));
        assert!(mid.gameplay().players.contains_key("a"));
    }

    #[test]
    fn self_play_keeps_six_level_ten_bots_without_humans() {
        let dir = scratch("self-play");
        let mut log = SliceLog::open(&dir).unwrap();
        let mut slice = Slice::new("map_test");
        log.record(&mut slice, SliceOp::SetSelfPlay { on: true })
            .unwrap();
        for _ in 0..5 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
        }
        let bots: Vec<_> = slice
            .gameplay
            .players
            .values()
            .filter(|fighter| fighter.is_bot)
            .collect();
        assert_eq!(bots.len(), 6);
        assert!(bots
            .iter()
            .all(|fighter| fighter.level == 10 && fighter.phase == LifePhase::Alive));
        let prefix = slice.applied_ops();
        log.record(&mut slice, SliceOp::SetSelfPlay { on: false })
            .unwrap();
        log.record(&mut slice, SliceOp::Tick).unwrap();
        assert!(slice.gameplay.players.is_empty());
        log.save_snapshot(&slice).unwrap();
        let loaded = recover(&dir, "map_test").unwrap();
        assert_eq!(loaded.gameplay(), slice.gameplay());
        let mid = replay_prefix(&dir, "map_test", prefix).unwrap();
        assert_eq!(
            mid.gameplay()
                .players
                .values()
                .filter(|fighter| fighter.is_bot)
                .count(),
            6
        );
    }

    #[test]
    fn a_dead_bot_respawns_on_the_next_tick() {
        let mut slice = Slice::new("map_test");
        slice
            .apply(SliceOp::SetRoster { levels: vec![5, 5] })
            .unwrap();
        bring_up(&mut slice, "a", 2, 2);
        let bot = slice
            .gameplay
            .players
            .iter()
            .find(|(_, fighter)| fighter.is_bot)
            .map(|(id, fighter)| (id.clone(), fighter.x, fighter.y))
            .unwrap();
        {
            let body = slice.gameplay.players.get_mut(&bot.0).unwrap();
            body.hp = 1;
            body.invincible_until_ms = 0;
            body.phase = LifePhase::Alive;
        }
        {
            let human = slice.gameplay.players.get_mut("a").unwrap();
            human.x = bot.1 - 1.0;
            human.y = bot.2;
            human.hp = 100;
            human.phase = LifePhase::Alive;
            human.invincible_until_ms = 0;
            human.last_attack_ms = 0;
            human.aim = 0.0;
            human.skin = HAMMER_SKIN;
        }
        slice.apply(SliceOp::Attack { id: "a".into() }).unwrap();
        assert_eq!(slice.gameplay.players[&bot.0].hp, 0);
        assert_eq!(slice.gameplay.players[&bot.0].phase, LifePhase::Selecting);
        slice.apply(SliceOp::Tick).unwrap();
        let body = &slice.gameplay.players[&bot.0];
        assert_eq!(body.phase, LifePhase::Alive);
        assert_eq!(body.hp, 100);
        assert_eq!(body.countdown_until_ms, 0);
        assert_eq!(body.gold, 0);
        assert_eq!(body.active_slot, 3);
    }

    #[test]
    fn level_one_melee_uses_the_strike_curve() {
        let mut slice = Slice::new("map_test");
        slice
            .apply(SliceOp::SetRoster { levels: vec![1, 1] })
            .unwrap();
        bring_up(&mut slice, "a", 2, 2);
        let bot = slice
            .gameplay
            .players
            .iter()
            .find(|(_, fighter)| fighter.is_bot)
            .map(|(id, fighter)| (id.clone(), fighter.x, fighter.y))
            .unwrap();
        assert_eq!(bot_melee_base(&slice.gameplay.players[&bot.0]), Some(8));
        {
            let body = slice.gameplay.players.get_mut(&bot.0).unwrap();
            body.invincible_until_ms = 0;
            body.last_attack_ms = 0;
            body.aim = 0.0;
            body.phase = LifePhase::Alive;
            body.hp = 100;
        }
        {
            let human = slice.gameplay.players.get_mut("a").unwrap();
            human.x = bot.1 + 1.0;
            human.y = bot.2;
            human.hp = 100;
            human.phase = LifePhase::Alive;
            human.invincible_until_ms = 0;
        }
        slice.apply(SliceOp::Attack { id: bot.0 }).unwrap();
        assert_eq!(slice.gameplay.players["a"].hp, 92);
    }

    #[test]
    fn a_wall_hides_the_bot_from_the_far_side() {
        let mut slice = Slice::new("map_test");
        slice
            .apply(SliceOp::SetRoster { levels: vec![5, 5] })
            .unwrap();
        bring_up(&mut slice, "a", 2, 2);
        let bot = slice
            .gameplay
            .players
            .iter()
            .find(|(_, fighter)| fighter.is_bot)
            .map(|(id, _)| id.clone())
            .unwrap();
        {
            let body = slice.gameplay.players.get_mut(&bot).unwrap();
            body.x = 3.5;
            body.y = 2.5;
            body.phase = LifePhase::Alive;
            body.hp = 100;
        }
        {
            let human = slice.gameplay.players.get_mut("a").unwrap();
            human.x = 2.5;
            human.y = 2.5;
            human.aim = 0.0;
            human.phase = LifePhase::Alive;
            human.hp = 100;
        }
        let packets = slice.publish();
        let seen = packets
            .iter()
            .find(|packet| packet.viewer_id == "a")
            .unwrap();
        assert!(seen.actor_ids.iter().any(|id| id == &bot));
        {
            let body = slice.gameplay.players.get_mut(&bot).unwrap();
            body.x = 12.5;
            body.y = 2.5;
        }
        slice.gameplay.players.get_mut("a").unwrap().aim = 0.0;
        assert!(!slice.sees("a", 12.5, 2.5));
        let packets = slice.publish();
        let seen = packets
            .iter()
            .find(|packet| packet.viewer_id == "a")
            .unwrap();
        assert!(!seen.actor_ids.iter().any(|id| id == &bot));
    }

    #[test]
    fn a_sixteen_map_is_rejected_and_a_published_map_reloads() {
        let mut slice = Slice::new("map_test");
        let rejected = slice.apply(SliceOp::LoadMap {
            id: "small".into(),
            width: 16,
            height: 16,
            terrain: vec![0; 256],
        });
        assert_eq!(rejected, Err("size_not_allowed"));
        let colors = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../assets/config/colors.json");
        let png = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../assets/maps/map_20260731_121503.png");
        let tiles = crate::load_tile_file(&colors).unwrap();
        let grid = crate::decode_grid(&fs::read(&png).unwrap(), &tiles).unwrap();
        assert_eq!((grid.width, grid.height), (100, 100));
        let dir = scratch("real-map");
        let mut log = SliceLog::open(&dir).unwrap();
        let mut slice = Slice::new("map_20260731_121503");
        log.record(
            &mut slice,
            SliceOp::LoadMap {
                id: "map_20260731_121503".into(),
                width: 100,
                height: 100,
                terrain: terrain_codes(&grid),
            },
        )
        .unwrap();
        assert_eq!(slice.gameplay.shops.len(), 1);
        assert_eq!(slice.gameplay.shops[0].w, 22);
        assert!(slice.gameplay.economy.initial_resources > 0);
        let (target, spawn) = slice
            .gameplay
            .cells
            .iter()
            .filter(|cell| cell.is_resource())
            .find_map(|cell| {
                let spawn = [(1, 0), (-1, 0), (0, 1), (0, -1)]
                    .iter()
                    .map(|(dx, dy)| (cell.x + dx, cell.y + dy))
                    .find(|&(x, y)| slice.spawnable(x, y, "a"))?;
                Some(((cell.x, cell.y, cell.hp), spawn))
            })
            .expect("published map has a resource next to a legal spawn");
        let other = (1..99)
            .flat_map(|y| (1..99).map(move |x| (x, y)))
            .find(|&(x, y)| (x, y) != spawn && slice.spawnable(x, y, "b"))
            .unwrap();
        log.record(&mut slice, SliceOp::Join { id: "a".into() })
            .unwrap();
        log.record(&mut slice, SliceOp::ChooseSkin { id: "a".into(), skin: HAMMER_SKIN })
            .unwrap();
        log.record(&mut slice, SliceOp::Join { id: "b".into() })
            .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "a".into(),
                x: spawn.0,
                y: spawn.1,
            },
        )
        .unwrap();
        log.record(
            &mut slice,
            SliceOp::Select {
                id: "b".into(),
                x: other.0,
                y: other.1,
            },
        )
        .unwrap();
        for _ in 0..200 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
        }
        assert_eq!(slice.gameplay.players["a"].phase, LifePhase::Alive);
        assert_eq!(slice.gameplay.players["b"].phase, LifePhase::Alive);
        let aim = ((target.1 - spawn.1) as f32).atan2((target.0 - spawn.0) as f32);
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: 0.0,
                move_y: 0.0,
                aim,
            },
        )
        .unwrap();
        let before = target.2;
        for _ in 0..12 {
            log.record(&mut slice, SliceOp::Attack { id: "a".into() })
                .unwrap();
            for _ in 0..20 {
                log.record(&mut slice, SliceOp::Tick).unwrap();
            }
        }
        let after = slice
            .gameplay
            .cells
            .iter()
            .find(|cell| cell.x == target.0 && cell.y == target.1)
            .map(|cell| cell.hp)
            .unwrap();
        assert!(after < before);
        let shown = slice
            .visible_cells("a")
            .iter()
            .any(|cell| cell.x == target.0 && cell.y == target.1);
        if after > 0 {
            assert!(shown);
        } else {
            assert!(!shown);
        }
        for cell in slice.visible_cells("a") {
            let point_x = cell.x as f32 + 0.5;
            let point_y = cell.y as f32 + 0.5;
            if slice.sees("b", point_x, point_y) {
                let cells_b = slice.visible_cells("b");
                let match_b = cells_b
                    .iter()
                    .find(|item| item.x == cell.x && item.y == cell.y);
                assert_eq!(match_b.map(|item| item.hp), Some(cell.hp));
            } else {
                assert!(slice
                    .visible_cells("b")
                    .iter()
                    .all(|item| item.x != cell.x || item.y != cell.y));
            }
        }
        let start_x = slice.gameplay.players["a"].x;
        log.record(
            &mut slice,
            SliceOp::Input {
                id: "a".into(),
                move_x: -1.0,
                move_y: 0.0,
                aim: std::f32::consts::PI,
            },
        )
        .unwrap();
        for _ in 0..40 {
            log.record(&mut slice, SliceOp::Tick).unwrap();
        }
        assert!(slice.gameplay.players["a"].x > 0.2);
        assert!(slice.gameplay.players["a"].x <= start_x + 0.01);
        log.save_snapshot(&slice).unwrap();
        drop(log);
        let loaded = recover(&dir, "map_20260731_121503").unwrap();
        assert_eq!(loaded.gameplay().map_w, 100);
        assert_eq!(
            loaded.gameplay().players["a"].x,
            slice.gameplay.players["a"].x
        );
        assert_eq!(
            loaded
                .gameplay()
                .cells
                .iter()
                .find(|cell| cell.x == target.0 && cell.y == target.1)
                .unwrap()
                .hp,
            after
        );
        let compacted = compact_verified(&dir, "map_20260731_121503").unwrap();
        assert_eq!(compacted.gameplay().map_id, "map_20260731_121503");
        fs::remove_file(dir.join("slice.json")).unwrap();
        assert!(recover(&dir, "map_20260731_121503").is_err());
        assert!(dir.join("replay.prev.log").exists());
    }

    #[test]
    fn a_replaced_vision_is_marked_full() {
        let mut slice = Slice::new("map_test");
        activate(&mut slice, "a", 2, 2);
        let _ = slice.publish();
        let second = slice.publish();
        assert!(!second[0].full);
        slice.mark_view_stale("a");
        let third = slice.publish();
        assert!(third[0].full);
    }
}

#[cfg(test)]
mod skin_choice_tests {
    use super::{command_from_message, SliceOp};
    use serde_json::json;

    #[test]
    fn choose_skin_accepts_the_six_client_skins_only() {
        for skin in 0..=5 {
            let op = command_from_message("p1", &json!({"type": "chooseSkin", "skin": skin})).unwrap();
            assert!(matches!(op, SliceOp::ChooseSkin { ref id, skin: chosen } if id == "p1" && chosen as i64 == skin));
        }
        assert!(command_from_message("p1", &json!({"type": "chooseSkin", "skin": 6})).is_err());
        assert!(command_from_message("p1", &json!({"type": "chooseSkin", "skin": -1})).is_err());
        assert!(command_from_message("p1", &json!({"type": "chooseSkin"})).is_err());
    }
}

#[cfg(test)]
mod fire_tolerance_tests {
    use super::{command_from_message, SliceOp};
    use serde_json::json;

    #[test]
    fn client_muzzle_offset_is_used_as_sent() {
        // Client-trust model: no reach limit or clamping on the reported muzzle.
        let op = command_from_message("p1", &json!({"type": "clientAttack", "aim": 0.0, "damage": 0, "sight": [3.0, 1.4, 4.0, 0.1]})).unwrap();
        let SliceOp::ClientAttack { sight: Some(sight), .. } = op else { panic!("expected a client attack with a sight") };
        assert_eq!(sight, [3.0, 1.4, 4.0, 0.1]);
        assert!(command_from_message("p1", &json!({"type": "clientAttack", "aim": 0.0, "damage": 0, "sight": [f64::NAN, 1.4, 0.0, 0.1]})).is_err());
    }
}

/// When a client-timed shot may fire: `None` if it is early beyond the jitter
/// tolerance, otherwise the time to record as fired. A slightly late shot is
/// recorded on the cadence (last + interval) so the next on-time shot is not
/// judged early; an early-but-tolerated one is recorded at arrival.
fn fire_cadence(last_ms: u64, now_ms: u64, interval: u64) -> Option<u64> {
    let elapsed = now_ms.saturating_sub(last_ms);
    let tolerance = (interval / 4).min(FIRE_JITTER_TOLERANCE_MS);
    if elapsed + tolerance < interval {
        return None;
    }
    Some(if elapsed < interval * 2 && last_ms > 0 {
        last_ms.saturating_add(interval).min(now_ms)
    } else {
        now_ms
    })
}

#[cfg(test)]
mod fire_cadence_tests {
    use super::fire_cadence;

    #[test]
    fn jittered_smg_shots_are_all_accepted_at_the_real_rate() {
        // 100 ms SMG, client sends exactly every 100 ms, arrivals jitter +-20 ms.
        let jitter = [0i64, -18, 15, -20, 9, -12, 20, -7, 3, -19];
        let mut last = 0u64;
        let mut accepted = 0;
        for (shot, offset) in jitter.iter().enumerate() {
            let now = (1_000 + shot as i64 * 100 + offset) as u64;
            if let Some(fired) = fire_cadence(last, now, 100) {
                last = fired;
                accepted += 1;
            }
        }
        assert_eq!(accepted, jitter.len(), "every on-time shot should fire despite jitter");
    }

    #[test]
    fn spamming_faster_than_the_weapon_is_still_limited() {
        // Sending every 50 ms with a 100 ms weapon fires at most every other shot.
        let mut last = 0u64;
        let mut accepted = 0;
        for shot in 0..20u64 {
            if let Some(fired) = fire_cadence(last, 1_000 + shot * 50, 100) {
                last = fired;
                accepted += 1;
            }
        }
        assert!(accepted <= 11, "rate limit must hold, accepted {accepted}");
        assert_eq!(fire_cadence(1_000, 1_900, 2_500), None, "a sniper cannot fire 0.9 s after the last shot");
    }
}

/// Debug trace of every client shot the server receives (PIXELGAME_FIRE_TRACE=1).
fn fire_trace(id: &str, what: &str) {
    static ENABLED: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    if *ENABLED.get_or_init(|| std::env::var("PIXELGAME_FIRE_TRACE").is_ok_and(|v| v == "1")) {
        eprintln!("FIRE_TRACE {id} {what}");
    }
}
