#![cfg_attr(windows, windows_subsystem = "windows")]

use std::env;
use std::fs::{self, File};
use std::net::{SocketAddr, TcpStream};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::thread;
use std::time::Duration;

const ADDRESS: &str = "127.0.0.1:17660";
const WORLD_ID: &str = "map_20260731_121503";
const MAP_FILE: &str = "assets/maps/map_20260731_121503.png";
const SERVER_RUNTIME_SECONDS: &str = "86400";
const SESSION_DIR: &str = "server-session";
// `--flat-world` runs the 10 km baked flat world (docs/37) beside the normal
// server: its own port and session, so the default launch is untouched.
const FLAT_ADDRESS: &str = "127.0.0.1:17661";
const FLAT_WORLD_ID: &str = "world_flat10k";
const FLAT_WORLD_DIR: &str = "client/worlds/flat10k";
const FLAT_SESSION_DIR: &str = "server-session-flat";

struct Mode {
    address: &'static str,
    world_id: &'static str,
    session_dir: &'static str,
    flat: bool,
}

fn main() {
    let check_only = env::args().skip(1).any(|arg| arg == "--check");
    let mode = if env::args().skip(1).any(|arg| arg == "--flat-world") {
        Mode {
            address: FLAT_ADDRESS,
            world_id: FLAT_WORLD_ID,
            session_dir: FLAT_SESSION_DIR,
            flat: true,
        }
    } else {
        Mode {
            address: ADDRESS,
            world_id: WORLD_ID,
            session_dir: SESSION_DIR,
            flat: false,
        }
    };
    if let Err(error) = launch_server(check_only, &mode) {
        show_error(&format!("Could not start the local server.\n\n{error}"));
        std::process::exit(1);
    }
}

// This executable owns a disposable local session. Starting it always discards
// the previous slice and replay, then creates the world from the configured map.
fn launch_server(check_only: bool, mode: &Mode) -> Result<(), String> {
    let root = install_root()?;
    // The Windows project is self-contained under `win`.  Do not resolve
    // assets from the retired browser-demo repository root.
    let project_root = &root;
    let server = root.join("server/target/release/dev-server.exe");
    let map = if mode.flat {
        project_root.join(FLAT_WORLD_DIR).join("manifest.json")
    } else {
        project_root.join(MAP_FILE)
    };
    let colors = project_root.join("assets/config/colors.json");
    for path in [&server, &map, &colors] {
        if !path.is_file() {
            return Err(format!("Required runtime file not found: {}", path.display()));
        }
    }
    if check_only || port_is_open(mode.address) {
        return Ok(());
    }
    let session = root.join("run").join(mode.session_dir);
    reset_session(&session)?;
    start_server(&session, project_root, &server, &map, &colors, mode)?;
    wait_for_server(mode.address, if mode.flat { 200 } else { 50 }).map_err(|error| {
        format!(
            "{error}\nSee {}",
            session.join("server.stderr.log").display()
        )
    })
}

fn reset_session(session: &Path) -> Result<(), String> {
    if session.exists() {
        fs::remove_dir_all(session)
            .map_err(|error| format!("Could not clear the previous runtime session: {error}"))?;
    }
    fs::create_dir_all(session)
        .map_err(|error| format!("Could not create a new runtime session: {error}"))
}

fn start_server(
    session: &Path,
    project_root: &Path,
    server: &Path,
    map: &Path,
    colors: &Path,
    mode: &Mode,
) -> Result<(), String> {
    let stdout = File::create(session.join("server.stdout.log"))
        .map_err(|error| format!("Could not create the server log: {error}"))?;
    let stderr = File::create(session.join("server.stderr.log"))
        .map_err(|error| format!("Could not create the server log: {error}"))?;
    let mut command = Command::new(server);
    command
        .current_dir(project_root)
        .args(["--bind", mode.address, "--world", mode.world_id, "--slice-dir"])
        .arg(session)
        .args(["--seconds", SERVER_RUNTIME_SECONDS])
        // Four entries produce three simple level-3 bots for one local player;
        // the existing roster policy reduces their count as human players join.
        .args(["--roster", "3,3,3,3"]);
    if mode.flat {
        // Relative to the project root so replay logs stay portable.
        command.args(["--baked-world", FLAT_WORLD_DIR]);
    } else {
        command.args(["--map"]).arg(map);
    }
    command
        .args(["--colors"])
        .arg(colors)
        .stdout(Stdio::from(stdout))
        .stderr(Stdio::from(stderr));
    command
        .spawn()
        .map_err(|error| format!("Could not start the local server: {error}"))?;
    Ok(())
}

fn install_root() -> Result<PathBuf, String> {
    let exe =
        env::current_exe().map_err(|error| format!("Could not locate the launcher: {error}"))?;
    exe.parent()
        .map(|path| path.to_path_buf())
        .ok_or("The launcher does not have a parent directory.".into())
}

fn port_is_open(address: &str) -> bool {
    let Ok(address) = address.parse::<SocketAddr>() else {
        return false;
    };
    TcpStream::connect_timeout(&address, Duration::from_millis(100)).is_ok()
}

fn wait_for_server(address: &str, tries: u32) -> Result<(), String> {
    // A baked world loads a 10 km tile grid first, so its mode waits longer.
    for _ in 0..tries {
        if port_is_open(address) {
            return Ok(());
        }
        thread::sleep(Duration::from_millis(100));
    }
    Err(format!(
        "The local server did not start listening within {} seconds.",
        tries / 10
    ))
}

#[cfg(windows)]
fn show_error(message: &str) {
    use std::ffi::OsStr;
    use std::os::windows::ffi::OsStrExt;
    #[link(name = "user32")]
    unsafe extern "system" {
        fn MessageBoxW(window: isize, text: *const u16, caption: *const u16, kind: u32) -> i32;
    }
    let text: Vec<u16> = OsStr::new(message).encode_wide().chain(Some(0)).collect();
    let caption: Vec<u16> = OsStr::new("PixelGame Server")
        .encode_wide()
        .chain(Some(0))
        .collect();
    unsafe { MessageBoxW(0, text.as_ptr(), caption.as_ptr(), 0x10) };
}

#[cfg(not(windows))]
fn show_error(message: &str) {
    eprintln!("{message}");
}
