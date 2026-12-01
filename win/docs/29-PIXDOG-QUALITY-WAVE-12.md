# PixDog 第十二批战场可读性与换枪过渡验收

2026-12-01 · Windows 开发客户端 · 地图 `map_20260731_121503`

## 本批改动

- **高亮战场上的通用提示（PD-HUD-039）。** 通知与商店引导使用 86% 深靛底，留出 12×7 像素文字内距。通知优先放在上中，活动横幅、准星、安全状态、生命、装备或方向目标占位时改用侧翼。世界交互提示可用时，底部商店指引让位。OpenGL 夹具以白底、水面、霓虹、暗部、枪火和阶段峰值分组，覆盖 960×320 至 3440×1440。34 个可见文字面最低实测 6.897∶1，三类提示合计遮挡最多约 8.8%。取样使用现有画面加受控光层，真实多人连战矩阵仍待验。 [位置专项](../client/tests/check_hud_readability.gd) · [白底窄窗](pixdog-quality/evidence/wave-12/fixture-01-white-960x320-peak.png) · [枪火与世界交互](pixdog-quality/evidence/wave-12/fixture-05-firing-960x540-peak.png) · [像素取样](pixdog-quality/evidence/wave-12/fixture-hud-readability-metrics.csv)
- **压制、停火及保护状态（PD-HUD-037）。** 生命栏上方以文字和轮廓符号持续显示机器狗压制、全局停火、飞船保护区和临时保护。临时保护只按自身快照截止时间倒计，精确到期后消失。保护区按服务端接受位置和闭区间判断，展示「玩家伤害受限」，守护者免于这条提示。压制解除显示一次约 1 秒。弹窗、阵亡、脱离战场及断线收起状态，缩短横屏给生命栏让位，降低闪光时保持静态边框。原命令拒绝仍可显示，已有持续状态的相同重复拒绝归入该状态。 [状态来源与布局专项](../client/tests/check_combat_conditions.gd) · [亮底夹具](pixdog-quality/evidence/wave-12/fixture-conditions-960x540.png)
- **换枪确认、收枪与举枪（PD-CMB-011）。** 确认装备变化后，70 毫秒收旧枪、128 毫秒举新枪，长枪、侧臂和双手工程锤各用对应偏移。只移动渲染代理，实际挂点、弹道和开火／换弹时机继续按已确认装备生效。等待、空栏、拒绝和重复快照不播放，连续确认直接收束到最终武器。离线 50 组覆盖确认、快速切换和因射击、改视角或近战而中断。真实多人连按与交易换装矩阵待验。 [过渡与挂点专项](../client/tests/check_weapon_mount_transition.gd) · [第一人称 111 ms](pixdog-quality/evidence/wave-12/fixture-swap-111ms.png) · [肩后 85 ms](pixdog-quality/evidence/wave-12/fixture-shoulder-085ms.png)
- **夜景材质及危险轮廓（PD-WLD-002）。** 草地及路面转为低饱和灰绿、灰蓝，桥面暖木降低亮度，墙帽与墙体拉开层次，水面削弱蓝白高光。保留 0.88 曝光、地形几何及已有危险形状和颜色。固定机位 OpenGL 对照由 25.43% 到 3.06% 的中心区高亮比例改善，火圈暖色亮度 P95 维持 197.2。960×540 低设置可辨桥口、墙帽、火圈和建造线。多机位和玩家盲测仍待完成。 [参数、前后对照及可复现样本](pixdog-quality/12-night-exposure.md)

## 验证

- 52 项完整回归全部通过。Windows 成品 369 项包记录、143 项资产核对、60 个索引模型可加载。DevTools 成品 SHA-256 `72AD5600B8774D7FAD3EF161AAB92F13BA92D1023DAC9F8990356E3C869BB4C8`。
- 固定地图 2560×1440 实机复核了新地表、水面及初次进入时并列的飞船保护区、首局提示、生命栏。使用原键位先切到 3 号战术短刀，再回 1 号工程激光枪，服务器确认后武器图标、名称、弹药显示一致。固定开发服务仍为原监听进程。 [保护区实机](pixdog-quality/evidence/wave-12/live-spawn-and-safe-zone.jpg) · [3 号战术短刀](pixdog-quality/evidence/wave-12/live-switch-slot-3.jpg) · [1 号工程激光枪](pixdog-quality/evidence/wave-12/live-switch-slot-1.jpg)
