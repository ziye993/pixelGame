use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::{Duration, Instant};

use tokio::sync::{broadcast, mpsc, RwLock};

use crate::map::MapState;
use crate::models::ColorDef;
use crate::protocol::{
    ClientMessage, DestroyedCell, PlayerSnapshot, ServerMessage,
};
use crate::room::systems::combat::{
    process_reloads, step_bullets, try_attack, try_reload, try_use_food, Bullet,
};
use crate::room::systems::economy::{check_pickups, drop_snapshot, spawn_drop, DropEntity, add_gold};
use crate::room::systems::loadout::{
    clear_kill_state, init_default_loadout, on_player_kill, tick_kill_buffs, try_select_slot,
};
use crate::room::systems::movement::{apply_movement, player_snapshot};
use crate::room::systems::regen::{
    resolve_pending_regen, schedule_economy_regen, EconomyTracker, shop_footprint_blocks,
};
use crate::room::systems::shop::{
    apply_purchase, find_item, find_shop, find_world_spawn, generate_shops, in_shop, is_channeling,
    is_world_tile_free, nearest_door, occupants, pick_available_shop, region_at, shop_phase_msg,
    to_snapshots, ShopInstance, ShopPresence,
};
use crate::settings::{GameplaySettings, MapLoadSettings};

pub mod systems;

mod map_grid;

pub use map_grid::RoomMapGrid;

#[derive(Debug, Clone)]
pub struct InputFrame {
    pub move_x: f32,
    pub move_y: f32,
    pub aim_angle: f32,
}

impl Default for InputFrame {
    fn default() -> Self {
        Self {
            move_x: 0.0,
            move_y: 0.0,
            aim_angle: 0.0,
        }
    }
}

#[derive(Debug, Clone)]
pub enum LifePhase {
    /// 等待玩家点击选择出生点
    SelectingSpawn,
    /// 已选定格，倒计时结束后生成
    SpawnCountdown {
        tile_x: u32,
        tile_y: u32,
        ends_at_ms: u64,
    },
    /// 已在场上
    Alive,
}

#[derive(Debug, Clone)]
pub struct PlayerState {
    pub id: String,
    pub x: f32,
    pub y: f32,
    pub hp: i32,
    pub max_hp: i32,
    pub gold: u32,
    /// 本命累计获得的金币（含已花费）；现行击杀不再转移，保留统计
    pub gold_earned_this_life: u32,
    pub food: u32,
    /// 本命累计获得的食物（含已使用）；现行击杀不再转移，保留统计
    pub food_earned_this_life: u32,
    /// 当前手持武器 id（与 active_slot 同步）
    pub weapon_id: String,
    pub last_attack_ms: u64,
    pub input: InputFrame,
    pub phase: LifePhase,
    /// 无敌结束时间（服务端毫秒）；0 = 无
    pub invincible_until_ms: u64,
    pub shop: ShopPresence,
    pub return_x: f32,
    pub return_y: f32,
    /// 开始静置的时间；None = 正在移动
    pub still_since_ms: Option<u64>,
    pub still_ready_sent: bool,
    /// 当前手持弹匣/备弹（主/副武器；与 active_slot 同步）
    pub ammo_in_mag: u32,
    pub ammo_reserve: u32,
    pub reloading_until_ms: u64,
    pub speed_buff_until_ms: u64,
    pub accessories: Vec<String>,
    /// 1 主武器 / 2 副武器 / 3 近战
    pub active_slot: u8,
    pub slot_primary: crate::room::systems::loadout::SlotLoadout,
    pub slot_secondary: crate::room::systems::loadout::SlotLoadout,
    pub slot_melee: crate::room::systems::loadout::SlotLoadout,
    pub kill_streak: u32,
    pub kill_buff_stacks: u8,
    pub kill_buff_until_ms: u64,
    pub kill_buff_last_heal_ms: u64,
    pub berserk: bool,
}

pub struct RoomConfig {
    pub tick_rate_hz: u32,
    pub room_ttl_sec: u64,
    pub max_players: usize,
}

pub struct RoomHandle {
    pub tx: mpsc::UnboundedSender<RoomCommand>,
    pub broadcast: broadcast::Sender<ServerMessage>,
}

enum RoomCommand {
    Join {
        player_id: String,
        reply: mpsc::UnboundedSender<ServerMessage>,
    },
    Leave { player_id: String },
    ClientMessage { player_id: String, msg: ClientMessage },
}

struct RoomInner {
    id: String,
    map: Arc<MapState>,
    map_grid: RoomMapGrid,
    destroyed_cells: Vec<DestroyedCell>,
    players: HashMap<String, PlayerState>,
    drops: HashMap<String, DropEntity>,
    bullets: Vec<Bullet>,
    connections: HashMap<String, mpsc::UnboundedSender<ServerMessage>>,
    last_active: Instant,
    config: RoomConfig,
    gameplay: Arc<GameplaySettings>,
    shops: Vec<ShopInstance>,
    economy: EconomyTracker,
}

impl RoomInner {
    fn new(id: String, map: Arc<MapState>, config: RoomConfig, gameplay: Arc<GameplaySettings>) -> Self {
        let mut map_grid = RoomMapGrid::new(map.as_ref());
        let shops = generate_shops(
            map.info.width,
            map.info.height,
            &gameplay.shop,
            &mut map_grid,
        );
        let mut destroyed_cells = Vec::new();
        for s in &shops {
            for dy in 0..s.height {
                for dx in 0..s.width {
                    destroyed_cells.push(DestroyedCell {
                        x: s.world_x + dx,
                        y: s.world_y + dy,
                    });
                }
            }
        }
        tracing::info!(
            "Room {} generated {} shop(s)",
            id,
            shops.len()
        );
        let initial_resources = map_grid.count_resource_tiles();
        tracing::info!(
            "Room {} economy baseline resources={}",
            id,
            initial_resources
        );
        Self {
            id,
            map,
            map_grid,
            destroyed_cells,
            players: HashMap::new(),
            drops: HashMap::new(),
            bullets: Vec::new(),
            connections: HashMap::new(),
            last_active: Instant::now(),
            config,
            gameplay,
            shops,
            economy: EconomyTracker::new(initial_resources),
        }
    }

