# PixDog 第五批战场 HUD 验收

2026-12-01 · Windows 开发构建 · 地图 `map_20260731_121503`

## 本批改动

- **准星与交互（PD-HUD-010、PD-HUD-015）。** 枪械、近战、炮台与交互使用容易区分的轮廓，医疗瞄准用独立配色。空弹匣、换弹和真实操作受限分别有标记。准星使用原瞄准投影及普通／重击标记，菜单、背包、建造轮盘和自由观察期间收起准星。打开装备箱、拆补给、施工和炮台提示使用对应按键标记，遇到占用或缺少补给显示原因。 [交互准星](pixdog-quality/evidence/wave-5/fixture-interact-reticle.png) · [换弹准星](pixdog-quality/evidence/wave-5/fixture-reload-reticle.png) · [按键提示](pixdog-quality/evidence/wave-5/fixture-world-action.png)
- **实体血条（PD-HUD-009）。** 活动受伤实体按实际准星位置、当前选择和距离排序，单帧最多绘制 7 条，最多对 18 个候选检查遮挡。躯干或条的锚点被墙体等现有场景遮挡时剔除，近邻条留出间距，伤害数字避让同一套投影矩形。伤后尾条停留约 75 ms，再用 240 ms 收缩。常规跟随镜头以左下角生命 HUD 显示本机血量。 [血条专项](../client/tests/check_health_bar_layout.gd) · [960×540 样本](pixdog-quality/evidence/wave-5/fixture-health-bars-960.png) · [1440×810 样本](pixdog-quality/evidence/wave-5/fixture-health-bars-1440.png)
- **罗盘与导航（PD-HUD-011）。** 减少罗盘数字密度，跨 359°／0° 平滑过渡。活动飞船有可用锚点且在屏外时显示方位与距离，距飞船 3 格内收起。移除开发演示飞行怪的大字号标记。 [屏外飞船样本](pixdog-quality/evidence/wave-5/fixture-ship-direction.png) · [后方飞船样本](pixdog-quality/evidence/wave-5/fixture-ship-behind.png)

## 验证

- Godot 31 项、Rust 138 项和 Python 基础契约通过。500 条模拟候选的两档单机样本中，集中排列绘制 6 条，分散排列绘制 7 条。模拟投影耗时均值 0.96–0.98 ms，真实场景遮挡检测分项均值 0.78–0.80 ms。高并发实战帧率待测。 [HUD 接线测试](../client/tests/check_battle_hud_state.gd) · [罗盘回归](../client/tests/check_direction_hud.gd)
- DevTools 实机验证肩后、第一人称、枪械切近战、装弹与暂停。最终构建有一次会话中断，从大厅选服重入后完成验证。屏外飞船标记与密集血条使用隔离 OpenGL 样本核对。 [枪械](pixdog-quality/evidence/wave-5/live-firearm.jpg) · [近战](pixdog-quality/evidence/wave-5/live-melee.jpg) · [换弹](pixdog-quality/evidence/wave-5/live-reload.jpg) · [最终版第一人称](pixdog-quality/evidence/wave-5/live-final-first-person.jpg) · [暂停](pixdog-quality/evidence/wave-5/live-pause.jpg)

DevTools 固定客户端已更新，SHA-256 `5F6284C3E74128D8C6F3C36F0CAF0930CA3B0F1DF1387F0CD7980227FA3BBC29`。
