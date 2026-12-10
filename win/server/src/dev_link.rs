//! Local development handshake. Loopback only. No browser and no Steam.
//!
//! The first line is a development credential, not a gameplay envelope.
//! The following line is a `vision` envelope from `Interest`. Coordinates in
//! that envelope are the ones the client may display.

use std::collections::{hash_map::Entry, HashMap};
use std::io::{Read, Write};
use std::net::{SocketAddr, TcpListener, TcpStream};
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, TrySendError};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

use serde::ser::{SerializeMap, Serializer};
use serde::Serialize;
use serde_json::value::{to_raw_value, RawValue};
use serde_json::{json, Map, Value};

use crate::slice::{command_from_message, error_line, recover, SliceLog, SliceOp, STEP_NS};
use crate::{
    ActivityPhase, ActorPose, DevelopmentIdentity, GateLimits, GateReject, Gateway,
    IdentityProvider, Interest, PlanetDefenseActivity, Profession, SessionIssuer, StructureKind,
    World, WorldConfig, TICK_RATE_HZ,
};

// Local-development cadence only. Production scheduling remains governed by
// the activity clock; the dev tool intentionally starts much faster.
const ACTIVITY_WARNING_SECONDS: u64 = 10;
/// Above this many monsters the full activity snapshot (every monster, every
/// structure) goes out on every third 60 Hz tick, 20 Hz, instead of every tick.
/// The ticks in between carry `activitySuperseded`, so clients keep the last
/// snapshot and keep extrapolating monster motion. At 330 monsters a snapshot is
/// ~190 KB: 60 Hz was ~11 MB/s per client and more JSON than a client can parse
/// while rendering; this also saves the server two of every three snapshot
/// clones and serialisations (Client-Trusted Architecture: less server work).
const CROWDED_ACTIVITY_MONSTERS: usize = 60;

fn camera_value(parsed: &Value, key: &str, min: f64, max: f64) -> Option<f64> {
    let value = parsed.get(key)?.as_f64()?;
    if value.is_finite() && (min..=max).contains(&value) {
        Some(value)
    } else {
        None
    }
}

#[derive(Clone, Debug)]
pub struct AuthoritativePose {
    pub world_id: String,
    pub x: f32,
    pub y: f32,
}

#[derive(Clone, Debug)]
pub struct DevReply {
    pub ok: bool,
    pub code: &'static str,
    pub player_id: String,
    pub lines: Vec<String>,
    pub tick: u64,
    pub x: f32,
    pub y: f32,
}

pub fn parse_bind(value: &str) -> Result<SocketAddr, GateReject> {
    let addr: SocketAddr = value.parse().map_err(|_| GateReject {
        code: "invalid_bind",
    })?;
    if !addr.ip().is_loopback() {
        return Err(GateReject {
            code: "invalid_bind",
        });
    }
    Ok(addr)
}

pub fn host_limits() -> GateLimits {
    GateLimits {
        max_bytes: 65_536,
        max_messages: 30,
        window_ms: 1_000,
    }
}

/// Dev-host cap for the slice loop. Two clients send input below this.
/// It is not a config-schema default.
pub fn slice_limits() -> GateLimits {
    GateLimits {
        max_bytes: 65_536,
        max_messages: 120,
        window_ms: 1_000,
    }
}

pub fn handle_hello(line: &str, pose: &AuthoritativePose) -> DevReply {
    let rejected = |code: &'static str| DevReply {
        ok: false,
        code,
        player_id: String::new(),
        lines: vec![json!({ "kind": "development-rejected", "code": code }).to_string()],
        tick: 0,
        x: pose.x,
        y: pose.y,
    };
    let value: Value = match serde_json::from_str(line) {
        Ok(value) => value,
        Err(_) => return rejected("bad_message"),
    };
    let Some(object) = value.as_object() else {
        return rejected("bad_message");
    };
    if object.get("kind").and_then(Value::as_str) != Some("development-hello") {
        return rejected("bad_message");
    }
    let world_id = object.get("worldId").and_then(Value::as_str).unwrap_or("");
    if world_id != pose.world_id {
        return rejected("world_mismatch");
    }
    let credential = object
        .get("credential")
        .and_then(Value::as_str)
        .unwrap_or("");
    let identity = match DevelopmentIdentity.resolve(credential) {
        Ok(identity) => identity,
        Err(error) => return rejected(error.code),
    };
    let session = match SessionIssuer::new(11).issue(&identity, world_id) {
        Ok(session) => session,
        Err(error) => return rejected(error.code),
    };
    let mut gate = match Gateway::new(world_id, host_limits()) {
        Ok(gate) => gate,
        Err(error) => return rejected(error.code),
    };
    if let Err(error) = gate.bind(session.clone()) {
        return rejected(error.code);
    }
    let mut world = match World::new(WorldConfig {
        world_id: world_id.to_string(),
        tick_rate_hz: TICK_RATE_HZ,
        room_ttl_sec: 300,
        self_play_room: false,
        self_play_on: false,
        self_play_bot_count: 2,
        max_bots: 0,
        bots_enabled: true,
    }) {
        Ok(world) => world,
        Err(_) => return rejected("bad_message"),
    };
    if world.start().is_err() || world.tick().is_err() {
        return rejected("bad_message");
    }
    let tick = world.health().tick;
    let mut area = Interest::new(world_id, 16, 16);
    area.upsert_actor(ActorPose {
        id: identity.player_id.clone(),
        x: pose.x,
        y: pose.y,
        aim: 0.0,
        elevation: 0.0,
        climb: 0,
        running: false,
        head_level: 0,
        skin: -1,
        hp: 100,
        alive: true,
        shop_id: None,
    });
    area.connect(&identity.player_id);
    let stats = area.publish(tick);
    let Some(packet) = stats.packets.into_iter().next() else {
        return rejected("bad_message");
    };
    let session_line = json!({
        "kind": "development-session",
        "token": session.token,
        "playerId": session.player_id,
        "worldId": session.world_id,
        "provider": session.provider,
        "secure": session.secure,
    })
    .to_string();
    DevReply {
        ok: true,
        code: "ok",
        player_id: identity.player_id,
        lines: vec![session_line, packet.json],
        tick,
        x: pose.x,
        y: pose.y,
    }
}

pub fn serve_one(listener: TcpListener, pose: AuthoritativePose) -> std::io::Result<DevReply> {
    listener.set_nonblocking(false)?;
    let (mut stream, _) = listener.accept()?;
    stream.set_read_timeout(Some(Duration::from_secs(10)))?;
    stream.set_write_timeout(Some(Duration::from_secs(10)))?;
    let line = read_line(&mut stream, 4_096)?;
    let reply = handle_hello(&line, &pose);
    for item in &reply.lines {
        stream.write_all(item.as_bytes())?;
        stream.write_all(b"\n")?;
    }
    stream.flush()?;
    let _ = stream.shutdown(std::net::Shutdown::Write);
    Ok(reply)
}

struct Live {
    slice: crate::slice::Slice,
    log: SliceLog,
    gate: Gateway,
    issuer: SessionIssuer,
    senders: Vec<ClientTx>,
    next_conn: u64,
    activity: Option<PlanetDefenseActivity>,
    activity_warning_until: Option<Instant>,
    activity_started_at: Option<Instant>,
    activity_phase_jump_at: Option<Instant>,
    activity_phase_jump_elapsed: u64,
    activity_phase_jump_label: String,
    activity_elapsed_bias_ms: u64,
    camera_line: Option<String>,
}

struct ClientTx {
    player_id: String,
    conn: u64,
    tx: mpsc::SyncSender<String>,
}

