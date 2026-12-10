//! Authoritative phase state for the Planet Defense activity.
//!
//! Time is supplied by the room rather than read from the host clock so a
//! replay can reproduce every boundary exactly. `elapsed_ms = 0` is 08:59:00
//! China Standard Time; the caller is responsible for scheduling a room at
//! that wall-clock time. This state coordinates shared outcomes only: client
//! movement, aiming, projectile collision, and hits remain trusted client
//! inputs so the activity does not add input-validation latency.

use std::collections::{BTreeMap, BTreeSet};

use serde::{Deserialize, Serialize};

pub const PREPARE_MS: u64 = 60_000;
/// Living monsters one guardian can field (like an RTS supply cap). Without it
/// the pads spawn for the whole BuildUp and the crowd grows without bound;
/// every monster costs the server, the network and every client each tick.
pub const MAX_MONSTERS_PER_GUARDIAN: usize = 20;
pub const BUILD_UP_END_MS: u64 = 1_260_000;
pub const ACTIVITY_END_MS: u64 = 3_660_000;
pub const GUARDIAN_RETURN_MS: u64 = 3_720_000;
pub const SHIP_MAX_HP: i32 = 10_000;
pub const SHIP_SUPPLY_CAP: u32 = 20_000;
pub const PROFESSION_COOLDOWN_MS: u64 = 1_500_000;
pub const SUPPLY_PACKAGE_HP: i32 = 1_000;
pub const RECONNECT_GRACE_MS: u64 = 180_000;
pub const SHOP_DESTROY_REWARD: i32 = 10;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Profession {
    Unassigned,
    Medic,
    Heavy,
    Technician,
    Engineer,
}

