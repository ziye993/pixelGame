//! Local development handshake. Loopback only. No browser and no Steam.
//!
//! The first line is a development credential, not a gameplay envelope.
//! The following line is a `vision` envelope from `Interest`. Coordinates in
//! that envelope are the ones the client may display.

use std::io::{Read, Write};
use std::net::{SocketAddr, TcpListener, TcpStream};
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, TrySendError};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

use serde_json::{json, Value};

use crate::slice::{command_from_message, error_line, recover, SliceLog, SliceOp, STEP_NS};
use crate::{
    ActorPose, DevelopmentIdentity, GateLimits, GateReject, Gateway, IdentityProvider, Interest,
    SessionIssuer, World, WorldConfig, TICK_RATE_HZ,
};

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
        head_level: 0,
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
    let slice = recover(dir, world_id)?;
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
    }));
    if roster.is_empty() {
        eprintln!("BOTS off");
    }
    if let Some(op) = map {
        let mut live = live.lock().expect("slice");
        if live.slice.applied_ops() == 0 {
            let Live { slice, log, .. } = &mut *live;
            log.record(slice, op)
                .map_err(|code| std::io::Error::new(std::io::ErrorKind::InvalidData, code))?;
        }
    }
    if !roster.is_empty() {
        let mut live = live.lock().expect("slice");
        if live.slice.applied_ops() == 0 {
            let Live { slice, log, .. } = &mut *live;
            let _ = log.record(slice, SliceOp::SetRoster { levels: roster });
        }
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
            let (packets, senders) = {
                let mut live = live.lock().expect("slice");
                let Live {
                    slice,
                    log,
                    senders,
                    ..
                } = &mut *live;
                let loop_started = Instant::now();
                log.record(slice, SliceOp::Tick)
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
                let packets = slice.publish();
                let seq_lines = stamp_lines(slice, &packets);
                let loop_ns = loop_started.elapsed().as_nanos();
                slowest_loop_ns = slowest_loop_ns.max(loop_ns);
                loop_samples.push(loop_ns);
                if loop_ns > STEP_NS as u128 {
                    behind_loops = behind_loops.saturating_add(1);
                    if behind_loops == 1 {
                        eprintln!("BEHIND kind=loop tick={next_tick} ns={loop_ns}");
                    }
                }
                if next_tick % 600 == 0 && log.queued_bytes() > 8 * 1024 * 1024 {
                    let before = log.queued_bytes();
                    log.rotate(slice)?;
                    eprintln!("LOG_ROTATED bytes_before={before}");
                }
                let senders: Vec<(String, mpsc::SyncSender<String>)> = senders
                    .iter()
                    .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                    .collect();
                (seq_lines, senders)
            };
            let stale = deliver(&packets, &senders);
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
        let lines = stamp_lines(&live.slice, &packets);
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
    stop.store(true, Ordering::Relaxed);
    for worker in threads {
        let _ = worker.join();
    }
    {
        let live = live.lock().expect("slice");
        live.log.save_snapshot(&live.slice)?;
    }
    recover(dir, world_id)
}

fn stamp_lines(
    slice: &crate::slice::Slice,
    packets: &[crate::ViewPacket],
) -> Vec<(String, String)> {
    packets
        .iter()
        .map(|packet| {
            let mut value: Value = serde_json::from_str(&packet.json).unwrap_or(Value::Null);
            if let Some(object) = value.as_object_mut() {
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
                    object.insert("viewerInside".to_string(), json!(body.inside));
                    object.insert("viewerShop".to_string(), json!(body.shop_id));
                }
                object.insert("shops".to_string(), json!(slice.gameplay().shops));
                object.insert(
                    "cells".to_string(),
                    json!(slice.visible_cells(&packet.viewer_id)),
                );
                object.insert(
                    "resourceBombs".to_string(),
                    json!(slice.visible_bombs(&packet.viewer_id)),
                );
                object.insert(
                    "ackInput".to_string(),
                    json!(slice.ack_input(&packet.viewer_id)),
                );
                if let Some(body) = slice.gameplay().players.get(&packet.viewer_id) {
                    let weapon = match body.active_slot {
                        1 => body.primary.clone(),
                        2 => body.secondary.clone(),
                        _ => "knife".to_string(),
                    };
                    object.insert(
                        "viewerPhase".to_string(),
                        json!(format!("{:?}", body.phase)),
                    );
                    object.insert("viewerSlot".to_string(), json!(body.active_slot));
                    object.insert("viewerWeapon".to_string(), json!(weapon));
                    object.insert("viewerMag".to_string(), json!(body.ammo_in_mag));
                    object.insert("viewerReserve".to_string(), json!(body.ammo_reserve));
                    object.insert("viewerApple".to_string(), json!(body.pack.apple));
                    object.insert("viewerWood".to_string(), json!(body.pack.wood));
                    object.insert("viewerGrass".to_string(), json!(body.pack.grass));
                    object.insert("viewerUse".to_string(), json!(body.pack.use_item));
                    object.insert("viewerHp".to_string(), json!(body.hp));
                }
            }
            (packet.viewer_id.clone(), value.to_string())
        })
        .collect()
}

