//! 口袋商店：地图坐落、静置/门禁引导进出、分区购买。

use std::collections::HashMap;

use rand::Rng;

use crate::models::{ShopCatalog, ShopItem, ShopZone};
use crate::protocol::{PlayerSnapshot, ServerMessage, ShopDoorSnapshot, ShopInstanceSnapshot};
use crate::room::map_grid::RoomMapGrid;
use crate::room::{LifePhase, PlayerState};
use crate::settings::{GameplaySettings, ShopGameplaySettings, WeaponDef};

#[derive(Debug, Clone)]
pub struct ShopDoor {
    pub x: u32,
    pub y: u32,
    /// 0上 1右 2下 3左
    pub side: u8,
}

#[derive(Debug, Clone)]
pub struct ShopInstance {
    pub id: String,
    pub width: u32,
    pub height: u32,
    pub max_occupants: u32,
    pub world_x: u32,
    pub world_y: u32,
    pub doors: Vec<ShopDoor>,
}

#[derive(Debug, Clone)]
pub enum ShopPresence {
    None,
    Channeling {
        shop_id: String,
        ends_at_ms: u64,
    },
    Inside {
        shop_id: String,
        /// 进店时刻（服务端毫秒），用于 maxStaySec 超时踢出
        entered_at_ms: u64,
    },
}

impl Default for ShopPresence {
    fn default() -> Self {
        Self::None
    }
}

pub fn shop_count_for_map(map_side: u32, cfg: &ShopGameplaySettings) -> u32 {
    let mut best = 1u32;
    let mut best_side = 0u32;
    for entry in &cfg.count_by_side {
        if entry.side <= map_side && entry.side >= best_side {
            best_side = entry.side;
            best = entry.count.max(1);
        }
    }
    best
}

fn shop_side_len(map_w: u32, map_h: u32, count: usize, cfg: &ShopGameplaySettings) -> u32 {
    let total = (map_w as f64) * (map_h as f64) * (cfg.area_ratio as f64).clamp(0.001, 0.5);
    let each = (total / count.max(1) as f64).max(1.0);
    let shop_side = each.sqrt().floor() as u32;
    shop_side.clamp(cfg.min_side.max(3), cfg.max_side.max(3))
}

fn rects_overlap(ax: u32, ay: u32, aw: u32, ah: u32, bx: u32, by: u32, bw: u32, bh: u32) -> bool {
    ax < bx + bw && ax + aw > bx && ay < by + bh && ay + ah > by
}

/// 门外邻格（从店外接近的方向）
fn door_approach(x: u32, y: u32, side: u8) -> Option<(i32, i32)> {
    let (dx, dy) = match side {
        0 => (0, -1), // 上：从上方接近
        1 => (1, 0),  // 右
        2 => (0, 1),  // 下
        3 => (-1, 0), // 左
        _ => return None,
    };
    Some((x as i32 + dx, y as i32 + dy))
}

/// 门格本身与店外接近格均不能是不可摧毁遮挡；可摧毁物不算遮挡
fn door_slot_ok(grid: &RoomMapGrid, x: u32, y: u32, side: u8) -> bool {
    if grid.is_hard_blocked(x, y) {
        return false;
    }
    let Some((ax, ay)) = door_approach(x, y, side) else {
        return false;
    };
    if ax < 0 || ay < 0 {
        return false;
    }
    !grid.is_hard_blocked(ax as u32, ay as u32)
}

fn side_candidates(world_x: u32, world_y: u32, w: u32, h: u32, side: u8) -> Vec<(u32, u32)> {
    let mut cells = Vec::new();
    match side {
        0 => {
            // 上边：从中心向两侧展开
            let y = world_y;
            let mid = world_x + w / 2;
            cells.push((mid, y));
            for d in 1..w {
                if mid + d < world_x + w {
                    cells.push((mid + d, y));
                }
                if mid >= world_x + d {
                    cells.push((mid - d, y));
                }
            }
        }
        1 => {
            let x = world_x + w.saturating_sub(1);
            let mid = world_y + h / 2;
            cells.push((x, mid));
            for d in 1..h {
                if mid + d < world_y + h {
                    cells.push((x, mid + d));
                }
                if mid >= world_y + d {
                    cells.push((x, mid - d));
                }
            }
        }
        2 => {
            let y = world_y + h.saturating_sub(1);
            let mid = world_x + w / 2;
            cells.push((mid, y));
            for d in 1..w {
                if mid + d < world_x + w {
                    cells.push((mid + d, y));
                }
                if mid >= world_x + d {
                    cells.push((mid - d, y));
                }
            }
        }
        3 => {
            let x = world_x;
            let mid = world_y + h / 2;
            cells.push((x, mid));
            for d in 1..h {
                if mid + d < world_y + h {
                    cells.push((x, mid + d));
                }
                if mid >= world_y + d {
                    cells.push((x, mid - d));
                }
            }
        }
        _ => {}
    }
    cells
}

