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

fn main() {
    let check_only = env::args().skip(1).any(|arg| arg == "--check");
    if let Err(error) = launch_server(check_only) {
        show_error(&format!("无法启动本地服务。\n\n{error}"));
        std::process::exit(1);
    }
}

// This executable owns a disposable local session. Starting it always discards
// the previous slice and replay, then creates the world from the configured map.
fn launch_server(check_only: bool) -> Result<(), String> {
    let root = install_root()?;
    // The Windows project is self-contained under `win`.  Do not resolve
    // assets from the retired browser-demo repository root.
    let project_root = &root;
    let server = root.join("server/target/release/dev-server.exe");
    let map = project_root.join(MAP_FILE);
    let colors = project_root.join("assets/config/colors.json");
    for path in [&server, &map, &colors] {
        if !path.is_file() {
            return Err(format!("缺少运行文件：{}", path.display()));
        }
    }
    if check_only || port_is_open() {
        return Ok(());
    }
    let session = root.join("run").join(SESSION_DIR);
    reset_session(&session)?;
    start_server(&session, project_root, &server, &map, &colors)?;
    wait_for_server().map_err(|error| {
        format!(
            "{error}\n请查看 {}",
            session.join("server.stderr.log").display()
        )
    })
}

fn reset_session(session: &Path) -> Result<(), String> {
    if session.exists() {
        fs::remove_dir_all(session).map_err(|error| format!("无法清空旧运行会话：{error}"))?;
    }
    fs::create_dir_all(session).map_err(|error| format!("无法创建新运行会话：{error}"))
}

fn start_server(
    session: &Path,
    project_root: &Path,
    server: &Path,
    map: &Path,
    colors: &Path,
) -> Result<(), String> {
    let stdout = File::create(session.join("server.stdout.log"))
        .map_err(|error| format!("无法创建服务日志：{error}"))?;
    let stderr = File::create(session.join("server.stderr.log"))
        .map_err(|error| format!("无法创建服务日志：{error}"))?;
    let mut command = Command::new(server);
    command
        .current_dir(project_root)
        .args(["--bind", ADDRESS, "--world", WORLD_ID, "--slice-dir"])
        .arg(session)
        .args(["--seconds", SERVER_RUNTIME_SECONDS])
        // Four entries produce three simple level-3 bots for one local player;
        // the existing roster policy reduces their count as human players join.
        .args(["--roster", "3,3,3,3"])
        .args(["--map"])
        .arg(map)
        .args(["--colors"])
        .arg(colors)
        .stdout(Stdio::from(stdout))
        .stderr(Stdio::from(stderr));
    command
        .spawn()
        .map_err(|error| format!("无法启动本地服务：{error}"))?;
    Ok(())
}

fn install_root() -> Result<PathBuf, String> {
    let exe = env::current_exe().map_err(|error| format!("无法定位启动器：{error}"))?;
    exe.parent()
        .map(|path| path.to_path_buf())
        .ok_or("启动器没有父目录".into())
}

fn port_is_open() -> bool {
    let Ok(address) = ADDRESS.parse::<SocketAddr>() else {
        return false;
    };
    TcpStream::connect_timeout(&address, Duration::from_millis(100)).is_ok()
}

fn wait_for_server() -> Result<(), String> {
    for _ in 0..50 {
        if port_is_open() {
            return Ok(());
        }
        thread::sleep(Duration::from_millis(100));
    }
    Err("本地服务未能在 5 秒内开始监听".into())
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
