#![cfg_attr(windows, windows_subsystem = "windows")]

#[cfg(not(windows))]
fn main() {}

#[cfg(windows)]
mod app {
    use std::ffi::OsStr;
    use std::fs;
    use std::net::{SocketAddr, TcpStream};
    use std::os::windows::ffi::OsStrExt;
    use std::path::PathBuf;
    use std::process::Command;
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
        fn CreateWindowExW(ex_style: u32, class: *const u16, title: *const u16, style: u32, x: i32, y: i32, width: i32, height: i32, parent: Hwnd, menu: Hmenu, instance: Hinstance, param: *const core::ffi::c_void) -> Hwnd;
        fn DefWindowProcW(hwnd: Hwnd, message: u32, w_param: Wparam, l_param: Lparam) -> Lresult;
        fn ShowWindow(hwnd: Hwnd, command: i32) -> i32;
        fn UpdateWindow(hwnd: Hwnd) -> i32;
        fn GetMessageW(message: *mut Msg, hwnd: Hwnd, min: u32, max: u32) -> i32;
        fn TranslateMessage(message: *const Msg) -> i32;
        fn DispatchMessageW(message: *const Msg) -> Lresult;
        fn PostQuitMessage(code: i32);
        fn MessageBoxW(hwnd: Hwnd, text: *const u16, caption: *const u16, kind: u32) -> i32;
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
        let _ = Command::new("taskkill").args(["/IM", "dev-server.exe", "/F"]).output();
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
        let Ok(address) = "127.0.0.1:17660".parse::<SocketAddr>() else { return false; };
        TcpStream::connect_timeout(&address, Duration::from_millis(100)).is_ok()
    }

    fn restart_server() -> Result<(), String> {
        let root = install_root()?;
        stop_server();
        // PixelGameServer always creates a fresh session before it starts the server.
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

    fn show_result(hwnd: Hwnd, title: &str, body: String, error: bool) {
        let text = wide(&body);
        let caption = wide(title);
        unsafe { MessageBoxW(hwnd, text.as_ptr(), caption.as_ptr(), if error { MB_ICONERROR } else { MB_ICONINFORMATION }); }
    }

    unsafe extern "system" fn window_proc(hwnd: Hwnd, message: u32, w_param: Wparam, l_param: Lparam) -> Lresult {
        if message == WM_COMMAND {
            match w_param & 0xffff {
                ID_RESTART => match restart_server() {
                    Ok(()) => show_result(hwnd, "PixelGame 开发工具", "本地服务已重启，并使用全新的地图会话。".to_string(), false),
                    Err(error) => show_result(hwnd, "PixelGame 开发工具", error, true),
                },
                ID_CLEAR => match install_root().and_then(|root| { stop_server(); clear_session(&root) }) {
                    Ok(()) => show_result(hwnd, "PixelGame 开发工具", "已停止本地服务并清空本次地图会话数据。点击“重启本地服务”创建新地图。".to_string(), false),
                    Err(error) => show_result(hwnd, "PixelGame 开发工具", error, true),
                },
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
            let window = CreateWindowExW(0, class_name.as_ptr(), title.as_ptr(), WS_OVERLAPPEDWINDOW | WS_VISIBLE, 300, 240, 460, 250, 0, 0, instance, core::ptr::null());
            let label = wide("仅开发环境使用：服务不保存上一局地图或玩家状态。");
            CreateWindowExW(0, wide("STATIC").as_ptr(), label.as_ptr(), WS_CHILD | WS_VISIBLE, 26, 24, 390, 35, window, 0, instance, core::ptr::null());
            CreateWindowExW(0, wide("BUTTON").as_ptr(), wide("重启本地服务").as_ptr(), WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON, 26, 78, 190, 44, window, ID_RESTART as Hmenu, instance, core::ptr::null());
            CreateWindowExW(0, wide("BUTTON").as_ptr(), wide("清空地图数据").as_ptr(), WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON, 236, 78, 190, 44, window, ID_CLEAR as Hmenu, instance, core::ptr::null());
            let hint = wide("清空会停止服务；随后可用左侧按钮新建服务。");
            CreateWindowExW(0, wide("STATIC").as_ptr(), hint.as_ptr(), WS_CHILD | WS_VISIBLE, 26, 145, 390, 28, window, 0, instance, core::ptr::null());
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
