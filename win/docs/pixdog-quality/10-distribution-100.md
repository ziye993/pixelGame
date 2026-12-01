# PixDog 批次分发与百人复测

2026-12-01 · PD-TEC-010／PD-TEC-002 · Windows 单机回环

同批共同字段的实现、逐字节等义验证和后续百人对照见 [共同字段复用附录](11-snapshot-sharing-100.md)。

## 实现

- **批次分发。** 多条视图共用按身份建立的接收队列索引。每个身份的队列仍按原登记顺序处理，逐条按已有广播顺序尝试发送。满队列继续返回原来的全量重同步通知，断开队列按既有流程忽略。单视角的即时回包继续直接匹配该身份的全部连接。回归覆盖同身份双连接、顺序、满队列通知、缺席身份和断开队列。 [分发实现](../../server/src/dev_link.rs)
- **Windows 压测读取。** Winsock 997 只在读取侧进入受限等待，保留已收到的半帧。等待期间暂停写入新的压测动作，读到数据后继续。250 ms 内持续无进展会记为超时，连接重置立即终止。两个夹具分别覆盖半帧后的恢复、等待上限和真实重置。 [压测读取](../../server/src/bin/load_client.rs) · [Winsock 错误定义](https://learn.microsoft.com/en-us/windows/win32/winsock/windows-sockets-error-codes-2)
- **分项计时。** `--distribution-metrics` 记录有接收连接时的周期性发布、逐视角补写和批次入队耗时，输出 P50／P99／最大、视图条目数和周期性满队列通知数。整循环沿用已有计时边界，入队统计在锁外独立取得。单个命令即时确认、真实套接字写入、活动推进及客户端渲染需要独立取样。 [隔离编排](../../tools/run_capacity_sample.py) · [此前计时边界](09-distribution-baseline.md)

## 实测结果

两轮均为 100 个无头移动客户端，固定 100×100 开发图，无 bot，分散出生。每 worker 15 秒，连接坡度 12 ms，服务限时 24 秒。两轮使用相同的压测客户端和采样代码，先运行线性查找，再运行批次索引。两轮均有 100 个身份入场、写入动作并收到至少一次精确回声，服务端均写出 1,439 tick、100 个玩家的检查点。测试在独立的回环端口、临时存档和 Release 二进制上完成。

- **线性查找，端口 65469。** 同时在场峰值 100，满员累计重叠 9.707 秒。10,884／10,922 条精确回声，P50／P95／P99／最大为 41／64／149／213 ms。发生 3 次原生读等待，0 次传输终止。客户端收到 267,167,957 字节正文。525 个周期样本发出 41,027 条视图，满队列通知 56 次。 [结构化证据](evidence/distribution-100-linear/summary.json) · [客户端记录](evidence/distribution-100-linear/load.txt) · [服务端记录](evidence/distribution-100-linear/server.txt)
- **批次索引，端口 49209。** 同时在场峰值 100，满员累计重叠 9.506 秒。10,831／10,867 条精确回声，P50／P95／P99／最大为 41／63／84／171 ms。发生 1 次原生读等待，0 次传输终止。客户端收到 253,307,742 字节正文。494 个周期样本发出 38,907 条视图，满队列通知 48 次。 [结构化证据](evidence/distribution-100-indexed/summary.json) · [客户端记录](evidence/distribution-100-indexed/load.txt) · [服务端记录](evidence/distribution-100-indexed/server.txt)

两个样本中经历 997 的 worker 均运行至原计划时限。百人重叠来自客户端分别观察到的在场区间，时长包含两端收包调度影响。分项样本量不同，单轮精确回声和满队列差异还需重复对照。

## 服务端耗时

- **周期性入队。** 从线性到索引，P50 由 85.3 降到 74.7 μs，P99 由 263.9 降到 200.2 μs，本轮分别约降 12% 和 24%。最大值由 348.1 增至 459.4 μs。
- **周期性发布与补写。** 发布 P99 为 32.269／34.218 ms，补写 P99 为 8.741／8.489 ms。索引轮整循环 P99 为 42.214 ms，线性轮为 39.886 ms。超 16.67 ms 的循环次数分别为 219／1,439 和 238／1,439。两轮纯模拟 P99 为 0.2515／0.2479 ms，均没有模拟步骤超预算。本轮索引收益集中在入队阶段，发布仍是优先定位的阶段。
- **独立入队测量。** 用同一组容量 1 的进程内队列交替运行两种查找，各取 200 个 4 KiB 消息批次并逐队列核对一份。100 个收件者的线性／索引 P50 为 39.2／10.4 μs，P99 为 98.5／60.5 μs。200 个收件者的 P50 为 133.1／26.1 μs，P99 为 262.1／151.0 μs。该测量仅覆盖收件者定位和入队。 [原始计时](evidence/distribution-recipient-bench.txt)

## 复现与后续门槛

在同一 Windows 主机准备带同一套阶段采样的线性基准和当前索引二进制，分别与同一个 `load-client.exe` 放入两个目录。每组创建新的输出目录，顺序运行编排。临时端口、进程时长、二进制 SHA-256 和各分项包含在结构化证据中。

```powershell
python win/tools/run_capacity_sample.py --bin-dir $linearBuild --output win/run/distribution-linear --clients 100 --mode move --seconds 15 --stagger-ms 12 --spawn-layout spread --distribution-metrics
python win/tools/run_capacity_sample.py --bin-dir $indexedBuild --output win/run/distribution-indexed --clients 100 --mode move --seconds 15 --stagger-ms 12 --spawn-layout spread --distribution-metrics
cargo test --release --locked --offline --manifest-path win/server/Cargo.toml --lib dev_link::tests::measure_batch_recipient_lookup -- --ignored --exact --nocapture
```

下一模块内测试应把 `publish` 分成运动／地形输入更新、各视角可见集合、差量和核心编码，再按同场全量占比和队列拥塞补写数据。200 个真实 worker 的档位应在专用环境接力，百人本机两轮已超预算且仍有满发送队列。准备的 200 档为 `--clients 200 --mode move --seconds 16 --stagger-ms 20 --spawn-layout spread --distribution-metrics`。本轮完成的是百人短时共同在线与下发诊断，正式容量需要持续交火、慢读与实画。 [原容量验收](04-world-flow-technical.md#pd-tec-002--500-实际参与者的有效容量试验)

## 逐视角补写的下一步验证

目前每视角先解析一次核心 JSON，再写共用与私有字段后重新编码。低风险试验可以先把同批 `shops` 和可选 `ActivityView` 转换一次，再按原有字段规则写入各视角。用 `Value` 克隆会保留深复制成本，分项分别测量转换、克隆和最终编码。单视角命令回包可保留现有直接路径。 [补写路径](../../server/src/dev_link.rs#L661)

资源格和待引爆物只在既有 `show_world_without_fog` 返回真的观察者间共用，其条件是无雾、身份存在且在店外，也覆盖店外选点阶段。其他视角仍分别按服务器视线计算。保留每个角色私有的商店交互、拾取盒、输入确认、库存与自有弹，仅补写原视图已包含的角色。源视图的 `cells` 是格 ID，补写后是对象数组，应继续按单键替换。 [资源可见规则](../../server/src/slice.rs#L2704) · [核心视图字段](../../server/src/interest.rs#L399)

快照夹具用同一批输入比较现有与拟优化输出的解码值，覆盖有雾遮挡、室内外、选点者、活动有无、玩家私有回执及全量转差量。同时计核心解析、共用字段转换和最终编码，百人复测沿用同一客户端、地图和采样设置。
