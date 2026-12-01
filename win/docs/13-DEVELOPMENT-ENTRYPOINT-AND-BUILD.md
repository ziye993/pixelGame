# 唯一开发入口与构建规范

## 运行约定

开发人员只能通过 `win/PixelGameDevTools.exe` 启动游戏：先点“打开服务端”，再点“打开客户端”。该工具固定以下配置，禁止在日常开发中更改或用命令行替代：

- 地址：`127.0.0.1:17660`
- 世界 ID：`map_20260731_121503`
- 源地图：`win/assets/maps/map_20260731_121503.png`
- 临时会话：`win/run/server-session`
- 客户端：`win/client/build/pixelgame-client-current-player.exe`

`PixelGameServer.exe`、`PixelGameClient.exe` 与 `PixelGameLauncher.exe` 是内部兼容包装程序，不是开发入口。直接运行 Godot 客户端会被拒绝进入对局，避免连接到未固定地图的服务。

## 构建顺序

开发客户端携带 `quickPlay` 握手：自动跳过大厅，由服务端将玩家以 Alive 状态放在地图中央，取消出生倒计时，赋予非守护者工程师职业。首次连接自动启动建造阶段；已有活动运行时沿用同一活动。职业面板不自动弹出，可按 F 打开。该行为仅用于 DevTools 启动的开发客户端。

在仓库根目录执行：

```powershell
cargo build --manifest-path win/server/Cargo.toml --release
& win/tools/godot/editor/Godot_v4.7.2-stable_win64_console.exe --headless --path win/client --export-release "Windows Desktop" "build/pixelgame-client-current-player.exe"
Copy-Item win/server/target/release/pixelgame-dev-tools.exe win/PixelGameDevTools.exe -Force
Copy-Item win/server/target/release/pixelgame-server.exe win/PixelGameServer.exe -Force
Copy-Item win/server/target/release/pixelgame-launcher.exe win/PixelGameLauncher.exe -Force
```

完成后运行无界面检查：

```powershell
& win/tools/godot/editor/Godot_v4.7.2-stable_win64_console.exe --headless --path win/client --script res://tests/check_modules.gd
```

如有正在运行的 `dev-server.exe`，先通过开发工具停止/重启它，再复制同名构建产物。不要从不同工作目录启动服务，也不要使用 `map_test`。