impl Profession {
    pub fn parse(value: &str) -> Option<Self> {
        Some(match value {
            // Compatibility for an already-open older client.  Builder and
            // engineer are one profession from this version onward.
            "builder" | "engineer" => Self::Engineer,
            "medic" => Self::Medic,
            "heavy" => Self::Heavy,
            "technician" => Self::Technician,
            _ => return None,
        })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum StructureKind {
    Wall,
    Wire,
    MachineGun,
    CloseDefenseGun,
    ArmorPiercingCannon,
    AntiAirGun,
}

impl StructureKind {
    pub fn parse(value: &str) -> Option<Self> {
        Some(match value {
            "wall" => Self::Wall,
            "wire" => Self::Wire,
            "machineGun" => Self::MachineGun,
            "closeDefenseGun" => Self::CloseDefenseGun,
            "armorPiercingCannon" => Self::ArmorPiercingCannon,
            "antiAirGun" => Self::AntiAirGun,
            _ => return None,
        })
    }

    fn total_supply(self) -> u32 {
        match self {
            Self::Wall => 200,
            Self::Wire => 100,
            Self::MachineGun => 600,
            Self::CloseDefenseGun => 1_000,
            Self::ArmorPiercingCannon => 1_200,
            Self::AntiAirGun => 800,
        }
    }

    fn max_hp(self) -> i32 {
        match self {
            Self::Wall => 2_000,
            Self::Wire => 500,
            Self::MachineGun => 1_500,
            Self::CloseDefenseGun => 2_000,
            Self::ArmorPiercingCannon => 2_000,
            Self::AntiAirGun => 1_500,
        }
    }

    fn required_engineer_kills(self) -> u32 {
        match self {
            Self::CloseDefenseGun => 50,
            Self::ArmorPiercingCannon => 150,
            Self::AntiAirGun => 300,
            Self::Wall | Self::Wire | Self::MachineGun => 0,
        }
    }

    fn footprint(self) -> (i32, i32) {
        match self {
            Self::CloseDefenseGun | Self::ArmorPiercingCannon => (2, 2),
            Self::Wall | Self::Wire | Self::MachineGun | Self::AntiAirGun => (1, 1),
        }
    }

    fn turret_ammo(self) -> Option<(u32, u64, u32)> {
        match self {
            // (magazine, reload ms, shared-supply reload cost)
            Self::MachineGun => Some((100, 4_000, 100)),
            Self::CloseDefenseGun => Some((120, 5_000, 1_200)),
            // The anti-air gun has the documented 40-round magazine and
            // four-second reload. One supply per shell keeps it tied to the
            // common logistics pool just like the other fixed weapons.
            Self::AntiAirGun => Some((40, 4_000, 40)),
            _ => None,
        }
    }

    fn manual_turret_profile(self, target: MonsterKind) -> Option<(i32, i32, u64)> {
        match self {
            // (damage, range in tiles, fire interval)
            Self::MachineGun => Some((100, 10, 250)),
            Self::CloseDefenseGun => Some((150, 12, 250)),
            // The armour-piercing cannon uses the confirmed target bands.
            Self::ArmorPiercingCannon => Some((
                match target {
                    MonsterKind::Heavy => 800,
                    MonsterKind::Dog => 600,
                    MonsterKind::Flying => 250,
                },
                14,
                4_000,
            )),
            Self::AntiAirGun if target == MonsterKind::Flying => Some((250, 14, 500)),
            Self::Wall | Self::Wire | Self::AntiAirGun => None,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ActivityParticipant {
    pub profession: Profession,
    pub chosen_at_ms: u64,
    pub build_contribution: u32,
    pub repair_contribution: u32,
    pub healing_contribution: u32,
    pub kill_gold: i32,
    pub last_burst_heal_ms: u64,
    pub last_profession_attack_ms: u64,
}

/// World-space placement in thousandths of a tile; pads are local x/y/width/depth/height.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct BuildPlacement {
    /// Model yaw in hundredths of a degree. Older placements used zero.
    #[serde(default)]
    pub heading: u16,
    pub origin: [i32; 2],
    pub base: i32,
    pub pads: Vec<[i32; 5]>,
    pub supports: Vec<u64>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ActivityStructure {
    pub id: u64,
    pub kind: StructureKind,
    pub x: i32,
    pub y: i32,
    /// 0 is ground; buildings may occupy five levels (0 through 4).
    pub z: u8,
    pub attached: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub placement: Option<BuildPlacement>,
    pub hp: i32,
    pub supplied: u32,
    pub complete: bool,
    pub owner_id: String,
    pub automated: bool,
    pub last_auto_fire_ms: u64,
    pub ammo: u32,
    pub reloading_until_ms: u64,
}

impl ActivityStructure {
    fn finish_construction(&mut self) {
        self.complete = true;
        self.supplied = self.kind.total_supply();
        self.hp = self.kind.max_hp();
        self.ammo = self
            .kind
            .turret_ammo()
            .map(|(size, _, _)| size)
            .unwrap_or(0);
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SupplyPackage {
    pub id: u64,
    pub x: i32,
    pub y: i32,
    pub hp: i32,
    pub amount: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum MonsterKind {
    Flying,
    Heavy,
    Dog,
}

impl MonsterKind {
    fn hp(self) -> i32 {
        match self {
            Self::Flying => 3_000,
            Self::Heavy => 10_000,
            Self::Dog => 3_000,
        }
    }
    fn interval_ms(self) -> u64 {
        match self {
            Self::Dog => 5_000,
            _ => 10_000,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GuardianAssignment {
    pub kind: MonsterKind,
    pub player_id: String,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MonsterWaypoint {
    pub x: i32,
    pub y: i32,
    pub hold_ms: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MonsterAttackArea {
    pub x: i32,
    pub y: i32,
    pub half_extent: i32,
}

/// How a guardian's monster spends its movement. Move keeps the original
/// "walk the order, then resume the ship" behaviour.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub enum MonsterStance {
    #[default]
    Move,
    AttackMove,
    AttackPlayer,
    AttackStructure,
    Hold,
    Stop,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ActivityMonster {
    pub id: u64,
    pub kind: MonsterKind,
    pub owner_id: String,
    pub hp: i32,
    pub x: i32,
    pub y: i32,
    /// Continuous position in thousandths of a tile. The occupied tile in `x`
    /// and `y` is derived from this every tick, so movement and range checks
    /// advance with the 60 Hz simulation instead of once per second.
    #[serde(default)]
    pub pos_x_milli: i32,
    #[serde(default)]
    pub pos_y_milli: i32,
    pub target_x: i32,
    pub target_y: i32,
    pub route: Vec<MonsterWaypoint>,
    pub route_index: usize,
    /// A route bounces at its endpoints: 1 is forward and -1 is return.
    pub route_direction: i8,
    pub route_hold_until_ms: u64,
    pub attack_area: Option<MonsterAttackArea>,
    pub last_area_attack_ms: u64,
    pub suppressed_target: String,
    /// Only the first eligible dog that reaches a victim owns the input
    /// suppression. Later dogs may join the bite, but never stack locks.
    pub controls_suppression: bool,
    pub last_step_ms: u64,
    pub bite_started_at_ms: u64,
    pub next_bite_ms: u64,
    pub last_ship_attack_ms: u64,
    pub last_skill_ms: u64,
    /// Direct command issued from the guardian's mouse or hotkeys.
    #[serde(default)]
    pub stance: MonsterStance,
    #[serde(default)]
    pub attack_player_id: String,
    #[serde(default)]
    pub attack_structure_id: u64,
    #[serde(default)]
    pub attack_move_x: i32,
    #[serde(default)]
    pub attack_move_y: i32,
    /// RTS-style move (the guardian's command mode): on arrival the monster
    /// idles (Stop) instead of carrying on to the ship.
    #[serde(default)]
    pub stop_on_arrival: bool,
    /// A Shift-queued route is walked once, then the monster idles (Stop);
    /// otherwise a route bounces between its ends forever (patrol).
    #[serde(default)]
    pub one_way_route: bool,
    /// The RTS destination this monster stopped at, so group-mates bound for the
    /// same spot arrive on touching it (and only them). Simulation-local.
    #[serde(skip, default)]
    pub arrived_at: Option<(i32, i32)>,
    /// The clicked point of a formation move; a unit whose own formation spot
    /// is walled off heads there instead of giving up. Simulation-local.
    #[serde(skip, default)]
    pub rally: Option<(i32, i32)>,
}

/// Fixed-point (1/1000 tile) fire centers keep the three vertices stable in
/// snapshots without introducing floating-point ordering drift.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FireZone {
    pub id: u64,
    pub x_milli: i32,
    pub y_milli: i32,
    pub expires_at_ms: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct PrinterState {
    pub queue: Vec<String>,
    pub batch: Vec<String>,
    pub completes_at_ms: u64,
    pub cooldown_until_ms: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
struct HealOverTime {
    healer_id: String,
    expires_at_ms: u64,
    next_tick_ms: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum ActivityPhase {
    /// 08:59–09:00: all damage is disabled.
    GlobalCeasefire,
    /// 09:00–09:20: construction begins and monsters remain range-limited.
    BuildUp,
    /// 09:20–10:00: extraction is active and monster range is unrestricted.
    Extraction,
    /// Ship survived 10:00; it has extracted the core and is awaiting return.
    InvaderVictory,
    /// Ship HP reached zero before 10:00.
    GuardianVictory,
    /// Guardian return completed, or an early ship destruction was announced.
    FreeForAll,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum ActivityEvent {
    BeganBuildUp,
    BeganExtraction,
    ShipExtractedCore,
    GuardiansWon,
    GuardiansReturned,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlanetDefenseActivity {
    /// Top-left of the play area on large baked maps; (0, 0) everywhere else.
    arena_origin: (i32, i32),
    elapsed_ms: u64,
    phase: ActivityPhase,
    ship_hp: i32,
    shop_hp: i32,
    shop_destroyed: bool,
    ship_damage_by_guardian: BTreeMap<String, i32>,
    supply: u32,
    next_supply_ms: u64,
    core_extracted: bool,
    ship_x: i32,
    ship_y: i32,
    build_half_extent: i32,
    participants: BTreeMap<String, ActivityParticipant>,
    structures: Vec<ActivityStructure>,
    packages: Vec<SupplyPackage>,
    next_structure_id: u64,
    next_package_id: u64,
    guardians: Vec<GuardianAssignment>,
    monsters: Vec<ActivityMonster>,
    #[serde(default)]
    turret_targets: BTreeMap<u64, u64>,
    #[serde(default)]
    turret_operators: BTreeMap<u64, String>,
    #[serde(default)]
    turret_aim: BTreeMap<u64, [i32; 2]>,
    /// Alive players observed this tick. Not part of the shared snapshot;
    /// the room simulation refreshes it before each activity step.
    #[serde(skip, default)]
    combatants: Vec<(String, i32, i32)>,
    /// Each monster's displacement over the last movement tick, so a step only
    /// yields to bodies that are not already moving out of its way. Local to
    /// the simulation, not part of the shared snapshot.
    #[serde(skip, default)]
    crowd_motion: BTreeMap<u64, (i32, i32)>,
    next_monster_id: u64,
    next_monster_spawn: [u64; 3],
    fire_zones: Vec<FireZone>,
    next_fire_id: u64,
    cleanup_at_ms: u64,
    structures_cleanup_at_ms: u64,
    printer: PrinterState,
    printed: Vec<String>,
    healing: BTreeMap<String, HealOverTime>,
    pending_heals: Vec<(String, i32, String)>,
    pending_player_damage: Vec<(String, i32)>,
    released_suppressions: Vec<String>,
    guardian_respawns: BTreeMap<String, u64>,
    pending_guardian_revives: Vec<String>,
    offline_since_ms: BTreeMap<String, u64>,
    engineer_kill_count: u32,
    /// Local dev-server only: allow any profession to place every blueprint.
    developer_build_mode: bool,
    /// Death timeouts for the three non-authoritative DevTools showcase units.
    developer_showcase_respawns: BTreeMap<u64, u64>,
    eligible: Vec<String>,
    /// Deterministic activity-local RNG state. It supplies the technician's
    /// documented 5% critical rolls without requiring a client round trip.
    critical_rng: u64,
    settled: bool,
}

/// The small, read-only part of the activity sent with every vision packet.
/// Gameplay entities (ship, structures and monsters) are added around this
/// state rather than each client maintaining a separate clock.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ActivityView {
    #[serde(default)]
    pub turret_operators: BTreeMap<u64, String>,
    #[serde(default)]
    pub turret_aim: BTreeMap<u64, [i32; 2]>,
    pub turret_targets: BTreeMap<u64, u64>,
    pub phase: ActivityPhase,
    pub elapsed_ms: u64,
    pub ship_hp: i32,
    pub shop_hp: i32,
    pub shop_destroyed: bool,
    pub supply: u32,
    pub construction_allowed: bool,
    pub monsters_range_limited: bool,
    pub core_extracted: bool,
    pub ship_x: i32,
    pub ship_y: i32,
    pub build_half_extent: i32,
    pub structures: Vec<ActivityStructure>,
    pub supply_packages: Vec<SupplyPackage>,
    pub guardians: Vec<GuardianAssignment>,
    pub monsters: Vec<ActivityMonster>,
    /// Current life cap for each participant, so a client can hide a full bar.
    pub player_max_hp: BTreeMap<String, i32>,
    pub fire_zones: Vec<FireZone>,
    pub printer: PrinterState,
    pub engineer_kill_count: u32,
}

impl Default for PlanetDefenseActivity {
    fn default() -> Self {
        Self::new()
    }
}

fn align_motion_milli(monster: &mut ActivityMonster) {
    let tile_x = monster.pos_x_milli.div_euclid(1000);
    let tile_y = monster.pos_y_milli.div_euclid(1000);
    if tile_x != monster.x || tile_y != monster.y {
        monster.pos_x_milli = monster.x.saturating_mul(1000).saturating_add(500);
        monster.pos_y_milli = monster.y.saturating_mul(1000).saturating_add(500);
    }
}

/// Moves the body in a straight line toward a tile center at its true ground
/// speed (diagonals are not faster than straight runs, so the gait matches).
/// `speed_per_sec` is thousandths of a tile per second: 1000 is one tile per second.
fn integrate_motion(
    monster: &mut ActivityMonster,
    goal_x: i32,
    goal_y: i32,
    dt_ms: u64,
    speed_per_sec: i32,
    blocked: impl Fn(i32, i32) -> bool,
) {
    if speed_per_sec <= 0 {
        return;
    }
    let mut remaining = dt_ms;
    for _ in 0..64 {
        if remaining == 0 {
            break;
        }
        let target_x = goal_x.saturating_mul(1000).saturating_add(500);
        let target_y = goal_y.saturating_mul(1000).saturating_add(500);
        let dx = target_x.saturating_sub(monster.pos_x_milli);
        let dy = target_y.saturating_sub(monster.pos_y_milli);
        let dist = (f64::from(dx).hypot(f64::from(dy))).round() as i32;
        if dx == 0 && dy == 0 {
            break;
        }
        let affordable = ((remaining as i64) * i64::from(speed_per_sec) / 1000) as i32;
        if affordable <= 0 {
            break;
        }
        let step = affordable.min(dist.max(1)).min(1000);
        let (next_x, next_y) = if step >= dist {
            (target_x, target_y)
        } else {
            let t = f64::from(step) / f64::from(dist);
            (
                monster.pos_x_milli + (f64::from(dx) * t).round() as i32,
                monster.pos_y_milli + (f64::from(dy) * t).round() as i32,
            )
        };
        let next_tile_x = next_x.div_euclid(1000);
        let next_tile_y = next_y.div_euclid(1000);
        if (next_tile_x != monster.x || next_tile_y != monster.y)
            && blocked(next_tile_x, next_tile_y)
        {
            // Wall slide: a step into a wall keeps the part along it, so a unit
            // that meets a wall corner on a slant works round it instead of
            // stopping dead (the larger component first).
            let along_x = (next_x, monster.pos_y_milli);
            let along_y = (monster.pos_x_milli, next_y);
            let tries = if (next_x - monster.pos_x_milli).abs() >= (next_y - monster.pos_y_milli).abs() {
                [along_x, along_y]
            } else {
                [along_y, along_x]
            };
            if let Some((sx, sy)) = tries.into_iter().find(|&(sx, sy)| {
                (sx, sy) != (monster.pos_x_milli, monster.pos_y_milli) && {
                    let tile = (sx.div_euclid(1000), sy.div_euclid(1000));
                    tile == (monster.x, monster.y) || !blocked(tile.0, tile.1)
                }
            }) {
                monster.pos_x_milli = sx;
                monster.pos_y_milli = sy;
                monster.x = sx.div_euclid(1000);
                monster.y = sy.div_euclid(1000);
            }
            break;
        }
        let used = ((i64::from(step) * 1000) / i64::from(speed_per_sec)).max(1) as u64;
        monster.pos_x_milli = next_x;
        monster.pos_y_milli = next_y;
        monster.x = next_tile_x;
        monster.y = next_tile_y;
        remaining = remaining.saturating_sub(used.min(remaining));
        if step >= dist || step < 1000 {
            break;
        }
    }
}

/// Body radius in thousandths of a tile, and push weight, for monster-to-monster
/// collision. Sized to each model's footprint.
fn monster_body(kind: MonsterKind) -> (i32, i32) {
    match kind {
        MonsterKind::Dog => (420, 1),
        MonsterKind::Flying => (600, 1),
        MonsterKind::Heavy => (780, 3),
    }
}

#[cfg(test)]
thread_local! { static TRACE_ID: std::cell::Cell<u64> = const { std::cell::Cell::new(0) }; }
#[cfg(test)]
fn trace(id: u64, what: std::fmt::Arguments) {
    if TRACE_ID.with(|t| t.get()) == id {
        eprintln!("TRACE #{id} {what}");
    }
}
#[cfg(not(test))]
fn trace(_: u64, _: std::fmt::Arguments) {}

/// Where every living monster stood at the start of a movement tick, bucketed by
/// tile, so a step can tell whether it would press into another body.
#[derive(Clone, Copy)]
struct CrowdBody {
    id: u64,
    x: i32,
    y: i32,
    /// Its own walking step last tick.
    vx: i32,
    vy: i32,
    radius: i32,
    air: bool,
    resting: bool,
    goal: (i32, i32),
}

struct CrowdSnapshot {
    /// Per tile: id, where the body is heading this tick (position plus its
    /// last displacement), radius, flying, resting, its goal tile.
    buckets: BTreeMap<(i32, i32), Vec<CrowdBody>>,
}

impl CrowdSnapshot {
    fn new(monsters: &[ActivityMonster], motion: &BTreeMap<u64, (i32, i32)>) -> Self {
        let mut buckets: BTreeMap<(i32, i32), Vec<CrowdBody>> = BTreeMap::new();
        for m in monsters.iter().filter(|m| m.hp > 0 && m.owner_id != "developer-showcase") {
            let (vx, vy) = motion.get(&m.id).copied().unwrap_or((0, 0));
            buckets
                .entry((m.pos_x_milli.div_euclid(1000), m.pos_y_milli.div_euclid(1000)))
                .or_default()
                .push(CrowdBody {
                    id: m.id,
                    x: m.pos_x_milli,
                    y: m.pos_y_milli,
                    vx,
                    vy,
                    radius: monster_body(m.kind).0,
                    air: m.kind == MonsterKind::Flying,
                    // Idle. (A body waiting in a queue is not idle: its queue-mates
                    // must not shoulder into it.)
                    resting: matches!(m.stance, MonsterStance::Stop | MonsterStance::Hold) && m.route.is_empty(),
                    goal: (m.target_x, m.target_y),
                });
        }
        Self { buckets }
    }

    /// The body a step from `from` to `to` would press into, closer than before.
    /// A body heading for the same goal blocks at contact, measured to where it
    /// is heading: units queue behind each other instead of crushing the pack.
    /// An idle body, or one bound elsewhere, blocks only inside 85%, so the
    /// mover shoulders it aside (separation slides it), as RTS units make way.
    /// Returns where it is and whether it is queued for the same goal.
    fn blocker(&self, id: u64, kind: MonsterKind, goal: (i32, i32), from: (i32, i32), to: (i32, i32)) -> Option<(i32, i32, bool)> {
        let (ra, air) = (monster_body(kind).0, kind == MonsterKind::Flying);
        let (tx, ty) = (to.0.div_euclid(1000), to.1.div_euclid(1000));
        // The most restrictive body wins: a unit queued behind its own kind of
        // order never steps, even when another, yielding body is also near.
        let mut found = None;
        for bx in tx - 2..=tx + 2 {
            for by in ty - 2..=ty + 2 {
                let Some(list) = self.buckets.get(&(bx, by)) else { continue };
                for body in list {
                    let CrowdBody { id: other, x, y, vx, vy, radius: rb, air: other_air, resting, goal: other_goal } = *body;
                    if other == id || other_air != air {
                        continue;
                    }
                    // A body walking away from the mover (a moving queue) is
                    // measured where it will be; any other body where it is.
                    let away = i64::from(vx) * i64::from(x - from.0) + i64::from(vy) * i64::from(y - from.1) > 0;
                    let (x, y) = if away { (x + vx, y + vy) } else { (x, y) };
                    // A group-mate bound for the same spot is only queued behind
                    // when it is nearer that spot: a strict order, so the front
                    // unit always walks and the rest follow (no side-by-side
                    // deadlock when a whole selection starts at once). One
                    // farther back is left to separation; it will follow.
                    let goal_milli = (goal.0 * 1000 + 500, goal.1 * 1000 + 500);
                    let to_goal = |px: i32, py: i32| i64::from(px - goal_milli.0).pow(2) + i64::from(py - goal_milli.1).pow(2);
                    if !resting && other_goal == goal && to_goal(x, y) >= to_goal(from.0, from.1) {
                        continue;
                    }
                    let yields = resting || other_goal != goal;
                    // Inside the separation slop (90%), so a shouldered body is
                    // pushed aside; a queue stops at contact and is never pushed.
                    let near = if yields { i64::from(ra + rb) * 85 / 100 } else { i64::from(ra + rb) };
                    let d_to = i64::from(x - to.0).pow(2) + i64::from(y - to.1).pow(2);
                    let d_from = i64::from(x - from.0).pow(2) + i64::from(y - from.1).pow(2);
                    if d_to < near * near && d_to < d_from {
                        if !yields {
                            return Some((x, y, true));
                        }
                        found = found.or(Some((x, y, false)));
                    }
                }
            }
        }
        found
    }
}

/// A step that would press into another body is refused; the monster slides
/// along that body instead (RTS-style queueing and flowing round), so a pack
/// pressing on a wall or a busy goal does not crush itself together.
fn avoid_crowd(
    monster: &mut ActivityMonster,
    crowd: &CrowdSnapshot,
    before: (i32, i32),
    goal: (i32, i32),
    blocked: impl Fn(i32, i32) -> bool,
) {
    let after = (monster.pos_x_milli, monster.pos_y_milli);
    if after == before {
        return;
    }
    let Some((ox, oy, queued)) = crowd.blocker(monster.id, monster.kind, (monster.target_x, monster.target_y), before, after) else { return };
    trace(monster.id, format_args!("  blocked by ({ox},{oy}) queued={queued}"));
    let other = (ox, oy);
    let step = f64::from(after.0 - before.0).hypot(f64::from(after.1 - before.1));
    // Tangent to the blocking body, on the side that still heads for the goal.
    let (nx, ny) = (f64::from(before.0 - other.0), f64::from(before.1 - other.1));
    let len = nx.hypot(ny).max(1.0);
    let (tx, ty) = (-ny / len, nx / len);
    let (gx, gy) = (f64::from(goal.0 - before.0), f64::from(goal.1 - before.1));
    let side = if tx * gx + ty * gy > 0.0 {
        1.0
    } else if tx * gx + ty * gy < 0.0 {
        -1.0
    } else if monster.id % 2 == 0 {
        1.0
    } else {
        -1.0
    };
    let slide = (
        before.0 + (tx * side * step).round() as i32,
        before.1 + (ty * side * step).round() as i32,
    );
    let tile = (slide.0.div_euclid(1000), slide.1.div_euclid(1000));
    let before_tile = (before.0.div_euclid(1000), before.1.div_euclid(1000));
    // Only a slide that really gains ground counts; a body pressed on a wall
    // or the BuildUp rim waits there instead of shuffling round it forever.
    let gain = gx.hypot(gy) - f64::from(goal.0 - slide.0).hypot(f64::from(goal.1 - slide.1));
    // Behind a unit bound for the same goal it waits in the queue; it only
    // flows round bodies that are idle or bound elsewhere.
    let next = if !queued
        && gain >= step * 0.3
        && crowd.blocker(monster.id, monster.kind, (monster.target_x, monster.target_y), before, slide).is_none()
        && (tile == before_tile || !blocked(tile.0, tile.1))
    {
        slide
    } else {
        before
    };
    monster.pos_x_milli = next.0;
    monster.pos_y_milli = next.1;
    monster.x = next.0.div_euclid(1000);
    monster.y = next.1.div_euclid(1000);
}

/// Monster-to-monster collision: overlapping bodies push apart, so packs spread
/// out instead of stacking on one tile. Flyers only collide with flyers. The
/// developer showcase's scripted monsters are left alone.
///
/// Why on the server (Client-Trusted Architecture): monster movement is already
/// the server's autonomous simulation and every client must see the same
/// positions; a client-only push would split positions between players. Cost: a
/// tile bucket hash and a few neighbour checks per living monster per tick,
/// O(n) for spread-out packs; step avoidance (`CrowdSnapshot`) costs the same again.
fn separate_monsters(
    monsters: &mut [ActivityMonster],
    walking: &BTreeMap<u64, (i32, i32)>,
    blocked: impl Fn(&ActivityMonster, i32, i32) -> bool,
) {
    const REACH: i32 = 2; // tiles: two heavy radii are under 2 tiles
    const MAX_PUSH: i32 = 60; // milli-tiles per tick (3.6 tiles/s at 60 Hz)
    const SLOP: i64 = 90; // percent of the two radii left alone
    let alive: Vec<usize> = (0..monsters.len())
        .filter(|&i| monsters[i].hp > 0 && monsters[i].owner_id != "developer-showcase")
        .collect();
    if alive.len() < 2 {
        return;
    }
    let mut buckets: BTreeMap<(i32, i32), Vec<usize>> = BTreeMap::new();
    for &i in &alive {
        let m = &monsters[i];
        buckets
            .entry((m.pos_x_milli.div_euclid(1000), m.pos_y_milli.div_euclid(1000)))
            .or_default()
            .push(i);
    }
    let mut push: BTreeMap<usize, (i64, i64)> = BTreeMap::new();
    // RTS crowd arrival: a unit on a move order that bumps into a resting unit
    // lying closer to its goal has arrived, so a pack sent to one tile fills in
    // around it instead of every body pressing into the middle.
    let mut arrived: Vec<usize> = Vec::new();
    let mover = |m: &ActivityMonster| m.stance == MonsterStance::Move && m.stop_on_arrival && m.route.is_empty();
    let resting = |m: &ActivityMonster| matches!(m.stance, MonsterStance::Stop | MonsterStance::Hold) && m.route.is_empty();
    // `b` has already arrived where `a` is going (within a tile: group-mates
    // in formation have neighbouring destinations).
    let arrived_there = |a: &ActivityMonster, b: &ActivityMonster| {
        b.arrived_at.is_some_and(|(gx, gy)| (gx - a.target_x).abs().max((gy - a.target_y).abs()) <= 1)
    };
    let goal_d2 = |m: &ActivityMonster, x: i32, y: i32| {
        let gx = i64::from(m.target_x) * 1000 + 500 - i64::from(x);
        let gy = i64::from(m.target_y) * 1000 + 500 - i64::from(y);
        gx * gx + gy * gy
    };
    // Contact only counts as arrival inside the disc the group sharing that
    // destination needs; farther out (the tip of a queue that reached the
    // pack from one side) the unit keeps walking round to fill it in.
    let mut sharing: BTreeMap<(i32, i32), usize> = BTreeMap::new();
    for &i in &alive {
        let m = &monsters[i];
        if mover(m) {
            *sharing.entry((m.target_x, m.target_y)).or_default() += 1;
        } else if let Some(goal) = m.arrived_at.filter(|_| resting(m)) {
            *sharing.entry(goal).or_default() += 1;
        }
    }
    let within_pack = |m: &ActivityMonster| {
        let n = sharing.get(&(m.target_x, m.target_y)).copied().unwrap_or(1).max(1) as f64;
        let r = f64::from(monster_body(m.kind).0);
        let reach = (2.0 * r * 0.55 * n.sqrt() + r).max(1500.0) as i64;
        goal_d2(m, m.pos_x_milli, m.pos_y_milli) <= reach * reach
    };
    for &i in &alive {
        let a = &monsters[i];
        let (ax, ay) = (a.pos_x_milli, a.pos_y_milli);
        let (ra, wa) = monster_body(a.kind);
        let air_a = a.kind == MonsterKind::Flying;
        let (tx, ty) = (ax.div_euclid(1000), ay.div_euclid(1000));
        for bx in tx - REACH..=tx + REACH {
            for by in ty - REACH..=ty + REACH {
                let Some(list) = buckets.get(&(bx, by)) else { continue };
                for &j in list {
                    if j <= i {
                        continue;
                    }
                    let b = &monsters[j];
                    if (b.kind == MonsterKind::Flying) != air_a {
                        continue;
                    }
                    let (rb, wb) = monster_body(b.kind);
                    let min = i64::from(ra + rb);
                    let mut dx = i64::from(b.pos_x_milli - ax);
                    let mut dy = i64::from(b.pos_y_milli - ay);
                    let d2 = dx * dx + dy * dy;
                    if d2 >= min * min {
                        continue;
                    }
                    let mut dist = (d2 as f64).sqrt() as i64;
                    if dist == 0 {
                        // Stacked exactly: split along a fixed direction per pair.
                        let angle = ((a.id.wrapping_mul(2_654_435_761) ^ b.id) % 360) as f64 * std::f64::consts::PI / 180.0;
                        dx = (angle.cos() * 1000.0) as i64;
                        dy = (angle.sin() * 1000.0) as i64;
                        dist = 1000;
                    }
                    if mover(a) && resting(b) && arrived_there(a, b) && within_pack(a) && goal_d2(a, b.pos_x_milli, b.pos_y_milli) < goal_d2(a, ax, ay) {
                        arrived.push(i);
                    }
                    if mover(b) && resting(a) && arrived_there(b, a) && within_pack(b) && goal_d2(b, ax, ay) < goal_d2(b, b.pos_x_milli, b.pos_y_milli) {
                        arrived.push(j);
                    }
                    // Slop: bodies touching within 10% are left alone. Pushing
                    // them apart every tick only to have them step back into
                    // the gap is what makes a crowd jitter.
                    let gap = (d2 as f64).sqrt() as i64;
                    if gap >= min * SLOP / 100 {
                        continue;
                    }
                    // Resolve half the way to 95% of the radii per tick, shared by weight.
                    let overlap = (min * 95 / 100 - gap).max(1) / 2;
                    // A body standing still makes way for one walking through;
                    // otherwise the push is shared by weight.
                    let (wa, wb) = match (walking.contains_key(&a.id), walking.contains_key(&b.id)) {
                        (true, false) => (1, 0),
                        (false, true) => (0, 1),
                        _ => (wa, wb),
                    };
                    let total = i64::from(wa + wb);
                    let share_a = overlap * i64::from(wb) / total;
                    let share_b = overlap * i64::from(wa) / total;
                    let ea = push.entry(i).or_insert((0, 0));
                    ea.0 -= dx * share_a / dist;
                    ea.1 -= dy * share_a / dist;
                    let eb = push.entry(j).or_insert((0, 0));
                    eb.0 += dx * share_b / dist;
                    eb.1 += dy * share_b / dist;
                }
            }
        }
    }
    for i in arrived {
        let monster = &mut monsters[i];
        monster.arrived_at = Some((monster.target_x, monster.target_y));
        monster.stop_on_arrival = false;
        monster.stance = MonsterStance::Stop;
        monster.target_x = monster.x;
        monster.target_y = monster.y;
    }
    for (&i, &(px, py)) in &push {
        trace(monsters[i].id, format_args!("  separation push ({px},{py})"));
    }
    for (i, (px, py)) in push {
        let cap = |v: i64| v.clamp(-i64::from(MAX_PUSH), i64::from(MAX_PUSH)) as i32;
        let (px, py) = (cap(px), cap(py));
        let monster = &monsters[i];
        let old_tile = (monster.x, monster.y);
        let mut moved = None;
        for (sx, sy) in [(px, py), (px, 0), (0, py)] {
            if sx == 0 && sy == 0 {
                continue;
            }
            let nx = monster.pos_x_milli + sx;
            let ny = monster.pos_y_milli + sy;
            let tile = (nx.div_euclid(1000), ny.div_euclid(1000));
            if tile == old_tile || !blocked(monster, tile.0, tile.1) {
                moved = Some((nx, ny, tile));
                break;
            }
        }
        let Some((nx, ny, tile)) = moved else { continue };
        let monster = &mut monsters[i];
        monster.pos_x_milli = nx;
        monster.pos_y_milli = ny;
        if tile != old_tile {
            monster.x = tile.0;
            monster.y = tile.1;
            // A monster resting on its destination stays where it was nudged
            // instead of walking back into the crowd.
            if monster.route.is_empty() && (monster.target_x, monster.target_y) == old_tile {
                monster.target_x = tile.0;
                monster.target_y = tile.1;
            }
        }
    }
}

impl PlanetDefenseActivity {
    pub fn new() -> Self {
        Self {
            arena_origin: (0, 0),
            elapsed_ms: 0,
            phase: ActivityPhase::GlobalCeasefire,
            ship_hp: SHIP_MAX_HP,
            shop_hp: 1_000,
            shop_destroyed: false,
            ship_damage_by_guardian: BTreeMap::new(),
            supply: 0,
            // The first post-landing package arrives at 09:00.
            next_supply_ms: PREPARE_MS,
            core_extracted: false,
            ship_x: 8,
            ship_y: 8,
            build_half_extent: 10,
            participants: BTreeMap::new(),
            structures: Vec::new(),
            packages: Vec::new(),
            next_structure_id: 1,
            next_package_id: 1,
            guardians: Vec::new(),
            monsters: Vec::new(),
            turret_targets: BTreeMap::new(),
            turret_operators: BTreeMap::new(),
            turret_aim: BTreeMap::new(),
            combatants: Vec::new(),
            crowd_motion: BTreeMap::new(),
            next_monster_id: 1,
            next_monster_spawn: [PREPARE_MS; 3],
            fire_zones: Vec::new(),
            next_fire_id: 1,
            cleanup_at_ms: 0,
            structures_cleanup_at_ms: 0,
            printer: PrinterState::default(),
            printed: Vec::new(),
            healing: BTreeMap::new(),
            pending_heals: Vec::new(),
            pending_player_damage: Vec::new(),
            released_suppressions: Vec::new(),
            guardian_respawns: BTreeMap::new(),
            pending_guardian_revives: Vec::new(),
            offline_since_ms: BTreeMap::new(),
            engineer_kill_count: 0,
            developer_build_mode: false,
            developer_showcase_respawns: BTreeMap::new(),
            eligible: Vec::new(),
            critical_rng: 1,
            settled: false,
        }
    }

    pub fn phase(&self) -> ActivityPhase {
        self.phase
    }

    /// The next documented clock boundary, and the name shown by the dev tool.
    /// Guardian victory and free-for-all are endings, so they have no button target.
    pub fn next_scheduled_boundary(&self) -> Option<(u64, &'static str)> {
        let phase = if self.phase == ActivityPhase::GlobalCeasefire && self.elapsed_ms >= PREPARE_MS
        {
            ActivityPhase::BuildUp
        } else {
            self.phase
        };
        match phase {
            ActivityPhase::GlobalCeasefire => Some((PREPARE_MS, "phase.buildUp")),
            ActivityPhase::BuildUp => Some((BUILD_UP_END_MS, "phase.assault")),
            ActivityPhase::Extraction => Some((ACTIVITY_END_MS, "phase.resolution")),
            ActivityPhase::InvaderVictory => Some((GUARDIAN_RETURN_MS, "phase.freeForAll")),
            ActivityPhase::GuardianVictory | ActivityPhase::FreeForAll => None,
        }
    }

    /// Moves production cursors up to `elapsed_ms` so a dev skip changes the
    /// phase without replaying every missed spawn, package, bite, or heal.
    pub fn prepare_time_skip(&mut self, elapsed_ms: u64) {
        if elapsed_ms <= self.elapsed_ms {
            return;
        }
        for slot in &mut self.next_monster_spawn {
            if *slot < elapsed_ms {
                *slot = elapsed_ms;
            }
        }
        if self.next_supply_ms < elapsed_ms {
            self.next_supply_ms = elapsed_ms;
        }
        for monster in &mut self.monsters {
            monster.last_step_ms = elapsed_ms;
            monster.last_area_attack_ms = elapsed_ms;
            monster.last_ship_attack_ms = elapsed_ms;
            monster.last_skill_ms = elapsed_ms;
            if monster.bite_started_at_ms > 0 && monster.bite_started_at_ms < elapsed_ms {
                monster.bite_started_at_ms = elapsed_ms;
            }
            if monster.next_bite_ms > 0 && monster.next_bite_ms < elapsed_ms {
                monster.next_bite_ms = elapsed_ms;
            }
            if monster.route_hold_until_ms < elapsed_ms {
                monster.route_hold_until_ms = 0;
            }
        }
        for effect in self.healing.values_mut() {
            if effect.next_tick_ms < elapsed_ms {
                effect.next_tick_ms = elapsed_ms;
            }
        }
    }

    /// Advances a full-period hundred-step sequence. It preserves the stated
    /// five percent frequency across every 100 technician shots while the
    /// offset is activity-local and independent of client timing.
    fn technician_critical(&mut self) -> bool {
        self.critical_rng = self.critical_rng.wrapping_add(37);
        self.critical_rng % 100 < 5
    }

    pub fn elapsed_ms(&self) -> u64 {
        self.elapsed_ms
    }

    pub fn ship_hp(&self) -> i32 {
        self.ship_hp
    }

    pub fn supply(&self) -> u32 {
        self.supply
    }

    pub fn core_extracted(&self) -> bool {
        self.core_extracted
    }

    pub fn ship_position(&self) -> (i32, i32) {
        (self.ship_x, self.ship_y)
    }

    pub fn is_guardian(&self, player_id: &str) -> bool {
        self.guardians
            .iter()
            .any(|guardian| guardian.player_id == player_id)
    }

    pub fn guardian_ids(&self) -> Vec<String> {
        self.guardians
            .iter()
            .map(|guardian| guardian.player_id.clone())
            .collect()
    }

    /// Tile where that faction's monsters appear. Flying and the shared human
    /// pad stay at the northwest corner; heavy and dog pads sit outside the
    /// construction square so BuildUp cannot spawn them inside it.
    pub fn monster_pad(&self, kind: MonsterKind) -> (i32, i32) {
        match kind {
            MonsterKind::Flying => (self.arena_origin.0 + 2, self.arena_origin.1 + 2),
            MonsterKind::Heavy => (
                self.ship_x + self.build_half_extent + 3,
                self.ship_y + self.build_half_extent + 3,
            ),
            MonsterKind::Dog => (
                self.arena_origin.0 + 2,
                self.ship_y + self.build_half_extent + 3,
            ),
        }
    }

    /// One tile east of the guardian's own spawn pad, so the character stands
    /// beside the portal without blocking the exit. A player who owns several
    /// factions uses the first assigned pad.
    pub fn guardian_spawn(&self, player_id: &str) -> Option<(i32, i32)> {
        self.guardians
            .iter()
            .find(|guardian| guardian.player_id == player_id)
            .map(|guardian| {
                let (x, y) = self.monster_pad(guardian.kind);
                (x + 1, y)
            })
    }

    pub fn participant_ids(&self) -> Vec<String> {
        self.participants.keys().cloned().collect()
    }

    pub fn in_immunity_zone(&self, x: f32, y: f32) -> bool {
        let half = self.build_half_extent + 14;
        (x - self.ship_x as f32 - 0.5).abs() <= half as f32
            && (y - self.ship_y as f32 - 0.5).abs() <= half as f32
    }

    /// Returns true when a projectile segment touches the closed immunity
    /// square. This is a slab intersection rather than target-only checking,
    /// so a shot cannot cross the protected construction zone and hit a
    /// player on its far side.
    pub fn segment_touches_immunity_zone(&self, x0: f32, y0: f32, x1: f32, y1: f32) -> bool {
        let half = (self.build_half_extent + 14) as f32;
        let center_x = self.ship_x as f32 + 0.5;
        let center_y = self.ship_y as f32 + 0.5;
        let min_x = center_x - half;
        let max_x = center_x + half;
        let min_y = center_y - half;
        let max_y = center_y + half;
        let dx = x1 - x0;
        let dy = y1 - y0;
        let mut enter = 0.0_f32;
        let mut exit = 1.0_f32;
        for (origin, delta, min, max) in [(x0, dx, min_x, max_x), (y0, dy, min_y, max_y)] {
            if delta.abs() < f32::EPSILON {
                if origin < min || origin > max {
                    return false;
                }
                continue;
            }
            let first = (min - origin) / delta;
            let second = (max - origin) / delta;
            enter = enter.max(first.min(second));
            exit = exit.min(first.max(second));
            if enter > exit {
                return false;
            }
        }
        exit >= 0.0 && enter <= 1.0
    }

    pub fn monster_count(&self) -> usize {
        self.monsters.len()
    }

    pub fn view(&self) -> ActivityView {
        ActivityView {
            turret_targets: self.turret_targets.clone(),
            turret_operators: self.turret_operators.clone(),
            turret_aim: self.turret_aim.clone(),
            phase: self.phase,
            elapsed_ms: self.elapsed_ms,
            ship_hp: self.ship_hp,
            shop_hp: self.shop_hp,
            shop_destroyed: self.shop_destroyed,
            supply: self.supply,
            construction_allowed: self.construction_allowed(),
            monsters_range_limited: self.monsters_range_limited(),
            core_extracted: self.core_extracted,
            ship_x: self.ship_x,
            ship_y: self.ship_y,
            build_half_extent: self.build_half_extent,
            structures: self.structures.clone(),
            supply_packages: self.packages.clone(),
            guardians: self.guardians.clone(),
            monsters: self.monsters.clone(),
            player_max_hp: self.player_max_hp_map(),
            fire_zones: self.fire_zones.clone(),
            printer: self.printer.clone(),
            engineer_kill_count: self.engineer_kill_count,
        }
    }

    /// Life cap used by the overhead bars. An unassigned guardian still has the
    /// 1,000 HP granted on teleport; choosing a profession replaces that cap.
    pub fn player_max_hp_of(&self, player_id: &str) -> i32 {
        let profession = self.player_view(player_id).profession;
        if self.is_guardian(player_id) && profession == Profession::Unassigned {
            1_000
        } else if profession == Profession::Heavy {
            200
        } else {
            100
        }
    }

    fn player_max_hp_map(&self) -> BTreeMap<String, i32> {
        let mut ids: BTreeSet<String> = self.participants.keys().cloned().collect();
        for guardian in &self.guardians {
            ids.insert(guardian.player_id.clone());
        }
        ids.into_iter()
            .map(|id| {
                let max_hp = self.player_max_hp_of(&id);
                (id, max_hp)
            })
            .collect()
    }

    pub fn player_view(&self, player_id: &str) -> ActivityParticipant {
        self.participants
            .get(player_id)
            .cloned()
            .unwrap_or(ActivityParticipant {
                profession: Profession::Unassigned,
                chosen_at_ms: 0,
                build_contribution: 0,
                repair_contribution: 0,
                healing_contribution: 0,
                kill_gold: 0,
                last_burst_heal_ms: 0,
                last_profession_attack_ms: 0,
            })
    }

    pub fn configure_ship(&mut self, map_width: i32, map_height: i32, active_players: usize) {
        self.ship_x = (map_width / 2).max(2);
        self.ship_y = (map_height / 2).max(2);
        self.lock_build_extent(active_players);
    }

    /// `place_ship` inside a sub-rectangle of a larger map (baked worlds keep
    /// the activity in the arena around the respawn point).
    pub fn place_ship_in(
        &mut self,
        origin: (i32, i32),
        arena_width: i32,
        arena_height: i32,
        active_players: usize,
        seed: u64,
        is_clear: impl Fn(i32, i32) -> bool,
    ) {
        let (ox, oy) = origin;
        self.place_ship(arena_width, arena_height, active_players, seed, |x, y| {
            is_clear(x + ox, y + oy)
        });
        self.ship_x += ox;
        self.ship_y += oy;
        self.arena_origin = origin;
    }

    /// Lands the ship on a random tile whose whole 3x3 footprint is open,
    /// walkable ground (`is_clear` rejects walls, water, shops and blocking
    /// cells). Candidates keep the construction zone and the monster pads on
    /// the map when it is large enough. If no random sample fits, the nearest
    /// clear tile to the centre is used, and the centre only as a last resort.
    pub fn place_ship(
        &mut self,
        map_width: i32,
        map_height: i32,
        active_players: usize,
        seed: u64,
        is_clear: impl Fn(i32, i32) -> bool,
    ) {
        self.configure_ship(map_width, map_height, active_players);
        let footprint_clear = |x: i32, y: i32| {
            (-1..=1).all(|dy| (-1..=1).all(|dx| is_clear(x + dx, y + dy)))
        };
        let preferred = self.build_half_extent + 4;
        let margin = if map_width > preferred * 2 + 4 && map_height > preferred * 2 + 4 {
            preferred
        } else {
            3
        };
        let (low_x, high_x) = (margin, map_width - 1 - margin);
        let (low_y, high_y) = (margin, map_height - 1 - margin);
        if low_x <= high_x && low_y <= high_y {
            let mut state = seed | 1;
            let mut next = |span: i32| {
                // xorshift64*: small, deterministic for a given seed.
                state ^= state >> 12;
                state ^= state << 25;
                state ^= state >> 27;
                ((state.wrapping_mul(0x2545_F491_4F6C_DD1D) >> 33) % span.max(1) as u64) as i32
            };
            for _ in 0..600 {
                let x = low_x + next(high_x - low_x + 1);
                let y = low_y + next(high_y - low_y + 1);
                if footprint_clear(x, y) {
                    self.ship_x = x;
                    self.ship_y = y;
                    return;
                }
            }
        }
        let (center_x, center_y) = (self.ship_x, self.ship_y);
        for radius in 1..map_width.max(map_height) {
            for dy in -radius..=radius {
                for dx in -radius..=radius {
                    if dx.abs() != radius && dy.abs() != radius {
                        continue;
                    }
                    let (x, y) = (center_x + dx, center_y + dy);
                    if x > 1 && y > 1 && x < map_width - 2 && y < map_height - 2 && footprint_clear(x, y) {
                        self.ship_x = x;
                        self.ship_y = y;
                        return;
                    }
                }
            }
        }
    }

    /// The 10:00 player count fixes the final size of the construction zone.
    /// Position is deliberately not touched here: only the service footprint
    /// expands or contracts, never the landed ship or existing structures.
    pub fn lock_build_extent(&mut self, active_players: usize) {
        self.build_half_extent = match active_players {
            0..=50 => 10,
            51..=150 => 14,
            151..=300 => 18,
            _ => 22,
        };
    }

    pub fn assign_guardians(&mut self, candidates: Vec<String>) {
        self.eligible = candidates.clone();
        self.guardians.clear();
        for (index, kind) in [MonsterKind::Flying, MonsterKind::Heavy, MonsterKind::Dog]
            .iter()
            .enumerate()
        {
            if candidates.is_empty() {
                break;
            }
            self.guardians.push(GuardianAssignment {
                kind: *kind,
                player_id: candidates[index % candidates.len()].clone(),
            });
        }
    }

    /// Local-development shortcut: replace the normal profession cooldown
    /// without changing the activity's phase rules.
    pub fn developer_choose_profession(
        &mut self,
        player_id: &str,
        profession: Profession,
    ) -> Result<(), &'static str> {
        if !self.construction_allowed() {
            return Err("activity_not_active");
        }
        let player =
            self.participants
                .entry(player_id.to_string())
                .or_insert(ActivityParticipant {
                    profession: Profession::Unassigned,
                    chosen_at_ms: 0,
                    build_contribution: 0,
                    repair_contribution: 0,
                    healing_contribution: 0,
                    kill_gold: 0,
                    last_burst_heal_ms: 0,
                    last_profession_attack_ms: 0,
                });
        player.profession = profession;
        player.chosen_at_ms = self.elapsed_ms;
        player.last_profession_attack_ms = 0;
        Ok(())
    }

    pub fn developer_enter_engineer(&mut self, player_id: &str) {
        self.guardians
            .retain(|guardian| guardian.player_id != player_id);
        let _ = self.developer_choose_profession(player_id, Profession::Engineer);
    }

    /// Local-development shortcut: makes every construction blueprint available
    /// without faking monster kills or changing the normal release rules.
    pub fn developer_unlock_all_blueprints(&mut self) -> Result<(), &'static str> {
        if !self.construction_allowed() {
            return Err("activity_not_active");
        }
        self.engineer_kill_count = 300;
        self.developer_build_mode = true;
        Ok(())
    }

    /// Enables unrestricted construction for the local development server.
    /// Release activity instances retain the normal engineer and kill gates.
    pub fn enable_developer_build_mode(&mut self) {
        self.developer_build_mode = true;
    }

    const SHOWCASE_CIWS_OFFSET: (i32, i32) = (5, 9);

    /// Local-dev sessions enter as a human engineer, so the normal guardian
    /// assignment has no owner and naturally produces an empty monster list.
    /// Seed one stationary instance of each faction near the landed ship so
    /// art, target acquisition and combat can be exercised from the canonical
    /// DevTools launch. This is strictly gated by developer_build_mode and is
    /// never called by a release activity.
    pub fn developer_seed_monster_showcase(&mut self) {
        if !self.developer_build_mode
            || self
                .monsters
                .iter()
                .any(|monster| monster.owner_id == "developer-showcase")
        {
            return;
        }
        let (cx, cy) = Self::SHOWCASE_CIWS_OFFSET;
        let mut stations = vec![];
        for (dx, dy) in [(0, -8), (8, 0), (0, 8), (-8, 0)] {
            stations.push((
                MonsterKind::Flying,
                self.ship_x + cx + dx,
                self.ship_y + cy + dy,
            ));
        }
        stations.push((MonsterKind::Heavy, self.ship_x + 6, self.ship_y + 4));
        stations.push((MonsterKind::Dog, self.ship_x - 6, self.ship_y + 4));
        for (kind, x, y) in stations {
            let id = self.next_monster_id;
            self.next_monster_id = self.next_monster_id.saturating_add(1);
            self.monsters.push(ActivityMonster {
                id,
                kind,
                owner_id: "developer-showcase".to_string(),
                hp: kind.hp(),
                x,
                y,
                pos_x_milli: x.saturating_mul(1000).saturating_add(500),
                pos_y_milli: y.saturating_mul(1000).saturating_add(500),
                target_x: x,
                target_y: y,
                route: Self::showcase_patrol(kind, x, y),
                route_index: 0,
                route_direction: 1,
                route_hold_until_ms: 0,
                attack_area: None,
                last_area_attack_ms: self.elapsed_ms,
                suppressed_target: String::new(),
                controls_suppression: false,
                last_step_ms: self.elapsed_ms,
                bite_started_at_ms: 0,
                next_bite_ms: 0,
                last_ship_attack_ms: self.elapsed_ms,
                last_skill_ms: self.elapsed_ms,
                stance: MonsterStance::Hold,
                attack_player_id: String::new(),
                attack_structure_id: 0,
                attack_move_x: x,
                attack_move_y: y,
                stop_on_arrival: false,
                one_way_route: false,
                arrived_at: None,
                rally: None,
            });
        }
    }

    pub fn developer_seed_structure_showcase(&mut self, clear: impl Fn(i32, i32) -> bool) {
        if !self.developer_build_mode {
            return;
        }
        use StructureKind::*;
        // Each pair has its own approach from the central base. Put blueprints to
        // the side or behind the gun so they never occupy its firing lane.
        for (kind, blueprint, finished) in [
            (Wall, (-15, -14), (-15, -8)),
            (Wire, (17, -14), (17, -8)),
            (AntiAirGun, (-12, -1), (-5, 0)),
            (MachineGun, (-3, 16), (-3, 10)),
            (CloseDefenseGun, (6, 16), Self::SHOWCASE_CIWS_OFFSET),
            (ArmorPiercingCannon, (17, 18), (14, 10)),
        ] {
            for ((dx, dy), complete) in [(blueprint, false), (finished, true)] {
                let x = self.ship_x + dx;
                let y = self.ship_y + dy;
                if structure_cells(kind, x, y)
                    .into_iter()
                    .all(|(cx, cy)| clear(cx, cy))
                {
                    let structure =
                        self.insert_blueprint("developer-structure-showcase", kind, x, y, 0, true);
                    if complete {
                        structure.finish_construction();
                    }
                }
            }
        }
    }

    fn showcase_patrol(kind: MonsterKind, x: i32, y: i32) -> Vec<MonsterWaypoint> {
        let stride = match kind {
            MonsterKind::Heavy => -4,
            // Hounds run 2 tiles/s: twice the stride keeps the same 4 s legs.
            MonsterKind::Dog => 8,
            MonsterKind::Flying => return Vec::new(),
        };
        [x, x + stride]
            .into_iter()
            .map(|x| MonsterWaypoint { x, y, hold_ms: 0 })
            .collect()
    }

    fn maintain_developer_monster_showcase(&mut self) {
        if !self.developer_build_mode {
            return;
        }
        for monster in &self.monsters {
            if monster.owner_id == "developer-showcase" && monster.hp <= 0 {
                self.developer_showcase_respawns
                    .entry(monster.id)
                    .or_insert_with(|| self.elapsed_ms.saturating_add(3_000));
            }
        }
        let ready: Vec<u64> = self
            .developer_showcase_respawns
            .iter()
            .filter(|(_, due)| **due <= self.elapsed_ms)
            .map(|(id, _)| *id)
            .collect();
        for id in ready {
            self.developer_showcase_respawns.remove(&id);
            let Some(index) = self.monsters.iter().position(|monster| monster.id == id) else {
                continue;
            };
            let kind = self.monsters[index].kind;
            let (x, y) = (
                self.monsters[index].attack_move_x,
                self.monsters[index].attack_move_y,
            );
            let monster = &mut self.monsters[index];
            if monster.owner_id != "developer-showcase" || monster.hp > 0 {
                continue;
            }
            monster.hp = kind.hp();
            monster.x = x;
            monster.y = y;
            monster.pos_x_milli = x.saturating_mul(1000).saturating_add(500);
            monster.pos_y_milli = y.saturating_mul(1000).saturating_add(500);
            monster.target_x = x;
            monster.target_y = y;
            monster.route = Self::showcase_patrol(kind, x, y);
            monster.route_index = 0;
            monster.route_direction = 1;
            monster.route_hold_until_ms = 0;
            monster.attack_area = None;
            monster.suppressed_target.clear();
            monster.controls_suppression = false;
            monster.stance = MonsterStance::Hold;
            monster.last_step_ms = self.elapsed_ms;
            monster.last_area_attack_ms = self.elapsed_ms;
            monster.last_ship_attack_ms = self.elapsed_ms;
            monster.last_skill_ms = self.elapsed_ms;
        }
    }

    /// Local-development shortcut: own all current guardian slots, or release
    /// them again. Existing controlled monsters follow the temporary owner.
    /// Local-development shortcut for testing Guardian command: one squad of every
    /// faction, owned by `player_id`, on open ground beside that guardian's spawn,
    /// holding position until ordered. Seeds once per owner; gated by
    /// developer_build_mode, so a release activity never calls it.
    pub fn developer_seed_guardian_squad(&mut self, player_id: &str, clear: impl Fn(i32, i32) -> bool) {
        if !self.developer_build_mode
            || self.monsters.iter().any(|monster| monster.owner_id == player_id)
        {
            return;
        }
        let Some((gx, gy)) = self.guardian_spawn(player_id) else {
            return;
        };
        use MonsterKind::*;
        let squad = [Dog, Dog, Dog, Dog, Heavy, Heavy, Flying, Flying];
        // Nearest open tiles first, one tile apart so the squad reads as separate bodies.
        let mut spots: Vec<(i32, i32)> = Vec::new();
        'search: for radius in 2i32..16 {
            for dy in -radius..=radius {
                for dx in -radius..=radius {
                    if dx.abs().max(dy.abs()) != radius {
                        continue;
                    }
                    let (x, y) = (gx + dx, gy + dy);
                    if !clear(x, y) || spots.iter().any(|&(sx, sy)| (sx - x).abs() <= 1 && (sy - y).abs() <= 1) {
                        continue;
                    }
                    spots.push((x, y));
                    if spots.len() == squad.len() {
                        break 'search;
                    }
                }
            }
        }
        for (kind, (x, y)) in squad.into_iter().zip(spots) {
            let id = self.next_monster_id;
            self.next_monster_id = self.next_monster_id.saturating_add(1);
            self.monsters.push(ActivityMonster {
                id,
                kind,
                owner_id: player_id.to_string(),
                hp: kind.hp(),
                x,
                y,
                pos_x_milli: x.saturating_mul(1000).saturating_add(500),
                pos_y_milli: y.saturating_mul(1000).saturating_add(500),
                target_x: x,
                target_y: y,
                route: Vec::new(),
                route_index: 0,
                route_direction: 1,
                route_hold_until_ms: 0,
                attack_area: None,
                last_area_attack_ms: self.elapsed_ms,
                suppressed_target: String::new(),
                controls_suppression: false,
                last_step_ms: self.elapsed_ms,
                bite_started_at_ms: 0,
                next_bite_ms: 0,
                last_ship_attack_ms: self.elapsed_ms,
                last_skill_ms: self.elapsed_ms,
                stance: MonsterStance::Hold,
                attack_player_id: String::new(),
                attack_structure_id: 0,
                attack_move_x: x,
                attack_move_y: y,
                stop_on_arrival: false,
                one_way_route: false,
                arrived_at: None,
                rally: None,
            });
        }
    }

    pub fn developer_set_guardian(
        &mut self,
        player_id: &str,
        enabled: bool,
    ) -> Result<(), &'static str> {
        if !self.construction_allowed() {
            return Err("activity_not_active");
        }
        if enabled {
            let prior_owners: Vec<String> = self.guardian_ids();
            for guardian in &mut self.guardians {
                guardian.player_id = player_id.to_string();
            }
            for monster in &mut self.monsters {
                if prior_owners.contains(&monster.owner_id) {
                    monster.owner_id = player_id.to_string();
                }
            }
            if !self.eligible.contains(&player_id.to_string()) {
                self.eligible.push(player_id.to_string());
            }
        } else {
            self.guardians
                .retain(|guardian| guardian.player_id != player_id);
            for monster in &mut self.monsters {
                if monster.owner_id == player_id {
                    monster.owner_id.clear();
                }
            }
            self.guardian_respawns.remove(player_id);
        }
        Ok(())
    }

    /// Tracks the document's three-minute reconnect window. A disconnected
    /// participant keeps their activity identity during that period; after it
    /// expires their printer entry and settlement eligibility are removed.
    pub fn reconcile_connections(&mut self, online: &[String]) {
        for id in self.eligible.clone() {
            if online.contains(&id) {
                self.offline_since_ms.remove(&id);
            } else {
                self.offline_since_ms.entry(id).or_insert(self.elapsed_ms);
            }
        }
        let expired: Vec<String> = self
            .offline_since_ms
            .iter()
            .filter(|(id, since)| {
                !online.contains(id)
                    && self.elapsed_ms.saturating_sub(**since) >= RECONNECT_GRACE_MS
            })
            .map(|(id, _)| id.clone())
            .collect();
        if expired.is_empty() {
            return;
        }
        self.eligible.retain(|id| !expired.contains(id));
        self.printer.queue.retain(|id| !expired.contains(id));
        self.printer.batch.retain(|id| !expired.contains(id));
    }

    /// Transfers only guardian slots whose owner has exceeded the reconnect
    /// grace period. This is intentionally separate from the immediate helper
    /// retained for deterministic unit tests and administrative recovery.
    pub fn reassign_expired_guardians(&mut self, online: &[String]) -> Vec<String> {
        let expired: Vec<String> = self
            .guardian_ids()
            .into_iter()
            .filter(|id| !online.contains(id))
            .filter(|id| {
                self.offline_since_ms.get(id).is_some_and(|since| {
                    self.elapsed_ms.saturating_sub(*since) >= RECONNECT_GRACE_MS
                })
            })
            .collect();
        self.reassign_guardian_slots(&expired, online)
    }

    /// Keeps the three monster-control slots usable when their owner leaves
    /// the room. A remaining guardian is preferred; when none remains, an
    /// online participant takes the vacant slot. Existing monsters follow the
    /// slot, so their control never becomes orphaned.
    ///
    /// The returned ids are people who became guardians for the first time
    /// and therefore need the guardian loadout/teleport in `Slice`.
    pub fn reassign_offline_guardians(&mut self, online: &[String]) -> Vec<String> {
        let unavailable: Vec<String> = self
            .guardian_ids()
            .into_iter()
            .filter(|id| !online.contains(id))
            .collect();
        self.reassign_guardian_slots(&unavailable, online)
    }

    fn reassign_guardian_slots(
        &mut self,
        unavailable: &[String],
        online: &[String],
    ) -> Vec<String> {
        if self.guardians.is_empty() || online.is_empty() || unavailable.is_empty() {
            return Vec::new();
        }

        let was_guardian: Vec<String> = self.guardian_ids();
        let preferred = self
            .guardians
            .iter()
            .find(|guardian| online.contains(&guardian.player_id))
            .map(|guardian| guardian.player_id.clone())
            .unwrap_or_else(|| online[0].clone());
        let mut owner_changes = BTreeMap::new();
        for guardian in &mut self.guardians {
            if unavailable.contains(&guardian.player_id) {
                owner_changes.insert(guardian.player_id.clone(), preferred.clone());
                guardian.player_id = preferred.clone();
            }
        }
        for monster in &mut self.monsters {
            if let Some(owner) = owner_changes.get(&monster.owner_id) {
                monster.owner_id = owner.clone();
            }
        }
        for id in owner_changes.keys() {
            self.guardian_respawns.remove(id);
        }
        if !self.eligible.contains(&preferred) {
            self.eligible.push(preferred);
        }
        self.guardian_ids()
            .into_iter()
            .filter(|id| !was_guardian.contains(id))
            .fold(Vec::new(), |mut ids, id| {
                if !ids.contains(&id) {
                    ids.push(id);
                }
                ids
            })
    }

    pub fn command_monsters(
        &mut self,
        player_id: &str,
        ids: &[u64],
        x: i32,
        y: i32,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id {
                clear_monster_motion(monster);
                monster.stance = MonsterStance::Move;
                monster.target_x = x;
                monster.target_y = y;
            }
        }
        Ok(())
    }

    /// RTS move (right-click or M): walk to the point ignoring enemies, then idle there.
    pub fn move_monsters_then_idle(
        &mut self,
        player_id: &str,
        ids: &[u64],
        x: i32,
        y: i32,
    ) -> Result<(), &'static str> {
        self.command_monsters(player_id, ids, x, y)?;
        let picked = |m: &ActivityMonster| ids.contains(&m.id) && m.owner_id == player_id && m.hp > 0;
        // Formation ("magic box"): a compact group clicked to a point outside
        // itself keeps its shape, each unit heading for its own spot, so they
        // don't all queue for one tile and give up behind each other.
        let group: Vec<(i32, i32)> = self.monsters.iter().filter(|m| picked(m)).map(|m| (m.x, m.y)).collect();
        let mut offsets = false;
        let (mut cx, mut cy) = (0, 0);
        if group.len() > 1 {
            let (x0, x1) = (group.iter().map(|p| p.0).min().unwrap(), group.iter().map(|p| p.0).max().unwrap());
            let (y0, y1) = (group.iter().map(|p| p.1).min().unwrap(), group.iter().map(|p| p.1).max().unwrap());
            let compact = x1 - x0 <= 10 && y1 - y0 <= 10;
            let outside = x < x0 - 1 || x > x1 + 1 || y < y0 - 1 || y > y1 + 1;
            offsets = compact && outside;
            let n = group.len() as i32;
            cx = group.iter().map(|p| p.0).sum::<i32>() / n;
            cy = group.iter().map(|p| p.1).sum::<i32>() / n;
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id {
                monster.stop_on_arrival = true;
                if offsets && monster.hp > 0 && (monster.x - cx, monster.y - cy) != (0, 0) {
                    monster.target_x = x + monster.x - cx;
                    monster.target_y = y + monster.y - cy;
                    monster.rally = Some((x, y));
                }
            }
        }
        Ok(())
    }

    /// Shift-queued move: appended after the current move (or queue), walked
    /// once, then the monster idles. A patrol keeps bouncing, with the point added.
    pub fn queue_monster_move(
        &mut self,
        player_id: &str,
        ids: &[u64],
        x: i32,
        y: i32,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        for monster in &mut self.monsters {
            if !ids.contains(&monster.id) || monster.owner_id != player_id || monster.hp <= 0 {
                continue;
            }
            if monster.route.is_empty() {
                let underway = monster.stance == MonsterStance::Move
                    && monster.stop_on_arrival
                    && (monster.target_x, monster.target_y) != (monster.x, monster.y);
                clear_monster_motion(monster);
                monster.one_way_route = true;
                if underway {
                    let (tx, ty) = (monster.target_x, monster.target_y);
                    monster.route.push(MonsterWaypoint { x: tx, y: ty, hold_ms: 0 });
                }
            }
            monster.stance = MonsterStance::Move;
            monster.route.push(MonsterWaypoint { x, y, hold_ms: 0 });
        }
        Ok(())
    }

    /// Patrol (P): back and forth between where the monster stands and the point.
    pub fn patrol_monsters(
        &mut self,
        player_id: &str,
        ids: &[u64],
        x: i32,
        y: i32,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id && monster.hp > 0 {
                clear_monster_motion(monster);
                monster.stance = MonsterStance::Move;
                monster.route.push(MonsterWaypoint { x: monster.x, y: monster.y, hold_ms: 0 });
                monster.route.push(MonsterWaypoint { x, y, hold_ms: 0 });
                monster.route_index = 1;
            }
        }
        Ok(())
    }

    pub fn note_combatants(&mut self, combatants: Vec<(String, i32, i32)>) {
        self.turret_operators.retain(|id, player| {
            self.structures.iter().any(|s| {
                s.id == *id
                    && s.hp > 0
                    && s.complete
                    && combatants
                        .iter()
                        .any(|(p, x, y)| p == player && (x - s.x).abs().max((y - s.y).abs()) <= 4)
            })
        });
        self.retain_turret_aim();
        self.combatants = combatants;
    }

    /// A then left-click. The monster walks to the point and strikes the
    /// nearest non-guardian player that comes within the flying lock range.
    pub fn attack_move_monsters(
        &mut self,
        player_id: &str,
        ids: &[u64],
        x: i32,
        y: i32,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id && monster.hp > 0 {
                clear_monster_motion(monster);
                monster.stance = MonsterStance::AttackMove;
                monster.attack_move_x = x;
                monster.attack_move_y = y;
                monster.target_x = x;
                monster.target_y = y;
            }
        }
        Ok(())
    }

    pub fn attack_player(
        &mut self,
        player_id: &str,
        ids: &[u64],
        target: &str,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        if target.is_empty() || self.is_guardian(target) {
            return Err("guardian_immune");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id && monster.hp > 0 {
                clear_monster_motion(monster);
                monster.stance = MonsterStance::AttackPlayer;
                monster.attack_player_id = target.to_string();
            }
        }
        Ok(())
    }

    pub fn attack_structure(
        &mut self,
        player_id: &str,
        ids: &[u64],
        structure_id: u64,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        if !self
            .structures
            .iter()
            .any(|structure| structure.id == structure_id && structure.hp > 0)
        {
            return Err("unknown_structure");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id && monster.hp > 0 {
                clear_monster_motion(monster);
                monster.stance = MonsterStance::AttackStructure;
                monster.attack_structure_id = structure_id;
            }
        }
        Ok(())
    }

    /// Stop cancels the current order. With nobody nearby the monster stays
    /// put; a non-guardian within the lock range is chased.
    pub fn stop_monsters(&mut self, player_id: &str, ids: &[u64]) -> Result<(), &'static str> {
        self.set_stationary_stance(player_id, ids, MonsterStance::Stop)
    }

    /// Hold stays on the current tile and only strikes an adjacent enemy.
    pub fn hold_monsters(&mut self, player_id: &str, ids: &[u64]) -> Result<(), &'static str> {
        self.set_stationary_stance(player_id, ids, MonsterStance::Hold)
    }

    fn set_stationary_stance(
        &mut self,
        player_id: &str,
        ids: &[u64],
        stance: MonsterStance,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id {
                clear_monster_motion(monster);
                monster.stance = stance;
                monster.target_x = monster.x;
                monster.target_y = monster.y;
            }
        }
        Ok(())
    }

    /// Ctrl-right-click style route editing. Points are retained in shared
    /// state and traversed forward then backward forever, so a route does not
    /// silently turn into a one-way march after its final waypoint.
    pub fn add_monster_waypoint(
        &mut self,
        player_id: &str,
        ids: &[u64],
        x: i32,
        y: i32,
        hold_ms: u64,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id && monster.hp > 0 {
                monster.stance = MonsterStance::Move;
                monster.attack_player_id.clear();
                monster.attack_structure_id = 0;
                monster.attack_area = None;
                monster.route.push(MonsterWaypoint { x, y, hold_ms });
                if monster.route.len() == 1 {
                    monster.route_index = 0;
                    monster.route_direction = 1;
                    monster.route_hold_until_ms = 0;
                }
                monster.attack_area = None;
            }
        }
        Ok(())
    }

    /// Route points are individually editable.  Keeping this in activity
    /// state (rather than changing the local preview only) means every
    /// guardian observes the same path and dwell time.
    pub fn update_monster_waypoint(
        &mut self,
        player_id: &str,
        monster_id: u64,
        waypoint_index: usize,
        x: i32,
        y: i32,
        hold_ms: u64,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        let monster = self
            .monsters
            .iter_mut()
            .find(|monster| monster.id == monster_id && monster.owner_id == player_id)
            .ok_or("monster_control_required")?;
        let point = monster
            .route
            .get_mut(waypoint_index)
            .ok_or("unknown_monster_waypoint")?;
        point.x = x;
        point.y = y;
        point.hold_ms = hold_ms.min(60_000);
        Ok(())
    }

    pub fn remove_monster_waypoint(
        &mut self,
        player_id: &str,
        monster_id: u64,
        waypoint_index: usize,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        let monster = self
            .monsters
            .iter_mut()
            .find(|monster| monster.id == monster_id && monster.owner_id == player_id)
            .ok_or("monster_control_required")?;
        if waypoint_index >= monster.route.len() {
            return Err("unknown_monster_waypoint");
        }
        monster.route.remove(waypoint_index);
        monster.route_index = monster
            .route_index
            .min(monster.route.len().saturating_sub(1));
        monster.route_direction = 1;
        monster.route_hold_until_ms = 0;
        Ok(())
    }

    /// A drag-created square attack area. Area targets take priority over
    /// idle movement and are reacquired each tick, covering structures that
    /// enter the area after the command was issued.
    pub fn set_monster_attack_area(
        &mut self,
        player_id: &str,
        ids: &[u64],
        x: i32,
        y: i32,
        half_extent: i32,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        if half_extent < 1 {
            return Err("invalid_attack_area");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id && monster.hp > 0 {
                clear_monster_motion(monster);
                monster.stance = MonsterStance::Move;
                monster.attack_area = Some(MonsterAttackArea { x, y, half_extent });
                monster.route.clear();
                monster.route_index = 0;
                monster.route_direction = 1;
                monster.route_hold_until_ms = 0;
            }
        }
        Ok(())
    }

    pub fn clear_monster_orders(
        &mut self,
        player_id: &str,
        ids: &[u64],
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        for monster in &mut self.monsters {
            if ids.contains(&monster.id) && monster.owner_id == player_id {
                clear_monster_motion(monster);
                monster.stance = MonsterStance::Move;
                monster.target_x = self.ship_x;
                monster.target_y = self.ship_y;
            }
        }
        Ok(())
    }

    pub fn dog_pounce(
        &mut self,
        player_id: &str,
        monster_id: u64,
        target: &str,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        let target_is_immune =
            self.is_guardian(target) || self.player_view(target).profession == Profession::Heavy;
        let already_controlled = self.monsters.iter().any(|dog| {
            dog.id != monster_id
                && dog.kind == MonsterKind::Dog
                && dog.hp > 0
                && dog.controls_suppression
                && dog.suppressed_target == target
        });
        let monster = self
            .monsters
            .iter_mut()
            .find(|monster| monster.id == monster_id)
            .ok_or("unknown_monster")?;
        if monster.kind != MonsterKind::Dog || monster.owner_id != player_id || monster.hp <= 0 {
            return Err("dog_control_required");
        }
        if monster.suppressed_target.is_empty() {
            monster.suppressed_target = target.to_string();
            // Guardians and Heavy players cannot be knocked down. A second
            // dog also joins as bite-only, matching the specified behaviour.
            monster.controls_suppression = !target_is_immune && !already_controlled;
            monster.bite_started_at_ms = self.elapsed_ms;
            monster.next_bite_ms = self.elapsed_ms.saturating_add(1_000);
        }
        Ok(())
    }

    pub fn dog_controls_target(&self, monster_id: u64, target: &str) -> bool {
        self.monsters.iter().any(|monster| {
            monster.id == monster_id
                && monster.kind == MonsterKind::Dog
                && monster.hp > 0
                && monster.controls_suppression
                && monster.suppressed_target == target
        })
    }

    /// Creates the flying monster's 10-second, 1.5-tile fire patches. The
    /// three centers are the vertices of one fixed equilateral triangle; hit
    /// feedback remains client-trusted just like ordinary projectile impacts.
    pub fn flying_fire(
        &mut self,
        player_id: &str,
        monster_id: u64,
        x: i32,
        y: i32,
    ) -> Result<(), &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        let monster = self
            .monsters
            .iter_mut()
            .find(|monster| monster.id == monster_id && monster.hp > 0)
            .ok_or("unknown_monster")?;
        if monster.kind != MonsterKind::Flying || monster.owner_id != player_id {
            return Err("flying_control_required");
        }
        if self.elapsed_ms.saturating_sub(monster.last_skill_ms) < 15_000 {
            return Err("flying_fire_cooldown");
        }
        monster.last_skill_ms = self.elapsed_ms;
        self.create_flying_fire(x, y);
        Ok(())
    }

    /// Adds the three fixed fire patches after either a player command or
    /// the automatic cooldown release. Keeping this in one path makes their
    /// footprint and expiry identical in both cases.
    fn create_flying_fire(&mut self, x: i32, y: i32) {
        // Side length is two tiles. 1732/1000 is sqrt(3) rounded to the
        // nearest millitile, giving a stable equilateral visual arrangement.
        for (dx, dy) in [(0, -1_155), (-1_000, 577), (1_000, 577)] {
            let id = self.next_fire_id;
            self.next_fire_id = self.next_fire_id.saturating_add(1);
            self.fire_zones.push(FireZone {
                id,
                x_milli: x.saturating_mul(1_000).saturating_add(dx),
                y_milli: y.saturating_mul(1_000).saturating_add(dy),
                expires_at_ms: self.elapsed_ms.saturating_add(10_000),
            });
        }
    }

    /// Applies the green heavy monster's two-ring stomp to one client-reported
    /// victim. Guardians are mutually immune by design.
    pub fn heavy_stomp(
        &mut self,
        player_id: &str,
        monster_id: u64,
        target: &str,
        distance_milli: u32,
    ) -> Result<(), &'static str> {
        if self.is_guardian(target) {
            return Err("guardian_immune");
        }
        let monster = self
            .monsters
            .iter_mut()
            .find(|monster| monster.id == monster_id && monster.hp > 0)
            .ok_or("unknown_monster")?;
        if monster.kind != MonsterKind::Heavy || monster.owner_id != player_id {
            return Err("heavy_control_required");
        }
        if self.elapsed_ms.saturating_sub(monster.last_skill_ms) < 4_000 {
            return Err("heavy_stomp_cooldown");
        }
        let damage = match distance_milli {
            0..=1_000 => 200,
            1_001..=2_000 => 100,
            _ => return Err("stomp_out_of_range"),
        };
        monster.last_skill_ms = self.elapsed_ms;
        self.pending_player_damage
            .push((target.to_string(), damage));
        Ok(())
    }

    /// Fire collision is reported by the trusted presentation client. The
    /// shared activity still serializes the resulting HP change and enforces
    /// the confirmed 20/10 damage values and guardian immunity.
    pub fn fire_damage_player(&mut self, target: &str, amount: i32) -> Result<(), &'static str> {
        if self.fire_zones.is_empty() {
            return Err("no_active_fire");
        }
        if self.is_guardian(target) {
            return Err("guardian_immune");
        }
        if amount != 20 && amount != 10 {
            return Err("invalid_fire_damage");
        }
        self.pending_player_damage
            .push((target.to_string(), amount));
        Ok(())
    }

    pub fn queue_print(&mut self, target_id: &str) -> Result<(), &'static str> {
        if !self.construction_allowed() {
            return Err("printer_locked");
        }
        if !self.participants.contains_key(target_id) {
            return Err("print_ineligible");
        }
        if self.printer.queue.iter().any(|id| id == target_id)
            || self.printer.batch.iter().any(|id| id == target_id)
        {
            return Err("already_printing");
        }
        self.printer.queue.push(target_id.to_string());
        Ok(())
    }

