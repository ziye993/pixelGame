# PixDog 100 人容量短测

2026-12-01 · PD-TEC-002 · Windows 单机回环

修复短暂 Windows 读等待后的两轮结果见 [批次分发与百人复测](10-distribution-100.md)，两轮同时在场峰值均为 100。

## 同参数结果

100 个无头协议客户端使用固定 100×100 开发图 `map_20260731_121503`。每个 worker 的 16 秒预算包含 3 秒出生倒计时。连接坡度 35 ms，服务端运行 27 秒，未启用 bot。每场使用独立的临时存档、地图和本机回环端口。两轮都由同一服务端二进制完成，客户端分散版新增仅 QA 生效的出生规划和逐 worker 统计。 [小规模测量基线](07-capacity-smoke.md) · [编排工具](../../tools/run_capacity_sample.py)

- **行序出生，端口 54233。** 100 个身份均握手、入场、写入移动且至少收到一个精确输入回声。在线峰值 100，同时在场峰值 98。11,096／11,111 条精确回声，15 条输入无精确匹配，P50／P95／P99／最大 41／63／84／170 ms。0 拒绝、业务错误和无效帧，4 次传输错误。视图正文 411,396,065 字节，可信 AOI 观察到的其他身份峰值 75，1 次视图序号缺口。服务端共 1,619 tick，模拟 P50／P99／最大 0.1628／0.2553／0.4230 ms，整循环 0.9643／38.6891／48.9245 ms。模拟超预算 0，整循环 302 次超出 16.67 ms。 [聚合数据](evidence/capacity-smoke-100-move/summary.json) · [客户端原始记录](evidence/capacity-smoke-100-move/load.txt) · [服务端原始记录](evidence/capacity-smoke-100-move/server.txt)
- **分散出生，端口 50640。** 100 个身份均握手、入场、写入动作且收到精确回声，100 个出生格均不同，覆盖 x、y 各 6–93 格。在线峰值 100，同时在场峰值 99，100 人的累计重叠为 0 ms。11,149／11,188 条精确回声，39 条无精确匹配，P50／P95／P99／最大 41／63／64／171 ms。0 拒绝、业务错误和无效帧，2 次传输错误。视图正文 291,082,024 字节，较行序低约 29%。可信 AOI 其他身份峰值 48，1 次视图序号缺口。服务端共 1,619 tick，模拟 P50／P99／最大 0.1599／0.2765／1.4581 ms，整循环 0.4118／39.7707／40.7955 ms。模拟超预算 0，整循环超预算 298 次。 [含 100 个逐端记录的 JSON](evidence/capacity-smoke-100-spread/summary.json) · [客户端原始记录](evidence/capacity-smoke-100-spread/load.txt) · [服务端原始记录](evidence/capacity-smoke-100-spread/server.txt)

分散同参轮有两个客户端提前结束。worker 83 在场 1,095 ms 后读取到 `ConnectionReset`，11 条输入中 10 条有精确回声。worker 61 在场 11,788 ms 后读取到 Rust 归入 `Uncategorized` 的传输错误，110 条输入中 109 条有精确回声。两个身份都已确认入场，因而这两次退出与无效出生无关。现有服务端日志未记录对应套接字关闭的内部触发点，分类停在客户端实际观察到的读取结果。 [逐端记录](evidence/capacity-smoke-100-spread/summary.json)

## 缩短进场坡度后的复测

分散模式改为每 worker 15 秒、连接坡度 12 ms，服务运行 24 秒，端口 52499。100 人均入场并各有精确回声，同时在场峰值仍为 99，100 人重叠 0 ms。10,722／10,785 条精确回声，63 条无精确匹配，P50／P95／P99／最大为 41／64／149／214 ms。1 次传输错误、0 拒绝、业务错误与无效帧。客户端累计收到 252,551,003 字节 JSON 正文，可信 AOI 其他身份峰值 48，1 次视图序号缺口。服务 1,439 tick，模拟 P50／P99／最大 0.1611／0.3133／0.6359 ms，整循环 0.2464／42.0192／56.1356 ms。模拟超预算 0，整循环超预算 222 次。 [逐端数据](evidence/capacity-smoke-100-spread-ramp12/summary.json) · [客户端原始记录](evidence/capacity-smoke-100-spread-ramp12/load.txt) · [服务端原始记录](evidence/capacity-smoke-100-spread-ramp12/server.txt)

