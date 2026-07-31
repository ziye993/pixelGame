//! 周期资源再生：相对开局物资缺口 + 击杀注入 / 弹药抽水
//! 落地前 bombWarningSec 秒浅红外接圆预警（类 PUBG 轰炸区）

use std::collections::HashSet;

use rand::Rng;

use crate::protocol::ServerMessage;
use crate::room::map_grid::RoomMapGrid;
use crate::room::systems::shop::ShopInstance;
use crate::settings::GameplaySettings;

#[derive(Debug, Clone)]
pub struct PlannedRegenCell {
    pub x: u32,
    pub y: u32,
    pub tile_idx: u8,
}

#[derive(Debug, Clone)]
pub struct PendingRegenBomb {
    pub id: String,
    pub ends_at_ms: u64,
    #[allow(dead_code)]
    pub center_x: f32,
    #[allow(dead_code)]
    pub center_y: f32,
    /// 外接圆半径（格）
    #[allow(dead_code)]
    pub radius: f32,
    pub cells: Vec<PlannedRegenCell>,
}

#[derive(Debug, Default)]
pub struct EconomyTracker {
    /// 房间创建时（商店清格后）的资源格基线；再生不超过此密度
    pub initial_resources: u32,
    /// 本周期击杀发放的金币合计
    pub kill_gold_paid: u32,
    /// 本周期商店弹药成交金币合计
    pub ammo_gold_spent: u32,
    pub last_regen_ms: u64,
    pub pending_bombs: Vec<PendingRegenBomb>,
    next_bomb_seq: u64,
}

impl EconomyTracker {
    pub fn new(initial_resources: u32) -> Self {
        Self {
            initial_resources,
            ..Default::default()
        }
    }

    pub fn note_kill_gold(&mut self, amount: u32) {
        self.kill_gold_paid = self.kill_gold_paid.saturating_add(amount);
    }

    pub fn note_ammo_spend(&mut self, amount: u32) {
        self.ammo_gold_spent = self.ammo_gold_spent.saturating_add(amount);
    }

    /// 推荐版:
    ///   deficit = initial − current
    ///   desired = deficit − killGold + ammoGold
    ///   regen   = clamp(desired, 0, deficit)
    pub fn take_regen_budget(&mut self, current_resources: u32) -> u32 {
        let deficit = self.initial_resources.saturating_sub(current_resources) as i64;
        let kill = self.kill_gold_paid as i64;
        let ammo = self.ammo_gold_spent as i64;
        self.kill_gold_paid = 0;
        self.ammo_gold_spent = 0;
        let desired = deficit - kill + ammo;
        desired.clamp(0, deficit) as u32
    }

    fn alloc_bomb_id(&mut self) -> String {
        self.next_bomb_seq = self.next_bomb_seq.saturating_add(1);
        format!("regen_{}", self.next_bomb_seq)
    }
}

/// 商店占地碰撞：矩形内非门格挡移动
pub fn shop_footprint_blocks(tx: u32, ty: u32, shops: &[ShopInstance]) -> bool {
    for s in shops {
        if tx < s.world_x || ty < s.world_y {
            continue;
        }
        if tx >= s.world_x + s.width || ty >= s.world_y + s.height {
            continue;
        }
        if s.doors.iter().any(|d| d.x == tx && d.y == ty) {
            return false;
        }
        return true;
    }
    false
}

fn cell_bounding_circle(cells: &[PlannedRegenCell]) -> (f32, f32, f32) {
    let mut min_x = u32::MAX;
    let mut max_x = 0u32;
    let mut min_y = u32::MAX;
    let mut max_y = 0u32;
    for c in cells {
        min_x = min_x.min(c.x);
        max_x = max_x.max(c.x);
        min_y = min_y.min(c.y);
        max_y = max_y.max(c.y);
    }
    let center_x = (min_x + max_x) as f32 * 0.5 + 0.5;
    let center_y = (min_y + max_y) as f32 * 0.5 + 0.5;
    let mut radius = 0.0f32;
    for c in cells {
        let cx = c.x as f32 + 0.5;
        let cy = c.y as f32 + 0.5;
        let d = ((cx - center_x).powi(2) + (cy - center_y).powi(2)).sqrt();
        radius = radius.max(d);
    }
    // 盖住格角：半格对角线
    radius += std::f32::consts::FRAC_1_SQRT_2;
    (center_x, center_y, radius)
}

/// 到点结算预警轰炸：放置物资；返回 (mapCellRestored, 被盖住的玩家 id)
pub fn resolve_pending_regen(
    tracker: &mut EconomyTracker,
    grid: &mut RoomMapGrid,
    now_ms: u64,
    players_world: &[(String, f32, f32, bool)],
) -> (Vec<ServerMessage>, Vec<String>) {
    let mut restored = Vec::new();
    let mut crushed = Vec::new();
    let mut remain = Vec::new();

    for bomb in tracker.pending_bombs.drain(..) {
        if now_ms < bomb.ends_at_ms {
            remain.push(bomb);
            continue;
        }

        let mut placed: HashSet<(u32, u32)> = HashSet::new();
        for cell in &bomb.cells {
            if !grid.is_placeable_ground(cell.x, cell.y) {
                continue;
            }
            if grid.place_overlay_tile(cell.x, cell.y, cell.tile_idx) {
                let color_key = grid.color_def_at(cell.x, cell.y).color_key.clone();
                restored.push(ServerMessage::MapCellRestored {
                    x: cell.x,
                    y: cell.y,
                    color_key,
                });
                placed.insert((cell.x, cell.y));
            }
        }

        for (id, x, y, in_shop) in players_world {
            if *in_shop {
                continue;
            }
            let tx = x.floor() as i32;
            let ty = y.floor() as i32;
            if tx < 0 || ty < 0 {
                continue;
            }
            if placed.contains(&(tx as u32, ty as u32)) {
                crushed.push(id.clone());
            }
        }

        if !placed.is_empty() {
            tracing::info!(
                "economy bomb {} landed: placed={} crushed={}",
                bomb.id,
                placed.len(),
                crushed.len()
            );
        }
    }

    tracker.pending_bombs = remain;
    crushed.sort();
    crushed.dedup();
    (restored, crushed)
}