    pub fn start_print(&mut self, player_id: &str) -> Result<(), &'static str> {
        if self.player_view(player_id).profession != Profession::Medic {
            return Err("medic_required");
        }
        if self.printer.completes_at_ms > self.elapsed_ms
            || self.printer.cooldown_until_ms > self.elapsed_ms
        {
            return Err("printer_busy");
        }
        if self.printer.queue.is_empty() {
            return Err("printer_empty");
        }
        self.printer.batch = self
            .printer
            .queue
            .drain(0..self.printer.queue.len().min(15))
            .collect();
        self.printer.completes_at_ms = self.elapsed_ms.saturating_add(15_000);
        Ok(())
    }

    pub fn take_printed(&mut self) -> Vec<String> {
        std::mem::take(&mut self.printed)
    }

    pub fn take_heals(&mut self) -> Vec<(String, i32, String)> {
        std::mem::take(&mut self.pending_heals)
    }

    pub fn record_effective_healing(&mut self, healer_id: &str, amount: u32) {
        if amount == 0 {
            return;
        }
        if let Some(participant) = self.participants.get_mut(healer_id) {
            participant.healing_contribution =
                participant.healing_contribution.saturating_add(amount);
        }
    }

    /// A repeated hit always grants its immediate ten HP and replaces the
    /// source of the non-stacking ten-second regeneration, as specified.
    pub fn medic_heal(&mut self, healer_id: &str, target_id: &str) -> Result<(), &'static str> {
        if !self.construction_allowed() {
            return Err("healing_locked");
        }
        if self.player_view(healer_id).profession != Profession::Medic {
            return Err("medic_required");
        }
        self.pending_heals
            .push((target_id.to_string(), 10, healer_id.to_string()));
        self.healing.insert(
            target_id.to_string(),
            HealOverTime {
                healer_id: healer_id.to_string(),
                expires_at_ms: self.elapsed_ms.saturating_add(10_000),
                next_tick_ms: self.elapsed_ms.saturating_add(1_000),
            },
        );
        Ok(())
    }

    pub fn medic_burst_heal(&mut self, healer_id: &str) -> Result<(), &'static str> {
        if !self.construction_allowed() {
            return Err("healing_locked");
        }
        let player = self
            .participants
            .get_mut(healer_id)
            .ok_or("medic_required")?;
        if player.profession != Profession::Medic {
            return Err("medic_required");
        }
        if self.elapsed_ms.saturating_sub(player.last_burst_heal_ms) < 3_000 {
            return Err("burst_heal_cooldown");
        }
        player.last_burst_heal_ms = self.elapsed_ms;
        Ok(())
    }

    /// Returns players whose controlling dog died.  The room must clear the
    /// corresponding input lock in the player simulation in the same tick.
    pub fn take_player_damage(&mut self) -> Vec<(String, i32)> {
        std::mem::take(&mut self.pending_player_damage)
    }

    pub fn take_released_suppressions(&mut self) -> Vec<String> {
        std::mem::take(&mut self.released_suppressions)
    }

    pub fn guardian_died(&mut self, player_id: &str) {
        if self.is_guardian(player_id) && self.spawning_allowed() {
            self.guardian_respawns.insert(
                player_id.to_string(),
                self.elapsed_ms.saturating_add(60_000),
            );
        }
    }

    pub fn take_guardian_revives(&mut self) -> Vec<String> {
        std::mem::take(&mut self.pending_guardian_revives)
    }

    /// Shared activity damage is intentionally a trusted-client report, but
    /// it still changes exactly one shared monster object so all viewers see
    /// death and dog-control release in the same order.
    pub fn damage_monster(
        &mut self,
        player_id: &str,
        monster_id: u64,
        amount: i32,
    ) -> Result<bool, &'static str> {
        if amount <= 0 {
            return Err("invalid_damage");
        }
        let monster = self
            .monsters
            .iter_mut()
            .find(|monster| monster.id == monster_id)
            .ok_or("unknown_monster")?;
        if monster.hp <= 0 {
            return Err("monster_destroyed");
        }
        monster.hp = monster.hp.saturating_sub(amount).max(0);
        if monster.hp == 0 {
            if monster.controls_suppression && !monster.suppressed_target.is_empty() {
                self.released_suppressions
                    .push(std::mem::take(&mut monster.suppressed_target));
            }
            monster.controls_suppression = false;
            let gold = match monster.kind {
                MonsterKind::Flying | MonsterKind::Dog => 20,
                MonsterKind::Heavy => 60,
            };
            let player =
                self.participants
                    .entry(player_id.to_string())
                    .or_insert(ActivityParticipant {
                        profession: Profession::Unassigned,
                        chosen_at_ms: 0,
                        build_contribution: 0,
                        repair_contribution: 0,
                        healing_contribution: 0,
                        kill_gold: 0,
                        last_burst_heal_ms: 0,
                        last_profession_attack_ms: 0,
                    });
            player.kill_gold = player.kill_gold.saturating_add(gold);
            if player.profession == Profession::Engineer {
                self.engineer_kill_count = self.engineer_kill_count.saturating_add(1);
            }
        }
        Ok(monster.hp == 0)
    }

    /// Applies the bound profession weapon against activity monsters. Hit
    /// choice is trusted-client side, but damage tables, cadence and every
    /// shared HP transition are kept here for deterministic snapshots.
    pub fn profession_attack_monster(
        &mut self,
        player_id: &str,
        monster_id: u64,
    ) -> Result<Vec<(u64, i32)>, &'static str> {
        if !self.spawning_allowed() {
            return Err("monsters_not_active");
        }
        let profession = self.player_view(player_id).profession;
        let (interval_ms, base_damage) = match profession {
            Profession::Medic => (500, 2),
            Profession::Heavy => (250, 0),
            Profession::Technician => (1_000, 250),
            Profession::Engineer => (200, 20),
            Profession::Unassigned => return Err("profession_required"),
        };
        let last_attack = self.player_view(player_id).last_profession_attack_ms;
        if self.elapsed_ms.saturating_sub(last_attack) < interval_ms {
            return Err("profession_weapon_cooldown");
        }
        let (target_x, target_y, target_kind) = self
            .monsters
            .iter()
            .find(|monster| monster.id == monster_id && monster.hp > 0)
            .map(|monster| (monster.x, monster.y, monster.kind))
            .ok_or("unknown_monster")?;
        let technician_multiplier =
            if profession == Profession::Technician && self.technician_critical() {
                3
            } else {
                2
            };
        let impacts: Vec<(u64, i32)> = if profession == Profession::Technician {
            let (x, y) = (target_x, target_y);
            self.monsters
                .iter()
                .filter(|monster| monster.hp > 0)
                .filter_map(|monster| {
                    let distance = (monster.x - x).abs().max((monster.y - y).abs());
                    if distance == 0 {
                        Some((monster.id, 250 * technician_multiplier / 2))
                    } else if distance <= 1 {
                        Some((monster.id, 125 * technician_multiplier / 2))
                    } else {
                        None
                    }
                })
                .collect()
        } else {
            let damage = if profession == Profession::Heavy {
                match target_kind {
                    MonsterKind::Flying => 200,
                    MonsterKind::Heavy => 100,
                    MonsterKind::Dog => 150,
                }
            } else {
                base_damage
            };
            vec![(monster_id, damage)]
        };
        if let Some(player) = self.participants.get_mut(player_id) {
            player.last_profession_attack_ms = self.elapsed_ms;
        }
        for (id, damage) in &impacts {
            let _ = self.damage_monster(player_id, *id, *damage);
        }
        Ok(impacts)
    }

    pub fn damage_structure(
        &mut self,
        structure_id: u64,
        amount: i32,
    ) -> Result<bool, &'static str> {
        if amount <= 0 {
            return Err("invalid_damage");
        }
        let destroyed = {
            let structure = self
                .structures
                .iter_mut()
                .find(|structure| structure.id == structure_id)
                .ok_or("unknown_structure")?;
            if structure.hp <= 0 {
                return Err("structure_destroyed");
            }
            structure.hp = structure.hp.saturating_sub(amount).max(0);
            // An unfinished blueprint loses its currently invested supply in
            // the same proportion as its fixed 200 HP shell.
            if !structure.complete {
                structure.supplied = structure.supplied.saturating_sub(amount as u32);
            }
            structure.hp == 0
        };
        if destroyed {
            self.collapse_unsupported_structures();
        }
        Ok(destroyed)
    }

    pub fn damage_supply_package(
        &mut self,
        package_id: u64,
        amount: i32,
    ) -> Result<bool, &'static str> {
        if amount <= 0 {
            return Err("invalid_damage");
        }
        let package = self
            .packages
            .iter_mut()
            .find(|package| package.id == package_id)
            .ok_or("unknown_supply_package")?;
        if package.hp <= 0 {
            return Err("supply_package_destroyed");
        }
        package.hp = package.hp.saturating_sub(amount).max(0);
        Ok(package.hp == 0)
    }

    pub fn take_rewards(&mut self) -> BTreeMap<String, i32> {
        if self.settled
            || !matches!(
                self.phase,
                ActivityPhase::GuardianVictory | ActivityPhase::FreeForAll
            )
        {
            return BTreeMap::new();
        }
        self.settled = true;
        let guardians: Vec<String> = self
            .guardians
            .iter()
            .map(|guardian| guardian.player_id.clone())
            .fold(Vec::new(), |mut ids, id| {
                if !ids.contains(&id) {
                    ids.push(id);
                }
                ids
            });
        let shop_share = if self.shop_destroyed && !guardians.is_empty() {
            (SHOP_DESTROY_REWARD + guardians.len() as i32 - 1) / guardians.len() as i32
        } else {
            0
        };
        let mut rewards = BTreeMap::new();
        for id in &self.eligible {
            let mut value =
                if self.phase == ActivityPhase::GuardianVictory && guardians.contains(id) {
                    500
                } else if self.phase == ActivityPhase::FreeForAll {
                    100
                } else {
                    0
                };
            let mut contribution = self.ship_damage_by_guardian.get(id).copied().unwrap_or(0) / 10;
            if let Some(participant) = self.participants.get(id) {
                contribution += participant.build_contribution as i32 / 10
                    + participant.repair_contribution as i32 / 20
                    + participant.healing_contribution as i32 / 10
                    + participant.kill_gold;
            }
            // Contribution rows pay their base value; the specification also
            // grants an additional 20% profession contribution.
            value += contribution + contribution / 5;
            if guardians.contains(id) {
                value += shop_share;
            }
            if value > 0 {
                rewards.insert(id.clone(), value);
            }
        }
        rewards
    }

    pub fn choose_profession(
        &mut self,
        player_id: &str,
        profession: Profession,
    ) -> Result<(), &'static str> {
        if !self.construction_allowed() {
            return Err("activity_not_active");
        }
        let player =
            self.participants
                .entry(player_id.to_string())
                .or_insert(ActivityParticipant {
                    profession: Profession::Unassigned,
                    chosen_at_ms: 0,
                    build_contribution: 0,
                    repair_contribution: 0,
                    healing_contribution: 0,
                    kill_gold: 0,
                    last_burst_heal_ms: 0,
                    last_profession_attack_ms: 0,
                });
        if player.profession != Profession::Unassigned
            && self.elapsed_ms.saturating_sub(player.chosen_at_ms) < PROFESSION_COOLDOWN_MS
        {
            return Err("profession_cooldown");
        }
        player.profession = profession;
        player.chosen_at_ms = self.elapsed_ms;
        Ok(())
    }

    pub fn claim_supply_package(&mut self, package_id: u64) -> Result<u32, &'static str> {
        let index = self
            .packages
            .iter()
            .position(|package| package.id == package_id)
            .ok_or("unknown_supply_package")?;
        let package = self.packages[index].clone();
        if package.hp <= 0 {
            return Err("supply_package_destroyed");
        }
        if !self.accept_supply_package(package.amount) {
            return Err("supply_store_too_full");
        }
        self.packages.remove(index);
        Ok(package.amount)
    }

    pub fn create_blueprint(
        &mut self,
        player_id: &str,
        kind: StructureKind,
        x: i32,
        y: i32,
    ) -> Result<u64, &'static str> {
        self.create_blueprint_at_level(player_id, kind, x, y, 0, true)
    }

    pub fn create_blueprint_at_level(
        &mut self,
        player_id: &str,
        kind: StructureKind,
        x: i32,
        y: i32,
        z: u8,
        attached: bool,
    ) -> Result<u64, &'static str> {
        self.place_blueprint(player_id, kind, x, y, z, attached, None)
    }

    pub fn place_blueprint(&mut self, player_id: &str, kind: StructureKind, x: i32, y: i32, z: u8, attached: bool, placement: Option<BuildPlacement>) -> Result<u64, &'static str> {
        if !self.construction_allowed() {
            return Err("construction_locked");
        }
        if !self.developer_build_mode
            && self.player_view(player_id).profession != Profession::Engineer
        {
            return Err("engineer_required");
        }
        if !self.developer_build_mode && self.engineer_kill_count < kind.required_engineer_kills() {
            return Err("blueprint_locked");
        }
        if z >= 5 {
            return Err("build_height_limit");
        }
        let span = kind.footprint().0 * 1000;
        let origin = placement.as_ref().map(|p| p.origin).unwrap_or([x.saturating_mul(1000), y.saturating_mul(1000)]);
        if origin.iter().any(|v| *v < 0 || *v > i32::MAX - span)
            || [x,y] != [origin[0]/1000, origin[1]/1000]
            || !self.in_build_area(x,y)
            || !self.in_build_area((origin[0]+span-1)/1000, (origin[1]+span-1)/1000) {
            return Err("outside_build_area");
        }
        if let Some(p) = &placement {
            if p.base < 0 || p.pads.iter().any(|&[x,y,w,d,h]| x<0 || y<0 || w<=0 || d<=0 || x.saturating_add(w)>span || y.saturating_add(d)>span || !(1..=500).contains(&h))
                || p.supports.iter().any(|id| !self.structures.iter().any(|s| s.id == *id && s.complete && s.hp > 0)) {
                return Err("unsupported_blueprint");
            }
        }
        if self.structures.iter().any(|s| {
            let o = s.placement.as_ref().map(|p| p.origin).unwrap_or([s.x*1000, s.y*1000]);
            let width = s.kind.footprint().0*1000;
            s.hp > 0 && s.z == z && (0..2).all(|i| origin[i] < o[i]+width && o[i] < origin[i]+span)
        }) {
            return Err("structure_occupied");
        }
        if placement.is_none() && z > 0 && !self.has_full_support(kind, x, y, z) {
            return Err("unsupported_blueprint");
        }
        let building = self.insert_blueprint(player_id, kind, x, y, z, attached);
        building.placement = placement;
        Ok(building.id)
    }

    fn insert_blueprint(
        &mut self,
        player_id: &str,
        kind: StructureKind,
        x: i32,
        y: i32,
        z: u8,
        attached: bool,
    ) -> &mut ActivityStructure {
        let id = self.next_structure_id;
        self.next_structure_id = self.next_structure_id.saturating_add(1);
        self.structures.push(ActivityStructure {
            placement: None,
            id,
            kind,
            x,
            y,
            z,
            attached,
            hp: 200,
            supplied: 0,
            complete: false,
            owner_id: player_id.to_string(),
            automated: false,
            last_auto_fire_ms: 0,
            ammo: 0,
            reloading_until_ms: 0,
        });
        self.structures.last_mut().expect("just inserted blueprint")
    }

    fn has_full_support(&self, kind: StructureKind, x: i32, y: i32, z: u8) -> bool {
        if z == 0 {
            return true;
        }
        structure_cells(kind, x, y)
            .into_iter()
            .all(|(cell_x, cell_y)| {
                self.structures.iter().any(|structure| {
                    structure.hp > 0
                        && structure.z == z - 1
                        && structure_covers(structure, cell_x, cell_y)
                })
            })
    }

    /// Destruction propagates upwards until all surviving structures have a
    /// complete footprint of live support directly beneath them.
    fn collapse_unsupported_structures(&mut self) {
        loop {
            let unsupported: Vec<u64> = self
                .structures
                .iter()
                .filter(|structure| structure.hp > 0 && structure.z > 0)
                .filter(|structure| {
                    structure.placement.as_ref().map_or_else(|| !self.has_full_support(structure.kind, structure.x, structure.y, structure.z), |p| p.supports.iter().any(|id| !self.structures.iter().any(|s| s.id == *id && s.hp > 0)))
                })
                .map(|structure| structure.id)
                .collect();
            if unsupported.is_empty() {
                break;
            }
            for structure in &mut self.structures {
                if unsupported.contains(&structure.id) {
                    structure.hp = 0;
                    structure.supplied = 0;
                    structure.automated = false;
                }
            }
        }
    }

    pub fn construct(
        &mut self,
        player_id: &str,
        structure_id: u64,
        requested: u32,
    ) -> Result<u32, &'static str> {
        if !self.construction_allowed() {
            return Err("construction_locked");
        }
        let rate = if self.player_view(player_id).profession == Profession::Engineer {
            20
        } else {
            5
        };
        let amount = requested.min(rate).min(self.supply);
        if amount == 0 {
            return Err("insufficient_supply");
        }
        let structure = self
            .structures
            .iter_mut()
            .find(|structure| structure.id == structure_id)
            .ok_or("unknown_structure")?;
        if structure.complete || structure.hp <= 0 {
            return Err("structure_not_buildable");
        }
        let needed = structure
            .kind
            .total_supply()
            .saturating_sub(structure.supplied);
        let spent = amount.min(needed);
        self.supply -= spent;
        structure.supplied += spent;
        if structure.supplied >= structure.kind.total_supply() {
            structure.finish_construction();
        }
        if let Some(player) = self.participants.get_mut(player_id) {
            player.build_contribution = player.build_contribution.saturating_add(spent);
        }
        Ok(spent)
    }

    pub fn set_turret_auto(
        &mut self,
        player_id: &str,
        structure_id: u64,
        automated: bool,
    ) -> Result<(), &'static str> {
        if self.player_view(player_id).profession != Profession::Technician {
            return Err("technician_required");
        }
        let structure = self
            .structures
            .iter_mut()
            .find(|structure| structure.id == structure_id)
            .ok_or("unknown_structure")?;
        if !matches!(
            structure.kind,
            StructureKind::MachineGun | StructureKind::CloseDefenseGun
        ) || !structure.complete
        {
            return Err("turret_required");
        }
        structure.automated = automated;
        Ok(())
    }

    /// Direct fixed-weapon input. The client supplies target acquisition in
    /// trusted mode; shared state still owns cooldowns, magazines, reloads,
    /// range and the resulting monster HP so every viewer agrees on it.
    pub fn leave_turret(&mut self, player: &str) {
        self.turret_operators
            .retain(|_, operator| operator != player);
        self.retain_turret_aim();
    }

    fn retain_turret_aim(&mut self) {
        self.turret_aim.retain(|id, _| {
            self.structures.iter().any(|s| s.id == *id && s.hp > 0 && s.complete)
        });
    }

    pub fn mount_turret(
        &mut self,
        player: &str,
        id: u64,
        x: f32,
        y: f32,
    ) -> Result<(), &'static str> {
        let s = self
            .structures
            .iter()
            .find(|s| {
                s.id == id
                    && s.hp > 0
                    && s.complete
                    && s.kind.manual_turret_profile(MonsterKind::Flying).is_some()
            })
            .ok_or("turret_required")?;
        let half = s.kind.footprint().0 as f32 / 2.;
        let origin = s.placement.as_ref().map(|p| [p.origin[0] as f32 / 1000., p.origin[1] as f32 / 1000.]).unwrap_or([s.x as f32,s.y as f32]);
        if !self.construction_allowed()
            || (x - origin[0] - half).hypot(y - origin[1] - half) > 2.5 + half
        {
            return Err("turret_not_near");
        }
        if self.turret_operators.get(&id).is_some_and(|p| p != player) {
            return Err("turret_occupied");
        }
        self.leave_turret(player);
        self.turret_operators.insert(id, player.into());
        self.turret_aim.entry(id).or_insert([0, 0]);
        Ok(())
    }

    pub fn fire_turret(
        &mut self,
        player_id: &str,
        structure_id: u64,
        monster_id: u64,
    ) -> Result<i32, &'static str> {
        if self.player_view(player_id).profession != Profession::Technician {
            return Err("technician_required");
        }
        if self.turret_operators.contains_key(&structure_id) {
            return Err("turret_occupied");
        }
        self.resolve_turret_shot(structure_id, Some(monster_id))
    }

    pub fn aim_mounted(
        &mut self,
        player: &str,
        id: u64,
        yaw_deg: f64,
        pitch_deg: f64,
    ) -> Result<(), &'static str> {
        if self.turret_operators.get(&id).map(String::as_str) != Some(player) {
            return Err("turret_not_mounted");
        }
        let gun = self
            .structures
            .iter()
            .find(|gun| gun.id == id)
            .ok_or("turret_required")?;
        let (yaw, pitch) = if gun.kind == StructureKind::CloseDefenseGun {
            (-180.0..=180.0, 0.0..=90.0)
        } else if matches!(gun.kind, StructureKind::MachineGun | StructureKind::ArmorPiercingCannon) {
            (-60.0..=60.0, -15.0..=15.0)
        } else {
            (-60.0..=60.0, -45.0..=45.0)
        };
        if !yaw.contains(&yaw_deg) || !pitch.contains(&pitch_deg) {
            return Err("turret_aim_limit");
        }
        self.turret_aim.insert(
            id,
            [
                (yaw_deg * 100.).round() as i32,
                (pitch_deg * 100.).round() as i32,
            ],
        );
        Ok(())
    }

    pub fn fire_mounted(
        &mut self,
        player: &str,
        id: u64,
        target: Option<u64>,
        yaw_deg: f64,
        pitch_deg: f64,
    ) -> Result<i32, &'static str> {
        self.aim_mounted(player, id, yaw_deg, pitch_deg)?;
        // Resolve the hit reported by the operator's sight at the instant of firing.
        let target = target.filter(|id| self.monsters.iter().any(|m| m.id == *id && m.hp > 0));
        self.resolve_turret_shot(id, target)
    }

    fn resolve_turret_shot(
        &mut self,
        structure_id: u64,
        monster_id: Option<u64>,
    ) -> Result<i32, &'static str> {
        let monster_index = monster_id
            .map(|id| {
                self.monsters
                    .iter()
                    .position(|m| m.id == id && m.hp > 0)
                    .ok_or("unknown_monster")
            })
            .transpose()?;
        let target = monster_index.map_or(MonsterKind::Flying, |i| self.monsters[i].kind);
        let structure_index = self
            .structures
            .iter()
            .position(|structure| structure.id == structure_id)
            .ok_or("unknown_structure")?;
        let kind = self.structures[structure_index].kind;
        if !self.structures[structure_index].complete || self.structures[structure_index].hp <= 0 {
            return Err("turret_required");
        }
        let Some((damage, range, fire_interval_ms)) = kind.manual_turret_profile(target) else {
            return Err(if kind == StructureKind::AntiAirGun {
                "anti_air_target_required"
            } else {
                "turret_required"
            });
        };
        let structure = &self.structures[structure_index];
        if !self.turret_operators.contains_key(&structure_id) && monster_index.is_some_and(|i| {
            (self.monsters[i].x - structure.x)
                .abs()
                .max((self.monsters[i].y - structure.y).abs())
                > range
        }) {
            return Err("turret_target_out_of_range");
        }
        if self.elapsed_ms.saturating_sub(structure.last_auto_fire_ms) < fire_interval_ms {
            return Err("turret_cooldown");
        }

        // Armour-piercing shells cost ten shared supply each. Magazine-based
        // weapons use their own stated reload timing and shared reload cost.
        if kind == StructureKind::ArmorPiercingCannon {
            if self.supply < 10 {
                return Err("insufficient_supply");
            }
            self.supply -= 10;
        } else if let Some((magazine, reload_ms, reload_cost)) = kind.turret_ammo() {
            let structure = &mut self.structures[structure_index];
            if structure.ammo == 0 {
                if structure.reloading_until_ms == 0 {
                    if self.supply < reload_cost {
                        return Err("insufficient_supply");
                    }
                    self.supply -= reload_cost;
                    structure.reloading_until_ms = self.elapsed_ms.saturating_add(reload_ms);
                    return Err("turret_reloading");
                }
                if self.elapsed_ms < structure.reloading_until_ms {
                    return Err("turret_reloading");
                }
                structure.ammo = magazine;
                structure.reloading_until_ms = 0;
            }
            structure.ammo = structure.ammo.saturating_sub(1);
        }
        self.structures[structure_index].last_auto_fire_ms = self.elapsed_ms;
        let Some(monster_index) = monster_index else {
            self.turret_targets.remove(&structure_id);
            return Ok(0);
        };
        self.turret_targets
            .insert(structure_id, self.monsters[monster_index].id);
        let actual_damage = if self.technician_critical() {
            damage * 3 / 2
        } else {
            damage
        };
        let monster = &mut self.monsters[monster_index];
        monster.hp = monster.hp.saturating_sub(actual_damage).max(0);
        Ok(actual_damage)
    }

    pub fn repair(&mut self, player_id: &str, structure_id: u64) -> Result<u32, &'static str> {
        if !self.construction_allowed() {
            return Err("construction_locked");
        }
        let structure = self
            .structures
            .iter_mut()
            .find(|structure| structure.id == structure_id)
            .ok_or("unknown_structure")?;
        if structure.hp <= 0 {
            return Err("structure_destroyed");
        }
        let max_hp = if structure.complete {
            structure.kind.max_hp()
        } else {
            200
        };
        let max_supply = structure.kind.total_supply();
        let missing_hp = max_hp.saturating_sub(structure.hp) as u32;
        let missing_supply = max_supply.saturating_sub(structure.supplied);
        // HP and supplied value stay synchronized while a blueprint is
        // incomplete; never charge supply that cannot restore either value.
        let amount = (max_supply / 100 * 15)
            .max(1)
            .min(self.supply)
            .min(missing_supply)
            .min(missing_hp);
        if amount == 0 {
            return Err("repair_not_needed");
        }
        self.supply -= amount;
        structure.hp = (structure.hp + amount as i32).min(max_hp);
        structure.supplied = structure.supplied.saturating_add(amount).min(max_supply);
        if let Some(player) = self.participants.get_mut(player_id) {
            player.repair_contribution = player.repair_contribution.saturating_add(amount);
        }
        Ok(amount)
    }

    pub fn dismantle(&mut self, player_id: &str, structure_id: u64) -> Result<u32, &'static str> {
        if self.player_view(player_id).profession != Profession::Engineer {
            return Err("engineer_required");
        }
        let (amount, destroyed) = {
            let structure = self
                .structures
                .iter_mut()
                .find(|structure| structure.id == structure_id)
                .ok_or("unknown_structure")?;
            let amount = 20.min(structure.supplied);
            if amount == 0 {
                return Err("structure_empty");
            }
            structure.supplied -= amount;
            structure.hp = (structure.hp - amount as i32).max(0);
            if structure.supplied == 0 {
                structure.hp = 0;
            }
            (amount, structure.hp == 0)
        };
        if destroyed {
            self.collapse_unsupported_structures();
        }
        Ok(amount)
    }

    fn in_build_area(&self, x: i32, y: i32) -> bool {
        (x - self.ship_x).abs() <= self.build_half_extent
            && (y - self.ship_y).abs() <= self.build_half_extent
    }

    pub fn in_build_area_point(&self, x: f32, y: f32) -> bool {
        (x - self.ship_x as f32 - 0.5).abs() <= self.build_half_extent as f32
            && (y - self.ship_y as f32 - 0.5).abs() <= self.build_half_extent as f32
    }

    pub fn spawning_allowed(&self) -> bool {
        matches!(
            self.phase,
            ActivityPhase::BuildUp | ActivityPhase::Extraction
        )
    }

    pub fn monsters_range_limited(&self) -> bool {
        self.phase == ActivityPhase::BuildUp
    }

    pub fn construction_allowed(&self) -> bool {
        matches!(
            self.phase,
            ActivityPhase::BuildUp | ActivityPhase::Extraction
        )
    }

    /// Advances the deterministic activity clock. The returned events must be
    /// appended to the room event stream in this order.
    pub fn advance_to(&mut self, elapsed_ms: u64) -> Vec<ActivityEvent> {
        if elapsed_ms < self.elapsed_ms {
            return Vec::new();
        }
        let advanced_ms = elapsed_ms.saturating_sub(self.elapsed_ms);
        self.elapsed_ms = elapsed_ms;
        let mut events = self.deliver_supply();

        // A room normally advances in small ticks, but replays and a stalled
        // process may cross more than one boundary at once. Consume every
        // crossed phase so the observed result never depends on tick size.
        loop {
            match self.phase {
                ActivityPhase::GlobalCeasefire if elapsed_ms >= PREPARE_MS => {
                    self.phase = ActivityPhase::BuildUp;
                    self.spawn_due_monsters();
                    events.push(ActivityEvent::BeganBuildUp);
                }
                ActivityPhase::BuildUp if elapsed_ms >= BUILD_UP_END_MS => {
                    self.phase = ActivityPhase::Extraction;
                    events.push(ActivityEvent::BeganExtraction);
                }
                ActivityPhase::Extraction if elapsed_ms >= ACTIVITY_END_MS => {
                    self.phase = ActivityPhase::InvaderVictory;
                    self.core_extracted = true;
                    self.cleanup_at_ms = ACTIVITY_END_MS;
                    events.push(ActivityEvent::ShipExtractedCore);
                }
                ActivityPhase::InvaderVictory if elapsed_ms >= GUARDIAN_RETURN_MS => {
                    self.phase = ActivityPhase::FreeForAll;
                    events.push(ActivityEvent::GuardiansReturned);
                }
                // Early destruction is paid out first, then the next room
                // tick returns every altered player to ordinary free-for-all.
                ActivityPhase::GuardianVictory if self.settled => {
                    self.phase = ActivityPhase::FreeForAll;
                    events.push(ActivityEvent::GuardiansReturned);
                }
                _ => break,
            }
        }
        if self.spawning_allowed() {
            self.spawn_due_monsters();
        }
        self.advance_monster_attack_areas();
        self.advance_monster_orders();
        self.advance_monster_ai();
        self.advance_automatic_flying_fire();
        self.advance_monster_ship_attacks();
        self.advance_dog_bites();
        self.advance_automatic_defenses();
        self.release_suppressions_from_destroyed_dogs();
        self.maintain_developer_monster_showcase();
        self.fire_zones
            .retain(|fire| fire.expires_at_ms > self.elapsed_ms);
        if self.phase == ActivityPhase::FreeForAll && self.structures_cleanup_at_ms == 0 {
            self.structures_cleanup_at_ms = self.elapsed_ms.saturating_add(30_000);
        }
        if self.structures_cleanup_at_ms > 0 && self.elapsed_ms >= self.structures_cleanup_at_ms {
            self.structures.clear();
        }
        if self.phase == ActivityPhase::InvaderVictory {
            // Ending the activity is an evacuation, not a delayed mass death:
            // every guardian monster runs back to its own pad and is removed
            // the moment it arrives.  A normal 10 Hz update moves at six tiles
            // per second, allowing the client to render the return journey.
            self.return_monsters_to_pads(advanced_ms);
        }
        if self.printer.completes_at_ms > 0 && self.elapsed_ms >= self.printer.completes_at_ms {
            self.printed.append(&mut self.printer.batch);
            self.printer.completes_at_ms = 0;
            self.printer.cooldown_until_ms = self.elapsed_ms.saturating_add(3_000);
        }
        let due: Vec<String> = self
            .healing
            .iter()
            .filter(|(_, effect)| {
                effect.next_tick_ms <= self.elapsed_ms
                    && effect.expires_at_ms >= effect.next_tick_ms
            })
            .map(|(target, _)| target.clone())
            .collect();
        for target in due {
            if let Some(effect) = self.healing.get_mut(&target) {
                while effect.next_tick_ms <= self.elapsed_ms
                    && effect.next_tick_ms <= effect.expires_at_ms
                {
                    self.pending_heals
                        .push((target.clone(), 5, effect.healer_id.clone()));
                    effect.next_tick_ms = effect.next_tick_ms.saturating_add(1_000);
                }
            }
        }
        self.healing
            .retain(|_, effect| effect.expires_at_ms > self.elapsed_ms);
        let ready: Vec<String> = self
            .guardian_respawns
            .iter()
            .filter(|(_, due)| **due <= self.elapsed_ms)
            .map(|(id, _)| id.clone())
            .collect();
        for id in ready {
            self.guardian_respawns.remove(&id);
            self.pending_guardian_revives.push(id);
        }
        events
    }

    fn return_monsters_to_pads(&mut self, elapsed_ms: u64) {
        let ship_x = self.ship_x;
        let ship_y = self.ship_y;
        let half = self.build_half_extent;
        let (origin_x, origin_y) = self.arena_origin;
        self.monsters.retain_mut(|monster| {
            let (home_x, home_y) = match monster.kind {
                MonsterKind::Flying => (origin_x + 2, origin_y + 2),
                MonsterKind::Heavy => (ship_x + half + 3, ship_y + half + 3),
                MonsterKind::Dog => (origin_x + 2, ship_y + half + 3),
            };
            monster.target_x = home_x;
            monster.target_y = home_y;
            monster.route.clear();
            monster.route_index = 0;
            align_motion_milli(monster);
            integrate_motion(monster, home_x, home_y, elapsed_ms, 6_000, |_x, _y| false);
            monster.pos_x_milli != home_x.saturating_mul(1_000).saturating_add(500)
                || monster.pos_y_milli != home_y.saturating_mul(1_000).saturating_add(500)
        });
    }

    /// Applies only authoritative monster/guardian damage. It intentionally
    /// ignores damage after extraction and all ordinary-player damage; callers
    /// must enforce faction and region rules before calling it.
    pub fn damage_ship(&mut self, amount: i32) -> Option<ActivityEvent> {
        if amount <= 0
            || !matches!(
                self.phase,
                ActivityPhase::BuildUp | ActivityPhase::Extraction
            )
        {
            return None;
        }
        self.ship_hp = self.ship_hp.saturating_sub(amount).max(0);
        if self.ship_hp != 0 {
            return None;
        }
        self.phase = ActivityPhase::GuardianVictory;
        Some(ActivityEvent::GuardiansWon)
    }

    pub fn damage_ship_by(
        &mut self,
        player_id: &str,
        amount: i32,
    ) -> Result<Option<ActivityEvent>, &'static str> {
        if !self.is_guardian(player_id) {
            return Err("guardian_required");
        }
        Ok(self.damage_ship_credited(player_id, amount))
    }

    pub fn damage_shop_by(&mut self, player_id: &str, amount: i32) -> Result<bool, &'static str> {
        if !self.is_guardian(player_id) {
            return Err("guardian_required");
        }
        if !self.spawning_allowed() {
            return Err("shop_not_attackable");
        }
        if self.shop_destroyed {
            return Err("shop_destroyed");
        }
        if amount <= 0 {
            return Err("invalid_damage");
        }
        self.shop_hp = self.shop_hp.saturating_sub(amount).max(0);
        if self.shop_hp == 0 {
            self.shop_destroyed = true;
        }
        Ok(self.shop_destroyed)
    }

    /// The client owns hit feedback, while the shared activity owns monster
    /// ownership and the one global ship-health value.
    pub fn damage_ship_by_monster(
        &mut self,
        player_id: &str,
        monster_id: u64,
        amount: i32,
    ) -> Result<Option<ActivityEvent>, &'static str> {
        let monster = self
            .monsters
            .iter()
            .find(|monster| monster.id == monster_id && monster.hp > 0)
            .ok_or("unknown_monster")?;
        if monster.owner_id != player_id {
            return Err("monster_control_required");
        }
        Ok(self.damage_ship_credited(player_id, amount))
    }

    fn damage_ship_credited(&mut self, player_id: &str, amount: i32) -> Option<ActivityEvent> {
        let before = self.ship_hp;
        let event = self.damage_ship(amount);
        let applied = before.saturating_sub(self.ship_hp);
        if applied > 0 {
            let total = self
                .ship_damage_by_guardian
                .entry(player_id.to_string())
                .or_insert(0);
            *total = total.saturating_add(applied);
        }
        event
    }

    /// Opens a delivered package whenever the shared store is not already
    /// full. Any part which does not fit is deliberately discarded.
    pub fn accept_supply_package(&mut self, amount: u32) -> bool {
        if amount == 0 || self.supply >= SHIP_SUPPLY_CAP {
            return false;
        }
        self.supply = self.supply.saturating_add(amount).min(SHIP_SUPPLY_CAP);
        true
    }

    pub fn spend_supply(&mut self, amount: u32) -> bool {
        if !self.construction_allowed() || amount > self.supply {
            return false;
        }
        self.supply -= amount;
        true
    }

    fn deliver_supply(&mut self) -> Vec<ActivityEvent> {
        let delivered = Vec::new();
        while self.next_supply_ms <= self.elapsed_ms && self.next_supply_ms < ACTIVITY_END_MS {
            let amount = if self.next_supply_ms < BUILD_UP_END_MS {
                1_600
            } else {
                3_600
            };
            let serial = self.next_package_id;
            self.next_package_id = self.next_package_id.saturating_add(1);
            // Packages land around the ship in a deterministic ring. They are
            // physical, destructible objects; opening a package fills the
            // shared store up to its cap and discards any excess.
            let offset = match serial % 4 {
                0 => (3, 0),
                1 => (-3, 0),
                2 => (0, 3),
                _ => (0, -3),
            };
            self.packages.push(SupplyPackage {
                id: serial,
                x: self.ship_x + offset.0,
                y: self.ship_y + offset.1,
                hp: SUPPLY_PACKAGE_HP,
                amount,
            });
            if self.next_supply_ms < BUILD_UP_END_MS {
                self.next_supply_ms = self.next_supply_ms.saturating_add(60_000);
            } else {
                self.next_supply_ms = self.next_supply_ms.saturating_add(120_000);
            }
        }
        delivered
    }

    /// Where a new monster of `kind` appears: its pad centre, or the nearest
    /// spot round the pad where it touches no other body (rings out to 10
    /// tiles). Spawning inside a waiting pack would shove the whole pack apart.
    /// Cost: only on a spawn (every few seconds), O(candidates x monsters).
    fn free_spawn_spot(&self, kind: MonsterKind) -> (i32, i32) {
        let (px, py) = self.monster_pad(kind);
        let centre = (px * 1000 + 500, py * 1000 + 500);
        let (radius, air) = (monster_body(kind).0, kind == MonsterKind::Flying);
        let (ship_x, ship_y, limited) = (self.ship_x, self.ship_y, self.monsters_range_limited());
        let walls: Vec<(i32, i32)> = self
            .structures
            .iter()
            .filter(|s| s.complete && s.hp > 0 && s.kind == StructureKind::Wall)
            .flat_map(|s| structure_cells(s.kind, s.x, s.y))
            .collect();
        let others: Vec<(i32, i32, i32)> = self
            .monsters
            .iter()
            .filter(|m| m.hp > 0 && (m.kind == MonsterKind::Flying) == air && m.owner_id != "developer-showcase")
            .map(|m| (m.pos_x_milli, m.pos_y_milli, monster_body(m.kind).0))
            .collect();
        let free = |x: i32, y: i32| {
            let tile = (x.div_euclid(1000), y.div_euclid(1000));
            let blocked = (limited && (tile.0 - ship_x).abs().max((tile.1 - ship_y).abs()) <= self.build_half_extent + 2)
                || (kind != MonsterKind::Dog && walls.contains(&tile));
            !blocked
                && others.iter().all(|&(ox, oy, r)| {
                    let need = i64::from(radius + r);
                    i64::from(ox - x).pow(2) + i64::from(oy - y).pow(2) >= need * need
                })
        };
        if free(centre.0, centre.1) {
            return centre;
        }
        for ring in 1..=20 {
            let r = f64::from(ring) * 500.0;
            let steps = 6 * ring;
            for step in 0..steps {
                let angle = f64::from(step) / f64::from(steps) * std::f64::consts::TAU;
                let x = centre.0 + (r * angle.cos()).round() as i32;
                let y = centre.1 + (r * angle.sin()).round() as i32;
                if free(x, y) {
                    return (x, y);
                }
            }
        }
        centre
    }

    fn spawn_due_monsters(&mut self) {
        for (index, kind) in [MonsterKind::Flying, MonsterKind::Heavy, MonsterKind::Dog]
            .iter()
            .enumerate()
        {
            while self.next_monster_spawn[index] <= self.elapsed_ms && self.spawning_allowed() {
                let Some(owner) = self
                    .guardians
                    .iter()
                    .find(|guardian| guardian.kind == *kind)
                    .map(|guardian| guardian.player_id.clone())
                else {
                    break;
                };
                let alive = self
                    .monsters
                    .iter()
                    .filter(|m| m.hp > 0 && m.kind == *kind && m.owner_id == owner)
                    .count();
                if alive >= MAX_MONSTERS_PER_GUARDIAN {
                    // At the cap the spawn is skipped, not saved up: a fallen
                    // monster is replaced one interval later, never in a burst.
                    self.next_monster_spawn[index] =
                        self.next_monster_spawn[index].saturating_add(kind.interval_ms());
                    continue;
                }
                let (pos_x_milli, pos_y_milli) = self.free_spawn_spot(*kind);
                let (x, y) = (pos_x_milli.div_euclid(1000), pos_y_milli.div_euclid(1000));
                let id = self.next_monster_id;
                self.next_monster_id += 1;
                self.monsters.push(ActivityMonster {
                    id,
                    kind: *kind,
                    owner_id: owner,
                    hp: kind.hp(),
                    x,
                    y,
                    pos_x_milli,
                    pos_y_milli,
                    target_x: self.ship_x,
                    target_y: self.ship_y,
                    route: Vec::new(),
                    route_index: 0,
                    route_direction: 1,
                    route_hold_until_ms: 0,
                    attack_area: None,
                    last_area_attack_ms: 0,
                    suppressed_target: String::new(),
                    controls_suppression: false,
                    last_step_ms: self.elapsed_ms,
                    bite_started_at_ms: 0,
                    next_bite_ms: 0,
                    last_ship_attack_ms: 0,
                    last_skill_ms: 0,
                    stance: MonsterStance::Move,
                    attack_player_id: String::new(),
                    attack_structure_id: 0,
                    attack_move_x: 0,
                    attack_move_y: 0,
                    stop_on_arrival: false,
                    one_way_route: false,
                arrived_at: None,
                rally: None,
                });
                self.next_monster_spawn[index] =
                    self.next_monster_spawn[index].saturating_add(kind.interval_ms());
            }
        }
    }

    /// Flying monsters cast as soon as their 15-second skill cooldown is
    /// ready. With no player-selection state in the shared activity model,
    /// their current movement objective is the deterministic target. A
    /// guardian may still manually cast earlier after choosing a target.
    fn advance_automatic_flying_fire(&mut self) {
        if !self.spawning_allowed() {
            return;
        }
        let limited = self.monsters_range_limited();
        let safe_radius = self.build_half_extent + 2;
        let releases: Vec<(u64, i32, i32)> = self
            .monsters
            .iter()
            .filter(|monster| monster.kind == MonsterKind::Flying && monster.hp > 0)
            .filter(|monster| self.elapsed_ms.saturating_sub(monster.last_skill_ms) >= 15_000)
            .map(|monster| {
                let target_is_in_base = (monster.target_x - self.ship_x)
                    .abs()
                    .max((monster.target_y - self.ship_y).abs())
                    <= safe_radius;
                // Only automatic aim is redirected during BuildUp. Guardian
                // commands remain an explicit player decision.
                let (x, y) = if limited && target_is_in_base {
                    (monster.x, monster.y)
                } else {
                    (monster.target_x, monster.target_y)
                };
                (monster.id, x, y)
            })
            .collect();
        for (id, x, y) in releases {
            if let Some(monster) = self.monsters.iter_mut().find(|monster| monster.id == id) {
                monster.last_skill_ms = self.elapsed_ms;
                self.create_flying_fire(x, y);
            }
        }
    }

    /// Direct attack, attack-move, stop, and hold. Move orders stay on the
    /// original pathing loop so an uncommanded monster still walks to the ship.
    fn advance_monster_orders(&mut self) {
        if !self.spawning_allowed() {
            return;
        }
        let guardians = self.guardian_ids();
        let combatants: Vec<(String, i32, i32)> = self
            .combatants
            .iter()
            .filter(|(id, _, _)| !guardians.iter().any(|guardian| guardian == id))
            .cloned()
            .collect();
        let structures: Vec<(u64, i32, i32, StructureKind)> = self
            .structures
            .iter()
            .filter(|structure| structure.hp > 0)
            .map(|structure| (structure.id, structure.x, structure.y, structure.kind))
            .collect();
        let mut player_hits = Vec::new();
        let mut structure_hits = Vec::new();
        for monster in &mut self.monsters {
            if monster.hp <= 0 || monster.stance == MonsterStance::Move {
                continue;
            }
            let damage_ready = self.elapsed_ms.saturating_sub(monster.last_area_attack_ms) >= 1_000;
            let damage = monster_strike_damage(monster.kind);
            match monster.stance {
                MonsterStance::Move => {}
                MonsterStance::Hold => {
                    monster.target_x = monster.x;
                    monster.target_y = monster.y;
                    if damage_ready {
                        if let Some((id, _, _)) =
                            nearest_player(&combatants, monster.x, monster.y, 1)
                        {
                            player_hits.push((id, damage));
                            monster.last_area_attack_ms = self.elapsed_ms;
                        }
                    }
                }
                MonsterStance::Stop => {
                    if let Some((id, x, y)) =
                        nearest_player(&combatants, monster.x, monster.y, ACQUIRE_RADIUS)
                    {
                        monster.target_x = x;
                        monster.target_y = y;
                        if (monster.x - x).abs().max((monster.y - y).abs()) <= 1 && damage_ready {
                            player_hits.push((id, damage));
                            monster.last_area_attack_ms = self.elapsed_ms;
                        }
                    } else {
                        monster.target_x = monster.x;
                        monster.target_y = monster.y;
                    }
                }
                MonsterStance::AttackPlayer => {
                    let located = combatants
                        .iter()
                        .find(|(id, _, _)| id == &monster.attack_player_id)
                        .map(|(_, x, y)| (*x, *y));
                    if let Some((x, y)) = located {
                        monster.target_x = x;
                        monster.target_y = y;
                        if (monster.x - x).abs().max((monster.y - y).abs()) <= 1 && damage_ready {
                            player_hits.push((monster.attack_player_id.clone(), damage));
                            monster.last_area_attack_ms = self.elapsed_ms;
                        }
                    } else {
                        monster.stance = MonsterStance::Stop;
                        monster.attack_player_id.clear();
                        monster.target_x = monster.x;
                        monster.target_y = monster.y;
                    }
                }
                MonsterStance::AttackStructure => {
                    let located = structures
                        .iter()
                        .find(|(id, _, _, _)| *id == monster.attack_structure_id)
                        .copied();
                    if let Some((_, x, y, kind)) = located {
                        monster.target_x = x;
                        monster.target_y = y;
                        let adjacent = structure_cells(kind, x, y).iter().any(|(cx, cy)| {
                            (monster.x - cx).abs().max((monster.y - cy).abs()) <= 1
                        });
                        if adjacent && damage_ready {
                            structure_hits.push((monster.attack_structure_id, damage));
                            monster.last_area_attack_ms = self.elapsed_ms;
                        }
                    } else {
                        monster.stance = MonsterStance::Stop;
                        monster.attack_structure_id = 0;
                        monster.target_x = monster.x;
                        monster.target_y = monster.y;
                    }
                }
                MonsterStance::AttackMove => {
                    if let Some((id, x, y)) =
                        nearest_player(&combatants, monster.x, monster.y, ACQUIRE_RADIUS)
                    {
                        monster.target_x = x;
                        monster.target_y = y;
                        if (monster.x - x).abs().max((monster.y - y).abs()) <= 1 && damage_ready {
                            player_hits.push((id, damage));
                            monster.last_area_attack_ms = self.elapsed_ms;
                        }
                    } else {
                        monster.target_x = monster.attack_move_x;
                        monster.target_y = monster.attack_move_y;
                    }
                }
            }
        }
        for (id, damage) in player_hits {
            self.pending_player_damage.push((id, damage));
        }
        for (id, damage) in structure_hits {
            let _ = self.damage_structure(id, damage);
        }
    }

    fn advance_monster_ai(&mut self) {
        if !self.spawning_allowed() {
            return;
        }
        let (ship_x, ship_y, limited) = (self.ship_x, self.ship_y, self.monsters_range_limited());
        let wall_cells: Vec<(i32, i32)> = self
            .structures
            .iter()
            .filter(|structure| {
                structure.complete && structure.hp > 0 && structure.kind == StructureKind::Wall
            })
            .flat_map(|structure| structure_cells(structure.kind, structure.x, structure.y))
            .collect();
        let wire_cells: Vec<(i32, i32)> = self
            .structures
            .iter()
            .filter(|structure| {
                structure.complete && structure.hp > 0 && structure.kind == StructureKind::Wire
            })
            .flat_map(|structure| structure_cells(structure.kind, structure.x, structure.y))
            .collect();
        let pads = [
            self.monster_pad(MonsterKind::Flying),
            self.monster_pad(MonsterKind::Heavy),
            self.monster_pad(MonsterKind::Dog),
        ];
        let build_half = self.build_half_extent;
        let now = self.elapsed_ms;
        let crowd = CrowdSnapshot::new(&self.monsters, &self.crowd_motion);
        // Each body's own walking this tick (not the separation nudges).
        let mut walked: BTreeMap<u64, (i32, i32)> = BTreeMap::new();
        for monster in &mut self.monsters {
            let dt = now.saturating_sub(monster.last_step_ms);
            if monster.hp <= 0 || dt == 0 {
                continue;
            }
            align_motion_milli(monster);
            let (mut tx, mut ty) = (monster.target_x, monster.target_y);
            let restrict_to_pad = limited && monster.owner_id != "developer-showcase";
            // During BuildUp a monster only walks within 20 tiles of its pad, so an
            // RTS destination past that edge is reached at the clamped point.
            let pad = match monster.kind {
                MonsterKind::Flying => pads[0],
                MonsterKind::Heavy => pads[1],
                MonsterKind::Dog => pads[2],
            };
            let reachable = |x: i32, y: i32| {
                if restrict_to_pad {
                    (x.clamp(pad.0 - 20, pad.0 + 20), y.clamp(pad.1 - 20, pad.1 + 20))
                } else {
                    (x, y)
                }
            };
            if !monster.route.is_empty() {
                if now < monster.route_hold_until_ms {
                    monster.last_step_ms = now;
                    continue;
                }
                monster.route_index = monster
                    .route_index
                    .min(monster.route.len().saturating_sub(1));
                let current = &monster.route[monster.route_index];
                let at_waypoint = if monster.owner_id == "developer-showcase" {
                    monster.pos_x_milli == current.x * 1000 + 500
                        && monster.pos_y_milli == current.y * 1000 + 500
                } else {
                    // A waypoint past the BuildUp limit counts as reached at the
                    // limit, so queues end and patrols turn instead of stalling.
                    (monster.x, monster.y) == reachable(current.x, current.y)
                };
                if at_waypoint {
                    if current.hold_ms > 0 {
                        monster.route_hold_until_ms = now.saturating_add(current.hold_ms);
                        monster.last_step_ms = now;
                        continue;
                    }
                    if monster.one_way_route && monster.route_index + 1 >= monster.route.len() {
                        // A Shift-queued route ends here: idle on the last point.
                        clear_monster_motion(monster);
                        monster.stance = MonsterStance::Stop;
                        monster.target_x = monster.x;
                        monster.target_y = monster.y;
                        monster.last_step_ms = now;
                        continue;
                    }
                    if monster.route.len() > 1 {
                        if monster.route_direction >= 0 {
                            if monster.route_index + 1 >= monster.route.len() {
                                monster.route_direction = -1;
                                monster.route_index = monster.route.len() - 2;
                            } else {
                                monster.route_index += 1;
                            }
                        } else if monster.route_index == 0 {
                            monster.route_direction = 1;
                            monster.route_index = 1;
                        } else {
                            monster.route_index -= 1;
                        }
                    }
                }
                let point = &monster.route[monster.route_index];
                tx = point.x;
                ty = point.y;
            } else if (monster.x, monster.y) == reachable(tx, ty) && monster.stance == MonsterStance::Move && monster.stop_on_arrival {
                // An RTS move has arrived: idle here.
                monster.arrived_at = Some((monster.target_x, monster.target_y));
                monster.stop_on_arrival = false;
                monster.stance = MonsterStance::Stop;
                monster.last_step_ms = now;
                continue;
            } else if tx == monster.x && ty == monster.y && monster.stance == MonsterStance::Move {
                (tx, ty) = (ship_x, ship_y);
            } else if tx == monster.x && ty == monster.y {
                monster.last_step_ms = now;
                continue;
            }
            (tx, ty) = reachable(tx, ty);
            let kind = monster.kind;
            // Hounds run at two tiles per second, the others walk one; wire halves it.
            let ground_speed = if kind == MonsterKind::Dog { 2_000 } else { 1_000 };
            let speed = if wire_cells.contains(&(monster.x, monster.y)) {
                ground_speed / 2
            } else {
                ground_speed
            };
            // Speed per kind on open ground, half of that on wire. The
            // body moves on every activity tick; walls and the BuildUp
            // perimeter still stop the tile it would enter.
            let before = (monster.pos_x_milli, monster.pos_y_milli);
            let tile_blocked = |next_x: i32, next_y: i32| {
                let inside_build = restrict_to_pad
                    && (next_x - ship_x).abs().max((next_y - ship_y).abs()) <= build_half + 2;
                let walled = kind != MonsterKind::Dog && wall_cells.contains(&(next_x, next_y));
                inside_build || walled
            };
            integrate_motion(monster, tx, ty, dt, speed, tile_blocked);
            // Only the ground (walls, the BuildUp perimeter) can make a move give
            // up; a group-mate in the way is waited for, not a reason to stop.
            let walled_in = before == (monster.pos_x_milli, monster.pos_y_milli);
            trace(monster.id, format_args!("tick {now} goal ({tx},{ty}) from {before:?} integrate -> ({},{})", monster.pos_x_milli, monster.pos_y_milli));
            if monster.owner_id != "developer-showcase" {
                avoid_crowd(monster, &crowd, before, (tx * 1000 + 500, ty * 1000 + 500), tile_blocked);
            }
            let step = (monster.pos_x_milli - before.0, monster.pos_y_milli - before.1);
            trace(monster.id, format_args!("  after avoid ({},{})", monster.pos_x_milli, monster.pos_y_milli));
            if step != (0, 0) {
                walked.insert(monster.id, step);
            }
            let stuck = walled_in
                && (monster.x, monster.y) != (tx, ty)
                && dt as i64 * i64::from(speed) / 1000 >= 1;
            if stuck
                && monster.stance == MonsterStance::Move
                && (monster.stop_on_arrival || monster.one_way_route)
            {
                // An RTS move that cannot get any closer (wall, BuildUp perimeter)
                // ends where it is, like a blocked unit in an RTS; a queue goes on.
                if monster.one_way_route && monster.route_index + 1 < monster.route.len() {
                    monster.route_index += 1;
                } else if let Some((rx, ry)) = monster.rally.take().filter(|&r| r != (monster.target_x, monster.target_y)) {
                    // Formation spot walled off: join the clicked point instead.
                    monster.target_x = rx;
                    monster.target_y = ry;
                } else {
                    let goal = (monster.target_x, monster.target_y);
                    clear_monster_motion(monster);
                    monster.arrived_at = Some(goal);
                    monster.stance = MonsterStance::Stop;
                    monster.target_x = monster.x;
                    monster.target_y = monster.y;
                }
            }
            monster.last_step_ms = now;
        }
        separate_monsters(&mut self.monsters, &walked, |monster, x, y| {
            let restrict = limited && monster.owner_id != "developer-showcase";
            (restrict && (x - ship_x).abs().max((y - ship_y).abs()) <= build_half + 2)
                || (monster.kind != MonsterKind::Dog && wall_cells.contains(&(x, y)))
        });
        self.crowd_motion = walked;
    }

    fn advance_monster_attack_areas(&mut self) {
        if !self.spawning_allowed() {
            return;
        }
        let structures: Vec<(u64, i32, i32)> = self
            .structures
            .iter()
            .filter(|structure| structure.hp > 0)
            .map(|structure| (structure.id, structure.x, structure.y))
            .collect();
        let mut attacks = Vec::new();
        for monster in &mut self.monsters {
            if monster.hp <= 0 {
                continue;
            }
            let Some(area) = monster.attack_area.as_ref() else {
                continue;
            };
            let target = structures
                .iter()
                .filter(|(_, x, y)| {
                    (x - area.x).abs() <= area.half_extent && (y - area.y).abs() <= area.half_extent
                })
                .min_by_key(|(_, x, y)| (monster.x - x).abs() + (monster.y - y).abs());
            let Some((structure_id, x, y)) = target else {
                continue;
            };
            monster.target_x = *x;
            monster.target_y = *y;
            if (monster.x - x).abs().max((monster.y - y).abs()) <= 1
                && self.elapsed_ms.saturating_sub(monster.last_area_attack_ms) >= 1_000
            {
                let damage = match monster.kind {
                    MonsterKind::Flying => 2,
                    MonsterKind::Heavy => 200,
                    MonsterKind::Dog => 25,
                };
                attacks.push((*structure_id, damage));
                monster.last_area_attack_ms = self.elapsed_ms;
            }
        }
        for (structure_id, damage) in attacks {
            let _ = self.damage_structure(structure_id, damage);
        }
    }

    fn advance_automatic_defenses(&mut self) {
        if !self.spawning_allowed() {
            return;
        }
        let mut available_supply = self.supply;
        for structure in &mut self.structures {
            if !structure.complete
                || !structure.automated
                || structure.hp <= 0
                || self.turret_operators.contains_key(&structure.id)
            {
                continue;
            }
            let (range, damage) = match structure.kind {
                StructureKind::MachineGun => (10_i32, 100),
                StructureKind::CloseDefenseGun => (12_i32, 150),
                _ => continue,
            };
            let Some((magazine, reload_ms, reload_cost)) = structure.kind.turret_ammo() else {
                continue;
            };
            if structure.ammo == 0 {
                if structure.reloading_until_ms == 0 {
                    if available_supply < reload_cost {
                        continue;
                    }
                    available_supply -= reload_cost;
                    structure.reloading_until_ms = self.elapsed_ms.saturating_add(reload_ms);
                    continue;
                }
                if self.elapsed_ms < structure.reloading_until_ms {
                    continue;
                }
                structure.ammo = magazine;
                structure.reloading_until_ms = 0;
            }
            if self.elapsed_ms.saturating_sub(structure.last_auto_fire_ms) < 250 {
                continue;
            }
            let target = self
                .monsters
                .iter()
                .enumerate()
                .filter(|(_, monster)| monster.hp > 0)
                .filter(|(_, monster)| {
                    (monster.x - structure.x)
                        .abs()
                        .max((monster.y - structure.y).abs())
                        <= range
                })
                .min_by_key(|(_, monster)| {
                    (monster.x - structure.x).abs() + (monster.y - structure.y).abs()
                })
                .map(|(index, _)| index);
            if let Some(index) = target {
                // CIWS switches its physical barrel to automatic target tracking.
                if structure.kind == StructureKind::CloseDefenseGun {
                    self.turret_aim.remove(&structure.id);
                }
                self.turret_targets
                    .insert(structure.id, self.monsters[index].id);
                self.monsters[index].hp = self.monsters[index].hp.saturating_sub(damage).max(0);
                structure.ammo = structure.ammo.saturating_sub(1);
                structure.last_auto_fire_ms = self.elapsed_ms;
            }
        }
        self.supply = available_supply;
    }

    fn advance_dog_bites(&mut self) {
        for dog in &mut self.monsters {
            if dog.kind != MonsterKind::Dog || dog.hp <= 0 || dog.suppressed_target.is_empty() {
                continue;
            }
            while dog.next_bite_ms > 0 && dog.next_bite_ms <= self.elapsed_ms {
                let elapsed_seconds =
                    dog.next_bite_ms.saturating_sub(dog.bite_started_at_ms) / 1_000;
                let damage = (19 + elapsed_seconds as i32).clamp(20, 25);
                self.pending_player_damage
                    .push((dog.suppressed_target.clone(), damage));
                dog.next_bite_ms = dog.next_bite_ms.saturating_add(1_000);
            }
        }
    }

    /// Automatic defenses damage monsters directly, so they must also run
    /// the same suppression-release transition as reported player damage.
    fn release_suppressions_from_destroyed_dogs(&mut self) {
        for dog in &mut self.monsters {
            if dog.kind != MonsterKind::Dog
                || dog.hp > 0
                || !dog.controls_suppression
                || dog.suppressed_target.is_empty()
            {
                continue;
            }
            self.released_suppressions
                .push(std::mem::take(&mut dog.suppressed_target));
            dog.controls_suppression = false;
        }
    }

    fn advance_monster_ship_attacks(&mut self) {
        if !self.spawning_allowed() {
            return;
        }
        let mut attacks: Vec<(String, i32)> = Vec::new();
        for kind in [MonsterKind::Flying, MonsterKind::Heavy, MonsterKind::Dog] {
            let mut retained = 0;
            for monster in &mut self.monsters {
                if monster.kind != kind || monster.hp <= 0 {
                    continue;
                }
                let near_ship = (monster.x - self.ship_x)
                    .abs()
                    .max((monster.y - self.ship_y).abs())
                    <= 1;
                if !near_ship {
                    continue;
                }
                retained += 1;
                if retained > 10
                    || self.elapsed_ms.saturating_sub(monster.last_ship_attack_ms) < 1_000
                {
                    continue;
                }
                let damage = match kind {
                    MonsterKind::Flying => 2,
                    MonsterKind::Heavy => 200,
                    MonsterKind::Dog => 25,
                };
                attacks.push((monster.owner_id.clone(), damage));
                monster.last_ship_attack_ms = self.elapsed_ms;
            }
        }
        for (owner, damage) in attacks {
            if !self.spawning_allowed() {
                break;
            }
            let _ = self.damage_ship_credited(&owner, damage);
        }
    }
}