唯一提前结束的是 worker 14。在场 801 ms，8 条输入均已精确回显，随后读取返回 Windows 原生错误 997（`WSA_IO_PENDING`）。Windows 将 997 定义为重叠 I/O 仍在进行，本轮压测读取器把这一返回走终止分支。这个记录定位了本轮 QA 提前结束的路径，服务端是否同步关闭、其他轮的连接重置是否同源仍待确认。重测前应先用注入该状态的 QA 夹具验证短暂等待会保留半帧，且真实重置仍会终止。 [逐端数据](evidence/capacity-smoke-100-spread-ramp12/summary.json) · [Windows Socket 错误定义](https://learn.microsoft.com/en-us/windows/win32/winsock/windows-sockets-error-codes-2)

## 采样与复现

分散规划按测试人数对地面分区，优先从各区依次取离中心近的格，过滤现有视图公开的商店占地与物件格，同一轮的 worker 共用计划。出生仍逐个发送原有选择指令，并由服务端照常验证或拒绝。新日志逐端给出出生格、入场、在场时长、写入和精确回声计数、退出原因与传输错误，便于区分出生与连接问题。 [压测客户端源](../../server/src/bin/load_client.rs)

```powershell
$qaTarget = Join-Path ([System.IO.Path]::GetTempPath()) ('pixdog-capacity-target-' + [guid]::NewGuid().ToString('N'))
cargo build --release --locked --offline --manifest-path win/server/Cargo.toml --bin dev-server --bin load-client --target-dir $qaTarget
cargo test --release --locked --offline --manifest-path win/server/Cargo.toml --bin load-client --target-dir $qaTarget
python win/tools/run_capacity_sample.py --bin-dir (Join-Path $qaTarget release) --output win/run/capacity-100-row --clients 100 --seconds 16 --mode move --stagger-ms 35
python win/tools/run_capacity_sample.py --bin-dir (Join-Path $qaTarget release) --output win/run/capacity-100-spread --clients 100 --seconds 16 --mode move --stagger-ms 35 --spawn-layout spread
python win/tools/run_capacity_sample.py --bin-dir (Join-Path $qaTarget release) --output win/run/capacity-100-ramp12 --clients 100 --seconds 15 --mode move --stagger-ms 12 --spawn-layout spread
```

早期行序数据来自增加逐端输出前的客户端。三个样本的负载程序与服务端均共享本机 CPU。服务端记录模拟和整循环两组时间，当前未分别采集进程 CPU、内存和队列延迟。客户端精确回声与在场重叠使用同一负载进程的单调时钟，由客户端收到服务端快照时推进。整数毫秒、轮询节奏及输出快照时间会影响统计。

## 后续档位

当前百人三轮整循环 P99 均超过 38 ms，整循环超预算约 15%–19%。同机继续放大可能干扰桌面、渲染验证和所有测量的时间基线。本轮没有执行 200／500 人。下一档排期参数为 `--clients 200 --seconds 16 --mode move --stagger-ms 20 --spawn-layout spread`，使用独立负载机或专用本机窗口，先建立 100 人共同在场的可重复基线。下一档还需同时采集每秒真实入场、在场和有效动作及 CPU、工作集和带宽曲线。集中组应另配经实际规则确认的合法位置方案，再接 20 分钟回归与至少 5 分钟连续交战。两台实画客户端的帧时及实际可见数量需要单独取证。 [完整容量验收](04-world-flow-technical.md#pd-tec-002--500-实际参与者的有效容量试验) · [分发路径与建议](09-distribution-baseline.md)
