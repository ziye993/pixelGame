//! Headless load for the development slice protocol. Loopback only.

use std::collections::{BTreeMap, HashSet};
use std::env;
use std::io::{self, BufRead, BufReader, Read, Write};
use std::net::{SocketAddr, TcpStream};
use std::ops::Bound::{Excluded, Included};
use std::process::exit;
use std::sync::{Arc, OnceLock};
use std::thread;
use std::time::{Duration, Instant};

use serde::Deserialize;

const MAX_FRAME_BYTES: usize = 1_000_000;
const SOCKET_BUFFER_BYTES: usize = 32 * 1024;
const INPUT_PERIOD: Duration = Duration::from_millis(100);
const IO_POLL: Duration = Duration::from_millis(20);
const WSA_IO_PENDING: i32 = 997;
const PENDING_READ_LIMIT: Duration = Duration::from_millis(250);

#[derive(Default)]
struct ClientReport {
    player_id: Option<String>,
    reconnect_id: Option<String>,
    rejected: u64,
    visions: u64,
    bytes_in: u64,
    read_polls: u64,
    pending_read_observations: u64,
    invalid_frames: u64,
    reconnect_same: u64,
    reconnect_differ: u64,
    entered: bool,
    alive: bool,
    entered_in_field: bool,
    spawn_tile: Option<(i32, i32)>,
    selected_spawn_written: u64,
    input_written: u64,
    attack_written: u64,
    transport_errors: u64,
    transport_details: BTreeMap<String, u64>,
    ended: &'static str,
    ack_latencies_ms: Vec<u64>,
    exact_ack_latencies_ms: Vec<u64>,
    highest_echo: u64,
    presence: Vec<Presence>,
    aoi: Aoi,
    errors: BTreeMap<String, u64>,
}

#[derive(Clone, Copy)]
struct Presence {
    at: Instant,
    online: bool,
    in_field: bool,
}

#[derive(Default)]
struct Aoi {
    trusted: bool,
    last_seq: Option<u64>,
    visible_others: HashSet<String>,
    samples: u64,
    min: usize,
    max: usize,
    last: usize,
    gaps: u64,
}

impl Aoi {
    fn observe(&mut self, player_id: &str, vision: Incoming, in_field: bool) {
        if let (Some(previous), Some(current)) = (self.last_seq, vision.view_seq) {
            if current <= previous && !vision.full {
                return;
            }
            if current != previous.saturating_add(1) && !vision.full {
                self.gaps += 1;
                self.trusted = false;
                self.visible_others.clear();
            }
        }
        self.last_seq = vision.view_seq;
        if vision.full {
            self.trusted = true;
            self.visible_others.clear();
        }
        if !self.trusted {
            return;
        }
        for actor in vision.actors {
            if actor.id != player_id {
                self.visible_others.insert(actor.id);
            }
        }
        for id in vision.actor_leaves {
            self.visible_others.remove(&id);
        }
        if in_field {
            let count = self.visible_others.len();
            self.min = if self.samples == 0 {
                count
            } else {
                self.min.min(count)
            };
            self.max = self.max.max(count);
            self.last = count;
            self.samples += 1;
        }
    }
}

#[derive(Default, Deserialize)]
#[serde(default, rename_all = "camelCase")]
struct Incoming {
    kind: String,
    #[serde(rename = "type")]
    message_type: String,
    code: String,
    player_id: String,
    tiles: String,
    width: i32,
    height: i32,
    ack_input: u64,
    viewer_phase: String,
    viewer_inside: bool,
    full: bool,
    view_seq: Option<u64>,
    actors: Vec<Actor>,
    actor_leaves: Vec<String>,
}

#[derive(Deserialize)]
struct Actor {
    id: String,
    #[serde(default)]
    hp: i64,
}

#[derive(Deserialize)]
struct SpawnObstacles {
    cells: Vec<SpawnCell>,
    shops: Vec<SpawnShop>,
}

#[derive(Deserialize)]
struct SpawnCell {
    x: i32,
    y: i32,
}

#[derive(Deserialize)]
struct SpawnShop {
    x: i32,
    y: i32,
    w: i32,
    h: i32,
}

enum Frame {
    Message(Incoming, Instant),
    Idle,
    Closed,
    Skipped,
}

/// Reuse the same buffered connection through hello, map and live messages.
/// The partial line is retained across read deadlines; an oversized line is
/// discarded through its delimiter before attempting to parse another frame.
struct Wire<R> {
    reader: BufReader<R>,
    partial: Vec<u8>,
    discarding: bool,
    pending_read_started: Option<Instant>,
    capture_spawn_obstacles: bool,
    spawn_obstacles: Option<SpawnObstacles>,
}

impl<R: Read> Wire<R> {
    fn new(stream: R) -> Self {
        Self {
            reader: BufReader::with_capacity(SOCKET_BUFFER_BYTES, stream),
            partial: Vec::new(),
            discarding: false,
            pending_read_started: None,
            capture_spawn_obstacles: false,
            spawn_obstacles: None,
        }
    }