const ACQUIRE_RADIUS: i32 = 8;

fn monster_strike_damage(kind: MonsterKind) -> i32 {
    match kind {
        MonsterKind::Flying => 2,
        MonsterKind::Heavy => 200,
        MonsterKind::Dog => 25,
    }
}

fn clear_monster_motion(monster: &mut ActivityMonster) {
    monster.arrived_at = None;
    monster.rally = None;
    monster.stop_on_arrival = false;
    monster.one_way_route = false;
    monster.route.clear();
    monster.route_index = 0;
    monster.route_direction = 1;
    monster.route_hold_until_ms = 0;
    monster.attack_area = None;
    monster.attack_player_id.clear();
    monster.attack_structure_id = 0;
}

fn nearest_player(
    combatants: &[(String, i32, i32)],
    x: i32,
    y: i32,
    radius: i32,
) -> Option<(String, i32, i32)> {
    combatants
        .iter()
        .filter(|(_, cx, cy)| (x - cx).abs().max((y - cy).abs()) <= radius)
        .min_by_key(|(_, cx, cy)| (x - cx).abs() + (y - cy).abs())
        .map(|(id, cx, cy)| (id.clone(), *cx, *cy))
}

fn structure_cells(kind: StructureKind, x: i32, y: i32) -> Vec<(i32, i32)> {
    let (width, height) = kind.footprint();
    (0..width)
        .flat_map(|dx| (0..height).map(move |dy| (x + dx, y + dy)))
        .collect()
}

