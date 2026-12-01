# PixDog 第八批同步恢复、活动界面与音频验收

2026-12-01 · Windows 开发构建 · 地图 `map_20260731_121503`

## 本批改动

- **战场同步停顿（PD-FLW-002、PD-HUD-040）。** TCP 仍在线时，以客户端接收并应用的新战场快照计时。连续 2 秒无新快照，在右上显示「战场同步延迟」，暂停战斗输入并结束持有的操作，玩家仍可按 Esc 打开菜单。旧序号重复到达时保留提示，收到更新的快照后在原连接上恢复。连续 6 秒无新快照进入已有自动重连流程。延迟读数来自快照间隔。 [回环验证](../client/tests/check_reconnect_flow.gd) · [同步提示样本](pixdog-quality/evidence/wave-8/fixture-network-delay.png)
- **飞船服务、职业和建造（PD-HUD-021、PD-HUD-022、PD-HUD-026）。** 飞船面板按职业和当前阶段选择操作，职业装备和服务说明分区。当前职业由快照确认，冷却及资源不足有原因。开发场景中先打开飞船面板再按 F3，可切到独立「开发」标签。关闭按钮固定，列表独立滚动，战场商店引导在面板打开时收起。建造轮盘显示补给成本和锁定条件，锁定扇区保留已有选择，中心、外圈和扇区间隙可取消。 [面板回归](../client/tests/check_activity_controls.gd) · [矮窗口医疗](pixdog-quality/evidence/wave-8/fixture-02-medic-960x320.png) · [超宽开发页](pixdog-quality/evidence/wave-8/fixture-03-developer-3440x1440.png) · [锁定轮盘](pixdog-quality/evidence/wave-8/fixture-04-wheel-locked-960x540.png) · [可用轮盘](pixdog-quality/evidence/wave-8/fixture-05-wheel-available-960x540.png)
- **武器音型和声部（PD-AUD-002、PD-AUD-003、PD-AUD-004、PD-AUD-005）。** 手持武器及炮台使用 14 种 48 kHz 合成音型，每种 3 个变体。高频同类声部在 48 毫秒内合并，受伤和告警有专用声部，活动告警期间枪声最多降低 3.5 dB 随后还原。怪物接触声以 15 米为上限，沿用可见目标和场景遮挡。WASAPI 夹具保留 22／22 发 10 Hz 枪声，2.58 秒混音真峰值为 −5.8 dBTP，检查 3 到 12 米左右声像、衰减和被拒绝声源输出。实际多人混音、真人盲听和权威击杀音仍待验收。 [音频回归](../client/tests/check_tactical_audio.gd) · [枪族干声](pixdog-quality/evidence/wave-8/fixture-firearm-families.wav) · [混音压力音轨](pixdog-quality/evidence/wave-8/fixture-combat-master.wav)
- **Windows 导出与权属台账（PD-TEC-001、PD-TEC-004、PD-TEC-005）。** Windows 包排除测试脚本和未被运行时引用的 Blender 工程，当前包读取到 357 项，索引中的 60 个模型都能从成品包实例化。22 个 Kenney 源文件与作者发布的 CC0 压缩包逐字节一致。两份洁净目录构建的内容路径一致，68 个序列化场景的字节差异来自 Godot 生成的节点 ID。Tripo、士兵动画、市集和大厅素材权属需要项目证据。正式入口、两台独立洁净 Windows 设备和 Steam 包仍待验收。 [Windows 发行专项](pixdog-quality/06-windows-release-audit.md)
- **回归与容量测量工具（PD-TEC-002、PD-TEC-003、PD-TEC-006）。** 新的一键回归门运行基线契约、Rust 套件和全部 Godot 检查，保存可检索的失败及耗时。负载客户端改用分块读取和单次解码，追加唯一入场、观测并发、AOI 可见集合以及仅接受相同序号的输入回声。12 人隔离移动试跑全部入场，780 次输入写入均观察到精确回声。8 人隔离攻击试跑全部入场，服务端收尾记录 4 人存活及 4 人回到选点。100／200／500 人长局及真人渲染端分档仍待验证。 [一键回归](../tests/check_quality.py) · [负载工具](../server/src/bin/load_client.rs) · [容量小档证据](pixdog-quality/07-capacity-smoke.md)

## 验证

- 最终源码执行 `py -3 win/tests/check_quality.py --runs 3`，连续三轮通过 129／129 个检查步骤。每轮包括 41 项 Godot 检查、Rust 套件和 Python 基础契约。Rust 包含 138 项游戏相关测试以及 6 项负载工具专项。
- Windows 实机通过 DevTools 进入原本地地图，复核飞船服务、职业标签、开发命令可达性和正常开火。关闭面板后工程激光的弹匣从 40 更新为 39。同步延迟使用真实回环 TCP 验证，画面样本通过隔离 OpenGL 渲染。服务重启时的活动续接、结算去重和真实弱网多人场次仍待验证。 [飞船服务](pixdog-quality/evidence/wave-8/live-ship-service.jpg) · [职业页](pixdog-quality/evidence/wave-8/live-professions.jpg) · [关闭面板后开火](pixdog-quality/evidence/wave-8/live-combat-after-panel.jpg)

DevTools 固定客户端已更新，SHA-256 `3D394F4AA6BB59AB2C645F119118548A6E098CDF38BC8D53D8D621BDFE834DD7`。
