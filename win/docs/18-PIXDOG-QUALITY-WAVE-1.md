# PixDog 第一批修复与游玩验收

2026-11-30 · Windows 开发构建 · 固定开发图 `map_20260731_121503`

## 本批交付

- **回归基线（PD-TEC-006）。** Rust 的 7 个过时场景按当前武器、商店位置、地图、移动与资源规则修正，保留交易、护甲、再生和重放断言。开发服务正常退出时使用现有检查点格式保存并读回最终状态，修正只含入场事件的开发日志无法还原最终状态的问题。两客户端测试验证两人的不同出生坐标和断线状态。Godot 移动测试的 50 ms 位移期望已对齐当前两端的 2.5 格／秒。 [Rust 检查点](../server/src/dev_link.rs) · [Rust 场景测试](../server/src/slice.rs) · [Godot 移动验证](../client/tests/check_motion.gd)
- **入场、错误和返回（PD-UI-004、PD-FLW-002、PD-HUD-040）。** 连接等待 6 秒，TCP 连上后等待身份、地图和含本机角色的首个有效战场快照最多 12 秒。各阶段提示、失败按钮、重试、取消和返回大厅可操作。重新连接关闭旧传输并清掉旧角色、交互、射击、提示和临时音效。兼容入口受限时，在星球服务器选择处给出可见原因。 [连接实现](../client/connection/dev_link.gd) · [主流程](../client/main.gd) · [大厅](../client/ui/home_lobby.gd)
- **HUD 与活动操作（PD-HUD-001／002／005／006／021／035）。** 默认只显示玩家状态、装备和动作，低血量和受伤尾条可辨。显示头盔／护甲装备层级、饱食、弹匣／备弹和三栏位。近战显示近战类别。未存活时显示选点／部署提示。连接参数和开发快捷操作移到开发入口的 F3，活动面板可以滚动，用 F／Esc 或按钮关闭。 [玩家 HUD](../client/ui/player_hud.gd) · [活动与连接界面](../client/ui/temporary_hud.gd)
- **暂停和基础设置（PD-UI-019／020／023／024）。** 默认聚焦继续游戏。返回大厅、退出游戏有确认。主音量与镜头震动即时生效并写入本机偏好，按 Esc 逐层退出，模态和失焦时停止本机持续开火与交互输入。多人世界继续模拟。 [暂停与设置](../client/ui/pause_menu.gd)
- **入场构图及视模（PD-FLW-001、PD-WLD-004、PD-CHR-001）。** 默认肩后镜头遇到地形或飞船支腿时沿镜头臂缩回，保留场景遮挡、逻辑瞄准与弹道判定。第一人称工程锤降低待机占位，保留既有挥击短时轨迹。实测初始准星能对准支腿间通路，飞船体积仍占画面上方。 [镜头与武器呈现](../client/presentation/temporary_view.gd) · [镜头回归验证](../client/tests/check_combat_render_clearance.gd)
- **战斗样板（PD-CMB-007／008／012／025）。** 步枪与工程激光使用各自的枪口表现和局部后坐。命中亮边和接触点火花保留目标阵营色。工程激光使用独立合成音。换弹请求提示与本地音效立即播放，已装填提示由弹匣增加、备弹减少的快照触发。武器和伤害逻辑沿用当前规则。 [武器素材代码](../client/presentation/voxel_weapon_art.gd) · [命中呈现](../client/presentation/hit_feel.gd) · [临时音频](../client/audio/temporary_audio.gd)

## 本轮验收

- Rust 并行与单线程完整测试均通过 138／138。Godot 项目启动、全部 15 个 `check_*.gd` 及 Python 契约检查通过。Godot 命中和近战测试退出分别报告 4 和 2 个音频引用残留，详细输出定位为 WAV 音频流／播放实例，实机长时混音仍待测。
- 新增 Godot 回环测试覆盖拒绝连接、已连 TCP 但战场未准备导致超时、按会话→地图→视图完成重试、连接中断、取消后无晚到信号。终端状态代码与玩家文案分别核对。 [回环测试](../client/tests/check_dev_link.gd)
- 正常 DevTools 启动新版，2560×1440 准星位于飞船支腿之间，生命 100／100 与弹药 40／40 分处两个角落。工程激光开火显示 39／40，R 装弹可见正在换弹，随后显示 40／39。960×540 游戏区确认低生命和伤害尾条、设置、返回大厅确认及活动滚动边界。 [最终 HUD](pixdog-quality/evidence/wave-1/15-final-build.jpg) · [开火后弹药](pixdog-quality/evidence/wave-1/02-laser-shot.jpg) · [换弹请求](pixdog-quality/evidence/wave-1/03-reload-start.jpg) · [补弹后](pixdog-quality/evidence/wave-1/04-reload-confirmed-ammo.jpg) · [小窗口低血量](pixdog-quality/evidence/wave-1/05-windowed-hud.jpg) · [设置](pixdog-quality/evidence/wave-1/07-settings.jpg) · [退局确认](pixdog-quality/evidence/wave-1/18-leave-confirm.jpg)
- 在 F3 用确认无监听的回环端口发起连接，失败面板能重试、取消并回大厅，再通过正常本地条目成功入场。最终构建再次启动并确认开发快捷操作默认隐藏。 [错误终态](pixdog-quality/evidence/wave-1/10-connection-failure.jpg) · [重试](pixdog-quality/evidence/wave-1/11-retrying.jpg) · [恢复到可用房间](pixdog-quality/evidence/wave-1/13-rejoin.jpg) · [最终活动面板](pixdog-quality/evidence/wave-1/16-final-activity-panel.jpg) · [最终第一人称工程锤](pixdog-quality/evidence/wave-1/17-final-hammer.jpg)
- 离线渲染模拟命中，蓝方角色在亮边和胸口火花出现时保持蓝色。证据覆盖渲染代码和构图，真实联机命中归属及音频听测仍有单独验收。 [离线命中前](pixdog-quality/evidence/wave-1/19-offline-target-before.png) · [离线命中帧](pixdog-quality/evidence/wave-1/20-offline-target-hit.png)

## 构建与开放事项

- 已构建 Rust Release，并按开发工具固定入口导出新版客户端。最终客户端位于 `win/client/build/pixelgame-client-current-player.exe`，SHA-256 `59B0450FB042BE3683F46C6150082E51655DDE9A7CD22DB9CD286A55E94D4C6A`。服务端 SHA-256 `B8D8622DD8D1408B6E1242DD914861F04BE389A3AAB465AD8532A2FC25190A98`。仍使用当前 DevTools 工作流，现有二进制包装入口无需替换。
- 再生当前跳过占据格。历史规则写有压死玩家，保留本轮修复前实际运行行为，后续若要调整由项目方确认。
- 开发会话入局、回退及测试检查点已验证。正式在线与 Steam 入口、活动中断恢复策略、远程弱网与同角色恢复、双端命中／击杀归属、现场混音与负载仍在路线图。当前镜头改进与出生格及场景构图项分别追踪，便于继续消减船底面积和复杂障碍遮挡。 [总路线图](17-PIXDOG-COMMERCIAL-QUALITY-ROADMAP.md) · [全局任务](pixdog-quality/05-global-backlog.md)
