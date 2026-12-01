# PixDog 第四批物资、背包与商店验收

2026-11-30 · Windows 开发构建 · 地图 `map_20260731_121503`

- **物资与搜取（PD-FLW-005、PD-HUD-015／016／017 的客户端反馈）。** 战场内的物资入账通知来自连续游戏快照的正增量，短时间内同类物资合并并共用一次提示音。入场库存、入店与退店建立基线。装备箱使用同一瞄准判断显示 F 提示和打开面板，等待确认时锁住重复拖放。装备转移核对来源版本和目的栏位或备用栏，普通堆叠显示服务器同步后的数量，箱子消失时提示已关闭或不可用。 [物资入账渲染样本](pixdog-quality/evidence/wave-4/fixture-resource-gains.png) · [等待](pixdog-quality/evidence/wave-4/fixture-loot-pending.png) · [确认](pixdog-quality/evidence/wave-4/fixture-loot-confirmed.png) · [版本冲突](pixdog-quality/evidence/wave-4/fixture-loot-conflict.png)
- **背包与切枪（PD-HUD-013）。** 背包与战斗快捷键共享切枪状态，目标栏等待时用琥珀色，当前武器继续标为已装备。权威栏位变化后更新图标、模型和弹药并播放一次确认音。空栏、拒绝与超时有明确反馈，关闭背包后仍可接收确认。 [等待样本](pixdog-quality/evidence/wave-4/fixture-bag-pending.png) · [实机确认](pixdog-quality/evidence/wave-4/live-bag-confirmed.jpg)
- **柜台与进出店（PD-FLW-006、PD-HUD-018／019／020）。** 柜台显示商品价格、可用条件、购买或合成动作和服务端回执。切换柜台或离店时继续匹配原交易，迟到回执用通用提示呈现。进店倒计时沿用服务端剩余时间，并显示中断、进入或返回结果。修正进出店状态先于角色坐标到达时重用另一侧坐标的问题，角色帧或随后运动快照同步后才切换场景并恢复输入。 [配方样本](pixdog-quality/evidence/wave-4/fixture-shop-craft.png) · [成交样本](pixdog-quality/evidence/wave-4/fixture-shop-confirmed.png) · [拒绝样本](pixdog-quality/evidence/wave-4/fixture-shop-rejected.png) · [进店前](pixdog-quality/evidence/wave-4/live-shop-before.jpg) · [倒计时](pixdog-quality/evidence/wave-4/live-shop-channel.jpg) · [已进入](pixdog-quality/evidence/wave-4/live-shop-entered.jpg) · [已回原位](pixdog-quality/evidence/wave-4/live-shop-return.jpg)

Godot 27 项、Rust 138 项和 Python 基础契约通过。用 DevTools 复验背包切枪、进店倒计时和退店返回原处。柜台成交、合成、多人同时取箱与物资入账以模拟快照和隔离渲染验收，真实多人交易和争抢仍待游玩复验。 [流程回归](../client/tests/check_item_feedback_flow.gd)

DevTools 的固定客户端已替换，SHA-256 `7F18D44B7C1ED746A3F37E08D6EE15A67957727BC59DA0ECA98EFEC63C2744FA`。验收期间沿用原开发服务。
