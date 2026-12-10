use std::env;
use std::fs;
use std::net::TcpListener;
use std::path::PathBuf;
use std::process::exit;

use win_world::{
    decode_grid, load_tile_file, parse_bind, replay_prefix, replay_through_tick, serve_one,
    serve_slice, terrain_codes, AuthoritativePose, BakedWorld, SliceOp,
};

fn main() {
    let mut bind = "127.0.0.1:17660".to_string();
    let mut world_id = "map_test".to_string();
    let mut x = 12.5f32;
    let mut y = 8.5f32;
    let mut slice_dir: Option<PathBuf> = None;
    let mut seconds = 12u64;
    let mut replay: Option<PathBuf> = None;
    let mut at_tick: Option<u64> = None;
    let mut ops: Option<u64> = None;
    let mut player = String::new();
    let mut grant: Option<String> = None;
    let mut roster: Vec<u8> = Vec::new();
    let mut map_path: Option<PathBuf> = None;
    let mut baked_world: Option<PathBuf> = None;
    let mut colors = PathBuf::from("assets/config/colors.json");
    let mut args = env::args().skip(1);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--bind" => bind = args.next().unwrap_or_default(),
            "--world" => world_id = args.next().unwrap_or_default(),
            "--x" => {
                x = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .unwrap_or(x)
            }
            "--y" => {
                y = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .unwrap_or(y)
            }
            "--slice-dir" => slice_dir = args.next().map(PathBuf::from),
            "--seconds" => {
                seconds = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .unwrap_or(seconds)
            }
            "--replay" => replay = args.next().map(PathBuf::from),
            "--tick" => at_tick = args.next().and_then(|value| value.parse().ok()),
            "--ops" => ops = args.next().and_then(|value| value.parse().ok()),
            "--player" => player = args.next().unwrap_or_default(),
            "--grant" => grant = args.next(),
            "--map" => map_path = args.next().map(PathBuf::from),
            "--baked-world" => baked_world = args.next().map(PathBuf::from),
            "--colors" => colors = args.next().map(PathBuf::from).unwrap_or(colors),
            "--roster" => {
                roster = args
                    .next()
                    .unwrap_or_default()
                    .split(',')
                    .filter_map(|level| level.trim().parse::<u8>().ok())
                    .filter(|level| (1..=10).contains(level))
                    .collect();
            }
            _ => {
                eprintln!("usage: dev-server --bind 127.0.0.1:17660 --world map_test [--slice-dir DIR --seconds 12]");
                exit(2);
            }
        }
    }
    if let Some(dir) = replay {
        let slice = match ops {
            Some(count) => replay_prefix(&dir, &world_id, count),
            None => replay_through_tick(&dir, &world_id, at_tick.unwrap_or(u64::MAX)),
        };
        let slice = match slice {
            Ok(slice) => slice,
            Err(error) => {
                eprintln!("replay failed: {error}");
                exit(1);
            }
        };
        let state = slice.gameplay();
        if player.is_empty() {
            for (id, body) in &state.players {
                println!(
                    "REPLAY playerId={id} tick={} x={} y={} hp={} gold={} satiety={} inside={} phase={:?}",
                    state.tick, body.x, body.y, body.hp, body.gold, body.pack.satiety, body.inside, body.phase
                );
            }
        } else {
            let Some(body) = state.players.get(&player) else {
                eprintln!("replay has no {player}");
                exit(1);
            };
            println!(
                "REPLAY playerId={player} tick={} x={} y={} hp={} gold={} satiety={} inside={} phase={:?}",
                state.tick, body.x, body.y, body.hp, body.gold, body.pack.satiety, body.inside, body.phase
            );
        }
        return;
    }
    let addr = match parse_bind(&bind) {
        Ok(addr) => addr,
        Err(_) => {
            eprintln!("dev-server only binds 127.0.0.1");
            exit(2);
        }
    };
    let listener = match TcpListener::bind(addr) {
        Ok(listener) => listener,
        Err(error) => {
            eprintln!("bind failed: {error}");
            exit(2);
        }
    };
    if let Some(dir) = slice_dir {
        let map = if let Some(dir) = baked_world {
            match BakedWorld::load(&dir) {
                Ok(world) => {
                    eprintln!(
                        "WORLD dir={} id={} size={}x{} hash={}",
                        dir.display(),
                        world.id,
                        world.width,
                        world.height,
                        world.world_hash
                    );
                    Some(SliceOp::LoadWorld {
                        id: world.id,
                        dir: dir.to_string_lossy().replace('\\', "/"),
                        hash: world.world_hash,
                    })
                }
                Err(code) => {
                    eprintln!("world failed: {code}");
                    exit(1);
                }
            }
        } else {
            match map_path {
            Some(path) => match load_map_op(&path, &colors, &world_id) {
                Ok(op) => Some(op),
                Err(code) => {
                    eprintln!("map failed: {code}");
                    exit(1);
                }
            },
            None => None,
            }
        };
        eprintln!(
            "dev-server listening {addr} world {world_id} slice {}",
            dir.display()
        );
        // roomTtlSec in assets/config/server.json is 300. Idle with no connection stops the room.
        let result = serve_slice(listener, &dir, &world_id, seconds, grant, roster, map, 300);
        match result {
            Ok(slice) => {
                let state = slice.gameplay();
                let humans = state.players.values().filter(|body| !body.is_bot).count();
                let bots = state.players.values().filter(|body| body.is_bot).count();
                let live_cells = state.cells.iter().filter(|cell| cell.hp > 0).count();
                eprintln!(
                    "HEALTH tick={} humans={humans} bots={bots} drops={} bullets={} live_cells={live_cells} pending={}",
                    state.tick,
                    state.drops.len(),
                    state.bullets.len(),
                    state.economy.pending.len()
                );
                eprintln!(
                    "SLICE_SAVED tick={} players={}",
                    state.tick,
                    state.players.len()
                );
                if state.players.len() <= 8 {
                    for (id, body) in &state.players {
                        eprintln!(
                            "SLICE_BODY playerId={id} x={} y={} hp={} gold={} phase={:?}",
                            body.x, body.y, body.hp, body.gold, body.phase
                        );
                    }
                }
            }
            Err(error) => {
                eprintln!("dev-server io: {error}");
                let _ = fs::remove_dir_all(&dir);
                exit(1);
            }
        }
        // Development sessions are intentionally disposable: player state,
        // map destruction, and replay files do not survive server shutdown.
        let _ = fs::remove_dir_all(&dir);
        return;
    }
    eprintln!("dev-server listening {addr} world {world_id} x {x} y {y}");
    match serve_one(listener, AuthoritativePose { world_id, x, y }) {
        Ok(reply) => {
            eprintln!(
                "DEV_POSE ok={} code={} playerId={} tick={} x={} y={}",
                reply.ok, reply.code, reply.player_id, reply.tick, reply.x, reply.y
            );
        }
        Err(error) => {
            eprintln!("dev-server io: {error}");
            exit(1);
        }
    }
}

fn load_map_op(
    path: &std::path::Path,
    colors: &std::path::Path,
    world_id: &str,
) -> Result<SliceOp, String> {
    let tiles = load_tile_file(colors).map_err(|code| code.to_string())?;
    let bytes = fs::read(path).map_err(|error| error.to_string())?;
    let grid = decode_grid(&bytes, &tiles).map_err(|code| code.to_string())?;
    let stem = path
        .file_stem()
        .and_then(|name| name.to_str())
        .unwrap_or(world_id)
        .to_string();
    eprintln!(
        "MAP file={} id={stem} size={}x{}",
        path.display(),
        grid.width,
        grid.height
    );
    Ok(SliceOp::LoadMap {
        id: stem,
        width: grid.width as i32,
        height: grid.height as i32,
        terrain: terrain_codes(&grid),
    })
}