    fn find_spawn(&self) -> (f32, f32) {
        let w = self.map.info.width as usize;
        let h = self.map.info.height as usize;
        let cx = w / 2;
        let cy = h / 2;
        let max_r = self
            .gameplay
            .player
            .spawn_search_max_radius
            .min(w.max(h));

        let try_tile = |x: usize, y: usize| -> Option<(f32, f32)> {
            let ux = x as u32;
            let uy = y as u32;
            if !self.map_grid.blocks_movement(ux, uy)
                && !shop_footprint_blocks(ux, uy, &self.shops)
            {
                Some((x as f32 + 0.5, y as f32 + 0.5))
            } else {
                None
            }
        };

        if let Some(pos) = try_tile(cx, cy) {
            return pos;
        }

        for r in 1..max_r {
            for y in cy.saturating_sub(r)..=(cy + r).min(h - 1) {
                for x in cx.saturating_sub(r)..=(cx + r).min(w - 1) {
                    if let Some(pos) = try_tile(x, y) {
                        return pos;
                    }
                }
            }
        }
        (cx as f32 + 0.5, cy as f32 + 0.5)
    }

    fn spawn_player_selecting(&mut self, player_id: String) -> PlayerState {
        let (x, y) = self.find_spawn();
        let ps = &self.gameplay.player;
        let mut player = PlayerState {
            id: player_id,
            x,
            y,
            hp: 0,
            max_hp: ps.max_hp,
            gold: ps.initial_gold,
            gold_earned_this_life: ps.initial_gold,
            food: ps.initial_food,
            food_earned_this_life: ps.initial_food,
            weapon_id: ps.default_weapon_id.clone(),
            last_attack_ms: 0,
            input: InputFrame::default(),
            phase: LifePhase::SelectingSpawn,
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
            accessories: Vec::new(),
            active_slot: 3,
            slot_primary: Default::default(),
            slot_secondary: Default::default(),
            slot_melee: Default::default(),
            kill_streak: 0,
            kill_buff_stacks: 0,
            kill_buff_until_ms: 0,
            kill_buff_last_heal_ms: 0,
            berserk: false,
        };
        init_default_loadout(&mut player, &ps.default_weapon_id);
        player
    }

    fn is_tile_spawnable(&self, tx: u32, ty: u32) -> bool {
        let w = self.map.info.width;
        let h = self.map.info.height;
        if tx >= w || ty >= h {
            return false;
        }
        if self.map_grid.blocks_movement(tx, ty) || shop_footprint_blocks(tx, ty, &self.shops) {
            return false;
        }
        let cx = tx as f32 + 0.5;
        let cy = ty as f32 + 0.5;
        let radius = self.gameplay.movement.collision_radius;
        for p in self.players.values() {
            if p.hp <= 0 {
                continue;
            }
            let dist = ((p.x - cx).powi(2) + (p.y - cy).powi(2)).sqrt();
            if dist < radius * 2.0 {
                return false;
            }
        }
        true
    }

    fn spawn_phase_selecting() -> ServerMessage {
        ServerMessage::SpawnPhase {
            phase: "selecting".to_string(),
            x: None,
            y: None,
            countdown_ends_at: None,
            invincible_until: None,
        }
    }

    fn spawn_phase_countdown(x: f32, y: f32, ends_at: u64) -> ServerMessage {
        ServerMessage::SpawnPhase {
            phase: "countdown".to_string(),
            x: Some(x),
            y: Some(y),
            countdown_ends_at: Some(ends_at),
            invincible_until: None,
        }
    }

    fn spawn_phase_alive(invincible_until: u64) -> ServerMessage {
        ServerMessage::SpawnPhase {
            phase: "alive".to_string(),
            x: None,
            y: None,
            countdown_ends_at: None,
            invincible_until: Some(invincible_until),
        }
    }

    fn send_personal(&self, player_id: &str, msg: ServerMessage) {
        if let Some(tx) = self.connections.get(player_id) {
            let _ = tx.send(msg);
        }
    }

    /// 死亡后清空物资/武器（不含相位切换）
    fn wipe_loadout_on_death(&mut self, player_id: &str) {
        let default_weapon = self.gameplay.player.default_weapon_id.clone();
        if let Some(p) = self.players.get_mut(player_id) {
            p.gold = 0;
            p.gold_earned_this_life = 0;
            p.food = 0;
            p.food_earned_this_life = 0;
            p.accessories.clear();
            p.last_attack_ms = 0;
            p.speed_buff_until_ms = 0;
            p.reloading_until_ms = 0;
            clear_kill_state(p);
            init_default_loadout(p, &default_weapon);
        }
    }

    fn enter_selecting_spawn(&mut self, player_id: &str) {
        if let Some(p) = self.players.get_mut(player_id) {
            p.hp = 0;
            p.phase = LifePhase::SelectingSpawn;
            p.invincible_until_ms = 0;
            p.input = InputFrame::default();
            p.shop = ShopPresence::None;
            p.still_since_ms = None;
            p.still_ready_sent = false;
        }
        self.send_personal(player_id, Self::spawn_phase_selecting());
        self.send_personal(player_id, shop_phase_msg("idle", None, None, None));
    }

    fn activate_spawn(&mut self, player_id: &str, tile_x: u32, tile_y: u32, now_ms: u64) -> Vec<ServerMessage> {
        let inv_ms = self.gameplay.spawn.invincible_ms;
        let invincible_until = now_ms.saturating_add(inv_ms);
        let initial_hp = self.gameplay.player.initial_hp;
        let max_hp = self.gameplay.player.max_hp;
        let initial_gold = self.gameplay.player.initial_gold;
        let initial_food = self.gameplay.player.initial_food;
        let default_weapon = self.gameplay.player.default_weapon_id.clone();

        let Some(player) = self.players.get_mut(player_id) else {
            return vec![];
        };

        player.x = tile_x as f32 + 0.5;
        player.y = tile_y as f32 + 0.5;
        player.hp = initial_hp;
        player.max_hp = max_hp;
        player.phase = LifePhase::Alive;
        player.invincible_until_ms = invincible_until;
        player.input = InputFrame::default();
        // 复活等同新进局
        player.gold = initial_gold;
        player.gold_earned_this_life = initial_gold;
        player.food = initial_food;
        player.food_earned_this_life = initial_food;
        player.accessories.clear();
        player.last_attack_ms = 0;
        player.speed_buff_until_ms = 0;
        clear_kill_state(player);
        init_default_loadout(player, &default_weapon);

        let snapshot = player_snapshot(player);
        self.send_personal(player_id, Self::spawn_phase_alive(invincible_until));

        vec![ServerMessage::PlayerJoin {
            player: snapshot,
        }]
    }