    fn receive(&mut self, report: &mut ClientReport) -> Frame {
        loop {
            if self.reader.buffer().is_empty() {
                report.read_polls += 1;
            }
            let buffer = match self.reader.fill_buf() {
                Ok([]) => {
                    if !self.partial.is_empty() {
                        report.invalid_frames += 1;
                        self.partial.clear();
                    }
                    return Frame::Closed;
                }
                Ok(buffer) => {
                    self.pending_read_started = None;
                    buffer
                }
                Err(error) => {
                    let interrupted = error.kind() == io::ErrorKind::Interrupted;
                    let pending = cfg!(windows) && error.raw_os_error() == Some(WSA_IO_PENDING);
                    if pending {
                        report.pending_read_observations += 1;
                        self.pending_read_started.get_or_insert_with(Instant::now);
                    }
                    if pending
                        || interrupted
                        || matches!(
                            error.kind(),
                            io::ErrorKind::WouldBlock | io::ErrorKind::TimedOut
                        )
                    {
                        if self
                            .pending_read_started
                            .is_some_and(|started| started.elapsed() >= PENDING_READ_LIMIT)
                        {
                            let pending_error = io::Error::from_raw_os_error(WSA_IO_PENDING);
                            report.transport_error("read_pending_deadline", &pending_error);
                            return Frame::Closed;
                        }
                        if interrupted {
                            continue;
                        }
                        // Preserve the buffered partial line while waiting for data.
                        return Frame::Idle;
                    }
                    report.transport_error("read", &error);
                    return Frame::Closed;
                }
            };
            let newline = buffer.iter().position(|&byte| byte == b'\n');
            let content = newline.unwrap_or(buffer.len());
            let oversized = !self.discarding && self.partial.len() + content > MAX_FRAME_BYTES;
            if oversized {
                self.discarding = true;
                self.partial.clear();
                report.invalid_frames += 1;
            } else if !self.discarding {
                self.partial.extend_from_slice(&buffer[..content]);
            }
            self.reader
                .consume(content + usize::from(newline.is_some()));
            if newline.is_none() {
                // Return control at least once during an invalid long frame.
                if self.discarding {
                    return Frame::Skipped;
                }
                continue;
            }
            if std::mem::take(&mut self.discarding) {
                return Frame::Skipped;
            }
            let received = Instant::now();
            let bytes = self.partial.trim_ascii();
            if bytes.is_empty() {
                self.partial.clear();
                return Frame::Skipped;
            }
            report.bytes_in += bytes.len() as u64;
            let decoded = serde_json::from_slice::<Incoming>(bytes);
            if self.capture_spawn_obstacles
                && decoded
                    .as_ref()
                    .is_ok_and(|message| message.message_type == "vision")
            {
                self.spawn_obstacles = serde_json::from_slice(bytes).ok();
                self.capture_spawn_obstacles = self.spawn_obstacles.is_none();
            }
            self.partial.clear();
            match decoded {
                Ok(mut message) => {
                    if message.message_type == "vision" {
                        report.visions += 1;
                    } else if message.message_type == "error" {
                        report.error(code_or(std::mem::take(&mut message.code), "error"));
                    }
                    return Frame::Message(message, received);
                }
                Err(_) => {
                    report.invalid_frames += 1;
                    return Frame::Skipped;
                }
            }
        }
    }
}

impl Wire<TcpStream> {
    fn send(&mut self, line: &mut String) -> io::Result<()> {
        line.push('\n');
        let result = self.reader.get_mut().write_all(line.as_bytes());
        line.pop();
        result
    }
}

impl ClientReport {
    fn error(&mut self, code: String) {
        *self.errors.entry(code).or_insert(0) += 1;
    }

    fn transport_error(&mut self, stage: &str, error: &io::Error) {
        self.transport_errors += 1;
        let mut key = format!("{stage}:{:?}", error.kind());
        if let Some(code) = error.raw_os_error() {
            key.push_str(&format!("({code})"));
        }
        *self.transport_details.entry(key).or_insert(0) += 1;
    }

    fn set_presence(&mut self, at: Instant, online: bool, in_field: bool) {
        if self
            .presence
            .last()
            .is_none_or(|last| (last.online, last.in_field) != (online, in_field))
        {
            self.presence.push(Presence {
                at,
                online,
                in_field,
            });
        }
    }

    fn observe(
        &mut self,
        vision: Incoming,
        received: Instant,
        pending: &mut BTreeMap<u64, Instant>,
    ) {
        let player_id = self.player_id.as_deref().unwrap_or_default();
        if let Some(actor) = vision.actors.iter().find(|actor| actor.id == player_id) {
            self.alive = actor.hp > 0;
            self.entered |= self.alive;
        }
        let in_field = self.alive
            && (vision.viewer_phase.is_empty() || vision.viewer_phase == "Alive")
            && !vision.viewer_inside
            && !vision.actor_leaves.iter().any(|id| id == player_id);
        self.entered_in_field |= in_field;
        let ack = vision.ack_input;
        self.aoi.observe(player_id, vision, in_field);
        self.set_presence(received, true, in_field);
        // Keep the historical LOAD latency definition for comparison, while
        // treating an exact echo as the only direct evidence for one input.
        if ack > self.highest_echo {
            for (_, sent) in pending.range((Excluded(self.highest_echo), Included(ack))) {
                self.ack_latencies_ms
                    .push(received.saturating_duration_since(*sent).as_millis() as u64);
            }
            self.highest_echo = ack;
        }
        if let Some(sent) = pending.remove(&ack) {
            self.exact_ack_latencies_ms
                .push(received.saturating_duration_since(sent).as_millis() as u64);
        }
    }
}

struct Options {
    addr: SocketAddr,
    world_id: String,
    mode: String,
    seconds: u64,
    stagger_ms: u64,
    spawn: Option<(i32, i32)>,
    spread: Option<OnceLock<Vec<(i32, i32)>>>,
    clients: usize,
}

