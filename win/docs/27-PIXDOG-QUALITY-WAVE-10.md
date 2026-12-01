# PixDog 第十批键位、材质落点与百人分发验收

2026-12-01 · Windows 开发客户端 · 地图 `map_20260731_121503`

## 本批改动

- **七项键位重绑（PD-UI-022、PD-FLW-014）。** 四方向移动、交互、背包和换弹／建造旋转可改，方向键仍是移动备用。捕获以物理键匹配，并显示操作系统布局对应的键帽。已占用的可编辑键需确认交换，固定动作键显示对应占用原因。Esc、超时和失焦可取消，捕获键要释放才重新进入游戏输入。装备箱、商店、活动面板、建造旋转、换弹提示及首局引导即时使用新键帽。现有守护者与武器数字键延续原命令。其他动作的重绑和完整输入矩阵仍待完成。 [键位专项](../client/tests/check_key_bindings.gd) · [真实游戏输入回归](../client/tests/check_world_modal_input.gd) · [捕获](pixdog-quality/evidence/wave-10/fixture-02-capture-960x320.png) · [保留用途](pixdog-quality/evidence/wave-10/fixture-03-reserved-960x320.png) · [交换确认](pixdog-quality/evidence/wave-10/fixture-04-swap-960x320.png)
- **地表和掩体命中（PD-CMB-006）。** 抛射体本地碰撞留下仅供表现使用的三维接触点、法线和材质。石、木、铁及软地在接触点播不同粒子，观察者可见性与场景遮挡继续限制显示。每次画面最多选择 4 个地表接触，使用同一个 24 组火花池，人物受击优先。射程结束时没有接触粒子，场景碰撞不触发伤害数字、击中准星或人物命中提示。原有请求结构、伤害和碰撞规则按专项对照保持一致。真实玩家对各材质的盲辨仍待测试。 [三维与语义专项](../client/tests/check_material_contacts.gd) · [触发帧](pixdog-quality/evidence/wave-10/fixture-material-f00.png) · [后续帧](pixdog-quality/evidence/wave-10/fixture-material-f03.png) · [衰减帧](pixdog-quality/evidence/wave-10/fixture-material-f07.png)
- **分发队列与百人重测（PD-TEC-002、PD-TEC-003、PD-TEC-010）。** 成批发布时按身份索引收件队列，保留同一身份多路队列、入队顺序和原有背压处理。负载客户端将 Windows 异步读取尚未完成作为有界等待，半帧继续保留。相同客户端的两轮隔离回环均观察到 100 人同时在场，索引轮保持满员约 9.51 秒，传输终止为零。该次入队 p99 从 263.9 降至 200.2 微秒，整循环 p99 为 42.21 毫秒，仍高于 16.67 毫秒目标。200／500 个网络客户端及真实渲染端容量未验证。 [容量复测与原始记录](pixdog-quality/10-distribution-100.md)
- **偏好隔离（PD-TEC-006）。** 一键回归通过独立临时用户目录运行 Godot，避免受日常窗口、键位或引导偏好影响。 [回归入口](../tests/check_quality.py)

## 验证

- 47 项回归全部通过。Windows 成品包含 363 项资源，其中 143 项纳入资源台账，主场景和 60 个索引模型可从成品加载。DevTools 客户端 SHA-256 `48052111213EBC787673E9CC700A4EC7B02A457ABA1376962A0CB43766ECABDE`。容量测试使用隔离进程，固定开发服务仍运行于原来的监听进程。
- Windows 实机捕获曾将 F11/F 的扫描码解读为 Pause。键位采集增加逻辑键和标准化物理键的双重检查，只有异常扫描码才使用现有键盘布局，并保留真实 Pause 的占用规则。实机恢复验证时的默认 F，最终成品验证 F11 在采集态显示占用原因、未触发窗口试用，退出后 F 正常打开飞船服务。 [键位页](pixdog-quality/evidence/wave-10/live-keybindings.jpg) · [F11 告知](pixdog-quality/evidence/wave-10/live-reserved-f11.jpg) · [F 开服务](pixdog-quality/evidence/wave-10/live-f-interaction.jpg) · [Windows 输入样本](pixdog-quality/evidence/wave-10/fixture-windows-key-metadata.txt)
