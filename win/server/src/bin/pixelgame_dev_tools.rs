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
            .map_err(|error| format!("无法定位工具：{error}"))?
            .parent()
            .map(|path| path.to_path_buf())
            .ok_or_else(|| "工具没有安装目录".to_string())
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
            fs::remove_dir_all(&session).map_err(|error| format!("无法清空会话数据：{error}"))?;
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
            .map_err(|error| format!("无法启动本地服务：{error}"))?;
        for _ in 0..50 {
            if server_is_running() {
                return Ok(());
            }
            thread::sleep(Duration::from_millis(100));
        }
        Err("本地服务未能在 5 秒内开始监听".to_string())
    }

    fn open_client() -> Result<(), String> {
        let root = install_root()?;
        if !server_is_running() {
            return Err("请先点击「打开服务端」。".to_string());
        }
        let client = root.join("client/build/pixelgame-client-current-player.exe");
        if !client.is_file() {
            return Err(format!("缺少客户端：{}", client.display()));
        }
        Command::new(client)
            .current_dir(&root)
            .env("PIXELGAME_CANONICAL_DEV_LAUNCH", "1")
            .env("PIXELGAME_DEV_ADDR", "127.0.0.1")
            .env("PIXELGAME_DEV_PORT", "17660")
            .env("PIXELGAME_DEV_KEY", "slice-alpha")
            .env("PIXELGAME_WORLD", "map_20260731_121503")
            .spawn()
            .map_err(|error| format!("无法启动客户端：{error}"))?;
        Ok(())
    }

    fn send_command(body: &str) -> Result<String, String> {
        if !server_is_running() {
            return Err("请先启动本地服务。".to_string());
        }
        let mut stream = TcpStream::connect("127.0.0.1:17660")
            .map_err(|error| format!("无法连接本地服务：{error}"))?;
        stream
            .set_write_timeout(Some(Duration::from_secs(2)))
            .map_err(|error| format!("无法设置连接：{error}"))?;
        stream
            .set_read_timeout(Some(Duration::from_secs(3)))
            .map_err(|error| format!("无法设置接收：{error}"))?;
        stream
            .write_all(b"{\"kind\":\"development-hello\",\"credential\":\"pixelgame-devtools\",\"worldId\":\"map_20260731_121503\"}\n")
            .and_then(|_| stream.flush())
            .map_err(|error| format!("无法发送工具握手：{error}"))?;
        let session = read_server_line(&mut stream)?;
        if !session.contains("development-session") {
            return Err(format!("服务拒绝了开发工具连接：{session}"));
        }
        let _map = read_server_line(&mut stream)?;
        stream
            .write_all(body.as_bytes())
            .and_then(|_| stream.flush())
            .map_err(|error| format!("无法发送命令：{error}"))?;
        let receipt = read_receipt(&mut stream)?;
        let _ = stream.shutdown(Shutdown::Both);
        if receipt.contains("\"type\":\"error\"") {
            return Err(command_error(&receipt));
        }
        Ok(receipt)
    }

    fn command_error(reply: &str) -> String {
        if reply.contains("activity_not_running") {
            "请先使用「启动未知进攻」，等活动开始后再进入下一阶段。".to_string()
        } else if reply.contains("activity_phase_pending") {
            "阶段切换已在倒计时。".to_string()
        } else if reply.contains("activity_phase_finished") {
            "活动已经没有下一阶段。".to_string()
        } else if reply.contains("activity_already_pending") {
            "未知进攻已在倒计时或已经开始。".to_string()
        } else if reply.contains("bad_camera") {
            "摄像机数值无效。高度 0.2 到 40，仰角 -85 到 85，偏移 -30 到 30。".to_string()
        } else {
            format!("服务器未接受命令：{reply}")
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
            .unwrap_or("下一阶段");
        Ok(format!("10 秒后进入{label}。"))
    }

    fn read_number(index: usize) -> Result<f32, String> {
        let hwnd = CAMERA_EDITS[index].load(Ordering::Relaxed);
        if hwnd == 0 {
            return Err("摄像机输入框尚未准备好。".to_string());
        }
        let mut buf = [0u16; 64];
        let count = unsafe { GetWindowTextW(hwnd, buf.as_mut_ptr(), buf.len() as i32) };
        if count <= 0 {
            return Err("请填写全部四个摄像机数值。".to_string());
        }
        let text = String::from_utf16_lossy(&buf[..count as usize])
            .trim()
            .replace(',', ".");
        text.parse::<f32>()
            .map_err(|_| format!("无法识别数字：{text}"))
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
                Err(error) => return Err(format!("读取服务器确认失败：{error}")),
            }
        }
        if line.is_empty() {
            return Err("服务器未返回活动启动确认。".to_string());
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
        Err("服务器未返回确认。".to_string())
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
                        "PixelGame 开发工具",
                        "本地服务已重启，并使用全新的地图会话。".to_string(),
                        false,
                    ),
                    Err(error) => show_result(hwnd, "PixelGame 开发工具", error, true),
                },
                ID_CLEAR => match install_root().and_then(|root| {
                    stop_server();
                    clear_session(&root)
                }) {
                    Ok(()) => show_result(
                        hwnd,
                        "PixelGame 开发工具",
                        "已停止本地服务并清空本次地图会话数据。点击“重启本地服务”创建新地图。"
                            .to_string(),
                        false,
                    ),
                    Err(error) => show_result(hwnd, "PixelGame 开发工具", error, true),
                },
                ID_START_ACTIVITY => match start_activity() {
                    Ok(()) => show_result(
                        hwnd,
                        "PixelGame 开发工具",
                        "已向全图发送预警：未知进攻将在 10 秒后开始。".to_string(),
                        false,
                    ),
                    Err(error) => show_result(hwnd, "PixelGame 开发工具", error, true),
                },
                ID_ADVANCE_PHASE => match advance_phase() {
                    Ok(message) => show_result(hwnd, "PixelGame 开发工具", message, false),
                    Err(error) => show_result(hwnd, "PixelGame 开发工具", error, true),
                },
                ID_APPLY_CAMERA => match apply_camera() {
                    Ok(()) => show_result(
                        hwnd,
                        "PixelGame 开发工具",
                        "已把摄像机设置发给当前连接的玩家。".to_string(),
                        false,
                    ),
                    Err(error) => show_result(hwnd, "PixelGame 开发工具", error, true),
                },
                ID_OPEN_SERVER => {
                    if let Err(error) = install_root().and_then(|root| open_server(&root)) {
                        show_result(hwnd, "PixelGame 开发工具", error, true);
                    }
                }
                ID_OPEN_CLIENT => {
                    if let Err(error) = open_client() {
                        show_result(hwnd, "PixelGame 开发工具", error, true);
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
            let title = wide("PixelGame 开发工具");
            let window = CreateWindowExW(
                0,
                class_name.as_ptr(),
                title.as_ptr(),
                WS_OVERLAPPEDWINDOW | WS_VISIBLE,
                300,
                180,
                540,
                700,
                0,
                0,
                instance,
                core::ptr::null(),
            );
            let label =
                wide("唯一开发入口：固定地图 map_20260731_121503。先开服务端，再开客户端。");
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
                wide("重启本地服务").as_ptr(),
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
                wide("清空地图数据").as_ptr(),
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
                wide("启动未知进攻（10 秒）").as_ptr(),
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
                wide("活动下阶段开始").as_ptr(),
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
                wide("摄像机").as_ptr(),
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
                wide("高度（格）").as_ptr(),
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
                wide("仰角（度，负数为俯视）").as_ptr(),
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
                wide("水平偏移（格）").as_ptr(),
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
                wide("前后偏移（格，正数在后方）").as_ptr(),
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
                wide("应用摄像机").as_ptr(),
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
            let hint = wide("下阶段开始会倒计时 10 秒，然后进入建造、进攻、结算或自由混战中的下一个阶段。摄像机只改变已连接玩家的画面。清空会停止服务。");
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
                wide("打开服务端").as_ptr(),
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
                wide("打开客户端").as_ptr(),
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
