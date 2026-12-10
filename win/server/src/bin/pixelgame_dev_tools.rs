#![cfg_attr(windows, windows_subsystem = "windows")]

#[cfg(not(windows))]
fn main() {}

#[cfg(windows)]
mod app {
    use std::ffi::OsStr;
    use std::fs;
    use std::io::{Read, Write};
    use std::net::{Shutdown, SocketAddr, TcpStream};
    use std::os::windows::ffi::OsStrExt;
    use std::path::PathBuf;
    use std::process::Command;
    use std::sync::atomic::{AtomicIsize, Ordering};
    use std::thread;
    use std::time::Duration;

    type Hwnd = isize;
    type Hinstance = isize;
    type Hmenu = isize;
    type Lparam = isize;
    type Wparam = usize;
    type Lresult = isize;

    const WM_DESTROY: u32 = 0x0002;
    const WM_COMMAND: u32 = 0x0111;
    const WS_OVERLAPPEDWINDOW: u32 = 0x00cf_0000;
    const WS_VISIBLE: u32 = 0x1000_0000;
    const WS_CHILD: u32 = 0x4000_0000;
    const WS_TABSTOP: u32 = 0x0001_0000;
    const BS_PUSHBUTTON: u32 = 0;
    const SW_SHOW: i32 = 5;
    const MB_ICONERROR: u32 = 0x10;
    const MB_ICONINFORMATION: u32 = 0x40;
    const ID_RESTART: usize = 1001;
    const ID_CLEAR: usize = 1002;
    const ID_START_ACTIVITY: usize = 1003;
    const ID_ADVANCE_PHASE: usize = 1004;
    const ID_APPLY_CAMERA: usize = 1005;
    const ID_OPEN_SERVER: usize = 1006;
    const ID_OPEN_CLIENT: usize = 1007;
    const ID_OPEN_MOON_CLIENT: usize = 1008;
    const ID_OPEN_FLAT_SERVER: usize = 1009;
    const ID_OPEN_FLAT_CLIENT: usize = 1010;
    /// The flat 10 km world (docs/37) runs its own server beside the normal one.
    const FLAT_ADDRESS: &str = "127.0.0.1:17661";
    const ES_AUTOHSCROLL: u32 = 0x0080;
    const WS_BORDER: u32 = 0x0080_0000;
    static CAMERA_EDITS: [AtomicIsize; 4] = [
        AtomicIsize::new(0),
        AtomicIsize::new(0),
        AtomicIsize::new(0),
        AtomicIsize::new(0),
    ];

    #[repr(C)]
    struct WndClassW {
        style: u32,
        wnd_proc: Option<unsafe extern "system" fn(Hwnd, u32, Wparam, Lparam) -> Lresult>,
        cls_extra: i32,
        wnd_extra: i32,
        instance: Hinstance,
        icon: isize,
        cursor: isize,
        background: isize,
        menu_name: *const u16,
        class_name: *const u16,
    }

    #[repr(C)]
    struct Msg {
        hwnd: Hwnd,
        message: u32,
        w_param: Wparam,
        l_param: Lparam,
        time: u32,
        point_x: i32,
        point_y: i32,
        private: u32,
    }