fn structure_covers(structure: &ActivityStructure, x: i32, y: i32) -> bool {
    structure_cells(structure.kind, structure.x, structure.y).contains(&(x, y))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn showcase_ground_units_reverse_during_build_up() {
        let mut activity = PlanetDefenseActivity::new();
        activity.enable_developer_build_mode();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(PREPARE_MS);
        activity.developer_seed_monster_showcase();
        let start = activity.view().monsters;
        for ms in (100..=4000).step_by(100) {
            activity.advance_to(PREPARE_MS + ms);
        }
        let turn = activity.view().monsters;
        for ms in (4100..=8000).step_by(100) {
            activity.advance_to(PREPARE_MS + ms);
        }
        for (index, end) in activity.view().monsters.iter().enumerate() {
            if end.kind == MonsterKind::Flying {
                continue;
            }
            assert!((turn[index].x - start[index].x).abs() >= 3);
            assert!(
                (turn[index].x - end.x).abs() >= 2,
                "{:?}: {} -> {} -> {}",
                end.kind,
                start[index].pos_x_milli,
                turn[index].pos_x_milli,
                end.pos_x_milli
            );
        }
    }

    #[test]
    fn boundaries_follow_the_confirmed_schedule() {
        let mut activity = PlanetDefenseActivity::new();
        assert_eq!(activity.phase(), ActivityPhase::GlobalCeasefire);
        assert_eq!(
            activity.advance_to(PREPARE_MS),
            vec![ActivityEvent::BeganBuildUp]
        );
        assert!(activity.spawning_allowed());
        assert!(activity.monsters_range_limited());
        assert_eq!(
            activity.advance_to(BUILD_UP_END_MS),
            vec![ActivityEvent::BeganExtraction]
        );
        assert!(!activity.monsters_range_limited());
        assert_eq!(
            activity.advance_to(ACTIVITY_END_MS),
            vec![ActivityEvent::ShipExtractedCore]
        );
        assert!(activity.core_extracted());
        assert!(!activity.spawning_allowed());
        assert_eq!(
            activity.advance_to(GUARDIAN_RETURN_MS),
            vec![ActivityEvent::GuardiansReturned]
        );
        assert_eq!(activity.phase(), ActivityPhase::FreeForAll);
    }

    #[test]
    fn scheduled_skip_crosses_one_boundary_without_replaying_production() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".to_string()]);
        activity.advance_to(PREPARE_MS + 5_000);
        assert_eq!(activity.phase(), ActivityPhase::BuildUp);
        let spawned = activity.view().monsters.len();
        assert!(spawned > 0);
        let (target, label) = activity.next_scheduled_boundary().expect("next phase");
        assert_eq!((target, label), (BUILD_UP_END_MS, "phase.assault"));
        activity.prepare_time_skip(target);
        activity.advance_to(target);
        assert_eq!(activity.phase(), ActivityPhase::Extraction);
        assert!(!activity.monsters_range_limited());
        assert!(activity.view().monsters.len() <= spawned + 3);
        assert_eq!(
            activity.next_scheduled_boundary(),
            Some((ACTIVITY_END_MS, "phase.resolution"))
        );
        activity.prepare_time_skip(ACTIVITY_END_MS);
        activity.advance_to(ACTIVITY_END_MS);
        assert_eq!(activity.phase(), ActivityPhase::InvaderVictory);
        assert_eq!(
            activity.next_scheduled_boundary(),
            Some((GUARDIAN_RETURN_MS, "phase.freeForAll"))
        );
        activity.prepare_time_skip(GUARDIAN_RETURN_MS);
        activity.advance_to(GUARDIAN_RETURN_MS);
        assert_eq!(activity.phase(), ActivityPhase::FreeForAll);
        assert_eq!(activity.next_scheduled_boundary(), None);
    }

    #[test]
    fn final_alive_player_count_locks_the_construction_zone_at_ten_oclock() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(PREPARE_MS);
        activity.lock_build_extent(151);
        assert_eq!(activity.view().build_half_extent, 18);
        assert_eq!(activity.ship_position(), (50, 50));
    }

    #[test]
    fn early_ship_destruction_wins_for_guardians_and_blocks_later_transitions() {
        let mut activity = PlanetDefenseActivity::new();
        activity.advance_to(PREPARE_MS);
        assert_eq!(
            activity.damage_ship(SHIP_MAX_HP),
            Some(ActivityEvent::GuardiansWon)
        );
        assert_eq!(activity.phase(), ActivityPhase::GuardianVictory);
        assert!(!activity.spawning_allowed());
        assert_eq!(
            activity.advance_to(ACTIVITY_END_MS),
            Vec::<ActivityEvent>::new()
        );
        assert!(!activity.core_extracted());
    }

    #[test]
    fn supply_can_be_opened_below_capacity_and_overflow_is_discarded() {
        let mut activity = PlanetDefenseActivity::new();
        activity.advance_to(PREPARE_MS);
        assert!(activity.accept_supply_package(1_600));
        assert!(activity.accept_supply_package(1_600));
        assert!(activity.spend_supply(1_000));
        assert!(activity.accept_supply_package(1_600));
        assert_eq!(activity.supply(), 3_800);

        activity.supply = SHIP_SUPPLY_CAP - 1;
        assert!(activity.accept_supply_package(1_600));
        assert_eq!(activity.supply(), SHIP_SUPPLY_CAP);
        assert!(!activity.accept_supply_package(1));
    }

    #[test]
    fn build_requires_builder_and_finishes_at_the_confirmed_supply_cost() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 4);
        activity.advance_to(PREPARE_MS);
        assert_eq!(
            activity.choose_profession("builder", Profession::Engineer),
            Ok(())
        );
        assert!(activity.accept_supply_package(1_600));
        let id = activity
            .create_blueprint("builder", StructureKind::Wall, 50, 50)
            .unwrap();
        for _ in 0..10 {
            activity.construct("builder", id, 20).unwrap();
        }
        let structure = activity
            .view()
            .structures
            .into_iter()
            .find(|structure| structure.id == id)
            .unwrap();
        assert!(structure.complete);
        assert_eq!(structure.hp, 2_000);
        assert_eq!(structure.supplied, 200);
    }

    #[test]
    fn continuous_blueprints_share_edges_and_replicate_footings() {
        let mut world = PlanetDefenseActivity::new();
        world.configure_ship(100, 100, 1);
        world.enable_developer_build_mode();
        world.advance_to(PREPARE_MS);
        let mut placement = BuildPlacement {
            heading: 12345,
            origin: [50375, 50100],
            base: 500,
            pads: vec![[0, 0, 1000, 1000, 500]],
            supports: vec![],
        };
        let kind = StructureKind::Wall;
        let id = world.place_blueprint("builder", kind, 50, 50, 0, true, Some(placement.clone())).unwrap();
        let view = world.view();
        assert_eq!(view.structures.iter().find(|s| s.id == id).unwrap().placement.as_ref(), Some(&placement));
        placement.origin[0] += 999;
        assert_eq!(world.place_blueprint("builder", kind, 51, 50, 0, true, Some(placement.clone())), Err("structure_occupied"));
        placement.origin[0] += 1;
        assert!(world.place_blueprint("builder", kind, 51, 50, 0, true, Some(placement)).is_ok());
    }

    #[test]
    fn structures_stack_to_five_levels_and_collapse_when_their_support_is_destroyed() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("builder", Profession::Engineer)
            .unwrap();
        let base = activity
            .create_blueprint_at_level("builder", StructureKind::Wall, 50, 50, 0, true)
            .unwrap();
        let upper = activity
            .create_blueprint_at_level("builder", StructureKind::Wall, 50, 50, 1, true)
            .unwrap();
        assert_eq!(
            activity.create_blueprint_at_level("builder", StructureKind::Wall, 50, 50, 5, true),
            Err("build_height_limit")
        );
        activity.damage_structure(base, 200).unwrap();
        let top = activity
            .view()
            .structures
            .into_iter()
            .find(|structure| structure.id == upper)
            .unwrap();
        assert_eq!(top.hp, 0);
    }

    #[test]
    fn multi_tile_defense_requires_every_cell_of_its_foundation() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("builder", Profession::Engineer)
            .unwrap();
        activity.engineer_kill_count = 50;
        activity
            .create_blueprint_at_level("builder", StructureKind::Wall, 50, 50, 0, true)
            .unwrap();
        assert_eq!(
            activity.create_blueprint_at_level(
                "builder",
                StructureKind::CloseDefenseGun,
                50,
                50,
                1,
                true
            ),
            Err("unsupported_blueprint")
        );
        activity
            .create_blueprint_at_level("builder", StructureKind::Wall, 51, 50, 0, true)
            .unwrap();
        activity
            .create_blueprint_at_level("builder", StructureKind::Wall, 50, 51, 0, true)
            .unwrap();
        activity
            .create_blueprint_at_level("builder", StructureKind::Wall, 51, 51, 0, true)
            .unwrap();
        assert!(activity
            .create_blueprint_at_level("builder", StructureKind::CloseDefenseGun, 50, 50, 1, true)
            .is_ok());
    }

    #[test]
    fn engineer_kills_unlock_the_advanced_defense_blueprints() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("builder", Profession::Engineer)
            .unwrap();
        assert_eq!(
            activity.create_blueprint("builder", StructureKind::CloseDefenseGun, 50, 50),
            Err("blueprint_locked")
        );
        activity.engineer_kill_count = 50;
        assert!(activity
            .create_blueprint("builder", StructureKind::CloseDefenseGun, 50, 50)
            .is_ok());
        assert_eq!(
            activity.create_blueprint("builder", StructureKind::ArmorPiercingCannon, 51, 50),
            Err("blueprint_locked")
        );
        activity.engineer_kill_count = 300;
        assert!(activity
            .create_blueprint("builder", StructureKind::AntiAirGun, 54, 50)
            .is_ok());
    }

    #[test]
    fn supply_packages_are_drops_not_automatic_supply() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 4);
        activity.advance_to(PREPARE_MS);
        assert_eq!(activity.supply(), 0);
        let package = activity.view().supply_packages.pop().unwrap();
        assert_eq!(package.hp, SUPPLY_PACKAGE_HP);
        assert_eq!(activity.claim_supply_package(package.id), Ok(1_600));
        assert_eq!(activity.supply(), 1_600);
    }

    #[test]
    fn guardians_receive_their_monster_types_and_spawning_starts_on_landing() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 3);
        activity.assign_guardians(vec!["a".into(), "b".into(), "c".into()]);
        activity.advance_to(PREPARE_MS);
        let view = activity.view();
        assert_eq!(view.guardians.len(), 3);
        assert_eq!(view.monsters.len(), 3);
        assert!(view
            .monsters
            .iter()
            .any(|monster| monster.kind == MonsterKind::Dog && monster.owner_id == "c"));
    }

    #[test]
    fn each_guardian_fields_at_most_twenty_monsters_and_losses_refill_one_at_a_time() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 3);
        activity.assign_guardians(vec!["a".into(), "b".into(), "c".into()]);
        activity.advance_to(PREPARE_MS);
        let alive = |activity: &PlanetDefenseActivity, owner: &str| {
            activity.monsters.iter().filter(|m| m.hp > 0 && m.owner_id == owner).count()
        };
        let mut t = PREPARE_MS;
        // Ten minutes of BuildUp: far more spawn intervals than the cap.
        while t < PREPARE_MS + 600_000 {
            t += 250;
            activity.advance_to(t);
        }
        for owner in ["a", "b", "c"] {
            assert_eq!(alive(&activity, owner), MAX_MONSTERS_PER_GUARDIAN, "guardian {owner}");
        }
        // The dog guardian loses five: they come back one interval (5 s) apart,
        // not all at once.
        let dog_owner = activity.monsters.iter().find(|m| m.kind == MonsterKind::Dog).unwrap().owner_id.clone();
        for m in activity.monsters.iter_mut().filter(|m| m.owner_id == dog_owner).take(5) {
            m.hp = 0;
        }
        activity.advance_to(t + 100);
        let after_first = alive(&activity, &dog_owner);
        assert!(after_first <= MAX_MONSTERS_PER_GUARDIAN - 4, "a burst refilled {after_first}");
        activity.advance_to(t + 25_100);
        assert_eq!(alive(&activity, &dog_owner), MAX_MONSTERS_PER_GUARDIAN);
    }

    #[test]
    fn flying_fire_creates_three_expiring_patches_and_obeys_its_cooldown() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let flying = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Flying)
            .unwrap();
        // A newly spawned flyer fires immediately because its skill is ready.
        assert_eq!(activity.view().fire_zones.len(), 3);
        assert_eq!(
            activity.flying_fire("guardian", flying.id, 20, 20),
            Err("flying_fire_cooldown")
        );
        activity.advance_to(PREPARE_MS + 10_000);
        // The original patch expired, and the newly spawned flyer immediately
        // released its own ready skill.
        assert_eq!(activity.view().fire_zones.len(), 3);
        activity.advance_to(PREPARE_MS + 15_000);
        assert_eq!(activity.view().fire_zones.len(), 6);
    }

    #[test]
    fn active_fire_accepts_only_confirmed_damage_values_and_never_hurts_guardians() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let flying = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Flying)
            .unwrap();
        // The ready skill released on spawn, so its patches are already live.
        assert_eq!(flying.kind, MonsterKind::Flying);
        activity.fire_damage_player("victim", 20).unwrap();
        assert_eq!(activity.take_player_damage(), vec![("victim".into(), 20)]);
        assert_eq!(
            activity.fire_damage_player("victim", 15),
            Err("invalid_fire_damage")
        );
        assert_eq!(
            activity.fire_damage_player("guardian", 20),
            Err("guardian_immune")
        );
    }

    #[test]
    fn heavy_stomp_uses_two_damage_rings_and_cannot_hit_guardians() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let heavy = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Heavy)
            .unwrap();
        activity
            .heavy_stomp("guardian", heavy.id, "victim", 1_000)
            .unwrap();
        assert_eq!(activity.take_player_damage(), vec![("victim".into(), 200)]);
        activity.advance_to(PREPARE_MS + 4_000);
        activity
            .heavy_stomp("guardian", heavy.id, "victim", 2_000)
            .unwrap();
        assert_eq!(activity.take_player_damage(), vec![("victim".into(), 100)]);
        assert_eq!(
            activity.heavy_stomp("guardian", heavy.id, "guardian", 1_000),
            Err("guardian_immune")
        );
    }

    #[test]
    fn an_offline_guardians_slots_and_monsters_transfer_to_a_remaining_guardian() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 3);
        activity.assign_guardians(vec!["a".into(), "b".into(), "c".into()]);
        activity.advance_to(PREPARE_MS);
        assert!(activity
            .reassign_offline_guardians(&["a".into(), "c".into()])
            .is_empty());
        let view = activity.view();
        assert!(view
            .guardians
            .iter()
            .all(|guardian| guardian.player_id != "b"));
        assert!(view.monsters.iter().all(|monster| monster.owner_id != "b"));
        assert!(view
            .monsters
            .iter()
            .any(|monster| monster.kind == MonsterKind::Heavy && monster.owner_id == "a"));
    }

    #[test]
    fn guardian_control_is_retained_during_the_three_minute_reconnect_window() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 2);
        activity.assign_guardians(vec!["a".into(), "b".into()]);
        activity.advance_to(PREPARE_MS);
        activity.reconcile_connections(&["a".into()]);
        activity.advance_to(PREPARE_MS + RECONNECT_GRACE_MS - 1);
        activity.reconcile_connections(&["a".into()]);
        assert!(activity
            .reassign_expired_guardians(&["a".into()])
            .is_empty());
        assert!(activity
            .view()
            .guardians
            .iter()
            .any(|guardian| guardian.player_id == "b"));
        activity.advance_to(PREPARE_MS + RECONNECT_GRACE_MS);
        activity.reconcile_connections(&["a".into()]);
        activity.reassign_expired_guardians(&["a".into()]);
        let view = activity.view();
        assert!(view
            .guardians
            .iter()
            .all(|guardian| guardian.player_id != "b"));
        assert!(view.monsters.iter().all(|monster| monster.owner_id != "b"));
    }

    #[test]
    fn a_connected_participant_can_take_an_orphaned_guardian_slot() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["gone".into()]);
        assert_eq!(
            activity.reassign_offline_guardians(&["new".into()]),
            vec!["new"]
        );
        assert!(activity.is_guardian("new"));
    }

    #[test]
    fn medic_printer_batches_up_to_fifteen_then_completes_after_fifteen_seconds() {
        let mut activity = PlanetDefenseActivity::new();
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("medic", Profession::Medic)
            .unwrap();
        assert_eq!(activity.queue_print("spectator"), Err("print_ineligible"));
        for index in 0..17 {
            let id = format!("dead-{index}");
            activity
                .choose_profession(&id, Profession::Engineer)
                .unwrap();
            activity.queue_print(&id).unwrap();
        }
        activity.start_print("medic").unwrap();
        activity.advance_to(PREPARE_MS + 14_999);
        assert!(activity.take_printed().is_empty());
        activity.advance_to(PREPARE_MS + 15_000);
        assert_eq!(activity.take_printed().len(), 15);
        assert_eq!(activity.view().printer.queue.len(), 2);
    }

    #[test]
    fn only_guardians_can_damage_the_ship_and_the_immunity_zone_expands_past_building() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 4);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        assert_eq!(
            activity.damage_ship_by("invader", 100),
            Err("guardian_required")
        );
        assert_eq!(activity.damage_ship_by("guardian", 100), Ok(None));
        assert!(activity.in_immunity_zone(74.0, 50.0));
        assert!(!activity.in_immunity_zone(75.0, 50.0));
    }

    #[test]
    fn projectile_segments_stop_at_the_first_immunity_zone_contact() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        assert!(activity.segment_touches_immunity_zone(20.0, 50.5, 80.0, 50.5));
        assert!(!activity.segment_touches_immunity_zone(20.0, 10.0, 80.0, 10.0));
        assert!(activity.segment_touches_immunity_zone(26.0, 26.0, 26.5, 26.5));
    }

    #[test]
    fn medical_effects_are_limited_to_the_smaller_build_area() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        assert!(activity.in_build_area_point(60.5, 50.5));
        assert!(!activity.in_build_area_point(61.0, 50.5));
        // The immunity ring is intentionally larger than the healing area.
        assert!(activity.in_immunity_zone(70.0, 50.5));
    }

    #[test]
    fn repair_and_dismantle_change_supply_and_structure_without_refund() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("builder", Profession::Engineer)
            .unwrap();
        activity.accept_supply_package(1_600);
        let id = activity
            .create_blueprint("builder", StructureKind::Wall, 50, 50)
            .unwrap();
        activity.construct("builder", id, 20).unwrap();
        activity.construct("builder", id, 20).unwrap();
        let before = activity.supply();
        assert_eq!(activity.dismantle("builder", id), Ok(20));
        assert_eq!(activity.supply(), before);
        assert_eq!(activity.repair("builder", id), Ok(20));
        assert_eq!(activity.supply(), before - 20);
    }

    #[test]
    fn monsters_walk_when_idle_and_core_extraction_returns_them_home_then_clears_them() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let before = activity.view().monsters[0].clone();
        activity.advance_to(PREPARE_MS + 1_000);
        let after = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.id == before.id)
            .unwrap();
        assert_ne!((before.x, before.y), (after.x, after.y));
        activity.advance_to(ACTIVITY_END_MS);
        activity.advance_to(ACTIVITY_END_MS + 20_000);
        assert!(activity.view().monsters.is_empty());
    }

    #[test]
    fn rts_move_idles_on_arrival_queue_runs_once_and_patrol_bounces() {
        let at = |activity: &PlanetDefenseActivity, id: u64| {
            let monster = activity.view().monsters.into_iter().find(|monster| monster.id == id).unwrap();
            (monster.x, monster.stance)
        };
        // Step like the live server does (often), so arrival is seen on the following step.
        let run = |activity: &mut PlanetDefenseActivity, until: u64| {
            while activity.elapsed_ms < until {
                let next = (activity.elapsed_ms + 250).min(until);
                activity.advance_to(next);
            }
        };
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let dog = activity.view().monsters.into_iter().find(|monster| monster.kind == MonsterKind::Heavy).unwrap();
        let (x0, y) = (dog.x, dog.y);
        // Move then idle: stops at the point instead of carrying on to the ship.
        activity.move_monsters_then_idle("guardian", &[dog.id], x0 + 3, y).unwrap();
        run(&mut activity, PREPARE_MS + 6_000);
        assert_eq!(at(&activity, dog.id), (x0 + 3, MonsterStance::Stop));
        run(&mut activity, PREPARE_MS + 9_000);
        assert_eq!(at(&activity, dog.id).0, x0 + 3);
        // A queue: the current move first, then the queued point, then idle.
        activity.move_monsters_then_idle("guardian", &[dog.id], x0 + 4, y).unwrap();
        activity.queue_monster_move("guardian", &[dog.id], x0 + 6, y).unwrap();
        run(&mut activity, PREPARE_MS + 10_000);
        assert_eq!(at(&activity, dog.id).0, x0 + 4);
        run(&mut activity, PREPARE_MS + 14_000);
        assert_eq!(at(&activity, dog.id), (x0 + 6, MonsterStance::Stop));
        run(&mut activity, PREPARE_MS + 18_000);
        assert_eq!(at(&activity, dog.id).0, x0 + 6);
        // Patrol: out to the point and back to where it stood, again and again.
        activity.patrol_monsters("guardian", &[dog.id], x0 + 8, y).unwrap();
        // It touches each end and turns straight back, over and over, never leaving the line.
        let mut trace = Vec::new();
        for t in 1..=32 {
            run(&mut activity, PREPARE_MS + 18_000 + t * 250);
            trace.push(at(&activity, dog.id).0);
        }
        assert!(trace.iter().all(|x| (x0 + 6..=x0 + 8).contains(x)), "{trace:?}");
        assert!(trace.iter().filter(|x| **x == x0 + 8).count() >= 2, "{trace:?}");
        assert!(trace[8..].iter().filter(|x| **x == x0 + 6).count() >= 2, "{trace:?}");
    }

    /// Back-and-forth motion of bodies in a crowd that has nowhere to go: the
    /// path walked over 3 s beyond the net displacement, and how often a body's
    /// step reverses direction. (Measured at the live 60 Hz step.)
    fn crowd_jitter(activity: &mut PlanetDefenseActivity, ids: &[u64]) -> Vec<(u64, MonsterKind, MonsterStance, f64, u32)> {
        let pos = |a: &PlanetDefenseActivity| -> BTreeMap<u64, (i32, i32, MonsterKind, MonsterStance)> {
            a.monsters.iter().filter(|m| ids.contains(&m.id)).map(|m| (m.id, (m.pos_x_milli, m.pos_y_milli, m.kind, m.stance))).collect()
        };
        let mut last = pos(activity);
        let first = last.clone();
        let mut last_step: BTreeMap<u64, (i32, i32)> = BTreeMap::new();
        let mut path: BTreeMap<u64, f64> = BTreeMap::new();
        let mut reversals: BTreeMap<u64, u32> = BTreeMap::new();
        let end = activity.elapsed_ms + 3_000;
        while activity.elapsed_ms < end {
            let next = activity.elapsed_ms + 17;
            activity.advance_to(next);
            let now = pos(activity);
            for (id, &(x, y, _, _)) in &now {
                let Some(&(px, py, _, _)) = last.get(id) else { continue };
                let step = (x - px, y - py);
                if step == (0, 0) {
                    continue;
                }
                *path.entry(*id).or_default() += f64::from(step.0).hypot(f64::from(step.1));
                if let Some(&(sx, sy)) = last_step.get(id) {
                    if i64::from(sx) * i64::from(step.0) + i64::from(sy) * i64::from(step.1) < 0 {
                        *reversals.entry(*id).or_default() += 1;
                    }
                }
                last_step.insert(*id, step);
            }
            last = now;
        }
        let mut out: Vec<_> = last
            .iter()
            .map(|(id, &(x, y, kind, stance))| {
                // Back-and-forth only: the path walked beyond the net displacement.
                let net = first.get(id).map_or(0.0, |&(fx, fy, _, _)| f64::from(x - fx).hypot(f64::from(y - fy)));
                (*id, kind, stance, path.get(id).copied().unwrap_or(0.0) - net, reversals.get(id).copied().unwrap_or(0))
            })
            .collect();
        out.sort_by(|a, b| b.3.partial_cmp(&a.3).unwrap());
        out
    }

    #[test]
    fn settled_crowds_hold_still() {
        let run = |activity: &mut PlanetDefenseActivity, until: u64| {
            while activity.elapsed_ms < until {
                let next = (activity.elapsed_ms + 17).min(until);
                activity.advance_to(next);
            }
        };
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let warmup: u64 = std::env::var("JITTER_WARMUP_MS").ok().and_then(|v| v.parse().ok()).unwrap_or(300_000);
        run(&mut activity, PREPARE_MS + warmup);
        let ids: Vec<u64> = activity.monsters.iter().filter(|m| m.kind != MonsterKind::Flying).map(|m| m.id).collect();
        let report = |name: &str, rows: &[(u64, MonsterKind, MonsterStance, f64, u32)]| {
            let moving = rows.iter().filter(|r| r.4 > 0).count();
            eprintln!("JITTER {name}: {moving}/{} bodies reversed; worst:", rows.len());
            for r in rows.iter().take(5) {
                eprintln!("  #{} {:?} {:?} back-and-forth {:.0} milli in 3 s, {} reversals", r.0, r.1, r.2, r.3, r.4);
            }
        };
        let trace_id: u64 = std::env::var("TRACE_ID").ok().and_then(|v| v.parse().ok()).unwrap_or(0);
        TRACE_ID.with(|t| t.set(trace_id));
        let idle = crowd_jitter(&mut activity, &ids);
        TRACE_ID.with(|t| t.set(0));
        report("waiting on the rim (default march)", &idle);
        let centre = activity.monsters.iter().find(|m| m.kind == MonsterKind::Dog).map(|m| (m.x - 3, m.y - 3)).unwrap();
        activity.move_monsters_then_idle("guardian", &ids, centre.0, centre.1).unwrap();
        let start = activity.elapsed_ms;
        run(&mut activity, start + 30_000);
        let rally = crowd_jitter(&mut activity, &ids);
        report("rallied with an RTS move", &rally);
        // A settled rally does not move at all.
        let rally_rev = rally.iter().map(|r| r.4).max().unwrap_or(0);
        let rally_back = rally.iter().map(|r| r.3).fold(0.0_f64, f64::max);
        assert!(rally_rev == 0 && rally_back < 20.0, "a settled rally jitters: {rally_rev} reversals, {rally_back:.0} milli back and forth");
        // Nor does the pack waiting at its leash, which keeps taking in new
        // spawns (they appear beside the pack, not inside it).
        let reversing = idle.iter().filter(|r| r.4 > 0).count();
        let idle_back = idle.iter().map(|r| r.3).fold(0.0_f64, f64::max);
        assert!(
            reversing == 0 && idle_back < 20.0,
            "the waiting pack jitters: {reversing}/{} bodies reverse, {idle_back:.0} milli back and forth",
            idle.len()
        );
    }

    #[test]
    fn a_selected_group_reaches_a_right_click_together() {
        let run = |activity: &mut PlanetDefenseActivity, until: u64| {
            while activity.elapsed_ms < until {
                let next = (activity.elapsed_ms + 17).min(until);
                activity.advance_to(next);
            }
        };
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        run(&mut activity, PREPARE_MS + 200_000);
        let trace_id: u64 = std::env::var("TRACE_ID").ok().and_then(|v| v.parse().ok()).unwrap_or(0);
        TRACE_ID.with(|t| t.set(trace_id));
        for kind in [MonsterKind::Dog, MonsterKind::Heavy] {
            let ids: Vec<u64> = activity.monsters.iter().filter(|m| m.kind == kind && m.hp > 0).map(|m| m.id).collect();
            let pad = activity.monster_pad(kind);
            // Gather the group in a clump first, then send it off with one right-click.
            activity.move_monsters_then_idle("guardian", &ids, pad.0, pad.1).unwrap();
            let t = activity.elapsed_ms;
            run(&mut activity, t + 25_000);
            for (dx, dy) in [(10, 0), (-10, 6), (8, 12)] {
                let goal = (pad.0 + dx, pad.1 + dy);
                activity.move_monsters_then_idle("guardian", &ids, goal.0, goal.1).unwrap();
                let t = activity.elapsed_ms;
                // About 25 tiles of walking, detours round walls included.
                run(&mut activity, t + if kind == MonsterKind::Dog { 30_000 } else { 45_000 });
                let group: Vec<&ActivityMonster> = activity.monsters.iter().filter(|m| ids.contains(&m.id)).collect();
                let cx = group.iter().map(|m| f64::from(m.pos_x_milli)).sum::<f64>() / group.len() as f64 / 1000.0;
                let cy = group.iter().map(|m| f64::from(m.pos_y_milli)).sum::<f64>() / group.len() as f64 / 1000.0;
                let left_behind: Vec<String> = group
                    .iter()
                    .filter(|m| {
                        // Everyone stopped (none still pressing), each at the spot it
                        // was given: the click, or its place in the formation.
                        let own = m.arrived_at.unwrap_or(goal);
                        let d = (f64::from(m.pos_x_milli) / 1000.0 - (f64::from(own.0) + 0.5))
                            .hypot(f64::from(m.pos_y_milli) / 1000.0 - (f64::from(own.1) + 0.5));
                        m.stance != MonsterStance::Stop || d > 5.0
                    })
                    .map(|m| format!("#{} {:?} at ({},{})", m.id, m.stance, m.x, m.y))
                    .collect();
                eprintln!("GROUP {kind:?} x{} to {goal:?}: centre ({cx:.1},{cy:.1}), left behind {left_behind:?}", group.len());
                assert!(left_behind.is_empty(), "{kind:?} group to {goal:?}: {} left behind: {left_behind:?}", left_behind.len());
            }
        }
    }

    #[test]
    fn a_rallied_pack_settles_apart_and_units_leave_a_packed_pad() {
        let run = |activity: &mut PlanetDefenseActivity, until: u64| {
            while activity.elapsed_ms < until {
                let next = (activity.elapsed_ms + 17).min(until);
                activity.advance_to(next);
            }
        };
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        run(&mut activity, PREPARE_MS + 90_000);
        let ground: Vec<ActivityMonster> = activity
            .view()
            .monsters
            .into_iter()
            .filter(|m| m.owner_id == "guardian" && m.hp > 0 && m.kind != MonsterKind::Flying)
            .collect();
        assert!(ground.len() >= 12, "only {} ground monsters", ground.len());
        // A heavy standing in its packed pad walks out at its own pace.
        let heavy = ground.iter().find(|m| m.kind == MonsterKind::Heavy).unwrap().clone();
        let start = activity.elapsed_ms;
        activity.move_monsters_then_idle("guardian", &[heavy.id], heavy.x - 6, heavy.y).unwrap();
        run(&mut activity, start + 2_000);
        let moved = activity.view().monsters.into_iter().find(|m| m.id == heavy.id).unwrap();
        let gone = f64::from(heavy.pos_x_milli - moved.pos_x_milli) / 1000.0;
        if gone <= 1.4 {
            for m in activity.view().monsters.iter().filter(|m| m.kind != MonsterKind::Flying) {
                let d = f64::from(m.pos_x_milli - moved.pos_x_milli).hypot(f64::from(m.pos_y_milli - moved.pos_y_milli));
                if d < 2500.0 {
                    eprintln!("NEAR #{} {:?} {:?} d={d:.0} at ({},{}) target ({},{}) heavy at ({},{})", m.id, m.kind, m.stance, m.pos_x_milli, m.pos_y_milli, m.target_x, m.target_y, moved.pos_x_milli, moved.pos_y_milli);
                }
            }
        }
        assert!(gone > 1.4, "the heavy only got {gone} tiles out of its pad");
        // The whole pack sent to one tile fills in around it and settles.
        let ids: Vec<u64> = ground.iter().map(|m| m.id).collect();
        let (gx, gy) = (moved.x - 4, moved.y + 2);
        let start = activity.elapsed_ms;
        activity.move_monsters_then_idle("guardian", &ids, gx, gy).unwrap();
        run(&mut activity, start + 25_000);
        let pack: Vec<ActivityMonster> = activity.view().monsters.into_iter().filter(|m| ids.contains(&m.id)).collect();
        let moving = pack.iter().filter(|m| m.stance == MonsterStance::Move).count();
        let mut overlapping = Vec::new();
        for i in 0..pack.len() {
            for j in i + 1..pack.len() {
                let need = f64::from(monster_body(pack[i].kind).0 + monster_body(pack[j].kind).0);
                let dx = f64::from(pack[i].pos_x_milli - pack[j].pos_x_milli);
                let dy = f64::from(pack[i].pos_y_milli - pack[j].pos_y_milli);
                let ratio = dx.hypot(dy) / need;
                if ratio < 0.8 {
                    overlapping.push((pack[i].id, pack[i].stance, pack[j].id, pack[j].stance, (ratio * 100.0) as i32));
                }
            }
        }
        assert!(moving == 0 && overlapping.is_empty(), "{} of {} still moving; overlaps {overlapping:?}", moving, pack.len());
        // A plain move (walk there, then on to the ship) presses the pack into
        // the BuildUp perimeter; the bodies still keep apart while they wait there.
        let start = activity.elapsed_ms;
        activity.command_monsters("guardian", &ids, 100, 100).unwrap();
        run(&mut activity, start + 120_000);
        let pack: Vec<ActivityMonster> = activity.view().monsters.into_iter().filter(|m| ids.contains(&m.id)).collect();
        let mut worst = f64::MAX;
        for i in 0..pack.len() {
            for j in i + 1..pack.len() {
                let need = f64::from(monster_body(pack[i].kind).0 + monster_body(pack[j].kind).0);
                let dx = f64::from(pack[i].pos_x_milli - pack[j].pos_x_milli);
                let dy = f64::from(pack[i].pos_y_milli - pack[j].pos_y_milli);
                worst = worst.min(dx.hypot(dy) / need);
            }
        }
        assert!(worst >= 0.8, "bodies pressed to {worst:.2} of their size at the perimeter");
        // And the pack waiting at the rim stands still instead of shuffling round it.
        run(&mut activity, start + 123_000);
        let drift = activity
            .view()
            .monsters
            .into_iter()
            .filter_map(|m| pack.iter().find(|p| p.id == m.id).map(|p| {
                f64::from(m.pos_x_milli - p.pos_x_milli).hypot(f64::from(m.pos_y_milli - p.pos_y_milli))
            }))
            .fold(0.0_f64, f64::max);
        for m in activity.view().monsters.iter().filter(|m| ids.contains(&m.id)) {
            let p = pack.iter().find(|p| p.id == m.id).unwrap();
            let d = f64::from(m.pos_x_milli - p.pos_x_milli).hypot(f64::from(m.pos_y_milli - p.pos_y_milli));
            if d > 150.0 {
                eprintln!("DRIFT #{} {:?} {:?} ({},{}) -> ({},{}) target ({},{})", m.id, m.kind, m.stance, p.pos_x_milli, p.pos_y_milli, m.pos_x_milli, m.pos_y_milli, m.target_x, m.target_y);
            }
        }
        assert!(drift < 150.0, "a waiting body drifted {drift} milli-tiles in 3 s");
        // A heavy at the front of the waiting pack, ordered back out, gets
        // through the queue behind it instead of deadlocking against it.
        let view = activity.view();
        let (sx, sy) = (100 * 1000 + 500, 100 * 1000 + 500);
        let front = view
            .monsters
            .iter()
            .filter(|m| ids.contains(&m.id) && m.kind == MonsterKind::Heavy)
            .min_by_key(|m| i64::from(m.pos_x_milli - sx).pow(2) + i64::from(m.pos_y_milli - sy).pow(2))
            .unwrap()
            .clone();
        let start = activity.elapsed_ms;
        activity.move_monsters_then_idle("guardian", &[front.id], front.x - 8, front.y - 8).unwrap();
        run(&mut activity, start + 5_000);
        let out = activity.view().monsters.into_iter().find(|m| m.id == front.id).unwrap();
        let gone = f64::from(front.pos_x_milli - out.pos_x_milli).hypot(f64::from(front.pos_y_milli - out.pos_y_milli)) / 1000.0;
        assert!(gone > 1.5, "the front heavy only got {gone:.2} tiles back out through the pack");
    }

    #[test]
    fn rts_orders_past_the_buildup_limit_arrive_at_the_limit() {
        let at = |activity: &PlanetDefenseActivity, id: u64| {
            let monster = activity.view().monsters.into_iter().find(|monster| monster.id == id).unwrap();
            (monster.x, monster.y, monster.stance)
        };
        let run = |activity: &mut PlanetDefenseActivity, until: u64| {
            while activity.elapsed_ms < until {
                let next = (activity.elapsed_ms + 250).min(until);
                activity.advance_to(next);
            }
        };
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        assert!(activity.monsters_range_limited());
        let dog = activity.view().monsters.into_iter().find(|monster| monster.kind == MonsterKind::Dog).unwrap();
        let pad = activity.monster_pad(MonsterKind::Dog);
        let (x0, y0) = (dog.x, dog.y);
        assert!(y0 - 4 > pad.1 - 20);
        // Ordered 10 tiles past the northern limit: it walks to the limit and idles there.
        activity.move_monsters_then_idle("guardian", &[dog.id], x0, pad.1 - 30).unwrap();
        run(&mut activity, PREPARE_MS + ((y0 - (pad.1 - 20)) as u64 + 3) * 1_000);
        assert_eq!(at(&activity, dog.id), (x0, pad.1 - 20, MonsterStance::Stop));
        // Patrol from here to a point past the limit turns at the limit instead of stalling.
        activity.move_monsters_then_idle("guardian", &[dog.id], x0, pad.1 - 17).unwrap();
        let t = activity.elapsed_ms + 6_000;
        run(&mut activity, t);
        assert_eq!(at(&activity, dog.id), (x0, pad.1 - 17, MonsterStance::Stop));
        activity.patrol_monsters("guardian", &[dog.id], x0, pad.1 - 40).unwrap();
        let start = activity.elapsed_ms;
        let mut ys = Vec::new();
        for step in 1..=40 {
            run(&mut activity, start + step * 250);
            ys.push(at(&activity, dog.id).1);
        }
        assert!(ys.iter().all(|y| (pad.1 - 20..=pad.1 - 17).contains(y)), "{ys:?}");
        assert!(ys[8..].iter().any(|y| *y == pad.1 - 17), "{ys:?}");
    }

    #[test]
    fn rts_move_blocked_by_the_buildup_perimeter_stops_instead_of_hanging() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let dog = activity.view().monsters.into_iter().find(|monster| monster.kind == MonsterKind::Dog).unwrap();
        let (ship_x, ship_y) = activity.ship_position();
        // Straight at the ship: the perimeter stops it short, and it idles there.
        activity.move_monsters_then_idle("guardian", &[dog.id], ship_x, ship_y).unwrap();
        let mut t = PREPARE_MS;
        let mut last = (0, 0, MonsterStance::Move);
        while t < PREPARE_MS + 60_000 {
            t += 250;
            activity.advance_to(t);
            let m = activity.view().monsters.into_iter().find(|monster| monster.id == dog.id).unwrap();
            last = (m.x, m.y, m.stance);
            if m.stance == MonsterStance::Stop {
                break;
            }
        }
        assert_eq!(last.2, MonsterStance::Stop, "{last:?}");
        assert!((last.0 - ship_x).abs().max((last.1 - ship_y).abs()) > activity.build_half_extent + 2, "{last:?}");
    }

    #[test]
    fn guardian_routes_bounce_and_attack_areas_reacquire_structures() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let dog = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap();
        let base_y = dog.y;
        // Hounds run 2 tiles/s: each one-tile leg of the route takes 500 ms.
        activity
            .add_monster_waypoint("guardian", &[dog.id], 3, base_y, 0)
            .unwrap();
        activity
            .add_monster_waypoint("guardian", &[dog.id], 5, base_y, 0)
            .unwrap();
        activity.advance_to(PREPARE_MS + 500);
        assert_eq!(
            activity
                .view()
                .monsters
                .iter()
                .find(|monster| monster.id == dog.id)
                .unwrap()
                .x,
            3
        );
        activity.advance_to(PREPARE_MS + 1_000);
        assert_eq!(
            activity
                .view()
                .monsters
                .iter()
                .find(|monster| monster.id == dog.id)
                .unwrap()
                .x,
            4
        );
        activity.advance_to(PREPARE_MS + 1_500);
        assert_eq!(
            activity
                .view()
                .monsters
                .iter()
                .find(|monster| monster.id == dog.id)
                .unwrap()
                .x,
            5
        );
        activity.advance_to(PREPARE_MS + 2_000);
        assert_eq!(
            activity
                .view()
                .monsters
                .iter()
                .find(|monster| monster.id == dog.id)
                .unwrap()
                .x,
            4
        );

        let structure_id = 997;
        let dog_mut = activity
            .monsters
            .iter_mut()
            .find(|monster| monster.id == dog.id)
            .unwrap();
        dog_mut.x = 49;
        dog_mut.y = 50;
        activity.structures.push(ActivityStructure {
            placement: None,
            id: structure_id,
            kind: StructureKind::Wall,
            x: 50,
            y: 50,
            z: 0,
            attached: true,
            hp: 2_000,
            supplied: 200,
            complete: true,
            owner_id: "builder".into(),
            automated: false,
            last_auto_fire_ms: 0,
            ammo: 0,
            reloading_until_ms: 0,
        });
        activity
            .set_monster_attack_area("guardian", &[dog.id], 50, 50, 3)
            .unwrap();
        activity.advance_to(PREPARE_MS + 5_000);
        let wall = activity
            .view()
            .structures
            .into_iter()
            .find(|structure| structure.id == structure_id)
            .unwrap();
        assert_eq!(wall.hp, 1_975);
        activity
            .clear_monster_orders("guardian", &[dog.id])
            .unwrap();
        let view_dog = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.id == dog.id)
            .unwrap();
        assert!(view_dog.route.is_empty());
        assert!(view_dog.attack_area.is_none());
    }

    #[test]
    fn guardian_can_edit_or_remove_an_individual_shared_route_point() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let dog = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap();
        activity
            .add_monster_waypoint("guardian", &[dog.id], 3, dog.y, 0)
            .unwrap();
        activity
            .update_monster_waypoint("guardian", dog.id, 0, 8, dog.y + 1, 3_000)
            .unwrap();
        let edited = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.id == dog.id)
            .unwrap();
        assert_eq!(edited.route[0].x, 8);
        assert_eq!(edited.route[0].hold_ms, 3_000);
        assert_eq!(
            activity.remove_monster_waypoint("guardian", dog.id, 0),
            Ok(())
        );
        assert!(activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.id == dog.id)
            .unwrap()
            .route
            .is_empty());
    }

    #[test]
    fn walls_block_non_dogs_while_dogs_climb_and_wire_halves_step_rate() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        // Test collision after 09:20, once the deliberate early-game base
        // range limit no longer clamps an otherwise valid target.
        activity.advance_to(BUILD_UP_END_MS);
        let flying = activity
            .monsters
            .iter()
            .find(|monster| monster.kind == MonsterKind::Flying)
            .unwrap()
            .id;
        let dog = activity
            .monsters
            .iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap()
            .id;
        for monster in &mut activity.monsters {
            if monster.id == flying || monster.id == dog {
                monster.x = 49;
                monster.y = 50;
                monster.target_x = 51;
                monster.target_y = 50;
            }
        }
        activity.structures.push(ActivityStructure {
            placement: None,
            id: 996,
            kind: StructureKind::Wall,
            x: 50,
            y: 50,
            z: 0,
            attached: true,
            hp: 2_000,
            supplied: 200,
            complete: true,
            owner_id: "builder".into(),
            automated: false,
            last_auto_fire_ms: 0,
            ammo: 0,
            reloading_until_ms: 0,
        });
        activity.advance_to(BUILD_UP_END_MS + 1_000);
        assert_eq!(
            activity
                .monsters
                .iter()
                .find(|monster| monster.id == flying)
                .unwrap()
                .x,
            49
        );
        // Hounds climb the wall at their full 2 tiles/s.
        assert_eq!(
            activity
                .monsters
                .iter()
                .find(|monster| monster.id == dog)
                .unwrap()
                .x,
            51
        );
        activity.structures.clear();
        activity.structures.push(ActivityStructure {
            placement: None,
            id: 995,
            kind: StructureKind::Wire,
            x: 50,
            y: 50,
            z: 0,
            attached: true,
            hp: 500,
            supplied: 100,
            complete: true,
            owner_id: "builder".into(),
            automated: false,
            last_auto_fire_ms: 0,
            ammo: 0,
            reloading_until_ms: 0,
        });
        let now = activity.elapsed_ms;
        for monster in &mut activity.monsters {
            if monster.id == dog {
                monster.x = 49;
                monster.pos_x_milli = 49_500;
                monster.target_x = 51;
                monster.last_step_ms = now;
            }
        }
        // Open ground at 2 tiles/s reaches the wire in 250 ms, then the wire
        // halves it: one more second covers one tile, ending at 51.0.
        activity.advance_to(now + 250);
        activity.advance_to(now + 1_250);
        assert_eq!(
            activity
                .monsters
                .iter()
                .find(|monster| monster.id == dog)
                .unwrap()
                .pos_x_milli,
            51_000
        );
    }

    #[test]
    fn a_guardian_can_only_report_hits_for_its_own_monster() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into(), "other".into()]);
        activity.advance_to(PREPARE_MS);
        let monster = activity.view().monsters[0].id;
        assert_eq!(
            activity.damage_ship_by_monster("other", monster, 10),
            Err("monster_control_required")
        );
        assert_eq!(
            activity.damage_ship_by_monster("guardian", monster, 10),
            Ok(None)
        );
        assert_eq!(activity.ship_hp(), SHIP_MAX_HP - 10);
    }

    #[test]
    fn killing_the_controlling_dog_releases_its_victim() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let dog = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap();
        activity.dog_pounce("guardian", dog.id, "victim").unwrap();
        activity.advance_to(PREPARE_MS + 1_000);
        assert_eq!(activity.take_player_damage(), vec![("victim".into(), 20)]);
        activity.advance_to(PREPARE_MS + 6_000);
        assert_eq!(
            activity.take_player_damage().last(),
            Some(&("victim".into(), 25))
        );
        assert!(activity.damage_monster("invader", dog.id, 3_000).unwrap());
        assert_eq!(activity.player_view("invader").kill_gold, 20);
        assert_eq!(activity.take_released_suppressions(), vec!["victim"]);
        assert!(activity.take_released_suppressions().is_empty());
    }

    #[test]
    fn only_first_eligible_dog_owns_the_knockdown_and_heavy_is_bite_only() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let first = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap();
        activity.dog_pounce("guardian", first.id, "victim").unwrap();
        assert!(activity.dog_controls_target(first.id, "victim"));

        // A second dog spawns five seconds later. It bites the same target,
        // but must never become a second source of input suppression.
        activity.advance_to(PREPARE_MS + 5_000);
        let second = activity
            .view()
            .monsters
            .into_iter()
            .filter(|monster| monster.kind == MonsterKind::Dog && monster.id != first.id)
            .next()
            .unwrap();
        activity
            .dog_pounce("guardian", second.id, "victim")
            .unwrap();
        assert!(!activity.dog_controls_target(second.id, "victim"));
        assert!(activity
            .damage_monster("invader", second.id, 3_000)
            .unwrap());
        assert!(activity.take_released_suppressions().is_empty());
        assert!(activity.dog_controls_target(first.id, "victim"));

        activity
            .choose_profession("heavy", Profession::Heavy)
            .unwrap();
        let third = activity
            .view()
            .monsters
            .into_iter()
            .filter(|monster| {
                monster.kind == MonsterKind::Dog
                    && monster.id != first.id
                    && monster.id != second.id
            })
            .next();
        // There may not yet be a third spawn; an existing dog can instead
        // demonstrate the Heavy immunity after its first target is cleared.
        assert!(third.is_none());
        assert!(activity.damage_monster("invader", first.id, 3_000).unwrap());
        assert_eq!(activity.take_released_suppressions(), vec!["victim"]);
        let dog = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Dog && monster.hp > 0);
        assert!(dog.is_none());
        activity.advance_to(PREPARE_MS + 10_000);
        let heavy_biter = activity
            .view()
            .monsters
            .into_iter()
            .find(|monster| monster.kind == MonsterKind::Dog && monster.hp > 0)
            .unwrap();
        activity
            .dog_pounce("guardian", heavy_biter.id, "heavy")
            .unwrap();
        assert!(!activity.dog_controls_target(heavy_biter.id, "heavy"));
        activity.advance_to(PREPARE_MS + 11_000);
        assert!(activity
            .take_player_damage()
            .iter()
            .any(|hit| hit == &("heavy".into(), 20)));
    }

    #[test]
    fn activity_entities_are_damageable_and_blueprint_supply_tracks_damage() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("builder", Profession::Engineer)
            .unwrap();
        activity.accept_supply_package(1_600);
        let wall = activity
            .create_blueprint("builder", StructureKind::Wall, 50, 50)
            .unwrap();
        activity.construct("builder", wall, 20).unwrap();
        assert!(!activity.damage_structure(wall, 10).unwrap());
        let row = activity
            .view()
            .structures
            .into_iter()
            .find(|row| row.id == wall)
            .unwrap();
        assert_eq!((row.hp, row.supplied), (190, 10));
        let package = activity.view().supply_packages[0].id;
        assert!(activity
            .damage_supply_package(package, SUPPLY_PACKAGE_HP)
            .unwrap());
        assert_eq!(
            activity.claim_supply_package(package),
            Err("supply_package_destroyed")
        );
    }

    #[test]
    fn medic_heal_refreshes_one_non_stacking_ten_second_effect() {
        let mut activity = PlanetDefenseActivity::new();
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("medic", Profession::Medic)
            .unwrap();
        activity.medic_burst_heal("medic").unwrap();
        assert_eq!(
            activity.medic_burst_heal("medic"),
            Err("burst_heal_cooldown")
        );
        activity.advance_to(PREPARE_MS + 3_000);
        activity.medic_burst_heal("medic").unwrap();
        activity.medic_heal("medic", "target").unwrap();
        assert_eq!(
            activity.take_heals(),
            vec![("target".into(), 10, "medic".into())]
        );
        activity.advance_to(PREPARE_MS + 4_000);
        assert_eq!(
            activity.take_heals(),
            vec![("target".into(), 5, "medic".into())]
        );
        activity.medic_heal("medic", "target").unwrap();
        assert_eq!(
            activity.take_heals(),
            vec![("target".into(), 10, "medic".into())]
        );
        activity.advance_to(PREPARE_MS + 13_000);
        // The refresh owns one effect: no duplicate per-second recovery.
        let heals = activity.take_heals();
        assert_eq!(heals.len(), 9);
        assert!(heals
            .iter()
            .all(|row| row == &("target".into(), 5, "medic".into())));
    }

    #[test]
    fn structures_remain_for_thirty_seconds_then_clear_after_the_activity() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("builder", Profession::Engineer)
            .unwrap();
        let id = activity
            .create_blueprint("builder", StructureKind::Wall, 50, 50)
            .unwrap();
        assert!(id > 0);
        activity.advance_to(GUARDIAN_RETURN_MS);
        assert_eq!(activity.phase(), ActivityPhase::FreeForAll);
        assert_eq!(activity.view().structures.len(), 1);
        activity.advance_to(GUARDIAN_RETURN_MS + 29_999);
        assert_eq!(activity.view().structures.len(), 1);
        activity.advance_to(GUARDIAN_RETURN_MS + 30_000);
        assert!(activity.view().structures.is_empty());
    }

    #[test]
    fn only_ten_monsters_of_each_kind_attack_the_ship_per_second() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        // Duplicate near-ship dogs; the first ten may each bite for 25.
        let seed = activity
            .monsters
            .iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap()
            .clone();
        for index in 0..12 {
            let mut dog = seed.clone();
            dog.id = 100 + index;
            dog.x = activity.ship_x;
            dog.y = activity.ship_y;
            activity.monsters.push(dog);
        }
        activity.advance_to(PREPARE_MS + 1_000);
        assert_eq!(activity.ship_hp(), SHIP_MAX_HP - 250);
    }

    #[test]
    fn automatic_turrets_reload_from_shared_supply_before_resuming_fire() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        activity.monsters[0].x = activity.ship_x;
        activity.monsters[0].y = activity.ship_y;
        activity.supply = 100;
        activity.structures.push(ActivityStructure {
            placement: None,
            id: 999,
            kind: StructureKind::MachineGun,
            x: activity.ship_x,
            y: activity.ship_y,
            z: 0,
            attached: true,
            hp: 1_500,
            supplied: 600,
            complete: true,
            owner_id: "builder".into(),
            automated: true,
            last_auto_fire_ms: PREPARE_MS,
            ammo: 0,
            reloading_until_ms: 0,
        });
        activity.advance_to(PREPARE_MS + 250);
        let turret = activity
            .view()
            .structures
            .into_iter()
            .find(|structure| structure.id == 999)
            .unwrap();
        assert_eq!(activity.supply(), 0);
        assert_eq!(turret.ammo, 0);
        assert_eq!(turret.reloading_until_ms, PREPARE_MS + 4_250);
        activity.advance_to(PREPARE_MS + 4_250);
        let turret = activity
            .view()
            .structures
            .into_iter()
            .find(|structure| structure.id == 999)
            .unwrap();
        assert_eq!(turret.ammo, 99);
    }

    #[test]
    fn showcase_ciws_hits_and_respawns_all_four_air_targets() {
        let mut a = PlanetDefenseActivity::new();
        a.enable_developer_build_mode();
        a.configure_ship(100, 100, 1);
        a.advance_to(PREPARE_MS);
        a.developer_seed_structure_showcase(|_, _| true);
        a.developer_seed_monster_showcase();
        let gun = a
            .structures
            .iter()
            .find(|s| s.complete && s.kind == StructureKind::CloseDefenseGun)
            .unwrap()
            .clone();
        a.mount_turret("a", gun.id, gun.x as f32, gun.y as f32)
            .unwrap();
        let flyers: Vec<_> = a
            .monsters
            .iter()
            .filter(|m| m.kind == MonsterKind::Flying)
            .map(|m| (m.id, m.x, m.y))
            .collect();
        assert_eq!(flyers.len(), 4);
        for (index, &(id, x, y)) in flyers.iter().enumerate() {
            a.advance_to(PREPARE_MS + index as u64 * 300);
            let dx = f64::from(x - gun.x) - 0.5;
            let dz = f64::from(y - gun.y) - 0.5;
            let yaw = (-dx).atan2(-dz).to_degrees();
            let hp = a.monsters.iter().find(|m| m.id == id).unwrap().hp;
            let damage = a.fire_mounted("a", gun.id, Some(id), yaw, 16.0).unwrap();
            let monster = a.monsters.iter_mut().find(|m| m.id == id).unwrap();
            assert!(damage > 0);
            assert_eq!(monster.hp, hp - damage);
            monster.hp = 0;
        }
        a.advance_to(PREPARE_MS + 1_000);
        a.advance_to(PREPARE_MS + 4_000);
        for (id, x, y) in flyers {
            assert!(a
                .monsters
                .iter()
                .any(|m| m.id == id && m.hp > 0 && (m.x, m.y) == (x, y)));
        }
    }

    #[test]
    fn ciws_seat_accepts_every_heading_from_horizon_to_zenith() {
        let mut a = PlanetDefenseActivity::new();
        a.enable_developer_build_mode();
        a.configure_ship(100, 100, 1);
        a.advance_to(PREPARE_MS);
        a.developer_seed_structure_showcase(|_, _| true);
        let gun = a
            .structures
            .iter()
            .find(|s| s.complete && s.kind == StructureKind::CloseDefenseGun)
            .unwrap()
            .clone();
        a.mount_turret("a", gun.id, gun.x as f32, gun.y as f32)
            .unwrap();
        for yaw in [-180., -120., 0., 120., 180.] {
            for pitch in [0., 45., 90.] {
                a.aim_mounted("a", gun.id, yaw, pitch).unwrap();
            }
        }
        assert_eq!(a.aim_mounted("a", gun.id, 0., -1.), Err("turret_aim_limit"));
        assert_eq!(a.fire_mounted("a", gun.id, None, -160., 90.), Ok(0));
        a.leave_turret("a");
        a.note_combatants(Vec::new());
        a.mount_turret("b", gun.id, gun.x as f32, gun.y as f32).unwrap();
        assert_eq!(a.turret_aim[&gun.id], [-16000, 9000]);
    }

    #[test]
    fn idle_mounted_weapons_publish_the_last_operators_aim() {
        let mut world = PlanetDefenseActivity::new();
        world.enable_developer_build_mode();
        world.configure_ship(100, 100, 1);
        world.advance_to(PREPARE_MS);
        world.developer_seed_structure_showcase(|_, _| true);
        for kind in [StructureKind::MachineGun, StructureKind::ArmorPiercingCannon, StructureKind::AntiAirGun] {
            let gun = world.structures.iter().find(|s| s.complete && s.kind == kind).unwrap().clone();
            world.mount_turret("first", gun.id, gun.x as f32, gun.y as f32).unwrap();
            world.aim_mounted("first", gun.id, -34.5, 12.25).unwrap();
            world.leave_turret("first");
            world.note_combatants(Vec::new());
            assert_eq!(world.view().turret_aim.get(&gun.id), Some(&[-3450, 1225]));
            world.mount_turret("next", gun.id, gun.x as f32, gun.y as f32).unwrap();
            assert_eq!(world.view().turret_aim.get(&gun.id), Some(&[-3450, 1225]));
        }
    }

    #[test]
    fn mounted_gun_requires_a_nearby_free_seat_and_spends_ammo_on_misses() {
        let mut a = PlanetDefenseActivity::new();
        a.enable_developer_build_mode();
        a.configure_ship(100, 100, 1);
        a.advance_to(PREPARE_MS);
        a.developer_seed_structure_showcase(|_, _| true);
        a.developer_seed_monster_showcase();
        let gun = a
            .structures
            .iter()
            .find(|s| s.kind == StructureKind::MachineGun && s.complete)
            .unwrap()
            .clone();
        let x = gun.x as f32 + 0.5;
        let y = gun.y as f32 + 0.5;
        let wall = a
            .structures
            .iter()
            .find(|s| s.kind == StructureKind::Wall && s.complete)
            .unwrap();
        assert_eq!(a.mount_turret("a", wall.id, x, y), Err("turret_required"));
        assert_eq!(
            a.mount_turret("a", gun.id, x + 10., y),
            Err("turret_not_near")
        );
        a.mount_turret("a", gun.id, x, y).unwrap();
        assert_eq!(a.mount_turret("b", gun.id, x, y), Err("turret_occupied"));
        assert_eq!(
            a.fire_mounted("b", gun.id, None, 0., 0.),
            Err("turret_not_mounted")
        );
        assert_eq!(
            a.fire_mounted("a", gun.id, None, 61., 0.),
            Err("turret_aim_limit")
        );
        assert_eq!(
            a.fire_mounted("a", gun.id, None, 0., 15.01),
            Err("turret_aim_limit")
        );
        assert_eq!(a.fire_mounted("a", gun.id, None, 60., 15.), Ok(0));
        a.advance_to(PREPARE_MS + 300);
        let dog = a
            .monsters
            .iter_mut()
            .find(|m| m.kind == MonsterKind::Dog)
            .unwrap();
        dog.x = gun.x;
        dog.y = gun.y - 3;
        dog.pos_x_milli = gun.x * 1000 + 500;
        dog.pos_y_milli = dog.y * 1000 + 500;
        let target = dog.id;
        assert!(a.fire_mounted("a", gun.id, Some(target), 0., 0.).unwrap() >= 100);
        assert_eq!(
            a.structures.iter().find(|s| s.id == gun.id).unwrap().ammo,
            gun.ammo - 2
        );
        a.leave_turret("a");
        a.mount_turret("b", gun.id, x, y).unwrap();
        a.note_combatants(Vec::new());
        assert!(a.turret_operators.is_empty());
    }

    #[test]
    fn technician_manual_turret_fire_enforces_targeting_cooldown_and_reload() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        activity
            .choose_profession("tech", Profession::Technician)
            .unwrap();
        let monster_id = activity.monsters[0].id;
        activity.monsters[0].x = activity.ship_x + 1;
        activity.monsters[0].y = activity.ship_y;
        activity.structures.push(ActivityStructure {
            placement: None,
            id: 998,
            kind: StructureKind::MachineGun,
            x: activity.ship_x,
            y: activity.ship_y,
            z: 0,
            attached: true,
            hp: 1_500,
            supplied: 600,
            complete: true,
            owner_id: "builder".into(),
            automated: false,
            last_auto_fire_ms: 0,
            ammo: 1,
            reloading_until_ms: 0,
        });
        assert_eq!(
            activity.fire_turret("builder", 998, monster_id),
            Err("technician_required")
        );
        assert_eq!(activity.fire_turret("tech", 998, monster_id), Ok(100));
        assert_eq!(
            activity.fire_turret("tech", 998, monster_id),
            Err("turret_cooldown")
        );
        activity.supply = 100;
        activity.advance_to(PREPARE_MS + 250);
        assert_eq!(
            activity.fire_turret("tech", 998, monster_id),
            Err("turret_reloading")
        );
        assert_eq!(activity.supply(), 0);
        activity.advance_to(PREPARE_MS + 4_250);
        assert_eq!(activity.fire_turret("tech", 998, monster_id), Ok(100));

        activity.structures.push(ActivityStructure {
            placement: None,
            id: 997,
            kind: StructureKind::AntiAirGun,
            x: activity.ship_x,
            y: activity.ship_y,
            z: 0,
            attached: true,
            hp: 1_500,
            supplied: 800,
            complete: true,
            owner_id: "builder".into(),
            automated: false,
            last_auto_fire_ms: 0,
            ammo: 40,
            reloading_until_ms: 0,
        });
        activity.monsters[0].kind = MonsterKind::Dog;
        assert_eq!(
            activity.fire_turret("tech", 997, monster_id),
            Err("anti_air_target_required")
        );
    }

    #[test]
    fn profession_weapons_use_confirmed_damage_tables_and_engineer_kills_unlock() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let flying = activity
            .monsters
            .iter()
            .find(|monster| monster.kind == MonsterKind::Flying)
            .unwrap()
            .id;
        let dog = activity
            .monsters
            .iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap()
            .id;
        activity
            .choose_profession("heavy", Profession::Heavy)
            .unwrap();
        assert_eq!(
            activity.profession_attack_monster("heavy", flying),
            Ok(vec![(flying, 200)])
        );
        assert_eq!(
            activity.profession_attack_monster("heavy", flying),
            Err("profession_weapon_cooldown")
        );

        activity
            .choose_profession("tech", Profession::Technician)
            .unwrap();
        let flying_pos = activity
            .monsters
            .iter()
            .find(|monster| monster.id == flying)
            .map(|monster| (monster.x, monster.y))
            .unwrap();
        let dog_mut = activity
            .monsters
            .iter_mut()
            .find(|monster| monster.id == dog)
            .unwrap();
        dog_mut.x = flying_pos.0 + 1;
        dog_mut.y = flying_pos.1;
        let splash = activity.profession_attack_monster("tech", flying).unwrap();
        assert!(splash.contains(&(flying, 250)));
        assert!(splash.contains(&(dog, 125)));

        activity
            .choose_profession("engineer", Profession::Engineer)
            .unwrap();
        activity
            .monsters
            .iter_mut()
            .find(|monster| monster.id == dog)
            .unwrap()
            .hp = 20;
        assert_eq!(
            activity.profession_attack_monster("engineer", dog),
            Ok(vec![(dog, 20)])
        );
        assert_eq!(activity.engineer_kill_count, 1);
    }

    #[test]
    fn technician_critical_rolls_apply_the_one_point_five_multiplier() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        let flying = activity
            .monsters
            .iter()
            .find(|monster| monster.kind == MonsterKind::Flying)
            .unwrap()
            .id;
        let dog = activity
            .monsters
            .iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap()
            .id;
        let flying_position = activity
            .monsters
            .iter()
            .find(|monster| monster.id == flying)
            .map(|monster| (monster.x, monster.y))
            .unwrap();
        let dog_id = dog;
        let dog = activity
            .monsters
            .iter_mut()
            .find(|monster| monster.id == dog_id)
            .unwrap();
        dog.x = flying_position.0 + 1;
        dog.y = flying_position.1;
        activity
            .choose_profession("tech", Profession::Technician)
            .unwrap();
        // 67 + 37 = 104, the deterministic 4/100 critical roll.
        activity.critical_rng = 67;
        assert_eq!(
            activity.profession_attack_monster("tech", flying),
            Ok(vec![(flying, 375), (dog_id, 187)])
        );
    }

    #[test]
    fn guardians_can_destroy_the_shop_during_the_activity() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        assert_eq!(
            activity.damage_shop_by("invader", 1),
            Err("guardian_required")
        );
        for _ in 0..10 {
            activity.damage_shop_by("guardian", 100).unwrap();
        }
        let view = activity.view();
        assert!(view.shop_destroyed);
        assert_eq!(view.shop_hp, 0);
    }

    #[test]
    fn settlement_pays_effective_ship_damage_and_ceil_shared_shop_reward() {
        let mut activity = PlanetDefenseActivity::new();
        activity.assign_guardians(vec!["a".into(), "b".into(), "c".into()]);
        activity.advance_to(PREPARE_MS);
        for _ in 0..10 {
            activity.damage_shop_by("a", 100).unwrap();
        }
        activity.damage_ship_by("a", 100).unwrap();
        activity.damage_ship_by("b", 9_900).unwrap();
        let rewards = activity.take_rewards();
        // a: victory 500 + ship 10 + 20% contribution 2 + ceil(10/3) shop.
        assert_eq!(rewards.get("a"), Some(&516));
        // b: victory 500 + ship 990 + 20% contribution 198 + shop share.
        assert_eq!(rewards.get("b"), Some(&1_692));
        assert_eq!(rewards.get("c"), Some(&504));
    }

    #[test]
    fn guardian_death_requeues_a_base_respawn_after_sixty_seconds() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(PREPARE_MS);
        activity.guardian_died("guardian");
        activity.advance_to(PREPARE_MS + 59_999);
        assert!(activity.take_guardian_revives().is_empty());
        activity.advance_to(PREPARE_MS + 60_000);
        assert_eq!(activity.take_guardian_revives(), vec!["guardian"]);
        assert_eq!(activity.guardian_spawn("guardian"), Some((3, 2)));
    }

    #[test]
    fn guardian_attack_stop_and_hold_use_the_existing_strike() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        activity.assign_guardians(vec!["guardian".into()]);
        activity.advance_to(BUILD_UP_END_MS);
        let dog_id = activity
            .monsters
            .iter()
            .find(|monster| monster.kind == MonsterKind::Dog)
            .unwrap()
            .id;
        {
            let dog = activity
                .monsters
                .iter_mut()
                .find(|monster| monster.id == dog_id)
                .unwrap();
            dog.x = 30;
            dog.y = 30;
            dog.last_step_ms = BUILD_UP_END_MS;
        }
        activity.note_combatants(vec![("invader".into(), 32, 30)]);
        activity
            .attack_player("guardian", &[dog_id], "invader")
            .unwrap();
        assert!(activity
            .attack_player("guardian", &[dog_id], "guardian")
            .is_err());
        activity.advance_to(BUILD_UP_END_MS + 1_000);
        activity.note_combatants(vec![("invader".into(), 32, 30)]);
        activity.advance_to(BUILD_UP_END_MS + 2_000);
        let walked = activity
            .monsters
            .iter()
            .find(|monster| monster.id == dog_id)
            .unwrap()
            .x;
        assert!(walked > 30, "attack order should walk toward the enemy");
        assert!(activity
            .take_player_damage()
            .iter()
            .any(|(id, amount)| id == "invader" && *amount == 25));

        activity.stop_monsters("guardian", &[dog_id]).unwrap();
        activity.note_combatants(vec![]);
        let stopped_at = activity
            .monsters
            .iter()
            .find(|monster| monster.id == dog_id)
            .unwrap()
            .x;
        activity.advance_to(BUILD_UP_END_MS + 3_000);
        activity.advance_to(BUILD_UP_END_MS + 4_000);
        let (held_x, held_y) = {
            let dog = activity
                .monsters
                .iter()
                .find(|monster| monster.id == dog_id)
                .unwrap();
            assert_eq!(dog.stance, MonsterStance::Stop);
            assert_eq!(dog.x, stopped_at);
            (dog.x, dog.y)
        };

        activity.hold_monsters("guardian", &[dog_id]).unwrap();
        activity.note_combatants(vec![("invader".into(), held_x, held_y)]);
        activity.advance_to(BUILD_UP_END_MS + 5_000);
        let (stance, held_after) = {
            let dog = activity
                .monsters
                .iter()
                .find(|monster| monster.id == dog_id)
                .unwrap();
            (dog.stance, dog.x)
        };
        assert_eq!(stance, MonsterStance::Hold);
        assert_eq!(held_after, stopped_at);
        assert!(activity
            .take_player_damage()
            .iter()
            .any(|(id, amount)| id == "invader" && *amount == 25));
    }
}