fn deliver(
    lines: &[(String, String)],
    senders: &[(String, mpsc::SyncSender<String>)],
) -> Vec<String> {
    let mut stale = Vec::new();
    for (viewer, line) in lines {
        for (player_id, sender) in senders {
            if player_id == viewer {
                match sender.try_send(line.clone()) {
                    Ok(()) => {}
                    Err(TrySendError::Full(_)) => stale.push(player_id.clone()),
                    Err(TrySendError::Disconnected(_)) => {}
                }
            }
        }
    }
    stale
}

fn client_session(
    mut stream: TcpStream,
    live: Arc<Mutex<Live>>,
    stop: Arc<AtomicBool>,
    freeze: Arc<AtomicBool>,
    world_id: String,
    grant: Option<String>,
) {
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
    if write_line(&mut stream, &map_line).is_err() {
        finish_client(&live, &player_id, conn);
        return;
    }
    if let Some(weapon) = grant {
        let mut live = live.lock().expect("slice");
        let Live { slice, log, .. } = &mut *live;
        let _ = log.record(
            slice,
            SliceOp::Grant {
                id: player_id.clone(),
                weapon,
            },
        );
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
        let (error_line_text, lines, targets) = {
            let mut live = live.lock().expect("slice");
            let now_ms = live.slice.now_ms();
            let accepted = live.gate.accept(&token, incoming.as_bytes(), now_ms);
            match accepted {
                Ok(accepted) => {
                    let parsed = serde_json::from_str(&incoming).unwrap_or(Value::Null);
                    match command_from_message(&accepted.player_id, &parsed) {
                        Ok(op) => {
                            let recorded = {
                                let Live { slice, log, .. } = &mut *live;
                                log.record(slice, op)
                            };
                            match recorded {
                                Ok(()) => {
                                    if parsed.get("type").and_then(|value| value.as_str())
                                        == Some("input")
                                    {
                                        let seq = parsed
                                            .get("inputSeq")
                                            .and_then(|value| value.as_u64())
                                            .unwrap_or(0);
                                        live.slice.note_input(&player_id, seq);
                                    }
                                    let packets = live.slice.publish();
                                    let lines = stamp_lines(&live.slice, &packets);
                                    let targets: Vec<(String, mpsc::SyncSender<String>)> = live
                                        .senders
                                        .iter()
                                        .map(|sender| (sender.player_id.clone(), sender.tx.clone()))
                                        .collect();
                                    (None, lines, targets)
                                }
                                Err(code) => (Some(error_line(code)), Vec::new(), Vec::new()),
                            }
                        }
                        Err(code) => (Some(error_line(code)), Vec::new(), Vec::new()),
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
        if let Some(line) = error_line_text {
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
    let identity = DevelopmentIdentity
        .resolve(credential)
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
            SliceOp::Join {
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
        let Live { slice, log, .. } = &mut *live;
        let _ = log.record(
            slice,
            SliceOp::Leave {
                id: player_id.to_string(),
            },
        );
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
    fn two_clients_join_one_slice_and_the_log_reloads() {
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
        for key in ["slice-alpha", "slice-beta"] {
            let mut client = TcpStream::connect(("127.0.0.1", port)).unwrap();
            let line = format!(
                "{{\"kind\":\"development-hello\",\"credential\":\"{key}\",\"worldId\":\"map_test\"}}\n"
            );
            client.write_all(line.as_bytes()).unwrap();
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
        assert_eq!(slice.gameplay().players.len(), 2);
        let replayed = crate::slice::replay_all(&dir, "map_test").unwrap();
        assert_eq!(replayed.gameplay(), slice.gameplay());
    }
}