fn main() {
    let mut addr = "127.0.0.1:17680".to_string();
    let mut world_id = "map_test".to_string();
    let mut clients = 1usize;
    let mut seconds = 8u64;
    let mut mode = "move".to_string();
    let mut stagger_ms = 0u64;
    let mut spawn_x: Option<i32> = None;
    let mut spawn_y: Option<i32> = None;
    let mut metrics = false;
    let mut layout = "row".to_owned();
    let mut args = env::args().skip(1);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--addr" => addr = args.next().unwrap_or_default(),
            "--world" => world_id = args.next().unwrap_or_default(),
            "--clients" => {
                clients = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .unwrap_or(clients)
            }
            "--seconds" => {
                seconds = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .unwrap_or(seconds)
            }
            "--mode" => mode = args.next().unwrap_or(mode),
            "--stagger-ms" => {
                stagger_ms = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .unwrap_or(stagger_ms)
            }
            "--x" => spawn_x = args.next().and_then(|value| value.parse().ok()),
            "--y" => spawn_y = args.next().and_then(|value| value.parse().ok()),
            "--metrics" => metrics = true,
            "--spawn-layout" => layout = args.next().unwrap_or_default(),
            _ => {
                eprintln!("usage: load-client --addr 127.0.0.1:17680 --clients 100 --seconds 8 --mode move [--spawn-layout row|spread] [--metrics]");
                exit(2);
            }
        }
    }
    if !matches!(mode.as_str(), "move" | "attack" | "reconnect" | "slow") {
        eprintln!("mode must be move, attack, reconnect, or slow");
        exit(2);
    }
    if !matches!(layout.as_str(), "row" | "spread")
        || (layout == "spread" && (spawn_x.is_some() || spawn_y.is_some() || mode == "reconnect"))
    {
        eprintln!(
            "--spawn-layout must be row or spread; spread requires a spawning mode without --x/--y"
        );
        exit(2);
    }
    let Some(addr) = loopback_addr(&addr) else {
        eprintln!("--addr requires a loopback IPv4 address, [::1], or localhost with a port");
        exit(2);
    };
    let options = Arc::new(Options {
        addr,
        world_id,
        mode,
        seconds,
        stagger_ms,
        spawn: spawn_x.zip(spawn_y),
        spread: (layout == "spread").then(OnceLock::new),
        clients,
    });
    let mut handles = Vec::with_capacity(clients);
    let mut workers_failed = 0;
    for index in 0..clients {
        let options = Arc::clone(&options);
        match thread::Builder::new().spawn(move || run_one(index, &options)) {
            Ok(handle) => handles.push((index, handle)),
            Err(_) => workers_failed += 1,
        }
    }
    let mut reports = Vec::with_capacity(handles.len());
    for (index, handle) in handles {
        match handle.join() {
            Ok(report) => reports.push((index, report)),
            Err(_) => workers_failed += 1,
        }
    }
    print_report(&options.mode, clients, &reports, workers_failed, metrics);
}

fn loopback_addr(raw: &str) -> Option<SocketAddr> {
    let parsed = if let Some(port) = raw.strip_prefix("localhost:") {
        SocketAddr::from(([127, 0, 0, 1], port.parse().ok()?))
    } else {
        raw.parse().ok()?
    };
    (parsed.ip().is_loopback() && parsed.port() != 0).then_some(parsed)
}

fn connect(addr: SocketAddr) -> Option<Wire<TcpStream>> {
    for _ in 0..50 {
        if let Ok(stream) = TcpStream::connect_timeout(&addr, Duration::from_millis(100)) {
            let _ = stream.set_nodelay(true);
            let _ = stream.set_read_timeout(Some(Duration::from_millis(50)));
            let _ = stream.set_write_timeout(Some(Duration::from_millis(250)));
            return Some(Wire::new(stream));
        }
        thread::sleep(Duration::from_millis(100));
    }
    None
}

fn run_one(index: usize, options: &Options) -> ClientReport {
    let mut report = ClientReport {
        ended: "connect_failed",
        ..ClientReport::default()
    };
    // Keep the historical per-worker ramp and duration.
    if options.stagger_ms > 0 {
        thread::sleep(Duration::from_millis(
            options.stagger_ms.saturating_mul(index as u64),
        ));
    }
    let Some(mut wire) = connect(options.addr) else {
        report.rejected += 1;
        return report;
    };
    let key = format!("load-{index:04}");
    let world_json = serde_json::to_string(&options.world_id).expect("serialize world ID");
    report.ended = "hello_failed";
    let Some(player_id) = hello(&mut wire, &world_json, &key, &mut report) else {
        return report;
    };
    report.player_id = Some(player_id);
    report.set_presence(Instant::now(), true, false);
    let map = read_map(&mut wire, &mut report);

    if options.mode == "reconnect" {
        report.ended = "reconnect_cycle";
        drop(wire);
        report.set_presence(Instant::now(), false, false);
        thread::sleep(Duration::from_millis(200));
        if let Some(mut again) = connect(options.addr) {
            if let Some(second) = hello(&mut again, &world_json, &key, &mut report) {
                report.set_presence(Instant::now(), true, false);
                if report.player_id.as_deref() == Some(second.as_str()) {
                    report.reconnect_same += 1;
                } else {
                    report.reconnect_differ += 1;
                }
                report.reconnect_id = Some(second);
                drop(again);
                report.set_presence(Instant::now(), false, false);
            }
        } else {
            report.rejected += 1;
        }
        return report;
    }

    let spawn = if let Some(spread) = &options.spread {
        if let Some(plan) = spread.get() {
            plan.get(index).copied()
        } else {
            map.as_ref().and_then(|map| {
                let world = read_spawn_obstacles(&mut wire, &mut report)?;
                spread
                    .get_or_init(|| spread_spawn_plan(map, &world, options.clients))
                    .get(index)
                    .copied()
            })
        }
    } else {
        Some(options.spawn.unwrap_or_else(|| {
            map.as_ref()
                .and_then(|map| spawn_from_map(index, &map.tiles, map.width, map.height))
                .unwrap_or_else(|| spawn_tile(index))
        }))
    };
    let Some((x, y)) = spawn else {
        report.error("qa_spawn_plan_unavailable".to_owned());
        report.ended = "no_spawn_plan";
        report.set_presence(Instant::now(), false, false);
        return report;
    };
    report.spawn_tile = Some((x, y));
    if let Err(error) = wire.send(&mut envelope(
        &world_json,
        1,
        &format!(r#"{{"type":"selectSpawn","x":{x},"y":{y}}}"#),
    )) {
        report.transport_error("spawn_write", &error);
        report.ended = "spawn_write_failed";
        report.set_presence(Instant::now(), false, false);
        return report;
    }
    report.selected_spawn_written = 1;
    let _ = wire
        .reader
        .get_ref()
        .set_read_timeout(Some(Duration::from_millis(1)));
    let started = Instant::now();
    let duration = Duration::from_secs(options.seconds);
    let mut next_send = started;
    let mut pending_inputs = BTreeMap::new();
    let mut input_seq = 1u64;
    let mut seq = 2u64;
    let slow = options.mode == "slow";
    let attack = options.mode == "attack";
    report.ended = "duration";
    'running: while started.elapsed() < duration {
        if slow {
            thread::sleep(Duration::from_millis(200));
        }
        for _ in 0..if slow { 8 } else { 64 } {
            match wire.receive(&mut report) {
                Frame::Message(message, received) if message.message_type == "vision" => {
                    report.observe(message, received, &mut pending_inputs);
                }
                Frame::Idle => break,
                Frame::Closed => {
                    report.ended = "peer_closed";
                    break 'running;
                }
                Frame::Message(..) | Frame::Skipped => {}
            }
        }
        let now = Instant::now();
        let in_field = report.presence.last().is_some_and(|last| last.in_field);
        if in_field
            && wire.pending_read_started.is_none()
            && now >= next_send
            && started.elapsed() < duration
        {
            // An identity retained from a previous QA run can start with an
            // old echo. Use a fresh range so it cannot acknowledge this run.
            input_seq = input_seq.max(report.highest_echo.saturating_add(1));
            let body = if attack {
                r#"{"type":"attack","aim":0}"#.to_string()
            } else {
                let move_x = if slow { 0 } else { 1 };
                format!(
                    r#"{{"type":"input","moveX":{move_x},"moveY":0,"aim":0,"inputSeq":{input_seq}}}"#
                )
            };
            if let Err(error) = wire.send(&mut envelope(&world_json, seq, &body)) {
                report.transport_error("action_write", &error);
                report.ended = "action_write_failed";
                break;
            }
            seq += 1;
            if attack {
                report.attack_written += 1;
            } else {
                report.input_written += 1;
                pending_inputs.insert(input_seq, Instant::now());
                input_seq += 1;
            }
            next_send = Instant::now() + INPUT_PERIOD;
        }
        thread::sleep(IO_POLL);
    }
    report.set_presence(Instant::now(), false, false);
    report
}

