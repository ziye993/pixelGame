//! Headless load for the development slice protocol. Loopback only.

use std::collections::BTreeMap;
use std::env;
use std::io::{Read, Write};
use std::net::TcpStream;
use std::process::exit;
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

use serde_json::Value;

struct Report {
    connected: u64,
    rejected: u64,
    visions: u64,
    bytes_in: u64,
    reconnect_same: u64,
    reconnect_differ: u64,
    entered: u64,
    alive: u64,
    errors: BTreeMap<String, u64>,
}

fn main() {
    let mut addr = "127.0.0.1:17680".to_string();
    let mut world_id = "map_test".to_string();
    let mut clients = 1usize;
    let mut seconds = 8u64;
    let mut mode = "move".to_string();
    let mut spawn_x: Option<i32> = None;
    let mut spawn_y: Option<i32> = None;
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
            "--x" => spawn_x = args.next().and_then(|value| value.parse().ok()),
            "--y" => spawn_y = args.next().and_then(|value| value.parse().ok()),
            _ => {
                eprintln!("usage: load-client --addr 127.0.0.1:17680 --clients 100 --seconds 8 --mode move");
                exit(2);
            }
        }
    }
    if !matches!(mode.as_str(), "move" | "attack" | "reconnect" | "slow") {
        eprintln!("mode must be move, attack, reconnect, or slow");
        exit(2);
    }
    let report = Arc::new(Mutex::new(Report {
        connected: 0,
        rejected: 0,
        visions: 0,
        bytes_in: 0,
        reconnect_same: 0,
        reconnect_differ: 0,
        entered: 0,
        alive: 0,
        errors: BTreeMap::new(),
    }));
    let mut handles = Vec::with_capacity(clients);
    for index in 0..clients {
        let addr = addr.clone();
        let world_id = world_id.clone();
        let mode = mode.clone();
        let report = Arc::clone(&report);
        handles.push(thread::spawn(move || {
            run_one(
                index, &addr, &world_id, &mode, seconds, spawn_x, spawn_y, &report,
            );
        }));
    }
    for handle in handles {
        let _ = handle.join();
    }
    let report = report.lock().expect("report");
    let errors: Vec<String> = report
        .errors
        .iter()
        .map(|(code, count)| format!("{code}:{count}"))
        .collect();
    println!(
        "LOAD mode={mode} clients={clients} connected={} rejected={} entered={} alive={} visions={} bytes_in={} reconnect_same={} reconnect_differ={} errors={}",
        report.connected,
        report.rejected,
        report.entered,
        report.alive,
        report.visions,
        report.bytes_in,
        report.reconnect_same,
        report.reconnect_differ,
        errors.join(",")
    );
}

