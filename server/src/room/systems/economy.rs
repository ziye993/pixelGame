use std::collections::HashMap;

use uuid::Uuid;

use crate::models::ColorDef;
use crate::protocol::{DropSnapshot, ServerMessage};
use crate::room::PlayerState;
use crate::settings::GameplaySettings;

pub struct DropEntity {
    pub id: String,
    pub drop_type: String,
    pub amount: u32,
    pub x: f32,
    pub y: f32,
    /// 击毁格坐标（拾取用格心距离，避免随机偏移导致够不着）
    pub tile_x: u32,
    pub tile_y: u32,
    pub color_key: String,
    /// 生成时的服务端时间；拾取宽限内不可捡，便于看见掉落物
    pub spawned_at_ms: u64,
}

pub fn spawn_drop(
    drops: &mut HashMap<String, DropEntity>,
    drop_type: String,
    amount: u32,
    tile_x: u32,
    tile_y: u32,
    color_key: String,
    settings: &GameplaySettings,
    now_ms: u64,
) -> ServerMessage {
    let id = Uuid::new_v4().to_string();
    let spread = settings.pickup.drop_offset_spread;
    let offset_x = (rand_simple() - 0.5) * spread;
    let offset_y = (rand_simple() - 0.5) * spread;
    let x = tile_x as f32 + 0.5 + offset_x;
    let y = tile_y as f32 + 0.5 + offset_y;
    drops.insert(
        id.clone(),
        DropEntity {
            id: id.clone(),
            drop_type: drop_type.clone(),
            amount,
            x,
            y,
            tile_x,
            tile_y,
            color_key: color_key.clone(),
            spawned_at_ms: now_ms,
        },
    );
    tracing::info!(
        "drop spawned id={id} type={drop_type} amount={amount} tile=({tile_x},{tile_y}) pos=({x:.2},{y:.2})"
    );
    ServerMessage::DropSpawned {
        drop: DropSnapshot {
            id,
            drop_type,
            amount,
            x,
            y,
            color_key,
        },
    }
}

/// 增加金币（同时累计本命获得量，供击败掉落）
pub fn add_gold(player: &mut PlayerState, amount: u32) {
    if amount == 0 {
        return;
    }
    player.gold = player.gold.saturating_add(amount);
    player.gold_earned_this_life = player.gold_earned_this_life.saturating_add(amount);
}

/// 增加食物（同时累计本命获得量，供击败掉落）
pub fn add_food(player: &mut PlayerState, amount: u32) {
    if amount == 0 {
        return;
    }
    player.food = player.food.saturating_add(amount);
    player.food_earned_this_life = player.food_earned_this_life.saturating_add(amount);
}

/// 预留：将物资直接发给指定玩家（现行击毁掉落不用此路径；见 docs/REQUIREMENTS.txt）
#[allow(dead_code)]
pub fn grant_loot_to_player(player: &mut PlayerState, drop_type: &str, amount: u32) {
    match drop_type {
        "gold" => add_gold(player, amount),
        "food" => add_food(player, amount),
        _ => {}
    }
}

pub fn check_pickups(
    players: &mut HashMap<String, PlayerState>,
    drops: &mut HashMap<String, DropEntity>,
    settings: &GameplaySettings,
    now_ms: u64,
) -> Vec<ServerMessage> {
    let mut messages = Vec::new();
    let mut removed = Vec::new();
    let radius = settings.pickup.radius;
    let grace = settings.pickup.pickup_grace_ms;

    if drops.is_empty() {
        return messages;
    }

    let drop_ids: Vec<String> = drops.keys().cloned().collect();
    for drop_id in drop_ids {
        let Some(drop) = drops.get(&drop_id) else {
            continue;
        };
        let age = now_ms.saturating_sub(drop.spawned_at_ms);
        if age < grace {
            continue;
        }

        let drop_x = drop.x;
        let drop_y = drop.y;
        let tile_cx = drop.tile_x as f32 + 0.5;
        let tile_cy = drop.tile_y as f32 + 0.5;
        let drop_type = drop.drop_type.clone();
        let amount = drop.amount;

        let mut picked_by: Option<String> = None;
        for player in players.values_mut() {
            if player.hp <= 0 {
                continue;
            }
            if crate::room::systems::shop::in_shop(player) {
                continue;
            }
            // 到掉落实体或到击毁格中心，任一进入半径即可（走近即可拾取）
            let dist_drop = ((player.x - drop_x).powi(2) + (player.y - drop_y).powi(2)).sqrt();
            let dist_tile = ((player.x - tile_cx).powi(2) + (player.y - tile_cy).powi(2)).sqrt();
            if dist_drop <= radius || dist_tile <= radius {
                match drop_type.as_str() {
                    "gold" => add_gold(player, amount),
                    "food" => add_food(player, amount),
                    other => {
                        tracing::warn!("drop pickup unknown type={other} id={drop_id}");
                    }
                }
                tracing::info!(
                    "drop picked id={drop_id} type={drop_type} amount={amount} by={} gold={} food={} dist_drop={dist_drop:.2} dist_tile={dist_tile:.2}",
                    player.id,
                    player.gold,
                    player.food
                );
                picked_by = Some(player.id.clone());
                break;
            }
        }

        if picked_by.is_some() {
            removed.push(drop_id.clone());
            messages.push(ServerMessage::DropRemoved {
                drop_id: drop_id.clone(),
            });
        }
    }

    for id in removed {
        drops.remove(&id);
    }

    messages
}