/// 四边优先中心；被不可摧毁遮挡则取该边距中心最近合法格；兜底保证 4 门
fn make_doors(grid: &RoomMapGrid, world_x: u32, world_y: u32, w: u32, h: u32) -> Vec<ShopDoor> {
    let mut doors = Vec::with_capacity(4);
    let mut used = std::collections::HashSet::new();

    for side in 0u8..4 {
        let candidates = side_candidates(world_x, world_y, w, h, side);
        let mut placed = false;
        for (x, y) in &candidates {
            let key = (*x, *y);
            if used.contains(&key) {
                continue;
            }
            if door_slot_ok(grid, *x, *y, side) {
                used.insert(key);
                doors.push(ShopDoor {
                    x: *x,
                    y: *y,
                    side,
                });
                placed = true;
                break;
            }
        }
        if !placed {
            // 该边无合法接近：仍放中心（保证四门），交互可能受限但协议完整
            if let Some(&(x, y)) = candidates.first() {
                if used.insert((x, y)) {
                    doors.push(ShopDoor { x, y, side });
                } else {
                    // 中心已被占用则取该边第一个未用格
                    for (x, y) in candidates {
                        if used.insert((x, y)) {
                            doors.push(ShopDoor { x, y, side });
                            break;
                        }
                    }
                }
            }
        }
    }

    // 仍不足 4：沿四边扫任意未占用格补齐
    if doors.len() < 4 {
        for side in 0u8..4 {
            if doors.iter().any(|d| d.side == side) {
                continue;
            }
            for (x, y) in side_candidates(world_x, world_y, w, h, side) {
                if used.insert((x, y)) {
                    doors.push(ShopDoor { x, y, side });
                    break;
                }
            }
        }
    }

    doors
}

/// 在地图上随机坐落商店，清占地格为地面，登记四门。
pub fn generate_shops(
    map_w: u32,
    map_h: u32,
    cfg: &ShopGameplaySettings,
    grid: &mut RoomMapGrid,
) -> Vec<ShopInstance> {
    let side = map_w.min(map_h);
    let count = shop_count_for_map(side, cfg) as usize;
    if count == 0 || map_w < 6 || map_h < 6 {
        return vec![];
    }
    let shop_side = shop_side_len(map_w, map_h, count, cfg);
    let area = shop_side * shop_side;
    let max_occ = ((area as f32) * cfg.occupancy_ratio).floor().max(1.0) as u32;

    // 避开最外一圈边界墙
    let min_x = 1u32;
    let min_y = 1u32;
    let max_x = map_w.saturating_sub(shop_side + 1);
    let max_y = map_h.saturating_sub(shop_side + 1);
    if max_x < min_x || max_y < min_y {
        return vec![];
    }

    let mut rng = rand::rng();
    let mut placed: Vec<(u32, u32)> = Vec::new();
    let mut shops = Vec::new();

    for i in 0..count {
        let mut chosen: Option<(u32, u32)> = None;
        for _ in 0..200 {
            let wx = rng.random_range(min_x..=max_x);
            let wy = rng.random_range(min_y..=max_y);
            let overlaps = placed.iter().any(|&(px, py)| {
                rects_overlap(wx, wy, shop_side, shop_side, px, py, shop_side, shop_side)
            });
            if !overlaps {
                chosen = Some((wx, wy));
                break;
            }
        }
        let Some((wx, wy)) = chosen else {
            tracing::warn!("Shop placement failed for index {}", i);
            continue;
        };
        placed.push((wx, wy));

        for dy in 0..shop_side {
            for dx in 0..shop_side {
                grid.clear_to_ground(wx + dx, wy + dy);
            }
        }

        let doors = make_doors(grid, wx, wy, shop_side, shop_side);
        shops.push(ShopInstance {
            id: format!("shop_{}", i),
            width: shop_side,
            height: shop_side,
            max_occupants: max_occ,
            world_x: wx,
            world_y: wy,
            doors,
        });
    }
    shops
}