    #[link(name = "user32")]
    unsafe extern "system" {
        fn RegisterClassW(class: *const WndClassW) -> u16;
        fn CreateWindowExW(
            ex_style: u32,
            class: *const u16,
            title: *const u16,
            style: u32,
            x: i32,
            y: i32,
            width: i32,
            height: i32,
            parent: Hwnd,
            menu: Hmenu,
            instance: Hinstance,
            param: *const core::ffi::c_void,
        ) -> Hwnd;
        fn DefWindowProcW(hwnd: Hwnd, message: u32, w_param: Wparam, l_param: Lparam) -> Lresult;
        fn ShowWindow(hwnd: Hwnd, command: i32) -> i32;
        fn UpdateWindow(hwnd: Hwnd) -> i32;
        fn GetMessageW(message: *mut Msg, hwnd: Hwnd, min: u32, max: u32) -> i32;
        fn TranslateMessage(message: *const Msg) -> i32;
        fn DispatchMessageW(message: *const Msg) -> Lresult;
        fn PostQuitMessage(code: i32);
        fn MessageBoxW(hwnd: Hwnd, text: *const u16, caption: *const u16, kind: u32) -> i32;
        fn GetWindowTextW(hwnd: Hwnd, text: *mut u16, max: i32) -> i32;
    }

    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetModuleHandleW(name: *const u16) -> Hinstance;
    }

    fn wide(text: &str) -> Vec<u16> {
        OsStr::new(text).encode_wide().chain(Some(0)).collect()
    }

    fn install_root() -> Result<PathBuf, String> {
        std::env::current_exe()
            .map_err(|error| format!("Could not locate the tool: {error}"))?
            .parent()
            .map(|path| path.to_path_buf())
            .ok_or_else(|| "The tool does not have an installation directory.".to_string())
    }

    fn stop_server() {
        let _ = Command::new("taskkill")
            .args(["/IM", "dev-server.exe", "/F"])
            .output();
        thread::sleep(Duration::from_millis(350));
    }

    fn clear_session(root: &PathBuf) -> Result<(), String> {
        let session = root.join("run").join("server-session");
        if session.exists() {
            fs::remove_dir_all(&session)
                .map_err(|error| format!("Could not clear the session data: {error}"))?;
        }
        Ok(())
    }

    fn server_is_running() -> bool {
        let Ok(address) = "127.0.0.1:17660".parse::<SocketAddr>() else {
            return false;
        };
        TcpStream::connect_timeout(&address, Duration::from_millis(100)).is_ok()
    }

    fn restart_server() -> Result<(), String> {
        let root = install_root()?;
        stop_server();
        open_server(&root)
    }

    fn open_server(root: &PathBuf) -> Result<(), String> {
        if server_is_running() {
            return Ok(());
        }
        // This is the sole user-facing route for a development session. The
        // server wrapper fixes the world ID, map source, address and session.
        Command::new(root.join("PixelGameServer.exe"))
            .current_dir(&root)
            .spawn()
            .map_err(|error| format!("Could not start the local server: {error}"))?;
        for _ in 0..50 {
            if server_is_running() {
                return Ok(());
            }
            thread::sleep(Duration::from_millis(100));
        }
        Err("The local server did not start listening within 5 seconds.".to_string())
    }

    fn open_client() -> Result<(), String> {
        let root = install_root()?;
        if !server_is_running() {
            return Err("Click \"Open Server\" first.".to_string());
        }
        // Prefer an exported client. Without one (for example when Godot's
        // export templates are not installed), run the client straight from
        // its source project with the bundled Godot, which always matches the
        // current code and assets.
        let client = root.join("client/build/pixelgame-client-current-player.exe");
        let mut command = if client.is_file() {
            Command::new(client)
        } else {
            let godot = root.join("tools/godot/editor/Godot_v4.7.2-stable_win64.exe");
            let project = root.join("client");
            if !godot.is_file() || !project.join("project.godot").is_file() {
                return Err(format!(
                    "Client not found: {} (and no Godot source project to run instead)",
                    client.display()
                ));
            }
            let mut source = Command::new(godot);
            source.arg("--path").arg(project);
            source
        };
        command
            .current_dir(&root)
            .env("PIXELGAME_CANONICAL_DEV_LAUNCH", "1")
            .env("PIXELGAME_DEV_ADDR", "127.0.0.1")
            .env("PIXELGAME_DEV_PORT", "17660")
            .env("PIXELGAME_DEV_KEY", "slice-alpha")
            .env("PIXELGAME_WORLD", "map_20260731_121503")
            .spawn()
            .map_err(|error| format!("Could not start the client: {error}"))?;
        Ok(())
    }

    /// Opens the spherical moon map client (design doc 36, P1 dev scene). It is a
    /// client-only spike: it needs no server and does not touch the local server,
    /// the dev link settings or the normal client. Always runs from source with the
    /// bundled Godot, because the exported client does not include the moon scene
    /// or its baked data.
    fn open_moon_client() -> Result<(), String> {
        let root = install_root()?;
        let godot = root.join("tools/godot/editor/Godot_v4.7.2-stable_win64.exe");
        let project = root.join("client");
        let baked = project.join("moon/baked/manifest.json");
        if !godot.is_file() || !project.join("moon/moon_dev.tscn").is_file() {
            return Err(format!(
                "Spherical map client not found: needs {} and client/moon/moon_dev.tscn.",
                godot.display()
            ));
        }
        if !baked.is_file() {
            return Err("The moon has not been baked yet. Run win/tools/moon_bake/bake.py first.".to_string());
        }
        Command::new(godot)
            .arg("--path")
            .arg(project)
            .arg("res://moon/moon_dev.tscn")
            .current_dir(&root)
            .spawn()
            .map_err(|error| format!("Could not start the spherical map client: {error}"))?;
        Ok(())
    }

    fn flat_server_is_running() -> bool {
        let Ok(address) = FLAT_ADDRESS.parse::<SocketAddr>() else {
            return false;
        };
        TcpStream::connect_timeout(&address, Duration::from_millis(100)).is_ok()
    }

    /// Starts the flat-world server (`PixelGameServer.exe --flat-world`: port
    /// 17661, world world_flat10k, session run/server-session-flat). It is
    /// independent of "Open Server" and leaves the normal server alone.
    fn open_flat_server() -> Result<(), String> {
        let root = install_root()?;
        if flat_server_is_running() {
            return Ok(());
        }
        if !root.join("client/worlds/flat10k/manifest.json").is_file() {
            return Err("The flat world has not been baked yet. Run win/tools/flat_world_bake/bake.py first.".to_string());
        }
        Command::new(root.join("PixelGameServer.exe"))
            .arg("--flat-world")
            .current_dir(&root)
            .spawn()
            .map_err(|error| format!("Could not start the flat world server: {error}"))?;
        for _ in 0..200 {
            if flat_server_is_running() {
                return Ok(());
            }
            thread::sleep(Duration::from_millis(100));
        }
        Err("The flat world server did not start listening within 20 seconds. See run/server-session-flat/server.stderr.log".to_string())
    }

    /// Opens the normal game client against the flat-world server. Always
    /// runs from source with the bundled Godot: the baked world files live in
    /// client/worlds and are not part of an exported client.
    fn open_flat_client() -> Result<(), String> {
        let root = install_root()?;
        if !flat_server_is_running() {
            return Err("Click \"Open Flat World Server\" first.".to_string());
        }
        let godot = root.join("tools/godot/editor/Godot_v4.7.2-stable_win64.exe");
        let project = root.join("client");
        if !godot.is_file() || !project.join("project.godot").is_file() {
            return Err(format!("Godot or the client project was not found: {}", godot.display()));
        }
        Command::new(godot)
            .arg("--path")
            .arg(project)
            .current_dir(&root)
            .env("PIXELGAME_CANONICAL_DEV_LAUNCH", "1")
            .env("PIXELGAME_DEV_ADDR", "127.0.0.1")
            .env("PIXELGAME_DEV_PORT", "17661")
            .env("PIXELGAME_DEV_KEY", "slice-alpha")
            .env("PIXELGAME_WORLD", "world_flat10k")
            .spawn()
            .map_err(|error| format!("Could not start the flat world client: {error}"))?;
        Ok(())
    }

    fn send_command(body: &str) -> Result<String, String> {
        if !server_is_running() {
            return Err("Start the local server first.".to_string());
        }
        let mut stream = TcpStream::connect("127.0.0.1:17660")
            .map_err(|error| format!("Could not connect to the local server: {error}"))?;
        stream
            .set_write_timeout(Some(Duration::from_secs(2)))
            .map_err(|error| format!("Could not configure the connection: {error}"))?;
        stream
            .set_read_timeout(Some(Duration::from_secs(3)))
            .map_err(|error| format!("Could not configure the receive timeout: {error}"))?;
        stream
            .write_all(b"{\"kind\":\"development-hello\",\"credential\":\"pixelgame-devtools\",\"worldId\":\"map_20260731_121503\"}\n")
            .and_then(|_| stream.flush())
            .map_err(|error| format!("Could not send the dev tools handshake: {error}"))?;
        let session = read_server_line(&mut stream)?;
        if !session.contains("development-session") {
            return Err(format!("The server rejected the dev tools connection: {session}"));
        }
        let _map = read_server_line(&mut stream)?;
        stream
            .write_all(body.as_bytes())
            .and_then(|_| stream.flush())
            .map_err(|error| format!("Could not send the command: {error}"))?;
        let receipt = read_receipt(&mut stream)?;
        let _ = stream.shutdown(Shutdown::Both);
        if receipt.contains("\"type\":\"error\"") {
            return Err(command_error(&receipt));
        }
        Ok(receipt)
    }

    fn command_error(reply: &str) -> String {
        if reply.contains("activity_not_running") {
            "Use \"Start Unknown Assault\" first, then wait for the activity to begin before advancing the phase.".to_string()
        } else if reply.contains("activity_phase_pending") {
            "A phase change is already counting down.".to_string()
        } else if reply.contains("activity_phase_finished") {
            "This activity has no additional phases.".to_string()
        } else if reply.contains("activity_already_pending") {
            "The Unknown Assault is already counting down or has started.".to_string()
        } else if reply.contains("bad_camera") {
            "Invalid camera values. Height must be 0.2 to 40, pitch -85 to 85, and offsets -30 to 30.".to_string()
        } else {
            format!("The server rejected the command: {reply}")
        }
    }

    fn start_activity() -> Result<(), String> {
        send_command("{\"protocolVersion\":1,\"worldId\":\"map_20260731_121503\",\"tick\":0,\"eventSeq\":1,\"type\":\"startActivity\"}\n")?;
        Ok(())
    }

    fn advance_phase() -> Result<String, String> {
        let reply = send_command("{\"protocolVersion\":1,\"worldId\":\"map_20260731_121503\",\"tick\":0,\"eventSeq\":1,\"type\":\"advanceActivityPhase\"}\n")?;
        let label = reply
            .split("\"phase\":\"")
            .nth(1)
            .and_then(|rest| rest.split('"').next())
            .map(|phase| match phase {
                "phase.buildUp" => "Build Phase",
                "phase.assault" => "Assault Phase",
                "phase.resolution" => "Resolution Phase",
                "phase.freeForAll" => "Free-for-All",
                _ => "next phase",
            })
            .unwrap_or("next phase");
        Ok(format!("Entering {label} in 10 seconds."))
    }

    fn read_number(index: usize) -> Result<f32, String> {
        let hwnd = CAMERA_EDITS[index].load(Ordering::Relaxed);
        if hwnd == 0 {
            return Err("The camera input is not ready yet.".to_string());
        }
        let mut buf = [0u16; 64];
        let count = unsafe { GetWindowTextW(hwnd, buf.as_mut_ptr(), buf.len() as i32) };
        if count <= 0 {
            return Err("Enter all four camera values.".to_string());
        }
        let text = String::from_utf16_lossy(&buf[..count as usize])
            .trim()
            .replace(',', ".");
        text.parse::<f32>()
            .map_err(|_| format!("Invalid number: {text}"))
    }

    fn apply_camera() -> Result<(), String> {
        let height = read_number(0)?;
        let pitch = read_number(1)?;
        let horizontal = read_number(2)?;
        let depth = read_number(3)?;
        let body = format!(
            "{{\"protocolVersion\":1,\"worldId\":\"map_20260731_121503\",\"tick\":0,\"eventSeq\":1,\"type\":\"devCamera\",\"height\":{height:.4},\"pitch\":{pitch:.4},\"horizontal\":{horizontal:.4},\"depth\":{depth:.4}}}\n"
        );
        send_command(&body)?;
        Ok(())
    }

    fn read_server_line(stream: &mut TcpStream) -> Result<String, String> {
        let mut line = Vec::new();
        let mut byte = [0u8; 1];
        while line.len() < 1_000_000 {
            match stream.read(&mut byte) {
                Ok(0) => break,
                Ok(_) if byte[0] == b'\n' => break,
                Ok(_) => line.push(byte[0]),
                Err(error) => {
                    return Err(format!("Could not read the server confirmation: {error}"))
                }
            }
        }
        if line.is_empty() {
            return Err("The server did not confirm the activity start.".to_string());
        }
        Ok(String::from_utf8_lossy(&line).trim().to_string())
    }

    fn read_receipt(stream: &mut TcpStream) -> Result<String, String> {
        for _ in 0..8 {
            let line = read_server_line(stream)?;
            if line.contains("activityStartAccepted")
                || line.contains("activityPhaseAccepted")
                || line.contains("cameraAccepted")
                || line.contains("\"type\":\"error\"")
                || line.contains("\"type\": \"error\"")
            {
                return Ok(line);
            }
        }
        Err("The server did not return a confirmation.".to_string())
    }

    fn show_result(hwnd: Hwnd, title: &str, body: String, error: bool) {
        let text = wide(&body);
        let caption = wide(title);
        unsafe {
            MessageBoxW(
                hwnd,
                text.as_ptr(),
                caption.as_ptr(),
                if error {
                    MB_ICONERROR
                } else {
                    MB_ICONINFORMATION
                },
            );
        }
    }

    unsafe extern "system" fn window_proc(
        hwnd: Hwnd,
        message: u32,
        w_param: Wparam,
        l_param: Lparam,
    ) -> Lresult {
        if message == WM_COMMAND {
            match w_param & 0xffff {
                ID_RESTART => match restart_server() {
                    Ok(()) => show_result(
                        hwnd,
                        "PixelGame Dev Tools",
                        "The local server restarted with a fresh map session.".to_string(),
                        false,
                    ),
                    Err(error) => show_result(hwnd, "PixelGame Dev Tools", error, true),
                },
                ID_CLEAR => match install_root().and_then(|root| {
                    stop_server();
                    clear_session(&root)
                }) {
                    Ok(()) => show_result(
                        hwnd,
                        "PixelGame Dev Tools",
                        "The local server has stopped and the current map session data has been cleared. Click \"Restart Local Server\" to create a new map.".to_string(),
                        false,
                    ),
                    Err(error) => show_result(hwnd, "PixelGame Dev Tools", error, true),
                },
                ID_START_ACTIVITY => match start_activity() {
                    Ok(()) => show_result(
                        hwnd,
                        "PixelGame Dev Tools",
                        "A map-wide warning was sent: Unknown Assault begins in 10 seconds."
                            .to_string(),
                        false,
                    ),
                    Err(error) => show_result(hwnd, "PixelGame Dev Tools", error, true),
                },
                ID_ADVANCE_PHASE => match advance_phase() {
                    Ok(message) => show_result(hwnd, "PixelGame Dev Tools", message, false),
                    Err(error) => show_result(hwnd, "PixelGame Dev Tools", error, true),
                },
                ID_APPLY_CAMERA => match apply_camera() {
                    Ok(()) => show_result(
                        hwnd,
                        "PixelGame Dev Tools",
                        "The camera settings were sent to all connected players.".to_string(),
                        false,
                    ),
                    Err(error) => show_result(hwnd, "PixelGame Dev Tools", error, true),
                },
                ID_OPEN_SERVER => {
                    if let Err(error) = install_root().and_then(|root| open_server(&root)) {
                        show_result(hwnd, "PixelGame Dev Tools", error, true);
                    }
                }
                ID_OPEN_CLIENT => {
                    if let Err(error) = open_client() {
                        show_result(hwnd, "PixelGame Dev Tools", error, true);
                    }
                }
                ID_OPEN_MOON_CLIENT => {
                    if let Err(error) = open_moon_client() {
                        show_result(hwnd, "PixelGame Dev Tools", error, true);
                    }
                }
                ID_OPEN_FLAT_SERVER => {
                    if let Err(error) = open_flat_server() {
                        show_result(hwnd, "PixelGame Dev Tools", error, true);
                    }
                }
                ID_OPEN_FLAT_CLIENT => {
                    if let Err(error) = open_flat_client() {
                        show_result(hwnd, "PixelGame Dev Tools", error, true);
                    }
                }
                _ => {}
            }
            return 0;
        }
        if message == WM_DESTROY {
            PostQuitMessage(0);
            return 0;
        }
        DefWindowProcW(hwnd, message, w_param, l_param)
    }

    pub fn run() {
        unsafe {
            let instance = GetModuleHandleW(core::ptr::null());
            let class_name = wide("PixelGameDevTools");
            let class = WndClassW {
                style: 0,
                wnd_proc: Some(window_proc),
                cls_extra: 0,
                wnd_extra: 0,
                instance,
                icon: 0,
                cursor: 0,
                background: 6,
                menu_name: core::ptr::null(),
                class_name: class_name.as_ptr(),
            };
            RegisterClassW(&class);
            let title = wide("PixelGame Dev Tools");
            let window = CreateWindowExW(
                0,
                class_name.as_ptr(),
                title.as_ptr(),
                WS_OVERLAPPEDWINDOW | WS_VISIBLE,
                300,
                180,
                540,
                800,
                0,
                0,
                instance,
                core::ptr::null(),
            );
            let label = wide(
                "Development entry point: fixed map map_20260731_121503. Open the server, then the client.",
            );
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                label.as_ptr(),
                WS_CHILD | WS_VISIBLE,
                26,
                24,
                390,
                35,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Restart Local Server").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                26,
                132,
                190,
                44,
                window,
                ID_RESTART as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Clear Map Data").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                236,
                132,
                190,
                44,
                window,
                ID_CLEAR as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Start Unknown Assault (10 sec)").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                26,
                186,
                470,
                36,
                window,
                ID_START_ACTIVITY as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Advance Activity Phase").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                26,
                230,
                470,
                36,
                window,
                ID_ADVANCE_PHASE as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                wide("Camera").as_ptr(),
                WS_CHILD | WS_VISIBLE,
                26,
                278,
                200,
                22,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                wide("Height (tiles)").as_ptr(),
                WS_CHILD | WS_VISIBLE,
                26,
                304,
                220,
                20,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                wide("Pitch (degrees; negative looks down)").as_ptr(),
                WS_CHILD | WS_VISIBLE,
                262,
                304,
                230,
                20,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            let height_edit = CreateWindowExW(
                0,
                wide("EDIT").as_ptr(),
                wide("14").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | WS_BORDER | ES_AUTOHSCROLL,
                26,
                326,
                220,
                26,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            let pitch_edit = CreateWindowExW(
                0,
                wide("EDIT").as_ptr(),
                wide("-30").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | WS_BORDER | ES_AUTOHSCROLL,
                262,
                326,
                220,
                26,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                wide("Horizontal offset (tiles)").as_ptr(),
                WS_CHILD | WS_VISIBLE,
                26,
                362,
                220,
                20,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                wide("Depth offset (tiles; positive is behind)").as_ptr(),
                WS_CHILD | WS_VISIBLE,
                262,
                362,
                230,
                20,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            let side_edit = CreateWindowExW(
                0,
                wide("EDIT").as_ptr(),
                wide("0").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | WS_BORDER | ES_AUTOHSCROLL,
                26,
                384,
                220,
                26,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            let depth_edit = CreateWindowExW(
                0,
                wide("EDIT").as_ptr(),
                wide("16").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | WS_BORDER | ES_AUTOHSCROLL,
                262,
                384,
                220,
                26,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            CAMERA_EDITS[0].store(height_edit, Ordering::Relaxed);
            CAMERA_EDITS[1].store(pitch_edit, Ordering::Relaxed);
            CAMERA_EDITS[2].store(side_edit, Ordering::Relaxed);
            CAMERA_EDITS[3].store(depth_edit, Ordering::Relaxed);
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Apply Camera Settings").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                26,
                424,
                470,
                36,
                window,
                ID_APPLY_CAMERA as Hmenu,
                instance,
                core::ptr::null(),
            );
            let hint = wide("Advancing starts a 10-second countdown, then enters the next Build, Assault, Resolution, or Free-for-All phase. Camera settings affect connected players only. Clearing data stops the server.");
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                hint.as_ptr(),
                WS_CHILD | WS_VISIBLE,
                26,
                474,
                470,
                72,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Open Server").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                26,
                78,
                190,
                44,
                window,
                ID_OPEN_SERVER as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Open Client").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                236,
                78,
                190,
                44,
                window,
                ID_OPEN_CLIENT as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Open Spherical Map Client").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                26,
                556,
                470,
                40,
                window,
                ID_OPEN_MOON_CLIENT as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                wide("Spherical moon test scene: client only, no server needed. WASD, Shift, Q/E, Tab, 1-5.").as_ptr(),
                WS_CHILD | WS_VISIBLE,
                26,
                604,
                470,
                36,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Open Flat World Server").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                26,
                650,
                230,
                40,
                window,
                ID_OPEN_FLAT_SERVER as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("BUTTON").as_ptr(),
                wide("Open Flat World Client").as_ptr(),
                WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                266,
                650,
                230,
                40,
                window,
                ID_OPEN_FLAT_CLIENT as Hmenu,
                instance,
                core::ptr::null(),
            );
            CreateWindowExW(
                0,
                wide("STATIC").as_ptr(),
                wide("Flat 10 km world: its own server (port 17661). Open the flat server, then the flat client.").as_ptr(),
                WS_CHILD | WS_VISIBLE,
                26,
                698,
                470,
                36,
                window,
                0,
                instance,
                core::ptr::null(),
            );
            ShowWindow(window, SW_SHOW);
            UpdateWindow(window);
            let mut message: Msg = core::mem::zeroed();
            while GetMessageW(&mut message, 0, 0, 0) > 0 {
                TranslateMessage(&message);
                DispatchMessageW(&message);
            }
        }
    }
}

#[cfg(windows)]
fn main() {
    app::run();
}