fn rand_simple() -> f32 {
    use std::cell::Cell;
    thread_local! {
        static SEED: Cell<u64> = const { Cell::new(12345) };
    }
    SEED.with(|s| {
        let mut v = s.get();
        v = v.wrapping_mul(1103515245).wrapping_add(12345);
        s.set(v);
        (v >> 16) as f32 / 65535.0
    })
}

pub fn drop_snapshot(d: &DropEntity) -> DropSnapshot {
    DropSnapshot {
        id: d.id.clone(),
        drop_type: d.drop_type.clone(),
        amount: d.amount,
        x: d.x,
        y: d.y,
        color_key: d.color_key.clone(),
    }
}

pub fn ground_color_index(colors: &[ColorDef], ground_tile_name: &str) -> usize {
    colors
        .iter()
        .position(|c| c.name == ground_tile_name)
        .unwrap_or(0)
}

#[cfg(test)]
mod pickup_tests {
    use super::*;
    use crate::room::{InputFrame, LifePhase, PlayerState};
    use crate::room::systems::shop::ShopPresence;
    use crate::settings::{GameplaySettings, ServerConfigFile};
    use crate::models::ShopCatalog;

    fn settings() -> GameplaySettings {
        GameplaySettings::from_server_file(
            &ServerConfigFile::default(),
            vec![],
            ShopCatalog::default(),
            crate::settings::KillStreakSettings::default(),
        )
    }

    fn dummy_player(id: &str, x: f32, y: f32) -> PlayerState {
        PlayerState {
            id: id.into(),
            x,
            y,
            hp: 100,
            max_hp: 100,
            gold: 0,
            gold_earned_this_life: 0,
            food: 0,
            food_earned_this_life: 0,
            weapon_id: "knife".into(),
            last_attack_ms: 0,
            input: InputFrame::default(),
            phase: LifePhase::Alive,
            invincible_until_ms: 0,
            shop: ShopPresence::None,
            return_x: x,
            return_y: y,
            still_since_ms: None,
            still_ready_sent: false,
            ammo_in_mag: 0,
            ammo_reserve: 0,
            reloading_until_ms: 0,
            speed_buff_until_ms: 0,
            accessories: vec![],
            active_slot: 3,
            slot_primary: Default::default(),
            slot_secondary: Default::default(),
            slot_melee: crate::room::systems::loadout::SlotLoadout {
                weapon_id: "knife".into(),
                ammo_in_mag: 0,
                ammo_reserve: 0,
            },
            kill_streak: 0,
            kill_buff_stacks: 0,
            kill_buff_until_ms: 0,
            kill_buff_last_heal_ms: 0,
            berserk: false,
        }
    }

    #[test]
    fn pickup_after_grace_grants_gold() {
        let settings = settings();
        let mut players = HashMap::new();
        players.insert("p1".into(), dummy_player("p1", 10.5, 10.5));
        let mut drops = HashMap::new();
        drops.insert(
            "d1".into(),
            DropEntity {
                id: "d1".into(),
                drop_type: "gold".into(),
                amount: 2,
                x: 10.5,
                y: 10.5,
                tile_x: 10,
                tile_y: 10,
                color_key: "#8D6E63".into(),
                spawned_at_ms: 1000,
            },
        );
        let grace = settings.pickup.pickup_grace_ms;
        let msgs = check_pickups(&mut players, &mut drops, &settings, 1000 + grace - 1);
        assert!(msgs.is_empty());
        assert_eq!(players["p1"].gold, 0);
        assert_eq!(drops.len(), 1);

        let msgs = check_pickups(&mut players, &mut drops, &settings, 1000 + grace);
        assert_eq!(msgs.len(), 1);
        assert_eq!(players["p1"].gold, 2);
        assert!(drops.is_empty());
    }

    #[test]
    fn pickup_by_tile_center_when_offset_away() {
        let settings = settings();
        let mut players = HashMap::new();
        // 站在击毁格旁（格心距离约 1.0 < radius 1.5）
        players.insert("p1".into(), dummy_player("p1", 9.5, 10.5));
        let mut drops = HashMap::new();
        drops.insert(
            "d1".into(),
            DropEntity {
                id: "d1".into(),
                drop_type: "gold".into(),
                amount: 1,
                // 实体被偏移到更远，但格心仍可拾取
                x: 11.2,
                y: 10.5,
                tile_x: 10,
                tile_y: 10,
                color_key: "#808080".into(),
                spawned_at_ms: 0,
            },
        );
        let msgs = check_pickups(&mut players, &mut drops, &settings, 10_000);
        assert_eq!(msgs.len(), 1);
        assert_eq!(players["p1"].gold, 1);
    }
}