fn read_map(wire: &mut Wire<TcpStream>, report: &mut ClientReport) -> Option<Incoming> {
    let deadline = Instant::now() + Duration::from_secs(2);
    let mut pending = BTreeMap::new();
    while Instant::now() < deadline {
        match wire.receive(report) {
            Frame::Message(message, _) if message.message_type == "map" => return Some(message),
            Frame::Message(message, received) if message.message_type == "vision" => {
                report.observe(message, received, &mut pending);
            }
            Frame::Closed => return None,
            _ => {}
        }
    }
    None
}

fn read_spawn_obstacles(
    wire: &mut Wire<TcpStream>,
    report: &mut ClientReport,
) -> Option<SpawnObstacles> {
    wire.capture_spawn_obstacles = true;
    let deadline = Instant::now() + Duration::from_secs(2);
    let mut pending = BTreeMap::new();
    while Instant::now() < deadline {
        match wire.receive(report) {
            Frame::Message(vision, received) if vision.message_type == "vision" => {
                report.observe(vision, received, &mut pending);
                if let Some(obstacles) = wire.spawn_obstacles.take() {
                    return Some(obstacles);
                }
            }
            Frame::Closed => break,
            _ => {}
        }
    }
    wire.capture_spawn_obstacles = false;
    None
}