#[cfg(test)]
mod ship_placement_tests {
    use super::PlanetDefenseActivity;
    use std::collections::BTreeSet;

    #[test]
    fn random_landing_avoids_blocked_tiles_and_varies() {
        // A 70x70 map with a solid block in the middle and a wall stripe.
        let blocked = |x: i32, y: i32| (25..45).contains(&x) && (25..45).contains(&y) || x == 52;
        let clear = |x: i32, y: i32| x > 0 && y > 0 && x < 69 && y < 69 && !blocked(x, y);
        let mut sites = BTreeSet::new();
        for seed in 1..40u64 {
            let mut activity = PlanetDefenseActivity::new();
            activity.place_ship(70, 70, 1, seed * 7919, clear);
            let (x, y) = activity.ship_position();
            for dy in -1..=1 {
                for dx in -1..=1 {
                    assert!(clear(x + dx, y + dy), "seed {seed} landed on a blocked tile at {x},{y}");
                }
            }
            sites.insert((x, y));
        }
        assert!(sites.len() > 10, "landing sites should vary, got {}", sites.len());
    }

    #[test]
    fn fully_blocked_random_area_falls_back_to_nearest_clear_tile() {
        // Only a small pocket near one corner is open.
        let clear = |x: i32, y: i32| (3..=6).contains(&x) && (3..=6).contains(&y);
        let mut activity = PlanetDefenseActivity::new();
        activity.place_ship(40, 40, 1, 12345, clear);
        let (x, y) = activity.ship_position();
        for dy in -1..=1 {
            for dx in -1..=1 {
                assert!(clear(x + dx, y + dy));
            }
        }
    }
}