    fn handle_select_spawn(&mut self, player_id: &str, x: u32, y: u32) -> Vec<ServerMessage> {
        let now = self.server_time_ms();
        let can_select = self
            .players
            .get(player_id)
            .map(|p| {
                matches!(
                    p.phase,
                    LifePhase::SelectingSpawn | LifePhase::SpawnCountdown { .. }
                )
            })
            .unwrap_or(false);

        if !can_select {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "spawn_not_allowed".to_string(),
                    message: "当前不能选择出生点".to_string(),
                },
            );
            return vec![];
        }

        if !self.is_tile_spawnable(x, y) {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "invalid_spawn".to_string(),
                    message: "该位置无法出生（障碍或已被占用）".to_string(),
                },
            );
            return vec![];
        }

        let countdown_ms = (self.gameplay.spawn.countdown_sec * 1000.0).max(0.0) as u64;
        let ends_at = now.saturating_add(countdown_ms);
        let cx = x as f32 + 0.5;
        let cy = y as f32 + 0.5;

        if let Some(p) = self.players.get_mut(player_id) {
            p.phase = LifePhase::SpawnCountdown {
                tile_x: x,
                tile_y: y,
                ends_at_ms: ends_at,
            };
            p.x = cx;
            p.y = cy;
        }

        self.send_personal(player_id, Self::spawn_phase_countdown(cx, cy, ends_at));
        vec![]
    }

    fn process_spawn_countdowns(&mut self, now_ms: u64) -> Vec<ServerMessage> {
        let due: Vec<(String, u32, u32)> = self
            .players
            .iter()
            .filter_map(|(id, p)| match p.phase {
                LifePhase::SpawnCountdown {
                    tile_x,
                    tile_y,
                    ends_at_ms,
                } if now_ms >= ends_at_ms => Some((id.clone(), tile_x, tile_y)),
                _ => None,
            })
            .collect();

        let mut msgs = Vec::new();
        for (id, tx, ty) in due {
            if !self.is_tile_spawnable(tx, ty) {
                self.enter_selecting_spawn(&id);
                self.send_personal(
                    &id,
                    ServerMessage::Error {
                        code: "spawn_blocked".to_string(),
                        message: "出生点已被占用，请重新选择".to_string(),
                    },
                );
                continue;
            }
            msgs.extend(self.activate_spawn(&id, tx, ty, now_ms));
        }
        msgs
    }

    fn process_deaths(&mut self, combat_msgs: &[ServerMessage]) -> Vec<ServerMessage> {
        let mut out = Vec::new();
        let mut handled: std::collections::HashSet<String> = std::collections::HashSet::new();
        let now = self.server_time_ms();

        let lethals: Vec<(String, Option<String>)> = combat_msgs
            .iter()
            .filter_map(|msg| match msg {
                ServerMessage::DamageEvent {
                    target_id,
                    new_hp,
                    source_id,
                    ..
                } if *new_hp <= 0 => Some((target_id.clone(), source_id.clone())),
                _ => None,
            })
            .collect();

        for (target_id, source_id) in lethals {
            if !handled.insert(target_id.clone()) {
                continue;
            }
            let should_select = self
                .players
                .get(&target_id)
                .map(|p| matches!(p.phase, LifePhase::Alive))
                .unwrap_or(false);
            if !should_select {
                continue;
            }

            let mut notify: Vec<String> = vec![target_id.clone()];
            if let Some(killer_id) = source_id {
                if killer_id != target_id {
                    let killed_with_melee = self
                        .players
                        .get(&killer_id)
                        .and_then(|k| self.gameplay.weapon(k.active_weapon_id()))
                        .map(|w| w.is_melee())
                        .unwrap_or(false);
                    let kill_gold = self.gameplay.economy.kill_gold_reward;
                    on_player_kill(
                        &killer_id,
                        killed_with_melee,
                        now,
                        &mut self.players,
                        &self.gameplay,
                    );
                    if kill_gold > 0 {
                        if let Some(killer) = self.players.get_mut(&killer_id) {
                            add_gold(killer, kill_gold);
                            self.economy.note_kill_gold(kill_gold);
                        }
                    }
                    notify.push(killer_id);
                }
            }

            let snaps_before_wipe: Vec<_> = notify
                .iter()
                .filter_map(|id| {
                    if id == &target_id {
                        None
                    } else {
                        self.players.get(id).map(player_snapshot)
                    }
                })
                .collect();

            self.wipe_loadout_on_death(&target_id);
            self.enter_selecting_spawn(&target_id);

            let mut snaps = snaps_before_wipe;
            if let Some(victim_snap) = self.players.get(&target_id).map(player_snapshot) {
                snaps.push(victim_snap);
            }
            if !snaps.is_empty() {
                out.push(ServerMessage::PlayerState {
                    server_time: now,
                    players: snaps,
                });
            }
        }
        out
    }

    /// 物资轰炸落地：盖住的玩家死亡，不掉落、无击杀结算
    fn crush_players_by_regen(&mut self, player_ids: &[String]) -> Vec<ServerMessage> {
        let mut out = Vec::new();
        let now = self.server_time_ms();
        for target_id in player_ids {
            let should = self
                .players
                .get(target_id)
                .map(|p| p.hp > 0 && matches!(p.phase, LifePhase::Alive) && !in_shop(p))
                .unwrap_or(false);
            if !should {
                continue;
            }
            self.wipe_loadout_on_death(target_id);
            self.enter_selecting_spawn(target_id);
            if let Some(snap) = self.players.get(target_id).map(player_snapshot) {
                out.push(ServerMessage::PlayerState {
                    server_time: now,
                    players: vec![snap],
                });
            }
        }
        out
    }

    /// 被攻击：引导中打断；静置不打断
    fn on_player_damaged(&mut self, target_id: &str) -> Vec<ServerMessage> {
        let mut out = vec![];
        if let Some(p) = self.players.get_mut(target_id) {
            if matches!(p.shop, ShopPresence::Channeling { .. }) {
                p.shop = ShopPresence::None;
                p.still_since_ms = None;
                p.still_ready_sent = false;
                out.push(shop_phase_msg("cancelled", None, None, None));
                self.send_personal(target_id, out[0].clone());
            }
        }
        out
    }

    fn handle_shop_toggle(&mut self, player_id: &str) -> Vec<ServerMessage> {
        let now = self.server_time_ms();
        let Some(player) = self.players.get(player_id) else {
            return vec![];
        };
        if !matches!(player.phase, LifePhase::Alive) || player.hp <= 0 {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "shop_not_alive".to_string(),
                    message: "未在战斗中，无法使用商店".to_string(),
                },
            );
            return vec![];
        }

        // 出店
        if in_shop(player) {
            return self.exit_shop(player_id, now);
        }

        // 已在引导 → 忽略
        if matches!(player.shop, ShopPresence::Channeling { .. }) {
            return vec![];
        }

        // 进店：须已静置够久
        let still_sec = self.gameplay.shop.still_sec;
        let ready = player
            .still_since_ms
            .map(|t| now.saturating_sub(t) as f32 / 1000.0 >= still_sec)
            .unwrap_or(false);
        if !ready {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "shop_not_still".to_string(),
                    message: format!("请先静置 {:.0} 秒再按 P", still_sec),
                },
            );
            return vec![];
        }

        let Some(shop) = pick_available_shop(&self.shops, &self.players) else {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "shop_full".to_string(),
                    message: "所有商店已满，无法进入".to_string(),
                },
            );
            return vec![];
        };

        let channel_ms = (self.gameplay.shop.still_channel_sec_effective() * 1000.0).max(0.0) as u64;
        let ends_at = now.saturating_add(channel_ms);
        let shop_id = shop.id.clone();

        if let Some(p) = self.players.get_mut(player_id) {
            p.shop = ShopPresence::Channeling {
                shop_id: shop_id.clone(),
                ends_at_ms: ends_at,
            };
            // 引导开始时清零输入，避免残留位移
            p.input.move_x = 0.0;
            p.input.move_y = 0.0;
        }
        self.send_personal(
            player_id,
            shop_phase_msg("channeling", Some(&shop_id), Some(ends_at), None),
        );
        vec![]
    }

    fn handle_shop_door_enter(&mut self, player_id: &str, shop_id: &str) -> Vec<ServerMessage> {
        let now = self.server_time_ms();
        let Some(player) = self.players.get(player_id) else {
            return vec![];
        };
        if !matches!(player.phase, LifePhase::Alive) || player.hp <= 0 {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "shop_not_alive".to_string(),
                    message: "未在战斗中，无法使用商店".to_string(),
                },
            );
            return vec![];
        }
        if in_shop(player) || is_channeling(player) {
            return vec![];
        }

        let radius = self.gameplay.shop.door_interact_radius;
        let near = nearest_door(player.x, player.y, &self.shops, radius);
        let Some((near_id, _)) = near else {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "not_near_door".to_string(),
                    message: "请靠近商店门再按 F".to_string(),
                },
            );
            return vec![];
        };
        if near_id != shop_id {
            // 允许客户端传错 id：以最近门为准
        }
        let enter_id = near_id;

        let Some(shop) = find_shop(&self.shops, &enter_id) else {
            return vec![];
        };
        if occupants(&self.players, &enter_id) >= shop.max_occupants {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "shop_full".to_string(),
                    message: "商店已满，无法进入".to_string(),
                },
            );
            return vec![];
        }

        let channel_ms = (self.gameplay.shop.door_channel_sec * 1000.0).max(0.0) as u64;
        let ends_at = now.saturating_add(channel_ms);
        if let Some(p) = self.players.get_mut(player_id) {
            p.shop = ShopPresence::Channeling {
                shop_id: enter_id.clone(),
                ends_at_ms: ends_at,
            };
            p.input.move_x = 0.0;
            p.input.move_y = 0.0;
        }
        self.send_personal(
            player_id,
            shop_phase_msg("channeling", Some(&enter_id), Some(ends_at), None),
        );
        vec![]
    }

    fn exit_shop(&mut self, player_id: &str, now: u64) -> Vec<ServerMessage> {
        let (rx, ry) = self
            .players
            .get(player_id)
            .map(|p| (p.return_x, p.return_y))
            .unwrap_or((0.5, 0.5));

        let radius = self.gameplay.movement.collision_radius;
        let tx = rx.floor() as u32;
        let ty = ry.floor() as u32;
        let w = self.map.info.width;
        let h = self.map.info.height;

        let (nx, ny) = if tx < w
            && ty < h
            && is_world_tile_free(tx, ty, &self.map_grid, &self.players, radius, player_id, &self.shops)
        {
            (rx, ry)
        } else {
            find_world_spawn(
                &self.map_grid,
                w,
                h,
                &self.players,
                &self.gameplay,
                player_id,
                &self.shops,
            )
        };

        let inv_until = now.saturating_add(self.gameplay.spawn.invincible_ms);
        if let Some(p) = self.players.get_mut(player_id) {
            p.shop = ShopPresence::None;
            p.x = nx;
            p.y = ny;
            p.invincible_until_ms = inv_until;
            p.still_since_ms = None;
            p.still_ready_sent = false;
        }

        self.send_personal(player_id, shop_phase_msg("idle", None, None, None));
        self.send_personal(
            player_id,
            ServerMessage::SpawnPhase {
                phase: "alive".to_string(),
                x: None,
                y: None,
                countdown_ends_at: None,
                invincible_until: Some(inv_until),
            },
        );
        vec![]
    }

    fn handle_shop_buy(&mut self, player_id: &str, item_id: &str) -> Vec<ServerMessage> {
        let Some(player) = self.players.get(player_id) else {
            return vec![];
        };
        let ShopPresence::Inside { shop_id, .. } = &player.shop else {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "not_in_shop".to_string(),
                    message: "不在商店内".to_string(),
                },
            );
            return vec![];
        };
        let shop_id = shop_id.clone();
        let Some(shop) = self.shops.iter().find(|s| s.id == shop_id) else {
            return vec![];
        };
        let region = region_at(player.x, player.y, shop.width, shop.height);
        let Some((zone, item)) = find_item(&self.gameplay.shop_catalog, item_id) else {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "unknown_item".to_string(),
                    message: "商品不存在".to_string(),
                },
            );
            return vec![];
        };
        if zone.region_index != region {
            self.send_personal(
                player_id,
                ServerMessage::Error {
                    code: "wrong_zone".to_string(),
                    message: format!("请站在「{}」区域购买", zone.label),
                },
            );
            return vec![];
        }

        let item = item.clone();
        let is_ammo = item.effect_type == "ammo";
        let price = item.price_gold;
        if let Some(p) = self.players.get_mut(player_id) {
            if let Err(e) = apply_purchase(p, &item, &self.gameplay) {
                self.send_personal(
                    player_id,
                    ServerMessage::Error {
                        code: "buy_failed".to_string(),
                        message: e,
                    },
                );
            } else if is_ammo && price > 0 {
                self.economy.note_ammo_spend(price);
            }
        }
        vec![]
    }

    fn process_shop_tick(&mut self, now_ms: u64) -> Vec<ServerMessage> {
        let still_sec = self.gameplay.shop.still_sec;
        let eps = self.gameplay.shop.still_move_epsilon;
        let mut personal: Vec<(String, ServerMessage)> = vec![];

        // 静置计时 + stillReady 通知
        let ids: Vec<String> = self.players.keys().cloned().collect();
        for id in &ids {
            let Some(p) = self.players.get_mut(id) else {
                continue;
            };
            if !matches!(p.phase, LifePhase::Alive) || p.hp <= 0 || in_shop(p) {
                continue;
            }
            if matches!(p.shop, ShopPresence::Channeling { .. }) {
                continue;
            }
            let moving = p.input.move_x.abs() + p.input.move_y.abs() >= eps;
            if moving {
                p.still_since_ms = None;
                p.still_ready_sent = false;
                continue;
            }
            if p.still_since_ms.is_none() {
                p.still_since_ms = Some(now_ms);
            }
            let since = p.still_since_ms.unwrap_or(now_ms);
            let elapsed = now_ms.saturating_sub(since) as f32 / 1000.0;
            if elapsed >= still_sec && !p.still_ready_sent {
                p.still_ready_sent = true;
                personal.push((id.clone(), shop_phase_msg("stillReady", None, None, None)));
            }
        }

        // 引导完成 → 进店
        let due: Vec<(String, String)> = self
            .players
            .iter()
            .filter_map(|(id, p)| match &p.shop {
                ShopPresence::Channeling {
                    shop_id,
                    ends_at_ms,
                } if now_ms >= *ends_at_ms => Some((id.clone(), shop_id.clone())),
                _ => None,
            })
            .collect();

        for (pid, shop_id) in due {
            let shop = self.shops.iter().find(|s| s.id == shop_id);
            let Some(shop) = shop else {
                if let Some(p) = self.players.get_mut(&pid) {
                    p.shop = ShopPresence::None;
                }
                personal.push((pid, shop_phase_msg("cancelled", None, None, None)));
                continue;
            };
            if occupants(&self.players, &shop_id) >= shop.max_occupants {
                if let Some(p) = self.players.get_mut(&pid) {
                    p.shop = ShopPresence::None;
                    p.still_since_ms = None;
                    p.still_ready_sent = false;
                }
                personal.push((
                    pid.clone(),
                    ServerMessage::Error {
                        code: "shop_full".to_string(),
                        message: "商店已满".to_string(),
                    },
                ));
                personal.push((pid, shop_phase_msg("cancelled", None, None, None)));
                continue;
            }

            let (sw, sh) = (shop.width, shop.height);
            let max_stay = self.gameplay.shop.max_stay_sec;
            let stay_ends = if max_stay > 0.0 {
                Some(now_ms.saturating_add((max_stay * 1000.0) as u64))
            } else {
                None
            };
            if let Some(p) = self.players.get_mut(&pid) {
                p.return_x = p.x;
                p.return_y = p.y;
                p.x = sw as f32 * 0.5;
                p.y = sh as f32 * 0.5;
                p.shop = ShopPresence::Inside {
                    shop_id: shop_id.clone(),
                    entered_at_ms: now_ms,
                };
                p.still_since_ms = None;
                p.still_ready_sent = false;
            }
            personal.push((
                pid,
                shop_phase_msg("inside", Some(&shop_id), stay_ends, None),
            ));
        }

        // 店内最长停留超时踢出
        let max_stay = self.gameplay.shop.max_stay_sec;
        if max_stay > 0.0 {
            let overdue: Vec<String> = self
                .players
                .iter()
                .filter_map(|(id, p)| match &p.shop {
                    ShopPresence::Inside { entered_at_ms, .. } => {
                        let elapsed = now_ms.saturating_sub(*entered_at_ms) as f32 / 1000.0;
                        if elapsed >= max_stay {
                            Some(id.clone())
                        } else {
                            None
                        }
                    }
                    _ => None,
                })
                .collect();
            for pid in overdue {
                let _ = self.exit_shop(&pid, now_ms);
                self.send_personal(
                    &pid,
                    ServerMessage::Error {
                        code: "shop_timeout".to_string(),
                        message: format!("店内停留超过 {:.0} 秒，已强制离开", max_stay),
                    },
                );
            }
        }

        // 店内区域提示（可选，每 tick 节流：仅当 region 变化时——简化为不推 region，客户端本地算）
        for (id, msg) in personal {
            self.send_personal(&id, msg);
        }
        vec![]
    }

    fn server_time_ms(&self) -> u64 {
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .as_millis() as u64
    }

    fn room_state_for(&self, self_id: &str) -> ServerMessage {
        let players: Vec<_> = self
            .players
            .values()
            .filter(|p| p.hp > 0)
            .map(player_snapshot)
            .collect();
        let drops: Vec<_> = self.drops.values().map(drop_snapshot).collect();

        ServerMessage::RoomState {
            server_time: self.server_time_ms(),
            room_id: self.id.clone(),
            map_info: self.map.info.clone(),
            self_id: self_id.to_string(),
            players,
            drops,
            destroyed_cells: self.destroyed_cells.clone(),
            shops: to_snapshots(&self.shops),
        }
    }

    fn handle_join(
        &mut self,
        player_id: String,
        reply: mpsc::UnboundedSender<ServerMessage>,
    ) -> Vec<ServerMessage> {
        self.last_active = Instant::now();

        if self.players.len() >= self.config.max_players {
            let _ = reply.send(ServerMessage::Error {
                code: "room_full".to_string(),
                message: "Room is full".to_string(),
            });
            return vec![];
        }

        let player = self.spawn_player_selecting(player_id.clone());
        self.players.insert(player_id.clone(), player);
        self.connections.insert(player_id.clone(), reply);

        let personal = self.room_state_for(&player_id);
        self.send_personal(&player_id, personal);
        self.send_personal(&player_id, Self::spawn_phase_selecting());
        // 尚未出生，不广播 playerJoin
        vec![]
    }

    fn handle_leave(&mut self, player_id: &str) -> Vec<ServerMessage> {
        self.players.remove(player_id);
        self.connections.remove(player_id);
        vec![ServerMessage::PlayerLeave {
            player_id: player_id.to_string(),
        }]
    }

    fn handle_client_msg(&mut self, player_id: &str, msg: ClientMessage) -> Vec<ServerMessage> {
        self.last_active = Instant::now();
        match msg {
            ClientMessage::Input {
                move_x,
                move_y,
                aim_angle,
                ..
            } => {
                let mx = move_x.clamp(-1.0, 1.0);
                let my = move_y.clamp(-1.0, 1.0);
                let moving = mx.abs() + my.abs()
                    >= self.gameplay.shop.still_move_epsilon;
                let mut out = vec![];
                if let Some(p) = self.players.get_mut(player_id) {
                    p.input.move_x = mx;
                    p.input.move_y = my;
                    p.input.aim_angle = aim_angle;
                    if moving {
                        if matches!(p.shop, ShopPresence::Channeling { .. }) {
                            p.shop = ShopPresence::None;
                            out.push(shop_phase_msg("cancelled", None, None, None));
                        }
                        p.still_since_ms = None;
                        p.still_ready_sent = false;
                    }
                }
                out
            }
            ClientMessage::Attack { aim_angle, .. } => {
                let mut out = vec![];
                // 引导中开火打断
                if let Some(p) = self.players.get_mut(player_id) {
                    if matches!(p.shop, ShopPresence::Channeling { .. }) {
                        p.shop = ShopPresence::None;
                        p.still_since_ms = None;
                        p.still_ready_sent = false;
                        out.push(shop_phase_msg("cancelled", None, None, None));
                    }
                }
                let now = self.server_time_ms();
                let outcome = try_attack(
                    player_id,
                    aim_angle,
                    now,
                    &mut self.players,
                    &mut self.map_grid,
                    &self.gameplay,
                );
                if let Some(bullet) = outcome.bullet {
                    self.bullets.push(bullet);
                }
                out.extend(self.process_deaths(&outcome.messages));
                out.extend(self.process_combat_messages(outcome.messages));
                out
            }
            ClientMessage::Reload => {
                let now = self.server_time_ms();
                let msgs = try_reload(player_id, now, &mut self.players, &self.gameplay);
                for m in &msgs {
                    if matches!(m, ServerMessage::Error { .. }) {
                        self.send_personal(player_id, m.clone());
                    }
                }
                msgs.into_iter()
                    .filter(|m| !matches!(m, ServerMessage::Error { .. }))
                    .collect()
            }
            ClientMessage::UseItem { item_type } => {
                if item_type != "food" {
                    self.send_personal(
                        player_id,
                        ServerMessage::Error {
                            code: "unknown_item_type".to_string(),
                            message: format!("未知物品类型: {}", item_type),
                        },
                    );
                    return vec![];
                }
                let now = self.server_time_ms();
                let msgs = try_use_food(player_id, now, &mut self.players, &self.gameplay);
                for m in &msgs {
                    if matches!(m, ServerMessage::Error { .. }) {
                        self.send_personal(player_id, m.clone());
                    }
                }
                vec![]
            }
            ClientMessage::LeaveRoom => self.handle_leave(player_id),
            ClientMessage::Ping { client_time } => {
                if let Some(tx) = self.connections.get(player_id) {
                    let _ = tx.send(ServerMessage::Pong {
                        server_time: self.server_time_ms(),
                        client_time,
                    });
                }
                vec![]
            }
            ClientMessage::SelectSpawn { x, y } => self.handle_select_spawn(player_id, x, y),
            ClientMessage::ShopToggle => self.handle_shop_toggle(player_id),
            ClientMessage::ShopDoorEnter { shop_id } => {
                self.handle_shop_door_enter(player_id, &shop_id)
            }
            ClientMessage::ShopBuy { item_id } => self.handle_shop_buy(player_id, &item_id),
            ClientMessage::SelectWeaponSlot { slot } => {
                let errs = try_select_slot(player_id, slot, &mut self.players, &self.gameplay);
                for m in &errs {
                    if matches!(m, ServerMessage::Error { .. }) {
                        self.send_personal(player_id, m.clone());
                    }
                }
                if let Some(p) = self.players.get(player_id) {
                    self.send_personal(
                        player_id,
                        ServerMessage::PlayerState {
                            server_time: self.server_time_ms(),
                            players: vec![player_snapshot(p)],
                        },
                    );
                }
                vec![]
            }
            ClientMessage::JoinRoom { .. } => vec![],
        }
    }

    fn process_combat_messages(&mut self, messages: Vec<ServerMessage>) -> Vec<ServerMessage> {
        let mut out = Vec::new();
        let now = self.server_time_ms();
        for msg in messages {
            if let ServerMessage::DamageEvent { target_id, .. } = &msg {
                let tid = target_id.clone();
                self.on_player_damaged(&tid);
            }
            if let ServerMessage::MapCellDestroyed {
                x,
                y,
                drop_type,
                drop_amount,
                source_id,
                ..
            } = &msg
            {
                self.destroyed_cells.push(DestroyedCell { x: *x, y: *y });
                // 现行玩法：击毁只生成地面掉落物，走近拾取入账（不直接发给击毁者）
                // sourceId 仍随消息保留，供后期「部分物资直接发放」扩展，见 docs/REQUIREMENTS.txt
                let mut drop_id = None;
                if drop_type != "none" && *drop_amount > 0 {
                    let color_key = self
                        .map_grid
                        .static_color_def_at(*x, *y)
                        .map(|d| d.color_key.clone())
                        .unwrap_or_default();
                    let spawned = spawn_drop(
                        &mut self.drops,
                        drop_type.clone(),
                        *drop_amount,
                        *x,
                        *y,
                        color_key,
                        &self.gameplay,
                        now,
                    );
                    if let ServerMessage::DropSpawned { drop } = &spawned {
                        drop_id = Some(drop.id.clone());
                    }
                    out.push(spawned);
                }
                out.push(ServerMessage::MapCellDestroyed {
                    x: *x,
                    y: *y,
                    drop_type: drop_type.clone(),
                    drop_amount: *drop_amount,
                    source_id: source_id.clone(),
                    drop_id,
                });
                continue;
            }
            out.push(msg);
        }
        out
    }

    fn tick(&mut self) -> Vec<ServerMessage> {
        if self.players.is_empty() {
            return vec![];
        }

        let now = self.server_time_ms();
        let mut msgs = self.process_spawn_countdowns(now);
        let _ = self.process_shop_tick(now);
        process_reloads(&mut self.players, &self.gameplay, now);
        tick_kill_buffs(&mut self.players, &self.gameplay, now);

        let warn_msgs = schedule_economy_regen(
            &mut self.economy,
            &self.map_grid,
            &self.shops,
            &self.gameplay,
            now,
        );
        msgs.extend(warn_msgs);

        let player_world: Vec<(String, f32, f32, bool)> = self
            .players
            .iter()
            .filter(|(_, p)| p.hp > 0 && matches!(p.phase, LifePhase::Alive))
            .map(|(id, p)| (id.clone(), p.x, p.y, in_shop(p)))
            .collect();
        let (restore_msgs, crushed_ids) =
            resolve_pending_regen(&mut self.economy, &mut self.map_grid, now, &player_world);
        for msg in &restore_msgs {
            if let ServerMessage::MapCellRestored { x, y, .. } = msg {
                self.destroyed_cells
                    .retain(|c| !(c.x == *x && c.y == *y));
            }
        }
        msgs.extend(restore_msgs);
        if !crushed_ids.is_empty() {
            msgs.extend(self.crush_players_by_regen(&crushed_ids));
        }

        let dt = 1.0 / self.config.tick_rate_hz as f32;
        apply_movement(
            &mut self.players,
            &self.map_grid,
            self.map.info.width,
            self.map.info.height,
            &self.shops,
            dt,
            &self.gameplay,
            now,
        );

        let bullet_outcome = step_bullets(
            &mut self.bullets,
            &mut self.players,
            &mut self.map_grid,
            self.map.info.width,
            self.map.info.height,
            dt,
            &self.gameplay,
            now,
        );

        msgs.extend(self.process_deaths(&bullet_outcome.messages));

        // 先结算击毁掉落，再拾取（带 grace，贴身击毁也能看见掉落）
        msgs.extend(self.process_combat_messages(bullet_outcome.messages));
        let pickup_msgs = check_pickups(&mut self.players, &mut self.drops, &self.gameplay, now);
        msgs.extend(pickup_msgs);

        let alive: Vec<PlayerSnapshot> = self
            .players
            .values()
            .filter(|p| p.hp > 0)
            .map(player_snapshot)
            .collect();

        if !alive.is_empty() {
            msgs.push(ServerMessage::PlayerState {
                server_time: now,
                players: alive,
            });
        }

        msgs
    }

    fn is_empty(&self) -> bool {
        self.connections.is_empty()
    }

    fn idle_secs(&self) -> u64 {
        self.last_active.elapsed().as_secs()
    }
}