fn hello(
    wire: &mut Wire<TcpStream>,
    world_json: &str,
    key: &str,
    report: &mut ClientReport,
) -> Option<String> {
    let mut line =
        format!(r#"{{"kind":"development-hello","credential":"{key}","worldId":{world_json}}}"#);
    if let Err(error) = wire.send(&mut line) {
        report.transport_error("hello_write", &error);
        report.rejected += 1;
        return None;
    }
    let deadline = Instant::now() + Duration::from_secs(3);
    while Instant::now() < deadline {
        match wire.receive(report) {
            Frame::Message(message, _)
                if message.kind == "development-session" && !message.player_id.is_empty() =>
            {
                return Some(message.player_id);
            }
            Frame::Message(message, _) if message.kind == "development-rejected" => {
                report.error(code_or(message.code, "rejected"));
                break;
            }
            Frame::Closed => break,
            _ => {}
        }
    }
    report.rejected += 1;
    None
}

fn code_or(code: String, fallback: &str) -> String {
    if code.is_empty() {
        fallback.to_string()
    } else {
        code
    }
}

fn envelope(world_json: &str, seq: u64, body: &str) -> String {
    let body = body.trim_start_matches('{').trim_end_matches('}');
    format!(r#"{{"protocolVersion":1,"worldId":{world_json},"tick":0,"eventSeq":{seq},{body}}}"#)
}

fn spawn_from_map(index: usize, tiles: &str, width: i32, height: i32) -> Option<(i32, i32)> {
    let (_, _, ground) = map_ground(tiles, width, height)?;
    (!ground.is_empty()).then(|| ground[index % ground.len()])
}

fn map_ground(tiles: &str, width: i32, height: i32) -> Option<(i32, i32, Vec<(i32, i32)>)> {
    let (width, height) = if width > 0 && height > 0 {
        (width, height)
    } else {
        let side = (tiles.len() as f64).sqrt() as i32;
        (side, side)
    };
    if width < 2 || height < 2 || i64::from(width) * i64::from(height) != tiles.len() as i64 {
        return None;
    }
    let mut ground = Vec::new();
    for (offset, code) in tiles.bytes().enumerate() {
        if code == b'0' {
            let x = offset as i32 % width;
            let y = offset as i32 / width;
            if x > 1 && y > 1 && x < width - 2 && y < height - 2 {
                ground.push((x, y));
            }
        }
    }
    Some((width, height, ground))
}

fn spread_spawn_plan(
    map: &Incoming,
    obstacles: &SpawnObstacles,
    clients: usize,
) -> Vec<(i32, i32)> {
    let Some((width, height, ground)) = map_ground(&map.tiles, map.width, map.height) else {
        return Vec::new();
    };
    let cols = ((clients as f64).sqrt().ceil() as i32).clamp(1, width);
    let rows = clients.div_ceil(cols as usize).clamp(1, height as usize) as i32;
    let span_x = width - 4;
    let span_y = height - 4;
    let blocked: HashSet<_> = obstacles
        .cells
        .iter()
        .map(|cell| (cell.x, cell.y))
        .collect();
    let mut bins = vec![Vec::new(); (cols * rows) as usize];
    for (x, y) in ground {
        if blocked.contains(&(x, y))
            || obstacles.shops.iter().any(|shop| {
                x >= shop.x && x < shop.x + shop.w && y >= shop.y && y < shop.y + shop.h
            })
        {
            continue;
        }
        let bx = ((x - 2) * cols) / span_x;
        let by = ((y - 2) * rows) / span_y;
        let dx = (2 * (x - 2) + 1) * cols - (2 * bx + 1) * span_x;
        let dy = (2 * (y - 2) + 1) * rows - (2 * by + 1) * span_y;
        bins[(by * cols + bx) as usize].push((i64::from(dx).pow(2) + i64::from(dy).pow(2), (x, y)));
    }
    for bin in &mut bins {
        // Pop a deterministic cell closest to this sector's center.
        bin.sort_unstable_by(|left, right| right.cmp(left));
    }
    let mut plan = Vec::with_capacity(clients.min(map.tiles.len()));
    while plan.len() < clients {
        let previous = plan.len();
        for bin in &mut bins {
            if let Some((_, cell)) = bin.pop() {
                plan.push(cell);
                if plan.len() == clients {
                    break;
                }
            }
        }
        if plan.len() == previous {
            break;
        }
    }
    plan
}

fn spawn_tile(index: usize) -> (i32, i32) {
    let mut tiles = Vec::new();
    for y in 1..15 {
        for x in 1..15 {
            if x == 8 || ((7..15).contains(&x) && (7..15).contains(&y)) {
                continue;
            }
            tiles.push((x, y));
        }
    }
    tiles[index % tiles.len()]
}

fn percentile_ms(samples: &[u64], percentile: f64) -> u64 {
    if samples.is_empty() {
        return 0;
    }
    let index = ((samples.len() - 1) as f64 * percentile).round() as usize;
    samples[index]
}

fn print_report(
    mode: &str,
    clients: usize,
    reports: &[(usize, ClientReport)],
    workers_failed: usize,
    metrics: bool,
) {
    let workers = || reports.iter().map(|(_, report)| report);
    let connected = workers()
        .filter(|report| report.player_id.is_some())
        .count();
    let rejected = workers().map(|report| report.rejected).sum::<u64>();
    let entered = workers().filter(|report| report.entered).count();
    let alive = workers().filter(|report| report.alive).count();
    let visions = workers().map(|report| report.visions).sum::<u64>();
    let bytes_in = workers().map(|report| report.bytes_in).sum::<u64>();
    let reconnect_same = workers().map(|report| report.reconnect_same).sum::<u64>();
    let reconnect_differ = workers().map(|report| report.reconnect_differ).sum::<u64>();
    let mut errors = BTreeMap::<&str, u64>::new();
    let mut latencies = Vec::new();
    for report in workers() {
        latencies.extend(&report.ack_latencies_ms);
        for (code, count) in &report.errors {
            *errors.entry(code).or_insert(0) += count;
        }
    }
    latencies.sort_unstable();
    let errors: Vec<_> = errors
        .iter()
        .map(|(code, count)| format!("{code}:{count}"))
        .collect();
    let ack_p50 = percentile_ms(&latencies, 0.50);
    let ack_p99 = percentile_ms(&latencies, 0.99);
    let ack_max = latencies.last().copied().unwrap_or(0);
    println!(
        "LOAD mode={mode} clients={clients} connected={connected} rejected={rejected} entered={entered} alive={alive} visions={visions} bytes_in={bytes_in} ack_samples={} ack_ms_p50={ack_p50} ack_ms_p99={ack_p99} ack_ms_max={ack_max} reconnect_same={reconnect_same} reconnect_differ={reconnect_differ} errors={}",
        latencies.len(),
        errors.join(",")
    );
    if metrics {
        let unique = |qualifies: fn(&ClientReport) -> bool| {
            workers()
                .filter(|report| qualifies(report))
                .filter_map(|report| report.player_id.as_deref())
                .collect::<HashSet<_>>()
                .len()
        };
        let accepted_ids = workers()
            .flat_map(|report| [report.player_id.as_deref(), report.reconnect_id.as_deref()])
            .flatten()
            .collect::<HashSet<_>>()
            .len();
        let (peak_online, peak_in_field, all_in_field_ms) = peak_presence(reports, clients);
        let mut exact_latencies = workers()
            .flat_map(|report| report.exact_ack_latencies_ms.iter().copied())
            .collect::<Vec<_>>();
        exact_latencies.sort_unstable();
        let spawn_written = workers()
            .map(|report| report.selected_spawn_written)
            .sum::<u64>();
        let input_written = workers().map(|report| report.input_written).sum::<u64>();
        let attack_written = workers().map(|report| report.attack_written).sum::<u64>();
        let read_polls = workers().map(|report| report.read_polls).sum::<u64>();
        let pending_reads = workers()
            .map(|report| report.pending_read_observations)
            .sum::<u64>();
        let invalid_frames = workers().map(|report| report.invalid_frames).sum::<u64>();
        let transport_errors = workers().map(|report| report.transport_errors).sum::<u64>();
        println!("LOAD_METRICS unique_accepted={} unique_entered={} unique_action_written={} unique_input_echoed={} peak_online_workers={peak_online} peak_in_field_workers={peak_in_field} all_requested_in_field_ms={all_in_field_ms} spawn_written={spawn_written} input_written={input_written} input_exact_echo={} input_without_exact_echo={} attack_written={attack_written} exact_echo_ms_p50={} exact_echo_ms_p95={} exact_echo_ms_p99={} exact_echo_ms_max={} read_polls={read_polls} pending_read_observations={pending_reads} invalid_frames={invalid_frames} transport_errors={transport_errors} workers_failed={workers_failed}",
            accepted_ids,
            unique(|report| report.entered_in_field),
            unique(|report| report.input_written + report.attack_written > 0),
            unique(|report| !report.exact_ack_latencies_ms.is_empty()),
            exact_latencies.len(),
            input_written.saturating_sub(exact_latencies.len() as u64),
            percentile_ms(&exact_latencies, 0.50),
            percentile_ms(&exact_latencies, 0.95),
            percentile_ms(&exact_latencies, 0.99),
            exact_latencies.last().copied().unwrap_or(0),
        );
        for (index, report) in reports {
            let (x, y) = report.spawn_tile.unwrap_or((-1, -1));
            let in_field_ms = report
                .presence
                .windows(2)
                .filter(|pair| pair[0].in_field)
                .map(|pair| pair[1].at.saturating_duration_since(pair[0].at).as_millis())
                .sum::<u128>();
            let transport = report
                .transport_details
                .iter()
                .map(|(key, count)| format!("{key}:{count}"))
                .collect::<Vec<_>>()
                .join(",");
            let errors = report
                .errors
                .iter()
                .map(|(key, count)| format!("{key}:{count}"))
                .collect::<Vec<_>>()
                .join(",");
            println!("LOAD_WORKER worker={index} accepted={} entered={} last_observed_alive={} spawn_x={x} spawn_y={y} in_field_ms={in_field_ms} input_written={} input_exact_echo={} attack_written={} pending_read_observations={} ended={} transport={transport} errors={errors}",
                report.player_id.is_some(), report.entered_in_field, report.alive,
                report.input_written, report.exact_ack_latencies_ms.len(), report.attack_written,
                report.pending_read_observations, report.ended,
            );
            let aoi = &report.aoi;
            if report.player_id.is_some() {
                println!("LOAD_AOI worker={index} in_field_samples={} other_actors_min={} other_actors_max={} other_actors_last={} view_seq_gaps={}",
                    aoi.samples, aoi.min, aoi.max, aoi.last, aoi.gaps);
            }
        }
    }
}

fn peak_presence(reports: &[(usize, ClientReport)], requested: usize) -> (usize, usize, u128) {
    let mut transitions = Vec::new();
    for (_, report) in reports {
        let mut previous = (0i32, 0i32);
        for event in &report.presence {
            let next = (i32::from(event.online), i32::from(event.in_field));
            transitions.push((event.at, next.0 - previous.0, next.1 - previous.1));
            previous = next;
        }
    }
    transitions.sort_unstable_by_key(|event| event.0);
    let mut peak = (0, 0);
    let mut active = (0, 0);
    let mut previous = None;
    let mut all_in_field = Duration::ZERO;
    for group in transitions.chunk_by(|first, second| first.0 == second.0) {
        let at = group[0].0;
        if active.1 as usize == requested {
            if let Some(since) = previous {
                all_in_field += at.saturating_duration_since(since);
            }
        }
        previous = Some(at);
        for &(_, online, in_field) in group {
            active.0 += online;
            active.1 += in_field;
        }
        peak = (peak.0.max(active.0), peak.1.max(active.1));
    }
    (peak.0 as usize, peak.1 as usize, all_in_field.as_millis())
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::{json, Value};
    use std::io::Cursor;
    use std::net::TcpListener;
    use std::sync::Barrier;

    #[test]
    fn accepts_only_explicit_loopback_destinations() {
        for addr in [
            "127.0.0.1:17680",
            "127.1.0.1:17680",
            "[::1]:17680",
            "localhost:17680",
        ] {
            assert!(loopback_addr(addr).is_some(), "{addr}");
        }
        for addr in [
            "192.0.2.1:17680",
            "0.0.0.0:17680",
            "[::]:17680",
            "example.org:17680",
            "localhost:0",
        ] {
            assert!(loopback_addr(addr).is_none(), "{addr}");
        }
    }

    #[test]
    fn spread_plan_covers_sectors_without_reusing_tiles_or_selecting_visible_obstacles() {
        let map = Incoming {
            width: 32,
            height: 24,
            tiles: "0".repeat(32 * 24),
            ..Incoming::default()
        };
        let obstacles = SpawnObstacles {
            cells: vec![SpawnCell { x: 5, y: 4 }],
            shops: vec![SpawnShop {
                x: 10,
                y: 2,
                w: 14,
                h: 9,
            }],
        };
        let plan = spread_spawn_plan(&map, &obstacles, 24);
        assert_eq!(plan.len(), 24);
        assert_eq!(plan.iter().collect::<HashSet<_>>().len(), plan.len());
        assert_eq!(plan, spread_spawn_plan(&map, &obstacles, 24));
        assert!(!plan.contains(&(5, 4)));
        assert!(plan
            .iter()
            .all(|&(x, y)| !(10..24).contains(&x) || !(2..11).contains(&y)));
        for quadrant in [(false, false), (false, true), (true, false), (true, true)] {
            assert!(plan.iter().any(|&(x, y)| (x >= 16, y >= 12) == quadrant));
        }
    }

    #[test]
    fn complete_field_overlap_counts_only_the_shared_intervals() {
        let base = Instant::now();
        let worker = |arrival, departure| {
            let mut report = ClientReport::default();
            report.set_presence(base, true, false);
            report.set_presence(base + Duration::from_millis(arrival), true, true);
            report.set_presence(base + Duration::from_millis(departure), false, false);
            report
        };
        let reports = [(0, worker(20, 150)), (1, worker(100, 160))];
        assert_eq!(peak_presence(&reports, 2), (2, 2, 50));
        assert_eq!(peak_presence(&reports, 3), (2, 2, 0));
    }

    struct InterruptedFrame(bool, Cursor<&'static [u8]>, Cursor<&'static [u8]>);

    impl Read for InterruptedFrame {
        fn read(&mut self, output: &mut [u8]) -> io::Result<usize> {
            if self.0 {
                return self.2.read(output);
            }
            let count = self.1.read(output)?;
            if count == 0 {
                self.0 = true;
                return Err(io::ErrorKind::TimedOut.into());
            }
            Ok(count)
        }
    }

    #[test]
    fn carries_partial_frames_across_idle_and_recovers_after_invalid_lines() {
        let mut wire = Wire::new(InterruptedFrame(
            false,
            Cursor::new(br#"{"type":"vi"#),
            Cursor::new(b"sion\",\"ignored\":[]}\r\n\n{invalid}\n{\"type\":\"error\",\"code\":\"move_blocked\"}\npartial"),
        ));
        let mut report = ClientReport::default();
        assert!(matches!(wire.receive(&mut report), Frame::Idle));
        assert!(
            matches!(wire.receive(&mut report), Frame::Message(message, _) if message.message_type == "vision")
        );
        assert!(matches!(wire.receive(&mut report), Frame::Skipped));
        assert!(matches!(wire.receive(&mut report), Frame::Skipped));
        assert!(
            matches!(wire.receive(&mut report), Frame::Message(message, _) if message.message_type == "error")
        );
        assert!(matches!(wire.receive(&mut report), Frame::Closed));
        assert_eq!(report.errors.get("move_blocked"), Some(&1));
        assert_eq!(report.visions, 1);
        assert_eq!(report.invalid_frames, 2);
    }

    #[cfg(windows)]
    struct ScriptedReads(std::collections::VecDeque<io::Result<&'static [u8]>>);

    #[cfg(windows)]
    impl Read for ScriptedReads {
        fn read(&mut self, output: &mut [u8]) -> io::Result<usize> {
            let bytes = self.0.pop_front().unwrap_or(Ok(&[]))?;
            output[..bytes.len()].copy_from_slice(bytes);
            Ok(bytes.len())
        }
    }

    #[cfg(windows)]
    #[test]
    fn pending_read_preserves_the_partial_frame_until_progress() {
        let mut wire = Wire::new(ScriptedReads(
            [
                Ok(&br#"{"type":"vi"#[..]),
                Err(io::Error::from_raw_os_error(WSA_IO_PENDING)),
                Err(io::ErrorKind::TimedOut.into()),
                Ok(&b"sion\"}\n"[..]),
            ]
            .into(),
        ));
        let mut report = ClientReport::default();
        assert!(matches!(wire.receive(&mut report), Frame::Idle));
        assert!(wire.pending_read_started.is_some());
        assert!(matches!(wire.receive(&mut report), Frame::Idle));
        assert!(
            matches!(wire.receive(&mut report), Frame::Message(message, _) if message.message_type == "vision")
        );
        assert!(wire.pending_read_started.is_none());
        assert_eq!(report.pending_read_observations, 1);
        assert_eq!(report.transport_errors, 0);
    }

    #[cfg(windows)]
    #[test]
    fn pending_read_has_a_deadline_and_does_not_hide_a_reset() {
        let mut wire = Wire::new(ScriptedReads(
            [
                Err(io::Error::from_raw_os_error(WSA_IO_PENDING)),
                Err(io::ErrorKind::WouldBlock.into()),
            ]
            .into(),
        ));
        let mut report = ClientReport::default();
        assert!(matches!(wire.receive(&mut report), Frame::Idle));
        wire.pending_read_started = Some(Instant::now() - PENDING_READ_LIMIT);
        assert!(matches!(wire.receive(&mut report), Frame::Closed));
        assert_eq!(report.transport_errors, 1);
        assert!(report
            .transport_details
            .keys()
            .any(|key| key.starts_with("read_pending_deadline:")));

        let mut wire = Wire::new(ScriptedReads(
            [
                Err(io::Error::from_raw_os_error(WSA_IO_PENDING)),
                Err(io::ErrorKind::ConnectionReset.into()),
            ]
            .into(),
        ));
        let mut report = ClientReport::default();
        assert!(matches!(wire.receive(&mut report), Frame::Idle));
        assert!(matches!(wire.receive(&mut report), Frame::Closed));
        assert_eq!(
            report.transport_details.get("read:ConnectionReset"),
            Some(&1)
        );
    }

    #[test]
    fn discards_oversized_line_without_consuming_the_following_frame() {
        let mut payload = vec![b'a'; MAX_FRAME_BYTES + 1];
        payload.extend_from_slice(b"\n{\"type\":\"vision\"}\n");
        let mut wire = Wire::new(Cursor::new(payload));
        let mut report = ClientReport::default();
        loop {
            match wire.receive(&mut report) {
                Frame::Skipped => continue,
                Frame::Message(message, _) => {
                    assert_eq!(message.message_type, "vision");
                    break;
                }
                _ => panic!("expected valid frame after the oversized line"),
            }
        }
        assert_eq!(report.invalid_frames, 1);
        assert!(wire.partial.is_empty());
    }

    #[test]
    fn decodes_dense_batch_with_chunked_underlying_reads() {
        let line = format!(
            r#"{{"type":"vision","activity":{{"unused":"{}"}},"actors":[{{"id":"qa","hp":12}}]}}"#,
            "x".repeat(16384)
        );
        let frame = format!("{line}\n");
        let payload = frame.repeat(256);
        let mut wire = Wire::new(Cursor::new(payload.as_bytes()));
        let mut report = ClientReport::default();
        let start = Instant::now();
        for _ in 0..256 {
            assert!(
                matches!(wire.receive(&mut report), Frame::Message(message, _) if message.actors[0].hp == 12)
            );
        }
        let expected_reads = payload.len().div_ceil(SOCKET_BUFFER_BYTES) as u64;
        assert_eq!(report.read_polls, expected_reads);
        assert_eq!(report.visions, 256);
        assert_eq!(report.bytes_in, line.len() as u64 * 256);
        println!(
            "LOAD_BUFFER_BATCH visions={} framed_bytes={} read_polls={} elapsed_ms={:.2}",
            report.visions,
            payload.len(),
            report.read_polls,
            start.elapsed().as_secs_f64() * 1000.0
        );
    }

    #[test]
    fn tracks_visible_others_across_deltas_and_pauses_samples_on_gaps() {
        let mut aoi = Aoi::default();
        let incoming = |raw| serde_json::from_str::<Incoming>(raw).unwrap();
        aoi.observe(
            "self",
            incoming(
                r#"{"full":true,"viewSeq":1,"actors":[{"id":"self"},{"id":"near"},{"id":"left"}]}"#,
            ),
            true,
        );
        aoi.observe(
            "self",
            incoming(r#"{"viewSeq":2,"actors":[{"id":"near"}],"actorLeaves":["left"]}"#),
            true,
        );
        aoi.observe(
            "self",
            incoming(r#"{"viewSeq":4,"actors":[{"id":"uncertain"}]}"#),
            true,
        );
        aoi.observe(
            "self",
            incoming(r#"{"viewSeq":5,"actors":[{"id":"still-uncertain"}]}"#),
            true,
        );
        assert_eq!(
            (aoi.samples, aoi.min, aoi.max, aoi.last, aoi.gaps),
            (2, 1, 2, 1, 1)
        );
        aoi.observe(
            "self",
            incoming(r#"{"full":true,"viewSeq":6,"actors":[{"id":"self"}]}"#),
            false,
        );
        aoi.observe("self", incoming(r#"{"viewSeq":7,"actors":[]}"#), true);
        assert_eq!(
            (aoi.samples, aoi.min, aoi.max, aoi.last, aoi.gaps),
            (3, 0, 2, 0, 1)
        );
    }

    #[test]
    fn two_loopback_workers_count_inputs_and_exact_echoes_independently() {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let addr = listener.local_addr().unwrap();
        let ready = Arc::new(Barrier::new(2));
        let server = thread::spawn(move || {
            let peers = (0..2)
                .map(|_| {
                    let socket = listener.accept().unwrap().0;
                    let ready = Arc::clone(&ready);
                    thread::spawn(move || loopback_peer(socket, ready))
                })
                .collect::<Vec<_>>();
            for peer in peers {
                peer.join().unwrap();
            }
        });
        let options = Arc::new(Options {
            addr,
            world_id: "qa-rectangle".into(),
            mode: "move".into(),
            seconds: 2,
            stagger_ms: 10,
            spawn: None,
            spread: None,
            clients: 2,
        });
        let handles = (0..2)
            .map(|worker| {
                let options = Arc::clone(&options);
                thread::spawn(move || (worker, run_one(worker, &options)))
            })
            .collect::<Vec<_>>();
        let reports: Vec<_> = handles
            .into_iter()
            .map(|handle| handle.join().unwrap())
            .collect();
        server.join().unwrap();
        let (online, in_field, overlap) = peak_presence(&reports, 2);
        assert_eq!((online, in_field), (2, 2));
        assert!(overlap > 0);
        for (_, report) in &reports {
            assert_eq!(report.selected_spawn_written, 1);
            assert!(report.entered_in_field);
            assert_eq!(report.input_written, 3);
            assert_eq!(report.attack_written, 0);
            assert_eq!(report.ack_latencies_ms.len(), 2);
            assert_eq!(report.exact_ack_latencies_ms.len(), 1);
            assert_eq!(report.invalid_frames, 0);
            assert_eq!(report.errors.get("move_blocked"), Some(&1));
            assert_eq!((report.aoi.min, report.aoi.max, report.aoi.last), (1, 2, 1));
        }
        print_report("move", 2, &reports, 0, true);
    }

    fn loopback_peer(socket: TcpStream, ready: Arc<Barrier>) {
        socket.set_nodelay(true).unwrap();
        socket
            .set_read_timeout(Some(Duration::from_secs(2)))
            .unwrap();
        ready.wait();
        let mut wire = BufReader::new(socket);
        let hello = read_command(&mut wire).unwrap();
        assert_eq!(hello["kind"], "development-hello");
        let id = hello["credential"].as_str().unwrap();
        let initial = [
            json!({"kind":"development-session","playerId":id}),
            json!({"type":"map","width":10,"height":8,"tiles":"0".repeat(80)}),
        ]
        .into_iter()
        .map(|line| format!("{line}\n"))
        .collect::<String>();
        wire.get_mut().write_all(initial.as_bytes()).unwrap();
        let spawn = read_command(&mut wire).unwrap();
        assert_eq!(spawn["type"], "selectSpawn");
        assert_eq!(spawn["worldId"], "qa-rectangle");
        assert_eq!(spawn["y"], 2);
        send_test(
            &mut wire,
            json!({"type":"vision","full":true,"viewSeq":1,"viewerPhase":"Countdown","ackInput":40,
            "actors":[{"id":id,"hp":99},{"id":"near","hp":75},{"id":"left","hp":25}]}),
        );
        wire.get_ref()
            .set_read_timeout(Some(Duration::from_millis(60)))
            .unwrap();
        let early = read_command(&mut wire);
        assert!(early.is_err_and(|err| matches!(
            err.kind(),
            io::ErrorKind::TimedOut | io::ErrorKind::WouldBlock
        )));
        wire.get_ref()
            .set_read_timeout(Some(Duration::from_secs(2)))
            .unwrap();
        send_test(
            &mut wire,
            json!({"type":"vision","viewSeq":2,"viewerPhase":"Alive","ackInput":40}),
        );
        let first = read_command(&mut wire).unwrap();
        assert_eq!(first["inputSeq"], 41);
        send_test(&mut wire, json!({"type":"error","code":"move_blocked"}));
        let second = read_command(&mut wire).unwrap();
        assert_eq!(second["inputSeq"], 42);
        send_test(
            &mut wire,
            json!({"type":"vision","viewSeq":3,"viewerPhase":"Alive","ackInput":42,"actorLeaves":["left"]}),
        );
        send_test(
            &mut wire,
            json!({"type":"vision","viewSeq":4,"viewerPhase":"Alive","ackInput":42}),
        );
        let third = read_command(&mut wire).unwrap();
        assert_eq!(third["inputSeq"], 43);
    }

    fn read_command(wire: &mut BufReader<TcpStream>) -> io::Result<Value> {
        let mut raw = String::new();
        wire.read_line(&mut raw)?;
        serde_json::from_str(&raw).map_err(io::Error::other)
    }

    fn send_test(wire: &mut BufReader<TcpStream>, value: Value) {
        writeln!(wire.get_mut(), "{value}").unwrap();
    }
}
