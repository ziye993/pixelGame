# PixDog 第六批断线恢复与输入验收

2026-12-01 · Windows 开发构建 · 地图 `map_20260731_121503`

## 本批改动

- **断线恢复与入场等待（PD-FLW-002、PD-HUD-040、PD-UI-004）。** 开发版旧恢复路径重复发送快速出生请求，服务端会重新初始化在线角色。已入场的会话现在使用原凭据、原地图恢复，并等待含本机角色的快照再恢复操作。首次全量快照中暂找不到本机角色时继续等待。可恢复的连接错误按 0.5、1、2、4 秒间隔尝试，界面显示重试轮次并允许取消。四次耗尽后可手动重试或返回大厅。同一角色仍存活时提示「已恢复原角色」，其他有效重连结果显示「已重新连接」。 [连接实现](../client/connection/dev_link.gd) · [恢复流程](../client/main.gd) · [取消重连画面样本](pixdog-quality/evidence/wave-6/fixture-recovery-cancel.png)
- **模态输入与鼠标捕获（PD-UI-024）。** 打开暂停、背包、装备箱、活动面板或建造轮盘，窗口失焦和切换全屏时，取消进行中的攻防与交互手势。延迟回调会校验手势是否仍有效，阻止已中断的近战继续发出攻击请求。建造轮盘和商店按自身状态优先处理关闭按键。恢复第一人称捕获所用的鼠标点击只用于捕获。 [输入回归](../client/tests/check_world_modal_input.gd)
- **战斗提示队列（PD-HUD-006）。** 最多显示两条并保留六条，可处理的阻塞提示以琥珀色优先显示 2.5 秒，普通提示显示 1.2 秒。750 毫秒内的重复提示去重，排队等待最多 3 秒，掉线或换局清空。装弹及商店的连续状态复用同类提示位置。 [队列回归](../client/tests/check_action_notice_queue.gd) · [双优先级画面样本](pixdog-quality/evidence/wave-6/fixture-notice-priority.png) · [实机满弹匣](pixdog-quality/evidence/wave-6/live-reload-full.jpg)
- **设置与商店安全区（PD-UI-018）。** 设置在矮窗口把音量和震动选项放进独立滚动区，底部返回操作常驻。Tab 与方向键导航留在当前菜单层，退回时焦点回到原入口，选项随焦点滚动。商店预留 16 像素边距，卡片操作按钮最小高度 36 像素。 [布局回归](../client/tests/check_menu_safe_layout.gd) · [960×320 样本](pixdog-quality/evidence/wave-6/fixture-settings-960x320.png) · [960×540 样本](pixdog-quality/evidence/wave-6/fixture-settings-960x540.png) · [3440×1440 样本](pixdog-quality/evidence/wave-6/fixture-settings-3440x1440.png) · [实机设置](pixdog-quality/evidence/wave-6/live-settings.jpg) · [实机键盘导航](pixdog-quality/evidence/wave-6/live-settings-keyboard.jpg)

## 验证

- Godot 35 项、Rust 138 项和 Python 基础检查通过。Godot 模态专项覆盖 30 组输入序列。本机 TCP 测试由模拟服务端强制断开连接，核对原凭据、快速出生参数、恢复前的操作门禁、角色位置与生命、第一人称状态、成功提示和取消后的无重试。 [重连流程测试](../client/tests/check_reconnect_flow.gd)
- DevTools 固定入口启动最终 Windows 构建，使用原本地服务完成入场、满弹匣按键反馈、暂停菜单、设置和 Tab 导航。矮窗、超宽、双优先级提示和取消重连画面来自隔离 OpenGL 样本。真实弱网、双端重连及 Windows 多档 DPI 仍待实测。

DevTools 固定客户端已更新，SHA-256 `20D6E2C29A591FE338C5E66AEAC648B6B665BCDC421654087AC9646750DF5BC0`。