pub fn serve_slice(
    listener: TcpListener,
    dir: &Path,
    world_id: &str,
    seconds: u64,
    grant: Option<String>,
    roster: Vec<u8>,
    map: Option<SliceOp>,
    idle_sec: u64,
) -> std::io::Result<crate::slice::Slice> {
    let mut slice = recover(dir, world_id)?;
    // The current development build deliberately has no fog of war. This is
    // presentation/replication policy, not an anti-cheat setting.
    slice.set_no_fog(true);
    let log = SliceLog::open(dir)?;
    let gate = Gateway::new(world_id, slice_limits())
        .map_err(|error| std::io::Error::new(std::io::ErrorKind::InvalidData, error.code))?;
    let live = Arc::new(Mutex::new(Live {
        slice,
        log,
        gate,
        issuer: SessionIssuer::new(11),
        senders: Vec::new(),
        next_conn: 1,
        activity: None,
        activity_warning_until: None,
        activity_started_at: None,
        activity_phase_jump_at: None,
        activity_phase_jump_elapsed: 0,
        activity_phase_jump_label: String::new(),
        activity_elapsed_bias_ms: 0,
        camera_line: None,
    }));
    if roster.is_empty() {
        eprintln!("BOTS off");
    }
    // Map load and the roster are both part of opening a fresh room. Checking
    // applied_ops after the map op would always skip the roster.
    let fresh = live.lock().expect("slice").slice.applied_ops() == 0;
    if let Some(op) = map {
        if fresh {
            let mut live = live.lock().expect("slice");
            live.slice
                .apply(op)
                .map_err(|code| std::io::Error::new(std::io::ErrorKind::InvalidData, code))?;
        }
    }
    if !roster.is_empty() && fresh {
        let mut live = live.lock().expect("slice");
        let _ = live.slice.apply(SliceOp::SetRoster { levels: roster });
    }
    let grant = grant.filter(|weapon| crate::slice::weapon_known(weapon));
    let stop = Arc::new(AtomicBool::new(false));
    let freeze = Arc::new(AtomicBool::new(false));
    listener.set_nonblocking(true)?;
    let started = Instant::now();
    let mut next_tick = 1u64;
    let mut slowest_tick_ns = 0u128;
    let mut slowest_loop_ns = 0u128;
    let mut behind_ticks = 0u64;
    let mut behind_loops = 0u64;
    let mut tick_samples = Vec::new();
    let mut loop_samples = Vec::new();
    let mut distribution = (std::env::var_os("PIXDOG_QA_DISTRIBUTION_STATS").as_deref()
        == Some(std::ffi::OsStr::new("1")))
    .then(DistributionTiming::default);
    let mut last_busy = Instant::now();
    let mut threads = Vec::new();
    let limit = Duration::from_secs(seconds.max(1));
    while started.elapsed() < limit {
        {
            let live = live.lock().expect("slice");
            if live.senders.is_empty() {
                if idle_sec > 0 && last_busy.elapsed() >= Duration::from_secs(idle_sec) {
                    eprintln!("IDLE_STOP sec={idle_sec}");
                    break;
                }
            } else {
                last_busy = Instant::now();
            }
        }
        match listener.accept() {
            Ok((stream, _)) => {
                let live = Arc::clone(&live);
                let stop = Arc::clone(&stop);
                let freeze = Arc::clone(&freeze);
                let world_id = world_id.to_string();
                let grant = grant.clone();
                threads.push(thread::spawn(move || {
                    client_session(stream, live, stop, freeze, world_id, grant)
                }));
            }
            Err(error) if error.kind() == std::io::ErrorKind::WouldBlock => {}
            Err(error) => return Err(error),
        }
        let due = Duration::from_nanos(STEP_NS.saturating_mul(next_tick));
        if started.elapsed() >= due {
            let (packets, senders, publication) = {
                let mut live = live.lock().expect("slice");
                if live
                    .activity_warning_until
                    .is_some_and(|until| Instant::now() >= until)
                {
                    live.activity_warning_until = None;
                    // The 60-second notice is only a global warning.  Do not
                    // expose a half-started ceasefire activity to clients:
                    // when the warning ends, the landed ship and the first
                    // supply package arrive together and construction is live.
                    let (width, height, active_players) = live.slice.activity_arena();
                    let origin = live.slice.activity_origin();
                    let candidates = live.slice.activity_candidates();
                    let mut activity = PlanetDefenseActivity::new();
                    activity.enable_developer_build_mode();
                    activity.place_ship_in(origin, width, height, active_players, ship_seed(), |x, y| live.slice.placeable_ground(x, y));
                    activity.assign_guardians(candidates);
                    live.activity = Some(activity);
                    live.activity_started_at =
                        Some(Instant::now() - Duration::from_millis(crate::PREPARE_MS));
                    live.activity_elapsed_bias_ms = 0;
                    live.slice.set_ceasefire(false);
                    let targets: Vec<(String, mpsc::SyncSender<String>)> = live
                        .senders
                        .iter()
                        .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                        .collect();
                    let line = json!({"type":"activityStarted"}).to_string();
                    let lines: Vec<(String, String)> = targets
                        .iter()
                        .map(|(player_id, _)| (player_id.clone(), line.clone()))
                        .collect();
                    let _ = deliver(&lines, &targets);
                }
                if live
                    .activity_phase_jump_at
                    .is_some_and(|until| Instant::now() >= until)
                {
                    let target = live.activity_phase_jump_elapsed;
                    let label = std::mem::take(&mut live.activity_phase_jump_label);
                    live.activity_phase_jump_at = None;
                    let jumped = if let Some(activity) = live.activity.as_mut() {
                        activity.prepare_time_skip(target);
                        true
                    } else {
                        false
                    };
                    if jumped {
                        let current = live
                            .activity_started_at
                            .map(|started| {
                                started.elapsed().as_millis() as u64 + live.activity_elapsed_bias_ms
                            })
                            .unwrap_or(0);
                        if target > current {
                            live.activity_elapsed_bias_ms = live
                                .activity_elapsed_bias_ms
                                .saturating_add(target - current);
                        }
                        let targets: Vec<(String, mpsc::SyncSender<String>)> = live
                            .senders
                            .iter()
                            .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                            .collect();
                        let line = json!({
                            "type": "activityPhaseAdvanced",
                            "textKey": "activity.phase.entered",
                            "phaseKey": label,
                        })
                        .to_string();
                        let lines: Vec<(String, String)> = targets
                            .iter()
                            .map(|(player_id, _)| (player_id.clone(), line.clone()))
                            .collect();
                        let _ = deliver(&lines, &targets);
                    }
                }
                let activity_started_at = live.activity_started_at;
                let activity_elapsed_bias = live.activity_elapsed_bias_ms;
                let online_participants = live.slice.activity_candidates();
                let alive_participants = live.slice.activity_alive_player_count();
                let combatants = live.slice.activity_combatants();
                let (
                    activity_ceasefire,
                    printed,
                    heals,
                    player_damage,
                    guardian_revives,
                    released_suppressions,
                    ship_position,
                    rewards,
                    guardians_entering,
                    guardians_returning,
                    players_restoring,
                ) = if let (Some(activity), Some(activity_started_at)) =
                    (&mut live.activity, activity_started_at)
                {
                    activity.note_combatants(combatants);
                    let events = activity.advance_to(
                        activity_started_at.elapsed().as_millis() as u64 + activity_elapsed_bias,
                    );
                    if events
                        .iter()
                        .any(|event| matches!(event, crate::ActivityEvent::ShipExtractedCore))
                    {
                        activity.lock_build_extent(alive_participants);
                    }
                    activity.reconcile_connections(&online_participants);
                    let replacements = activity.reassign_expired_guardians(&online_participants);
                    let enter = events
                        .iter()
                        .any(|event| matches!(event, crate::ActivityEvent::BeganBuildUp));
                    let exit = events
                        .iter()
                        .any(|event| matches!(event, crate::ActivityEvent::GuardiansReturned));
                    let guardians_entering = if enter {
                        activity.guardian_ids()
                    } else {
                        replacements
                    };
                    (
                        activity.phase() == ActivityPhase::GlobalCeasefire,
                        activity.take_printed(),
                        activity.take_heals(),
                        activity.take_player_damage(),
                        activity.take_guardian_revives(),
                        activity.take_released_suppressions(),
                        activity.ship_position(),
                        activity.take_rewards(),
                        guardians_entering,
                        if exit {
                            activity.guardian_ids()
                        } else {
                            Vec::new()
                        },
                        if exit {
                            activity.participant_ids()
                        } else {
                            Vec::new()
                        },
                    )
                } else {
                    (
                        false,
                        Vec::new(),
                        Vec::new(),
                        Vec::new(),
                        Vec::new(),
                        Vec::new(),
                        (0, 0),
                        std::collections::BTreeMap::new(),
                        Vec::new(),
                        Vec::new(),
                        Vec::new(),
                    )
                };
                live.slice.set_ceasefire(activity_ceasefire);
                for player_id in printed {
                    live.slice
                        .activity_revive(&player_id, ship_position.0, ship_position.1);
                }
                for (player_id, amount, healer_id) in heals {
                    let max_hp = live
                        .activity
                        .as_ref()
                        .map(|activity| {
                            if activity.player_view(&player_id).profession == Profession::Heavy {
                                200
                            } else {
                                100
                            }
                        })
                        .unwrap_or(100);
                    let allowed = live.activity.as_ref().is_some_and(|activity| {
                        live.slice
                            .activity_player_position(&player_id)
                            .is_some_and(|(x, y)| activity.in_build_area_point(x, y))
                    });
                    if allowed {
                        let actual = live.slice.activity_heal(&player_id, amount, max_hp);
                        if let Some(activity) = live.activity.as_mut() {
                            activity.record_effective_healing(&healer_id, actual);
                        }
                    }
                }
                for (player_id, amount) in player_damage {
                    if live.slice.activity_damage_player(&player_id, amount) {
                        if let Some(activity) = live.activity.as_mut() {
                            activity.guardian_died(&player_id);
                        }
                    }
                }
                for player_id in guardian_revives {
                    if let Some((x, y)) = live
                        .activity
                        .as_ref()
                        .and_then(|activity| activity.guardian_spawn(&player_id))
                    {
                        live.slice.activity_revive_guardian(&player_id, x, y);
                    }
                }
                for player_id in released_suppressions {
                    live.slice.activity_clear_dog_suppress(&player_id);
                }
                for (player_id, gold) in rewards {
                    live.slice.activity_add_gold(&player_id, gold);
                }
                for player_id in &guardians_entering {
                    let destination = live
                        .activity
                        .as_ref()
                        .and_then(|activity| activity.guardian_spawn(player_id));
                    if let Some((x, y)) = destination {
                        live.slice.activity_enter_guardian(player_id, x, y);
                    }
                }
                let restore_shops =
                    !guardians_returning.is_empty() || !players_restoring.is_empty();
                for player_id in guardians_returning {
                    live.slice.activity_exit_guardian(&player_id);
                }
                for player_id in players_restoring {
                    live.slice.activity_restore_player(&player_id);
                }
                if restore_shops {
                    live.slice.activity_restore_shops();
                }
                let crowded = live
                    .activity
                    .as_ref()
                    .is_some_and(|activity| activity.monster_count() > CROWDED_ACTIVITY_MONSTERS);
                let activity_superseded = crowded && next_tick % 3 != 0;
                let activity_view = if activity_superseded {
                    None
                } else {
                    live.activity.as_ref().map(PlanetDefenseActivity::view)
                };
                let Live { slice, senders, .. } = &mut *live;
                let loop_started = Instant::now();
                slice
                    .apply(SliceOp::Tick)
                    .map_err(|code| std::io::Error::new(std::io::ErrorKind::InvalidData, code))?;
                let tick_ns = loop_started.elapsed().as_nanos();
                slowest_tick_ns = slowest_tick_ns.max(tick_ns);
                tick_samples.push(tick_ns);
                if tick_ns > STEP_NS as u128 {
                    behind_ticks = behind_ticks.saturating_add(1);
                    if behind_ticks == 1 {
                        eprintln!("BEHIND kind=tick tick={next_tick} ns={tick_ns}");
                    }
                }
                // Terrain stays on the 10Hz pass. Actor and monster positions go
                // out on every 60Hz tick so movement is not a once-per-snapshot hop.
                let publish_started = (distribution.is_some() && !senders.is_empty()).then(Instant::now);
                let packets = if next_tick % 6 == 0 {
                    slice.publish()
                } else {
                    slice.publish_motion()
                };
                let stamp_started = publish_started.map(|_| Instant::now());
                let seq_lines = stamp_lines(slice, &packets, activity_view.as_ref(), activity_superseded);
                let publication = publish_started.zip(stamp_started).map(|(publish, stamp)| {
                    (stamp.duration_since(publish).as_nanos(), stamp.elapsed().as_nanos())
                });
                let loop_ns = loop_started.elapsed().as_nanos();
                slowest_loop_ns = slowest_loop_ns.max(loop_ns);
                loop_samples.push(loop_ns);
                if loop_ns > STEP_NS as u128 {
                    behind_loops = behind_loops.saturating_add(1);
                    if behind_loops == 1 {
                        eprintln!("BEHIND kind=loop tick={next_tick} ns={loop_ns}");
                    }
                }
                let senders: Vec<(String, mpsc::SyncSender<String>)> = senders
                    .iter()
                    .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                    .collect();
                (seq_lines, senders, publication)
            };
            let enqueue_started = publication.map(|_| Instant::now());
            let stale = deliver(&packets, &senders);
            if let (Some(timing), Some((publish, stamp)), Some(enqueue)) =
                (&mut distribution, publication, enqueue_started)
            {
                timing.record(publish, stamp, enqueue.elapsed().as_nanos(), packets.len(), stale.len());
            }
            if !stale.is_empty() {
                let mut live = live.lock().expect("slice");
                for id in stale {
                    live.slice.mark_view_stale(&id);
                }
            }
            next_tick = next_tick.saturating_add(1);
        }
        thread::sleep(Duration::from_millis(1));
    }
    freeze.store(true, Ordering::Relaxed);
    let senders = {
        let mut live = live.lock().expect("slice");
        let packets = live.slice.publish();
        let lines = stamp_lines(
            &live.slice,
            &packets,
            live.activity
                .as_ref()
                .map(PlanetDefenseActivity::view)
                .as_ref(),
            false,
        );
        let senders: Vec<(String, mpsc::SyncSender<String>)> = live
            .senders
            .iter()
            .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
            .collect();
        (lines, senders)
    };
    let stale = deliver(&senders.0, &senders.1);
    if !stale.is_empty() {
        let mut live = live.lock().expect("slice");
        for id in stale {
            live.slice.mark_view_stale(&id);
        }
    }
    thread::sleep(Duration::from_millis(800));
    eprintln!(
        "TICK_NS max={slowest_tick_ns} p50={} p99={} LOOP_NS max={slowest_loop_ns} p50={} p99={} behind_ticks={behind_ticks} behind_loops={behind_loops}",
        percentile(&tick_samples, 0.50),
        percentile(&tick_samples, 0.99),
        percentile(&loop_samples, 0.50),
        percentile(&loop_samples, 0.99),
    );
    if let Some(timing) = distribution {
        timing.print();
    }
    stop.store(true, Ordering::Relaxed);
    for worker in threads {
        let _ = worker.join();
    }
    let live = live.lock().expect("slice");
    live.log.save_checkpoint(&live.slice)?;
    let restored = recover(dir, world_id)?;
    if restored.gameplay() != live.slice.gameplay() {
        return Err(std::io::Error::new(
            std::io::ErrorKind::InvalidData,
            "replay_mismatch",
        ));
    }
    Ok(restored)
}