#[cfg(test)]
mod separation_tests {
    use super::*;

    fn body(id: u64, kind: MonsterKind, x_milli: i32, y_milli: i32) -> ActivityMonster {
        let (x, y) = (x_milli.div_euclid(1000), y_milli.div_euclid(1000));
        ActivityMonster {
            id,
            kind,
            owner_id: "guardian".into(),
            hp: kind.hp(),
            x,
            y,
            pos_x_milli: x_milli,
            pos_y_milli: y_milli,
            target_x: x,
            target_y: y,
            route: Vec::new(),
            route_index: 0,
            route_direction: 1,
            route_hold_until_ms: 0,
            attack_area: None,
            last_area_attack_ms: 0,
            suppressed_target: String::new(),
            controls_suppression: false,
            last_step_ms: 0,
            bite_started_at_ms: 0,
            next_bite_ms: 0,
            last_ship_attack_ms: 0,
            last_skill_ms: 0,
            stance: MonsterStance::Stop,
            attack_player_id: String::new(),
            attack_structure_id: 0,
            attack_move_x: 0,
            attack_move_y: 0,
            stop_on_arrival: false,
            one_way_route: false,
                arrived_at: None,
                rally: None,
        }
    }

    fn gap(a: &ActivityMonster, b: &ActivityMonster) -> f64 {
        let dx = f64::from(a.pos_x_milli - b.pos_x_milli);
        let dy = f64::from(a.pos_y_milli - b.pos_y_milli);
        (dx * dx + dy * dy).sqrt()
    }

