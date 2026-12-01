# PixDog 第七批战斗反馈与多人视效验收

2026-12-01 · Windows 开发构建 · 地图 `map_20260731_121503`

## 本批改动

- **开火与拒绝反馈（PD-CMB-001）。** 扣动扳机时，已知全图停火、被压制、切枪待确认或换弹中的枪械收起枪口和后坐声画。停火的本地提示与服务器同原因提示合并。允许预测的枪械即时播放反馈，显示层最多暂记 8 次、每次等待 350 毫秒，后续弹匣快照收敛。最后一发尚未收到新快照时，重复扣扳机只提交原有请求，确认弹匣为空后才播放空膛音并显示换弹或耗尽提示。 [开火反馈回归](../client/tests/check_fire_feedback.gd)
- **命中边界与归属（PD-CMB-002）。** 已处理本机弹丸的最近 128 个完成记录在局内短暂丢帧或重送时去重。停火期间已在飞行的本机弹丸继续报告碰撞，客户端拦下预测命中的声音、准星和数字。已有可见对象的倒地通知和普通离开视野分别进入倒地动画与直接移除，夹具保留这条区别。现有协议提供可见弹丸、生命值和倒地状态，权威命中与击杀来源字段待确认。 [归属和重送回归](../client/tests/check_combat_source_contract.gd)
- **曳光和受击效果预算（PD-CMB-003）。** 远端曳光按可见范围的增量合并，普通快照没改动的位置继续显示，明确离开或全量重置时回收。最多同时保留 96 个曳光和 96 条插值轨迹，本机与近处优先。全场最多 16 个数字、24 组火花、12 处地面印记和 24 个受击材质。关联目标离开可见集合时，同次更新收起表现并回收；观察者的伤害数字沿用世界血条的实体遮挡判断。 [视效预算专项](../client/tests/check_combat_effect_budget.gd)
- **生命变化和弹药阅读（PD-HUD-002、PD-HUD-005）。** 同一生命上限下，连续存活快照的回血用浅绿 `#A8F3B1` 高亮新增条段并显示「生命 +N」。前 200 毫秒保持、随后 400 毫秒渐隐，220 毫秒内的连续增量合并。首次入场、换上限和复活直接显示当前生命。弹匣与备弹分列，区分「无备弹」「R 换弹」「弹药耗尽」，近战收起弹药数字。 [HUD 专项](../client/tests/check_player_vitals_ammo.gd) · [回血样本](pixdog-quality/evidence/wave-7/fixture-recovery-life.png) · [尚有弹匣但无备弹](pixdog-quality/evidence/wave-7/fixture-loaded-no-reserve.png) · [空弹匣可装填](pixdog-quality/evidence/wave-7/fixture-empty-mag.png) · [弹药耗尽](pixdog-quality/evidence/wave-7/fixture-ammo-drained.png)

## 验证

- Godot 39 项、Rust 138 项和 Python 基础契约通过。无头夹具连续送入 193 个曳光请求，节点与轨迹分别封顶 96，曳光更新 p95 约 0.77 ms。33 个目标在同帧密集受击的提交 p95 约 3.83 ms，高于该项 2 ms 初始目标。数据只覆盖本机脚本侧，不包含 GPU 渲染帧耗时。低画质专属上限、最低配置下十分钟多人帧时和双端可见范围矩阵仍待验收。 [视效预算专项](../client/tests/check_combat_effect_budget.gd)
- 最终 Windows 构建经 DevTools 连接原有本地房间。工程激光一发实测弹匣与备弹从 40／40 变为 39／40，同时显示免伤区命中无效。按 R 后先显示「换弹中」，权威更新变为 40／39；切到战术短刀后收起弹药。回血、最后一发重复输入和停火等特定边界用夹具核对。 [入场](pixdog-quality/evidence/wave-7/live-full-magazine.jpg) · [一发及免伤提示](pixdog-quality/evidence/wave-7/live-shot-immune-contact.jpg) · [换弹中](pixdog-quality/evidence/wave-7/live-reloading.jpg) · [换弹后](pixdog-quality/evidence/wave-7/live-reload-complete.jpg) · [近战](pixdog-quality/evidence/wave-7/live-melee.jpg)
- 目前开发服务的区域免伤门在活动实例存在时仍执行。活动进入自由混战后可能继续拦截区域内命中，需要按既有活动设计核对阶段边界并用双端实测确认。 [服务端区域判断](../server/src/dev_link.rs)

DevTools 固定客户端已更新，SHA-256 `A663CE9FA5E5967522922C4E885CA955B9FC8BC9AE5049CAE7EEDEF1EC49B7A7`。