fn stamp_lines(
    slice: &crate::slice::Slice,
    packets: &[crate::ViewPacket],
    activity: Option<&crate::ActivityView>,
    activity_superseded: bool,
) -> Vec<(String, String)> {
    let shared = (packets.len() > 1).then(|| SharedViewFields::new(slice, packets, activity));
    let mut lines = stamp_lines_with_fields(slice, packets, activity, shared.as_ref());
    if activity_superseded {
        // Between full snapshots: tell the client to keep its last activity state.
        for (_, line) in &mut lines {
            if line.starts_with('{') && line.len() > 2 {
                line.insert_str(1, "\"activitySuperseded\":true,");
            }
        }
    }
    lines
}

struct SharedResources {
    cells: Box<RawValue>,
    bombs: Box<RawValue>,
}

struct SharedViewFields {
    shops: Box<RawValue>,
    activity: Option<Box<RawValue>>,
    resources: Option<SharedResources>,
}

impl SharedViewFields {
    fn new(
        slice: &crate::Slice,
        packets: &[crate::ViewPacket],
        activity: Option<&crate::ActivityView>,
    ) -> Self {
        // A baked world's no-fog view is per-viewer (radius-limited), so it is
        // never shared between viewers.
        let resources = packets
            .iter()
            .filter(|_| slice.baked_world().is_none())
            .find(|packet| slice.show_world_without_fog(&packet.viewer_id))
            .map(|packet| SharedResources {
                cells: raw_snapshot_value(json!(slice.visible_cells(&packet.viewer_id))),
                bombs: raw_snapshot_value(json!(slice.visible_bombs(&packet.viewer_id))),
            });
        Self {
            shops: raw_snapshot_value(json!(slice.gameplay().shops)),
            activity: activity.map(|activity| raw_snapshot_value(json!(activity))),
            resources,
        }
    }
}

fn raw_snapshot_value(value: Value) -> Box<RawValue> {
    // Use the same Value conversion as the direct path, including nested key order.
    to_raw_value(&value).expect("a JSON Value must serialize")
}

struct StampedView<'a> {
    fields: &'a Map<String, Value>,
    shared: &'a SharedViewFields,
    resources: Option<&'a SharedResources>,
}

impl Serialize for StampedView<'_> {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        let mut object = serializer.serialize_map(Some(self.fields.len()))?;
        for (key, value) in self.fields {
            let reused = match key.as_str() {
                "shops" => Some(self.shared.shops.as_ref()),
                "activity" => self.shared.activity.as_deref(),
                "cells" => self.resources.map(|data| data.cells.as_ref()),
                "resourceBombs" => self.resources.map(|data| data.bombs.as_ref()),
                _ => None,
            };
            if let Some(fragment) = reused {
                object.serialize_entry(key, fragment)?;
            } else {
                object.serialize_entry(key, value)?;
            }
        }
        object.end()
    }
}

fn stamp_lines_with_fields(
    slice: &crate::Slice,
    packets: &[crate::ViewPacket],
    activity: Option<&crate::ActivityView>,
    shared: Option<&SharedViewFields>,
) -> Vec<(String, String)> {
    packets
        .iter()
        .map(|packet| {
            let shared_resources = shared
                .and_then(|fields| fields.resources.as_ref())
                .filter(|_| slice.show_world_without_fog(&packet.viewer_id));
            let mut value: Value = serde_json::from_str(&packet.json).unwrap_or(Value::Null);
            if let Some(object) = value.as_object_mut() {
                if let Some(activity) = activity {
                    let field = if shared.is_some() {
                        Value::Null
                    } else {
                        json!(activity)
                    };
                    object.insert("activity".to_string(), field);
                }
                object.insert("commandSeq".to_string(), json!(slice.applied_ops()));
                let gold = slice
                    .gameplay()
                    .players
                    .get(&packet.viewer_id)
                    .map(|body| body.gold)
                    .unwrap_or(0);
                object.insert("viewerGold".to_string(), json!(gold));
                let satiety = slice
                    .gameplay()
                    .players
                    .get(&packet.viewer_id)
                    .map(|body| body.pack.satiety)
                    .unwrap_or(0);
                object.insert("viewerSatiety".to_string(), json!(satiety));
                if let Some(body) = slice.gameplay().players.get(&packet.viewer_id) {
                    if body.hp > 0 && !body.inside {
                        let nearby: serde_json::Map<String, Value> = slice.gameplay().drops.iter()
                            .filter(|d| d.contents.is_some() && (body.x - d.x).hypot(body.y - d.y) <= crate::slice::PICKUP_RADIUS)
                            .map(|d| (d.id.clone(), json!(d.contents))).collect();
                        object.insert("lootBoxes".into(), Value::Object(nearby));
                    }
                    object.insert("viewerInside".to_string(), json!(body.inside));
                    object.insert(
                        "viewerMoveScale".to_string(),
                        json!(slice.viewer_movement_scale(&packet.viewer_id)),
                    );
                    object.insert("viewerShop".to_string(), json!(body.shop_id));
                }
                if let Some((damage, _, _)) = slice.client_combat_stats(&packet.viewer_id) {
                    object.insert("viewerMeleeDamage".to_string(), json!(damage));
                }
                if let Some(actors) = object.get_mut("actors").and_then(Value::as_array_mut) {
                    for actor in actors {
                        let stats = actor
                            .get("id")
                            .and_then(Value::as_str)
                            .and_then(|id| slice.client_combat_stats(id));
                        if let Some((_, armor, invincible)) = stats {
                            actor["armorReduction"] = json!(armor);
                            actor["protectionMs"] = json!(invincible);
                        }
                        if let Some(body) = actor
                            .get("id")
                            .and_then(Value::as_str)
                            .and_then(|id| slice.gameplay().players.get(id))
                        {
                            if body.inside {
                                actor["shopId"] = json!(body.shop_id);
                            }
                        }
                    }
                }
                let shots: Vec<_> = slice
                    .gameplay()
                    .bullets
                    .iter()
                    .filter(|bullet| {
                        bullet.owner_id == packet.viewer_id && bullet.client_launch.is_some()
                    })
                    .collect();
                object.insert("ownedShots".to_string(), json!(shots));
                let shops = if shared.is_some() {
                    Value::Null
                } else {
                    json!(slice.gameplay().shops)
                };
                object.insert("shops".to_string(), shops);
                object.insert("shopView".to_string(), slice.shop_view(&packet.viewer_id));
                if shared_resources.is_some() {
                    object.insert("cells".to_string(), Value::Null);
                    object.insert("resourceBombs".to_string(), Value::Null);
                } else {
                    object.insert(
                        "cells".to_string(),
                        json!(slice.visible_cells(&packet.viewer_id)),
                    );
                    object.insert(
                        "resourceBombs".to_string(),
                        json!(slice.visible_bombs(&packet.viewer_id)),
                    );
                }
                object.insert(
                    "ackInput".to_string(),
                    json!(slice.ack_input(&packet.viewer_id)),
                );
                if let Some(body) = slice.gameplay().players.get(&packet.viewer_id) {
                    let weapon = match body.active_slot {
                        1 => body.primary.clone(),
                        2 => body.secondary.clone(),
                        _ => crate::slice::melee_weapon(body).to_string(),
                    };
                    object.insert(
                        "viewerPhase".to_string(),
                        json!(format!("{:?}", body.phase)),
                    );
                    object.insert("viewerSlot".to_string(), json!(body.active_slot));
                    object.insert("viewerWeapon".to_string(), json!(weapon));
                    object.insert(
                        "viewerEngineer".to_string(),
                        json!(body.primary == "activity_engineer_laser"),
                    );
                    object.insert("viewerMag".to_string(), json!(body.ammo_in_mag));
                    object.insert("viewerReserve".to_string(), json!(body.ammo_reserve));
                    object.insert(
                        "viewerDogSuppressed".to_string(),
                        json!(body.pack.dog_suppressed),
                    );
                    object.insert("viewerApple".to_string(), json!(body.pack.apple));
                    object.insert("viewerInventory".into(), json!({
                        "brick": body.pack.brick, "iron": body.pack.iron, "food": body.pack.food,
                        "head": body.pack.head, "body": body.pack.body,
                        "spare": body.pack.spare,
                        "primaryAmmo": [body.primary_mag, body.primary_reserve],
                        "secondaryAmmo": [body.secondary_mag, body.secondary_reserve],
                        "primary": body.primary, "secondary": body.secondary,
                    }));
                    object.insert("viewerWood".to_string(), json!(body.pack.wood));
                    object.insert("viewerGrass".to_string(), json!(body.pack.grass));
                    object.insert("viewerUse".to_string(), json!(body.pack.use_item));
                    object.insert(
                        "viewerFood".to_string(),
                        json!({
                            "apple": body.pack.apple, "pie": body.pack.pie,
                            "wine": body.pack.wine, "bakedApple": body.pack.baked_apple,
                        }),
                    );
                    object.insert("viewerHp".to_string(), json!(body.hp));
                }
            }
            let line = match (shared, value.as_object()) {
                (Some(shared), Some(fields)) => serde_json::to_string(&StampedView {
                    fields,
                    shared,
                    resources: shared_resources,
                })
                .expect("a stamped JSON view must serialize"),
                _ => value.to_string(),
            };
            (packet.viewer_id.clone(), line)
        })
        .collect()
}

fn impact_path_touches_immunity_zone(activity: &PlanetDefenseActivity, message: &Value) -> bool {
    // Map harvesting uses the same destructible-cell rules as melee inside the base.
    // A report naming a player must still go through projectile path protection.
    if message.get("target").and_then(Value::as_str).is_none()
        && message.get("cell").and_then(Value::as_array).is_some_and(|xy| xy.len() == 2)
    {
        return false;
    }
    let Some(path) = message.get("path").and_then(Value::as_array) else {
        return false;
    };
    if path.len() != 4 {
        return false;
    }
    let Some(x0) = path[0].as_f64() else {
        return false;
    };
    let Some(y0) = path[1].as_f64() else {
        return false;
    };
    let Some(x1) = path[2].as_f64() else {
        return false;
    };
    let Some(y1) = path[3].as_f64() else {
        return false;
    };
    if !x0.is_finite() || !y0.is_finite() || !x1.is_finite() || !y1.is_finite() {
        return false;
    }
    activity.segment_touches_immunity_zone(x0 as f32, y0 as f32, x1 as f32, y1 as f32)
}