fn run_room(
    id: String,
    map: Arc<MapState>,
    config: RoomConfig,
    gameplay: Arc<GameplaySettings>,
    mut cmd_rx: mpsc::UnboundedReceiver<RoomCommand>,
    broadcast: broadcast::Sender<ServerMessage>,
) {
    tokio::spawn(async move {
        let mut room = RoomInner::new(id, map, config.clone(), gameplay);
        let tick_duration = Duration::from_millis(1000 / config.tick_rate_hz as u64);
        let mut tick_interval = tokio::time::interval(tick_duration);

        loop {
            tokio::select! {
                cmd = cmd_rx.recv() => {
                    match cmd {
                        Some(RoomCommand::Join { player_id, reply }) => {
                            let msgs = room.handle_join(player_id, reply);
                            for msg in msgs {
                                let _ = broadcast.send(msg.clone());
                                for tx in room.connections.values() {
                                    let _ = tx.send(msg.clone());
                                }
                            }
                        }
                        Some(RoomCommand::Leave { player_id }) => {
                            let msgs = room.handle_leave(&player_id);
                            for msg in msgs {
                                let _ = broadcast.send(msg);
                            }
                        }
                        Some(RoomCommand::ClientMessage { player_id, msg }) => {
                            let msgs = room.handle_client_msg(&player_id, msg);
                            for msg in msgs {
                                let _ = broadcast.send(msg.clone());
                                for tx in room.connections.values() {
                                    let _ = tx.send(msg.clone());
                                }
                            }
                        }
                        None => break,
                    }
                }
                _ = tick_interval.tick() => {
                    if room.is_empty() && room.idle_secs() > config.room_ttl_sec {
                        break;
                    }
                    let msgs = room.tick();
                    for msg in msgs {
                        let _ = broadcast.send(msg.clone());
                        for tx in room.connections.values() {
                            let _ = tx.send(msg.clone());
                        }
                    }
                }
            }
        }
        tracing::info!("Room {} shut down", room.id);
    });
}