    #[test]
    fn stacked_monsters_spread_to_their_body_size() {
        let mut pack: Vec<ActivityMonster> = (0..6).map(|i| body(i + 1, MonsterKind::Dog, 10_500, 10_500)).collect();
        pack.push(body(7, MonsterKind::Heavy, 10_500, 10_500));
        for _ in 0..240 {
            separate_monsters(&mut pack, &BTreeMap::new(), |_, _, _| false);
        }
        for i in 0..pack.len() {
            for j in i + 1..pack.len() {
                let need = f64::from(monster_body(pack[i].kind).0 + monster_body(pack[j].kind).0);
                assert!(gap(&pack[i], &pack[j]) >= need * 0.9, "{} and {} still overlap", pack[i].id, pack[j].id);
            }
            // Tiles follow the continuous position, and idle monsters keep the nudged tile.
            assert_eq!((pack[i].x, pack[i].y), (pack[i].pos_x_milli.div_euclid(1000), pack[i].pos_y_milli.div_euclid(1000)));
            assert_eq!((pack[i].target_x, pack[i].target_y), (pack[i].x, pack[i].y));
        }
    }

    #[test]
    fn diagonal_runs_cover_the_same_ground_as_straight_runs() {
        for goal in [(20, 10), (20, 20), (10, 20)] {
            let mut m = body(1, MonsterKind::Heavy, 10_500, 10_500);
            integrate_motion(&mut m, goal.0, goal.1, 1_000, 1_000, |_, _| false);
            let moved = gap(&m, &body(2, MonsterKind::Heavy, 10_500, 10_500));
            assert!((moved - 1000.0).abs() <= 4.0, "{goal:?}: moved {moved}");
        }
    }

    #[test]
    fn a_move_order_ends_on_contact_with_the_crowd_at_its_goal() {
        // #1 already arrived at tile (10,10); #2 is sent there and bumps into it.
        let mut pair = vec![body(1, MonsterKind::Dog, 10_500, 10_500), body(2, MonsterKind::Dog, 11_200, 10_500)];
        pair[0].arrived_at = Some((10, 10));
        pair[1].stance = MonsterStance::Move;
        pair[1].stop_on_arrival = true;
        (pair[1].target_x, pair[1].target_y) = (10, 10);
        // A mover heading away from the resting body keeps going.
        let mut away = pair.clone();
        (away[1].target_x, away[1].target_y) = (20, 10);
        // An idle bystander that was never sent there is no reason to stop:
        // the mover flows round it (it used to end the whole group's move).
        let mut bystander = pair.clone();
        bystander[0].arrived_at = None;
        separate_monsters(&mut pair, &BTreeMap::new(), |_, _, _| false);
        separate_monsters(&mut away, &BTreeMap::new(), |_, _, _| false);
        separate_monsters(&mut bystander, &BTreeMap::new(), |_, _, _| false);
        assert_eq!(pair[1].stance, MonsterStance::Stop);
        assert_eq!((pair[1].target_x, pair[1].target_y), (pair[1].x, pair[1].y));
        assert_eq!(away[1].stance, MonsterStance::Move);
        assert_eq!(bystander[1].stance, MonsterStance::Move);
    }

    #[test]
    fn flyers_pass_over_ground_monsters_and_walls_hold() {
        let mut pair = vec![body(1, MonsterKind::Flying, 5_500, 5_500), body(2, MonsterKind::Heavy, 5_500, 5_500)];
        separate_monsters(&mut pair, &BTreeMap::new(), |_, _, _| false);
        assert_eq!(gap(&pair[0], &pair[1]), 0.0);
        let mut pair = vec![body(1, MonsterKind::Heavy, 5_900, 5_500), body(2, MonsterKind::Heavy, 5_950, 5_500)];
        for _ in 0..240 {
            separate_monsters(&mut pair, &BTreeMap::new(), |_, x, _| x >= 6);
        }
        assert!(pair.iter().all(|m| m.x <= 5), "a push never crosses a blocked tile");
    }
}
