//! 武器三位（主/副/近战）与击杀连杀 / 走火入魔

use std::collections::HashMap;

use crate::protocol::ServerMessage;
use crate::room::PlayerState;
use crate::settings::GameplaySettings;

#[derive(Debug, Clone, Default)]
pub struct SlotLoadout {
    pub weapon_id: String,
    pub ammo_in_mag: u32,
    pub ammo_reserve: u32,
}

impl PlayerState {
    pub fn active_weapon_id(&self) -> &str {
        match self.active_slot {
            1 => self.slot_primary.weapon_id.as_str(),
            2 => self.slot_secondary.weapon_id.as_str(),
            _ => self.slot_melee.weapon_id.as_str(),
        }
    }

    pub fn sync_weapon_id_from_slot(&mut self) {
        self.weapon_id = self.active_weapon_id().to_string();
        let (mag, reserve) = match self.active_slot {
            1 => (
                self.slot_primary.ammo_in_mag,
                self.slot_primary.ammo_reserve,
            ),
            2 => (
                self.slot_secondary.ammo_in_mag,
                self.slot_secondary.ammo_reserve,
            ),
            _ => (0, 0),
        };
        self.ammo_in_mag = mag;
        self.ammo_reserve = reserve;
    }

    pub fn persist_active_ammo_to_slot(&mut self) {
        match self.active_slot {
            1 => {
                self.slot_primary.ammo_in_mag = self.ammo_in_mag;
                self.slot_primary.ammo_reserve = self.ammo_reserve;
            }
            2 => {
                self.slot_secondary.ammo_in_mag = self.ammo_in_mag;
                self.slot_secondary.ammo_reserve = self.ammo_reserve;
            }
            _ => {}
        }
    }

    pub fn slot_mut(&mut self, slot: u8) -> &mut SlotLoadout {
        match slot {
            1 => &mut self.slot_primary,
            2 => &mut self.slot_secondary,
            _ => &mut self.slot_melee,
        }
    }
}

pub fn init_default_loadout(player: &mut PlayerState, default_melee_id: &str) {
    player.slot_primary = SlotLoadout::default();
    player.slot_secondary = SlotLoadout::default();
    player.slot_melee = SlotLoadout {
        weapon_id: default_melee_id.to_string(),
        ammo_in_mag: 0,
        ammo_reserve: 0,
    };
    player.active_slot = 3;
    player.sync_weapon_id_from_slot();
    player.reloading_until_ms = 0;
}

pub fn equip_weapon_to_slot(
    player: &mut PlayerState,
    weapon_id: &str,
    ammo_grant: u32,
    slot: u8,
    is_melee: bool,
) {
    player.persist_active_ammo_to_slot();
    let loadout = player.slot_mut(slot);
    loadout.weapon_id = weapon_id.to_string();
    if is_melee {
        loadout.ammo_in_mag = 0;
        loadout.ammo_reserve = 0;
    } else {
        loadout.ammo_in_mag = 0;
        loadout.ammo_reserve = loadout.ammo_reserve.saturating_add(ammo_grant);
    }
    player.active_slot = slot;
    player.reloading_until_ms = 0;
    player.sync_weapon_id_from_slot();
}

pub fn try_select_slot(
    player_id: &str,
    slot: u8,
    players: &mut HashMap<String, PlayerState>,
    settings: &GameplaySettings,
) -> Vec<ServerMessage> {
    let mut out = Vec::new();
    let Some(player) = players.get_mut(player_id) else {
        return out;
    };
    if player.hp <= 0 {
        return out;
    }
    if !(1..=3).contains(&slot) {
        out.push(ServerMessage::Error {
            code: "bad_weapon_slot".into(),
            message: "武器位须为 1/2/3".into(),
        });
        return out;
    }
    if player.berserk && settings.kill_streak.berserk.lock_melee_only && slot != 3 {
        out.push(ServerMessage::Error {
            code: "berserk_melee_only".into(),
            message: "走火入魔中只能使用近战武器".into(),
        });
        return out;
    }
    let wid = match slot {
        1 => player.slot_primary.weapon_id.clone(),
        2 => player.slot_secondary.weapon_id.clone(),
        _ => player.slot_melee.weapon_id.clone(),
    };
    if wid.is_empty() {
        out.push(ServerMessage::Error {
            code: "empty_weapon_slot".into(),
            message: match slot {
                1 => "主武器位为空".into(),
                2 => "副武器位为空".into(),
                _ => "近战位为空".into(),
            },
        });
        return out;
    }
    player.persist_active_ammo_to_slot();
    player.active_slot = slot;
    player.reloading_until_ms = 0;
    player.sync_weapon_id_from_slot();
    out
}

/// 击杀结算：叠层食物效果 / 走火入魔；金币赏金由 Room 按 economy.killGoldReward 另行发放
pub fn on_player_kill(
    killer_id: &str,
    killed_with_melee: bool,
    now_ms: u64,
    players: &mut HashMap<String, PlayerState>,
    settings: &GameplaySettings,
) {
    if !settings.kill_streak.enabled {
        return;
    }
    let Some(killer) = players.get_mut(killer_id) else {
        return;
    };
    if killer.hp <= 0 {
        return;
    }

    killer.kill_streak = killer.kill_streak.saturating_add(1);
    let streak = killer.kill_streak;
    let cfg = &settings.kill_streak;

    if killer.berserk {
        apply_berserk_kill_heal(killer, killed_with_melee, cfg);
        return;
    }

    if streak >= cfg.berserk_at_kills {
        enter_berserk(killer, now_ms, settings);
        return;
    }

    let max_stacks = cfg.max_stacks.max(1);
    if killer.kill_buff_stacks < max_stacks {
        killer.kill_buff_stacks = killer.kill_buff_stacks.saturating_add(1);
    }
    // 达到满层后继续击杀：刷新计时
    apply_stack_duration(killer, now_ms, cfg);
}

