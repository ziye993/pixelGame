# PixDog 容量测量试跑

2026-12-01 · PD-TEC-002 · Windows 单机回环 · 开发协议

另有三轮 [100 人短测](08-capacity-100-smoke.md)，新增分散出生、逐客户端追踪及满员重叠时间。

## 实测结果

两轮均使用正式项目中的 100×100 开发图 `map_20260731_121503`，无 bot，每 worker 预算 10 秒，含初次出生等待，连接相邻 worker 间隔 30 ms。服务总时限均为 18 秒。程序从单独的临时 Cargo 目录以 Release、锁文件模式构建，编排使用空临时会话目录、自动分配的 IPv4 回环端口。客户端和服务进程正常退出，服务都写出检查点，服务端模拟与循环的超预算计数均为 0。 [编排工具](../../tools/run_capacity_sample.py) · [开发压测协议](../../server/src/bin/load_client.rs)

- **12 人移动，端口 57858。** 12 个唯一身份握手、入场、写入动作且收到精确输入回声，在线与在场峰值均为 12。客户端最后观测到 12 个 Alive。发出并精确回显 780／780 个输入序号，P50／P95／P99／最大均为 20 ms，0 拒绝、无效帧、传输错误、worker 错误。所有 12 个观察者的可信 AOI 样本均含 11 个其他身份，0 视图顺序缺口。7,972 条视图合计收到 36,547,240 字节 JSON 负载。结束检查点 1,079 tick、12 个客户端角色。服务端模拟 P50／P99／最大为 17.2／47.0／150.2 μs，整循环为 0.7003／4.3217／5.5183 ms。 [结构化记录](evidence/capacity-smoke-12-move/summary.json) · [客户端原始记录](evidence/capacity-smoke-12-move/load.txt) · [服务端记录](evidence/capacity-smoke-12-move/server.txt)
- **8 人攻击，端口 58010。** 8 个唯一身份握手、入场、写入攻击请求，在线与在场峰值均为 8。合计写入 366 条攻击请求，见 1 条 `attack_blocked`、1 个未细分的传输错误。客户端最后观察到 5 人 Alive，服务端结束快照实为 4 人 Alive、4 人处于 Selecting，留下 4 个掉落。独立保留两组计数，反映短轮末端最后收包与权威状态的差异。该模式没发输入序号，精确回声样本为 0。8 个观察者可信 AOI 均曾含 7 个其他身份，0 视图顺序缺口。服务端模拟 P50／P99／最大为 7.4／37.5／139.2 μs，整循环为 0.5184／2.4536／3.3334 ms。 [结构化记录](evidence/capacity-smoke-8-attack/summary.json) · [客户端原始记录](evidence/capacity-smoke-8-attack/load.txt) · [含最终玩家状态的服务端记录](evidence/capacity-smoke-8-attack/server.txt)

## 统计含义

- **入场与同时在场。** 唯一入场依据客户端收到自身 Alive 且室外的快照。峰值用每个 worker 的收包时间计算区间重叠。正式验收需配合同一服务器 tick 的在场人数及生命状态，避免用结束时各端最后收包推定权威状态。
- **动作和回声。** `unique_action_written` 是至少一条命令写入成功的身份数，精确回声只匹配实际接收的同一输入序号。服务器回显表示输入被接收处理，移动轨迹、攻击次数中的实际命中和伤害需要另行记录。本轮 20 ms 值受客户端 20 ms 轮询、计时单位和回环影响，表示传输观测口径。攻击路径未提供逐条对应回声。
- **AOI。** 指标统计收到的其他身份，序列断档后要等待全量才继续。开发服务关闭战争迷雾，同时保留兴趣范围策略。其结果可能包含倒地身份，与活体同屏像素、正式迷雾策略和世界总模拟规模是独立数据。
- **平台。** 服务与无头客户端运行在同一台 Windows 11 机器，共享 CPU。循环与模拟分位覆盖整个服务生命周期，含开头、出生和结尾空载时间。记录的字节数是客户端观察到的解码前消息正文，不含 TCP 开销。屏幕、显卡、外网延迟、CPU/RSS 曲线和活动五分钟持续交火均需额外实测。

## 本地复现

用 Python 3.11+ 执行。命令需要已缓存的 Rust 依赖，运行目录必须为新路径。脚本只向自动分配的 `127.0.0.1` 端口连接，显式拒绝 DevTools 17660 与其存档树。服务端只收到工具拥有的全新临时会话路径，地图和配置也复制到临时路径。归档日志用占位符替换本机路径，保留时间、错误、结果与哈希。

```powershell
$qaTarget = Join-Path ([System.IO.Path]::GetTempPath()) ('pixdog-capacity-target-' + [guid]::NewGuid().ToString('N'))
cargo build --release --locked --offline --manifest-path win/server/Cargo.toml --bin dev-server --bin load-client --target-dir $qaTarget
cargo test --release --locked --offline --manifest-path win/server/Cargo.toml --bin load-client --target-dir $qaTarget
python win/tools/run_capacity_sample.py --bin-dir (Join-Path $qaTarget release) --output win/run/capacity-smoke-12 --clients 12 --seconds 10 --mode move --stagger-ms 30
python win/tools/run_capacity_sample.py --bin-dir (Join-Path $qaTarget release) --output win/run/capacity-smoke-8 --clients 8 --seconds 10 --mode attack --stagger-ms 30
```

## 100／200／500 人下一轮测量

1. 固化服务端、客户端、地图和场次输入。为每档分别准备**分散**与**集中**两套每 worker 唯一格清单，按真实地形、商店、阻挡格和出生占用规则校验，并把因死亡需重新部署的身份保持稳定。百人轮新增 `--spawn-layout spread` 以验证分散出生。自定义集中格、无效落点重试及死亡后自动部署仍待补齐。现有 `--x/--y` 会把所有 worker 定在同一格。
2. 脚本化首轮入场后进入统一的 20 分钟测量时间窗，其中至少连续 5 分钟有真实交火，分散组涵盖不同 AOI，集中组从目标区域内多个方向接敌。每一秒采集请求、握手、场内、存活、最近一秒至少一个有效动作、每观察者 AOI，保留峰值、分布和主动死亡／离场的数量。在主控之外另留低档和参考档两台实画客户端，采集帧时、输入到画面、位置与屏幕证据。
3. 先通过 100，再验证 200，最后以同一内容版本验证 500。每档同时保存服务 tick 和循环分位、协议回声、网络、资源使用、超时／拒绝原因和结束快照。500 档若可做 500 合法入场但同屏限制来自距离或授权，保留实帧与 AOI 数据，按规则说明实际最大。两档小试跑用于验证分栏与收集器。 [容量与时延原始门槛](04-world-flow-technical.md#pd-tec-002--500-实际参与者的有效容量试验) · [玩家出生校验](../../server/src/slice.rs) · [服务端兴趣管理](../../server/src/interest.rs)
