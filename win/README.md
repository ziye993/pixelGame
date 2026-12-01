# PixelGame Windows

这是当前唯一的正式项目：采用可信 Godot 4 客户端的原生 Windows 多人世界。Rust 服务端维护并同步共享世界状态。仓库根目录中曾存在的 React/Phaser 浏览器 demo 已不再是项目组成部分。

## 目录

- `client/`：Godot 4 客户端与导出配置。
- `server/`：Rust 世界服务、启动器和开发工具。
- `assets/`：服务启动所需的颜色定义与默认地图。
- `mold/`：Godot 表现层模型资源。
- `shared/`：版本化网络与配置契约。
- `baseline/`：已确认的玩法规则来源记录。
- `docs/`：架构、阶段验收与发布边界。
- `tests/`：基础契约检查。

## 本地运行

发布/本地导出的可执行文件位于本目录。先运行 `PixelGameServer.exe`，确认本地服务监听 `127.0.0.1:17660`，再运行 `PixelGameClient.exe`。详细行为见 `RUN-GAME.txt`。

开发时，服务端目录可执行：

```powershell
cd win/server
cargo test
```

仓库根目录的基础契约检查：

```powershell
py -3 win/tests/check_step00.py
```

## 文档入口

先读 `docs/00-WORKSPACE-AND-AI-RULES.txt` 和 `docs/01-TARGET-ARCHITECTURE.txt`。每个阶段文档按编号记录已完成边界和验收证据；它们是迁移历史，不应与已移除的浏览器 demo 文档混用。
