use std::collections::HashMap;

use crate::protocol::PlayerSnapshot;
use crate::room::map_grid::RoomMapGrid;
use crate::room::systems::regen::shop_footprint_blocks;
use crate::room::systems::shop::{
    can_occupy_shop, collides_same_space, enrich_snapshot, in_shop, is_channeling, ShopInstance,
    ShopPresence,
};
use crate::room::PlayerState;
use crate::settings::GameplaySettings;

pub fn apply_movement(
    players: &mut HashMap<String, PlayerState>,
    grid: &RoomMapGrid,
    map_width: u32,
    map_height: u32,
    shops: &[ShopInstance],
    dt: f32,
    settings: &GameplaySettings,
    now_ms: u64,
) {
    let base_speed = settings.movement.speed;
    let corner_margin = settings.movement.corner_margin;
    let collision_radius = settings.movement.collision_radius;
    let speed_mult_cfg = settings.consumables.food.speed_mult;

    let ids: Vec<String> = players.keys().cloned().collect();
    for id in ids {
        let Some(player) = players.get(&id) else {
            continue;
        };
        if player.hp <= 0 {
            continue;
        }
        // 引导中冻结位移
        if is_channeling(player) {
            continue;
        }

        let move_x = player.input.move_x.clamp(-1.0, 1.0);
        let move_y = player.input.move_y.clamp(-1.0, 1.0);
        if move_x == 0.0 && move_y == 0.0 {
            continue;
        }

        let mut speed = base_speed;
        if player.speed_buff_until_ms > now_ms {
            speed *= speed_mult_cfg.max(1.0);
        }
        speed *= crate::room::systems::loadout::kill_speed_multiplier(player, settings);
        speed += crate::room::systems::loadout::berserk_speed_flat(player, settings);

        let len = (move_x * move_x + move_y * move_y).sqrt();
        let (nx, ny) = if len > 0.0 {
            (move_x / len, move_y / len)
        } else {
            (0.0, 0.0)
        };
        let dx = nx * speed * dt;
        let dy = ny * speed * dt;

        let shop_presence = player.shop.clone();
        let (bounds_w, bounds_h, use_shop) = match &shop_presence {
            ShopPresence::Inside { shop_id, .. } => {
                if let Some(s) = shops.iter().find(|s| s.id == *shop_id) {
                    (s.width, s.height, true)
                } else {
                    (map_width, map_height, false)
                }
            }
            _ => (map_width, map_height, false),
        };

        let mut new_x = player.x;
        let mut new_y = player.y;

        let try_x = player.x + dx;
        let ok_x = if use_shop {
            can_occupy_shop(try_x, player.y, bounds_w, bounds_h, corner_margin)
                && !collides_same_space(
                    try_x,
                    player.y,
                    &id,
                    &shop_presence,
                    players,
                    collision_radius,
                )
        } else {
            can_occupy(
                try_x,
                player.y,
                grid,
                map_width,
                map_height,
                corner_margin,
                shops,
            ) && !collides_same_space(
                try_x,
                player.y,
                &id,
                &shop_presence,
                players,
                collision_radius,
            )
        };
        if ok_x {
            new_x = try_x;
        }

        let try_y = new_y + dy;
        let ok_y = if use_shop {
            can_occupy_shop(new_x, try_y, bounds_w, bounds_h, corner_margin)
                && !collides_same_space(
                    new_x,
                    try_y,
                    &id,
                    &shop_presence,
                    players,
                    collision_radius,
                )
        } else {
            can_occupy(
                new_x,
                try_y,
                grid,
                map_width,
                map_height,
                corner_margin,
                shops,
            ) && !collides_same_space(
                new_x,
                try_y,
                &id,
                &shop_presence,
                players,
                collision_radius,
            )
        };
        if ok_y {
            new_y = try_y;
        }

        if let Some(p) = players.get_mut(&id) {
            p.x = new_x;
            p.y = new_y;
        }
    }
}

fn can_occupy(
    tile_x: f32,
    tile_y: f32,
    grid: &RoomMapGrid,
    map_width: u32,
    map_height: u32,
    corner_margin: f32,
    shops: &[ShopInstance],
) -> bool {
    let points = [
        (tile_x - corner_margin, tile_y - corner_margin),
        (tile_x + corner_margin, tile_y - corner_margin),
        (tile_x - corner_margin, tile_y + corner_margin),
        (tile_x + corner_margin, tile_y + corner_margin),
    ];
    for (x, y) in points {
        let tx = x.floor() as i32;
        let ty = y.floor() as i32;
        if tx < 0 || ty < 0 || tx >= map_width as i32 || ty >= map_height as i32 {
            return false;
        }
        let ux = tx as u32;
        let uy = ty as u32;
        if grid.blocks_movement(ux, uy) || shop_footprint_blocks(ux, uy, shops) {
            return false;
        }
    }
    true
}

pub fn player_snapshot(p: &PlayerState) -> PlayerSnapshot {
    enrich_snapshot(p)
}

#[allow(dead_code)]
pub fn player_in_shop(p: &PlayerState) -> bool {
    in_shop(p)
}
