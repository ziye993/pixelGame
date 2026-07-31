use std::collections::HashMap;

use uuid::Uuid;

use crate::protocol::ServerMessage;
use crate::room::map_grid::RoomMapGrid;
use crate::room::systems::shop::is_channeling;
use crate::room::PlayerState;
use crate::settings::{GameplaySettings, WeaponDef};

pub struct Bullet {
    pub id: String,
    pub owner_id: String,
    pub x: f32,
    pub y: f32,
    pub vx: f32,
    pub vy: f32,
    pub range_left: f32,
    pub damage: i32,
}

pub struct AttackOutcome {
    pub bullet: Option<Bullet>,
    pub messages: Vec<ServerMessage>,
}

pub struct StepOutcome {
    pub messages: Vec<ServerMessage>,
}

fn weapon_for_player<'a>(settings: &'a GameplaySettings, player: &'a PlayerState) -> Option<&'a WeaponDef> {
    settings
        .weapon(&player.weapon_id)
        .or_else(|| settings.default_weapon())
}

/// 近战或远程攻击入口
pub fn try_attack(
    attacker_id: &str,
    aim_angle: f32,
    now_ms: u64,
    players: &mut HashMap<String, PlayerState>,
    grid: &mut RoomMapGrid,
    settings: &GameplaySettings,
) -> AttackOutcome {
    let mut messages = Vec::new();

    let Some(attacker) = players.get(attacker_id) else {
        return AttackOutcome {
            bullet: None,
            messages,
        };
    };
    if attacker.hp <= 0 {
        return AttackOutcome {
            bullet: None,
            messages,
        };
    }
    if crate::room::systems::shop::in_shop(attacker) || is_channeling(attacker) {
        return AttackOutcome {
            bullet: None,
            messages,
        };
    }
    if attacker.reloading_until_ms > now_ms {
        return AttackOutcome {
            bullet: None,
            messages,
        };
    }

    let Some(weapon) = weapon_for_player(settings, attacker) else {
        return AttackOutcome {
            bullet: None,
            messages,
        };
    };

    let fire_rate = weapon.fire_rate;
    let last_attack_ms = attacker.last_attack_ms;
    let min_interval_ms = if fire_rate > 0.0 {
        (1000.0 / fire_rate) as u64
    } else {
        250
    };
    if now_ms.saturating_sub(last_attack_ms) < min_interval_ms {
        return AttackOutcome {
            bullet: None,
            messages,
        };
    }

    let is_melee = weapon.is_melee();
    let weapon_id = weapon.id.clone();

    if is_melee {
        let weapon_ref = settings.weapon(&weapon_id).or_else(|| settings.default_weapon());
        let Some(w) = weapon_ref else {
            return AttackOutcome {
                bullet: None,
                messages,
            };
        };
        return try_melee(attacker_id, aim_angle, now_ms, players, grid, settings, w);
    }

    // 远程：须有弹匣弹药
    if attacker.ammo_in_mag == 0 {
        return AttackOutcome {
            bullet: None,
            messages,
        };
    }

    let weapon_range = weapon.range;
    let mut weapon_damage = weapon.damage;
    let bullet_speed = weapon.bullet_speed();
    let start_x = attacker.x;
    let start_y = attacker.y;
    let invincible_until = attacker.invincible_until_ms;

    if invincible_until > now_ms {
        let mult = settings.spawn.damage_multiplier.clamp(0.0, 1.0);
        weapon_damage = ((weapon_damage as f32) * mult).round().max(1.0) as i32;
    }

    if let Some(p) = players.get_mut(attacker_id) {
        p.last_attack_ms = now_ms;
        p.ammo_in_mag = p.ammo_in_mag.saturating_sub(1);
        p.persist_active_ammo_to_slot();
    }

    let dir_x = aim_angle.cos();
    let dir_y = aim_angle.sin();
    let vx = dir_x * bullet_speed;
    let vy = dir_y * bullet_speed;
    let bullet_id = Uuid::new_v4().to_string();

    messages.push(ServerMessage::ProjectileSpawned {
        bullet_id: bullet_id.clone(),
        owner_id: attacker_id.to_string(),
        x: start_x,
        y: start_y,
        vx,
        vy,
        range: weapon_range,
        is_owner_local: None,
    });

    // grid unused for spawn; keep signature for future wall checks
    let _ = grid;

    AttackOutcome {
        bullet: Some(Bullet {
            id: bullet_id,
            owner_id: attacker_id.to_string(),
            x: start_x,
            y: start_y,
            vx,
            vy,
            range_left: weapon_range,
            damage: weapon_damage,
        }),
        messages,
    }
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

fn try_melee(
    attacker_id: &str,
    aim_angle: f32,
    now_ms: u64,
    players: &mut HashMap<String, PlayerState>,
    grid: &mut RoomMapGrid,
    settings: &GameplaySettings,
    weapon: &WeaponDef,
) -> AttackOutcome {
    let mut messages = Vec::new();
    let Some(attacker) = players.get(attacker_id) else {
        return AttackOutcome {
            bullet: None,
            messages,
        };
    };

    let range = weapon.melee_range_effective();
    let half_angle = settings.combat.melee_half_angle;
    let ax = attacker.x;
    let ay = attacker.y;
    let map_w = grid.width();
    let map_h = grid.height();

    if let Some(p) = players.get_mut(attacker_id) {
        p.last_attack_ms = now_ms;
    }

    messages.push(ServerMessage::MeleeSwing {
        owner_id: attacker_id.to_string(),
        x: ax,
        y: ay,
        aim_angle,
        range,
    });

    let mut hit_id: Option<String> = None;
    let mut hit_damage = 0i32;

    for (pid, p) in players.iter() {
        if pid == attacker_id || p.hp <= 0 {
            continue;
        }
        if crate::room::systems::shop::in_shop(p) {
            continue;
        }
        if p.invincible_until_ms > now_ms {
            continue;
        }
        let dx = p.x - ax;
        let dy = p.y - ay;
        let dist = (dx * dx + dy * dy).sqrt();
        if dist > range || dist < 0.001 {
            continue;
        }
        if angle_diff(dy.atan2(dx), aim_angle).abs() > half_angle {
            continue;
        }
        // 一击必杀：伤害 = 目标当前 HP
        hit_id = Some(pid.clone());
        hit_damage = p.hp;
        break;
    }

    if let Some(target_id) = hit_id {
        if let Some(target) = players.get_mut(&target_id) {
            target.hp = 0;
            messages.push(ServerMessage::DamageEvent {
                target_id: target_id.clone(),
                amount: hit_damage,
                new_hp: 0,
                source_id: Some(attacker_id.to_string()),
            });
        }
    }

    // 近战也可击毁可破坏格（木箱等）：扇形范围内一击拆掉
    let r_ceil = range.ceil() as i32;
    let origin_tx = ax.floor() as i32;
    let origin_ty = ay.floor() as i32;
    let mut best_cell: Option<(u32, u32, f32)> = None;
    for dy in -r_ceil..=r_ceil {
        for dx in -r_ceil..=r_ceil {
            let tx = origin_tx + dx;
            let ty = origin_ty + dy;
            if tx < 0 || ty < 0 || tx >= map_w as i32 || ty >= map_h as i32 {
                continue;
            }
            let ux = tx as u32;
            let uy = ty as u32;
            let def = grid.color_def_at(ux, uy);
            if !def.destructible || grid.cell_hp_at(ux, uy) <= 0 {
                continue;
            }
            let cx = ux as f32 + 0.5;
            let cy = uy as f32 + 0.5;
            let ddx = cx - ax;
            let ddy = cy - ay;
            let dist = (ddx * ddx + ddy * ddy).sqrt();
            if dist > range || dist < 0.05 {
                continue;
            }
            if angle_diff(ddy.atan2(ddx), aim_angle).abs() > half_angle {
                continue;
            }
            match best_cell {
                Some((_, _, bd)) if dist >= bd => {}
                _ => best_cell = Some((ux, uy, dist)),
            }
        }
    }

    if let Some((ux, uy, _)) = best_cell {
        let hp = grid.cell_hp_at(ux, uy);
        if let Some((drop_type, drop_amount)) = grid.damage_cell(ux, uy, hp.max(1)) {
            messages.push(ServerMessage::MapCellDestroyed {
                x: ux,
                y: uy,
                drop_type,
                drop_amount,
                source_id: Some(attacker_id.to_string()),
                drop_id: None,
            });
        }
    }

    AttackOutcome {
        bullet: None,
        messages,
    }
}

pub fn try_reload(
    player_id: &str,
    now_ms: u64,
    players: &mut HashMap<String, PlayerState>,
    settings: &GameplaySettings,
) -> Vec<ServerMessage> {
    let mut messages = Vec::new();
    let Some(player) = players.get(player_id) else {
        return messages;
    };
    if player.hp <= 0 {
        return messages;
    }
    if crate::room::systems::shop::in_shop(player) || is_channeling(player) {
        messages.push(ServerMessage::Error {
            code: "reload_blocked".to_string(),
            message: "商店内或引导中无法换弹".to_string(),
        });
        return messages;
    }
    if player.reloading_until_ms > now_ms {
        return messages;
    }
    let Some(weapon) = weapon_for_player(settings, player) else {
        return messages;
    };
    if weapon.is_melee() {
        return messages;
    }
    let mag_size = weapon.magazine_size_effective();
    if player.ammo_in_mag >= mag_size {
        return messages;
    }
    if player.ammo_reserve == 0 {
        messages.push(ServerMessage::Error {
            code: "no_ammo".to_string(),
            message: "没有备弹".to_string(),
        });
        return messages;
    }

    let reload_ms = (weapon.reload_sec.max(0.1) * 1000.0) as u64;
    if let Some(p) = players.get_mut(player_id) {
        p.reloading_until_ms = now_ms.saturating_add(reload_ms);
    }
    messages
}

/// 完成换弹（tick 调用）
pub fn process_reloads(players: &mut HashMap<String, PlayerState>, settings: &GameplaySettings, now_ms: u64) {
    let ids: Vec<String> = players.keys().cloned().collect();
    for id in ids {
        let Some(p) = players.get(&id) else {
            continue;
        };
        if p.reloading_until_ms == 0 || now_ms < p.reloading_until_ms {
            continue;
        }
        let Some(weapon) = weapon_for_player(settings, p) else {
            if let Some(pl) = players.get_mut(&id) {
                pl.reloading_until_ms = 0;
            }
            continue;
        };
        if weapon.is_melee() {
            if let Some(pl) = players.get_mut(&id) {
                pl.reloading_until_ms = 0;
            }
            continue;
        }
        let mag_size = weapon.magazine_size_effective();
        if let Some(pl) = players.get_mut(&id) {
            let need = mag_size.saturating_sub(pl.ammo_in_mag);
            let take = need.min(pl.ammo_reserve);
            pl.ammo_in_mag += take;
            pl.ammo_reserve -= take;
            pl.reloading_until_ms = 0;
            pl.persist_active_ammo_to_slot();
        }
    }
}

pub fn try_use_food(
    player_id: &str,
    now_ms: u64,
    players: &mut HashMap<String, PlayerState>,
    settings: &GameplaySettings,
) -> Vec<ServerMessage> {
    let mut messages = Vec::new();
    let Some(player) = players.get_mut(player_id) else {
        return messages;
    };
    if player.hp <= 0 {
        return messages;
    }
    if player.food == 0 {
        messages.push(ServerMessage::Error {
            code: "no_food".to_string(),
            message: "没有食物".to_string(),
        });
        return messages;
    }
    let cfg = &settings.consumables.food;
    player.food -= 1;
    player.hp = (player.hp + cfg.heal_amount).min(player.max_hp);
    player.speed_buff_until_ms = now_ms.saturating_add(cfg.duration_ms);
    messages
}

pub fn step_bullets(
    bullets: &mut Vec<Bullet>,
    players: &mut HashMap<String, PlayerState>,
    grid: &mut RoomMapGrid,
    map_width: u32,
    map_height: u32,
    dt: f32,
    settings: &GameplaySettings,
    now_ms: u64,
) -> StepOutcome {
    let mut messages = Vec::new();
    let mut remaining = Vec::new();

    let substeps = settings.combat.bullet_substeps.max(1);
    let hit_radius = settings.combat.bullet_hit_radius;

    for mut bullet in bullets.drain(..) {
        let mut hit = false;

        for _ in 0..substeps {
            let sub_dt = dt / substeps as f32;
            let step_dist = (bullet.vx * bullet.vx + bullet.vy * bullet.vy).sqrt() * sub_dt;
            bullet.x += bullet.vx * sub_dt;
            bullet.y += bullet.vy * sub_dt;
            bullet.range_left -= step_dist;

            if bullet.range_left <= 0.0 {
                hit = true;
                break;
            }

            let tx = bullet.x.floor() as i32;
            let ty = bullet.y.floor() as i32;

            if tx < 0 || ty < 0 || tx >= map_width as i32 || ty >= map_height as i32 {
                hit = true;
                break;
            }

            let ux = tx as u32;
            let uy = ty as u32;

            let mut hit_player: Option<String> = None;
            for (pid, p) in players.iter() {
                if pid == &bullet.owner_id || p.hp <= 0 {
                    continue;
                }
                if crate::room::systems::shop::in_shop(p) {
                    continue;
                }
                if p.invincible_until_ms > now_ms {
                    continue;
                }
                let dist = ((bullet.x - p.x).powi(2) + (bullet.y - p.y).powi(2)).sqrt();
                if dist < hit_radius {
                    hit_player = Some(pid.clone());
                    break;
                }
            }

            if let Some(target_id) = hit_player {
                if let Some(target) = players.get_mut(&target_id) {
                    target.hp -= bullet.damage;
                    let new_hp = target.hp;
                    messages.push(ServerMessage::DamageEvent {
                        target_id: target_id.clone(),
                        amount: bullet.damage,
                        new_hp,
                        source_id: Some(bullet.owner_id.clone()),
                    });
                }
                hit = true;
                break;
            }

            let def = grid.color_def_at(ux, uy);
            let hp = grid.cell_hp_at(ux, uy);

            if def.destructible && hp > 0 {
                if let Some((drop_type, drop_amount)) = grid.damage_cell(ux, uy, bullet.damage) {
                    messages.push(ServerMessage::MapCellDestroyed {
                        x: ux,
                        y: uy,
                        drop_type,
                        drop_amount,
                        source_id: Some(bullet.owner_id.clone()),
                        drop_id: None,
                    });
                }
                hit = true;
                break;
            }

            if def.blocks_projectile {
                hit = true;
                break;
            }
        }

        if hit {
            messages.push(ServerMessage::ProjectileRemoved {
                bullet_id: bullet.id,
            });
        } else {
            remaining.push(bullet);
        }
    }

    *bullets = remaining;
    StepOutcome { messages }
}