pub fn to_snapshots(shops: &[ShopInstance]) -> Vec<ShopInstanceSnapshot> {
    shops
        .iter()
        .map(|s| ShopInstanceSnapshot {
            id: s.id.clone(),
            width: s.width,
            height: s.height,
            max_occupants: s.max_occupants,
            world_x: s.world_x,
            world_y: s.world_y,
            doors: s
                .doors
                .iter()
                .map(|d| ShopDoorSnapshot {
                    x: d.x,
                    y: d.y,
                    side: d.side,
                })
                .collect(),
        })
        .collect()
}

/// 对角线四区：0上 1左 2右 3下
pub fn region_at(x: f32, y: f32, w: u32, h: u32) -> u8 {
    let w = w.max(1) as f32;
    let h = h.max(1) as f32;
    let cx = w * 0.5;
    let cy = h * 0.5;
    let px = x.clamp(0.0, w - 0.001);
    let py = y.clamp(0.0, h - 0.001);

    let in_tri = |ax: f32, ay: f32, bx: f32, by: f32, cx_: f32, cy_: f32| -> bool {
        let sign = |p1x: f32, p1y: f32, p2x: f32, p2y: f32, p3x: f32, p3y: f32| {
            (p1x - p3x) * (p2y - p3y) - (p2x - p3x) * (p1y - p3y)
        };
        let b1 = sign(px, py, ax, ay, bx, by) < 0.0;
        let b2 = sign(px, py, bx, by, cx_, cy_) < 0.0;
        let b3 = sign(px, py, cx_, cy_, ax, ay) < 0.0;
        (b1 == b2) && (b2 == b3)
    };

    if in_tri(0.0, 0.0, w, 0.0, cx, cy) {
        return 0;
    }
    if in_tri(0.0, 0.0, 0.0, h, cx, cy) {
        return 1;
    }
    if in_tri(w, 0.0, w, h, cx, cy) {
        return 2;
    }
    3
}

pub fn occupants(players: &HashMap<String, PlayerState>, shop_id: &str) -> u32 {
    players
        .values()
        .filter(|p| {
            p.hp > 0
                && matches!(
                    &p.shop,
                    ShopPresence::Inside { shop_id: sid, .. } if sid == shop_id
                )
        })
        .count() as u32
}

pub fn pick_available_shop<'a>(
    shops: &'a [ShopInstance],
    players: &HashMap<String, PlayerState>,
) -> Option<&'a ShopInstance> {
    let open: Vec<_> = shops
        .iter()
        .filter(|s| occupants(players, &s.id) < s.max_occupants)
        .collect();
    if open.is_empty() {
        return None;
    }
    let mut rng = rand::rng();
    let idx = rng.random_range(0..open.len());
    Some(open[idx])
}

pub fn find_shop<'a>(shops: &'a [ShopInstance], shop_id: &str) -> Option<&'a ShopInstance> {
    shops.iter().find(|s| s.id == shop_id)
}

/// 玩家是否靠近任一商店门；返回 (shop_id, 最近门距离)
pub fn nearest_door(
    px: f32,
    py: f32,
    shops: &[ShopInstance],
    radius: f32,
) -> Option<(String, f32)> {
    let mut best: Option<(String, f32)> = None;
    for s in shops {
        for d in &s.doors {
            let dx = px - (d.x as f32 + 0.5);
            let dy = py - (d.y as f32 + 0.5);
            let dist = (dx * dx + dy * dy).sqrt();
            if dist <= radius {
                match &best {
                    Some((_, bd)) if dist >= *bd => {}
                    _ => best = Some((s.id.clone(), dist)),
                }
            }
        }
    }
    best
}

pub fn same_space(a: &PlayerState, b: &PlayerState) -> bool {
    match (&a.shop, &b.shop) {
        (ShopPresence::Inside { shop_id: sa, .. }, ShopPresence::Inside { shop_id: sb, .. }) => sa == sb,
        (ShopPresence::Inside { .. }, _) | (_, ShopPresence::Inside { .. }) => false,
        _ => true,
    }
}