fn activity_action(
    activity: &mut PlanetDefenseActivity,
    player_id: &str,
    message: &Value,
) -> Result<(), &'static str> {
    let kind = message
        .get("type")
        .and_then(Value::as_str)
        .ok_or("bad_message")?;
    match kind {
        "activityChooseProfession" => {
            let profession = message
                .get("profession")
                .and_then(Value::as_str)
                .and_then(Profession::parse)
                .ok_or("bad_profession")?;
            activity.choose_profession(player_id, profession)
        }
        "activityDevChooseProfession" => {
            let profession = message
                .get("profession")
                .and_then(Value::as_str)
                .and_then(Profession::parse)
                .ok_or("bad_profession")?;
            activity.developer_choose_profession(player_id, profession)
        }
        "activityDevUnlockBlueprints" => activity.developer_unlock_all_blueprints(),
        "activityDevSetGuardian" => activity.developer_set_guardian(
            player_id,
            message
                .get("enabled")
                .and_then(Value::as_bool)
                .ok_or("bad_message")?,
        ),
        "activityClaimSupply" => {
            let id = message
                .get("packageId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?;
            activity.claim_supply_package(id).map(|_| ())
        }
        "activityBlueprint" => {
            let structure = message
                .get("structure")
                .and_then(Value::as_str)
                .and_then(StructureKind::parse)
                .ok_or("bad_structure")?;
            let x = message
                .get("x")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32;
            let y = message
                .get("y")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32;
            let z = message.get("z").and_then(Value::as_u64).unwrap_or(0) as u8;
            let attached = message
                .get("attached")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            activity
                .place_blueprint(player_id, structure, x, y, z, attached, message.get("placement").map(|p| serde_json::from_value(p.clone())).transpose().map_err(|_| "bad_message")?)
                .map(|_| ())
        }
        "activityConstruct" => {
            let id = message
                .get("structureId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?;
            let amount = message
                .get("amount")
                .and_then(Value::as_u64)
                .ok_or("bad_message")? as u32;
            activity.construct(player_id, id, amount).map(|_| ())
        }
        "activityTurretAuto" => {
            let id = message
                .get("structureId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?;
            let enabled = message
                .get("enabled")
                .and_then(Value::as_bool)
                .ok_or("bad_message")?;
            activity.set_turret_auto(player_id, id, enabled)
        }
        "activityLeaveTurret" => { activity.leave_turret(player_id); Ok(()) }
        "activityMountedAim" => activity.aim_mounted(player_id, message["structureId"].as_u64().ok_or("bad_message")?,
            message["yaw"].as_f64().ok_or("bad_message")?, message["pitch"].as_f64().ok_or("bad_message")?),
        "activityMountedShot" => activity.fire_mounted(player_id,
            message["structureId"].as_u64().ok_or("bad_message")?, message["monsterId"].as_u64(),
            message["yaw"].as_f64().ok_or("bad_message")?, message["pitch"].as_f64().ok_or("bad_message")?).map(|_| ()),
        "activityTurretFire" => activity
            .fire_turret(
                player_id,
                message
                    .get("structureId")
                    .and_then(Value::as_u64)
                    .ok_or("bad_message")?,
                message
                    .get("monsterId")
                    .and_then(Value::as_u64)
                    .ok_or("bad_message")?,
            )
            .map(|_| ()),
        "activityProfessionAttack" => activity
            .profession_attack_monster(
                player_id,
                message
                    .get("monsterId")
                    .and_then(Value::as_u64)
                    .ok_or("bad_message")?,
            )
            .map(|_| ()),
        "activityMonsterCommand" => {
            let ids = message
                .get("monsterIds")
                .and_then(Value::as_array)
                .ok_or("bad_message")?
                .iter()
                .filter_map(Value::as_u64)
                .collect::<Vec<_>>();
            let x = message
                .get("x")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32;
            let y = message
                .get("y")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32;
            let order = message
                .get("order")
                .and_then(Value::as_str)
                .unwrap_or("move");
            match order {
                "stop" => activity.stop_monsters(player_id, &ids),
                "hold" => activity.hold_monsters(player_id, &ids),
                "attackMove" => activity.attack_move_monsters(player_id, &ids, x, y),
                "attackPlayer" => {
                    let target = message
                        .get("targetId")
                        .and_then(Value::as_str)
                        .ok_or("bad_message")?;
                    activity.attack_player(player_id, &ids, target)
                }
                "attackStructure" => {
                    let structure_id = message
                        .get("structureId")
                        .and_then(Value::as_u64)
                        .ok_or("bad_message")?;
                    activity.attack_structure(player_id, &ids, structure_id)
                }
                // RTS command mode: queued moves, patrol, and moves that idle on arrival.
                "queueMove" => activity.queue_monster_move(player_id, &ids, x, y),
                "patrol" => activity.patrol_monsters(player_id, &ids, x, y),
                _ if message.get("idle").and_then(Value::as_bool) == Some(true) => {
                    activity.move_monsters_then_idle(player_id, &ids, x, y)
                }
                _ => activity.command_monsters(player_id, &ids, x, y),
            }
        }
        "activityMonsterWaypoint" => {
            let ids = message
                .get("monsterIds")
                .and_then(Value::as_array)
                .ok_or("bad_message")?
                .iter()
                .filter_map(Value::as_u64)
                .collect::<Vec<_>>();
            activity.add_monster_waypoint(
                player_id,
                &ids,
                message
                    .get("x")
                    .and_then(Value::as_i64)
                    .ok_or("bad_message")? as i32,
                message
                    .get("y")
                    .and_then(Value::as_i64)
                    .ok_or("bad_message")? as i32,
                message.get("holdMs").and_then(Value::as_u64).unwrap_or(0),
            )
        }
        "activityUpdateMonsterWaypoint" => activity.update_monster_waypoint(
            player_id,
            message
                .get("monsterId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?,
            message
                .get("waypointIndex")
                .and_then(Value::as_u64)
                .ok_or("bad_message")? as usize,
            message
                .get("x")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32,
            message
                .get("y")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32,
            message.get("holdMs").and_then(Value::as_u64).unwrap_or(0),
        ),
        "activityRemoveMonsterWaypoint" => activity.remove_monster_waypoint(
            player_id,
            message
                .get("monsterId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?,
            message
                .get("waypointIndex")
                .and_then(Value::as_u64)
                .ok_or("bad_message")? as usize,
        ),
        "activityMonsterAttackArea" => {
            let ids = message
                .get("monsterIds")
                .and_then(Value::as_array)
                .ok_or("bad_message")?
                .iter()
                .filter_map(Value::as_u64)
                .collect::<Vec<_>>();
            activity.set_monster_attack_area(
                player_id,
                &ids,
                message
                    .get("x")
                    .and_then(Value::as_i64)
                    .ok_or("bad_message")? as i32,
                message
                    .get("y")
                    .and_then(Value::as_i64)
                    .ok_or("bad_message")? as i32,
                message
                    .get("halfExtent")
                    .and_then(Value::as_i64)
                    .unwrap_or(3) as i32,
            )
        }
        "activityClearMonsterOrders" => {
            let ids = message
                .get("monsterIds")
                .and_then(Value::as_array)
                .ok_or("bad_message")?
                .iter()
                .filter_map(Value::as_u64)
                .collect::<Vec<_>>();
            activity.clear_monster_orders(player_id, &ids)
        }
        "activityDogPounce" => {
            let id = message
                .get("monsterId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?;
            let target = message
                .get("targetId")
                .and_then(Value::as_str)
                .ok_or("bad_message")?;
            activity.dog_pounce(player_id, id, target)
        }
        "activityFlyingFire" => activity.flying_fire(
            player_id,
            message
                .get("monsterId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?,
            message
                .get("x")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32,
            message
                .get("y")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32,
        ),
        "activityHeavyStomp" => activity.heavy_stomp(
            player_id,
            message
                .get("monsterId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?,
            message
                .get("targetId")
                .and_then(Value::as_str)
                .ok_or("bad_message")?,
            message
                .get("distanceMilli")
                .and_then(Value::as_u64)
                .ok_or("bad_message")? as u32,
        ),
        "activityFireDamage" => activity.fire_damage_player(
            message
                .get("targetId")
                .and_then(Value::as_str)
                .ok_or("bad_message")?,
            message
                .get("amount")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32,
        ),
        "activityDamageShip" => {
            let amount = message
                .get("amount")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32;
            activity.damage_ship_by(player_id, amount).map(|_| ())
        }
        "activityDamageShop" => {
            let amount = message
                .get("amount")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32;
            activity.damage_shop_by(player_id, amount).map(|_| ())
        }
        "activityMonsterDamageShip" => {
            let id = message
                .get("monsterId")
                .and_then(Value::as_u64)
                .ok_or("bad_message")?;
            let amount = message
                .get("amount")
                .and_then(Value::as_i64)
                .ok_or("bad_message")? as i32;
            activity
                .damage_ship_by_monster(player_id, id, amount)
                .map(|_| ())
        }
        "activityDamageMonster" => activity
            .damage_monster(
                player_id,
                message
                    .get("monsterId")
                    .and_then(Value::as_u64)
                    .ok_or("bad_message")?,
                message
                    .get("amount")
                    .and_then(Value::as_i64)
                    .ok_or("bad_message")? as i32,
            )
            .map(|_| ()),
        "activityDamageStructure" => activity
            .damage_structure(
                message
                    .get("structureId")
                    .and_then(Value::as_u64)
                    .ok_or("bad_message")?,
                message
                    .get("amount")
                    .and_then(Value::as_i64)
                    .ok_or("bad_message")? as i32,
            )
            .map(|_| ()),
        "activityDamageSupply" => activity
            .damage_supply_package(
                message
                    .get("packageId")
                    .and_then(Value::as_u64)
                    .ok_or("bad_message")?,
                message
                    .get("amount")
                    .and_then(Value::as_i64)
                    .ok_or("bad_message")? as i32,
            )
            .map(|_| ()),
        "activityMedicHeal" => activity.medic_heal(
            player_id,
            message
                .get("targetId")
                .and_then(Value::as_str)
                .ok_or("bad_message")?,
        ),
        "activityMedicBurstHeal" => activity.medic_burst_heal(player_id),
        "activityQueuePrint" => activity.queue_print(
            message
                .get("targetId")
                .and_then(Value::as_str)
                .ok_or("bad_message")?,
        ),
        "activityStartPrint" => activity.start_print(player_id),
        "activityRepair" => activity
            .repair(
                player_id,
                message
                    .get("structureId")
                    .and_then(Value::as_u64)
                    .ok_or("bad_message")?,
            )
            .map(|_| ()),
        "activityDismantle" => activity
            .dismantle(
                player_id,
                message
                    .get("structureId")
                    .and_then(Value::as_u64)
                    .ok_or("bad_message")?,
            )
            .map(|_| ()),
        _ => Err("unknown_activity_command"),
    }
}

fn deliver(
    lines: &[(String, String)],
    senders: &[(String, mpsc::SyncSender<String>)],
) -> Vec<String> {
    let mut stale = Vec::new();
    if lines.is_empty() || senders.is_empty() {
        return stale;
    }
    if let [(viewer, line)] = lines {
        // A command reply has one viewer. Avoid indexing the entire room.
        for (player_id, sender) in senders {
            if player_id == viewer && queue_full(sender, line) {
                stale.push(viewer.clone());
            }
        }
        return stale;
    }

    struct Recipients<'a> {
        first: &'a mpsc::SyncSender<String>,
        additional: Vec<&'a mpsc::SyncSender<String>>,
    }

    let mut recipients = HashMap::with_capacity(senders.len());
    for (player_id, sender) in senders {
        match recipients.entry(player_id.as_str()) {
            Entry::Vacant(slot) => {
                slot.insert(Recipients {
                    first: sender,
                    additional: Vec::new(),
                });
            }
            Entry::Occupied(mut slot) => slot.get_mut().additional.push(sender),
        }
    }
    for (viewer, line) in lines {
        let Some(group) = recipients.get(viewer.as_str()) else {
            continue;
        };
        for sender in std::iter::once(group.first).chain(group.additional.iter().copied()) {
            if queue_full(sender, line) {
                stale.push(viewer.clone());
            }
        }
    }
    stale
}

fn queue_full(sender: &mpsc::SyncSender<String>, line: &str) -> bool {
    matches!(sender.try_send(line.to_owned()), Err(TrySendError::Full(_)))
}

fn client_session(
    mut stream: TcpStream,
    live: Arc<Mutex<Live>>,
    stop: Arc<AtomicBool>,
    freeze: Arc<AtomicBool>,
    world_id: String,
    grant: Option<String>,
) {
    // On Windows the accepted socket can inherit the polling listener's nonblocking
    // mode. The session uses blocking, time-limited writes while clients load the map.
    if let Err(error) = stream.set_nonblocking(false) {
        eprintln!("client socket setup: {error}");
        return;
    }
    let _ = stream.set_nodelay(true);
    let _ = stream.set_read_timeout(Some(Duration::from_millis(5)));
    let _ = stream.set_write_timeout(Some(Duration::from_secs(2)));
    let mut pending = Vec::new();
    let mut client_lines = 0u64;
    let hello_deadline = Instant::now() + Duration::from_secs(10);
    let hello = loop {
        if stop.load(Ordering::Relaxed) || Instant::now() >= hello_deadline {
            return;
        }
        match read_available(&mut stream, &mut pending, 4_096) {
            Ok(Some(line)) => break line,
            Ok(None) => continue,
            Err(_) => return,
        }
    };
    let (tx, rx) = mpsc::sync_channel(2);
    let quick_play = serde_json::from_str::<Value>(&hello)
        .ok()
        .and_then(|value| value.get("quickPlay").and_then(Value::as_bool))
        .unwrap_or(false);
    let ready = {
        let mut live = live.lock().expect("slice");
        accept_hello(&mut live, &hello, &world_id, tx)
    };
    let (player_id, conn, token, session_line) = match ready {
        Ok(ready) => ready,
        Err(code) => {
            let _ = write_line(
                &mut stream,
                &json!({ "kind": "development-rejected", "code": code }).to_string(),
            );
            return;
        }
    };
    if write_line(&mut stream, &session_line).is_err() {
        finish_client(&live, &player_id, conn);
        return;
    }
    let map_line = live.lock().expect("slice").slice.map_line();
    if quick_play {
        let mut live = live.lock().expect("slice");
        let (width, height, players) = live.slice.activity_arena();
        let origin = live.slice.activity_origin();
        if live
            .activity
            .as_ref()
            .is_none_or(|activity| !activity.construction_allowed())
        {
            let mut activity = PlanetDefenseActivity::new();
            activity.enable_developer_build_mode();
            activity.place_ship_in(origin, width, height, players, ship_seed(), |x, y| live.slice.placeable_ground(x, y));
            activity.advance_to(crate::PREPARE_MS);
            live.activity = Some(activity);
            live.activity_started_at =
                Some(Instant::now() - Duration::from_millis(crate::PREPARE_MS));
            live.activity_elapsed_bias_ms = 0;
            live.activity_warning_until = None;
            live.activity_phase_jump_at = None;
        }
        live.slice.set_ceasefire(false);
        live.slice.activity_exit_guardian(&player_id);
        live.slice
            .activity_revive(&player_id, origin.0 + width / 2, origin.1 + height / 2);
        // Local dev enters as the Guardian of every faction, for testing monster command:
        // a starting squad holds beside the guardian's spawn, and the normal spawn timers
        // keep adding this guardian's monsters from their pads.
        let state = &mut *live;
        let spawn = state.activity.as_mut().and_then(|activity| {
            activity.assign_guardians(vec![player_id.clone()]);
            activity.developer_seed_guardian_squad(&player_id, |x, y| state.slice.placeable_ground(x, y));
            activity.guardian_spawn(&player_id)
        });
        if let Some((x, y)) = spawn {
            live.slice.activity_enter_guardian(&player_id, x, y);
        }
        live.slice.mark_view_stale(&player_id);
    }
    if write_line(&mut stream, &map_line).is_err() {
        finish_client(&live, &player_id, conn);
        return;
    }
    let camera_line = live.lock().expect("slice").camera_line.clone();
    if let Some(line) = camera_line {
        if write_line(&mut stream, &line).is_err() {
            finish_client(&live, &player_id, conn);
            return;
        }
    }
    if let Some(weapon) = grant {
        let mut live = live.lock().expect("slice");
        let _ = live.slice.apply(SliceOp::Grant {
            id: player_id.clone(),
            weapon,
        });
    }
    while !stop.load(Ordering::Relaxed) {
        if let Ok(line) = rx.try_recv() {
            if write_line(&mut stream, &line).is_err() {
                finish_client(&live, &player_id, conn);
                return;
            }
        }
        if freeze.load(Ordering::Relaxed) {
            thread::sleep(Duration::from_millis(10));
            continue;
        }
        let incoming = match read_available(&mut stream, &mut pending, 65_536) {
            Ok(Some(line)) => line,
            Ok(None) => continue,
            Err(_) => break,
        };
        client_lines = client_lines.saturating_add(1);
        let (reply_line, lines, targets) = {
            let mut live = live.lock().expect("slice");
            let now_ms = live.slice.now_ms();
            let accepted = live.gate.accept(&token, incoming.as_bytes(), now_ms);
            match accepted {
                Ok(accepted) => {
                    let parsed = serde_json::from_str(&incoming).unwrap_or(Value::Null);
                    if parsed.get("type").and_then(Value::as_str) == Some("startActivity") {
                        let warning =
                            if live.activity_warning_until.is_none() && live.activity.is_none() {
                                live.activity_warning_until = Some(
                                    Instant::now() + Duration::from_secs(ACTIVITY_WARNING_SECONDS),
                                );
                                live.activity_started_at = None;
                                live.activity_phase_jump_at = None;
                                live.activity_elapsed_bias_ms = 0;
                                live.slice.set_ceasefire(true);
                                Some(
                                    json!({
                                        "type": "activityWarning",
                                        "seconds": ACTIVITY_WARNING_SECONDS,
                                        "textKey": "activity.warning.unknownAssault",
                                        "doneKey": "activity.warning.unknownAssaultDone",
                                    })
                                    .to_string(),
                                )
                            } else {
                                None
                            };
                        let targets: Vec<(String, mpsc::SyncSender<String>)> = live
                            .senders
                            .iter()
                            .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                            .collect();
                        if let Some(warning) = warning {
                            let lines = targets
                                .iter()
                                .map(|(player_id, _)| (player_id.clone(), warning.clone()))
                                .collect();
                            (
                                Some(json!({"type":"activityStartAccepted"}).to_string()),
                                lines,
                                targets,
                            )
                        } else {
                            (
                                Some(error_line("activity_already_pending")),
                                Vec::new(),
                                Vec::new(),
                            )
                        }
                    } else if parsed.get("type").and_then(Value::as_str)
                        == Some("advanceActivityPhase")
                    {
                        let scheduled =
                            if live.activity_warning_until.is_some() || live.activity.is_none() {
                                Err("activity_not_running")
                            } else if live.activity_phase_jump_at.is_some() {
                                Err("activity_phase_pending")
                            } else {
                                let boundary = live
                                    .activity
                                    .as_ref()
                                    .and_then(PlanetDefenseActivity::next_scheduled_boundary);
                                match boundary {
                                    Some((elapsed, label)) => {
                                        live.activity_phase_jump_at = Some(
                                            Instant::now()
                                                + Duration::from_secs(ACTIVITY_WARNING_SECONDS),
                                        );
                                        live.activity_phase_jump_elapsed = elapsed;
                                        live.activity_phase_jump_label = label.to_string();
                                        Ok(label)
                                    }
                                    None => Err("activity_phase_finished"),
                                }
                            };
                        match scheduled {
                            Ok(label) => {
                                let warning = json!({
                                    "type": "activityWarning",
                                    "seconds": ACTIVITY_WARNING_SECONDS,
                                    "textKey": "activity.warning.enterPhase",
                                    "doneKey": "activity.warning.enterPhaseDone",
                                    "phaseKey": label,
                                })
                                .to_string();
                                let targets: Vec<(String, mpsc::SyncSender<String>)> = live
                                    .senders
                                    .iter()
                                    .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                                    .collect();
                                let lines = targets
                                    .iter()
                                    .map(|(player_id, _)| (player_id.clone(), warning.clone()))
                                    .collect();
                                (
                                    Some(
                                        json!({"type":"activityPhaseAccepted","phase": label})
                                            .to_string(),
                                    ),
                                    lines,
                                    targets,
                                )
                            }
                            Err(code) => (Some(error_line(code)), Vec::new(), Vec::new()),
                        }
                    } else if parsed.get("type").and_then(Value::as_str) == Some("devCamera") {
                        let height = camera_value(&parsed, "height", 0.2, 40.0);
                        let pitch = camera_value(&parsed, "pitch", -85.0, 85.0);
                        let horizontal = camera_value(&parsed, "horizontal", -30.0, 30.0);
                        let depth = camera_value(&parsed, "depth", -30.0, 30.0);
                        match (height, pitch, horizontal, depth) {
                            (Some(height), Some(pitch), Some(horizontal), Some(depth)) => {
                                let line = json!({
                                    "type": "devCamera",
                                    "height": height,
                                    "pitch": pitch,
                                    "horizontal": horizontal,
                                    "depth": depth,
                                })
                                .to_string();
                                live.camera_line = Some(line.clone());
                                let targets: Vec<(String, mpsc::SyncSender<String>)> = live
                                    .senders
                                    .iter()
                                    .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                                    .collect();
                                let lines = targets
                                    .iter()
                                    .map(|(player_id, _)| (player_id.clone(), line.clone()))
                                    .collect();
                                (
                                    Some(json!({"type":"cameraAccepted"}).to_string()),
                                    lines,
                                    targets,
                                )
                            }
                            _ => (Some(error_line("bad_camera")), Vec::new(), Vec::new()),
                        }
                    } else if matches!(
                        parsed.get("type").and_then(Value::as_str),
                        Some(
                            "activityChooseProfession"
                                | "activityDevChooseProfession"
                                | "activityDevUnlockBlueprints"
                                | "activityDevSetGuardian"
                                | "activityClaimSupply"
                                | "activityBlueprint"
                                | "activityConstruct"
                                | "activityTurretAuto"
                                | "activityMountTurret"
                                | "activityLeaveTurret"
                                | "activityMountedAim"
                                | "activityMountedShot"
                                | "activityTurretFire"
                                | "activityProfessionAttack"
                                | "activityRefillAmmo"
                                | "activityMonsterCommand"
                                | "activityMonsterWaypoint"
                                | "activityUpdateMonsterWaypoint"
                                | "activityRemoveMonsterWaypoint"
                                | "activityMonsterAttackArea"
                                | "activityClearMonsterOrders"
                                | "activityDogPounce"
                                | "activityFlyingFire"
                                | "activityHeavyStomp"
                                | "activityFireDamage"
                                | "activityDamageShip"
                                | "activityDamageShop"
                                | "activityMonsterDamageShip"
                                | "activityDamageMonster"
                                | "activityDamageStructure"
                                | "activityDamageSupply"
                                | "activityMedicHeal"
                                | "activityMedicBurstHeal"
                                | "activityQueuePrint"
                                | "activityStartPrint"
                                | "activityRepair"
                                | "activityDismantle"
                        )
                    ) {
                        let result = if parsed["type"] == "activityMountTurret" {
                            let pos = live.slice.activity_player_position(&player_id)
                                .filter(|_| !live.slice.activity_is_dead(&player_id)).ok_or("turret_not_near");
                            pos.and_then(|(x,y)| live.activity.as_mut().ok_or("activity_not_running")?
                                .mount_turret(&player_id, parsed["structureId"].as_u64().ok_or("bad_message")?, x,y))
                        } else if parsed.get("type").and_then(Value::as_str)
                            == Some("activityQueuePrint")
                        {
                            parsed
                                .get("targetId")
                                .and_then(Value::as_str)
                                .filter(|target| live.slice.activity_is_dead(target))
                                .ok_or("print_target_alive")
                                .and_then(|_| live.activity.as_mut().ok_or("activity_not_running"))
                                .and_then(|activity| activity_action(activity, &player_id, &parsed))
                        } else if parsed.get("type").and_then(Value::as_str)
                            == Some("activityRefillAmmo")
                        {
                            let profile = live
                                .activity
                                .as_ref()
                                .ok_or("activity_not_running")
                                .and_then(|activity| {
                                    let (magazine, reserve, cost_per_round) = match activity
                                        .player_view(&player_id)
                                        .profession
                                    {
                                        Profession::Medic => (20, 20, 1),
                                        Profession::Technician => (6, 6, 5),
                                        Profession::Engineer => (40, 40, 1),
                                        Profession::Heavy => return Err("heavy_ammo_unlimited"),
                                        Profession::Unassigned => {
                                            return Err("profession_required")
                                        }
                                    };
                                    let (ship_x, ship_y) = activity.ship_position();
                                    let near_service = live
                                        .slice
                                        .activity_player_position(&player_id)
                                        .is_some_and(|(x, y)| {
                                            (x - ship_x as f32 - 0.5).hypot(y - ship_y as f32 - 0.5)
                                                <= 1.75
                                        });
                                    if !near_service {
                                        return Err("ship_service_required");
                                    }
                                    Ok((magazine, reserve, cost_per_round))
                                });
                            profile.and_then(|(magazine, reserve, cost_per_round)| {
                                let missing = live
                                    .slice
                                    .activity_primary_ammo_missing(&player_id, magazine, reserve);
                                let cost = missing.saturating_mul(cost_per_round);
                                if live
                                    .activity
                                    .as_mut()
                                    .is_some_and(|activity| activity.spend_supply(cost))
                                {
                                    live.slice.activity_refill_primary_ammo(
                                        &player_id, magazine, reserve,
                                    );
                                    Ok(())
                                } else {
                                    Err("insufficient_supply")
                                }
                            })
                        } else if parsed.get("type").and_then(Value::as_str)
                            == Some("activityProfessionAttack")
                        {
                            if !live.slice.activity_has_ammo(&player_id, 1) {
                                Err("profession_weapon_out_of_ammo")
                            } else {
                                live.activity
                                    .as_mut()
                                    .ok_or("activity_not_running")
                                    .and_then(|activity| {
                                        activity_action(activity, &player_id, &parsed)
                                    })
                            }
                        } else if matches!(
                            parsed.get("type").and_then(Value::as_str),
                            Some("activityMedicHeal" | "activityMedicBurstHeal")
                        ) {
                            let burst = parsed.get("type").and_then(Value::as_str)
                                == Some("activityMedicBurstHeal");
                            parsed
                                .get("targetId")
                                .and_then(Value::as_str)
                                .ok_or("bad_message")
                                .and_then(|target_id| {
                                    let target_in_build_area =
                                        live.activity.as_ref().is_some_and(|activity| {
                                            live.slice
                                                .activity_player_position(target_id)
                                                .is_some_and(|(x, y)| {
                                                    activity.in_build_area_point(x, y)
                                                })
                                        });
                                    if !target_in_build_area {
                                        return Err("heal_target_outside_build_area");
                                    }
                                    if burst {
                                        let close_enough = live
                                            .slice
                                            .activity_player_position(&player_id)
                                            .zip(live.slice.activity_player_position(target_id))
                                            .is_some_and(|((hx, hy), (tx, ty))| {
                                                (hx - tx).hypot(hy - ty) <= 1.0
                                            });
                                        if !close_enough
                                            || !live.slice.activity_has_ammo(&player_id, 3)
                                        {
                                            return Err("burst_heal_unavailable");
                                        }
                                    }
                                    live.activity
                                        .as_mut()
                                        .ok_or("activity_not_running")
                                        .and_then(|activity| {
                                            activity_action(activity, &player_id, &parsed)
                                        })
                                })
                        } else {
                            live.activity
                                .as_mut()
                                .ok_or("activity_not_running")
                                .and_then(|activity| activity_action(activity, &player_id, &parsed))
                        };
                        match result {
                            Ok(()) => {
                                if matches!(
                                    parsed.get("type").and_then(Value::as_str),
                                    Some(
                                        "activityChooseProfession" | "activityDevChooseProfession"
                                    )
                                ) {
                                    if let Some(profession) = parsed
                                        .get("profession")
                                        .and_then(Value::as_str)
                                        .and_then(Profession::parse)
                                    {
                                        live.slice
                                            .activity_apply_profession(&player_id, profession);
                                    }
                                }
                                if parsed.get("type").and_then(Value::as_str)
                                    == Some("activityDevSetGuardian")
                                {
                                    let enabled = parsed
                                        .get("enabled")
                                        .and_then(Value::as_bool)
                                        .unwrap_or(false);
                                    if enabled {
                                        if let Some((x, y)) =
                                            live.activity.as_ref().and_then(|activity| {
                                                activity.guardian_spawn(&player_id)
                                            })
                                        {
                                            live.slice.activity_enter_guardian(&player_id, x, y);
                                        }
                                    } else {
                                        live.slice.activity_exit_guardian(&player_id);
                                        if let Some(profession) =
                                            live.activity.as_ref().map(|activity| {
                                                activity.player_view(&player_id).profession
                                            })
                                        {
                                            live.slice
                                                .activity_apply_profession(&player_id, profession);
                                        }
                                    }
                                }
                                if parsed.get("type").and_then(Value::as_str)
                                    == Some("activityDogPounce")
                                {
                                    let controls_target = parsed
                                        .get("monsterId")
                                        .and_then(Value::as_u64)
                                        .zip(parsed.get("targetId").and_then(Value::as_str))
                                        .is_some_and(|(monster_id, target_id)| {
                                            live.activity.as_ref().is_some_and(|activity| {
                                                activity.dog_controls_target(monster_id, target_id)
                                            })
                                        });
                                    if controls_target {
                                        let target_id = parsed
                                            .get("targetId")
                                            .and_then(Value::as_str)
                                            .expect("checked above");
                                        live.slice.activity_dog_suppress(target_id);
                                    }
                                }
                                if parsed.get("type").and_then(Value::as_str)
                                    == Some("activityProfessionAttack")
                                {
                                    let _ = live.slice.activity_spend_ammo(&player_id, 1);
                                }
                                if parsed.get("type").and_then(Value::as_str)
                                    == Some("activityDamageShop")
                                    && live
                                        .activity
                                        .as_ref()
                                        .is_some_and(|activity| activity.view().shop_destroyed)
                                {
                                    live.slice.activity_destroy_shops();
                                }
                                if parsed.get("type").and_then(Value::as_str)
                                    == Some("activityMedicBurstHeal")
                                {
                                    if let Some(target_id) =
                                        parsed.get("targetId").and_then(Value::as_str)
                                    {
                                        let max_hp = live
                                            .activity
                                            .as_ref()
                                            .map(|activity| {
                                                if activity.player_view(target_id).profession
                                                    == Profession::Heavy
                                                {
                                                    200
                                                } else {
                                                    100
                                                }
                                            })
                                            .unwrap_or(100);
                                        if live.slice.activity_spend_ammo(&player_id, 3) {
                                            let actual =
                                                live.slice.activity_heal(target_id, 50, max_hp);
                                            if let Some(activity) = live.activity.as_mut() {
                                                activity
                                                    .record_effective_healing(&player_id, actual);
                                            }
                                        }
                                    }
                                }
                                let packets = live.slice.publish();
                                let view = live.activity.as_ref().map(PlanetDefenseActivity::view);
                                let lines = stamp_lines(&live.slice, &packets, view.as_ref(), false);
                                let targets: Vec<(String, mpsc::SyncSender<String>)> = live
                                    .senders
                                    .iter()
                                    .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                                    .collect();
                                (
                                    Some(json!({"type":"activityReceipt"}).to_string()),
                                    lines,
                                    targets,
                                )
                            }
                            Err(code) => (Some(error_line(code)), Vec::new(), Vec::new()),
                        }
                    } else {
                        let protected_target =
                            matches!(
                                parsed.get("type").and_then(Value::as_str),
                                Some("clientAttack" | "clientImpact")
                            ) && live.activity.as_ref().is_some_and(|activity| {
                                !activity.is_guardian(&player_id)
                                    && (parsed
                                        .get("target")
                                        .and_then(Value::as_str)
                                        .and_then(|target_id| {
                                            live.slice.activity_player_position(target_id)
                                        })
                                        .is_some_and(|(x, y)| activity.in_immunity_zone(x, y))
                                        || (parsed.get("type").and_then(Value::as_str)
                                            == Some("clientImpact")
                                            && impact_path_touches_immunity_zone(
                                                activity, &parsed,
                                            )))
                            });
                        if protected_target {
                            (Some(error_line("immunity_zone")), Vec::new(), Vec::new())
                        } else {
                            match command_from_message(&accepted.player_id, &parsed) {
                                Ok(op) => {
                                    let recorded = { live.slice.apply(op) };
                                    match recorded {
                                        Ok(()) => {
                                            if matches!(
                                                parsed.get("type").and_then(Value::as_str),
                                                Some("input" | "clientPose")
                                            ) {
                                                let seq = parsed
                                                    .get("inputSeq")
                                                    .and_then(|value| value.as_u64())
                                                    .unwrap_or(0);
                                                live.slice.note_input(&player_id, seq);
                                            }
                                            let packets: Vec<crate::ViewPacket> = live
                                                .slice
                                                .publish_viewer(&player_id)
                                                .into_iter()
                                                .collect();
                                            let lines = stamp_lines(
                                                &live.slice,
                                                &packets,
                                                live.activity
                                                    .as_ref()
                                                    .map(PlanetDefenseActivity::view)
                                                    .as_ref(),
                                                false,
                                            );
                                            let targets: Vec<(String, mpsc::SyncSender<String>)> =
                                                live.senders
                                                    .iter()
                                                    .map(|sender| {
                                                        (
                                                            sender.player_id.clone(),
                                                            sender.tx.clone(),
                                                        )
                                                    })
                                                    .collect();
                                            let reply =
                                                if parsed.get("type").and_then(Value::as_str)
                                                    == Some("shopBuy")
                                                {
                                                    Some(
                                                        json!({
                                                            "type": "shopReceipt",
                                                            "itemId": parsed.get("itemId"),
                                                        })
                                                        .to_string(),
                                                    )
                                                } else {
                                                    None
                                                };
                                            (reply, lines, targets)
                                        }
                                        Err(code) => {
                                            (Some(error_line(code)), Vec::new(), Vec::new())
                                        }
                                    }
                                }
                                Err(code) => (Some(error_line(code)), Vec::new(), Vec::new()),
                            }
                        }
                    }
                }
                Err(error) => (Some(error_line(error.code)), Vec::new(), Vec::new()),
            }
        };
        let stale = deliver(&lines, &targets);
        if !stale.is_empty() {
            let mut live = live.lock().expect("slice");
            for id in stale {
                live.slice.mark_view_stale(&id);
            }
        }
        if let Some(line) = reply_line {
            if write_line(&mut stream, &line).is_err() {
                break;
            }
        }
    }
    eprintln!("IN_LINES player={player_id} count={client_lines}");
    finish_client(&live, &player_id, conn);
}

fn accept_hello(
    live: &mut Live,
    line: &str,
    world_id: &str,
    tx: mpsc::SyncSender<String>,
) -> Result<(String, u64, String, String), &'static str> {
    let value: Value = serde_json::from_str(line).map_err(|_| "bad_message")?;
    let object = value.as_object().ok_or("bad_message")?;
    if object.get("kind").and_then(Value::as_str) != Some("development-hello") {
        return Err("bad_message");
    }
    if object.get("worldId").and_then(Value::as_str) != Some(world_id) {
        return Err("world_mismatch");
    }
    let credential = object
        .get("credential")
        .and_then(Value::as_str)
        .unwrap_or("");
    let guest;
    let identity_key = if credential.trim().is_empty() {
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .as_nanos();
        guest = format!("guest-{now}-{}", live.next_conn);
        guest.as_str()
    } else {
        credential
    };
    let identity = DevelopmentIdentity
        .resolve(identity_key)
        .map_err(|error| error.code)?;
    let session = live
        .issuer
        .issue(&identity, world_id)
        .map_err(|error| error.code)?;
    live.gate
        .bind(session.clone())
        .map_err(|error| error.code)?;
    live.log
        .record(
            &mut live.slice,
            SliceOp::DevJoin {
                id: identity.player_id.clone(),
            },
        )
        .map_err(|code| code)?;
    let conn = live.next_conn;
    live.next_conn = live.next_conn.saturating_add(1);
    live.senders.push(ClientTx {
        player_id: identity.player_id.clone(),
        conn,
        tx,
    });
    let session_line = json!({
        "kind": "development-session",
        "token": session.token,
        "playerId": session.player_id,
        "worldId": session.world_id,
        "provider": session.provider,
        "secure": session.secure,
    })
    .to_string();
    Ok((identity.player_id, conn, session.token, session_line))
}

fn finish_client(live: &Arc<Mutex<Live>>, player_id: &str, conn: u64) {
    let mut live = live.lock().expect("slice");
    live.senders.retain(|sender| sender.conn != conn);
    let still = live
        .senders
        .iter()
        .any(|sender| sender.player_id == player_id);
    if !still {
        if let Some(activity) = live.activity.as_mut() { activity.leave_turret(player_id); }
        let _ = live.slice.apply(SliceOp::Leave {
            id: player_id.to_string(),
        });
    }
}

fn write_line(stream: &mut TcpStream, line: &str) -> std::io::Result<()> {
    stream.write_all(line.as_bytes())?;
    stream.write_all(b"\n")?;
    stream.flush()
}

fn read_available(
    stream: &mut TcpStream,
    buf: &mut Vec<u8>,
    cap: usize,
) -> std::io::Result<Option<String>> {
    let mut byte = [0u8; 1];
    loop {
        if buf.len() >= cap {
            return Err(std::io::Error::new(
                std::io::ErrorKind::InvalidData,
                "line too long",
            ));
        }
        match stream.read(&mut byte) {
            Ok(0) => {
                return Err(std::io::Error::new(
                    std::io::ErrorKind::UnexpectedEof,
                    "eof",
                ))
            }
            Ok(_) => {
                if byte[0] == b'\n' {
                    let line = String::from_utf8(buf.clone()).map_err(|error| {
                        std::io::Error::new(std::io::ErrorKind::InvalidData, error)
                    })?;
                    buf.clear();
                    return Ok(Some(line));
                }
                if byte[0] != b'\r' {
                    buf.push(byte[0]);
                }
            }
            Err(error)
                if error.kind() == std::io::ErrorKind::TimedOut
                    || error.kind() == std::io::ErrorKind::WouldBlock =>
            {
                return Ok(None);
            }
            Err(error) => return Err(error),
        }
    }
}

fn percentile(samples: &[u128], portion: f64) -> u128 {
    if samples.is_empty() {
        return 0;
    }
    let mut ordered = samples.to_vec();
    ordered.sort_unstable();
    let index = ((ordered.len() - 1) as f64 * portion).round() as usize;
    ordered[index.min(ordered.len() - 1)]
}

#[derive(Default)]
struct DistributionTiming {
    publish: Vec<u128>,
    stamp: Vec<u128>,
    enqueue: Vec<u128>,
    frames: usize,
    full_queue_notices: usize,
}

impl DistributionTiming {
    fn record(&mut self, publish: u128, stamp: u128, enqueue: u128, frames: usize, full: usize) {
        self.publish.push(publish);
        self.stamp.push(stamp);
        self.enqueue.push(enqueue);
        self.frames += frames;
        self.full_queue_notices += full;
    }

    fn print(&self) {
        eprintln!(
            "DISTRIBUTION_NS samples={} frames={} full_queue_notices={} publish_ns_p50={} publish_ns_p99={} publish_ns_max={} stamp_ns_p50={} stamp_ns_p99={} stamp_ns_max={} enqueue_ns_p50={} enqueue_ns_p99={} enqueue_ns_max={}",
            self.publish.len(), self.frames, self.full_queue_notices,
            percentile(&self.publish, 0.50), percentile(&self.publish, 0.99),
            self.publish.iter().copied().max().unwrap_or(0),
            percentile(&self.stamp, 0.50), percentile(&self.stamp, 0.99),
            self.stamp.iter().copied().max().unwrap_or(0),
            percentile(&self.enqueue, 0.50), percentile(&self.enqueue, 0.99),
            self.enqueue.iter().copied().max().unwrap_or(0),
        );
    }
}

fn read_line(stream: &mut TcpStream, cap: usize) -> std::io::Result<String> {
    let mut buf = Vec::new();
    let mut byte = [0u8; 1];
    loop {
        if buf.len() >= cap {
            return Err(std::io::Error::new(
                std::io::ErrorKind::InvalidData,
                "line too long",
            ));
        }
        let read = stream.read(&mut byte)?;
        if read == 0 || byte[0] == b'\n' {
            break;
        }
        if byte[0] != b'\r' {
            buf.push(byte[0]);
        }
    }
    String::from_utf8(buf)
        .map_err(|error| std::io::Error::new(std::io::ErrorKind::InvalidData, error))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stamped_batches_are_byte_identical_with_mixed_visibility_and_private_fields() {
        let mut slice = crate::Slice::new("map_test");
        let viewers = ["outside", "rear", "inside", "selecting"];
        for id in viewers {
            slice.apply(SliceOp::DevJoin { id: id.into() }).unwrap();
        }
        slice.activity_revive("outside", 6, 3);
        slice.activity_revive("rear", 2, 3);
        let shop = slice.gameplay().shops[0].clone();
        let door = &shop.doors[0];
        slice.activity_revive("inside", door.x, door.y);
        slice
            .apply(SliceOp::ShopDoor {
                id: "inside".into(),
                shop_id: shop.id,
            })
            .unwrap();
        for _ in 0..90 {
            slice.apply(SliceOp::Tick).unwrap();
        }
        assert!(slice.gameplay().players["inside"].inside);
        slice.note_input("outside", 41);
        slice.note_input("inside", 17);
        slice.activity_add_gold("outside", 7);

        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, viewers.len());
        activity.advance_to(crate::PREPARE_MS);
        let view = activity.view();
        for no_fog in [false, true] {
            slice.set_no_fog(no_fog);
            for id in viewers {
                slice.mark_view_stale(id);
            }
            let full = slice.publish();
            assert!(full.iter().all(|packet| packet.full));
            let delta = slice.publish_motion();
            assert!(delta.iter().all(|packet| !packet.full));
            for packets in [&full, &delta] {
                for activity in [None, Some(&view)] {
                    assert_eq!(
                        stamp_lines(&slice, packets, activity, false),
                        stamp_lines_with_fields(&slice, packets, activity, None)
                    );
                }
            }
            let lines = stamp_lines(&slice, &full, Some(&view), false);
            let snapshot = |id: &str| -> Value {
                let (_, line) = lines.iter().find(|(viewer, _)| viewer == id).unwrap();
                serde_json::from_str(line).unwrap()
            };
            let outside = snapshot("outside");
            let inside = snapshot("inside");
            let selecting = snapshot("selecting");
            assert_eq!(outside["ackInput"], 41);
            assert_eq!(inside["ackInput"], 17);
            assert_ne!(outside["viewerGold"], inside["viewerGold"]);
            assert_eq!(inside["cells"], json!([]));
            assert_eq!(inside["viewerInside"], true);
            assert_eq!(selecting["viewerPhase"], "Selecting");
            assert!(outside["activity"].is_object());
            if no_fog {
                assert!(!outside["cells"].as_array().unwrap().is_empty());
                assert_eq!(outside["cells"], selecting["cells"]);
            } else {
                assert_eq!(selecting["cells"], json!([]));
                assert!(!outside["actors"]
                    .as_array()
                    .unwrap()
                    .iter()
                    .any(|row| row["id"] == "rear"));
            }
        }
    }

    #[test]
    fn stamped_batches_keep_bad_roots_and_unshared_values() {
        let slice = crate::Slice::new("map_test");
        let core = crate::ViewPacket {
            viewer_id: "unregistered".into(),
            tick: 0,
            event_seq: 1,
            view_seq: 1,
            full: true,
            actor_ids: Vec::new(),
            actor_leaves: Vec::new(),
            drop_ids: Vec::new(),
            projectile_ids: Vec::new(),
            cell_count: 1,
            cell_leaves: Vec::new(),
            json: r#"{"cells":[42],"activity":{"original":true}}"#.into(),
        };
        let mut malformed = core.clone();
        malformed.json = "{bad".into();
        let packets = [core, malformed];
        let stamped = stamp_lines(&slice, &packets, None, false);
        let superseded = stamp_lines(&slice, &packets, None, true);
        for (_, line) in superseded.iter().filter(|(_, line)| line.starts_with('{') && line.len() > 2) {
            let value: Value = serde_json::from_str(line).expect("a superseded line is still JSON");
            assert_eq!(value["activitySuperseded"], true);
        }
        assert_eq!(stamped, stamp_lines_with_fields(&slice, &packets, None, None));
        let object: Value = serde_json::from_str(&stamped[0].1).unwrap();
        assert_eq!(object["cells"], json!([]));
        assert_eq!(object["activity"]["original"], true);
        assert_eq!(stamped[1].1, "null");
    }

    #[test]
    fn deliver_batch_preserves_order_duplicates_and_queue_full_notices() {
        let (first, first_rx) = mpsc::sync_channel(3);
        let (second, second_rx) = mpsc::sync_channel(1);
        second.try_send("already queued".into()).unwrap();
        let (other, other_rx) = mpsc::sync_channel(1);
        let (disconnected, disconnected_rx) = mpsc::sync_channel(1);
        drop(disconnected_rx);
        let senders = vec![
            ("same".into(), first),
            ("other".into(), other),
            ("same".into(), second),
            ("disconnected".into(), disconnected),
        ];
        let lines = [
            ("same".into(), "first".into()),
            ("missing".into(), "ignored".into()),
            ("other".into(), "unaffected".into()),
            ("disconnected".into(), "closed".into()),
            ("other".into(), "overflow".into()),
            ("same".into(), "second".into()),
        ];
        assert_eq!(deliver(&lines, &senders), ["same", "other", "same"]);
        assert_eq!(first_rx.try_iter().collect::<Vec<_>>(), ["first", "second"]);
        assert_eq!(second_rx.try_iter().collect::<Vec<_>>(), ["already queued"]);
        assert_eq!(other_rx.try_iter().collect::<Vec<_>>(), ["unaffected"]);
    }

    #[test]
    fn deliver_single_viewer_reaches_both_connections_once() {
        let (first, first_rx) = mpsc::sync_channel(1);
        let (second, second_rx) = mpsc::sync_channel(1);
        let (other, other_rx) = mpsc::sync_channel(1);
        let senders = vec![
            ("same".into(), first),
            ("other".into(), other),
            ("same".into(), second),
        ];
        assert!(deliver(&[("same".into(), "reply".into())], &senders).is_empty());
        assert!(deliver(&[], &senders).is_empty());
        assert!(deliver(&[("missing".into(), "ignored".into())], &senders).is_empty());
        assert_eq!(first_rx.try_iter().collect::<Vec<_>>(), ["reply"]);
        assert_eq!(second_rx.try_iter().collect::<Vec<_>>(), ["reply"]);
        assert!(other_rx.try_iter().next().is_none());
    }

    #[test]
    #[ignore = "local in-process delivery timing"]
    fn measure_batch_recipient_lookup() {
        let linear = |lines: &[(String, String)], senders: &[(String, mpsc::SyncSender<String>)]| {
            let mut stale = Vec::new();
            for (viewer, line) in lines {
                for (id, sender) in senders {
                    if id == viewer && queue_full(sender, line) {
                        stale.push(id.clone());
                    }
                }
            }
            stale
        };
        for viewers in [100, 200] {
            let payload = "a".repeat(4096);
            let mut lines = Vec::new();
            let mut senders = Vec::new();
            let mut receivers = Vec::new();
            for i in 0..viewers {
                let id = format!("recipient-{i:04}");
                let (sender, receiver) = mpsc::sync_channel(1);
                lines.push((id.clone(), payload.clone()));
                senders.push((id, sender));
                receivers.push(receiver);
            }
            let mut old = Vec::new();
            let mut indexed = Vec::new();
            for iteration in 0..200 {
                // Alternate which path goes first against the same warmed queues.
                for use_index in [iteration % 2 == 0, iteration % 2 != 0] {
                    let start = Instant::now();
                    let stale = if use_index {
                        deliver(&lines, &senders)
                    } else {
                        linear(&lines, &senders)
                    };
                    let elapsed = start.elapsed().as_nanos();
                    if use_index {
                        indexed.push(elapsed);
                    } else {
                        old.push(elapsed);
                    }
                    assert!(stale.is_empty());
                    for receiver in &receivers {
                        assert_eq!(receiver.try_recv().unwrap(), payload);
                    }
                }
            }
            println!(
                "RECIPIENT_BENCH viewers={viewers} payload_bytes={} batches={} linear_ns_p50={} linear_ns_p99={} indexed_ns_p50={} indexed_ns_p99={}",
                payload.len(), old.len(), percentile(&old, 0.50), percentile(&old, 0.99),
                percentile(&indexed, 0.50), percentile(&indexed, 0.99),
            );
        }
    }

    #[test]
    fn field_supply_funds_incremental_hammer_construction() {
        let mut activity = PlanetDefenseActivity::new();
        activity.enable_developer_build_mode();
        activity.configure_ship(100, 100, 1);
        activity.advance_to(crate::PREPARE_MS);
        activity.developer_enter_engineer("builder");
        let package = activity.view().supply_packages[0].clone();
        activity_action(&mut activity, "builder", &json!({"type":"activityClaimSupply","packageId":package.id})).unwrap();
        activity_action(&mut activity, "builder", &json!({"type":"activityBlueprint","structure":"wall","x":47,"y":55,"placement":{"origin":[47000,55000],"base":0,"pads":[],"supports":[],"heading":27000}})).unwrap();
        let id = activity.view().structures[0].id;
        assert_eq!(json!(activity.view())["structures"][0]["placement"]["heading"], 27000);
        for hit in 1..=10 {
            activity_action(&mut activity, "builder", &json!({"type":"activityConstruct","structureId":id,"amount":20})).unwrap();
            let state = activity.view();
            assert_eq!(state.supply, package.amount - hit * 20);
            assert_eq!(state.structures[0].supplied, hit * 20);
            assert_eq!(state.structures[0].complete, hit == 10);
            assert_eq!(json!(state)["structures"][0]["placement"]["heading"], 27000);
        }
    }
    use std::io::{Read, Write};
    use std::net::TcpStream;
    use std::thread;
    use std::time::Duration;

    fn pose() -> AuthoritativePose {
        AuthoritativePose {
            world_id: "map_test".into(),
            x: 12.5,
            y: 8.5,
        }
    }

    #[test]
    fn projectile_path_immunity_checks_the_whole_segment() {
        let mut activity = PlanetDefenseActivity::new();
        activity.configure_ship(100, 100, 1);
        assert!(!impact_path_touches_immunity_zone(
            &activity, &json!({"cell":[50,50],"path":[49.5,50.5,50.1,50.5]})
        ));
        assert!(impact_path_touches_immunity_zone(
            &activity, &json!({"target":"player","cell":[50,50],"path":[49.5,50.5,50.1,50.5]})
        ));
        assert!(impact_path_touches_immunity_zone(
            &activity,
            &json!({"path":[20.0, 50.5, 80.0, 50.5]})
        ));
        assert!(!impact_path_touches_immunity_zone(
            &activity,
            &json!({"path":[20.0, 5.0, 80.0, 5.0]})
        ));
    }

    #[test]
    fn hello_ignores_client_identity_and_returns_the_server_pose() {
        let line = r#"{"kind":"development-hello","credential":"laptop-key","worldId":"map_test","playerId":"person01","displayName":"Hacker","role":"admin"}"#;
        let reply = handle_hello(line, &pose());
        assert!(reply.ok);
        assert!(reply.player_id.starts_with("dev-"));
        assert_ne!(reply.player_id, "person01");
        assert!(!reply.lines[0].contains("Hacker"));
        assert!(!reply.lines[0].contains("person01"));
        let vision: Value = serde_json::from_str(&reply.lines[1]).unwrap();
        assert_eq!(vision["type"], "vision");
        assert_eq!(vision["tick"], reply.tick);
        assert_eq!(reply.tick, 1);
        let actors = vision["actors"].as_array().unwrap();
        let actor = actors
            .iter()
            .find(|item| item["id"] == reply.player_id)
            .unwrap();
        assert_eq!(actor["x"].as_f64().unwrap(), 12.5);
        assert_eq!(actor["y"].as_f64().unwrap(), 8.5);
        assert!(reply.lines[1].len() < host_limits().max_bytes);
    }

    #[test]
    fn empty_credential_and_non_loopback_bind_are_rejected() {
        let reply = handle_hello(
            r#"{"kind":"development-hello","credential":"  ","worldId":"map_test"}"#,
            &pose(),
        );
        assert!(!reply.ok);
        assert_eq!(reply.code, "invalid_credential");
        assert!(parse_bind("127.0.0.1:17660").is_ok());
        assert_eq!(
            parse_bind("0.0.0.0:17660").unwrap_err().code,
            "invalid_bind"
        );
    }

    #[test]
    fn one_loopback_exchange_returns_both_lines() {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let port = listener.local_addr().unwrap().port();
        let worker = thread::spawn(move || serve_one(listener, pose()).unwrap());
        let mut client = TcpStream::connect(("127.0.0.1", port)).unwrap();
        client
            .write_all(
                b"{\"kind\":\"development-hello\",\"credential\":\"laptop-key\",\"worldId\":\"map_test\"}\n",
            )
            .unwrap();
        client
            .set_read_timeout(Some(Duration::from_secs(5)))
            .unwrap();
        let mut bytes = Vec::new();
        client.read_to_end(&mut bytes).unwrap();
        let text = String::from_utf8(bytes).unwrap();
        let mut lines = text.lines().filter(|line| !line.is_empty());
        let session: Value = serde_json::from_str(lines.next().unwrap()).unwrap();
        let vision: Value = serde_json::from_str(lines.next().unwrap()).unwrap();
        assert_eq!(session["kind"], "development-session");
        assert_eq!(session["secure"], false);
        assert_eq!(vision["type"], "vision");
        let reply = worker.join().unwrap();
        assert_eq!(reply.x, 12.5);
        assert_eq!(reply.y, 8.5);
    }

    #[test]
    fn two_clients_join_one_slice_and_the_closing_checkpoint_reloads() {
        let nanos = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("win-slice-tcp-{nanos}"));
        std::fs::create_dir_all(&dir).unwrap();
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let port = listener.local_addr().unwrap().port();
        let saved = dir.clone();
        let worker = thread::spawn(move || {
            serve_slice(listener, &saved, "map_test", 2, None, Vec::new(), None, 300).unwrap()
        });
        thread::sleep(Duration::from_millis(100));
        let mut readers = Vec::new();
        for (key, x, y) in [("slice-alpha", 2, 2), ("slice-beta", 3, 3)] {
            let mut client = TcpStream::connect(("127.0.0.1", port)).unwrap();
            let line = format!(
                "{{\"kind\":\"development-hello\",\"credential\":\"{key}\",\"worldId\":\"map_test\"}}\n"
            );
            client.write_all(line.as_bytes()).unwrap();
            let select = format!(
                "{{\"protocolVersion\":1,\"worldId\":\"map_test\",\"tick\":0,\"eventSeq\":1,\"type\":\"selectSpawn\",\"x\":{x},\"y\":{y}}}\n"
            );
            client.write_all(select.as_bytes()).unwrap();
            client
                .set_read_timeout(Some(Duration::from_secs(4)))
                .unwrap();
            readers.push(thread::spawn(move || {
                let mut buf = [0u8; 1024];
                let mut seen = false;
                loop {
                    match client.read(&mut buf) {
                        Ok(0) | Err(_) => break seen,
                        Ok(_) => seen = true,
                    }
                }
            }));
        }
        let slice = worker.join().unwrap();
        assert!(readers.into_iter().all(|reader| reader.join().unwrap()));
        assert!(slice.gameplay().tick > 0);
        assert_eq!(slice.gameplay().players.len(), 2);
        for (credential, spawn) in [("slice-alpha", (2.5, 2.5)), ("slice-beta", (3.5, 3.5))] {
            let identity = DevelopmentIdentity.resolve(credential).unwrap();
            let body = &slice.gameplay().players[&identity.player_id];
            assert!(!body.connected);
            assert_eq!((body.x, body.y), spawn);
        }
        let replayed = crate::slice::replay_all(&dir, "map_test").unwrap();
        assert_eq!(replayed.gameplay(), slice.gameplay());
        let at_tick =
            crate::slice::replay_through_tick(&dir, "map_test", slice.gameplay().tick).unwrap();
        assert_eq!(at_tick.gameplay(), slice.gameplay());
        assert!(crate::slice::replay_through_tick(&dir, "map_test", 0).is_err());
    }
}

/// Fresh per-event seed for the landing site, so the ship does not always
/// land in the same place.
fn ship_seed() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|elapsed| elapsed.as_nanos() as u64)
        .unwrap_or(0x9E37_79B9_7F4A_7C15)
}
