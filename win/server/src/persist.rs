//! Local snapshot and ordered log. No client prediction or interpolation is stored.
//!
//! Commit point: `Store::append` returns after `File::sync_all`.
//! Loss window: an in-memory change that has not reached a successful append is
//! absent after open. A torn tail on the log is ignored. A failed or corrupt
//! snapshot file is not promoted over the previous valid snapshot.

use std::fs::{self, File, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::{SimSnapshot, World, WorldCommand, WorldConfig};

pub const FORMAT_VERSION: u32 = 1;

#[derive(Debug, PartialEq, Eq)]
pub enum StoreError {
    Io,
    Corrupt,
    Rejected,
    UnsupportedVersion(u32),
    WorldMismatch,
    TickRateMismatch,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub enum StoredOp {
    Start,
    Command(WorldCommand),
    Tick,
    AdvanceMillis(u64),
    Shutdown,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
struct LogBody {
    id: u64,
    world_id: String,
    tick: u64,
    seq: u64,
    version: u32,
    kind: String,
    payload: Value,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
struct SnapshotBody {
    version: u32,
    world_id: String,
    tick_rate_hz: u32,
    tick: u64,
    last_event_seq: u64,
    rng_state: u64,
    state: SimSnapshot,
}

#[derive(Serialize, Deserialize)]
struct Sealed<T> {
    body: T,
    integrity: u64,
}

pub struct Store {
    root: PathBuf,
    ids: Vec<u64>,
    next_seq: u64,
}

impl Store {
    pub fn create(root: &Path) -> Result<Self, StoreError> {
        fs::create_dir_all(root).map_err(|_| StoreError::Io)?;
        let file = File::create(root.join("log.bin")).map_err(|_| StoreError::Io)?;
        file.sync_all().map_err(|_| StoreError::Io)?;
        Ok(Self {
            root: root.to_path_buf(),
            ids: Vec::new(),
            next_seq: 1,
        })
    }

    pub fn open(root: &Path) -> Result<Self, StoreError> {
        let records = read_log(&root.join("log.bin"))?;
        let mut ids = Vec::new();
        let mut next_seq = 1u64;
        for record in records {
            if ids.contains(&record.id) {
                continue;
            }
            ids.push(record.id);
            next_seq = next_seq.max(record.seq.saturating_add(1));
        }
        Ok(Self {
            root: root.to_path_buf(),
            ids,
            next_seq,
        })
    }

    pub fn append(&mut self, world: &World, op: &StoredOp) -> Result<u64, StoreError> {
        let seq = self.next_seq;
        if self.ids.contains(&seq) {
            return Ok(seq);
        }
        let body = log_body(seq, world, op);
        write_record(&self.root.join("log.bin"), &body)?;
        self.ids.push(seq);
        self.next_seq = seq.saturating_add(1);
        Ok(seq)
    }

    /// Appends a second copy of the last complete log record. Recovery must apply that seq once.
    pub fn repeat_last_record(&self) -> Result<(), StoreError> {
        let bytes = fs::read(self.root.join("log.bin")).map_err(|_| StoreError::Io)?;
        let mut offset = 0usize;
        let mut last_start = 0usize;
        let mut last_end = 0usize;
        while offset + 4 <= bytes.len() {
            let len = u32::from_le_bytes(bytes[offset..offset + 4].try_into().unwrap()) as usize;
            let total = 4 + len + 8;
            if offset + total > bytes.len() {
                break;
            }
            last_start = offset;
            offset += total;
            last_end = offset;
        }
        if last_end == 0 {
            return Err(StoreError::Corrupt);
        }
        let mut file = OpenOptions::new()
            .append(true)
            .open(self.root.join("log.bin"))
            .map_err(|_| StoreError::Io)?;
        file.write_all(&bytes[last_start..last_end])
            .map_err(|_| StoreError::Io)?;
        file.sync_all().map_err(|_| StoreError::Io)?;
        Ok(())
    }

    pub fn save_snapshot(&self, world: &World, last_event_seq: u64) -> Result<(), StoreError> {
        let state = world.snapshot();
        let body = SnapshotBody {
            version: FORMAT_VERSION,
            world_id: world_id_of(world),
            tick_rate_hz: world.health().tick_rate_hz,
            tick: state.tick,
            last_event_seq,
            rng_state: state.rng_state,
            state,
        };
        if body.tick != body.state.tick || body.rng_state != body.state.rng_state {
            return Err(StoreError::Corrupt);
        }
        let bytes = seal(&body)?;
        self.stage_tmp(&bytes)?;
        self.commit_staged_snapshot()
    }

    pub fn stage_tmp(&self, bytes: &[u8]) -> Result<(), StoreError> {
        let path = self.root.join("snapshot.tmp");
        let mut file = File::create(&path).map_err(|_| StoreError::Io)?;
        file.write_all(bytes).map_err(|_| StoreError::Io)?;
        file.sync_all().map_err(|_| StoreError::Io)?;
        Ok(())
    }

    pub fn commit_staged_snapshot(&self) -> Result<(), StoreError> {
        let tmp = self.root.join("snapshot.tmp");
        let bytes = fs::read(&tmp).map_err(|_| StoreError::Io)?;
        if decode_snapshot(&bytes).is_err() {
            let _ = fs::remove_file(&tmp);
            return Err(StoreError::Corrupt);
        }
        let current = self.root.join("snapshot.bin");
        let prev = self.root.join("snapshot.prev.bin");
        if current.exists() {
            if prev.exists() {
                fs::remove_file(&prev).map_err(|_| StoreError::Io)?;
            }
            fs::rename(&current, &prev).map_err(|_| StoreError::Io)?;
        }
        fs::rename(&tmp, &current).map_err(|_| StoreError::Io)?;
        Ok(())
    }

    pub fn damage_current(&self) {
        let path = self.root.join("snapshot.bin");
        let mut bytes = fs::read(&path).unwrap_or_default();
        if bytes.is_empty() {
            bytes.push(0);
        } else {
            bytes[0] ^= 0xFF;
        }
        let _ = fs::write(path, bytes);
    }

    pub fn plant_unsupported_current(&self) -> Result<(), StoreError> {
        let mut body = load_best(&self.root)?.0;
        body.version = 99;
        let bytes = seal(&body)?;
        fs::write(self.root.join("snapshot.bin"), bytes).map_err(|_| StoreError::Io)?;
        Ok(())
    }

    pub fn tear_log_tail(&self) -> Result<(), StoreError> {
        let mut file = OpenOptions::new()
            .append(true)
            .open(self.root.join("log.bin"))
            .map_err(|_| StoreError::Io)?;
        file.write_all(&[1, 2, 3]).map_err(|_| StoreError::Io)?;
        file.sync_all().map_err(|_| StoreError::Io)?;
        Ok(())
    }

    pub fn last_event_seq(&self) -> Result<u64, StoreError> {
        Ok(load_best(&self.root)?.0.last_event_seq)
    }
}

pub struct Durable {
    world: World,
    store: Store,
    snapshot_every: u64,
    ticks_since_snapshot: u64,
    last_event_seq: u64,
}

impl Durable {
    pub fn create(
        config: WorldConfig,
        root: &Path,
        snapshot_every: u64,
    ) -> Result<Self, StoreError> {
        let mut store = Store::create(root)?;
        let mut world = World::new(config).map_err(|_| StoreError::WorldMismatch)?;
        world.start().map_err(|_| StoreError::Rejected)?;
        let seq = store.append(&world, &StoredOp::Start)?;
        store.save_snapshot(&world, seq)?;
        Ok(Self {
            world,
            store,
            snapshot_every: snapshot_every.max(1),
            ticks_since_snapshot: 0,
            last_event_seq: seq,
        })
    }

    pub fn open(config: WorldConfig, root: &Path, snapshot_every: u64) -> Result<Self, StoreError> {
        let store = Store::open(root)?;
        let (body, ops) = recover(root)?;
        if body.world_id != config.world_id {
            return Err(StoreError::WorldMismatch);
        }
        if body.tick_rate_hz != config.tick_rate_hz {
            return Err(StoreError::TickRateMismatch);
        }
        let mut world =
            World::from_snapshot(config, body.state).map_err(|_| StoreError::Corrupt)?;
        let mut last_event_seq = body.last_event_seq;
        let mut applied = std::collections::BTreeSet::new();
        for (seq, op) in ops {
            if seq <= body.last_event_seq || !applied.insert(seq) {
                continue;
            }
            apply_op(&mut world, op)?;
            last_event_seq = seq;
        }
        Ok(Self {
            world,
            store,
            snapshot_every: snapshot_every.max(1),
            ticks_since_snapshot: 0,
            last_event_seq,
        })
    }

    pub fn apply(&mut self, command: WorldCommand) -> Result<(), StoreError> {
        self.world
            .apply(command.clone())
            .map_err(|_| StoreError::Rejected)?;
        let seq = self
            .store
            .append(&self.world, &StoredOp::Command(command))?;
        self.last_event_seq = seq;
        Ok(())
    }

    pub fn tick(&mut self) -> Result<(), StoreError> {
        self.world.tick().map_err(|_| StoreError::Rejected)?;
        let seq = self.store.append(&self.world, &StoredOp::Tick)?;
        self.last_event_seq = seq;
        self.ticks_since_snapshot = self.ticks_since_snapshot.saturating_add(1);
        if self.ticks_since_snapshot >= self.snapshot_every {
            self.store.save_snapshot(&self.world, self.last_event_seq)?;
            self.ticks_since_snapshot = 0;
        }
        Ok(())
    }

    pub fn advance_millis(&mut self, ms: u64) -> Result<(), StoreError> {
        self.world.advance_millis(ms);
        let seq = self
            .store
            .append(&self.world, &StoredOp::AdvanceMillis(ms))?;
        self.last_event_seq = seq;
        Ok(())
    }

    pub fn apply_uncommitted(&mut self, command: WorldCommand) -> Result<(), StoreError> {
        self.world.apply(command).map_err(|_| StoreError::Corrupt)?;
        Ok(())
    }

    pub fn snapshot(&self) -> SimSnapshot {
        self.world.snapshot()
    }

    pub fn store(&self) -> &Store {
        &self.store
    }

    pub fn into_world(self) -> World {
        self.world
    }
}

fn apply_op(world: &mut World, op: StoredOp) -> Result<(), StoreError> {
    let result = match op {
        StoredOp::Start => {
            if world.health().phase == crate::WorldPhase::Starting {
                world.start()
            } else {
                Ok(Vec::new())
            }
        }
        StoredOp::Command(command) => world.apply(command),
        StoredOp::Tick => world.tick(),
        StoredOp::AdvanceMillis(ms) => {
            world.advance_millis(ms);
            Ok(Vec::new())
        }
        StoredOp::Shutdown => world.shutdown(),
    };
    result.map(|_| ()).map_err(|_| StoreError::Corrupt)
}

fn recover(root: &Path) -> Result<(SnapshotBody, Vec<(u64, StoredOp)>), StoreError> {
    let (body, _) = load_best(root)?;
    let mut ops = Vec::new();
    for record in read_log(&root.join("log.bin"))? {
        if record.seq <= body.last_event_seq {
            continue;
        }
        ops.push((record.seq, decode_op(&record)?));
    }
    Ok((body, ops))
}

fn load_best(root: &Path) -> Result<(SnapshotBody, &'static str), StoreError> {
    let current = decode_file(&root.join("snapshot.bin"));
    if let Ok(body) = current {
        return Ok((body, "current"));
    }
    let prev = decode_file(&root.join("snapshot.prev.bin"));
    if let Ok(body) = prev {
        return Ok((body, "prev"));
    }
    Err(current.err().unwrap_or(StoreError::Corrupt))
}

fn decode_file(path: &Path) -> Result<SnapshotBody, StoreError> {
    let bytes = fs::read(path).map_err(|_| StoreError::Corrupt)?;
    decode_snapshot(&bytes)
}

fn decode_snapshot(bytes: &[u8]) -> Result<SnapshotBody, StoreError> {
    let sealed: Sealed<SnapshotBody> =
        serde_json::from_slice(bytes).map_err(|_| StoreError::Corrupt)?;
    let encoded = serde_json::to_vec(&sealed.body).map_err(|_| StoreError::Corrupt)?;
    if fnv64(&encoded) != sealed.integrity {
        return Err(StoreError::Corrupt);
    }
    if sealed.body.version != FORMAT_VERSION {
        return Err(StoreError::UnsupportedVersion(sealed.body.version));
    }
    if sealed.body.rng_state != sealed.body.state.rng_state
        || sealed.body.tick != sealed.body.state.tick
    {
        return Err(StoreError::Corrupt);
    }
    Ok(sealed.body)
}

fn log_body(seq: u64, world: &World, op: &StoredOp) -> LogBody {
    let (kind, payload) = match op {
        StoredOp::Start => ("start", Value::Null),
        StoredOp::Tick => ("tick", Value::Null),
        StoredOp::Shutdown => ("shutdown", Value::Null),
        StoredOp::AdvanceMillis(ms) => ("advanceMillis", Value::from(*ms)),
        StoredOp::Command(command) => (
            "command",
            serde_json::to_value(command).unwrap_or(Value::Null),
        ),
    };
    LogBody {
        id: seq,
        world_id: world_id_of(world),
        tick: world.snapshot().tick,
        seq,
        version: FORMAT_VERSION,
        kind: kind.into(),
        payload,
    }
}

fn decode_op(body: &LogBody) -> Result<StoredOp, StoreError> {
    if body.id != body.seq || body.version != FORMAT_VERSION {
        return Err(StoreError::Corrupt);
    }
    match body.kind.as_str() {
        "start" => Ok(StoredOp::Start),
        "tick" => Ok(StoredOp::Tick),
        "shutdown" => Ok(StoredOp::Shutdown),
        "advanceMillis" => body
            .payload
            .as_u64()
            .map(StoredOp::AdvanceMillis)
            .ok_or(StoreError::Corrupt),
        "command" => serde_json::from_value(body.payload.clone())
            .map(StoredOp::Command)
            .map_err(|_| StoreError::Corrupt),
        _ => Err(StoreError::UnsupportedVersion(body.version)),
    }
}

fn write_record(path: &Path, body: &LogBody) -> Result<(), StoreError> {
    let encoded = serde_json::to_vec(body).map_err(|_| StoreError::Io)?;
    let sum = fnv64(&encoded);
    let mut file = OpenOptions::new()
        .create(true)
        .append(true)
        .open(path)
        .map_err(|_| StoreError::Io)?;
    file.write_all(&(encoded.len() as u32).to_le_bytes())
        .map_err(|_| StoreError::Io)?;
    file.write_all(&encoded).map_err(|_| StoreError::Io)?;
    file.write_all(&sum.to_le_bytes())
        .map_err(|_| StoreError::Io)?;
    file.sync_all().map_err(|_| StoreError::Io)?;
    Ok(())
}

fn read_log(path: &Path) -> Result<Vec<LogBody>, StoreError> {
    let mut bytes = fs::read(path).map_err(|_| StoreError::Io)?;
    let mut records = Vec::new();
    while !bytes.is_empty() {
        if bytes.len() < 4 {
            break;
        }
        let len = u32::from_le_bytes(bytes[0..4].try_into().unwrap()) as usize;
        if bytes.len() < 4 + len + 8 {
            break;
        }
        let body = bytes[4..4 + len].to_vec();
        let sum = u64::from_le_bytes(bytes[4 + len..4 + len + 8].try_into().unwrap());
        if fnv64(&body) != sum {
            return Err(StoreError::Corrupt);
        }
        let record: LogBody = serde_json::from_slice(&body).map_err(|_| StoreError::Corrupt)?;
        records.push(record);
        bytes = bytes[4 + len + 8..].to_vec();
    }
    Ok(records)
}

fn seal<T: Serialize>(body: &T) -> Result<Vec<u8>, StoreError> {
    let encoded = serde_json::to_vec(body).map_err(|_| StoreError::Io)?;
    let sealed = Sealed {
        integrity: fnv64(&encoded),
        body,
    };
    serde_json::to_vec(&sealed).map_err(|_| StoreError::Io)
}

fn world_id_of(world: &World) -> String {
    world.world_id().to_string()
}

fn fnv64(data: &[u8]) -> u64 {
    let mut hash = 0xcbf29ce484222325u64;
    for byte in data {
        hash ^= u64::from(*byte);
        hash = hash.wrapping_mul(0x100000001b3);
    }
    hash
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{LifePhase, WorldCommand, WorldConfig, TICK_RATE_HZ};
    use std::time::{SystemTime, UNIX_EPOCH};

    fn config() -> WorldConfig {
        WorldConfig {
            world_id: "map_test".into(),
            tick_rate_hz: TICK_RATE_HZ,
            room_ttl_sec: 300,
            self_play_room: false,
            self_play_on: false,
            self_play_bot_count: 2,
            max_bots: 0,
            bots_enabled: true,
        }
    }

    fn scratch(name: &str) -> PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("win-world-{name}-{nanos}"));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn alive(world: &mut Durable, player_id: &str) {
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
    fn restart_matches_and_the_next_tick_keeps_rng() {
        let dir = scratch("restart");
        let mut live = Durable::create(config(), &dir, 10).unwrap();
        alive(&mut live, "human_01");
        live.tick().unwrap();
        let reopened = Durable::open(config(), &dir, 10).unwrap();
        assert_eq!(live.snapshot(), reopened.snapshot());
        let mut continued = reopened.into_world();
        live.tick().unwrap();
        continued.tick().unwrap();
        assert_eq!(live.snapshot(), continued.snapshot());
        assert!(live.snapshot().rng_state != 0);
    }

    #[test]
    fn uncommitted_command_is_outside_the_durable_window() {
        let dir = scratch("loss");
        let mut live = Durable::create(config(), &dir, 10).unwrap();
        alive(&mut live, "human_01");
        let committed = live.snapshot();
        live.apply_uncommitted(WorldCommand::Connect {
            player_id: "human_02".into(),
        })
        .unwrap();
        assert!(live.snapshot().bodies.contains_key("human_02"));
        let opened = Durable::open(config(), &dir, 10).unwrap();
        assert_eq!(opened.snapshot(), committed);
        assert!(!opened.snapshot().bodies.contains_key("human_02"));
    }

    #[test]
    fn torn_log_tail_is_ignored() {
        let dir = scratch("torn");
        let mut live = Durable::create(config(), &dir, 10).unwrap();
        alive(&mut live, "human_01");
        let committed = live.snapshot();
        live.store().tear_log_tail().unwrap();
        let opened = Durable::open(config(), &dir, 10).unwrap();
        assert_eq!(opened.snapshot(), committed);
    }

    #[test]
    fn corrupt_snapshot_falls_back_and_replays_the_log() {
        let dir = scratch("fallback");
        let mut live = Durable::create(config(), &dir, 1).unwrap();
        alive(&mut live, "human_01");
        live.tick().unwrap();
        let expected = live.snapshot();
        live.store().damage_current();
        let opened = Durable::open(config(), &dir, 1).unwrap();
        assert_eq!(opened.snapshot(), expected);
        assert_eq!(opened.snapshot().bodies["human_01"].1, LifePhase::Alive);
    }

    #[test]
    fn invalid_staged_snapshot_does_not_replace_the_valid_file() {
        let dir = scratch("stage");
        let live = Durable::create(config(), &dir, 10).unwrap();
        let before = fs::read(dir.join("snapshot.bin")).unwrap();
        live.store().stage_tmp(b"{not-a-snapshot").unwrap();
        assert_eq!(
            live.store().commit_staged_snapshot(),
            Err(StoreError::Corrupt)
        );
        assert_eq!(fs::read(dir.join("snapshot.bin")).unwrap(), before);
        let opened = Durable::open(config(), &dir, 10).unwrap();
        assert_eq!(opened.snapshot(), live.snapshot());
    }

    #[test]
    fn duplicate_event_is_applied_once() {
        let dir = scratch("dup");
        let mut live = Durable::create(config(), &dir, 10).unwrap();
        alive(&mut live, "human_01");
        live.tick().unwrap();
        let expected = live.snapshot();
        let before = fs::metadata(dir.join("log.bin")).unwrap().len();
        live.store().repeat_last_record().unwrap();
        assert!(fs::metadata(dir.join("log.bin")).unwrap().len() > before);
        let opened = Durable::open(config(), &dir, 10).unwrap();
        assert_eq!(opened.snapshot(), expected);
    }

    #[test]
    fn unsupported_snapshot_version_falls_back_to_the_previous_file() {
        let dir = scratch("version");
        let mut live = Durable::create(config(), &dir, 1).unwrap();
        alive(&mut live, "human_01");
        live.tick().unwrap();
        let expected = live.snapshot();
        live.store().plant_unsupported_current().unwrap();
        let opened = Durable::open(config(), &dir, 1).unwrap();
        assert_eq!(opened.snapshot(), expected);
    }

    #[test]
    fn snapshot_file_has_no_prediction_or_interpolation() {
        let dir = scratch("plain");
        let live = Durable::create(config(), &dir, 10).unwrap();
        let raw = fs::read(dir.join("snapshot.bin")).unwrap();
        let text = String::from_utf8_lossy(&raw);
        assert!(text.contains("rng_state"));
        assert!(!text.contains("predict"));
        assert!(!text.contains("interpolat"));
        assert_eq!(live.snapshot().tick, 0);
    }
}
