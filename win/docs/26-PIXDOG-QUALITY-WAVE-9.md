# PixDog 第九批显示设置、首局引导与受击预算验收

2026-12-01 · Windows 开发构建 · 地图 `map_20260731_121503`

## 本批改动

- **安全试用显示模式（PD-UI-021、PD-UI-018）。** 设置和 F11 可在有边框窗口与无边框全屏间试用。确认后保存，取消、Esc、再次按 F11 或 15 秒未确认时还原原模式和原窗口几何。系统最大化的窗口还原后保持最大化。已保存的历史位置脱离可用显示区域时纠正到可交互位置。原生隔离夹具验证了待确认时终止进程后重开仍使用已确认设置。多屏热拔插待实测。 [独立设置测试](../client/tests/check_player_settings.gd) · [960×320 试用](pixdog-quality/evidence/wave-9/fixture-04-confirm-960x320.png) · [3440×1440 试用](pixdog-quality/evidence/wave-9/fixture-05-confirm-3440x1440.png)
- **灵敏度和减闪（PD-UI-022、PD-UI-023）。** 灵敏度 25–300%，以 5% 调整，100% 的角度倍率沿用旧版。第一人称、自由观察和炮台使用相同倍率及实际鼠标位移，俯仰上下限、键盘位移和射击方向的求解保持现行规则。减弱瞬时闪动时，受伤边缘绘制强度为原值的 35%，生命转换暗边为 45%，命中图形和伤害数字保留。键位重绑与全 HUD 缩放仍待实现。 [鼠标设置样本](pixdog-quality/evidence/wave-9/fixture-02-mouse-960x320.png) · [瞄准测试](../client/tests/check_aim_reticle_states.gd) · [炮台测试](../client/tests/check_turret_control.gd)
- **按实际行为推进引导（PD-HUD-038、PD-FLW-001）。** 首次可控 450 毫秒后提示一步，实际步行累计 0.45 格、转动视角 0.20 弧度、打开交互界面、打开背包和确认换弹推动各自步骤。正常提示停留约 2.8 秒，尾段约 150 毫秒渐隐，活动告警、模式面板和高优先级提示期间暂停。F1 可收起或复看，已完成动作在本地设置保留。引导位置参考同一套生命面板缩放，1440p 时也避开生命与回血区。新人盲测试仍待验证。 [引导回归](../client/tests/check_first_match_guide.gd) · [移动样本](pixdog-quality/evidence/wave-9/fixture-guide-move.png) · [转动视角样本](pixdog-quality/evidence/wave-9/fixture-guide-aim.png)
- **密集受击呈现（PD-CMB-003）。** 观察到的怪物受伤按快照批量收集，先按可见性、现有锚点和距离筛出有预算的目标，再生成可见效果。每次画面更新最多提交 3 个观察印记，给本机即时印记保留 1 个名额。墙体遮住或实体离开可见集合后清理待提交印记。33 个目标的合成突发含首片印记 p95 约 1.68 ms，32 个实际怪物走完整 `show_activity` 的同类样本 p95 约 4.03 ms，完整路径仍高于 2 ms 的初始目标。数据采自无头脚本，实战 GPU 帧时待测。 [受击预算专项](../client/tests/check_combat_effect_budget.gd)
- **百人短测与负载归因（PD-TEC-002、PD-TEC-003）。** 隔离环境三轮 100 个模拟客户端均完成入场，最高同一时刻在场 99。分散出生将同档观察到的其他身份峰值从 75 降到 48。新增逐客户端统计，区分连接读错误、精确回声和满员重叠。第三轮曾把 Windows 异步 I/O 尚未完成记作测试端提前退出，该次样本保留原始错误码。200／500 人及不同硬件渲染端长测未执行。 [负载客户端](../server/src/bin/load_client.rs) · [隔离编排](../tools/run_capacity_sample.py) · [百人短测](pixdog-quality/08-capacity-100-smoke.md) · [视图分发基线](pixdog-quality/09-distribution-baseline.md)

## 验证

- 发行包排除测试脚本和源工程，内含 361 个包条目。主场景和 60 个模型键能从最终包加载。
- 一键回归门通过 45／45 个检查步骤，含 43 项 Godot 检查、Rust 套件和 Python 基础契约。
- Windows 经 DevTools 进入原本地地图。2560×1440 实测引导与生命栏分开，F11 打开 960×540 窗口试用，验证超时自动恢复全屏及 Esc 取消。持续按键旅程、多个物理显示器和新人盲测仍待验证。 [1440p 实机引导](pixdog-quality/evidence/wave-9/live-guide-1440p.jpg) · [实机窗口试用](pixdog-quality/evidence/wave-9/live-window-preview.jpg)

DevTools 固定客户端已更新，SHA-256 `98284DA4998136EE185259E8244B7B0B7888CEE3BA98A94FB015AD51214D4F79`。
