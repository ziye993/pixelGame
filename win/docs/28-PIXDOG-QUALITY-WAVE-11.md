# PixDog 第十一批出生视线、完整改键与近战反馈验收

2026-12-01 · Windows 开发客户端 · 地图 `map_20260731_121503`

## 本批改动

- **出生视线（PD-FLW-001、PD-WLD-004、PD-CHR-001）。** 刚获得角色控制时用当前可见的实体几何评估镜头。优先沿用清楚的既有朝向，受墙或舰脚挡住时，再比较八个分隔 45° 的朝向和两个轻俯角。用准星方向、镜头缩距、镜头中心、左右和上方六条视线及地图内进路综合选向。出生坐标、碰撞和画面遮挡继续使用既有数据。同一角色的续连保留当前朝向和视角。开发客户端 2560×1440 的两次对照里，舰壳仍覆盖上缘，准星前出现开阔跑道，原本靠近中央的舰脚移至两侧。正式入口十次首局和贴墙连续逐帧矩阵仍待完成。 [专项](../client/tests/check_deployment_framing.gd) · [此前实机](pixdog-quality/evidence/wave-11/live-spawn-before.jpg) · [本批实机](pixdog-quality/evidence/wave-11/live-spawn-after.jpg)
- **十二项键位（PD-UI-022、PD-FLW-014）。** 新增跳跃／攀爬、奔跑和三个武器栏，五个新增动作均通过独立 Windows 捕获及重启读档。武器 HUD、首局引导和调试说明读取当前键帽。方向键仍可移动，数字小键盘 1–3 仍可换武器。守护者 Space 定位和主键区编组沿用原语义，Shift 翻越修饰和追加指令同样保留。真实客户端核对了完整设置页，专项覆盖新旧键路由、守护者编组、弹窗边界和小键盘 NumLock 差异。完整输入状态矩阵仍待完成。 [DevTools 实机键位页](pixdog-quality/evidence/wave-11/live-twelve-actions.jpg) · [窄窗设置](pixdog-quality/evidence/wave-11/fixture-04-changed-slot-960x320.png) · [Windows 键事件](pixdog-quality/evidence/wave-11/fixture-events.jsonl) · [正式路由专项](../client/tests/check_world_modal_input.gd)
- **刀、锤与施工（PD-CMB-013、PD-AUD-008）。** 刀尖使用细青色横扫，锤头使用厚而短的暖色弧，跟随现有视模和模型采样点。接触点来自原近战扫掠和可见网格，刀碰角色、木箱或硬表面使用相应触感，工程锤用六块琥珀碎屑和更沉的敲击。近距离工事经快照从未完工进入完工时，顶部才出现四块青绿粒子及确认音。挥空保留破风，受击、破风和施工各有独立音层。沿用 500／850 毫秒攻击时序、伤害、协议、遮挡及粒子池，降低闪光仍可辨识。1440×810 渲染夹具执行实际武器动作，接触和完工来自隔离注入。真人盲听和双端近战矩阵仍待完成。 [刀轨](pixdog-quality/evidence/wave-11/fixture-knife-sweep.png) · [木材接触](pixdog-quality/evidence/wave-11/fixture-knife-wood.png) · [锤击](pixdog-quality/evidence/wave-11/fixture-hammer-contact.png) · [完工](pixdog-quality/evidence/wave-11/fixture-construction-ready.png) · [八种提示干声](pixdog-quality/evidence/wave-11/fixture-melee-cues-dry.wav) · [专项](../client/tests/check_melee_presentation.gd)
- **快照共同字段（PD-TEC-002、PD-TEC-003、PD-TEC-010）。** 在同批次复用适用的公共字段编码。有雾、室内和私有回执沿原授权条件编码。对照测试覆盖全量与差量、店内外、角色遮挡和私有字段，包逐字节相等。两轮同口径隔离短测均达到 100 人同时在场，快照补写 p99 从 8.49 降到 4.39 毫秒，整循环 p99 从 41.94 降到 38.24 毫秒，仍高于 16.67 毫秒门槛。发布段仍占主要时长，200／500 人档未运行。 [测试条件和原始记录](pixdog-quality/11-snapshot-sharing-100.md)

## 验证

- 49 项完整回归全部通过。已从 DevTools 启动实际 Windows 成品。打包审查记录 365 项，其中 143 个资产纳入核对，成品可加载主场景和 60 个索引模型。SHA-256 `6E206900FAEA0BDD40CC9ADD01A8C3C6A7F3F9527CF91063BC0A00FA631387C2`。容量验证使用隔离进程，固定开发服务继续使用同一监听进程，服务端优化当前在源码及独立测试构建中。
