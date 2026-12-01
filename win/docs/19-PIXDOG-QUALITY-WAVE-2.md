# PixDog 第二批战斗反馈、活动与混音验收

2026-11-30 · Windows 开发构建 · 地图 `map_20260731_121503`

## 已交付

- **命中准星与伤害数字（PD-CMB-004／005）。** 本地普通命中预测使用冷白四角线，保留约 120 ms。单次预测伤害达到 50 时，用琥珀双线保留约 175 ms。50 只决定表现分级。其他目标的可见生命下降以中性灰负数呈现，准星保持原状。飘字最多复用 16 个对象、同屏显示 12 个，同一目标同类数字合并窗口 115 ms。飘字上升约 54 界面像素，布局为全程预留准星和血条避让空间，并继续使用客户端的可见性和遮挡输入。 [命中表现](../client/presentation/hit_feel.gd) · [准星](../client/ui/aim_reticle.gd) · [专项测试](../client/tests/check_combat_feedback_readability.gd)
- **活动免伤与装弹（PD-WLD-013、PD-HUD-007、PD-CMB-010）。** 基地防御和地核抽取期间，已知非守护者 PvP 目标及穿越免伤正方形的本地预测按现有边界压制命中标记、飘字和命中声。请求仍正常上报，拒绝提示沿用服务端结果。工程激光按 R 后，武器卡显示琥珀色「换弹中」，完成以弹匣增加与备弹减少的快照为准。空弹匣和低生命分别有文字标示。 [免伤表现判断](../client/presentation/activity_hit_feedback.gd) · [武器与生命 HUD](../client/ui/player_hud.gd) · [边界测试](../client/tests/check_activity_hit_feedback.gd)
- **活动 HUD（PD-HUD-023／024／025）。** 默认视图固定显示当前阶段、飞船生命和共享补给。正式通知驱动琥珀预警，归零后等待服务端确认。常规快照保留现有预警，收到胜负阶段时显示最多 4.5 秒并发出一次提示音，回到自由混战时收起结果。F3 继续提供开发详细信息。 [活动状态](../client/ui/activity_status.gd) · [状态机测试](../client/tests/check_activity_hud.gd)
- **地面可读性（PD-WLD-013／016）。** 建造区用青色直线，服务半径用 1.75 m 琥珀括号。非守护者进入距 PvP 边界 4 m 范围时显示蓝白双线，区域可凭线型辨认。已有的火区快照绘制 0.75 m 橙红轮廓，重叠区域合并边缘并保留内部箭纹，近处最多显示 48 个装饰体素。守护者指令区用洋红轮廓，效果受场景深度遮挡。 [标记模块](../client/presentation/activity_ground_marks.gd) · [火焰着色器](../client/presentation/dragon_flame.gdshader) · [场景测试](../client/tests/check_activity_ground_marks.gd)
- **混音和控制（PD-AUD-001／003／010）。** 新增武器、命中与受伤、界面与警报三个总线，现有主音量统一控制总输出。具备本机受伤、生命恢复与倒下事件分级，活动警报优先于界面操作声，世界命中按 15 m 范围衰减。设定由原偏好文件自动保存，鼠标悬停保持相邻数值可读，滑块具有无障碍名称。使用现有合成音路径与原生 Godot 总线，本批无外部音频素材。 [音频实现](../client/audio/temporary_audio.gd) · [总线](../client/default_bus_layout.tres) · [设置](../client/ui/pause_menu.gd) · [混音测试](../client/tests/check_audio_mix.gd)

## 实机与离线证据

- **现有开发房实机。** 用 DevTools 启动，2560×1440 检查基地防御和地核抽取阶段的飞船生命与补给。一次会话显示连接中断，沿大厅选服再次入场成功，小窗口继续验证活动、设置与装弹。武器音量从 100% 调至 73% 并写入本机偏好，其他音量仍为 100%，随后恢复原值。船下工程激光开火后弹药 39／40，服务器提示免伤区命中无效，当时未见命中标记或伤害数字。按 R 右下角显示「换弹中」，服务器快照更新为 40／39。 [基地防御](pixdog-quality/evidence/wave-2/live-activity-hud.jpg) · [地核抽取](pixdog-quality/evidence/wave-2/live-extraction-final.jpg) · [最终设置](pixdog-quality/evidence/wave-2/live-audio-settings-final.jpg) · [单独调节武器音量](pixdog-quality/evidence/wave-2/live-audio-settings.jpg) · [免伤与换弹](pixdog-quality/evidence/wave-2/live-immunity-and-reload.jpg) · [换弹确认](pixdog-quality/evidence/wave-2/live-reload-confirmed.jpg)
- **离线 OpenGL 样本。** 1280×720 核对本地重击预测、快照观测命中及三个目标数字交叠。960×540 核对活动预警、低画质舰船边缘和密集火区，2560×1440 核对活动结算。低画质独立样本使用 RTX 4070 Ti，关闭 MSAA 和阴影。240 个重叠火区合批网格 3,744 顶点，CPU 重建约 3 ms，稳定更新约 0.09 ms，装饰体素最多 48。 [重击](pixdog-quality/evidence/wave-2/fixture-heavy-hit.png) · [观测命中](pixdog-quality/evidence/wave-2/fixture-observed-hit.png) · [数字密集帧](pixdog-quality/evidence/wave-2/fixture-damage-density.png) · [预警](pixdog-quality/evidence/wave-2/fixture-activity-warning.png) · [结算](pixdog-quality/evidence/wave-2/fixture-activity-result.png) · [舰船与火区](pixdog-quality/evidence/wave-2/fixture-ship-and-fire.png) · [密集火区](pixdog-quality/evidence/wave-2/fixture-dense-fire.png) · [PvP 边界](pixdog-quality/evidence/wave-2/fixture-pvp-edge.png)
- **自动化和合成混音。** Rust 138／138，Godot 全部 20 个检查和 Python 契约检查通过。六个重型武器合成音同时发声，44.1 kHz 立体声采样峰值约为 −1.00 dBFS。单独静音武器总线时该组为数字静音，独立活动警报峰值约为 −19.24 dBFS。采样来自 Godot 内部混音，用于复核限幅和总线隔离。

## 构建与下一轮验收范围

- 最终 Windows 客户端已导出至 DevTools 固定入口 `win/client/build/pixelgame-client-current-player.exe`，SHA-256 `3E3A1416298B0388BBCC2A32B0D95B7C97780934E44BBAAE196ABF39A222F2BA`。原开发房服务端进程持续运行。
- 已知开放项包括双端权威命中／护甲／暴击／击杀归属、击倒到重新部署闭环、活动胜负端到端、空间音场现场听测、音箱与耳机适配、多客户端负载及正式 Steam 启动。战斗暂以预测与快照观测表达各自能确认的信息，密集场景和音频专项的样本数据用于本批局部验收。 [总路线图](17-PIXDOG-COMMERCIAL-QUALITY-ROADMAP.md) · [全局任务](pixdog-quality/05-global-backlog.md) · [第一批验收](18-PIXDOG-QUALITY-WAVE-1.md)
