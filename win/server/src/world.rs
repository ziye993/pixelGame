use std::collections::{BTreeMap, BTreeSet};

use serde::{Deserialize, Serialize};

pub const PROTOCOL_VERSION: u32 = 1;
pub const TICK_RATE_HZ: u32 = 60;
const INITIAL_HP: i32 = 100;
const RNG_SEED: u64 = 0x9E37_79B9_7F4A_7C15;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WorldConfig {
    pub world_id: String,
    pub tick_rate_hz: u32,
    pub room_ttl_sec: u64,
    /// Room was created as a self-play room (`sp_<mapId>` in the old server).
    pub self_play_room: bool,
    /// Matches the old AI self-play switch. Both this and `self_play_room` must be set.
    pub self_play_on: bool,
    pub self_play_bot_count: u32,
    /// Old `maxBots`. Zero means a self-play room still uses `self_play_bot_count`.
    pub max_bots: u32,
    pub bots_enabled: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum LifePhase {
    Selecting,
    Countdown,
    Alive,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Body {
    pub id: String,
    pub is_bot: bool,
    pub hp: i32,
    pub phase: LifePhase,
    pub life_token: u64,
    pub level: u8,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum WorldCommand {
    Connect { player_id: String },
    Disconnect { player_id: String, hard: bool },
    BeginCountdown { player_id: String },
    ActivateSpawn { player_id: String },
    SetBotRoster { levels: Vec<u8> },
    SetSelfPlay { on: bool },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum WorldEvent {
    Started { protocol_version: u32 },
    PlayerConnected { player_id: String, resumed: bool },
    BodyKept { player_id: String },
    PlayerRemoved { player_id: String },
    BotSpawned { player_id: String, level: u8 },
    BotRemoved { player_id: String },
    RegenScheduled { tick: u64 },
    RegenSkipped { tick: u64 },
    TickCompleted { tick: u64 },
    RoomExpired { idle_secs: u64 },
    Stopped { reason: StopReason },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum WorldPhase {
    Starting,
    Running,
    Stopped,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum StopReason {
    Shutdown,
    Expired,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Recovery {
    NotAvailable,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Health {
    pub phase: WorldPhase,
    pub tick: u64,
    pub next_event_seq: u64,
    pub sessions: usize,
    pub players: usize,
    pub stop_reason: Option<StopReason>,
    pub recovery: Recovery,
    pub tick_rate_hz: u32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Reject {
    pub code: &'static str,
}

pub type ApplyResult = Result<Vec<WorldEvent>, Reject>;

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SimSnapshot {
    pub tick: u64,
    pub next_event_seq: u64,
    pub regen_schedules: u64,
    pub bodies: BTreeMap<String, (i32, LifePhase, u64, bool, u8)>,
    pub active_bot_plan: Vec<u8>,
    pub roster: Vec<u8>,
    pub sessions: BTreeSet<String>,
    pub phase: WorldPhase,
    pub rng_state: u64,
    pub now_ms: u64,
    pub last_active_ms: u64,
    pub next_life_token: u64,
    pub next_bot_serial: u32,
    pub stop_reason: Option<StopReason>,
    pub self_play_on: bool,
}

pub struct World {
    config: WorldConfig,
    phase: WorldPhase,
    stop_reason: Option<StopReason>,
    tick: u64,
    next_event_seq: u64,
    now_ms: u64,
    last_active_ms: u64,
    bodies: BTreeMap<String, Body>,
    sessions: BTreeSet<String>,
    roster: Vec<u8>,
    active_bot_plan: Vec<u8>,
    regen_schedules: u64,
    next_life_token: u64,
    next_bot_serial: u32,
    rng_state: u64,
}

impl World {
    pub fn new(config: WorldConfig) -> Result<Self, Reject> {
        if !valid_world_id(&config.world_id) {
            return Err(Reject {
                code: "invalid_world_id",
            });
        }
        if config.tick_rate_hz == 0 {
            return Err(Reject {
                code: "invalid_tick_rate",
            });
        }
        Ok(Self {
            config,
            phase: WorldPhase::Starting,
            stop_reason: None,
            tick: 0,
            next_event_seq: 1,
            now_ms: 0,
            last_active_ms: 0,
            bodies: BTreeMap::new(),
            sessions: BTreeSet::new(),
            roster: Vec::new(),
            active_bot_plan: Vec::new(),
            regen_schedules: 0,
            next_life_token: 1,
            next_bot_serial: 1,
            rng_state: RNG_SEED,
        })
    }

    pub fn start(&mut self) -> ApplyResult {
        if self.phase != WorldPhase::Starting {
            return Err(Reject {
                code: "already_started",
            });
        }
        self.phase = WorldPhase::Running;
        Ok(vec![self.emit(WorldEvent::Started {
            protocol_version: PROTOCOL_VERSION,
        })])
    }

    pub fn shutdown(&mut self) -> ApplyResult {
        self.require_running()?;
        self.stop(StopReason::Shutdown);
        Ok(vec![self.emit(WorldEvent::Stopped {
            reason: StopReason::Shutdown,
        })])
    }

    pub fn advance_millis(&mut self, ms: u64) {
        self.now_ms = self.now_ms.saturating_add(ms);
    }

    pub fn apply(&mut self, command: WorldCommand) -> ApplyResult {
        self.require_running()?;
        match command {
            WorldCommand::Connect { player_id } => self.connect(player_id),
            WorldCommand::Disconnect { player_id, hard } => self.disconnect(player_id, hard),
            WorldCommand::BeginCountdown { player_id } => self.begin_countdown(player_id),
            WorldCommand::ActivateSpawn { player_id } => self.activate_spawn(player_id),
            WorldCommand::SetBotRoster { levels } => {
                self.roster = levels;
                self.touch();
                Ok(Vec::new())
            }
            WorldCommand::SetSelfPlay { on } => {
                self.config.self_play_on = on;
                self.touch();
                Ok(Vec::new())
            }
        }
    }

    pub fn tick(&mut self) -> ApplyResult {
        self.require_running()?;
        let keep_sp = self.self_play_running();
        if !keep_sp && self.sessions.is_empty() && self.idle_secs() > self.config.room_ttl_sec {
            let idle_secs = self.idle_secs();
            self.stop(StopReason::Expired);
            return Ok(vec![
                self.emit(WorldEvent::RoomExpired { idle_secs }),
                self.emit(WorldEvent::Stopped {
                    reason: StopReason::Expired,
                }),
            ]);
        }
        if keep_sp {
            self.last_active_ms = self.now_ms;
        }
        self.rng_state = step_rng(self.rng_state);

        let mut events = Vec::new();
        events.extend(self.sync_bots());
        self.tick = self.tick.saturating_add(1);
        if self.bodies.is_empty() {
            events.push(self.emit(WorldEvent::RegenSkipped { tick: self.tick }));
        } else {
            self.regen_schedules = self.regen_schedules.saturating_add(1);
            events.push(self.emit(WorldEvent::RegenScheduled { tick: self.tick }));
        }
        events.push(self.emit(WorldEvent::TickCompleted { tick: self.tick }));
        Ok(events)
    }

    pub fn world_id(&self) -> &str {
        &self.config.world_id
    }

    pub fn health(&self) -> Health {
        Health {
            phase: self.phase,
            tick: self.tick,
            next_event_seq: self.next_event_seq,
            sessions: self.sessions.len(),
            players: self.bodies.len(),
            stop_reason: self.stop_reason,
            recovery: Recovery::NotAvailable,
            tick_rate_hz: self.config.tick_rate_hz,
        }
    }

    pub fn snapshot(&self) -> SimSnapshot {
        SimSnapshot {
            tick: self.tick,
            next_event_seq: self.next_event_seq,
            regen_schedules: self.regen_schedules,
            bodies: self
                .bodies
                .iter()
                .map(|(id, body)| {
                    (
                        id.clone(),
                        (
                            body.hp,
                            body.phase,
                            body.life_token,
                            body.is_bot,
                            body.level,
                        ),
                    )
                })
                .collect(),
            active_bot_plan: self.active_bot_plan.clone(),
            roster: self.roster.clone(),
            sessions: self.sessions.clone(),
            phase: self.phase,
            rng_state: self.rng_state,
            now_ms: self.now_ms,
            last_active_ms: self.last_active_ms,
            next_life_token: self.next_life_token,
            next_bot_serial: self.next_bot_serial,
            stop_reason: self.stop_reason,
            self_play_on: self.config.self_play_on,
        }
    }

    pub fn from_snapshot(mut config: WorldConfig, state: SimSnapshot) -> Result<Self, Reject> {
        config.self_play_on = state.self_play_on;
        let mut world = Self::new(config)?;
        world.phase = state.phase;
        world.stop_reason = state.stop_reason;
        world.tick = state.tick;
        world.next_event_seq = state.next_event_seq;
        world.now_ms = state.now_ms;
        world.last_active_ms = state.last_active_ms;
        world.regen_schedules = state.regen_schedules;
        world.roster = state.roster;
        world.active_bot_plan = state.active_bot_plan;
        world.sessions = state.sessions;
        world.next_life_token = state.next_life_token;
        world.next_bot_serial = state.next_bot_serial;
        world.rng_state = state.rng_state;
        world.bodies = state
            .bodies
            .into_iter()
            .map(|(id, (hp, phase, life_token, is_bot, level))| {
                (
                    id.clone(),
                    Body {
                        id,
                        is_bot,
                        hp,
                        phase,
                        life_token,
                        level,
                    },
                )
            })
            .collect();
        Ok(world)
    }

    /// Frame length in nanoseconds: 1_000_000_000 / tick_rate_hz.
    pub fn step_ns(&self) -> u64 {
        1_000_000_000 / u64::from(self.config.tick_rate_hz)
    }

    fn connect(&mut self, player_id: String) -> ApplyResult {
        if !valid_player_id(&player_id) {
            return Err(Reject {
                code: "invalid_player_id",
            });
        }
        self.touch();
        if self.bodies.contains_key(&player_id) {
            self.sessions.insert(player_id.clone());
            return Ok(vec![self.emit(WorldEvent::PlayerConnected {
                player_id,
                resumed: true,
            })]);
        }
        let token = self.alloc_token();
        self.bodies.insert(
            player_id.clone(),
            Body {
                id: player_id.clone(),
                is_bot: false,
                hp: 0,
                phase: LifePhase::Selecting,
                life_token: token,
                level: 0,
            },
        );
        self.sessions.insert(player_id.clone());
        Ok(vec![self.emit(WorldEvent::PlayerConnected {
            player_id,
            resumed: false,
        })])
    }

    fn disconnect(&mut self, player_id: String, hard: bool) -> ApplyResult {
        if !self.bodies.contains_key(&player_id) {
            return Err(Reject {
                code: "unknown_player",
            });
        }
        self.sessions.remove(&player_id);
        let keep = !hard
            && self
                .bodies
                .get(&player_id)
                .map(|body| match body.phase {
                    LifePhase::Alive => body.hp > 0,
                    LifePhase::Countdown => true,
                    LifePhase::Selecting => false,
                })
                .unwrap_or(false);
        if keep {
            return Ok(vec![self.emit(WorldEvent::BodyKept { player_id })]);
        }
        self.bodies.remove(&player_id);
        Ok(vec![self.emit(WorldEvent::PlayerRemoved { player_id })])
    }

    fn begin_countdown(&mut self, player_id: String) -> ApplyResult {
        let Some(body) = self.bodies.get_mut(&player_id) else {
            return Err(Reject {
                code: "unknown_player",
            });
        };
        if body.is_bot || body.phase == LifePhase::Alive {
            return Err(Reject { code: "bad_phase" });
        }
        body.phase = LifePhase::Countdown;
        self.touch();
        Ok(Vec::new())
    }

    fn activate_spawn(&mut self, player_id: String) -> ApplyResult {
        let Some(body) = self.bodies.get_mut(&player_id) else {
            return Err(Reject {
                code: "unknown_player",
            });
        };
        if body.is_bot || matches!(body.phase, LifePhase::Alive) {
            return Err(Reject { code: "bad_phase" });
        }
        body.phase = LifePhase::Alive;
        body.hp = INITIAL_HP;
        self.touch();
        Ok(Vec::new())
    }

    fn sync_bots(&mut self) -> Vec<WorldEvent> {
        let plan = self.compute_active_plan();
        self.active_bot_plan = plan.clone();
        let mut events = Vec::new();
        if self.self_play_running() {
            while self.bot_ids().len() > plan.len() {
                let id = self.bot_ids().pop().expect("bot id");
                self.bodies.remove(&id);
                events.push(self.emit(WorldEvent::BotRemoved { player_id: id }));
            }
            while self.bot_ids().len() < plan.len() {
                events.push(self.spawn_bot(10));
            }
            return events;
        }

        let mut used = vec![false; plan.len()];
        let mut remove = Vec::new();
        for id in self.bot_ids() {
            let level = self.bodies.get(&id).map(|body| body.level).unwrap_or(1);
            if let Some(index) = plan
                .iter()
                .enumerate()
                .find(|(index, planned)| !used[*index] && **planned == level)
                .map(|(index, _)| index)
            {
                used[index] = true;
            } else {
                remove.push(id);
            }
        }
        for id in remove {
            self.bodies.remove(&id);
            events.push(self.emit(WorldEvent::BotRemoved { player_id: id }));
        }
        for (index, level) in plan.iter().enumerate() {
            if used[index] {
                continue;
            }
            events.push(self.spawn_bot(*level));
        }
        events
    }

    fn compute_active_plan(&self) -> Vec<u8> {
        if self.self_play_running() {
            return vec![10; self.self_play_desired()];
        }
        let mut plan = self.roster.clone();
        let humans = self.human_count();
        if humans == 0 {
            plan.clear();
        } else {
            let drop = humans.min(plan.len());
            plan.truncate(plan.len().saturating_sub(drop));
        }
        plan
    }

    fn self_play_desired(&self) -> usize {
        if !self.config.bots_enabled {
            return 0;
        }
        let count = self.config.self_play_bot_count.max(2) as usize;
        if self.config.max_bots == 0 {
            count
        } else {
            count.min(self.config.max_bots as usize)
        }
    }

    fn spawn_bot(&mut self, level: u8) -> WorldEvent {
        let id = format!("bot-{:08x}", self.next_bot_serial);
        self.next_bot_serial = self.next_bot_serial.saturating_add(1);
        let token = self.alloc_token();
        self.bodies.insert(
            id.clone(),
            Body {
                id: id.clone(),
                is_bot: true,
                hp: INITIAL_HP,
                phase: LifePhase::Alive,
                life_token: token,
                level,
            },
        );
        self.emit(WorldEvent::BotSpawned {
            player_id: id,
            level,
        })
    }

    fn human_count(&self) -> usize {
        self.bodies.values().filter(|body| !body.is_bot).count()
    }

    fn bot_ids(&self) -> Vec<String> {
        self.bodies
            .iter()
            .filter(|(_, body)| body.is_bot)
            .map(|(id, _)| id.clone())
            .collect()
    }

    fn self_play_running(&self) -> bool {
        self.config.self_play_room && self.config.self_play_on
    }

    fn idle_secs(&self) -> u64 {
        self.now_ms.saturating_sub(self.last_active_ms) / 1000
    }

    fn touch(&mut self) {
        self.last_active_ms = self.now_ms;
    }

    fn alloc_token(&mut self) -> u64 {
        let token = self.next_life_token;
        self.next_life_token = self.next_life_token.saturating_add(1);
        token
    }

    fn require_running(&self) -> Result<(), Reject> {
        if self.phase == WorldPhase::Running {
            Ok(())
        } else {
            Err(Reject {
                code: "not_running",
            })
        }
    }

    fn stop(&mut self, reason: StopReason) {
        self.phase = WorldPhase::Stopped;
        self.stop_reason = Some(reason);
        self.sessions.clear();
    }

    fn emit(&mut self, event: WorldEvent) -> WorldEvent {
        self.next_event_seq = self.next_event_seq.saturating_add(1);
        event
    }
}

fn valid_world_id(value: &str) -> bool {
    (1..=64).contains(&value.len()) && ascii_token(value)
}

fn valid_player_id(value: &str) -> bool {
    (8..=64).contains(&value.len()) && ascii_token(value)
}

fn step_rng(mut state: u64) -> u64 {
    state ^= state << 13;
    state ^= state >> 7;
    state ^= state << 17;
    state
}

fn ascii_token(value: &str) -> bool {
    value
        .chars()
        .all(|ch| ch.is_ascii_alphanumeric() || ch == '_' || ch == '-')
}

#[cfg(test)]
mod tests {
    use super::*;

    fn config(self_play_room: bool, self_play_on: bool) -> WorldConfig {
        WorldConfig {
            world_id: "map_test".into(),
            tick_rate_hz: TICK_RATE_HZ,
            room_ttl_sec: 1,
            self_play_room,
            self_play_on,
            self_play_bot_count: 2,
            max_bots: 0,
            bots_enabled: true,
        }
    }

    fn started(self_play_room: bool, self_play_on: bool) -> World {
        let mut world = World::new(config(self_play_room, self_play_on)).unwrap();
        world.start().unwrap();
        world
    }

    fn connect_alive(world: &mut World, player_id: &str) {
        world
            .apply(WorldCommand::Connect {
                player_id: player_id.into(),
            })
            .unwrap();
        world
            .apply(WorldCommand::ActivateSpawn {
                player_id: player_id.into(),
            })
            .unwrap();
    }

    #[test]
    fn fixed_tick_is_sixty_hz() {
        let world = started(false, false);
        assert_eq!(world.health().tick_rate_hz, 60);
        assert_eq!(world.step_ns(), 1_000_000_000 / 60);
        assert_eq!(world.health().tick, 0);
        assert_eq!(world.health().recovery, Recovery::NotAvailable);
    }

    #[test]
    fn last_human_hard_leave_clears_bots_and_skips_regen() {
        let mut world = started(false, false);
        connect_alive(&mut world, "human_01");
        world
            .apply(WorldCommand::SetBotRoster { levels: vec![5, 5] })
            .unwrap();
        let spawned = world.tick().unwrap();
        assert!(spawned
            .iter()
            .any(|event| matches!(event, WorldEvent::BotSpawned { .. })));
        assert_eq!(world.snapshot().active_bot_plan, vec![5]);
        assert_eq!(world.snapshot().regen_schedules, 1);

        world
            .apply(WorldCommand::Disconnect {
                player_id: "human_01".into(),
                hard: true,
            })
            .unwrap();
        let before = world.snapshot().regen_schedules;
        let events = world.tick().unwrap();
        assert!(events
            .iter()
            .any(|event| matches!(event, WorldEvent::BotRemoved { .. })));
        assert!(events
            .iter()
            .any(|event| matches!(event, WorldEvent::RegenSkipped { .. })));
        let snap = world.snapshot();
        assert!(snap.active_bot_plan.is_empty());
        assert!(snap.bodies.is_empty());
        assert_eq!(snap.roster, vec![5, 5]);
        assert_eq!(snap.regen_schedules, before);
    }

    #[test]
    fn soft_leave_of_a_living_human_keeps_the_body_and_the_bot_plan() {
        let mut world = started(false, false);
        connect_alive(&mut world, "human_01");
        world
            .apply(WorldCommand::SetBotRoster { levels: vec![5, 5] })
            .unwrap();
        world.tick().unwrap();
        world
            .apply(WorldCommand::Disconnect {
                player_id: "human_01".into(),
                hard: false,
            })
            .unwrap();
        world.tick().unwrap();
        let snap = world.snapshot();
        assert_eq!(snap.bodies["human_01"].0, INITIAL_HP);
        assert_eq!(snap.bodies["human_01"].1, LifePhase::Alive);
        assert!(snap.sessions.is_empty());
        assert_eq!(snap.active_bot_plan, vec![5]);
        assert!(snap.bodies.keys().any(|id| id.starts_with("bot-")));
    }

    #[test]
    fn empty_player_table_does_not_schedule_regen() {
        let mut world = started(false, false);
        let events = world.tick().unwrap();
        assert!(events
            .iter()
            .any(|event| matches!(event, WorldEvent::RegenSkipped { tick: 1 })));
        assert_eq!(world.snapshot().regen_schedules, 0);
        assert_eq!(world.snapshot().tick, 1);
    }

    #[test]
    fn idle_room_without_sessions_expires_and_a_later_tick_does_not_change_it() {
        let mut world = started(false, false);
        connect_alive(&mut world, "human_01");
        world
            .apply(WorldCommand::Disconnect {
                player_id: "human_01".into(),
                hard: true,
            })
            .unwrap();
        world.advance_millis(1_999);
        world.tick().unwrap();
        assert_eq!(world.health().phase, WorldPhase::Running);

        world.advance_millis(1);
        let before = world.snapshot();
        let events = world.tick().unwrap();
        assert!(events
            .iter()
            .any(|event| matches!(event, WorldEvent::RoomExpired { idle_secs: 2 })));
        assert_eq!(world.health().phase, WorldPhase::Stopped);
        assert_eq!(world.health().stop_reason, Some(StopReason::Expired));
        let rejected = world.tick().unwrap_err();
        assert_eq!(rejected.code, "not_running");
        let mut after = world.snapshot();
        after.next_event_seq = before.next_event_seq;
        let mut expected = before.clone();
        expected.phase = WorldPhase::Stopped;
        expected.sessions.clear();
        assert_eq!(after.tick, expected.tick);
        assert_eq!(after.regen_schedules, expected.regen_schedules);
        assert_eq!(after.bodies, expected.bodies);
        assert_eq!(world.health().recovery, Recovery::NotAvailable);
    }

    #[test]
    fn a_connected_idle_human_does_not_expire_the_room() {
        let mut world = started(false, false);
        connect_alive(&mut world, "human_01");
        world.advance_millis(5_000);
        world.tick().unwrap();
        assert_eq!(world.health().phase, WorldPhase::Running);
        assert_eq!(world.snapshot().regen_schedules, 1);
    }

    #[test]
    fn enabled_self_play_keeps_bots_and_ignores_ttl() {
        let mut world = started(true, true);
        world.advance_millis(5_000);
        world.tick().unwrap();
        assert_eq!(world.health().phase, WorldPhase::Running);
        assert_eq!(world.snapshot().active_bot_plan, vec![10, 10]);
        assert_eq!(world.snapshot().regen_schedules, 1);
        assert_eq!(world.bot_ids().len(), 2);
    }

    #[test]
    fn self_play_room_with_the_switch_off_still_expires() {
        let mut world = started(true, false);
        world.advance_millis(2_000);
        let events = world.tick().unwrap();
        assert!(events
            .iter()
            .any(|event| matches!(event, WorldEvent::RoomExpired { .. })));
        assert_eq!(world.health().phase, WorldPhase::Stopped);
        assert!(world.snapshot().bodies.is_empty());
    }

    #[test]
    fn reconnect_keeps_the_living_body() {
        let mut world = started(false, false);
        connect_alive(&mut world, "human_01");
        let token = world.snapshot().bodies["human_01"].2;
        world
            .apply(WorldCommand::Disconnect {
                player_id: "human_01".into(),
                hard: false,
            })
            .unwrap();
        let events = world
            .apply(WorldCommand::Connect {
                player_id: "human_01".into(),
            })
            .unwrap();
        assert_eq!(
            events,
            vec![WorldEvent::PlayerConnected {
                player_id: "human_01".into(),
                resumed: true,
            }]
        );
        let body = &world.snapshot().bodies["human_01"];
        assert_eq!(body.0, INITIAL_HP);
        assert_eq!(body.1, LifePhase::Alive);
        assert_eq!(body.2, token);
    }

    #[test]
    fn countdown_soft_leave_keeps_the_body_and_selecting_soft_leave_removes_it() {
        let mut world = started(false, false);
        world
            .apply(WorldCommand::Connect {
                player_id: "human_01".into(),
            })
            .unwrap();
        world
            .apply(WorldCommand::BeginCountdown {
                player_id: "human_01".into(),
            })
            .unwrap();
        world
            .apply(WorldCommand::Disconnect {
                player_id: "human_01".into(),
                hard: false,
            })
            .unwrap();
        assert_eq!(world.snapshot().bodies["human_01"].1, LifePhase::Countdown);

        world
            .apply(WorldCommand::Connect {
                player_id: "human_02".into(),
            })
            .unwrap();
        world
            .apply(WorldCommand::Disconnect {
                player_id: "human_02".into(),
                hard: false,
            })
            .unwrap();
        assert!(!world.snapshot().bodies.contains_key("human_02"));
    }

    #[test]
    fn invalid_commands_do_not_change_simulation_state() {
        let mut world = started(false, false);
        connect_alive(&mut world, "human_01");
        world.tick().unwrap();
        let before = world.snapshot();

        let bad_id = world.apply(WorldCommand::Connect {
            player_id: "short".into(),
        });
        assert_eq!(bad_id.unwrap_err().code, "invalid_player_id");

        let missing = world.apply(WorldCommand::ActivateSpawn {
            player_id: "human_99".into(),
        });
        assert_eq!(missing.unwrap_err().code, "unknown_player");

        let repeat = world.apply(WorldCommand::ActivateSpawn {
            player_id: "human_01".into(),
        });
        assert_eq!(repeat.unwrap_err().code, "bad_phase");

        assert_eq!(world.snapshot(), before);

        world.shutdown().unwrap();
        let stopped = world.snapshot();
        let after_stop = world.apply(WorldCommand::Disconnect {
            player_id: "human_01".into(),
            hard: true,
        });
        assert_eq!(after_stop.unwrap_err().code, "not_running");
        assert_eq!(world.snapshot().bodies, stopped.bodies);
        assert_eq!(world.snapshot().tick, stopped.tick);
        assert_eq!(world.snapshot().regen_schedules, stopped.regen_schedules);
    }

    #[test]
    fn commands_before_start_and_a_second_start_are_rejected() {
        let mut world = World::new(config(false, false)).unwrap();
        assert_eq!(world.health().phase, WorldPhase::Starting);
        assert_eq!(
            world
                .apply(WorldCommand::Connect {
                    player_id: "human_01".into(),
                })
                .unwrap_err()
                .code,
            "not_running"
        );
        world.start().unwrap();
        assert_eq!(world.start().unwrap_err().code, "already_started");
        assert_eq!(world.health().tick, 0);
    }

    #[test]
    fn event_sequence_starts_at_one_and_increases() {
        let mut world = World::new(config(false, false)).unwrap();
        assert_eq!(world.health().next_event_seq, 1);
        world.start().unwrap();
        assert_eq!(world.health().next_event_seq, 2);
        world.tick().unwrap();
        assert!(world.health().next_event_seq > 2);
    }
}
