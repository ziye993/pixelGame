# PixDog 第三批倒地与部署验收

2026-11-30 · Windows 开发构建 · 地图 `map_20260731_121503`

- **选点与部署（PD-FLW-001／003）。** 初次选点或倒地时切到可平移概览，鼠标射线读取当前渲染镜头，点击和预览使用同一格子。地面用不同形状表达候选、受阻、待确认和服务器已接受，等待时去重点击。服务器撤回部署时保留 900 ms 的受阻标记并允许重选。只有确认存活才恢复战斗输入和原先的肩后或第一人称视角。 [主流程](../client/main.gd) · [地面标记](../client/presentation/spawn_preview.gd)
- **倒地与活动恢复（PD-CMB-017、PD-CHR-011、PD-HUD-036 的自体表现）。** 确认倒地后中止持续操作、关闭相关面板，选点镜头对准倒地点附近，第一人称也能在场景中播放已有倒地动作。600 ms 暗边与 360 ms 复起亮边不遮住中心画面。部署完成有单次确认音。活动按现有快照显示守护者复活、打印排队或打印中，打印秒数来自已知批次时间。职业选择面板等玩家存活后才自动打开。 [部署界面](../client/ui/deployment_status.gd) · [声画反馈](../client/presentation/hit_feel.gd)
- **验证。** Godot 23 项、Rust 138 项和 Python 基础契约通过。模拟权威快照的客户端集成测试覆盖选点坐标、重复点击、拒绝、落点被占后回退、倒地、过期生命快照及部署完成。OpenGL 核对小窗口选点、四种标记、倒地暗边及 2560×1440 打印状态。实际 DevTools 以现有房间复验快速入场与 F5 两种战斗视角。多人真实击杀到手动部署、守护者计时与打印完成仍待联机验收。 [流程测试](../client/tests/check_deployment_flow.gd) · [选点](pixdog-quality/evidence/wave-3/fixture-select.png) · [四种地面标记](pixdog-quality/evidence/wave-3/fixture-spawn-markers.png) · [倒地](pixdog-quality/evidence/wave-3/fixture-downed.png) · [打印](pixdog-quality/evidence/wave-3/fixture-printing.png) · [开发房实机](pixdog-quality/evidence/wave-3/live-devtools-entry.jpg)
- **构建。** DevTools 固定入口 `win/client/build/pixelgame-client-current-player.exe` 已安装新版，SHA-256 `D367E7F623AED6B822F1FAB2C1F17E00F016D58F0649B34EFD34C0AD86CBEFAE`。沿用现有开发服务。