pub struct RoomManager {
    /// 全局 colors / 无具体地图的状态
    colors_state: Arc<std::sync::RwLock<Arc<MapState>>>,
    assets_root: PathBuf,
    config: RoomConfig,
    gameplay: Arc<GameplaySettings>,
    rooms: RwLock<HashMap<String, RoomHandle>>,
    /// 已加载地图缓存（mapId → MapState）
    map_cache: RwLock<HashMap<String, Arc<MapState>>>,
}

impl RoomManager {
    pub fn new(
        colors_state: Arc<std::sync::RwLock<Arc<MapState>>>,
        assets_root: PathBuf,
        config: RoomConfig,
        gameplay: Arc<GameplaySettings>,
    ) -> Self {
        Self {
            colors_state,
            assets_root,
            config,
            gameplay,
            rooms: RwLock::new(HashMap::new()),
            map_cache: RwLock::new(HashMap::new()),
        }
    }

    async fn load_map_for_room(&self, map_id: &str) -> Result<Arc<MapState>, ServerMessage> {
        {
            let cache = self.map_cache.read().await;
            if let Some(m) = cache.get(map_id) {
                if m.map_loaded {
                    return Ok(m.clone());
                }
            }
        }

        let catalog = crate::map::catalog::load_catalog(&crate::map::catalog::catalog_path(
            &self.assets_root,
            &self.gameplay.maps_catalog,
        ))
        .map_err(|e| ServerMessage::Error {
            code: "catalog_error".to_string(),
            message: e,
        })?;

        let entry = crate::map::catalog::find_entry(&catalog, map_id).ok_or_else(|| {
            ServerMessage::Error {
                code: "map_not_found".to_string(),
                message: format!("地图不存在: {}", map_id),
            }
        })?;

        let shared = {
            let map = self.colors_state.read().expect("map state lock");
            (map.colors.clone(), map.colors_config.clone())
        };

        let loaded = Arc::new(crate::map::load_map_by_entry(
            &self.assets_root,
            entry,
            self.gameplay.clone(),
            Some(shared),
        ));

        if !loaded.map_loaded {
            return Err(ServerMessage::Error {
                code: "map_load_failed".to_string(),
                message: loaded
                    .info
                    .error
                    .clone()
                    .unwrap_or_else(|| "地图加载失败".to_string()),
            });
        }

        let mut cache = self.map_cache.write().await;
        cache.insert(map_id.to_string(), loaded.clone());
        Ok(loaded)
    }

