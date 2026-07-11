# 像素大乱斗 (pixelGame)

俯视角像素大乱斗：自建地图、同图联机；Rust 权威服务端 + React/Phaser 客户端。

## 快速开始

```bash
# 终端 1 — 服务端
cd server
cargo run

# 终端 2 — 前端
cd ui
npm install
npm run dev
```

打开 http://127.0.0.1:5173/  
选地图 →（可用右上角编辑器建图，保存后刷新）→ 点地图进对局。

## 文档（请从这里读）

全部说明在 **`docs/`**，纯 TXT，从索引开始：

| 文件 | 内容 |
|------|------|
| [docs/INDEX.txt](docs/INDEX.txt) | **文档入口** |
| docs/OVERVIEW.txt | 功能与主流程 |
| docs/ARCHITECTURE.txt | 架构与模块 |
| docs/CONFIG-AND-API.txt | 配置与接口 |
| docs/GAMEPLAY.txt | 玩法与操作 |
| docs/MAP-AND-EDITOR.txt | 地图与编辑器 |
| docs/SHOP.txt | 口袋商店 |
| docs/DEV-CONVENTIONS.txt | 开发约定 + 变更日志 |
| docs/archive/ | 历史 M1/M2（仅参考） |

改代码前读 INDEX；改完更新 `docs/DEV-CONVENTIONS.txt` 变更日志。