/// 周期到点则规划团块并进入预警（不立即放置）
pub fn schedule_economy_regen(
    tracker: &mut EconomyTracker,
    grid: &RoomMapGrid,
    shops: &[ShopInstance],
    settings: &GameplaySettings,
    now_ms: u64,
) -> Vec<ServerMessage> {
    let cfg = &settings.economy;
    if !cfg.regen_enabled {
        return vec![];
    }
    // 尚有未落地轰炸时不开启新一轮，避免叠层刷图
    if !tracker.pending_bombs.is_empty() {
        return vec![];
    }
    let interval_ms = (cfg.regen_interval_sec.max(1.0) * 1000.0) as u64;
    if tracker.last_regen_ms == 0 {
        tracker.last_regen_ms = now_ms;
        return vec![];
    }
    if now_ms.saturating_sub(tracker.last_regen_ms) < interval_ms {
        return vec![];
    }
    tracker.last_regen_ms = now_ms;

    let current = grid.count_resource_tiles();
    let budget = tracker.take_regen_budget(current);
    if budget == 0 {
        return vec![];
    }

    let name_pool: Vec<String> = if cfg.regen_tile_names.is_empty() {
        vec![cfg.regen_tile_name.clone()]
    } else {
        cfg.regen_tile_names.clone()
    };
    let tile_choices: Vec<u8> = name_pool
        .iter()
        .filter_map(|n| grid.find_color_index_by_name(n))
        .collect();
    if tile_choices.is_empty() {
        tracing::warn!(
            "economy regen: no valid tiles in {:?} / {}",
            name_pool,
            cfg.regen_tile_name
        );
        return vec![];
    }

    let warning_ms = (cfg.bomb_warning_sec.max(0.0) * 1000.0) as u64;
    let ends_at = now_ms.saturating_add(warning_ms);

    let mut remaining = budget;
    let mut reserved: HashSet<(u32, u32)> = HashSet::new();
    let mut warnings = Vec::new();
    let mut rng = rand::rng();
    let min_c = cfg.min_clump_side.max(1);
    let max_c = cfg.max_clump_side.max(min_c);
    let w = grid.width();
    let h = grid.height();

    for _attempt in 0..80 {
        if remaining == 0 {
            break;
        }
        let side = rng.random_range(min_c..=max_c.min(remaining));
        let max_x = w.saturating_sub(side + 1);
        let max_y = h.saturating_sub(side + 1);
        if max_x < 1 || max_y < 1 {
            break;
        }
        let ox = rng.random_range(1..=max_x);
        let oy = rng.random_range(1..=max_y);
        let tile_idx = tile_choices[rng.random_range(0..tile_choices.len())];

        let mut cells: Vec<PlannedRegenCell> = Vec::new();
        for dy in 0..side {
            for dx in 0..side {
                if remaining == 0 {
                    break;
                }
                let x = ox + dx;
                let y = oy + dy;
                if shop_footprint_blocks(x, y, shops) || reserved.contains(&(x, y)) {
                    continue;
                }
                if !grid.is_placeable_ground(x, y) {
                    continue;
                }
                if rng.random_bool(0.72) {
                    cells.push(PlannedRegenCell { x, y, tile_idx });
                    reserved.insert((x, y));
                    remaining = remaining.saturating_sub(1);
                }
            }
        }
        if cells.is_empty()
            && grid.is_placeable_ground(ox, oy)
            && !shop_footprint_blocks(ox, oy, shops)
            && !reserved.contains(&(ox, oy))
        {
            cells.push(PlannedRegenCell {
                x: ox,
                y: oy,
                tile_idx,
            });
            reserved.insert((ox, oy));
            remaining = remaining.saturating_sub(1);
        }
        if cells.is_empty() {
            continue;
        }

        let (cx, cy, radius) = cell_bounding_circle(&cells);
        let id = tracker.alloc_bomb_id();
        warnings.push(ServerMessage::ResourceBombWarning {
            bomb_id: id.clone(),
            x: cx,
            y: cy,
            radius,
            ends_at,
        });
        tracker.pending_bombs.push(PendingRegenBomb {
            id,
            ends_at_ms: ends_at,
            center_x: cx,
            center_y: cy,
            radius,
            cells,
        });
    }

    if !warnings.is_empty() {
        tracing::info!(
            "economy regen warned {} bomb(s), budget leftover={}, initial={}, current={}",
            warnings.len(),
            remaining,
            tracker.initial_resources,
            current
        );
    }
    warnings
}