    pub async fn join_room(
        &self,
        room_id: &str,
        player_id: String,
        reply: mpsc::UnboundedSender<ServerMessage>,
    ) -> Result<(), ServerMessage> {
        // roomId = mapId：一图一房
        let map = self.load_map_for_room(room_id).await?;

        let handle = {
            let mut rooms = self.rooms.write().await;
            if let Some(h) = rooms.get(room_id) {
                h.clone_handle()
            } else {
                let (cmd_tx, cmd_rx) = mpsc::unbounded_channel();
                let channel_size = self.gameplay.room.broadcast_channel_size;
                let (broadcast_tx, _) = broadcast::channel(channel_size);
                let handle = RoomHandle {
                    tx: cmd_tx,
                    broadcast: broadcast_tx.clone(),
                };
                run_room(
                    room_id.to_string(),
                    map,
                    self.config.clone(),
                    self.gameplay.clone(),
                    cmd_rx,
                    broadcast_tx,
                );
                rooms.insert(room_id.to_string(), handle.clone_handle());
                handle
            }
        };

        handle
            .tx
            .send(RoomCommand::Join { player_id, reply })
            .map_err(|_| ServerMessage::Error {
                code: "room_closed".to_string(),
                message: "Room is closed".to_string(),
            })
    }

    pub async fn send_message(
        &self,
        room_id: &str,
        player_id: &str,
        msg: ClientMessage,
    ) -> Result<(), ServerMessage> {
        let rooms = self.rooms.read().await;
        let handle = rooms.get(room_id).ok_or_else(|| ServerMessage::Error {
            code: "room_not_found".to_string(),
            message: "Room not found".to_string(),
        })?;
        handle
            .tx
            .send(RoomCommand::ClientMessage {
                player_id: player_id.to_string(),
                msg,
            })
            .map_err(|_| ServerMessage::Error {
                code: "room_closed".to_string(),
                message: "Room is closed".to_string(),
            })
    }