fn apply_stack_duration(
    player: &mut PlayerState,
    now_ms: u64,
    cfg: &crate::settings::KillStreakSettings,
) {
    let idx = player.kill_buff_stacks.saturating_sub(1) as usize;
    let duration_sec = cfg
        .stacks
        .get(idx)
        .map(|s| s.duration_sec)
        .unwrap_or(30.0);
    let dur_ms = (duration_sec * 1000.0).max(0.0) as u64;
    player.kill_buff_until_ms = now_ms.saturating_add(dur_ms);
    if player.kill_buff_last_heal_ms == 0 {
        player.kill_buff_last_heal_ms = now_ms;
    }
}

fn enter_berserk(player: &mut PlayerState, now_ms: u64, settings: &GameplaySettings) {
    let b = &settings.kill_streak.berserk;
    player.berserk = true;
    player.kill_buff_stacks = 0;
    player.kill_buff_until_ms = 0;
    player.kill_buff_last_heal_ms = 0;
    // 赋走火入魔武器到近战位并强制切换
    player.persist_active_ammo_to_slot();
    player.slot_melee.weapon_id = b.weapon_id.clone();
    player.slot_melee.ammo_in_mag = 0;
    player.slot_melee.ammo_reserve = 0;
    player.active_slot = 3;
    player.reloading_until_ms = 0;
    player.sync_weapon_id_from_slot();
    let _ = now_ms;
    tracing::info!(
        "player {} entered berserk (food={} weapon={})",
        player.id,
        b.food_id,
        b.weapon_id
    );
}

fn apply_berserk_kill_heal(
    player: &mut PlayerState,
    killed_with_melee: bool,
    cfg: &crate::settings::KillStreakSettings,
) {
    let b = &cfg.berserk;
    let mut heal = b.hp_on_kill;
    if killed_with_melee {
        heal = ((heal as f32) * b.melee_kill_hp_mult.max(1.0)).round() as i32;
    }
    if heal > 0 {
        player.hp = (player.hp + heal).min(player.max_hp);
    }
}

/// 叠层期间按间隔回血；过期清层
pub fn tick_kill_buffs(
    players: &mut HashMap<String, PlayerState>,
    settings: &GameplaySettings,
    now_ms: u64,
) {
    if !settings.kill_streak.enabled {
        return;
    }
    let cfg = &settings.kill_streak;
    for player in players.values_mut() {
        if player.hp <= 0 || player.berserk {
            continue;
        }
        if player.kill_buff_stacks == 0 {
            continue;
        }
        if player.kill_buff_until_ms > 0 && now_ms >= player.kill_buff_until_ms {
            player.kill_buff_stacks = 0;
            player.kill_buff_until_ms = 0;
            player.kill_buff_last_heal_ms = 0;
            continue;
        }
        let idx = player.kill_buff_stacks.saturating_sub(1) as usize;
        let Some(stack) = cfg.stacks.get(idx) else {
            continue;
        };
        let interval_ms = (stack.heal_interval_sec * 1000.0).max(1.0) as u64;
        if player.kill_buff_last_heal_ms == 0 {
            player.kill_buff_last_heal_ms = now_ms;
            continue;
        }
        if now_ms.saturating_sub(player.kill_buff_last_heal_ms) >= interval_ms {
            player.kill_buff_last_heal_ms = now_ms;
            if stack.heal_amount > 0 {
                player.hp = (player.hp + stack.heal_amount).min(player.max_hp);
            }
        }
    }
}

/// 移速倍率：叠层 (1+pct)^n；走火入魔则 base+flat（由调用方加 flat）
pub fn kill_speed_multiplier(player: &PlayerState, settings: &GameplaySettings) -> f32 {
    if player.berserk || player.kill_buff_stacks == 0 {
        return 1.0;
    }
    if player.kill_buff_until_ms > 0 {
        // 过期检查由 tick 清；此处仍防护
    }
    let cfg = &settings.kill_streak;
    let mut mult = 1.0_f32;
    let n = player.kill_buff_stacks.min(cfg.max_stacks) as usize;
    for i in 0..n {
        let pct = cfg.stacks.get(i).map(|s| s.speed_bonus_pct).unwrap_or(0.05);
        mult *= 1.0 + pct.max(0.0);
    }
    mult
}

pub fn berserk_speed_flat(player: &PlayerState, settings: &GameplaySettings) -> f32 {
    if player.berserk {
        settings.kill_streak.berserk.speed_bonus_flat.max(0.0)
    } else {
        0.0
    }
}

pub fn clear_kill_state(player: &mut PlayerState) {
    player.kill_streak = 0;
    player.kill_buff_stacks = 0;
    player.kill_buff_until_ms = 0;
    player.kill_buff_last_heal_ms = 0;
    player.berserk = false;
}
