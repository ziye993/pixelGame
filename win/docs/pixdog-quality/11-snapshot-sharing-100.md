# PixDog 快照共同字段复用与百人对照

2026-12-01 · PD-TEC-010／PD-TEC-002 · Windows 单机回环

## 实现和等义验证

同批多视角只编码一次已有 `shops` 和可选 `activity`。室外资源格和待引爆物延续服务器原先的无雾、角色存在、未进店判定。符合该判定的视角共用该批的预编码值，其他视角分别计算。采用现有 serde_json 的 RawValue 特性嵌入已验证的 JSON，继续按原有键顺序输出。单视角即时包沿用直接编码。视角的私有状态、输入回声、可见角色和事件序列照原字段生成。 [补写实现](../../server/src/dev_link.rs#L664) · [资源授权判定](../../server/src/slice.rs#L2704)

两项等义回归逐字节比较直接和复用两套输出。实际场景包括有雾和无雾、店内及店外选点、不可见角色、活动有无、每端不同的余额和输入回声、全量及差量。边界夹具覆盖坏根节点、原数组的单键替换与无新活动时保留原字段。 [等义测试](../../server/src/dev_link.rs)

## 相同客户端的百人对照

两轮使用同一压测二进制，100 个无头移动客户端各 15 秒，12 ms 连接坡度，固定 100×100 图，分散出生，无 bot，服务限时 24 秒。服务端依次运行直接编码和同批复用版，各用主动分配的独立回环端口与临时存档。两组均完成 1,439 个服务 tick，结束检查点均有 100 个玩家。原始日志和两边二进制 SHA-256 随样本归档。 [复现工具](../../tools/run_capacity_sample.py)

- **直接编码，端口 49947。** 100 人入场、发送动作并各有精确回声，满员同时在场累计 9.531 秒。10,822／10,888 条精确回声，P50／P95／P99／最大为 41／63／148／173 ms。2 次短暂读等待、0 次传输终止，0 无效帧。492 个周期采样，39,066 条视图，44 次周期性满队列通知，客户端记录 3 次视图序号缺口。 [结构化证据](evidence/stamp-100-original/summary.json) · [客户端日志](evidence/stamp-100-original/load.txt) · [服务端日志](evidence/stamp-100-original/server.txt)
- **同批复用，端口 50135。** 100 人入场、发送动作并各有精确回声，满员累计 9.775 秒。10,917／10,951 条精确回声，P50／P95／P99／最大为 41／63／127／212 ms。0 次传输终止、0 无效帧。529 个周期采样，41,502 条视图，66 次周期性满队列通知，客户端记录 1 次视图序号缺口。 [结构化证据](evidence/stamp-100-shared/summary.json) · [客户端日志](evidence/stamp-100-shared/load.txt) · [服务端日志](evidence/stamp-100-shared/server.txt)

## 服务端耗时

- **逐视角补写。** P50 从 4.1733 ms 降到 1.0187 ms，约降 75.6%。P99 从 8.4941 ms 降到 4.3913 ms，约降 48.3%。最大值 8.9047 ms → 5.1690 ms。
- **发布和整循环。** 发布 P99 为 33.7118 ms → 34.5369 ms，周期入队 P99 两轮均为 0.2769 ms。整循环 P99 为 41.9381 ms → 38.2411 ms，超 16.67 ms 的循环次数为 226 → 235。模拟 P99 为 0.2881 ms → 0.2711 ms，模拟超限均为 0。
- **解释范围。** 每组各一轮，周期快照数、满队列次数和回声尾部均随并发调度变化。证据支持把补写耗时的单次对照和整循环独立报告。当前口径计周期发布与补写，活动推进、命令即时回包、客户端解码和帧渲染另有测量边界。 [计时口径](09-distribution-baseline.md)

## 复现及下一档

把两份 Release 的 `dev-server.exe` 分别与同一个 `load-client.exe` 放入两个临时目录，新建输出路径后顺序运行。编排约束所有会话在本机回环并创建全新临时存档。

```powershell
python win/tools/run_capacity_sample.py --bin-dir $directBuild --output win/run/stamp-direct --clients 100 --mode move --seconds 15 --stagger-ms 12 --spawn-layout spread --distribution-metrics
python win/tools/run_capacity_sample.py --bin-dir $sharedBuild --output win/run/stamp-shared --clients 100 --mode move --seconds 15 --stagger-ms 12 --spawn-layout spread --distribution-metrics
```

百人整循环 P99 仍超过设计预算，200 和 500 人网络档未执行。下一轮先给周期发布增加地形和动态兴趣输入、各视角集合、差量和核心 JSON 四段采样，结合每六 tick 的地形路径与运动路径定位尾延迟。准备好的 200 参数继续沿用第十批，正式容量还需在持续交火、混合慢读和两档实画中完成。 [第十批分发基线及 200 参数](10-distribution-100.md) · [原验收门槛](04-world-flow-technical.md#pd-tec-010--活动复制视图分发和慢连接背压)