    pub async fn leave_room(&self, room_id: &str, player_id: &str) {
        let rooms = self.rooms.read().await;
        if let Some(handle) = rooms.get(room_id) {
            let _ = handle.tx.send(RoomCommand::Leave {
                player_id: player_id.to_string(),
            });
        }
    }

    pub async fn subscribe(
        &self,
        room_id: &str,
    ) -> Option<broadcast::Receiver<ServerMessage>> {
        let rooms = self.rooms.read().await;
        rooms.get(room_id).map(|h| h.broadcast.subscribe())
    }

    /// 地图是否有存活房间（对局中）
    pub async fn has_active_room(&self, map_id: &str) -> bool {
        let rooms = self.rooms.read().await;
        rooms.contains_key(map_id)
    }

    /// 二次编辑后失效缓存，下次进房重新读盘
    pub async fn invalidate_map_cache(&self, map_id: &str) {
        let mut cache = self.map_cache.write().await;
        cache.remove(map_id);
    }
}

impl RoomHandle {
    fn clone_handle(&self) -> Self {
        Self {
            tx: self.tx.clone(),
            broadcast: self.broadcast.clone(),
        }
    }
}

impl Clone for RoomConfig {
    fn clone(&self) -> Self {
        Self {
            tick_rate_hz: self.tick_rate_hz,
            room_ttl_sec: self.room_ttl_sec,
            max_players: self.max_players,
        }
    }
}

#[allow(dead_code)]
pub fn validate_reserved_colors(colors: &[ColorDef], map_settings: &MapLoadSettings) -> Result<(), String> {
    let reserved: Vec<String> = map_settings
        .reserved_colors
        .iter()
        .map(|c| c.to_uppercase())
        .collect();
    for c in colors {
        let key = c.color_key.to_uppercase();
        if reserved.contains(&key) {
            return Err(format!(
                "Reserved color {} found in colors.json (name={})",
                c.color_key, c.name
            ));
        }
    }
    Ok(())
}
