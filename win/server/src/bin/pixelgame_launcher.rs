#![cfg_attr(windows, windows_subsystem = "windows")]

use std::env;
use std::net::{SocketAddr, TcpStream};
use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;

const ADDRESS: &str = "127.0.0.1:17660";
const WORLD_ID: &str = "map_20260731_121503";

fn main() {
    let check_only = env::args().skip(1).any(|arg| arg == "--check");
    if let Err(error) = launch_client(check_only) {
        show_error(&format!("Could not start the game client.\n\n{error}"));
        std::process::exit(1);
    }
}

// This executable deliberately starts only the Godot client. Persistent world
// ownership belongs to PixelGameServer.exe, so starting the UI never changes
// the selected server save folder.
fn launch_client(check_only: bool) -> Result<(), String> {
    let root = install_root()?;
    let client = root.join("client/build/pixelgame-client-current-player.exe");
    if !client.is_file() {
        return Err(
            "Missing client file: client/build/pixelgame-client-current-player.exe.".into(),
        );
    }
    if check_only {
        return Ok(());
    }
    if !port_is_open() {
        return Err(
            "The local server is not running. Start PixelGameServer.exe before this launcher."
                .into(),
        );
    }
    Command::new(&client)
        .current_dir(&root)
        .env("PIXELGAME_DEV_ADDR", "127.0.0.1")
        .env("PIXELGAME_DEV_PORT", "17660")
        .env("PIXELGAME_DEV_KEY", "slice-alpha")
        .env("PIXELGAME_WORLD", WORLD_ID)
        .spawn()
        .map_err(|error| format!("Could not open the game client: {error}"))?;
    Ok(())
}

fn install_root() -> Result<PathBuf, String> {
    let exe =
        env::current_exe().map_err(|error| format!("Could not locate the launcher: {error}"))?;
    exe.parent()
        .map(|path| path.to_path_buf())
        .ok_or("The launcher does not have a parent directory.".into())
}

fn port_is_open() -> bool {
    let Ok(address) = ADDRESS.parse::<SocketAddr>() else {
        return false;
    };
    TcpStream::connect_timeout(&address, Duration::from_millis(100)).is_ok()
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
    let caption: Vec<u16> = OsStr::new("PixDog")
        .encode_wide()
        .chain(Some(0))
        .collect();
    unsafe { MessageBoxW(0, text.as_ptr(), caption.as_ptr(), 0x10) };
}

#[cfg(not(windows))]
fn show_error(message: &str) {
    eprintln!("{message}");
}
