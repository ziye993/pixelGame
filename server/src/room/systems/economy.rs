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
    /// 生成时的服务端时间；拾取宽限内不可捡，便于看见掉落物
    pub spawned_at_ms: u64,
}

pub fn spawn_drop(
    drops: &mut HashMap<String, DropEntity>,
    drop_type: String,
    amount: u32,
    tile_x: u32,
    tile_y: u32,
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
            spawned_at_ms: now_ms,
        },
    );
    ServerMessage::DropSpawned {
        drop: DropSnapshot {
            id,
            drop_type,
            amount,
            x,
            y,
        },
    }
}

/// 预留：将物资直接发给指定玩家（现行击毁掉落不用此路径；见 docs/REQUIREMENTS.txt）
#[allow(dead_code)]
pub fn grant_loot_to_player(player: &mut PlayerState, drop_type: &str, amount: u32) {
    match drop_type {
        "gold" => player.gold = player.gold.saturating_add(amount),
        "food" => player.food = player.food.saturating_add(amount),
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

    for (drop_id, drop) in drops.iter() {
        if now_ms.saturating_sub(drop.spawned_at_ms) < grace {
            continue;
        }
        for player in players.values_mut() {
            if player.hp <= 0 {
                continue;
            }
            if crate::room::systems::shop::in_shop(player) {
                continue;
            }
            let dist = ((player.x - drop.x).powi(2) + (player.y - drop.y).powi(2)).sqrt();
            if dist < radius {
                match drop.drop_type.as_str() {
                    "gold" => player.gold += drop.amount,
                    "food" => player.food += drop.amount,
                    _ => {}
                }
                removed.push(drop_id.clone());
                messages.push(ServerMessage::DropRemoved {
                    drop_id: drop_id.clone(),
                });
                break;
            }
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
    }
}

pub fn ground_color_index(colors: &[ColorDef], ground_tile_name: &str) -> usize {
    colors
        .iter()
        .position(|c| c.name == ground_tile_name)
        .unwrap_or(0)
}