pub fn in_shop(p: &PlayerState) -> bool {
    matches!(p.shop, ShopPresence::Inside { .. })
}

pub fn is_channeling(p: &PlayerState) -> bool {
    matches!(p.shop, ShopPresence::Channeling { .. })
}

pub fn find_item<'a>(catalog: &'a ShopCatalog, item_id: &str) -> Option<(&'a ShopZone, &'a ShopItem)> {
    for z in &catalog.zones {
        if let Some(it) = z.items.iter().find(|i| i.id == item_id) {
            return Some((z, it))
        }
    }
    None
}

pub fn grant_weapon_ammo(player: &mut PlayerState, weapon: &WeaponDef) {
    use crate::room::systems::loadout::equip_weapon_to_slot;
    let slot = weapon.slot_index();
    equip_weapon_to_slot(
        player,
        &weapon.id,
        weapon.ammo_grant,
        slot,
        weapon.is_melee(),
    );
}

pub fn apply_purchase(
    player: &mut PlayerState,
    item: &ShopItem,
    gameplay: &GameplaySettings,
) -> Result<(), String> {
    if player.gold < item.price_gold {
        return Err("金币不足".to_string());
    }
    if player.berserk {
        return Err("走火入魔中无法购物装备".to_string());
    }
    match item.effect_type.as_str() {
        "heal" => {
            player.gold -= item.price_gold;
            player.hp = (player.hp + item.effect_value as i32).min(player.max_hp);
        }
        "heal_food" => {
            player.gold -= item.price_gold;
            player.hp = (player.hp + item.effect_value as i32).min(player.max_hp);
            crate::room::systems::economy::add_food(player, 1);
        }
        "weapon" => {
            let wid = item
                .weapon_id
                .as_deref()
                .ok_or_else(|| "商品缺少 weaponId".to_string())?;
            let Some(weapon) = gameplay.weapon(wid) else {
                return Err(format!("未知武器: {}", wid));
            };
            player.gold -= item.price_gold;
            grant_weapon_ammo(player, weapon);
        }
        "accessory" => {
            player.gold -= item.price_gold;
            player.accessories.push(item.id.clone());
        }
        "ammo" => {
            let wid = item
                .weapon_id
                .as_deref()
                .ok_or_else(|| "弹药商品缺少 weaponId".to_string())?;
            let rounds = item.effect_value;
            if rounds == 0 {
                return Err("弹药数量无效".to_string());
            }
            let slot = if player.slot_primary.weapon_id == wid {
                1u8
            } else if player.slot_secondary.weapon_id == wid {
                2u8
            } else {
                return Err("须先装备对应武器到主/副武器位".to_string());
            };
            player.gold -= item.price_gold;
            player.persist_active_ammo_to_slot();
            {
                let loadout = player.slot_mut(slot);
                loadout.ammo_reserve = loadout.ammo_reserve.saturating_add(rounds);
            }
            player.sync_weapon_id_from_slot();
        }
        other => return Err(format!("不支持的 effectType: {}", other)),
    }
    Ok(())
}

pub fn shop_phase_msg(
    phase: &str,
    shop_id: Option<&str>,
    ends_at: Option<u64>,
    region: Option<u8>,
) -> ServerMessage {
    ServerMessage::ShopPhase {
        phase: phase.to_string(),
        shop_id: shop_id.map(|s| s.to_string()),
        ends_at,
        region,
    }
}

pub fn can_occupy_shop(x: f32, y: f32, w: u32, h: u32, margin: f32) -> bool {
    let points = [
        (x - margin, y - margin),
        (x + margin, y - margin),
        (x - margin, y + margin),
        (x + margin, y + margin),
    ];
    for (px, py) in points {
        if px < 0.0 || py < 0.0 || px >= w as f32 || py >= h as f32 {
            return false;
        }
    }
    true
}