fn run_one(
    index: usize,
    addr: &str,
    world_id: &str,
    mode: &str,
    seconds: u64,
    spawn_x: Option<i32>,
    spawn_y: Option<i32>,
    report: &Mutex<Report>,
) {
    let Some(mut stream) = connect(addr) else {
        bump(report, |item| item.rejected += 1);
        return;
    };
    let key = format!("load-{index:04}");
    let Some((player_id, mut pending)) = hello(&mut stream, world_id, &key, report) else {
        return;
    };
    bump(report, |item| item.connected += 1);
    let tiles = read_map(&mut stream, &mut pending, report);
    if mode == "reconnect" {
        drop(stream);
        thread::sleep(Duration::from_millis(200));
        let Some(mut again) = connect(addr) else {
            bump(report, |item| item.rejected += 1);
            return;
        };
        match hello(&mut again, world_id, &key, report) {
            Some((second, _)) if second == player_id => {
                bump(report, |item| item.reconnect_same += 1)
            }
            Some(_) => bump(report, |item| item.reconnect_differ += 1),
            None => {}
        }
        return;
    }
    let (x, y) = match (spawn_x, spawn_y) {
        (Some(x), Some(y)) => (x, y),
        _ => spawn_from_map(index, &tiles).unwrap_or_else(|| spawn_tile(index)),
    };
    let mut entered = false;
    let mut alive = false;
    let mut seq = 1u64;
    let _ = send(
        &mut stream,
        &envelope(
            world_id,
            seq,
            &format!(r#"{{"type":"selectSpawn","x":{x},"y":{y}}}"#),
        ),
    );
    seq += 1;
    let started = Instant::now();
    let mut next_send = Instant::now();
    let mut pending = Vec::new();
    while started.elapsed() < Duration::from_secs(seconds) {
        if mode == "slow" {
            thread::sleep(Duration::from_millis(200));
        }
        drain(
            &mut stream,
            &mut pending,
            report,
            &player_id,
            &mut entered,
            &mut alive,
        );
        if Instant::now() >= next_send {
            let body = if mode == "attack" {
                format!(r#"{{"type":"attack","aim":0}}"#)
            } else {
                r#"{"type":"input","moveX":1,"moveY":0,"aim":0}"#.to_string()
            };
            let line = envelope(world_id, seq, &body);
            if send(&mut stream, &line).is_err() {
                break;
            }
            seq += 1;
            next_send = Instant::now() + Duration::from_millis(100);
        }
        thread::sleep(Duration::from_millis(20));
    }
    if entered {
        bump(report, |item| item.entered += 1);
    }
    if alive {
        bump(report, |item| item.alive += 1);
    }
}

fn spawn_from_map(index: usize, tiles: &str) -> Option<(i32, i32)> {
    if tiles.is_empty() {
        return None;
    }
    let width = (tiles.len() as f64).sqrt() as i32;
    if width < 2 || width * width != tiles.len() as i32 {
        return None;
    }
    let mut ground = Vec::new();
    for (offset, code) in tiles.bytes().enumerate() {
        if code == b'0' {
            let x = (offset as i32) % width;
            let y = (offset as i32) / width;
            if x > 1 && y > 1 && x < width - 2 && y < width - 2 {
                ground.push((x, y));
            }
        }
    }
    if ground.is_empty() {
        return None;
    }
    Some(ground[index % ground.len()])
}

fn spawn_tile(index: usize) -> (i32, i32) {
    let mut tiles = Vec::new();
    for y in 1..15 {
        for x in 1..15 {
            if x == 8 {
                continue;
            }
            if (7..15).contains(&x) && (7..15).contains(&y) {
                continue;
            }
            tiles.push((x, y));
        }
    }
    tiles[index % tiles.len()]
}

fn connect(addr: &str) -> Option<TcpStream> {
    for _ in 0..50 {
        if let Ok(stream) = TcpStream::connect(addr) {
            let _ = stream.set_nodelay(true);
            let _ = stream.set_read_timeout(Some(Duration::from_millis(50)));
            return Some(stream);
        }
        thread::sleep(Duration::from_millis(100));
    }
    None
}

fn read_map(stream: &mut TcpStream, pending: &mut Vec<u8>, report: &Mutex<Report>) -> String {
    let deadline = Instant::now() + Duration::from_secs(2);
    while Instant::now() < deadline {
        if let Some(text) = read_one(stream, pending, report) {
            if let Ok(value) = serde_json::from_str::<Value>(&text) {
                if value.get("type").and_then(Value::as_str) == Some("map") {
                    return value
                        .get("tiles")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_string();
                }
            }
        }
    }
    String::new()
}

fn hello(
    stream: &mut TcpStream,
    world_id: &str,
    key: &str,
    report: &Mutex<Report>,
) -> Option<(String, Vec<u8>)> {
    let line =
        format!(r#"{{"kind":"development-hello","credential":"{key}","worldId":"{world_id}"}}"#);
    send(stream, &line).ok()?;
    let mut pending = Vec::new();
    let deadline = Instant::now() + Duration::from_secs(3);
    while Instant::now() < deadline {
        if let Some(text) = read_one(stream, &mut pending, report) {
            let value: Value = serde_json::from_str(&text).unwrap_or(Value::Null);
            if value.get("kind").and_then(Value::as_str) == Some("development-session") {
                let id = value
                    .get("playerId")
                    .and_then(Value::as_str)
                    .map(str::to_string)?;
                return Some((id, pending));
            }
            if value.get("kind").and_then(Value::as_str) == Some("development-rejected") {
                let code = value
                    .get("code")
                    .and_then(Value::as_str)
                    .unwrap_or("rejected")
                    .to_string();
                bump(report, |item| *item.errors.entry(code).or_insert(0) += 1);
                bump(report, |item| item.rejected += 1);
                return None;
            }
        }
    }
    bump(report, |item| item.rejected += 1);
    None
}

fn envelope(world_id: &str, seq: u64, body: &str) -> String {
    let body = body.trim_start_matches('{').trim_end_matches('}');
    format!(r#"{{"protocolVersion":1,"worldId":"{world_id}","tick":0,"eventSeq":{seq},{body}}}"#)
}

fn send(stream: &mut TcpStream, line: &str) -> std::io::Result<()> {
    stream.write_all(line.as_bytes())?;
    stream.write_all(b"\n")?;
    stream.flush()
}

fn drain(
    stream: &mut TcpStream,
    pending: &mut Vec<u8>,
    report: &Mutex<Report>,
    player_id: &str,
    entered: &mut bool,
    alive: &mut bool,
) {
    for _ in 0..8 {
        let Some(text) = read_one(stream, pending, report) else {
            break;
        };
        if let Ok(value) = serde_json::from_str::<Value>(&text) {
            if value.get("type").and_then(Value::as_str) != Some("vision") {
                continue;
            }
            let mut saw_self = false;
            let mut self_alive = false;
            if let Some(actors) = value.get("actors").and_then(Value::as_array) {
                for actor in actors {
                    if actor.get("id").and_then(Value::as_str) == Some(player_id) {
                        saw_self = true;
                        self_alive = actor.get("hp").and_then(Value::as_i64).unwrap_or(0) > 0;
                    }
                }
            }
            if self_alive {
                *entered = true;
                *alive = true;
            } else if saw_self {
                *alive = false;
            }
        }
    }
}

fn read_one(
    stream: &mut TcpStream,
    pending: &mut Vec<u8>,
    report: &Mutex<Report>,
) -> Option<String> {
    let mut byte = [0u8; 1];
    loop {
        match stream.read(&mut byte) {
            Ok(0) => return None,
            Ok(_) => pending.push(byte[0]),
            Err(error)
                if error.kind() == std::io::ErrorKind::WouldBlock
                    || error.kind() == std::io::ErrorKind::TimedOut =>
            {
                break;
            }
            Err(_) => return None,
        }
        if byte[0] == b'\n' {
            break;
        }
        if pending.len() > 1_000_000 {
            pending.clear();
            return None;
        }
    }
    let split = pending.iter().position(|byte| *byte == b'\n')?;
    let line: Vec<u8> = pending.drain(..=split).collect();
    let text = String::from_utf8_lossy(&line).trim().to_string();
    if text.is_empty() {
        return None;
    }
    bump(report, |item| item.bytes_in += text.len() as u64);
    if let Ok(value) = serde_json::from_str::<Value>(&text) {
        match value.get("type").and_then(Value::as_str) {
            Some("vision") => bump(report, |item| item.visions += 1),
            Some("error") => {
                let code = value
                    .get("code")
                    .and_then(Value::as_str)
                    .unwrap_or("error")
                    .to_string();
                bump(report, |item| *item.errors.entry(code).or_insert(0) += 1);
            }
            _ => {}
        }
    }
    Some(text)
}

fn bump(report: &Mutex<Report>, change: impl FnOnce(&mut Report)) {
    if let Ok(mut report) = report.lock() {
        change(&mut report);
    }
}