pub fn collides_same_space(
    x: f32,
    y: f32,
    self_id: &str,
    self_shop: &ShopPresence,
    players: &HashMap<String, PlayerState>,
    radius: f32,
) -> bool {
    let r = radius * 2.0;
    for (id, p) in players {
        if id == self_id || p.hp <= 0 {
            continue;
        }
        let space_ok = match (self_shop, &p.shop) {
            (ShopPresence::Inside { shop_id: a, .. }, ShopPresence::Inside { shop_id: b, .. }) => a == b,
            (ShopPresence::Inside { .. }, _) | (_, ShopPresence::Inside { .. }) => false,
            _ => true,
        };
        if !space_ok {
            continue;
        }
        let dist = ((x - p.x).powi(2) + (y - p.y).powi(2)).sqrt();
        if dist < r {
            return true;
        }
    }
    false
}

pub fn is_world_tile_free(
    tx: u32,
    ty: u32,
    grid: &RoomMapGrid,
    players: &HashMap<String, PlayerState>,
    radius: f32,
    exclude_id: &str,
    shops: &[ShopInstance],
) -> bool {
    if grid.blocks_movement(tx, ty) || crate::room::systems::regen::shop_footprint_blocks(tx, ty, shops)
    {
        return false;
    }
    let cx = tx as f32 + 0.5;
    let cy = ty as f32 + 0.5;
    !collides_same_space(
        cx,
        cy,
        exclude_id,
        &ShopPresence::None,
        players,
        radius,
    )
}

/// 用伪随机找出生点（复用螺旋思路的简化版）
pub fn find_world_spawn(
    grid: &RoomMapGrid,
    map_w: u32,
    map_h: u32,
    players: &HashMap<String, PlayerState>,
    gameplay: &GameplaySettings,
    exclude_id: &str,
    shops: &[ShopInstance],
) -> (f32, f32) {
    let radius = gameplay.movement.collision_radius;
    let cx = map_w / 2;
    let cy = map_h / 2;
    let max_r = gameplay
        .player
        .spawn_search_max_radius
        .min(map_w.max(map_h) as usize);

    let try_tile = |x: u32, y: u32| -> Option<(f32, f32)> {
        if is_world_tile_free(x, y, grid, players, radius, exclude_id, shops) {
            Some((x as f32 + 0.5, y as f32 + 0.5))
        } else {
            None
        }
    };

    if let Some(p) = try_tile(cx, cy) {
        return p;
    }
    for r in 1..max_r {
        for y in cy.saturating_sub(r as u32)..=(cy + r as u32).min(map_h.saturating_sub(1)) {
            for x in cx.saturating_sub(r as u32)..=(cx + r as u32).min(map_w.saturating_sub(1)) {
                if let Some(p) = try_tile(x, y) {
                    return p;
                }
            }
        }
    }
    (cx as f32 + 0.5, cy as f32 + 0.5)
}

pub fn enrich_snapshot(p: &PlayerState) -> PlayerSnapshot {
    let shop_id = match &p.shop {
        ShopPresence::Inside { shop_id, .. } => Some(shop_id.clone()),
        _ => None,
    };
    PlayerSnapshot {
        id: p.id.clone(),
        x: p.x,
        y: p.y,
        hp: p.hp,
        max_hp: p.max_hp,
        gold: p.gold,
        food: p.food,
        weapon_id: p.weapon_id.clone(),
        weapon_slot: p.active_slot,
        primary_weapon_id: p.slot_primary.weapon_id.clone(),
        secondary_weapon_id: p.slot_secondary.weapon_id.clone(),
        melee_weapon_id: p.slot_melee.weapon_id.clone(),
        aim_angle: p.input.aim_angle,
        invincible_until: p.invincible_until_ms,
        shop_id,
        ammo_in_mag: p.ammo_in_mag,
        ammo_reserve: p.ammo_reserve,
        reloading_until: p.reloading_until_ms,
        speed_buff_until: p.speed_buff_until_ms,
        accessories: p.accessories.clone(),
        kill_streak: p.kill_streak,
        kill_buff_stacks: p.kill_buff_stacks,
        berserk: p.berserk,
    }
}

pub fn filter_visible(viewer: &PlayerState, others: &[PlayerState]) -> Vec<PlayerSnapshot> {
    others
        .iter()
        .filter(|p| p.hp > 0 && same_space(viewer, p))
        .map(enrich_snapshot)
        .collect()
}

#[allow(dead_code)]
pub fn player_in_alive_world(p: &PlayerState) -> bool {
    matches!(p.phase, LifePhase::Alive) && !in_shop(p)
}
